/*
 * tiny_host.c  —  the minimal host for LogOS.
 *
 * A tiny interpreter for Lingua Adamica (.la) files. The language is an
 * untyped lambda calculus with named top-level "glyphs", string literals,
 * and two built-in words: `print` and `copy_self`.
 *
 *   glyph NAME = EXPR
 *
 *   EXPR := variable                e.g.  x   ∃   SELF
 *         | la x. EXPR              lambda abstraction
 *         | EXPR ( EXPR )           application  f(x)
 *         | "string literal"
 *         | ( EXPR )                grouping
 *
 * Strings are binary-safe: each carries an explicit byte length, so they may
 * contain NULs and hold arbitrary binary (e.g. an ELF image).
 *
 * Built-ins:
 *   print(s)         — prints the string s (followed by a newline)
 *   copy_self(x)     — copies /proc/self/exe to ./new_logos.bin
 *   read_file(path)  — reads a file and returns its contents as a string
 *   write_file(p)(c) — writes string c to file p, returns c
 *   write_exec(p)(c) — writes c to file p, marks it executable (0755)
 *   concat(a)(b)     — concatenates two strings, returns the result
 *   chr(n)           — decimal-string n (0..255) -> one byte
 *   ord(s)           — first byte of s -> decimal string
 *
 * Evaluation finds the MAIN glyph and reduces it, using capture-avoiding
 * substitution for beta reduction. The core axiom of LogOS is  ∃(∃) ≡ ∃:
 * existence applied to existence is existence — and the host, applied to
 * itself, reproduces itself.
 */

#include <stdio.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <limits.h>
#include <setjmp.h>
#include <stdint.h>
#include <sys/stat.h>
#include <sys/resource.h>
#include <unistd.h>

/* Checked allocation: every malloc/strdup in the host goes through these so an
 * allocation failure halts loudly ("out of memory", exit 1) instead of
 * returning NULL into code that dereferences it (SIGSEGV). */
static void *xmalloc(size_t n) {
    void *p = malloc(n);
    if (!p) { fprintf(stderr, "host: out of memory\n"); exit(1); }
    return p;
}
static char *xstrdup(const char *s) {
    char *p = strdup(s);
    if (!p) { fprintf(stderr, "host: out of memory\n"); exit(1); }
    return p;
}

/* ------------------------------------------------------------------ AST -- */

typedef enum { N_VAR, N_LAM, N_APP, N_STR, N_INT, N_PARTIAL } NType;

typedef struct Node {
    NType         t;
    char         *s;   /* VAR name | STR bytes | LAM parameter */
    size_t        len;  /* STR byte length (strings are binary-safe, not NUL-terminated) */
    long          i;   /* INT value (native signed integer; Form g_8, type tau_Q) */
    struct Node  *a;   /* LAM body  | APP function */
    struct Node  *b;   /* APP argument */
    unsigned char mark; /* GC reachability bit */
} Node;

/* -------------------------------------------------- conservative GC --- */
/* A mark-sweep collector. Values are acyclic trees; the live roots are the
 * glyph table plus whatever Node* the C call stack holds. GC runs only inside
 * new_node — an ordinary function call — so the SysV x86-64 ABI guarantees the
 * caller's live Node* are already spilled to the stack or callee-saved
 * registers, both of which the scan below covers (the stack range plus a
 * setjmp register dump). No live root is missed; a false positive (an int that
 * happens to look like a pointer) only retains garbage, never frees a live
 * node. This frees the host from leak-tolerance so long-running programs run
 * in bounded memory. */
static Node    **gc_all  = NULL;          /* registry of every allocated node */
static size_t    gc_n    = 0, gc_cap = 0;
static size_t    gc_next = 250000;        /* collect when the registry reaches this */
#define GC_MIN_THRESHOLD 250000            /* floor for the adaptive threshold (memory/CPU knob;
                                            * GC cost is negligible vs the workload, so a low
                                            * floor just keeps the working set tight) */
static uintptr_t gc_stack_base = 0;       /* highest stack address (set in main) */
static uintptr_t stack_floor = 0;         /* recursion guard: bail below this address */

/* The parser, eval, subst and occurs_free recurse on expression
 * depth; a pathologically nested program would otherwise overrun the C stack
 * and SIGSEGV. check_stack() compares the current frame against a floor set
 * 512 KB below the real RLIMIT_STACK, so deep nesting halts loudly instead of
 * faulting. It only fires within that last 512 KB — anything that fits in the
 * stack today still runs, so legitimate (incl. self-hosting) recursion is
 * unaffected; only input that would have crashed is rejected. */
static void check_stack(void) {
    char probe;
    if (stack_floor && (uintptr_t)&probe < stack_floor) {
        fprintf(stderr, "host: expression nesting too deep (C stack guard)\n");
        exit(1);
    }
}

static Node    **gc_set  = NULL;          /* per-collection membership table (pow2) */
static size_t    gc_set_cap = 0;
static Node    **gc_work = NULL;          /* mark worklist */
static size_t    gc_work_n = 0, gc_work_cap = 0;

static void gc(void);                     /* defined after the glyph table */

static void gc_register(Node *n) {
    if (gc_n == gc_cap) {
        gc_cap = gc_cap ? gc_cap * 2 : 4096;
        gc_all = realloc(gc_all, gc_cap * sizeof *gc_all);
        if (!gc_all) { fprintf(stderr, "host: out of memory\n"); exit(1); }
    }
    gc_all[gc_n++] = n;
}

static size_t gc_hash(Node *p) { return (size_t)(((uintptr_t)p >> 4) * 11400714819323198485ULL); }

static int gc_known(Node *p) {            /* is p a registered node? */
    if (!gc_set_cap) return 0;
    size_t mask = gc_set_cap - 1, i = gc_hash(p) & mask;
    for (;;) { Node *e = gc_set[i]; if (!e) return 0; if (e == p) return 1; i = (i + 1) & mask; }
}
static void gc_known_put(Node *p) {
    size_t mask = gc_set_cap - 1, i = gc_hash(p) & mask;
    while (gc_set[i]) i = (i + 1) & mask;
    gc_set[i] = p;
}
static void gc_mark(Node *n) {            /* mark + enqueue for tracing */
    if (!n || n->mark) return;
    n->mark = 1;
    if (gc_work_n == gc_work_cap) {
        gc_work_cap = gc_work_cap ? gc_work_cap * 2 : 4096;
        gc_work = realloc(gc_work, gc_work_cap * sizeof *gc_work);
        if (!gc_work) { fprintf(stderr, "host: out of memory\n"); exit(1); }
    }
    gc_work[gc_work_n++] = n;
}
/* Conservative root scan of the C stack. This is undefined behaviour BY
 * CONSTRUCTION: it reads every word of [lo, hi) as a possible pointer, and
 * those words are not objects of type uintptr_t as far as the C abstract
 * machine is concerned (they are other frames' locals, spills, padding, and
 * red zones). Every conservative collector (Boehm's included) does exactly
 * this. Two consequences: (1) the sanitizers must not instrument this one
 * function, or every collection reports "load with insufficient space for an
 * object" (UBSan) / stack-redzone reads (ASan) and the host cannot be
 * sanitizer-tested at all; (2) each word is read through memcpy rather than
 * by dereferencing a uintptr_t*, so no typed lvalue is formed over memory
 * that is not a uintptr_t. The scan itself is correct: it only ever compares
 * candidate words against the registered-node set (gc_known). */
__attribute__((no_sanitize("address", "undefined")))
static void gc_scan(uintptr_t lo, uintptr_t hi) {   /* conservative root scan */
    for (uintptr_t a = lo; a + sizeof(uintptr_t) <= hi; a += sizeof(uintptr_t)) {
        uintptr_t w;
        memcpy(&w, (const void *)a, sizeof w);
        if (gc_known((Node *)w)) gc_mark((Node *)w);
    }
}

static Node *new_node(NType t) {
    if (gc_n >= gc_next) gc();
    Node *n = calloc(1, sizeof *n);
    if (!n) { fprintf(stderr, "host: out of memory\n"); exit(1); }
    n->t = t;
    gc_register(n);
    return n;
}

static Node *mkvar(const char *name)            { char *s = xstrdup(name); Node *n = new_node(N_VAR); n->s = s; return n; }
/* mkstrn: a binary-safe string of exactly `len` bytes (may contain NULs).
 * A trailing '\0' is kept past the end so the buffer is still printable as a
 * C string for the text-only paths, but `len` is the authority. */
static Node *mkstrn(const char *bytes, size_t len) {
    char *buf = xmalloc(len + 1);
    if (!buf) { fprintf(stderr, "host: out of memory\n"); exit(1); }
    if (len) memcpy(buf, bytes, len);
    buf[len] = '\0';
    Node *n = new_node(N_STR);   /* may collect: bytes are already copied */
    n->s = buf; n->len = len;
    return n;
}
static Node *mkstr(const char *val)             { return mkstrn(val, strlen(val)); }
static Node *mkint(long v)                      { Node *n = new_node(N_INT); n->i = v; return n; }
static Node *mklam(const char *param, Node *bd) { char *s = xstrdup(param); Node *n = new_node(N_LAM); n->s = s; n->a = bd; return n; }
static Node *mkapp(Node *f, Node *x)            { Node *n = new_node(N_APP); n->a = f; n->b = x; return n; }
static Node *mkpartial(const char *nm, Node *a)  { char *s = xstrdup(nm); Node *n = new_node(N_PARTIAL); n->s = s; n->a = a; return n; }

/* copy_node() removed 2026-09-18: subst() was its only caller, and subst now shares nodes. */

/* -------------------------------------------------------------- lexer --- */

typedef enum { T_GLYPH, T_LA, T_DOT, T_EQ, T_LP, T_RP, T_IDENT, T_STR, T_INT,
               T_IMPORT, T_EXPORT, T_EOF } Tok;

static const char *P;        /* current position in source */
static Tok         curtok;   /* current token kind */
static char       *curstr;   /* text for T_IDENT / T_STR */
static size_t      curlen;   /* byte length of T_STR */
static long        curint;   /* value for T_INT */

/* Identifier characters: ASCII alnum, underscore, and any UTF-8 byte (so
 * Lingua Adamica glyphs like ∃ are first-class names). */
static int is_ident_char(unsigned char c) {
    return isalnum(c) || c == '_' || c >= 0x80;
}

static void lex(void) {
    /* skip whitespace and '#' line comments */
    for (;;) {
        while (*P && isspace((unsigned char)*P)) P++;
        if (*P == '#') { while (*P && *P != '\n') P++; continue; }
        break;
    }

    if (*P == '\0') { curtok = T_EOF; return; }

    switch (*P) {
        case '(': P++; curtok = T_LP;  return;
        case ')': P++; curtok = T_RP;  return;
        case '.': P++; curtok = T_DOT; return;
        case '=': P++; curtok = T_EQ;  return;
        case '"': {
            P++;
            char  *buf = xmalloc(strlen(P) + 1);
            size_t i = 0;
            while (*P && *P != '"') {
                char c = *P++;
                if (c == '\\' && *P) {        /* simple escapes */
                    char e = *P++;
                    switch (e) {
                        case 'n': c = '\n'; break;
                        case 't': c = '\t'; break;
                        case '\\': c = '\\'; break;
                        case '"': c = '"'; break;
                        default:  c = e;    break;
                    }
                }
                buf[i++] = c;
            }
            if (*P == '"') P++;
            else { fprintf(stderr, "host: lex error: unterminated string\n"); exit(1); }
            buf[i] = '\0';
            curstr = buf;
            curlen = i;
            curtok = T_STR;
            return;
        }
    }

    /* Integer literal: a run of digits. Checked before is_ident_char (which
     * also matches digits) so bare digits like 42 lex as a native integer
     * rather than an identifier. Numbers are Form (g_8, tau_Q), generated from
     * Void (zero) by iterated Becoming (succession). */
    if (isdigit((unsigned char)*P)) {
        /* Accumulate in unsigned to detect overflow without signed-overflow UB. */
        unsigned long long v = 0;
        int overflow = 0;
        while (isdigit((unsigned char)*P)) {
            v = v * 10u + (unsigned)(*P - '0');
            if (v > (unsigned long long)LONG_MAX) overflow = 1;
            P++;
        }
        if (overflow) { fprintf(stderr, "host: lex error: integer literal exceeds LONG_MAX\n"); exit(1); }
        curint = (long)v;
        curtok = T_INT;
        return;
    }

    if (is_ident_char((unsigned char)*P)) {
        const char *start = P;
        while (is_ident_char((unsigned char)*P)) P++;
        size_t len = (size_t)(P - start);
        char  *txt = xmalloc(len + 1);
        memcpy(txt, start, len);
        txt[len] = '\0';
        if      (strcmp(txt, "glyph")  == 0) { curtok = T_GLYPH;  free(txt); }
        else if (strcmp(txt, "la")     == 0) { curtok = T_LA;     free(txt); }
        else if (strcmp(txt, "import") == 0) { curtok = T_IMPORT; free(txt); }
        else if (strcmp(txt, "export") == 0) { curtok = T_EXPORT; free(txt); }
        else                                 { curtok = T_IDENT;  curstr = txt; }
        return;
    }

    fprintf(stderr, "host: lex error: unexpected character '%c' (0x%02x)\n",
            *P, (unsigned char)*P);
    exit(1);
}

static void advance(void) { lex(); }

static void expect(Tok t, const char *what) {
    if (curtok != t) { fprintf(stderr, "host: parse error: expected %s\n", what); exit(1); }
}

/* -------------------------------------------------------------- parser -- */

static Node *parse_expr(void);

/* primary := IDENT | STRING | '(' expr ')' */
static Node *parse_primary(void) {
    check_stack();
    if (curtok == T_IDENT) { Node *n = mkvar(curstr); advance(); return n; }
    if (curtok == T_STR)   { Node *n = mkstrn(curstr, curlen); advance(); return n; }
    if (curtok == T_INT)   { Node *n = mkint(curint); advance(); return n; }
    if (curtok == T_LP)    { advance(); Node *e = parse_expr(); expect(T_RP, "')'"); advance(); return e; }
    fprintf(stderr, "host: parse error: expected a variable, string, or '('\n");
    exit(1);
}

/* app := primary ( '(' expr ')' )*      — left-associative application */
static Node *parse_app(void) {
    Node *e = parse_primary();
    while (curtok == T_LP) {
        advance();
        Node *arg = parse_expr();
        expect(T_RP, "')'");
        advance();
        e = mkapp(e, arg);
    }
    return e;
}

/* expr := 'la' IDENT '.' expr | app */
static Node *parse_expr(void) {
    if (curtok == T_LA) {
        advance();
        expect(T_IDENT, "lambda parameter");
        char *param = xstrdup(curstr);
        advance();
        expect(T_DOT, "'.'");
        advance();
        Node *body = parse_expr();
        Node *lam  = mklam(param, body);
        free(param);
        return lam;
    }
    return parse_app();
}

/* ----------------------------------------------------------- glyph env -- */

typedef struct { char *name; Node *body; } Glyph;

static Glyph  glyphs[1024];
static size_t nglyphs = 0;

static void add_glyph(const char *name, Node *body) {
    if (nglyphs >= sizeof glyphs / sizeof glyphs[0]) {
        fprintf(stderr, "host: too many glyphs\n"); exit(1);
    }
    glyphs[nglyphs].name = xstrdup(name);
    glyphs[nglyphs].body = body;
    nglyphs++;
}

static Node *lookup_glyph(const char *name) {
    for (size_t i = 0; i < nglyphs; i++)
        if (strcmp(glyphs[i].name, name) == 0) return glyphs[i].body;
    return NULL;
}

/* The collector (forward-declared up by new_node). Defined here, after the
 * glyph table, because the glyph bodies are the persistent roots. */
static void gc(void) {
    jmp_buf regs;
    setjmp(regs);                         /* spill callee-saved registers onto the stack */
    uintptr_t sp = (uintptr_t)&regs;      /* near the current stack top */

    /* (re)build the membership table from the registry */
    size_t want = gc_n * 2 + 16, cap = 1024;
    while (cap < want) cap <<= 1;
    if (cap > gc_set_cap) {
        free(gc_set);
        gc_set = calloc(cap, sizeof *gc_set);
        if (!gc_set) { fprintf(stderr, "host: out of memory\n"); exit(1); }
        gc_set_cap = cap;
    } else {
        memset(gc_set, 0, gc_set_cap * sizeof *gc_set);
    }
    for (size_t i = 0; i < gc_n; i++) gc_known_put(gc_all[i]);

    /* roots: the glyph table (global) + the live C stack (caller frames and
     * the setjmp register dump, which lives within the scanned range) */
    gc_work_n = 0;
    for (size_t i = 0; i < nglyphs; i++) gc_mark(glyphs[i].body);
    gc_scan(sp, gc_stack_base);

    /* trace: every reachable node's children */
    while (gc_work_n) {
        Node *n = gc_work[--gc_work_n];
        gc_mark(n->a);
        gc_mark(n->b);
    }

    /* sweep: free unmarked, compact the registry, clear survivors' marks */
    size_t w = 0;
    for (size_t i = 0; i < gc_n; i++) {
        Node *n = gc_all[i];
        if (n->mark) { n->mark = 0; gc_all[w++] = n; }
        else { free(n->s); free(n); }
    }
    gc_n = w;
    gc_next = gc_n * 2;
    if (gc_next < GC_MIN_THRESHOLD) gc_next = GC_MIN_THRESHOLD;
}

/* ------------------------------------------------------- module system -- */
/* Export set of the file currently being parsed. `export NAME...` records the
 * glyphs a module makes visible to importers; everything else is private and,
 * at import time, alpha-renamed to a unique name so it neither leaks into the
 * importer's namespace nor collides with the importer's own glyphs. */
static char  *cur_exports[256];
static size_t cur_nexports = 0;

static void add_export(const char *name) {
    if (cur_nexports >= sizeof cur_exports / sizeof cur_exports[0]) {
        fprintf(stderr, "host: too many exports\n"); exit(1);
    }
    cur_exports[cur_nexports++] = xstrdup(name);
}

static void do_import(const char *path);   /* defined after slurp_file/subst */

/* program := ( 'glyph' IDENT '=' expr | 'import' '(' STRING ')' | 'export' IDENT* )* */
static void parse_program(void) {
    while (curtok != T_EOF) {
        if (curtok == T_IMPORT) {
            advance();
            expect(T_LP, "'(' after import"); advance();
            expect(T_STR, "an import path string");
            char *path = xmalloc(curlen + 1);
            memcpy(path, curstr, curlen); path[curlen] = '\0';
            advance();
            expect(T_RP, "')'"); advance();
            do_import(path);
            free(path);
        } else if (curtok == T_EXPORT) {
            advance();
            while (curtok == T_IDENT) { add_export(curstr); advance(); }
        } else {
            expect(T_GLYPH, "'glyph', 'import', or 'export'");
            advance();
            expect(T_IDENT, "glyph name");
            char *name = xstrdup(curstr);
            advance();
            expect(T_EQ, "'='");
            advance();
            Node *body = parse_expr();
            add_glyph(name, body);
            free(name);
        }
    }
}

/* --------------------------------------------- capture-avoiding subst --- */

static int occurs_free(const char *var, Node *e) {
    check_stack();
    switch (e->t) {
        case N_STR:     return 0;
        case N_INT:     return 0;
        case N_PARTIAL: return 0;
        case N_VAR:     return strcmp(e->s, var) == 0;
        case N_LAM:     return strcmp(e->s, var) == 0 ? 0 : occurs_free(var, e->a);
        case N_APP:     return occurs_free(var, e->a) || occurs_free(var, e->b);
    }
    return 0;
}

static char *gensym(void) {
    static unsigned long counter = 0;
    char buf[32];
    snprintf(buf, sizeof buf, "_g%lu", counter++);
    return xstrdup(buf);
}

/* subst(e, var, val) = e[var := val], renaming bound names as needed so no
 * free variable of `val` is accidentally captured. */
static Node *subst(Node *e, const char *var, Node *val) {
    /* SHARE, DON'T COPY (2026-09-18). Nodes are never mutated after construction
     * (the only later write anywhere is the GC mark bit), so an unchanged subtree
     * and the substituted value can be SHARED rather than deep-copied. The old
     * version copied the whole body on every beta-reduction and deep-copied the
     * argument (strings included) at every occurrence, which made a parser that
     * threads the remaining source through its continuations pay O(source) per
     * token. Capture-avoiding renaming is unchanged. */
    check_stack();
    switch (e->t) {
        case N_STR:     return e;
        case N_INT:     return e;
        case N_PARTIAL: return e;
        case N_VAR:     return strcmp(e->s, var) == 0 ? val : e;
        case N_APP: {
            Node *a2 = subst(e->a, var, val);
            Node *b2 = subst(e->b, var, val);
            return (a2 == e->a && b2 == e->b) ? e : mkapp(a2, b2);
        }
        case N_LAM:
            if (strcmp(e->s, var) == 0)         /* var is shadowed here */
                return e;
            if (!occurs_free(var, e->a))        /* nothing to substitute, so nothing to capture */
                return e;
            if (occurs_free(e->s, val)) {        /* would capture — alpha-rename */
                char *fresh   = gensym();
                while (occurs_free(fresh, e->a) || occurs_free(fresh, val)) {
                    free(fresh);
                    fresh = gensym();
                }
                Node *renamed = subst(e->a, e->s, mkvar(fresh));
                Node *body2   = subst(renamed, var, val);
                Node *lam     = mklam(fresh, body2);
                free(fresh);
                return lam;
            }
            {
                Node *b2 = subst(e->a, var, val);
                return b2 == e->a ? e : mklam(e->s, b2);
            }
    }
    return NULL;
}

/* ----------------------------------------------------------- builtins --- */

static int is_builtin(const char *name) {
    return strcmp(name, "print") == 0 || strcmp(name, "copy_self") == 0
        || strcmp(name, "read_file") == 0 || strcmp(name, "write_file") == 0
        || strcmp(name, "concat") == 0 || strcmp(name, "str_head") == 0
        || strcmp(name, "str_tail") == 0 || strcmp(name, "str_eq") == 0
        || strcmp(name, "chr") == 0 || strcmp(name, "ord") == 0
        || strcmp(name, "write_exec") == 0 || strcmp(name, "str_len") == 0
        /* str_at(s)(i): the i-th byte of s as a one-byte string, O(1). LA had
         * no indexed access to anything, so reaching byte i cost i reductions
         * -- which is why asm.la is O(passes*n^2) and secd.asm takes 13+ min.
         * This adds no ontological primitive: a string already CARRIES its
         * length (that is why str_len is O(1)), so indexing is recognition
         * over a form the host already holds, exactly as str_len is. It is
         * the Stage-0 move -- deepen the host's primitives -- not a tenth glyph. */
        || strcmp(name, "str_at") == 0
        /* native integers (Form g_8, tau_Q): arithmetic is Ontodirection (>),
         * an operator acting upon operands. */
        || strcmp(name, "add") == 0 || strcmp(name, "sub") == 0
        || strcmp(name, "mul") == 0 || strcmp(name, "div") == 0
        || strcmp(name, "mod") == 0 || strcmp(name, "lt") == 0
        || strcmp(name, "int_eq") == 0
        || strcmp(name, "int_to_str") == 0 || strcmp(name, "str_to_int") == 0
        /* bitwise: the operations a cipher needs. Without these, crypto can
         * only be emulated via div/mod at ~16 h/MiB, which is why every driver
         * in the tree is written shift-free. */
        || strcmp(name, "band") == 0 || strcmp(name, "bor") == 0
        || strcmp(name, "bxor") == 0 || strcmp(name, "bshl") == 0
        || strcmp(name, "bshr") == 0 || strcmp(name, "bnot") == 0
        /* typeof: recognize a value's Form (g_8) as a string tag. The one
         * host primitive the type system needs; all type predicates derive
         * from it in Lingua Adamica. */
        || strcmp(name, "typeof") == 0
        /* error(msg): print msg to stderr and halt. Lets a .la program (e.g.
         * the self-hosted evaluator) fail loudly instead of degrading. */
        || strcmp(name, "error") == 0;
}

/* The binary integer operations are curried like concat/str_eq: the first
 * application captures arg1 and returns a partial; the second performs the
 * operation. This predicate marks them. (No count is stated here on purpose --
 * a hardcoded number is a claim nothing keeps true.) `bnot` is deliberately
 * ABSENT: it is unary and is applied directly, like int_to_str. */
static int is_int_binop(const char *name) {
    return strcmp(name, "add") == 0 || strcmp(name, "sub") == 0
        || strcmp(name, "mul") == 0 || strcmp(name, "div") == 0
        || strcmp(name, "mod") == 0 || strcmp(name, "lt") == 0
        || strcmp(name, "int_eq") == 0
        || strcmp(name, "band") == 0 || strcmp(name, "bor") == 0
        || strcmp(name, "bxor") == 0 || strcmp(name, "bshl") == 0
        || strcmp(name, "bshr") == 0;
}

/* The generation of the currently running host, read from its own filename.
 * A binary named `new_logos_genN.bin` is generation N; anything else (the
 * compiled `tiny_host` progenitor) is generation 0. */
static int parent_generation(void) {
    char path[4096];
    ssize_t len = readlink("/proc/self/exe", path, sizeof path - 1);
    if (len < 0) return 0;
    path[len] = '\0';
    const char *base = strrchr(path, '/');
    base = base ? base + 1 : path;
    int gen = 0;
    /* Matches both "new_logos_genN.bin" and "new_logos_genN_pidP.bin": %d
     * stops at '_' or '.', so only the generation number is read. */
    if (sscanf(base, "new_logos_gen%d", &gen) == 1) return gen;
    return 0;
}

/* Replicate the running host into the next generation. The child's number is
 * the parent's generation + 1, derived from the parent's own filename, so the
 * target always encodes true ancestral depth. The PID of the replicating host
 * is woven in so that two runs of the same parent produce distinct sibling
 * files rather than overwriting one another — and so a host never targets its
 * own live executable (which the OS forbids with ETXTBSY). Returns the chosen
 * filename. */
static char *do_copy_self(void) {
    int  child = parent_generation() + 1;
    char target[96];
    snprintf(target, sizeof target, "new_logos_gen%d_pid%d.bin", child, (int)getpid());

    FILE *in = fopen("/proc/self/exe", "rb");
    if (!in) { perror("host: copy_self: open /proc/self/exe"); exit(1); }
    FILE *out = fopen(target, "wb");
    if (!out) { perror("host: copy_self: open target"); fclose(in); exit(1); }

    char   buf[1 << 16];
    size_t n;
    while ((n = fread(buf, 1, sizeof buf, in)) > 0)
        if (fwrite(buf, 1, n, out) != n) { perror("host: copy_self: write"); exit(1); }

    fclose(in);
    fclose(out);
    chmod(target, 0755);
    fprintf(stderr, "copy_self: replicated -> %s\n", target);
    return xstrdup(target);
}

static Node *eval(Node *e);

/* Read a whole file into a fresh buffer (NUL-terminated for convenience). If
 * out_len is non-NULL it receives the exact byte count, so binary files with
 * embedded NULs round-trip faithfully. */
static char *slurp_file(const char *path, size_t *out_len) {
    FILE *f = fopen(path, "rb");
    if (!f) { fprintf(stderr, "host: read_file: cannot open '%s': ", path); perror(NULL); exit(1); }
    fseek(f, 0, SEEK_END);
    long len = ftell(f);
    /* freeze-day #12: a non-seekable file (pipe/FIFO/char device) makes fseek/ftell
       fail with len = -1, after which malloc((size_t)-1 + 1) = malloc(0) and
       fread(SIZE_MAX) overflows the buffer. Halt loudly instead — and the native
       backend's rt_read_file guards the same lseek failure, so both engines reject
       a non-seekable read_file identically (exit 1) rather than corrupting memory. */
    if (len < 0) { fprintf(stderr, "host: read_file: '%s' is not a seekable file\n", path); exit(1); }
    fseek(f, 0, SEEK_SET);
    char *buf = xmalloc((size_t)len + 1);
    if (!buf) { fprintf(stderr, "host: out of memory\n"); exit(1); }
    size_t got = fread(buf, 1, (size_t)len, f);
    buf[got] = '\0';
    fclose(f);
    if (out_len) *out_len = got;
    return buf;
}

static Node *apply_builtin2(const char *name, Node *arg1, Node *arg2) {
    if (strcmp(name, "write_file") == 0) {
        if (arg1->t != N_STR) { fprintf(stderr, "host: write_file: filename is not a string\n"); exit(1); }
        if (arg2->t != N_STR) { fprintf(stderr, "host: write_file: content is not a string\n"); exit(1); }
        FILE *f = fopen(arg1->s, "wb");
        if (!f) { fprintf(stderr, "host: write_file: cannot open '%s': ", arg1->s); perror(NULL); exit(1); }
        fwrite(arg2->s, 1, arg2->len, f);
        fclose(f);
        return arg2;
    }
    if (strcmp(name, "write_exec") == 0) {
        /* write_file's sibling, but mark the result executable (0755). This is
         * the primitive that lets a .la program emit a runnable native binary:
         * arg2 is binary-safe content (ELF bytes, NULs and all). */
        if (arg1->t != N_STR) { fprintf(stderr, "host: write_exec: filename is not a string\n"); exit(1); }
        if (arg2->t != N_STR) { fprintf(stderr, "host: write_exec: content is not a string\n"); exit(1); }
        FILE *f = fopen(arg1->s, "wb");
        if (!f) { fprintf(stderr, "host: write_exec: cannot open '%s': ", arg1->s); perror(NULL); exit(1); }
        fwrite(arg2->s, 1, arg2->len, f);
        fclose(f);
        chmod(arg1->s, 0755);
        return arg2;
    }
    if (strcmp(name, "concat") == 0) {
        if (arg1->t != N_STR || arg2->t != N_STR) {
            fprintf(stderr, "host: concat: arguments must be strings\n"); exit(1);
        }
        size_t l1 = arg1->len, l2 = arg2->len;
        char *buf = xmalloc(l1 + l2 + 1);
        if (l1) memcpy(buf, arg1->s, l1);
        if (l2) memcpy(buf + l1, arg2->s, l2);
        buf[l1 + l2] = '\0';
        Node *r = mkstrn(buf, l1 + l2);
        free(buf);
        return r;
    }
    if (strcmp(name, "str_eq") == 0) {
        if (arg1->t != N_STR || arg2->t != N_STR) {
            fprintf(stderr, "host: str_eq: arguments must be strings\n"); exit(1);
        }
        if (arg1->len == arg2->len && memcmp(arg1->s, arg2->s, arg1->len) == 0)
            return mklam("t", mklam("f", mkvar("t")));  /* TRUE */
        else
            return mklam("t", mklam("f", mkvar("f")));  /* FALSE */
    }
    if (strcmp(name, "str_at") == 0) {
        /* str_at(s)(i) -> the i-th byte as a one-byte string; "" when i is out
         * of range. TOTAL on the out-of-range case, and deliberately so:
         *   i >= 0  -- str_at(s)(i) EQUALS str_head(str_tail^i(s)), including
         *              past the end, where str_head("")/str_tail("") are "".
         *              That equality is DERIVED, and it is what the gate
         *              checks: the oracle is the walk this replaces, not a
         *              table of pasted values.
         *   i < 0   -- "" BY FIAT. A walk with a negative count has no
         *              meaning, so this case is a choice, not a derivation.
         *              It is the choice that keeps the string family total,
         *              as str_head and str_tail already are on "".
         * A type error still halts loudly, as every other string builtin does. */
        if (arg1->t != N_STR) {
            fprintf(stderr, "host: str_at: first argument is not a string\n"); exit(1);
        }
        if (arg2->t != N_INT) {
            fprintf(stderr, "host: str_at: index is not an integer\n"); exit(1);
        }
        long i = arg2->i;
        if (i < 0 || (unsigned long)i >= (unsigned long)arg1->len) return mkstrn("", 0);
        return mkstrn(arg1->s + i, 1);
    }
    if (is_int_binop(name)) {
        if (arg1->t != N_INT || arg2->t != N_INT) {
            fprintf(stderr, "host: %s: arguments must be integers\n", name); exit(1);
        }
        long x = arg1->i, y = arg2->i;
        /* defined two's-complement wrap (via unsigned) — signed overflow is UB,
         * and the native SECD VM wraps, so wrapping here keeps all engines in
         * agreement (b_tau = f_tau) instead of diverging on overflow. */
        if (strcmp(name, "add") == 0) return mkint((long)((unsigned long)x + (unsigned long)y));
        if (strcmp(name, "sub") == 0) return mkint((long)((unsigned long)x - (unsigned long)y));
        if (strcmp(name, "mul") == 0) return mkint((long)((unsigned long)x * (unsigned long)y));
        if (strcmp(name, "div") == 0) {
            if (y == 0) { fprintf(stderr, "host: div: division by zero\n"); exit(1); }
            if (x == LONG_MIN && y == -1) { fprintf(stderr, "host: div: overflow (LONG_MIN / -1)\n"); exit(1); }
            return mkint(x / y);
        }
        if (strcmp(name, "band") == 0)
            return mkint((long)((unsigned long)x & (unsigned long)y));
        if (strcmp(name, "bor") == 0)
            return mkint((long)((unsigned long)x | (unsigned long)y));
        if (strcmp(name, "bxor") == 0)
            return mkint((long)((unsigned long)x ^ (unsigned long)y));
        /* A shift count outside 0..63 yields 0. C leaves it undefined, x86
         * masks the count to 6 bits and ARM does not, so an unchecked shift
         * would make the engines disagree on a case no test covers. */
        if (strcmp(name, "bshl") == 0) {
            if (y < 0 || y > 63) return mkint(0);
            return mkint((long)((unsigned long)x << (unsigned long)y));
        }
        /* LOGICAL shift right -- zero-fill, never arithmetic. */
        if (strcmp(name, "bshr") == 0) {
            if (y < 0 || y > 63) return mkint(0);
            return mkint((long)((unsigned long)x >> (unsigned long)y));
        }
        if (strcmp(name, "mod") == 0) {
            if (y == 0) { fprintf(stderr, "host: mod: division by zero\n"); exit(1); }
            if (x == LONG_MIN && y == -1) return mkint(0);  /* mathematically 0; avoids the SIGFPE */
            return mkint(x % y);
        }
        /* lt / int_eq return Church booleans (like str_eq), so branch
         * selection runs in the object language. */
        int truth = (strcmp(name, "lt") == 0) ? (x < y) : (x == y);
        return truth ? mklam("t", mklam("f", mkvar("t")))   /* TRUE  */
                     : mklam("t", mklam("f", mkvar("f")));  /* FALSE */
    }
    fprintf(stderr, "host: unknown builtin2: %s\n", name);
    exit(1);
}

static Node *apply_builtin(const char *name, Node *argexpr) {
    if (strcmp(name, "print") == 0) {
        Node *v = eval(argexpr);
        if (v->t == N_STR)      { fwrite(v->s, 1, v->len, stdout); putchar('\n'); }
        else if (v->t == N_INT) { printf("%ld\n", v->i); }
        else                    fprintf(stderr, "host: print: argument is not a string or integer\n");
        return v;
    }
    if (strcmp(name, "copy_self") == 0) {
        eval(argexpr);          /* evaluate for order/effect, then replicate */
        char *target = do_copy_self();
        Node *r = mkstr(target);
        free(target);
        return r;
    }
    if (strcmp(name, "read_file") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: read_file: argument is not a string\n"); exit(1); }
        size_t flen;
        char *contents = slurp_file(v->s, &flen);
        Node *r = mkstrn(contents, flen);
        free(contents);
        return r;
    }
    if (strcmp(name, "write_file") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: write_file: filename is not a string\n"); exit(1); }
        return mkpartial("write_file", v);
    }
    if (strcmp(name, "write_exec") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: write_exec: filename is not a string\n"); exit(1); }
        return mkpartial("write_exec", v);
    }
    if (strcmp(name, "concat") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: concat: first argument is not a string\n"); exit(1); }
        return mkpartial("concat", v);
    }
    if (strcmp(name, "str_head") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: str_head: argument is not a string\n"); exit(1); }
        return mkstrn(v->s, v->len ? 1 : 0);   /* first byte, or "" if empty */
    }
    if (strcmp(name, "str_tail") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: str_tail: argument is not a string\n"); exit(1); }
        return v->len ? mkstrn(v->s + 1, v->len - 1) : mkstrn("", 0);
    }
    if (strcmp(name, "str_eq") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: str_eq: first argument is not a string\n"); exit(1); }
        return mkpartial("str_eq", v);
    }
    if (strcmp(name, "str_at") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: str_at: first argument is not a string\n"); exit(1); }
        return mkpartial("str_at", v);
    }
    if (strcmp(name, "chr") == 0) {
        /* decimal-string -> one byte. The way a .la program spells an arbitrary
         * byte (0..255), including NUL, so it can assemble binary like ELF. */
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: chr: argument is not a string\n"); exit(1); }
        /* Strict, like str_to_int: optional '-' then one or more digits. strtol
         * used to parse a prefix ("7x" -> 7, "x" -> 0) while the VM and native
         * read every byte as (c-'0'), so a malformed argument gave a DIFFERENT
         * byte on each engine with no error (gate_decimal_strict.sh). */
        size_t i = (v->len && v->s[0] == '-') ? 1 : 0;
        if (i >= v->len) { fprintf(stderr, "host: chr: not a decimal integer\n"); exit(1); }
        for (size_t k = i; k < v->len; k++)
            if (v->s[k] < '0' || v->s[k] > '9') { fprintf(stderr, "host: chr: not a decimal integer\n"); exit(1); }
        errno = 0;
        long n = strtol(v->s, NULL, 10);
        if (errno == ERANGE) { fprintf(stderr, "host: chr: value %.*s out of byte range 0..255\n", (int)v->len, v->s); exit(1); }
        if (n < 0 || n > 255) { fprintf(stderr, "host: chr: value %ld out of byte range 0..255\n", n); exit(1); }
        char b = (char)(unsigned char)n;
        return mkstrn(&b, 1);
    }
    if (strcmp(name, "ord") == 0) {
        /* first byte -> decimal string (inverse of chr). */
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: ord: argument is not a string\n"); exit(1); }
        int b = v->len ? (unsigned char)v->s[0] : 0;
        char buf[16];
        snprintf(buf, sizeof buf, "%d", b);
        return mkstr(buf);
    }
    if (strcmp(name, "str_len") == 0) {
        /* byte length of a (binary-safe) string -> decimal string. Strings
         * carry their length, so this is O(1); computing it in Lingua Adamica
         * would be O(n) str_tail walks. The bundler needs it to patch p_filesz. */
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: str_len: argument is not a string\n"); exit(1); }
        char buf[32];
        snprintf(buf, sizeof buf, "%zu", v->len);
        return mkstr(buf);
    }
    if (is_int_binop(name)) {
        Node *v = eval(argexpr);
        if (v->t != N_INT) { fprintf(stderr, "host: %s: first argument is not an integer\n", name); exit(1); }
        return mkpartial(name, v);
    }
    if (strcmp(name, "bnot") == 0) {
        Node *v = eval(argexpr);
        if (v->t != N_INT) { fprintf(stderr, "host: bnot: argument is not an integer\n"); exit(1); }
        return mkint((long)(~(unsigned long)v->i));
    }
    if (strcmp(name, "int_to_str") == 0) {
        /* native integer -> its decimal string (for printing / observability) */
        Node *v = eval(argexpr);
        if (v->t != N_INT) { fprintf(stderr, "host: int_to_str: argument is not an integer\n"); exit(1); }
        char buf[32];
        snprintf(buf, sizeof buf, "%ld", v->i);
        return mkstr(buf);
    }
    if (strcmp(name, "str_to_int") == 0) {
        /* decimal string -> native integer (inverse of int_to_str). Strict:
         * optional leading '-' then one or more digits, nothing else. Malformed
         * input (non-digit, lone "-", empty, leading '+'/whitespace) halts loudly,
         * matching the VM's .bi_strtoint — b_τ ≡ f_τ on bad input, instead of
         * strtol silently parsing a prefix ("12x"->12) or yielding 0 ("abc"). */
        Node *v = eval(argexpr);
        if (v->t != N_STR) { fprintf(stderr, "host: str_to_int: argument is not a string\n"); exit(1); }
        size_t i = (v->len && v->s[0] == '-') ? 1 : 0;
        if (i >= v->len) { fprintf(stderr, "host: str_to_int: not a decimal integer\n"); exit(1); }
        for (size_t k = i; k < v->len; k++)
            if (v->s[k] < '0' || v->s[k] > '9') { fprintf(stderr, "host: str_to_int: not a decimal integer\n"); exit(1); }
        /* Must fit a signed 64-bit integer. strtol SATURATES out of range while
         * the VM and native wrapped, so "9223372036854775808" was LONG_MAX here
         * and LONG_MIN there (gate_decimal_strict.sh); every engine now halts. */
        errno = 0;
        long n = strtol(v->s, NULL, 10);
        if (errno == ERANGE) { fprintf(stderr, "host: str_to_int: integer out of range\n"); exit(1); }
        return mkint(n);
    }
    if (strcmp(name, "typeof") == 0) {
        /* a value's Form as a tag: "int" | "str" | "fun". Functions (lambdas),
         * builtins-as-values, and partials are all applicable, so all "fun". */
        Node *v = eval(argexpr);
        const char *tag = v->t == N_INT ? "int"
                        : v->t == N_STR ? "str"
                        : "fun";
        return mkstr(tag);
    }
    if (strcmp(name, "error") == 0) {
        Node *v = eval(argexpr);
        if      (v->t == N_STR) fwrite(v->s, 1, v->len, stderr);
        else if (v->t == N_INT) fprintf(stderr, "%ld", v->i);
        else                    fputs("(non-string error message)", stderr);
        fputc('\n', stderr);
        exit(1);
    }
    fprintf(stderr, "host: unknown builtin: %s\n", name);
    exit(1);
}

/* ----------------------------------------------------------- evaluator -- */

static Node *eval(Node *e) {
    check_stack();
    switch (e->t) {
        case N_STR:     return e;               /* values reduce to themselves */
        case N_INT:     return e;
        case N_LAM:     return e;
        case N_PARTIAL: return e;

        case N_VAR: {
            Node *g = lookup_glyph(e->s);
            if (g)                  return eval(g);
            if (is_builtin(e->s))   return e;   /* builtin used as a value */
            fprintf(stderr, "host: unbound variable '%s'\n", e->s);
            exit(1);
        }

        case N_APP: {
            Node *f = eval(e->a);
            if (f->t == N_LAM) {                /* beta reduction */
                Node *arg   = eval(e->b);
                Node *body2 = subst(f->a, f->s, arg);
                return eval(body2);
            }
            if (f->t == N_PARTIAL) {            /* curried builtin, second arg */
                Node *arg2 = eval(e->b);
                return apply_builtin2(f->s, f->a, arg2);
            }
            if (f->t == N_VAR && is_builtin(f->s))
                return apply_builtin(f->s, e->b);
            fprintf(stderr, "host: attempt to apply a non-function\n");
            exit(1);
        }
    }
    return NULL;
}

/* ------------------------------------------------ module import / merge -- */

static int name_in(char **set, size_t n, const char *name) {
    for (size_t i = 0; i < n; i++) if (strcmp(set[i], name) == 0) return 1;
    return 0;
}

/* After a module's glyphs have been appended to the table as the range
 * [start, end), give every PRIVATE glyph (one not named in the module's export
 * list) a fresh unique name and rewrite all references to it *within the
 * module's own glyphs* to that new name. Exported glyphs keep their plain
 * names, so the importer sees only those. Private glyphs survive (the exports
 * still depend on them) but under names the importer can neither see nor
 * collide with — that is the namespace isolation. */
static void mangle_privates(size_t start, size_t end,
                            char **exports, size_t nexports) {
    static unsigned long mctr = 0;
    /* Each export must actually be defined by the module. */
    for (size_t e = 0; e < nexports; e++) {
        int found = 0;
        for (size_t i = start; i < end; i++)
            if (strcmp(glyphs[i].name, exports[e]) == 0) { found = 1; break; }
        if (!found) {
            fprintf(stderr, "host: import: module exports '%s' but does not define it\n",
                    exports[e]);
            exit(1);
        }
    }
    for (size_t i = start; i < end; i++) {
        if (name_in(exports, nexports, glyphs[i].name)) continue;   /* exported */
        char mangled[300];
        snprintf(mangled, sizeof mangled, "__mod%lu_%s", mctr++, glyphs[i].name);
        Node *ref = mkvar(mangled);
        for (size_t j = start; j < end; j++)                        /* rewrite refs */
            glyphs[j].body = subst(glyphs[j].body, glyphs[i].name, ref);
        free(glyphs[i].name);
        glyphs[i].name = xstrdup(mangled);
    }
}

/* import("path"): parse the module at `path` and merge its EXPORTED glyphs into
 * the current table. The module is parsed with its own export set and its own
 * (saved/restored) lexer state, so nested imports work; its private glyphs are
 * then isolated by mangle_privates. */
static void do_import(const char *path) {
    /* save the importer's lexer state — we re-point the lexer at the module */
    const char *sP = P; Tok st = curtok; char *ss = curstr;
    size_t sl = curlen; long si = curint;
    /* save the importer's export set; the module collects its own */
    char  *saved_exp[256]; size_t saved_n = cur_nexports;
    memcpy(saved_exp, cur_exports, saved_n * sizeof *cur_exports);
    cur_nexports = 0;

    size_t start = nglyphs;
    char *modsrc = slurp_file(path, NULL);
    P = modsrc;
    advance();
    parse_program();                       /* appends module glyphs; fills cur_exports */
    mangle_privates(start, nglyphs, cur_exports, cur_nexports);

    for (size_t i = 0; i < cur_nexports; i++) free(cur_exports[i]);
    free(modsrc);
    /* restore importer state */
    cur_nexports = saved_n;
    memcpy(cur_exports, saved_exp, saved_n * sizeof *cur_exports);
    P = sP; curtok = st; curstr = ss; curlen = sl; curint = si;
}

/* --------------------------------------------------------------- main --- */

/* ------------------------------------------- load-time unbound check -- */
/* All three engines accept and reject the same programs. native_codegen3
 * rejects an unbound name at compile time, so host does too, at load time,
 * before MAIN runs: a typo on a branch that is never taken used to be a valid
 * program here and a compile error there. The rule is native's: every glyph
 * reachable from MAIN is checked (an unused glyph is not), and a name is bound
 * if it is a lambda parameter in scope, a glyph, or a builtin of ANY engine —
 * so a program that mentions a VM-only builtin (ipc_demo.la) still loads. */
static int is_other_engine_builtin(const char *name) {
    static const char *const names[] = {   /* the VM's and native's, less host's */
        "accept", "bind", "chan_recv", "chan_send", "chmod", "clock_gettime",
        "close", "connect",
        "drm_mode", "dup2", "exec_at", "execv", "execve", "exit", "fill",
        "fork", "getpid", "inb", "inl", "inw", "kill", "listen", "lseek",
        "memcpy", "mkdir", "mount", "open", "outb", "outl", "outw", "peek",
        "pipe", "poke", "poll", "present", "random", "read", "reap", "reapnb",
        "recv", "rename", "rmdir", "send", "set_cr3", "signalfd",
        "sigprocmask", "sleep", "socket", "spawn", "stat", "unlink",
        "waitpid", "write", "yield",
    };
    for (size_t i = 0; i < sizeof names / sizeof names[0]; i++)
        if (strcmp(names[i], name) == 0) return 1;
    return 0;
}

typedef struct Scope { const char *name; const struct Scope *up; } Scope;

static long glyph_index(const char *name) {
    for (size_t i = 0; i < nglyphs; i++)
        if (strcmp(glyphs[i].name, name) == 0) return (long)i;
    return -1;
}

/* Returns the first unbound name in e, or NULL; pushes each glyph e references
 * that is not yet seen onto work[]. */
static const char *scan_unbound(Node *e, const Scope *sc,
                                unsigned char *seen, size_t *work, size_t *nwork) {
    for (;;) {
        check_stack();
        switch (e->t) {
            case N_VAR: {
                for (const Scope *s = sc; s; s = s->up)
                    if (strcmp(s->name, e->s) == 0) return NULL;
                long g = glyph_index(e->s);
                if (g >= 0) {
                    if (!seen[g]) { seen[g] = 1; work[(*nwork)++] = (size_t)g; }
                    return NULL;
                }
                if (is_builtin(e->s) || is_other_engine_builtin(e->s)) return NULL;
                return e->s;
            }
            case N_LAM: { Scope s = { e->s, sc }; return scan_unbound(e->a, &s, seen, work, nwork); }
            case N_APP: {
                const char *u = scan_unbound(e->a, sc, seen, work, nwork);
                if (u) return u;
                e = e->b; continue;
            }
            default: return NULL;
        }
    }
}

static void check_unbound(long main_idx) {
    unsigned char *seen = xmalloc(nglyphs ? nglyphs : 1);
    size_t *work = xmalloc((nglyphs ? nglyphs : 1) * sizeof *work), nwork = 0;
    memset(seen, 0, nglyphs);
    seen[main_idx] = 1; work[nwork++] = (size_t)main_idx;
    while (nwork) {
        size_t g = work[--nwork];
        const char *u = scan_unbound(glyphs[g].body, NULL, seen, work, &nwork);
        if (u) { fprintf(stderr, "host: unbound variable '%s'\n", u); exit(1); }
    }
    free(seen); free(work);
}

int main(int argc, char **argv) {
    gc_stack_base = (uintptr_t)&argc;   /* highest app-stack address; roots live below it */
    {                                   /* arm the recursion guard 512 KB below RLIMIT_STACK */
        struct rlimit rl;
        size_t usable = 8u * 1024 * 1024;   /* default-stack fallback */
        if (getrlimit(RLIMIT_STACK, &rl) == 0 &&
            rl.rlim_cur != RLIM_INFINITY && rl.rlim_cur >= 1024u * 1024)
            usable = (size_t)rl.rlim_cur;
        stack_floor = gc_stack_base - (usable - 512u * 1024);
    }
    const char *path = argc > 1 ? argv[1] : "kernel.la";

    char *src = slurp_file(path, NULL);   /* source is text; NUL-terminated walk is fine */
    P = src;
    advance();
    parse_program();

    Node *main_glyph = lookup_glyph("MAIN");
    if (!main_glyph) { fprintf(stderr, "host: no MAIN glyph found in %s\n", path); return 1; }
    check_unbound(glyph_index("MAIN"));

    eval(main_glyph);
    return 0;
}
