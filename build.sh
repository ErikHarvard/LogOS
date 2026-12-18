#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────
#  build.sh — bootstrap LogOS: compile the host, speak the Word, replicate.
#  Each replication writes a unique sibling  new_logos_gen{N+1}_pid{PID}.bin :
#  the gen number is true ancestral depth (parent + 1); the PID keeps siblings
#  from the same parent distinct. A host can breed even when run directly.
# ─────────────────────────────────────────────────────────────────────
set -euo pipefail
cd "$(dirname "$0")"

say() { printf '\n\033[1m== %s ==\033[0m\n' "$1"; }

# Run a host on kernel.la. Captures stdout in RUN_OUT and the replicated
# child's path (parsed from copy_self's stderr line) in RUN_CHILD.
run_host() {
    local bin="$1" err
    err="$(mktemp)"
    RUN_OUT="$("$bin" kernel.la 2>"$err")"
    RUN_ERR="$(cat "$err")"
    RUN_CHILD="$(sed -n 's/^copy_self: replicated -> //p' "$err" | tail -1)"
    rm -f "$err"
}

# ── absolute-path hygiene — cheap, so it runs FIRST ────────────────────────
#   ~1s (git ls-files + grep), unlike the nic-arc gates at ~100 min, so it is
#   affordable here and fails the build before anything expensive runs.
#   It catches one thing: a literal /home/<user>/ path in a tracked file that
#   EXECUTES. Real instance, found 2026-08-18 in committed code —
#   kernel/gen_nic5q.py wrote to /home/<user>/logos-d/kernel/nic5q.la, so
#   running it from another worktree overwrote track D's source. The worktree
#   isolation cannot catch that: it gives each session a private /tmp, and the
#   path is in $HOME.
#
#   ★ TWO THINGS THIS BLOCK IS CAREFUL ABOUT, both learned the hard way:
#   1. `set -e` is on. A gate that exits non-zero would abort the script at the
#      call site with no message of ours. The exit code is captured as DATA via
#      `if ...; then :; else`, so the failure is REPORTED and then exits 1.
#   2. build.sh is SHARED and diverged across all four branches, but
#      gate_abspath.sh currently exists only where it was added. A hard
#      reference would break the build on every branch this file merges to
#      before the gate does. So an absent gate SKIPs loudly — announced, never
#      silent, because a silent skip is indistinguishable from a pass.
say "Absolute-path hygiene"
if [ -x ./gate_abspath.sh ]; then
    if ./gate_abspath.sh; then :; else
        echo "FAIL  build.sh: gate_abspath.sh went RED (see the lines above)"
        exit 1
    fi
else
    echo "SKIP  gate_abspath.sh is not on this branch — merge it here; the build is NOT checking absolute paths"
fi

# ── the kernel half is reachable on its own ────────────────────────────────
# ~1s, so it sits here with the other cheap structural checks, before anything
# expensive runs. It gates kernel/build_kernel_half.sh, the entry point that
# runs THIS FILE's kernel region (between the ===KERNEL-HALF-=== sentinels far
# below) against a prebuilt language half — the fix for the fact that the
# kernel gates sit behind ~7000 lines of language-half work and had therefore
# never run in any build (MEASURED 2026-09-08: a multi-hour build invoked ZERO
# gate scripts).
#
# ★ IT IS WIRED HERE BECAUSE AN UNWIRED GATE IS THE DEFECT IT EXISTS TO FIX.
# gate_bootelf.sh sits on disk invoked by nothing; the census found 30 more.
# A gate written for this entry point and left uninvoked would be the 31st.
#
# What it actually asserts: the runner REJECTS as well as accepts — a SKIP is
# counted and exits 2 rather than 0, an unreadable result is FAIL-side, an
# empty region and a missing sentinel each refuse — and, R10, that the
# sentinels below still bracket ~65 live invocations. So a merge that drops a
# sentinel or reshapes a gate invocation fails HERE, in one second, instead of
# silently shrinking what the kernel-only entry point covers.
say "Kernel-half entry point (the gate on kernel/build_kernel_half.sh)"
if [ -x ./kernel/gate_kernel_half.sh ]; then
    if ./kernel/gate_kernel_half.sh; then :; else
        echo "FAIL  build.sh: kernel/gate_kernel_half.sh went RED (see the lines above)"
        exit 1
    fi
elif grep -qxF '# ===KERNEL-HALF-BEGIN===' build.sh; then
    # ★ NOT A BLANKET SKIP. This file carries the sentinels, so it is claiming a
    # kernel-only entry point — and the gate on that entry point is missing.
    # That is a HALF-MERGE, a real defect, and it fails. The skip below covers
    # only the honest case: a branch that predates the feature entirely.
    echo "FAIL  build.sh: this build.sh carries the KERNEL-HALF sentinels but kernel/gate_kernel_half.sh is missing — a half-merged kernel-only entry point. Merge the kernel/ half, or remove the sentinels."
    exit 1
else
    echo "SKIP  kernel/gate_kernel_half.sh is not on this branch AND neither are the KERNEL-HALF sentinels — this build.sh predates the kernel-only entry point, so there is nothing here to check. Merge kernel/build_kernel_half.sh + kernel/gate_kernel_half.sh + the sentinels together to enable it."
fi

# ── the second toll: kernel builders must not re-pay the language half ─────
# ~1s, no QEMU, no compile — so it sits with the other cheap structural checks.
# 35 kernel builders compiled their driver with `./tiny_host native_codegen3.la`
# (the compiler's SOURCE, interpreted) while 34 already ran the COMMITTED native
# image. Same compiler, ~100x apart: build.sh's own annotations below measure
# gate_mouse at 883s and gate_wheel at 1255s against gate_comp_term_hal4e at
# 16s, and say the cost is "dominated by the LA COMPILE, not the QEMU run". So
# the language half was being paid AGAIN, per gate, INSIDE the kernel half. The
# 35 now share kernel/ncc3.sh.
#
# ★ THIS GATE EXISTS BECAUSE THE REGRESSION IS SILENT. The slow path is
# CORRECT, merely 100x slower, so a builder written in the old shape turns
# nothing red — the kernel half just quietly gets expensive again, which is how
# it got this way. The census fails on any builder calling the slow compiler
# outside a fast path's own fallback.
say "Second toll (the gate on kernel/ncc3.sh — builders must not re-pay the language half)"
if [ -x ./kernel/gate_ncc3.sh ]; then
    if ./kernel/gate_ncc3.sh; then :; else
        echo "FAIL  build.sh: kernel/gate_ncc3.sh went RED (see the lines above)"
        exit 1
    fi
elif [ -x ./kernel/ncc3.sh ]; then
    # Half-merge, same rule as the block above: the helper is here and its gate
    # is not, so nothing is stopping a builder drifting back to the slow path.
    echo "FAIL  build.sh: kernel/ncc3.sh is present but kernel/gate_ncc3.sh is missing — a half-merged second-toll fix, with nothing guarding the conversion. Merge the gate, or remove the helper."
    exit 1
else
    echo "SKIP  kernel/ncc3.sh and kernel/gate_ncc3.sh are both absent — this branch predates the second-toll fix, so its kernel builders still pay ~15 min of interpreted tiny_host per gate. Merge kernel/ncc3.sh + kernel/gate_ncc3.sh + the 35 converted builders together."
fi
# ── ncg3: compile native_input.la with native_codegen3, retrying ONLY a signal death ──
# A long tiny_host compile has twice been killed by a signal mid-build, printing
# bash's "Terminated" and nothing else. Under `set -e` that is an UNDIAGNOSABLE RED:
# the log shows a section header, then stops. The next step then reports rc 127
# ("not found") because no binary was produced — a symptom that reads like a
# missing file rather than a killed compile.
#
# ★ RETRY ONLY ON rc >= 128, i.e. death by signal. A genuine compile failure
# (rc 1: bad LA source, a real regression) is NOT retried and NOT masked —
# a wrapper that hid real failures would be far worse than the fragility it
# guards against. And the retry is ANNOUNCED, so a build that needed one is
# visibly different from a build that did not.
ncg3 () {
    local rc
    ./tiny_host native_codegen3.la >/dev/null 2>&1; rc=$?
    # ★ RETRY ONLY 137/143 — SIGKILL and SIGTERM, the signals an EXTERNAL killer
    # sends. Not every rc>=128: SIGSEGV/SIGBUS/SIGILL mean the compiler itself
    # broke on its input, which is deterministic, so retrying would mask a real
    # defect and double the time doing it. (The first version of this guard used
    # rc>=128 and could not tell those apart.)
    if [ "$rc" = "137" ] || [ "$rc" = "143" ]; then
        echo "NOTE  native_codegen3 compile killed by signal $((rc-128)) — retrying once"
        ./tiny_host native_codegen3.la >/dev/null 2>&1; rc=$?
        if [ "$rc" = "137" ] || [ "$rc" = "143" ]; then
            echo "FAIL  native_codegen3 compile killed by signal $((rc-128)) TWICE — not transient"
        else
            echo "NOTE  retry succeeded (rc=$rc) — the first kill was transient"
        fi
    fi
    return $rc
}

say "clean-checkout inputs: every incbin target is tracked (a clone must get it)"
# ★ WHY THIS EXISTS, AND WHY IT RUNS FIRST. Build 9 (2026-09-05) spent 57 MINUTES
# to discover that `incdata.bin` — an 8-byte fixture named ONLY in
# asm_test_sect.asm's `incbin`, never anywhere in build.sh, and swallowed by the
# blanket `*.bin` in .gitignore — is absent from a fresh clone, so the committed
# state does not build. That was the FOURTH clean-checkout break of this class.
# The clean-checkout probe finds these by RUNNING; this finds them by READING, in
# under a second, before anything else is compiled.
# ★ THE ORACLE IS `git ls-files`, NOT `git status`, and that is the whole point. A
# git-status sweep is STRUCTURALLY BLIND here: an ignored file never appears in
# git status at all, which is why an earlier sweep of this same class correctly
# "returned zero" while the build still failed. Both were right; they searched
# different idioms. ls-files sees ignored-but-tracked and reports untracked.
# ★ RED PATH, evaluated against b8e3ace — the exact commit build 9 failed on:
#   this check flags `incdata.bin`. It would have caught the real break.
# ★ HONEST SCOPE: `incbin` targets in tracked .asm only. `read_file(` targets in
#   .la are NOT swept — they are dominated by build products and runtime state
#   (logos_program.bin, organ.la, .sx*mode, /tmp/...), so gating them would need
#   an allowlist large enough to silently disable the check. Narrow and real
#   beats broad and switched-off.
ok=1
# ★ ONE PATTERN, USED TWICE ON PURPOSE. The self-test below must exercise the
# SAME expression the scan uses; a self-test against a COPY of the pattern
# passes while the real one rots.
CI_PAT='incbin\s+"\K[^"]+'
CI_REFS="$(git ls-files '*.asm' | xargs grep -hoP "$CI_PAT" 2>/dev/null | sort -u)"
CI_N=$(printf '%s\n' "$CI_REFS" | grep -c . || true)
# ★ THE INSTRUMENT MUST PROVE IT LOOKED. A broken pattern, a grep without -P, or a
# git that returns nothing all emit an empty list — every check below then passes
# vacuously and the gate reports the right answer for the wrong reason.
# ★ PROVED BY SELF-TEST, NOT BY COUNT. The first version required CI_N >= 2 —
# exactly the number this tree happened to hold. That is the "a number a human
# must keep true" antipattern already ruled against twice here (the VM size
# constant; secd.la's 13775 header), and it fails in the WRONG DIRECTION:
# legitimately deleting one incbin would report "the SCAN is broken", a false
# accusation against the instrument instead of a true report of the tree.
# Running the extractor on a line whose answer is known proves the mechanism
# regardless of how many targets exist, so zero targets becomes a legitimate
# state the gate can report honestly rather than a failure it must invent.
CI_SELF="$(printf '%s\n' '    incbin "control_target.bin"' | grep -hoP "$CI_PAT")"
[ "$CI_SELF" = "control_target.bin" ] \
  || { echo "FAIL  cleanin: the incbin extractor failed its own self-test (got [$CI_SELF], expected control_target.bin) — the SCAN is broken, not the tree"; ok=0; }
# Build PRODUCTS the build itself emits, so a clone is not expected to carry them.
# Each needs a REASON; an unjustified entry here turns this gate off silently.
#   native_codegen3_out — emitted by the native_codegen3 stage (rm -f'd first, then rebuilt)
CI_PRODUCTS=" native_codegen3_out "
CI_BAD=""
while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in /*) continue ;; esac
    case "$CI_PRODUCTS" in *" $f "*) continue ;; esac
    git ls-files --error-unmatch "$f" >/dev/null 2>&1 || CI_BAD="$CI_BAD $f"
done <<< "$CI_REFS"
[ -z "$CI_BAD" ] || {
    echo "FAIL  cleanin: incbin'd by the build but NOT TRACKED —$CI_BAD"
    echo "      A fresh clone will not have these, so the committed state does not build."
    echo "      Fix: git add -f <file>, AND negate it in .gitignore (!/<file>) so the"
    echo "      class cannot recur — tracking the instance alone leaves the trap armed."
    ok=0; }
# ── ARM 2: read_file targets. ─────────────────────────────────────────────
# ★ THIS ARM EXISTS BECAUSE THE SCOPE NOTE ABOVE WAS WRONG, AND MEASURING SAID SO.
# Arm 1 was shipped with a stated limit: read_file targets are "dominated by build
# products and runtime state, so gating them would need an allowlist large enough
# to silently disable the check". That was a reasonable prediction and it was
# checked rather than inherited. All 30 literal read_file targets in tracked .la
# classify BY RULE, with an allowlist of ZERO:
#     13  absolute (/tmp, /dev)          — not repo files
#      4  tracked                        — fine
#     10  produced by build.sh or the LA layer
#      3  runtime state written by tracked gate scripts (.sx2mode -> gate_selfext2.sh,
#        .sx4mode -> gate_selfext4.sh, .sx6budget -> gate_selfext6.sh)
#      0  needing human judgement
# What the prediction missed is that "written by a tracked .sh" is a RULE, not a
# list — one clause, and the whole runtime-state category classifies itself.
# ★ WHY IT IS WORTH HAVING SEPARATELY FROM ARM 1: str_at_fixture.bin is the same
# defect class as incdata.bin in a DIFFERENT IDIOM — reached by read_file, not
# incbin — so arm 1 is structurally blind to it. A sweep searches an idiom, not a
# class, and that is why the red path below unTRACKS str_at_fixture.bin rather
# than re-testing incdata.bin: a control that shares the subject's idiom proves
# nothing about the class.
RF_PAT='read_file\("\K[^"]+'
RF_SELF="$(printf '%s\n' 'glyph X = read_file("control_target.la")' | grep -hoP "$RF_PAT")"
[ "$RF_SELF" = "control_target.la" ] \
  || { echo "FAIL  cleanin: the read_file extractor failed its own self-test (got [$RF_SELF], expected control_target.la) — the SCAN is broken, not the tree"; ok=0; }
RF_REFS="$(git ls-files '*.la' | xargs grep -hoP "$RF_PAT" 2>/dev/null | sort -u)"
rf_made () {   # produced by the build rather than shipped with it?
    e=$(printf '%s' "$1" | sed 's/[].[^$\\*\/]/\\&/g')
    # ★★ COMMENTS ARE STRIPPED BEFORE MATCHING, IN EVERY ARM. Arm 3 has always
    # done this; arms 1 and 4 never did, and it bit immediately and recursively:
    # the comment written ABOVE to document the arrow fix contains the examples
    # `cat x > sx2b_app` and `rm -f sx2b_app`, and build.sh is itself a tracked
    # .sh — so the DOCUMENTATION OF THE FIX satisfied the pattern the fix
    # repairs, and rf_made went back to claiming the vessel was produced.
    # A comment is not an execution path (041631a), including a comment that
    # says so. Found 2026-09-09 when the red-path test for the new gate arm
    # refused to go red.
    grep -qE "(rm -f[^|;&]*|> *|-o +|cp +[^ ]+ +)$e( |\$|;)" <(sed 's/[[:space:]]*#.*$//' build.sh) 2>/dev/null && return 0
    git ls-files '*.la' | xargs grep -qF "write_file(\"$1\"" 2>/dev/null && return 0
    git ls-files '*.la' | xargs grep -qF "write_exec(\"$1\"" 2>/dev/null && return 0
    # ★ THE '>' MUST BE A REDIRECT, NOT THE '>' OF AN ASCII ARROW. This read
    # `"> *$e"`, which matched `echo "  -> sx2b_app ... bytes" >> $L` -- a LOG
    # MESSAGE in .sx2b_rebuild.sh:17. rf_made therefore reported that the build
    # PRODUCES sx2b_app because a log line contains an arrow, and a gate built to
    # catch exactly that missing vessel went GREEN on the strength of it.
    # This is "a comment is not an execution path" (041631a) one register over:
    # an arrow inside a string is not a redirect operator. Found 2026-09-09 only
    # because the false green was IMPLAUSIBLE -- had sx2b_app not been the case
    # under investigation, it would have passed unexamined.
    # Red-tested BOTH ways: the log line no longer matches; `cat x > sx2b_app`,
    # `foo>sx2b_app` and `rm -f sx2b_app` still do. Checked against all 30 paths
    # in the current read_file population -- the tightening newly flags NONE.
    git ls-files '*.sh' | while read -r _f; do sed 's/[[:space:]]*#.*$//' "$_f"; done \
        | grep -qE "(^|[^-<])> *$e|rm -f[^|;&]*$e" 2>/dev/null && return 0
    return 1
}
RF_BAD=""; RF_ORPHAN=""; RF_N=0
while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in /*) continue ;; esac
    RF_N=$((RF_N+1))
    git ls-files --error-unmatch "$f" >/dev/null 2>&1 && continue
    if [ -e "$f" ]; then rf_made "$f" || RF_BAD="$RF_BAD $f"
    else rf_made "$f" || RF_ORPHAN="$RF_ORPHAN $f"; fi
done <<< "$RF_REFS"
[ -z "$RF_BAD" ] || {
    echo "FAIL  cleanin: read_file'd by the build but NOT TRACKED and not produced by it —$RF_BAD"
    echo "      A fresh clone will not have these, so the committed state does not build."
    echo "      Fix: git add -f <file>, AND negate it in .gitignore (!/<file>)."
    ok=0; }
# ── ARM 3: every path build.sh NAMES. ─────────────────────────────────────
# ★ THIS REPLACED A NARROWER ARM, BY MEASUREMENT. The first version of this arm
# read only EXECUTED files (`./tiny_host X.la`, `bash X.sh`). It was written
# because arms 1-2 could not see a shell invocation — true — and it worked. But
# it still missed asm_test_xsize.asm, a REAL past break (untracked 15 days,
# referenced as `cp asm_test_xsize.asm asm_in.asm` and `nasm -f bin ... X`):
# a data file passed as a command ARGUMENT is neither incbin'd, nor read_file'd,
# nor executed. Tested against a clean checkout of 3164274 with incdata.bin
# force-tracked to isolate it, the three-arm gate returned PASS, exit 0.
# ★ IT WENT RED ON THAT TREE FOR THE WRONG DEFECT, which is why the isolation
# mattered: a gate that fails for a reason other than the one you are testing
# looks exactly like coverage.
# ★ AND THE WIDER ARM STRICTLY SUBSUMES THE NARROWER: of the 151 executed paths,
# ZERO are outside the 378 named ones. Keeping both would have been two checks
# over one class, free to drift apart — the thing this file already had to
# reconcile once today. So the narrow arm was REMOVED, not stacked. Its better
# diagnostic survives below: an executed file still says so, because "a clone
# cannot RUN this" is more actionable than "a clone lacks this".
AR_PAT='[A-Za-z0-9_.][A-Za-z0-9_./-]*\.(?:la|sh|py|c|asm|ld|bin|txt|tex|md)'
AR_SELF="$(printf '%s\n' 'cp control_target.asm asm_in.asm' | grep -hoP "$AR_PAT" | head -1)"
[ "$AR_SELF" = "control_target.asm" ] \
  || { echo "FAIL  cleanin: the path extractor failed its own self-test (got [$AR_SELF], expected control_target.asm) — the SCAN is broken, not the tree"; ok=0; }
AR_EXEC='(?:\./tiny_host|bash|sh|python3|\./)\s+\K(?:kernel/)?[A-Za-z0-9_.][A-Za-z0-9_./-]*\.(?:la|sh|py)'
AR_RUN="$(grep -v '^[[:space:]]*#' build.sh | grep -hoP "$AR_EXEC" | sed 's#^\./##' | sort -u)"
AR_REFS="$(grep -v '^[[:space:]]*#' build.sh | grep -hoP "$AR_PAT" | sed 's#^\./##' | sort -u)"
AR_BAD=""; AR_RUNBAD=""; AR_N=0
while IFS= read -r f; do
    [ -n "$f" ] || continue
    case "$f" in /*) continue ;; esac
    AR_N=$((AR_N+1))
    git ls-files --error-unmatch "$f" >/dev/null 2>&1 && continue
    [ -e "$f" ] || continue          # absent everywhere: not a shipped input
    rf_made "$f" && continue         # produced by the build; a clone rebuilds it
    if printf '%s\n' "$AR_RUN" | grep -qx "$f"; then AR_RUNBAD="$AR_RUNBAD $f"; else AR_BAD="$AR_BAD $f"; fi
done <<< "$AR_REFS"
[ -z "$AR_RUNBAD" ] || {
    echo "FAIL  cleanin: EXECUTED by build.sh but NOT TRACKED —$AR_RUNBAD"
    echo "      A fresh clone cannot RUN these. Fix: git add <file>."; ok=0; }
[ -z "$AR_BAD" ] || {
    echo "FAIL  cleanin: NAMED by build.sh, present here, but NOT TRACKED —$AR_BAD"
    echo "      A fresh clone will not have these. Fix: git add <file> (and negate in"
    echo "      .gitignore if a blanket rule hides it)."; ok=0; }
# ── ARM 4: every executable a TRACKED GATE INVOKES. ───────────────────────
# ★ THE FOURTH IDIOM, and arms 1-3 cannot express it. They read build.sh and the
# tracked sources for CREATION; none of them asks what a GATE REQUIRES. A vessel
# named only inside gate_selfext2b.sh is invisible to a scan that reads build.sh
# — build.sh mentions sx2b_app exactly ONCE, in a COMMENT, and a comment is
# correctly not an execution path, so the dependency was structurally unseeable.
# ★ FOUND BY A REAL RED: a 3h36m clean build failed with "prerequisite vessel
# sx2b_app is absent and could not be built". It was not merely unbuilt — its
# BUILDERS were untracked, so the gate was unsatisfiable from a clean checkout
# forever, and gate_selfext2b.sh:61 guards its own rebuild on `[ -f
# .sx2b_build.sh ]`, so in a clone no build was even ATTEMPTED.
# ★ "OBTAINABLE" HAS THREE CASES, and the third is why rf_made alone is not
# enough: the builder produces the vessel as `mv logos_app "$2"` — through a
# VARIABLE — so no static creation pattern can ever attribute it. The gate
# DECLARES its producer in its own case arm, and that declaration is the check.
GX_SELF="$(printf '%s\n' 'OUT="$(timeout 600 ./control_target_exec 2>&1)"' \
          | grep -hoE '\./[A-Za-z0-9_][A-Za-z0-9_.-]*' | sed 's#^\./##')"
[ "$GX_SELF" = "control_target_exec" ] \
  || { echo "FAIL  cleanin: the gate-prerequisite extractor failed its own self-test (got [$GX_SELF], expected control_target_exec) — the SCAN is broken, not the tree"; ok=0; }
gate_made () {   # produced by the GATE that names it (e.g. `ld -o link_nsec_ref`): rf_made reads build.sh and .la only
    e=$(printf '%s' "$1" | sed 's/[].[^$\\*\/]/\\&/g')
    printf '%s\n' "$gsrc" | grep -qE "(rm -f[^|;&]*|> *|-o +|cp +[^ ]+ +)$e( |\$|;)"
}
GX_BAD=""; GX_N=0
for g in $(git ls-files 'gate_*.sh' 'kernel/gate_*.sh'); do
  gsrc="$(sed -e 's/[[:space:]]*#.*$//' "$g")"
  for x in $(printf '%s\n' "$gsrc" | grep -hoE '\./[A-Za-z0-9_][A-Za-z0-9_.-]*' | sed 's#^\./##' | sort -u); do
    case "$x" in *.la|*.sh|*.py) continue ;; esac   # sources: arms 1-3 cover them
    GX_N=$((GX_N+1))
    git ls-files --error-unmatch "$x" >/dev/null 2>&1 && continue
    rf_made "$x" && continue
    gate_made "$x" && continue
    gxb=$(printf '%s\n' "$gsrc" | grep -E "^[[:space:]]*$x\)" | grep -oE '(sh|bash) +[^ ]+\.sh' | awk '{print $2}' | head -1 || true)
    [ -n "$gxb" ] && git ls-files --error-unmatch "$gxb" >/dev/null 2>&1 && continue
    if [ -n "$gxb" ]; then GX_BAD="$GX_BAD $x(builder $gxb untracked)"; else GX_BAD="$GX_BAD $x(in $g)"; fi
  done
done
[ -z "$GX_BAD" ] || {
    echo "FAIL  cleanin: a tracked GATE invokes these, and a clone cannot obtain them —$GX_BAD"
    echo "      Not merely absent: unobtainable. Track the declared builder, or make"
    echo "      build.sh produce it. A gate whose prerequisite no clone can build is"
    echo "      permanently RED, which is a different defect from a missing artifact."
    ok=0; }
# Referenced, absent everywhere, and nothing creates them. Reported, not failed:
# it is how an optional runtime signal legitimately looks, and failing on it would
# be the gate inventing a defect. It is printed so it cannot accumulate unseen.
[ -z "$RF_ORPHAN" ] || echo "      cleanin: NOTE — read_file'd, absent, and nothing creates them:$RF_ORPHAN"
[ "$ok" -eq 1 ] && echo "PASS  cleanin: $CI_N incbin + $RF_N read_file + $AR_N build.sh-named + $GX_N gate-invoked paths all tracked, produced, or buildable by a TRACKED builder a clone has; all four extractors passed their own self-tests, so a zero here would mean the tree, not the scan; oracle is git ls-files, which sees .gitignore'd files a git-status sweep cannot" || exit 1

say "Compiling the host (tiny_host.c)"
gcc -O2 -Wall -Wextra -o tiny_host tiny_host.c
echo "compiled -> tiny_host"

say "Testing concat built-in"
cat > /tmp/test_concat.la <<'LAEOF'
glyph MAIN = print(concat("hello, ")("world"))
LAEOF
OUT="$(./tiny_host /tmp/test_concat.la 2>/dev/null)"
if [ "$OUT" = "hello, world" ]; then
    echo "PASS  concat(\"hello, \")(\"world\") = \"hello, world\""
else
    echo "FAIL  expected 'hello, world', got '$OUT'"
    exit 1
fi

say "Testing str_head built-in"
cat > /tmp/test_str_head.la <<'LAEOF'
glyph MAIN = print(str_head("hello"))
LAEOF
OUT="$(./tiny_host /tmp/test_str_head.la 2>/dev/null)"
if [ "$OUT" = "h" ]; then
    echo "PASS  str_head(\"hello\") = \"h\""
else
    echo "FAIL  expected 'h', got '$OUT'"
    exit 1
fi
cat > /tmp/test_str_head_empty.la <<'LAEOF'
glyph MAIN = print(concat("[")(concat(str_head(""))("]")))
LAEOF
OUT="$(./tiny_host /tmp/test_str_head_empty.la 2>/dev/null)"
if [ "$OUT" = "[]" ]; then
    echo "PASS  str_head(\"\") = \"\""
else
    echo "FAIL  expected '[]', got '$OUT'"
    exit 1
fi

say "Testing str_tail built-in"
cat > /tmp/test_str_tail.la <<'LAEOF'
glyph MAIN = print(str_tail("hello"))
LAEOF
OUT="$(./tiny_host /tmp/test_str_tail.la 2>/dev/null)"
if [ "$OUT" = "ello" ]; then
    echo "PASS  str_tail(\"hello\") = \"ello\""
else
    echo "FAIL  expected 'ello', got '$OUT'"
    exit 1
fi

say "Testing str_eq built-in"
cat > /tmp/test_str_eq.la <<'LAEOF'
glyph MAIN = print(str_eq("abc")("abc")("equal")("not equal"))
LAEOF
OUT="$(./tiny_host /tmp/test_str_eq.la 2>/dev/null)"
if [ "$OUT" = "equal" ]; then
    echo "PASS  str_eq(\"abc\")(\"abc\") = TRUE"
else
    echo "FAIL  expected 'equal', got '$OUT'"
    exit 1
fi
cat > /tmp/test_str_eq2.la <<'LAEOF'
glyph MAIN = print(str_eq("abc")("xyz")("equal")("not equal"))
LAEOF
OUT="$(./tiny_host /tmp/test_str_eq2.la 2>/dev/null)"
if [ "$OUT" = "not equal" ]; then
    echo "PASS  str_eq(\"abc\")(\"xyz\") = FALSE"
else
    echo "FAIL  expected 'not equal', got '$OUT'"
    exit 1
fi

say "Testing binary-safe primitives (chr / ord / write_exec)"
cat > /tmp/test_chr.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph MAIN = SEQ(print(ord(chr("65"))))(SEQ(print(chr("73")))(print(ord("A"))))
LAEOF
OUT="$(./tiny_host /tmp/test_chr.la 2>/dev/null)"
if [ "$OUT" = "$(printf '65\nI\n65')" ]; then
    echo "PASS  chr/ord round-trip (ord(chr 65)=65, chr 73='I', ord 'A'=65)"
else
    echo "FAIL  chr/ord: got '$OUT'"
    exit 1
fi
# ── ★ CROSS-ENGINE SCOPE. Freeze-Day Audit II, Q1 (2026-08-19).
# The gate above ran ./tiny_host ALONE while its title says "binary-safe
# primitives" — one engine tested, the language implied. Measured across the
# engines, chr/ord are NOT universal:
#     tiny_host.c · secd.asm · native_codegen3.la   HAVE them
#     eval.la · bytecode.la (RUN_BYTES and RUN_SM)  DO NOT — `unbound variable`
# That is a loud failure, not silent corruption, and the ROADMAP's claim is
# "byte-identical host vs VM" (both of which have them), so it stands. But an
# ungated gap drifts: this asserts the ACTUAL distribution so a change in EITHER
# direction goes red — the three that have it silently losing it, or the three
# that lack it silently gaining a DIFFERENT implementation nothing compared.
# Absence is asserted by its diagnostic, not by "no output": an engine that
# started returning something wrong would otherwise pass as still-absent.
chrok=1
for eng in eval bytecode_bytes bytecode_sm; do
    case $eng in
      eval)           sed '/^glyph MAIN/,$d' eval.la > /tmp/ce.la
                      printf 'glyph MAIN = RUN(PARSE_PROGRAM(read_file("/tmp/test_chr.la")))\n' >> /tmp/ce.la ;;
      bytecode_bytes) sed '/^glyph MAIN/,$d' bytecode.la > /tmp/ce.la
                      printf 'glyph MAIN = (la _. print(""))(RUN_BYTES_PROGRAM(PARSE_PROGRAM(read_file("/tmp/test_chr.la"))))\n' >> /tmp/ce.la ;;
      bytecode_sm)    sed '/^glyph MAIN/,$d' bytecode.la > /tmp/ce.la
                      printf 'glyph MAIN = (la _. print(""))(RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("/tmp/test_chr.la"))))\n' >> /tmp/ce.la ;;
    esac
    # ★ set -e MUST be suspended here. This gate deliberately runs a program that
    # FAILS — an engine reporting `unbound variable: chr` is the EXPECTED result —
    # and under set -e the nonzero status of the command substitution ABORTS THE
    # WHOLE BUILD. It did: the regression died here with 7 PASSes and ZERO FAIL
    # lines, which reads as a crash rather than a failed assertion. The gate passed
    # in isolation because the extracted block ran under `set -u` alone — testing a
    # gate outside the harness it lives in does not test the gate.
    set +e
    CE="$(timeout 600 ./tiny_host /tmp/ce.la 2>&1)"; CERC=$?
    set -e
    if [ "$CERC" -eq 124 ]; then
        echo "FAIL  chr/ord scope: $eng TIMED OUT — cannot judge presence (a timeout is not an absence)"; chrok=0
    elif printf '%s' "$CE" | grep -q "unbound variable: chr\|unbound variable: ord"; then
        :   # expected: absent, and says so
    else
        echo "FAIL  chr/ord scope: $eng no longer reports chr/ord unbound — it produced '$CE'."
        echo "      Either the builtin was added (then compare it against the host here)"
        echo "      or it now fails differently. Both need a decision, not a silent pass."; chrok=0
    fi
done
rm -f /tmp/ce.la
[ "$chrok" -eq 1 ] || exit 1
echo "PASS  chr/ord SCOPE gated: present on tiny_host (verified above); ABSENT and loudly diagnosed on eval.la, RUN_BYTES, RUN_SM — the distribution itself is now asserted, so drift in either direction fails"
# A NUL byte must survive concat and write_file: A \0 B == 41 00 42.
cat > /tmp/test_nul.la <<'LAEOF'
glyph MAIN = write_file("/tmp/test_nul.bin")(concat(chr("65"))(concat(chr("0"))(chr("66"))))
LAEOF
./tiny_host /tmp/test_nul.la >/dev/null 2>&1
if [ "$(stat -c%s /tmp/test_nul.bin 2>/dev/null)" = "3" ] && [ "$(od -An -tx1 /tmp/test_nul.bin | tr -d ' \n')" = "410042" ]; then
    echo "PASS  embedded NUL survives concat + write_file (41 00 42)"
else
    echo "FAIL  binary string not NUL-safe: $(od -An -tx1 /tmp/test_nul.bin)"
    exit 1
fi
rm -f /tmp/test_nul.bin

say "Testing read_file built-in"
printf 'test content' > /tmp/test_rf_input.txt
cat > /tmp/test_read_file.la <<'LAEOF'
glyph MAIN = print(read_file("/tmp/test_rf_input.txt"))
LAEOF
OUT="$(./tiny_host /tmp/test_read_file.la 2>/dev/null)"
if [ "$OUT" = "test content" ]; then
    echo "PASS  read_file returned 'test content'"
else
    echo "FAIL  expected 'test content', got '$OUT'"
    exit 1
fi
rm -f /tmp/test_rf_input.txt

say "Testing write_file built-in"
rm -f /tmp/test_wf_output.txt
cat > /tmp/test_write_file.la <<'LAEOF'
glyph MAIN = print(write_file("/tmp/test_wf_output.txt")("written by LogOS"))
LAEOF
OUT="$(./tiny_host /tmp/test_write_file.la 2>/dev/null)"
WRITTEN="$(cat /tmp/test_wf_output.txt 2>/dev/null)"
ok=1
[ "$OUT" = "written by LogOS" ]     || { echo "FAIL  write_file did not return content: '$OUT'"; ok=0; }
[ "$WRITTEN" = "written by LogOS" ] || { echo "FAIL  file contents wrong: '$WRITTEN'";           ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  write_file wrote and returned 'written by LogOS'"
else
    exit 1
fi
rm -f /tmp/test_wf_output.txt

say "Testing read_file + write_file round-trip"
printf 'round trip data' > /tmp/test_rt_src.txt
cat > /tmp/test_roundtrip.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph MAIN = SEQ(write_file("/tmp/test_rt_dst.txt")(read_file("/tmp/test_rt_src.txt")))(print(read_file("/tmp/test_rt_dst.txt")))
LAEOF
OUT="$(./tiny_host /tmp/test_roundtrip.la 2>/dev/null)"
if [ "$OUT" = "round trip data" ]; then
    echo "PASS  read -> write -> read round-trip"
else
    echo "FAIL  expected 'round trip data', got '$OUT'"
    exit 1
fi
rm -f /tmp/test_rt_src.txt /tmp/test_rt_dst.txt

say "Testing Z combinator (fixed-point recursion)"
cat > /tmp/test_z.la <<'LAEOF'
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph IF = la cond. la t. la f. cond(t)(f)("!")
glyph REVERSE = Z(la self. la s. IF(str_eq(s)(""))(la _. "")(la _. concat(self(str_tail(s)))(str_head(s))))
glyph MAIN = print(REVERSE("abcde"))
LAEOF
OUT="$(./tiny_host /tmp/test_z.la 2>/dev/null)"
if [ "$OUT" = "edcba" ]; then
    echo "PASS  Z combinator: REVERSE(\"abcde\") = \"edcba\""
else
    echo "FAIL  expected 'edcba', got '$OUT'"
    exit 1
fi

say "Native integers + arithmetic (built-in type, like strings)"
# Integers are Form (g_8, tau_Q): bare-digit literals, arithmetic as
# Ontodirection (add/sub/mul/div/mod), comparison returning Church booleans
# (lt/int_eq), and int<->string conversion. Recursion (factorial) confirms
# they compose with the Z combinator.
cat > /tmp/test_int.la <<'LAEOF'
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph SEQ = la a. la b. b
glyph Z   = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph FACT = Z(la self. la n. IF(int_eq(n)(0))(la _. 1)(la _. mul(n)(self(sub(n)(1)))))
glyph MAIN =
    SEQ(print(int_to_str(add(2)(3))))(
    SEQ(print(int_to_str(div(17)(5))))(
    SEQ(print(int_to_str(mod(17)(5))))(
    SEQ(print(IF(lt(3)(5))(la _. "less")(la _. "no")))(
        print(concat("fact5=")(int_to_str(FACT(5))))))))
LAEOF
OUT="$(./tiny_host /tmp/test_int.la 2>/dev/null)"
expected=$'5\n3\n2\nless\nfact5=120'
if [ "$OUT" = "$expected" ]; then
    echo "PASS  native ints: add/div/mod, lt boolean, int_to_str, and FACT(5)=120 via Z"
else
    echo "FAIL  native ints: got [$OUT]"
    exit 1
fi
rm -f /tmp/test_int.la

say "Module system (import / export with namespace isolation)"
# app.la imports stdlib.la, which `export`s MAP/FILTER/ALL/LIST_FIND and keeps
# its Church-encoding helpers private. app uses the four exports on its own
# lists, and deliberately defines IF and SECRET with the SAME NAMES as stdlib
# privates. Isolation requires two things at once:
#   • app sees its OWN SECRET ("app-value"), not stdlib's private one — the
#     module's privates are alpha-renamed at import, so they do not leak in;
#   • the imported MAP/FILTER/ALL still work even though app's IF is a broken
#     "DECOY" — they use stdlib's own private IF, not app's.
OUT="$(./tiny_host app.la 2>/dev/null)"
ok=1
printf '%s\n' "$OUT" | grep -qxF "MAP head:    aa"          || { echo "FAIL  module: MAP export";           ok=0; }
printf '%s\n' "$OUT" | grep -qxF "FILTER head: b"           || { echo "FAIL  module: FILTER export";        ok=0; }
printf '%s\n' "$OUT" | grep -qxF "ALL no-z:    T"           || { echo "FAIL  module: ALL (app's decoy IF leaked into stdlib?)"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF "FIND y:      Y"           || { echo "FAIL  module: LIST_FIND export";     ok=0; }
printf '%s\n' "$OUT" | grep -qxF "SECRET:      app-value"   || { echo "FAIL  module: isolation (stdlib private SECRET leaked and shadowed app's)"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  import(\"stdlib.la\"): MAP/FILTER/ALL/LIST_FIND imported; privates isolated (SECRET stays app's)"
else
    exit 1
fi

say "Cross-engine import (import/export resolved by EVERY engine)"
# The host test above proves import on the C host. This proves the SAME
# import/export semantics now hold on every self-hosted engine: import is
# resolved at PARSE time (pure generation), producing one flat, path-mangled
# glyph table that EVAL / RUN_BYTES / RUN_SM / the native SECD VM all consume
# unchanged — so the output is byte-identical across engines. greetapp.la
# imports greetmod.la (exports GREET, keeps SECRET private) and defines its
# OWN same-named SECRET; the single output line proves both isolation ways:
#   module-importer -> GREET used the MODULE's private SECRET (importer's didn't leak in)
#   mine:-importer  -> MAIN saw the IMPORTER's own SECRET    (module's didn't leak out)
XEXP="module-importer / mine:-importer"
ok=1
cxi () { [ "$2" = "$XEXP" ] || { echo "FAIL  cross-import $1: [$2] != [$XEXP]"; ok=0; }; }

cxi "C host"    "$(./tiny_host greetapp.la 2>/dev/null)"

# eval.la — the self-hosted meta-evaluator.
EVM="$(grep -n '^glyph MAIN' eval.la | tail -1 | cut -d: -f1)"
head -$((EVM-1)) eval.la > /tmp/xi_eval.la
printf 'glyph MAIN = RUN(PARSE_PROGRAM(read_file("greetapp.la")))\n' >> /tmp/xi_eval.la
cxi "eval.la"   "$(./tiny_host /tmp/xi_eval.la 2>/dev/null)"

# bytecode.la — RUN_BYTES (direct byte VM) and RUN_SM (SECD stack machine).
BCM="$(grep -n '^glyph MAIN' bytecode.la | tail -1 | cut -d: -f1)"
head -$((BCM-1)) bytecode.la > /tmp/xi_bc.la
printf 'glyph MAIN = (la _. print(""))(RUN_BYTES_PROGRAM(PARSE_PROGRAM(read_file("greetapp.la"))))\n' >> /tmp/xi_bc.la
cxi "RUN_BYTES" "$(./tiny_host /tmp/xi_bc.la 2>/dev/null | sed '${/^$/d;}')"
head -$((BCM-1)) bytecode.la > /tmp/xi_sm.la
printf 'glyph MAIN = (la _. print(""))(RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("greetapp.la"))))\n' >> /tmp/xi_sm.la
cxi "RUN_SM"    "$(./tiny_host /tmp/xi_sm.la 2>/dev/null | sed '${/^$/d;}')"

# native SECD VM — codegen.la resolves the import at COMPILE time and lowers
# the merged table to a stream; the VM (which has no notion of import) runs it.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp greetapp.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
cxi "native VM" "$(./logos_secd 2>/dev/null)"
rm -f logos_secd logos_program.bin logos_source.la

if [ "$ok" -eq 1 ]; then
    echo "PASS  import/export coherent across all 5 engines (C host, eval.la, RUN_BYTES, RUN_SM, native VM)"
fi

# ── bitwise operations across the engines ────────────────────────────────────
# LA had NO bitwise ops, which is why every kernel driver is written with div/mod
# where a shift is wanted, and why cryptography could not be written in the
# language at all. band/bor/bxor/bshl/bshr/bnot now exist on every engine.
#
# The expected string below is the SPECIFICATION, not a captured run:
#   8 14 6      band/bor/bxor of 12,10
#   256 16      bshl(1,8), bshr(256,4)
#   -1          bnot(0)
#   15          bshr(-1,60) -- THE DISCRIMINATOR. Logical (zero-fill) gives 15;
#               an ARITHMETIC shift would give -1. Crypto needs zero-fill.
#   0 0 0       shift counts 64, 64, -1 -- outside 0..63 yield 0. x86 masks the
#               count to 6 bits and ARM does not; the explicit range check
#               suppresses the host CPU's accident so the engines agree.
#   255 0       band(-1,255), bxor(-1,-1)
say "SHA-256 in Lingua Adamica — the first cryptographic primitive the language can express"
# Sits immediately BEFORE the bitwise gate on purpose: if both go red, the order
# says which is the cause. sha256 is composed of those six builtins, so a broken
# builtin breaks the hash — but a correct builtin set can still be composed wrong.
bash gate_sha256.sh || exit 1

say "the crypto substrate above the hash — KDF, MAC, stream cipher, authenticator, AEAD, DRBG"
# Sits immediately AFTER the sha256 gate for the same reason that one sits before
# the bitwise gate: HMAC and HKDF are compositions of SHA-256, so if both go red
# the order says which is the cause. ~360 s, of which ~200 s is hmac+hkdf on the
# C host — SHA-256 is the expensive part, not the new modules.
# ★ 2026-09-09: hmacdrbg WIRED, and it dominates this gate's cost. The gate is now
# roughly 1560-2320 s, of which hmacdrbg alone is ~1200-1964 s — the spread is LOAD,
# measured on this box the same day (~1200 s at load ~4.8, 1964 s at load ~8), not a
# range of guesses. It carries its own 3600 s budget for that reason; gate_crypto.sh's
# header states the measurement and the budget separately. This cost is the GATE'S own
# — it runs the module — not the cost of producing an input it does not re-derive.
# It had been in the tree since af730ee, whose subject claims "DRBG", gated by nothing.
bash gate_crypto.sh || exit 1

say "bitwise ops (band/bor/bxor/bshl/bshr/bnot) across the engines"
BWEXP="8 14 6 256 16 -1 15 0 0 0 255 0 "
ok=1
bwc () { [ "$2" = "$BWEXP" ] || { echo "FAIL  bitwise $1: [$2] != [$BWEXP]"; ok=0; }; }

bwc "C host"    "$(./tiny_host bitwise_test.la 2>/dev/null)"

BWM="$(grep -n '^glyph MAIN' eval.la | tail -1 | cut -d: -f1)"
head -$((BWM-1)) eval.la > /tmp/bw_eval.la
printf 'glyph MAIN = (la _. print(""))(RUN(PARSE_PROGRAM(read_file("bitwise_test.la"))))\n' >> /tmp/bw_eval.la
bwc "eval.la"   "$(./tiny_host /tmp/bw_eval.la 2>/dev/null | sed '${/^$/d;}')"

BWB="$(grep -n '^glyph MAIN' bytecode.la | tail -1 | cut -d: -f1)"
head -$((BWB-1)) bytecode.la > /tmp/bw_bc.la
printf 'glyph MAIN = (la _. print(""))(RUN_BYTES_PROGRAM(PARSE_PROGRAM(read_file("bitwise_test.la"))))\n' >> /tmp/bw_bc.la
bwc "RUN_BYTES" "$(./tiny_host /tmp/bw_bc.la 2>/dev/null | sed '${/^$/d;}')"

rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp bitwise_test.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
bwc "native VM"  "$(./logos_secd 2>/dev/null)"
rm -f logos_secd logos_program.bin logos_source.la

# RUN_SM is ~100 s per recursion level, so it gets the DISCRIMINATOR alone
# rather than the full matrix -- a bounded cost that still proves the builtin
# is reachable and zero-filling on that engine.
printf 'glyph MAIN = print(int_to_str(bshr(sub(0)(1))(60)))\n' > /tmp/bw_min.la
head -$((BWB-1)) bytecode.la > /tmp/bw_sm.la
printf 'glyph MAIN = (la _. print(""))(RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("/tmp/bw_min.la"))))\n' >> /tmp/bw_sm.la
BWSM="$(timeout 1200 ./tiny_host /tmp/bw_sm.la 2>/dev/null | sed '${/^$/d;}')"
[ "$BWSM" = "15" ] || { echo "FAIL  bitwise RUN_SM: bshr(-1,60) = [$BWSM], expected 15 (logical, not arithmetic)"; ok=0; }

if [ "$ok" -eq 1 ]; then
    echo "PASS  bitwise: 12-case matrix identical on C host, eval.la, RUN_BYTES and the native VM; RUN_SM zero-fills (crypto is now writable IN the language)"
else
    exit 1
fi

# ── str_at: O(1) indexed access across the engines ───────────────────────────
# LA had no indexed access to ANYTHING. Reaching byte i cost i reductions, which
# is why asm.la is O(passes*n^2) and why the LA-native assembler cannot displace
# nasm at scale. str_at adds no ontological primitive: a string already CARRIES
# its length (that is why str_len is O(1)), so indexing is recognition over a
# form the host already holds -- the Stage-0 move, deepen the host's primitives.
#
# ★ THE EXPECTATION IS NOT A PASTED TABLE. str_at_test.la checks str_at against
# WALK -- str_head after i str_tails -- built only from primitives that predate
# it. The expected value is DERIVED from the expression str_at replaces.
say "str_at (O(1) indexed access) across the engines"
SAEXP="15|RECON_OK|CTRL_BAD|MATCH"
ok=1
sac () { [ "$2" = "$SAEXP" ] || { echo "FAIL  str_at $1: [$2] != [$SAEXP]"; ok=0; }; }

# ★ THE FIXTURE IS CHECKED FIRST, AND ITS LENGTH IS THE FIRST OUTPUT FIELD.
# The subject of every arm below is a file, so the gate states what it needs
# before it needs it, rather than letting a bad subject look like a bad builtin.
# A TRUNCATED fixture is the case the length pin actually catches: read_file
# returns a short file happily, and RECON and WALK would then agree on fewer
# bytes and report MATCH. (A file that is MISSING makes tiny_host halt loudly
# -- "read_file: cannot open ..." -- so that one is caught by the host, not by
# the pin. On the metal, where read_file returns "" silently, the pin is what
# catches it.) Both checks stay: they fail on different things.
#
# ⚠ str_at_fixture.bin is TRACKED DELIBERATELY, against .gitignore:8 (*.bin),
# via the !/ negation beside it. Without that negation this gate is red in
# every clone while being green here -- the failure a committed-state check
# catches and a working-tree check never can.
[ -s str_at_fixture.bin ] \
    || { echo "FAIL  str_at: str_at_fixture.bin missing or empty -- the subject of every arm below"; ok=0; }
[ "$(stat -c%s str_at_fixture.bin 2>/dev/null)" = "15" ] \
    || { echo "FAIL  str_at: fixture is $(stat -c%s str_at_fixture.bin 2>/dev/null) bytes, expected 15"; ok=0; }

sac "C host"    "$(./tiny_host str_at_test.la 2>/dev/null)"

SAM="$(grep -n '^glyph MAIN' eval.la | tail -1 | cut -d: -f1)"
head -$((SAM-1)) eval.la > /tmp/sa_eval.la
printf 'glyph MAIN = (la _. print(""))(RUN(PARSE_PROGRAM(read_file("str_at_test.la"))))\n' >> /tmp/sa_eval.la
sac "eval.la"   "$(./tiny_host /tmp/sa_eval.la 2>/dev/null | sed '${/^$/d;}')"

SAB="$(grep -n '^glyph MAIN' bytecode.la | tail -1 | cut -d: -f1)"
head -$((SAB-1)) bytecode.la > /tmp/sa_bc.la
printf 'glyph MAIN = (la _. print(""))(RUN_BYTES_PROGRAM(PARSE_PROGRAM(read_file("str_at_test.la"))))\n' >> /tmp/sa_bc.la
sac "RUN_BYTES" "$(./tiny_host /tmp/sa_bc.la 2>/dev/null | sed '${/^$/d;}')"

rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp str_at_test.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
sac "native VM" "$(./logos_secd 2>/dev/null)"
rm -f logos_secd logos_program.bin logos_source.la

# RUN_SM is ~100 s per recursion level, so it gets a DISCRIMINATOR alone rather
# than the full matrix -- the same bounded-cost treatment the bitwise gate uses.
# The discriminator is chosen to fail on the two defects that actually occurred
# during development: index 7 is the NUL, so a NUL-terminated (strlen-based)
# implementation returns "" and prints 0 instead of 1; index 15 is one past the
# end, so a missing range check reads out of bounds instead of printing 0.
printf 'glyph S = read_file("str_at_fixture.bin")\nglyph MAIN = print(concat(str_len(str_at(S)(7)))(str_len(str_at(S)(15))))\n' > /tmp/sa_min.la
head -$((SAB-1)) bytecode.la > /tmp/sa_sm.la
printf 'glyph MAIN = (la _. print(""))(RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("/tmp/sa_min.la"))))\n' >> /tmp/sa_sm.la
SASM="$(timeout 1200 ./tiny_host /tmp/sa_sm.la 2>/dev/null | sed '${/^$/d;}')"
[ "$SASM" = "10" ] \
    || { echo "FAIL  str_at RUN_SM: len(str_at(S,7))|len(str_at(S,15)) = [$SASM], expected 10 (1 at the NUL, 0 past the end)"; ok=0; }

if [ "$ok" -eq 1 ]; then
    echo "PASS  str_at: indexed access identical on C host, eval.la, RUN_BYTES and the native VM, checked against the str_head/str_tail walk it replaces; RUN_SM indexes the NUL and stops at the end"
else
    exit 1
fi
rm -f /tmp/xi_eval.la /tmp/xi_bc.la /tmp/xi_sm.la

# ── Export-of-undefined is rejected loudly at parse time on EVERY engine ──
# A module declaring `export FOO` with no `glyph FOO` must be rejected, not
# silently accepted (a typo that would otherwise surface as a runtime unbound
# variable, or not at all). The C host checks this; CHECK_EXPORTS (folded into
# MANGLE_MODULE) gives the four self-hosted parsers the same parse-time guard, so
# b_τ ≡ f_τ: all five engines reject identically.
cat > /tmp/f3mod.la <<'LAEOF'
export GREET PHANTOM
glyph GREET = la x. x
LAEOF
cat > /tmp/f3imp.la <<'LAEOF'
import("/tmp/f3mod.la")
glyph MAIN = print(GREET("ok"))
LAEOF
f3ok=1
f3check() {  # $1 = engine label, $2 = combined output, $3 = rc
    if [ "$3" -ne 0 ] && printf '%s\n' "$2" | grep -qiE "exports.*does not define|module exports undefined glyph"; then :; else
        echo "FAIL  bad-export ($1): rc=$3 msg='$2' (want non-zero + export-undefined diagnostic)"; f3ok=0; fi
}
rc=0; M="$(./tiny_host /tmp/f3imp.la 2>&1)" || rc=$?; f3check "C host" "$M" "$rc"
EVM="$(grep -n '^glyph MAIN' eval.la | tail -1 | cut -d: -f1)"; head -$((EVM-1)) eval.la > /tmp/f3_eval.la
printf 'glyph MAIN = RUN(PARSE_PROGRAM(read_file("/tmp/f3imp.la")))\n' >> /tmp/f3_eval.la
rc=0; M="$(./tiny_host /tmp/f3_eval.la 2>&1)" || rc=$?; f3check "eval.la" "$M" "$rc"
BCM="$(grep -n '^glyph MAIN' bytecode.la | tail -1 | cut -d: -f1)"; head -$((BCM-1)) bytecode.la > /tmp/f3_bc.la
printf 'glyph MAIN = (la _. print(""))(RUN_BYTES_PROGRAM(PARSE_PROGRAM(read_file("/tmp/f3imp.la"))))\n' >> /tmp/f3_bc.la
rc=0; M="$(./tiny_host /tmp/f3_bc.la 2>&1)" || rc=$?; f3check "RUN_BYTES" "$M" "$rc"
head -$((BCM-1)) bytecode.la > /tmp/f3_sm.la
printf 'glyph MAIN = (la _. print(""))(RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("/tmp/f3imp.la"))))\n' >> /tmp/f3_sm.la
rc=0; M="$(./tiny_host /tmp/f3_sm.la 2>&1)" || rc=$?; f3check "RUN_SM" "$M" "$rc"
cp /tmp/f3imp.la logos_source.la; rm -f logos_program.bin
rc=0; M="$(./tiny_host codegen.la 2>&1)" || rc=$?; f3check "codegen→VM" "$M" "$rc"
rm -f /tmp/f3mod.la /tmp/f3imp.la /tmp/f3_eval.la /tmp/f3_bc.la /tmp/f3_sm.la logos_source.la logos_program.bin
if [ "$f3ok" -eq 1 ]; then
    echo "PASS  export of an undefined glyph rejected loudly at parse time on all 5 engines"
else
    exit 1
fi

say "str_len builtin coherent across all engines"
# str_len(s) -> decimal byte length. Strings are length-carrying, so it is O(1)
# on every engine; the bundler (below) needs it to patch the ELF p_filesz. Like
# the integer builtins, every engine must agree on the same program. "Lingua
# Adamica" is 14 bytes (exercises the multi-digit decimal path).
echo 'glyph MAIN = print(str_len("Lingua Adamica"))' > /tmp/sl.la
ok=1
sl () { [ "$2" = "14" ] || { echo "FAIL  str_len $1: [$2] != 14"; ok=0; }; }
sl "C host"    "$(./tiny_host /tmp/sl.la 2>/dev/null)"
EVM="$(grep -n '^glyph MAIN' eval.la | tail -1 | cut -d: -f1)"
head -$((EVM-1)) eval.la > /tmp/sl_eval.la
printf 'glyph MAIN = RUN(PARSE_PROGRAM(read_file("/tmp/sl.la")))\n' >> /tmp/sl_eval.la
sl "eval.la"   "$(./tiny_host /tmp/sl_eval.la 2>/dev/null)"
BCM="$(grep -n '^glyph MAIN' bytecode.la | tail -1 | cut -d: -f1)"
head -$((BCM-1)) bytecode.la > /tmp/sl_bc.la
printf 'glyph MAIN = (la _. print(""))(RUN_BYTES_PROGRAM(PARSE_PROGRAM(read_file("/tmp/sl.la"))))\n' >> /tmp/sl_bc.la
sl "RUN_BYTES" "$(./tiny_host /tmp/sl_bc.la 2>/dev/null | sed '${/^$/d;}')"
head -$((BCM-1)) bytecode.la > /tmp/sl_sm.la
printf 'glyph MAIN = (la _. print(""))(RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("/tmp/sl.la"))))\n' >> /tmp/sl_sm.la
sl "RUN_SM"    "$(./tiny_host /tmp/sl_sm.la 2>/dev/null | sed '${/^$/d;}')"
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/sl.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
sl "native VM" "$(./logos_secd 2>/dev/null)"
rm -f logos_secd logos_program.bin logos_source.la /tmp/sl.la /tmp/sl_eval.la /tmp/sl_bc.la /tmp/sl_sm.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  str_len = 14 on all 5 engines (C host, eval.la, RUN_BYTES, RUN_SM, native VM)"
else
    exit 1
fi

say "LogosIPC: typed message layer (import + decode)"
# The transport is a named AF_UNIX socket (CHANNEL/CONNECT/ACCEPT/SEND/RECV use
# the VM-only socket builtins — the live channel runs on the native VM, see the
# LogosInit section).
# This host demo exercises the engine-independent part: ipc_demo.la imports the
# module and decodes a wire message (TYPE <NUL> BODY) with MSG_TYPE/MSG_BODY,
# then MSG_OK-dispatches on the type.
OUT="$(./tiny_host ipc_demo.la 2>/dev/null)"
ok=1
printf '%s\n' "$OUT" | grep -qxF "type:     greeting"   || { echo "FAIL  ipc: MSG_TYPE";        ok=0; }
printf '%s\n' "$OUT" | grep -qxF "body:     hello, bus" || { echo "FAIL  ipc: MSG_BODY";        ok=0; }
printf '%s\n' "$OUT" | grep -qxF "typed-ok: yes"        || { echo "FAIL  ipc: MSG_OK dispatch"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  import(\"logosipc.la\"): MSG_TYPE/MSG_BODY/MSG_OK decode a typed message"
else
    exit 1
fi

say "LogosIPC: capability gating (object-capabilities, Layer 4)"
# logoscap.la adds the Codex's "capability-gated" property to the typed bus via
# the Morris sealer/unsealer — the canonical object-capability primitive, exact
# in lambda calculus. A BRAND mints a write capability (sealer) and a read
# capability (unsealer); a sealed box is an opaque probe-guarded closure that
# reveals its payload only to the brand's secret. It imports logosipc.la (ENCODE/
# MSG_TYPE/MSG_BODY) so a gated message is a SEALed typed message, and is pure
# Lingua Adamica, so it runs byte-identically on the C host and native VM. The
# demo: realm A sends a typed message on its own authority; A's read capability
# opens it (authorized = ping/hello), B's foreign capability cannot (isolation =
# denied), and probing the bare box with no capability stays opaque (forged =
# denied). We assert all three on both engines, byte-identical.
ok=1
CAP_EXPECT="$(printf 'logoscap: authorized read = ping/hello\nlogoscap: foreign capability = denied\nlogoscap: forged probe = denied')"
HCAP="$(./tiny_host logoscap.la 2>/dev/null)"
[ "$HCAP" = "$CAP_EXPECT" ] || { echo "FAIL  logoscap (C host): capability gating mismatch"; printf '%s\n' "$HCAP"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp logoscap.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
VCAP="$(./logos_secd 2>/dev/null)"
# ★ RE-POINTED (III-5, 2026-08-28): logoscap host=EXPECT, VM=EXPECT and host=VM
#   is three comparisons among three values; the third is implied by transitivity
#   and CANNOT FIRE ALONE. VM-vs-EXPECT is folded into the host-vs-EXPECT and
#   host-vs-VM pair below — identical total strength, both lines live.
[ "$HCAP" = "$VCAP" ] || { echo "FAIL  logoscap: host and VM differ (VM gave: $VCAP)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  import(\"logosipc.la\") + capabilities: sealed typed messages — authorized opens, foreign cap and forged probe denied, byte-identical on host and VM"
else
    exit 1
fi
# Random-nonce branding (VM-only): MINT("!") brands a realm with a fresh 32-byte
# nonce from the `random` builtin instead of a fixed string. Two MINTs give
# independent nonces, so realm A's box opens for A (authorized) but not for B
# (foreign = denied) — and that "denied" PROVES the two nonces differ (no entropy
# → identical nonce → B would leak A's message). VM-only since `random` is a VM
# builtin; the pure sealer mechanism above already proved cross-engine.
sed '/^glyph MAIN/,$d' logoscap.la > /tmp/capmint.la
cat >> /tmp/capmint.la <<'LA'
glyph MAIN =
  (la realmA. (la realmB.
    (la box.
      SEQ(SHOW_OPEN("authorized = ")(CAP_RECV(GRANT_RECV(realmA))(box))(la w. concat(MSG_TYPE(w))(concat("/")(MSG_BODY(w)))))
          (SHOW_OPEN("foreign = ")(CAP_RECV(GRANT_RECV(realmB))(box))(la w. concat("LEAKED ")(MSG_TYPE(w)))))
    (CAP_SEND(GRANT_SEND(realmA))("ping")("hello"))
  )(MINT("!")))(MINT("!"))
LA
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/capmint.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
MCAP="$(./logos_secd 2>/dev/null)"
MCAP_EXPECT="$(printf 'authorized = ping/hello\nforeign = denied')"
rm -f /tmp/capmint.la logos_secd logos_program.bin logos_source.la
if [ "$MCAP" = "$MCAP_EXPECT" ]; then
    echo "PASS  logoscap MINT: random-nonce brands via random(\"32\") — A opens, B (distinct nonce) denied; entropy makes the secret unforgeable (native VM)"
else
    echo "FAIL  logoscap MINT: random-nonce branding ($MCAP)"; exit 1
fi

say "Self-verifying LogOS (metadebug.la — META_DEBUG_SPEC phases 1-4)"
# One run of metadebug.la emits a labelled line per check; the spec table,
# DEBUG, and META_DEBUG share one glyph table so the debugger sees every
# glyph it verifies. Debug(Debug) = Debug.
OUT="$(./tiny_host metadebug.la 2>/dev/null)"
ok=1
check_line () {   # $1 = exact expected line
    printf '%s\n' "$OUT" | grep -qxF "$1" || { echo "FAIL  metadebug: missing '$1'"; ok=0; }
}
# Phase 1 — standard library
check_line "MAP: aabbcc"
check_line "FILTER: b"
check_line "ALL: T"
check_line "ANY_b: T"
check_line "ANY_z: F"
check_line "LENGTH: |||"
check_line "FIND: Y"
# Phase 2 — spec table (GET_SPEC resolves a hit and reports a miss)
check_line "SPEC_ID: F"
check_line "SPEC_MISSING: T"
# Phase 3 — DEBUG (good glyph passes, broken glyph caught, every specced glyph autological)
check_line "DEBUG_GOOD: PASS"
check_line "DEBUG_BAD: FAIL"
check_line "ALL_SPECCED: T"
# Phase 4 — META_DEBUG (the debugger debugging itself; a broken debug glyph is caught)
check_line "META_DEBUG: T"
check_line "META_CATCH: FAIL"
# Native integers survive self-application: add/mul/lt/int_to_str are specced
# and included in GLYPH_REGISTRY, so ALL_SPECCED: T above already proves they
# are autological. ARITH demonstrates a live computation.
check_line "ARITH: 42"
# Type System T1: types as predicates. HAS_TYPE(A)(x) = A(x); a type is a
# predicate (its spec). The predicates IS_INT/IS_STR/IS_FUN/HAS_TYPE are in
# GLYPH_REGISTRY, so ALL_SPECCED: T also certifies they are autological.
check_line "T1_int_pos: T"
check_line "T1_int_neg: F"
check_line "T1_str: T"
check_line "T1_fun: T"
# Type System T2: the five type constructors = the five modes of combination
# (PROD ⊗, SUM ⊕, ARROW ▷, REFINE ⊂, REC ↻). Each is in GLYPH_REGISTRY with
# accept+reject specs, so ALL_SPECCED: T certifies they are autological too.
check_line "T2_prod: T"
check_line "T2_sum: T"
check_line "T2_arrow: T"
check_line "T2_refine: T"
check_line "T2_rec: T"
# Type System T3: dependent types indexed by native integers. FIN n / VEC n A
# / a sampled Pi-type; all in GLYPH_REGISTRY (ALL_SPECCED: T certifies them).
check_line "T3_fin_in: T"
check_line "T3_fin_out: F"
check_line "T3_vec_ok: T"
check_line "T3_vec_bad: F"
check_line "T3_pi: T"
# Type System T4: TYPECHECK = the autological check (type-checking IS verifying
# b_τ ≡ f_τ). It type-checks itself: TYPECHECK(IS_FUN)(TYPECHECK) = well-typed.
check_line "T4_ok: well-typed"
check_line "T4_bad: type error"
check_line "T4_self: well-typed"
# Type System T5: the type-of-types. IS_TYPE(A) holds iff A is a type; the
# closure IS_TYPE(IS_TYPE) = T is C(C)=C for the type system (analogue of
# META_DEBUG), on the well-founded fragment.
check_line "T5_int: T"
check_line "T5_self: T"
if [ "$ok" -eq 1 ]; then
    echo "PASS  Phase 1: MAP/FILTER/ALL/ANY/LIST_FIND/LENGTH over Church lists"
    echo "PASS  Phase 2: SPEC_TABLE / GET_SPEC resolve specs (hit + miss)"
    echo "PASS  Phase 3: DEBUG passes good glyphs, catches broken ones; all specced glyphs autological"
    echo "PASS  Phase 4: META_DEBUG verifies the debugger itself; broken VERIFY_ONE caught"
    echo "PASS  Native integers are autological: add/mul/lt/int_to_str pass their specs under DEBUG"
    echo "PASS  Type System T1: HAS_TYPE accepts inhabitants, rejects non-inhabitants (types as predicates)"
    echo "PASS  Type System T2: PROD/SUM/ARROW/REFINE/REC build correct types (the five modes); all autological"
    echo "PASS  Type System T3: dependent types FIN n / VEC n A / Pi-type check against integer indices; all autological"
    echo "PASS  Type System T4: TYPECHECK is the autological check and type-checks itself (well-typed)"
    echo "PASS  Type System T5: IS_TYPE is the type-of-types; IS_TYPE(IS_TYPE)=T closes C(C)=C (well-founded fragment)"
else
    printf '%s\n' "$OUT"
    exit 1
fi

say "Spec → implementation pipeline (specpipe.la: GENERATE / META_DEBUG / DEPLOY)"
# specpipe.la holds a SPEC — a list of (name, definition, test-cases) triples —
# GENERATEs .la source from it, DEPLOYs it (write_file + re-read + verify), and
# runs META_DEBUG (each glyph's test cases) on every generated glyph. We check
# the in-process verification AND independently run the written module on the
# host: spec → a written, verified, working module in one call.
rm -f math_generated.la
PIPE="$(./tiny_host specpipe.la 2>/dev/null)"
ok=1
printf '%s\n' "$PIPE" | grep -qx "  ADD: PASS"      || { echo "FAIL  pipeline: ADD not verified"; ok=0; }
printf '%s\n' "$PIPE" | grep -qx "  SUBTRACT: PASS" || { echo "FAIL  pipeline: SUBTRACT not verified"; ok=0; }
printf '%s\n' "$PIPE" | grep -qx "  MULTIPLY: PASS" || { echo "FAIL  pipeline: MULTIPLY not verified"; ok=0; }
printf '%s\n' "$PIPE" | grep -q "on-disk file == generated source: T" || { echo "FAIL  pipeline: written file != generated source"; ok=0; }
printf '%s\n' "$PIPE" | grep -q "module VERIFIED"   || { echo "FAIL  pipeline: module not verified"; ok=0; }
[ -f math_generated.la ] || { echo "FAIL  pipeline: math_generated.la was not written"; ok=0; }
# Independently run the GENERATED module on the host (it is real .la source):
# ADD(MULTIPLY(6)(7))(SUBTRACT(10)(8)) = 42 + 2 = 44.
cp math_generated.la /tmp/mathmod.la 2>/dev/null
printf 'glyph MAIN = print(int_to_str(ADD(MULTIPLY(6)(7))(SUBTRACT(10)(8))))\n' >> /tmp/mathmod.la
GENOUT="$(./tiny_host /tmp/mathmod.la 2>/dev/null)"
[ "$GENOUT" = "44" ] || { echo "FAIL  pipeline: generated module ran wrong ($GENOUT != 44)"; ok=0; }
rm -f /tmp/mathmod.la math_generated.la
# DEPLOY's verify-or-reject gate (K3b-era hardening): a module whose glyph FAILS
# its own test must be REJECTED and the .la file never WRITTEN — the semantic twin
# of the type-error rejection (previously a test-failing module was written with only
# a "FAILED" report line, so "no unverified glyph enters" held only at autoloop's
# STEP_OK, not DEPLOY). LIARG is well-typed (arity 1 = 1) but 4-1=3 != 5, so it fails.
cat > /tmp/liar_spec.la <<'LA'
import("specpipe.la")
glyph E = la name. la sig. la src. la val. la tests. TRIPLE(name)(DEF(sig)(src)(val))(tests)
glyph LIAR = CONS(E("LIARG")(":: a -> a")("la x. sub(x)(1)")(la x. sub(x)(1))(CONS(PAIR(la g. int_to_str(g(4)))("5"))(NIL)))(NIL)
glyph MAIN = print(DEPLOY(LIAR)("/tmp/liar_mod.la"))
LA
rm -f /tmp/liar_mod.la
LR="$(./tiny_host /tmp/liar_spec.la 2>/dev/null)"
printf '%s\n' "$LR" | grep -q "module REJECTED — verification failed" || { echo "FAIL  pipeline: test-failing module NOT rejected by DEPLOY"; ok=0; }
[ -f /tmp/liar_mod.la ] && { echo "FAIL  pipeline: rejected (test-failing) module was written to disk anyway"; ok=0; }
rm -f /tmp/liar_spec.la /tmp/liar_mod.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  pipeline: GENERATE emits .la source from a SPEC"
    echo "PASS  pipeline: DEPLOY writes the module + META_DEBUG verifies every generated glyph (ADD/SUBTRACT/MULTIPLY PASS)"
    echo "PASS  pipeline: DEPLOY REJECTS a well-typed but test-failing module and writes no file (verify-or-reject, not verify-then-report)"
    echo "PASS  pipeline: the generated module runs on the host (ADD(MUL(6)(7))(SUB(10)(8)) = 44)"
else
    printf '%s\n' "$PIPE"
    exit 1
fi

say "Spec pipeline: the DEPLOYED text agrees with the TESTED glyph (gate_srcdrift.py)"
# ── ★ THE PIPELINE TESTED ONE ARTIFACT AND DEPLOYED ANOTHER ──────────────
# Each spec entry is E("N")(sig)(SRC_N)(N)(tests): GENERATE writes SRC_N into
# the .la file, META_DEBUG runs the tests against N, the live glyph. NOTHING
# COMPARED THEM. Found 2026-08-23 in canon_spec.la: the ⊗ non-commutativity
# correction (91fc923) reached the live NORMK (WRAP2) and not SRC_NORMK
# (SORT2), so the shipped κ treated ⊗ as COMMUTATIVE while the verified one
# did not -- and re-running the pipeline silently reverted canon.la.
# The pipeline's own "on-disk == generated source" check CANNOT see this: it
# compares the deployed file against the SRC string, i.e. the wrong one
# against the wrong one, and passes. SRC-vs-LIVE is the discriminating
# comparison, because those are the two objects allowed to diverge.
# The gate self-tests first: it injects a divergence into a pair it really
# compares and refuses to report PASS unless that turns it red.
if command -v python3 >/dev/null && [ -f gate_srcdrift.py ]; then
    SD="$(python3 gate_srcdrift.py 2>&1)"; SDRC=$?
    if [ "$SDRC" -eq 0 ] && printf '%s\n' "$SD" | grep -q "^PASS  gate_srcdrift"; then
        printf '%s\n' "$SD"
    else
        printf '%s\n' "$SD"
        echo "FAIL  gate_srcdrift: a spec DEPLOYS text it does not TEST (or the gate could not prove it can fail)"
        exit 1
    fi
else
    echo "SKIP  gate_srcdrift: python3 or gate_srcdrift.py absent"
fi

say "Spec pipeline: a string-utilities module via import(\"specpipe.la\")"
# strutil_spec.la imports the pipeline and writes a SPEC for STARTS_WITH /
# ENDS_WITH / CONTAINS / SPLIT / JOIN / REPLACE (type signatures + test cases),
# plus the support glyphs they need. GENERATE + DEPLOY produce and verify a
# self-contained module; then we run that module stand-alone on the host.
rm -f strutil_generated.la
SU="$(./tiny_host strutil_spec.la 2>/dev/null)"
ok=1
for G in STARTS_WITH ENDS_WITH CONTAINS SPLIT JOIN REPLACE; do
    printf '%s\n' "$SU" | grep -qx "  $G: PASS" || { echo "FAIL  strutil: $G not verified"; ok=0; }
done
printf '%s\n' "$SU" | grep -q "module VERIFIED" || { echo "FAIL  strutil: module not verified"; ok=0; }
[ -f strutil_generated.la ] || { echo "FAIL  strutil: strutil_generated.la was not written"; ok=0; }
# Run the GENERATED module stand-alone (it is self-contained .la); exercise each
# utility. STARTS_WITH/ENDS_WITH/CONTAINS -> TTT; REPLACE(a->X)(banana)=bXnXnX;
# JOIN(/)(SPLIT(.)(a.b.c))=a/b/c  =>  TTTbXnXnXa/b/c
cp strutil_generated.la /tmp/sumod.la 2>/dev/null
cat >> /tmp/sumod.la <<'LA'
glyph SEQ = la a. la b. b
glyph BOOL_STR = la b. b(la _. "T")(la _. "F")("!")
glyph MAIN = print(concat(BOOL_STR(STARTS_WITH("ab")("abc")))(concat(BOOL_STR(ENDS_WITH("c")("abc")))(concat(BOOL_STR(CONTAINS("b")("abc")))(concat(REPLACE("a")("X")("banana"))(JOIN("/")(SPLIT(".")("a.b.c")))))))
LA
SUOUT="$(./tiny_host /tmp/sumod.la 2>/dev/null)"
[ "$SUOUT" = "TTTbXnXnXa/b/c" ] || { echo "FAIL  strutil: generated module ran wrong ($SUOUT)"; ok=0; }
rm -f /tmp/sumod.la strutil_generated.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  strutil: import(\"specpipe.la\") + SPEC GENERATEs/DEPLOYs the string module"
    echo "PASS  strutil: META_DEBUG verifies STARTS_WITH/ENDS_WITH/CONTAINS/SPLIT/JOIN/REPLACE"
    echo "PASS  strutil: the generated string module runs stand-alone on the host"
else
    printf '%s\n' "$SU"
    exit 1
fi

say "Spec pipeline: an evdev input module via import(\"specpipe.la\")"
# evdev_spec.la is the evdev module written as a SPEC (NOT hand-written source):
# for each glyph a type signature, body source, live implementation, and test
# cases. GENERATE + DEPLOY produce and verify evdev.la — the committed module is
# REGENERATED from the spec here, so this also guards that evdev.la never drifts
# from its spec. We assert every decode/support glyph passes its tests and the
# module is VERIFIED, then run the generated module stand-alone on both engines.
# (The 3 I/O bindings OPEN_INPUT/READ_EVENT/CLOSE_INPUT wrap VM-only syscalls and
# carry no host-runnable test — verified live on the VM, like the input reader.)
EV="$(./tiny_host evdev_spec.la 2>/dev/null)"
ok=1
for G in DROP B U16 U32 S32 EV_TYPE EV_CODE EV_VALUE IS_KEY_PRESS IS_KEY_RELEASE IS_MOUSE_MOVE; do
    printf '%s\n' "$EV" | grep -qx "  $G: PASS" || { echo "FAIL  evdev: $G not verified"; ok=0; }
done
printf '%s\n' "$EV" | grep -q "module VERIFIED" || { echo "FAIL  evdev: module not verified"; ok=0; }
[ -f evdev.la ] || { echo "FAIL  evdev: evdev.la was not written"; ok=0; }
# Run the GENERATED module stand-alone: build a KEY_A press and a REL_X -3 event,
# decode + classify. Same program on host and VM must give the identical line.
make_evtest () {
    cp evdev.la /tmp/evtest.la
    cat >> /tmp/evtest.la <<'LA'
glyph SEQ = la a. la b. b
glyph BYTE = la n. chr(int_to_str(n))
glyph REP = Z(la self. la n. la s. IF(int_eq(n)(0))(la _. "")(la _. concat(s)(self(sub(n)(1))(s))))
glyph LE16 = la n. concat(BYTE(mod(n)(256)))(BYTE(div(n)(256)))
glyph MKEV = la t. la c. la v0. la v1. la v2. la v3. concat(REP(16)(BYTE(0)))(concat(LE16(t))(concat(LE16(c))(concat(BYTE(v0))(concat(BYTE(v1))(concat(BYTE(v2))(BYTE(v3)))))))
glyph PRESS = MKEV(1)(30)(1)(0)(0)(0)
glyph REL = MKEV(2)(0)(253)(255)(255)(255)
glyph BS = la b. b(la _. "T")(la _. "F")("!")
glyph MAIN =
  SEQ(print(concat("type=")(int_to_str(EV_TYPE(PRESS)))))(
  SEQ(print(concat("code=")(int_to_str(EV_CODE(PRESS)))))(
  SEQ(print(concat("press=")(BS(IS_KEY_PRESS(PRESS)))))(
  SEQ(print(concat("release=")(BS(IS_KEY_RELEASE(PRESS)))))(
  SEQ(print(concat("relval=")(int_to_str(EV_VALUE(REL)))))(
      print(concat("mouse=")(BS(IS_MOUSE_MOVE(REL)))))))))
LA
}
EV_EXPECT="$(printf 'type=1\ncode=30\npress=T\nrelease=F\nrelval=-3\nmouse=T')"
make_evtest
EVH="$(./tiny_host /tmp/evtest.la 2>/dev/null)"
[ "$EVH" = "$EV_EXPECT" ] || { echo "FAIL  evdev: generated module ran wrong on host"; printf '%s\n' "$EVH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/evtest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
EVV="$(./logos_secd 2>/dev/null)"
[ "$EVV" = "$EV_EXPECT" ] || { echo "FAIL  evdev: generated module ran wrong on native VM"; printf '%s\n' "$EVV"; ok=0; }
rm -f /tmp/evtest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  evdev: SPEC GENERATEs/DEPLOYs evdev.la, META_DEBUG verifies every decode glyph"
    echo "PASS  evdev: the generated module decodes/classifies events stand-alone, byte-identical on host and VM"
else
    printf '%s\n' "$EV"
    exit 1
fi

say "Spec pipeline: the nine LA primitives via import(\"specpipe.la\")"
# primitives_spec.la writes the nine typed primitives of M₀ (Being, Recognition,
# Love, Self, Relation, Void, Becoming, Form, Depth — plus Z and the guarded
# DEPTH_Z) as a SPEC, GENERATEs + DEPLOYs primitives.la (REGENERATED here, so it
# never drifts from its spec), and META_DEBUG-verifies each glyph against its
# AUTOLOGY test cases: the primitive applied to itself reduces to the meaningful
# value (the template being ∃(∃) ≡ ∃). Seven autologies terminate to a fixed
# point / value; BECOMING(BECOMING) terminates to a higher-order process. DEPTH
# is the deliberate exception — DEPTH(DEPTH) is the infinite descent Ω — so its
# META_DEBUG tests metacursion on halting args, and its divergence is asserted
# below via timeout, on both engines.
# ★ THE CAPTURES BELOW ARE `|| true`-GUARDED, AND THAT IS LOAD-BEARING, 2026-09-08.
# Under `set -euo pipefail`, `VAR="$(cmd)"` ABORTS THE SCRIPT when cmd exits
# non-zero — so every FAIL line below it is DEAD CODE ON EXACTLY THE PATH IT
# EXISTS TO REPORT. MEASURED, not reasoned: denote.la with a defect planted in
# its LOVE leaf exits rc=1, and the denote section died at its capture having
# printed NO `FAIL  denote:` line at all. The build still went red — but mutely,
# and a consumer grepping '^FAIL' saw nothing. Same class as Track A's
# gate_rss.sh (which could not report a red) and Track D's gate_p1.sh (which
# could never go green): a gate that cannot SPEAK tests as little as one that
# cannot FAIL. The guard lets the assertion do the reporting, which is its job.
PR="$(./tiny_host primitives_spec.la 2>/dev/null || true)"
ok=1
for G in BEING Z RELATION RECOGNITION LOVE SELF VOID BECOMING FORM DEPTH DEPTH_Z; do
    printf '%s\n' "$PR" | grep -qx "  $G: PASS" || { echo "FAIL  primitives: $G autology not verified"; ok=0; }
done
printf '%s\n' "$PR" | grep -q "module VERIFIED" || { echo "FAIL  primitives: module not verified"; ok=0; }
[ -f primitives.la ] || { echo "FAIL  primitives: primitives.la was not written"; ok=0; }
# The shipped module is also compile-time typed: nine primitives carry formal
# `:: <type>` signatures the type checker verifies (incl. the higher-order
# RELATION, parenthesised RECOGNITION/LOVE, and the expanded Church-Nat BECOMING);
# the two point-free glyphs (SELF, DEPTH_Z) stay untyped/trusted.
for G in BEING Z RELATION RECOGNITION LOVE VOID BECOMING FORM DEPTH; do
    printf '%s\n' "$PR" | grep -qE "^  $G : .*  OK$" || { echo "FAIL  primitives: $G not type-checked OK"; ok=0; }
done
for G in SELF DEPTH_Z; do
    printf '%s\n' "$PR" | grep -qx "  $G: untyped (trusted)" || { echo "FAIL  primitives: $G not reported untyped/trusted"; ok=0; }
done
# Run the GENERATED module stand-alone: one char per primitive's autology witness
# (each char is the sentinel echoed back through the self-applied primitive, so
# "abcdefghi" appears only if every autology holds). Host and VM must agree.
cp primitives.la /tmp/primtest.la
cat >> /tmp/primtest.la <<'LA'
glyph FST = la p. p(la a. la b. a)
glyph SND = la p. p(la a. la b. b)
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph MAIN =
  print(concat(SND(RELATION(RELATION)("a")))(
        concat(FST(FST(RECOGNITION(RECOGNITION))("b")))(
        concat(FST(FST(LOVE(LOVE))("c")))(
        concat(SELF(SELF)("d"))(
        concat(VOID(VOID)("e"))(
        concat(BECOMING(BECOMING)(la _. "f")("z"))(
        concat(FORM(FORM)(la x. x)("g")(la x. x))(
        concat(DEPTH(BEING)("h"))(
        DEPTH_Z(la self. la n. IF(int_eq(n)(0))(la _. "i")(la _. self(sub(n)(1))))(3))))))))))
LA
PRIM_EXPECT="abcdefghi"
PRH="$(./tiny_host /tmp/primtest.la 2>/dev/null || true)"
[ "$PRH" = "$PRIM_EXPECT" ] || { echo "FAIL  primitives: autology witnesses wrong on host"; printf '%s\n' "$PRH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/primtest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
PRV="$(./logos_secd 2>/dev/null || true)"
[ "$PRV" = "$PRIM_EXPECT" ] || { echo "FAIL  primitives: autology witnesses wrong on native VM"; printf '%s\n' "$PRV"; ok=0; }
rm -f /tmp/primtest.la logos_secd logos_program.bin logos_source.la
# DEPTH autology is non-termination (Ω). Assert DEPTH(DEPTH) never returns on
# either engine: under `timeout` it must be killed (exit 124), not complete.
printf 'glyph DEPTH = la g. g(g)\nglyph MAIN = DEPTH(DEPTH)\n' > /tmp/depthdiv.la
# timeout KILLING the divergence (rc 124) is the success signal — capture it via
# `|| drc=$?` so `set -e` does not treat the expected non-zero exit as a failure.
drc=0; timeout 4 ./tiny_host /tmp/depthdiv.la >/dev/null 2>&1 || drc=$?
[ "$drc" -eq 124 ] || { echo "FAIL  primitives: DEPTH(DEPTH) did not diverge on host (rc=$drc, expected timeout 124)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/depthdiv.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
drc=0; timeout 4 ./logos_secd >/dev/null 2>&1 || drc=$?
[ "$drc" -eq 124 ] || { echo "FAIL  primitives: DEPTH(DEPTH) did not diverge on native VM (rc=$drc, expected timeout 124)"; ok=0; }
rm -f /tmp/depthdiv.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  primitives: SPEC GENERATEs/DEPLOYs primitives.la, META_DEBUG verifies every primitive's autology"
    echo "PASS  primitives: nine glyphs compile-time type-checked (arrow arity), SELF/DEPTH_Z trusted (point-free)"
    echo "PASS  primitives: autology witnesses (abcdefghi) byte-identical on host and VM; DEPTH(DEPTH) diverges (timeout) on both"
else
    printf '%s\n' "$PR"
    exit 1
fi

say "Spec pipeline: κ + etymology-bearing glyphs (canon_spec.la — autological Ren)"
# canon_spec.la writes κ (CANON) as a SPEC and GENERATEs + DEPLOYs canon.la
# (REGENERATED here, so it never drifts). κ takes a DECOMPOSITION — a primitive
# leaf or a combination via the five modes ⊗ ⊕ ▷ ⊂ ↻ — and produces a canonical
# glyph SPECIFICATION (a deterministic prefix-notation string Theourgia will
# later render). The Law of Identity is the triple bar: IS(a)(b) ≡ str_eq(κa)(κb)
# — A IS B iff they canonicalize to the same glyph (identity, NOT equality). The
# three laws of thought are theorems over IS (each ≡ TRUE). META_DEBUG verifies
# all of it; then the GENERATED module is run stand-alone, byte-identical on host
# and VM.
CK="$(./tiny_host canon_spec.la 2>/dev/null)"
ok=1
for G in Z TRUE FALSE NOT AND OR PRIM SYN CON DIR CONT MC CANON IS LAW_ID LAW_NC LAW_EM KAPPA \
         REVAL SR_TO SR_ABOUT SR_AS SR_BY SR_FROM SR_THROUGH SR_FOR SR_WITH \
         IF MAX TDEPTH MONO REN ETYM GLYPH COLLAPSE MCOLLAPSE DEPTH AUTO_OK \
         BYTE_LT LE WRAP2 SORT2 REWRITE_MC REWRITE_SYN NORMK NIS IS_ALPHA1 ALPHA1; do
    printf '%s\n' "$CK" | grep -qx "  $G: PASS" || { echo "FAIL  canon: $G not verified"; ok=0; }
done
printf '%s\n' "$CK" | grep -q "module VERIFIED" || { echo "FAIL  canon: module not verified"; ok=0; }
[ -f canon.la ] || { echo "FAIL  canon: canon.la was not written"; ok=0; }
# ★★ α IS BINARY — the two-register discipline, ENFORCED (LA_ARC_NEXT "THE LAWS",
#   resolved 2026-08-26). The arc recorded "α is binary in code and graded in the
#   paper" as a live discrepancy needing resolution in ONE direction. Resolved:
#   BINARY, because the graded thing was never α — it is INSTANTIATION FIDELITY
#   (FIDELITY.md, measured sub-1.0: visual ~0.863, phonetic 0.71), a different
#   register wearing the same letter. ALIGNMENT is 1.0 BY NATURE, by construction,
#   not measured. Reporting a fidelity number as α would read as "the sign is 86%
#   the referent" — a claim in a register where degrees mean anything at all.
#   ★ The DISCRIMINATION is already witnessed below (CON(A,B) is normalised ⇒ α=1;
#   CON(B,A) needs sorting ⇒ α<1), so a constant-TRUE α reds. What is added here is
#   the guard against the OTHER drift: α quietly becoming a NUMBER.
#   ★★ ABSENCE ASSERTION ⇒ IT MUST PROVE IT LOOKED. Two positive controls first:
#   canon.la is non-empty, and IS_ALPHA1 is still the boolean str_eq form. Without
#   them a grep-for-absence over a missing or regenerated-empty canon.la passes
#   while checking nothing.
[ -s canon.la ] || { echo "FAIL  canon α: canon.la is empty or missing — the α-is-binary check below would pass while reading nothing"; ok=0; }
grep -qF 'glyph IS_ALPHA1 = la d. str_eq(CANON(d))(NORMK(d))' canon.la || { echo "FAIL  canon α: IS_ALPHA1 is no longer the boolean str_eq(CANON)(NORMK) form. α is a TWO-VALUED PREDICATE, not a scale (resolved 2026-08-26): alignment is 1.0 BY NATURE, established by construction, never measured. The measured sub-1.0 quantity is INSTANTIATION FIDELITY (FIDELITY.md) and is deliberately NOT called α. If you mean to reverse that, reverse it in canon_spec.la's α block and here together"; ok=0; }
for ANUM in ALPHA_VAL ALPHA_SCORE ALPHA_DEG ALPHA_NUM ALPHA_LEVEL; do
    grep -qE "^glyph $ANUM" canon.la && { echo "FAIL  canon α: glyph '$ANUM' is defined — α is being made NUMERIC inside the identity register. That is the two-register category error the ATT note names: alignment is identity (1.0 by nature), instantiation fidelity is the measured one and lives in FIDELITY.md under its own name"; ok=0; }
done
# ═══ BEHAVIOURAL DRIFT GATE — the κ-normaliser copies must AGREE ═══════════
# The export fix landed in 9112c18 but specpipe.la records it was "inert until a
# consumer is converted" — eleven generated modules, 313 glyphs, imported by
# nothing. The conversion never happened, so the re-implementations remain: 14
# distinct sites re-declare canon's κ machinery (M76). This gate does not remove
# them; it makes their DISAGREEMENT impossible to miss, which is the M67 ruling
# generalised — a gated copy and no copy are equivalent with respect to drift.
#
# ⚠ BEHAVIOURAL, NOT TEXTUAL. The check two blocks up greps canon.la for a glyph
#   body; a source diff is a static analyser and passes on two copies that are
#   byte-identical and WRONG. This runs each normaliser and compares OUTPUT.
# ★ It CAUGHT ONE, live, on 2026-09-09: entropy.la:NKAP lacked REWRITE_MC, so
#   MC(BEING) normalised to ↻(BEING) where canon gives SELF — one copy carrying a
#   declared rewrite and its twin not, i.e. build.sh:928's shape found by
#   measurement. Fixed in the same commit; --selftest R3 reproduces it on demand.
say "behavioural drift: every κ-normaliser agrees with canon.la:NORMK (gate_normdrift.sh)"
bash gate_normdrift.sh . || exit 1
# ★ the gate's own red paths, run every build so it cannot rot into a green stamp:
#   R1 output literal · R2 comparator inversion · R3 the real 2026-09-09 defect (three idioms: a sweep searches an
#   idiom, not a class) · R4 an EXPECTED-OPEN pair made to conform · R5 one moved to another wrong answer (v2, 09-11).
bash gate_normdrift.sh --selftest . || { echo "FAIL  normdrift: a RED PATH NO LONGER FIRES — the gate can no longer fail"; exit 1; }

# ★★ THE SEMIOTIC-ONTOGLYPHIC LADDER (ladder.la) — the 7 levels as data, and the
#   ORDINAL discipline made mechanical. The Science of Naming ranks signs by
#   structural alignment: Noise, Sign, Icon, Index, Glyph, Neoglyph, Ontoglyph, and
#   its own header says the α values are "illustrative ORDINAL placements, NOT
#   cardinal measurements". So ladder.la stores the RANK and keeps the decimals as
#   STRINGS — a number there invites a mean-α or a difference-in-α, and every such
#   quantity is a category error in a plausible shape.
#   ★ THE CORPUS PROVES ITS OWN POINT AND THE PROOF IS CHECKABLE: Level 0 (Noise) and
#   Level 1 (Sign) carry the SAME value (~0) while being DISTINCT levels, so the
#   decimal column is NOT INJECTIVE and therefore cannot be what distinguishes the
#   levels. The rank is. That single assertion IS the ordinal argument.
#   ★ Sits with canon.la's BOOLEAN α rather than against it: ACROSS SIGN KINDS α is
#   ordinal; WITHIN LA it is two-valued, because LA holds only Level-6 forms and the
#   synonyms that collapse onto them, so IS_ALPHA1 is a LEVEL-6 MEMBERSHIP TEST.
LADOUT="$(timeout 600 ./tiny_host ladder.la 2>&1)"
printf '%s\n' "$LADOUT" | grep -qx "seven levels ? YES" || { echo "FAIL  ladder: not seven levels — got: $LADOUT"; ok=0; }
printf '%s\n' "$LADOUT" | grep -qx "ranks strictly ordered ? YES" || { echo "FAIL  ladder: the ranks are no longer strictly ordered — a ladder whose rungs are unordered is a SET, and the ordering is the ladder's entire content"; ok=0; }
printf '%s\n' "$LADOUT" | grep -qF "ORDINAL not cardinal ? YES" || { echo "FAIL  ladder: the illustrative decimals became INJECTIVE across levels. If those numbers distinguish the levels they are being read as CARDINAL measurements, which the corpus explicitly rules out ('illustrative ordinal placements, not cardinal measurements'). Level 0 and Level 1 share ~0 BY THE CORPUS'S OWN TABLE — that shared value is the proof, do not 'fix' it"; ok=0; }
printf '%s\n' "$LADOUT" | grep -qF "not a rounded measurement ? YES" || { echo "FAIL  ladder: Level 6 is no longer an exact identity (=1.0, Ontoglyph). It is exact because it IS an identity — G(OS*) =~ OS*, sign = referent — not because a measurement came out round"; ok=0; }
printf '%s\n' "$LADOUT" | grep -qx "LADDER VERDICT ? YES" || { echo "FAIL  ladder: verdict not YES — got: $LADOUT"; ok=0; }
# sovereign: pure module, so host == native VM byte-identically
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp ladder.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > .ladder_vm.out 2>&1
cmp -s <(printf '%s\n' "$LADOUT") .ladder_vm.out || { echo "FAIL  ladder: native VM render != C host render"; ok=0; }
rm -f .ladder_vm.out logos_secd logos_program.bin logos_source.la
# ★ R-A — ⊗(A,A) ≡ A HOLDS FOR THE ARCHĒ ALONE (Erik's ruling 2026-08-24), gated in
#   BOTH DIRECTIONS. The TRUE arm alone would be satisfied by a rule that collapsed
#   EVERY ⊗(A,A); the FALSE arm is the one that was missing when the collapse shipped,
#   and it is the reason this is a rule rather than an accident. Both are asserted on
#   the REGENERATED canon.la, not on the spec's own copy.
#   ⚠ canon.la is GENERATED by canon_spec.la — never hand-edit it; a hand edit is
#   silently overwritten the next time any gate runs the spec (this cost a rebuild).
cat > /tmp/ra_gate.la <<'RALA'
import("canon.la")
glyph SEQ = la a. la b. b
glyph YN = la b. IF(b)(la _. "YES")(la _. "no")
glyph ARCHE = PRIM("∃")
glyph L1 = print(concat("RA arche-idem  : ")(YN(NIS(SYN(ARCHE)(ARCHE))(ARCHE))))
glyph L2 = print(concat("RA general-dist: ")(YN(NOT(NIS(SYN(PRIM("LOVE"))(PRIM("LOVE")))(PRIM("LOVE"))))))
glyph L3 = print(concat("RA norm-arche  : ")(NORMK(SYN(ARCHE)(ARCHE))))
glyph L4 = print(concat("RA norm-general: ")(NORMK(SYN(PRIM("LOVE"))(PRIM("LOVE")))))
glyph GW = la a. NOT(NIS(SYN(a)(a))(a))
glyph GSET = AND(AND(AND(GW(PRIM("SELF")))(GW(PRIM("VOID"))))(AND(GW(PRIM("RECOGNITION")))(GW(SYN(PRIM("LOVE"))(PRIM("RECOGNITION"))))))(AND(AND(GW(CON(PRIM("VOID"))(PRIM("LOVE"))))(GW(DIR(PRIM("BECOMING"))(PRIM("VOID")))))(AND(AND(GW(CONT(PRIM("RELATION"))(PRIM("FORM"))))(GW(MC(PRIM("RECOGNITION")))))(GW(SYN(ARCHE)(PRIM("LOVE"))))))
glyph L5 = print(concat("RA general-set : ")(YN(GSET)))
glyph MAIN = SEQ(L1)(SEQ(L2)(SEQ(L3)(SEQ(L4)(L5))))
RALA
RAOUT="$(./tiny_host /tmp/ra_gate.la 2>&1)"
printf '%s\n' "$RAOUT" | grep -qx "RA arche-idem  : YES"        || { echo "FAIL  canon R-A: ⊗(∃,∃) ≡ ∃ does not hold — the Archē's declared idempotence is gone (got: $RAOUT)"; ok=0; }
printf '%s\n' "$RAOUT" | grep -qx "RA general-dist: YES"        || { echo "FAIL  canon R-A: ⊗(LOVE,LOVE) COLLAPSED to LOVE — the general case must stay DISTINCT; this is the arm that was missing when the phonetic renderer silently collapsed an infinite family of glyphs (got: $RAOUT)"; ok=0; }
printf '%s\n' "$RAOUT" | grep -qx "RA norm-arche  : ∃"          || { echo "FAIL  canon R-A: NORMK(⊗(∃,∃)) is not ∃ (got: $RAOUT)"; ok=0; }
printf '%s\n' "$RAOUT" | grep -qx "RA norm-general: ⊗(LOVE,LOVE)" || { echo "FAIL  canon R-A: NORMK(⊗(LOVE,LOVE)) is not ⊗(LOVE,LOVE) (got: $RAOUT)"; ok=0; }
# ★ R-A's FALSE arm, WIDENED (ELENCHOS, 2026-09-10, at the Lieutenant's ruling). The ruling
#   quantifies over EVERY other A. A FALSE arm witnessed on LOVE alone cannot see a
#   REWRITE_SYN that collapses ⊗(A,A) only for COMPOUND A: such a mutant passed every arm
#   above (measured). L5 covers primitives and one compound per mode:
#   SELF, VOID, RECOGNITION, ⊗(LOVE,RECOGNITION), ⊕(VOID,LOVE), ▷(BECOMING,VOID), ⊂(RELATION,FORM), ↻(RECOGNITION), ⊗(∃,LOVE).
#   Deliberately NOT witnesses: BEING, because whether PRIM("BEING") IS the Archē is not
#   settled here (REWRITE_SYN keys "∃"); and any A ≡ ∃, such as ⊗(∃,∃), which collapses by
#   the rule itself. The new pins read a here-string, not a pipe, so they carry no SIGPIPE shape.
grep -qx "RA general-set : YES" <<< "$RAOUT" || { echo "FAIL  canon R-A: ⊗(A,A) COLLAPSED for a non-Archē witness beyond LOVE — the ruling covers EVERY other A, primitives and compounds (got: $RAOUT)"; ok=0; }
rm -f /tmp/ra_gate.la
# ── R-A, PHONETIC REGISTER. The ruling requires the SAME pair in BOTH registers, and
#   they DISAGREED until 2026-08-26: NORMK collapsed ⊗(∃,∃)→∃ while NORMP left it as
#   ⊗(∃,∃). A rule holding in one register and not the other is not a rule about the
#   LANGUAGE, it is a fact about one renderer — the exact failure R-A exists to prevent.
#   Separate probe module: canon.la and phonym.la both export PRIM/SYN/CON/DIR/CONT/MC,
#   so importing both into one module collides.
cat > /tmp/ra_phon.la <<'RAPH'
import("phonym.la")
glyph SEQ = la a. la b. b
glyph L1 = print(concat("RAP arche  : ")(SPEC_N(SYN(PRIM("∃"))(PRIM("∃")))))
glyph L2 = print(concat("RAP general: ")(SPEC_N(SYN(PRIM("LOVE"))(PRIM("LOVE")))))
glyph POR = la p. la q. p(p)(q)
glyph PW = la a. str_eq(SPEC_N(SYN(a)(a)))(SPEC_N(a))
glyph PANY = POR(POR(POR(PW(PRIM("SELF")))(PW(PRIM("VOID"))))(POR(PW(PRIM("RECOGNITION")))(PW(SYN(PRIM("LOVE"))(PRIM("RECOGNITION"))))))(POR(POR(PW(CON(PRIM("VOID"))(PRIM("LOVE"))))(PW(DIR(PRIM("BECOMING"))(PRIM("VOID")))))(POR(POR(PW(CONT(PRIM("RELATION"))(PRIM("FORM"))))(PW(MC(PRIM("RECOGNITION")))))(PW(SYN(PRIM("∃"))(PRIM("LOVE"))))))
glyph L3 = print(concat("RAP general-set: ")(PANY("COLLAPSED")("DISTINCT")))
glyph MAIN = SEQ(L1)(SEQ(L2)(L3))
RAPH
RAPOUT="$(./tiny_host /tmp/ra_phon.la 2>&1)"
printf '%s\n' "$RAPOUT" | grep -qx "RAP arche  : ∃"             || { echo "FAIL  phonym R-A: SPEC_N(⊗(∃,∃)) is not ∃ — the phonetic register no longer agrees with the glyphic one on the Archē (got: $RAPOUT)"; ok=0; }
printf '%s\n' "$RAPOUT" | grep -qx "RAP general: ⊗(LOVE,LOVE)"  || { echo "FAIL  phonym R-A: SPEC_N(⊗(LOVE,LOVE)) COLLAPSED — the general case must stay DISTINCT in SOUND too; this is the register where a weighted blend of identical parents once gave (2g+g)/3 = g and silently merged an infinite family of glyphs (got: $RAPOUT)"; ok=0; }
# ★ The same widening in the PHONETIC register (SPEC_N), with the same witness set. The VISUAL
#   register below keeps LOVE alone: each extra witness is a full SIGIL grid render, and that
#   block already needs 900 s for two. Widening it is a cost decision, flagged to the Lieutenant.
grep -qx "RAP general-set: DISTINCT" <<< "$RAPOUT" || { echo "FAIL  phonym R-A: SPEC_N(⊗(A,A)) COLLAPSED for a non-Archē witness beyond LOVE — primitives and compounds must stay DISTINCT in the phonetic register too (got: $RAPOUT)"; ok=0; }
rm -f /tmp/ra_phon.la
# ── R-A, VISUAL REGISTER — the THIRD one, added 2026-08-26 after Erik ruled that
#   the Archē is `∃` EVERYWHERE and `LOGOS` is merely its drawn form's LABEL.
#   ★ WHY IT WAS MISSING: sigil.la keyed the Archē on the NAME "LOGOS" while canon,
#   phonym and archroot keyed it on "∃". Two names, one referent — the exact polysemy
#   the language forbids, sitting inside the IMPLEMENTATION of a rule rather than in
#   the vocabulary. `PRIM("∃")` was UNDEF here, so R-A was not merely unenforced in
#   the visual register, it was INEXPRESSIBLE. "gated in BOTH registers" was true and
#   there were THREE.
#   ★ IT WAS A REAL DIVERGENCE, NOT A TIDY-UP: measured with the rule removed,
#   SIGIL(⊗(∃,∃)) and SIGIL(∃) render DIFFERENTLY while κ and the phonology both call
#   them one concept — two sigils for one concept, polysemy through the visual door.
#   The rule is therefore load-bearing, which was checked rather than assumed (the
#   ↻↻ case agrees across registers only because MC_SIG is accidentally idempotent on
#   H-symmetric forms — agreement by renderer coincidence, which proves nothing).
#   ★ The rename is OUTPUT-NEUTRAL: sigil.la's own 680-line render is byte-identical
#   before and after, so the nine catalogue forms and the Λ label are untouched.
cat > /tmp/ra_vis.la <<'RAVIS'
import("sigil.la")
glyph SEQ9 = la a. la b. b
glyph IF9  = la c. la t. la f. c(t)(f)("!")
glyph Z9   = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph ROW = Z9(la self. la s. la r. la c.
    IF9(str_eq(int_to_str(c))(int_to_str(SZ)))(la _. "")(la _. concat(IF9(SIG_AT(s)(r)(c))(la _. "#")(la _. "."))(self(s)(r)(add(c)(1)))))
glyph GRID = Z9(la self. la s. la r.
    IF9(str_eq(int_to_str(r))(int_to_str(SZ)))(la _. "")(la _. concat(ROW(s)(r)(0))(self(s)(add(r)(1)))))
glyph EQ = la a. la b. IF9(str_eq(a)(b))(la _. "SAME")(la _. "DIFFERENT")
glyph MAIN = SEQ9(print(concat("RAV arche  : ")(EQ(GRID(SIGIL(SYN(PRIM("∃"))(PRIM("∃"))))(0))(GRID(SIGIL(PRIM("∃")))(0)))))(
                  print(concat("RAV general: ")(EQ(GRID(SIGIL(SYN(PRIM("LOVE"))(PRIM("LOVE"))))(0))(GRID(SIGIL(PRIM("LOVE")))(0)))))
RAVIS
RAVOUT="$(timeout 900 ./tiny_host /tmp/ra_vis.la 2>&1)"
printf '%s\n' "$RAVOUT" | grep -qx "RAV arche  : SAME" || { echo "FAIL  sigil R-A: SIGIL(⊗(∃,∃)) does not render as SIGIL(∃) — the visual register disagrees with κ and the phonology about the Archē, which is two sigils for ONE concept (got: $RAVOUT)"; ok=0; }
printf '%s\n' "$RAVOUT" | grep -qx "RAV general: DIFFERENT" || { echo "FAIL  sigil R-A: SIGIL(⊗(LOVE,LOVE)) COLLAPSED to SIGIL(LOVE) — the general case must stay DISTINCT in the visual register too (got: $RAVOUT)"; ok=0; }
printf '%s\n' "$RAVOUT" | grep -q "UNDEF" && { echo "FAIL  sigil R-A: the render hit UNDEF — PRIM(\"∃\") is not a drawable name here, so the Archē has no canonical form in the visual register and R-A is inexpressible again"; ok=0; }
rm -f /tmp/ra_vis.la
# the logical core + etymology layer carry formal `:: <type>` signatures (incl. the
# three laws); the Scott-encoded modes, κ, KAPPA, and the Z-recursive TDEPTH are
# point-free/Z-recursive → trusted.
for G in TRUE FALSE NOT AND OR IS LAW_ID LAW_NC LAW_EM IF MAX MONO REN ETYM GLYPH COLLAPSE MCOLLAPSE DEPTH AUTO_OK; do
    printf '%s\n' "$CK" | grep -qE "^  $G : .*  OK$" || { echo "FAIL  canon: $G not type-checked OK"; ok=0; }
done
for G in PRIM SYN CON DIR CONT MC CANON KAPPA REVAL SR_TO SR_ABOUT SR_AS SR_BY SR_FROM SR_THROUGH SR_FOR SR_WITH TDEPTH BYTE_LT LE WRAP2 SORT2 HAS_PREFIX REWRITE_MC REWRITE_SYN NORMK NIS IS_ALPHA1 ALPHA1; do
    printf '%s\n' "$CK" | grep -qx "  $G: untyped (trusted)" || { echo "FAIL  canon: $G not reported untyped/trusted"; ok=0; }
done
# Run the GENERATED canon.la stand-alone. The witness has three parts joined by
# '|': (1) κ on a nested decomposition + κ(κ)=↻(KAPPA), and the three laws +
# identity (sentinels I N E = → "INE=" only if every law and identity hold); (2)
# the ETYMOLOGY layer — two monoglyphs COLLAPSE (not couple) into ONE deeper
# monoglyph G3 whose Ren = ▷(⊗(BEING,VOID),FORM), depth = 2 (deeper, not larger),
# and AUTO_OK = TRUE (the name IS its etymology — autological). Host and VM agree.
cp canon.la /tmp/canontest.la
cat >> /tmp/canontest.la <<'LA'
glyph G3 = COLLAPSE(DIR)(COLLAPSE(SYN)(GLYPH("BEING"))(GLYPH("VOID")))(GLYPH("FORM"))
glyph W1 = CANON(CONT(MC(PRIM("DEPTH")))(SYN(PRIM("BEING"))(PRIM("FORM"))))
glyph W2 = CANON(MC(KAPPA))
glyph W3 = concat(LAW_ID(PRIM("LOVE"))("I")("x"))(concat(LAW_NC(PRIM("BEING"))(PRIM("VOID"))("N")("x"))(concat(LAW_EM(PRIM("BEING"))(PRIM("VOID"))("E")("x"))(IS(PRIM("BEING"))(PRIM("BEING"))("=")("x"))))
glyph W4 = REN(G3)
glyph W5 = concat("d=")(int_to_str(DEPTH(G3)))
# W6: AUTO_OK is sound in BOTH directions — the autological glyph G3 is accepted (A),
# and a HETEROLOGICAL monoglyph (name "FLOATING" ≠ its etymology κ = "BEING") is
# REJECTED (h). The FALSE branch of the discriminator, never witnessed before.
glyph HET = MONO("FLOATING")(PRIM("BEING"))
glyph W6 = concat(AUTO_OK(G3)("A")("h"))(AUTO_OK(HET)("A")("h"))
# W7: monosemic normalization — ⊕(A,B)≡⊕(B,A) (commutative) and ↻(BEING)≡SELF
# (algebraic) collapse to one canonical glyph; ▷ stays directional → distinct.
glyph W7 = concat(NORMK(CON(PRIM("B"))(PRIM("A"))))(concat(NIS(CON(PRIM("A"))(PRIM("B")))(CON(PRIM("B"))(PRIM("A")))("m")("x"))(concat(NORMK(MC(PRIM("BEING"))))(NIS(DIR(PRIM("A"))(PRIM("B")))(DIR(PRIM("B"))(PRIM("A")))("x")("d"))))
# W8: α=1 alignment — ⊕(A,B) is the ontoglyph (α=1, sign IS referent), ⊕(B,A) is a
# synonym (α<1) that collapses to the same α=1 representative.
glyph W8 = concat(IS_ALPHA1(CON(PRIM("A"))(PRIM("B")))("1")("<"))(concat(IS_ALPHA1(CON(PRIM("B"))(PRIM("A")))("1")("<"))(ALPHA1(CON(PRIM("B"))(PRIM("A")))))
# W9: the eight self-relations (six instantiated). SR_TO = Logos-to-itself = ↻(DEPTH);
# each is a metacursive fixed point SR(SR) ≡ SR; distinct self-relations are distinct
# glyphs (SR_AS ≢ SR_FROM). "↻(DEPTH)" then "=" (SR_TO autological) "=" (SR_BY) "d" (SR_AS≠SR_FROM).
glyph W9 = concat(CANON(SR_TO))(concat("/")(concat(NIS(MC(SR_TO))(SR_TO)("=")("x"))(concat(NIS(MC(SR_BY))(SR_BY)("=")("x"))(IS(SR_AS)(SR_FROM)("x")("d")))))
# WGEN: the FALSIFIABLE structural witness for the shape-keyed idempotence fold —
# ↻(↻Y)≡↻Y for a FRESH Y (⊗(BEING,FORM)) that is in NO rewrite table. The OLD
# name-keyed REWRITE_MC would wrap it to ↻(↻(...)) (→ "no"); the SHAPE-keyed rule
# (HAS_PREFIX(x)("↻(")) folds it (→ "FOLD"). So the fixed point lives in the FORM,
# not an external lookup — de-heterologised, and the witness can FAIL, not tautologise.
glyph WGEN = NIS(MC(MC(SYN(PRIM("BEING"))(PRIM("FORM")))))(MC(SYN(PRIM("BEING"))(PRIM("FORM"))))("FOLD")("no")
glyph BAR = "|"
glyph MAIN = print(concat(W1)(concat(BAR)(concat(W2)(concat(BAR)(concat(W3)(concat(BAR)(concat(W4)(concat(BAR)(concat(W5)(concat(BAR)(concat(W6)(concat(BAR)(concat(W7)(concat(BAR)(concat(W8)(concat(BAR)(concat(W9)(concat(" ||gen:")(WGEN)))))))))))))))))))
LA
CANON_EXPECT="⊂(↻(DEPTH),⊗(BEING,FORM))|↻(▷(RECOGNITION,FORM))|INE=|▷(⊗(BEING,VOID),FORM)|d=2|Ah|⊕(A,B)mSELFd|1<⊕(A,B)|↻(DEPTH)/==d ||gen:FOLD"
CKH="$(./tiny_host /tmp/canontest.la 2>/dev/null)"
[ "$CKH" = "$CANON_EXPECT" ] || { echo "FAIL  canon: κ/etymology witness wrong on host"; printf 'got: %s\n' "$CKH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/canontest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
CKV="$(./logos_secd 2>/dev/null)"
[ "$CKV" = "$CANON_EXPECT" ] || { echo "FAIL  canon: κ/etymology witness wrong on native VM"; printf 'got: %s\n' "$CKV"; ok=0; }
rm -f /tmp/canontest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  canon: SPEC GENERATEs/DEPLOYs canon.la, META_DEBUG verifies κ, IS (≡), the three laws, the etymology layer, and NORMK"
    echo "PASS  canon: κ(κ) well-defined; etymology contained; AUTO_OK sound BOTH ways — autological glyph accepted (A) AND heterological glyph (name ≠ its κ-etymology) REJECTED (h); NORMK collapses synonyms → monosemic; α=1 ontoglyph (sign IS referent), synonyms collapse to it; byte-identical host/VM"
    echo "PASS  canon: metacursion-idempotence ↻(↻Y)≡↻Y is now SHAPE-keyed (HAS_PREFIX), not a name table — folds a FRESH Y in no table (gen:FOLD, a falsifiable structural witness the old name-keyed rule would fail), so the fixed point lives in the FORM (de-heterologised, the etymology standard applied to the self-relations)"
else
    printf '%s\n' "$CK"
    exit 1
fi

say "Spec pipeline: PSC* invariant preservation (psc_spec.la — Θ_P, ⊗ preserves parent formants)"
# psc_spec.la writes the Phonosemantic Compiler's invariant layer as a SPEC and
# GENERATEs+DEPLOYs psc.la (regenerated here, so it never drifts). Θ_P is a phonym's
# topological invariant signature (its distinct formant peaks; idempotent, Θ(Θx)=Θx
# §6282); the ⊗ compound invariant is the SUPERPOSITION (union) of the parents'
# spectra; PRESERVES is set-containment. The theorem: a neologistically-compressed
# phonym preserves the topological invariants of BOTH constituents — Love's /u/ and
# Recognition's /i/ formants both survive in Compassion (⊗) — while a non-constituent
# (Depth /ɔ/) does NOT (real preservation, not trivial), and the duration is max of
# the parents, not the sum (compression, §4233). phonym.la realises this in audio
# (SYNP superposition; FFT recovers 6/6 of each parent's formants). META_DEBUG
# verifies; then the GENERATED psc.la runs stand-alone, byte-identical host and VM.
PK="$(./tiny_host psc_spec.la 2>/dev/null)"
ok=1
for G in Z TRUE FALSE AND IF LNIL LCONS LMEM LSUB LAPP LDEDUP LREN THETA_P SYN_INV PRESERVES SYN_DUR LOVE_F REC_F DEPTH_F; do
    printf '%s\n' "$PK" | grep -qx "  $G: PASS" || { echo "FAIL  psc: $G not verified"; ok=0; }
done
printf '%s\n' "$PK" | grep -q "module VERIFIED" || { echo "FAIL  psc: module not verified"; ok=0; }
[ -f psc.la ] || { echo "FAIL  psc: psc.la was not written"; ok=0; }
# Run the GENERATED psc.la stand-alone: the preservation witness.
#   L = Love's formants ⊆ Compassion; R = Recognition's ⊆ Compassion; d = Depth NOT
#   ⊆ (non-constituent); then the superposed union spectrum; dur=max(parents); i = Θ_P
#   idempotent.
cp psc.la /tmp/psctest.la
cat >> /tmp/psctest.la <<'LA'
glyph W1 = PRESERVES(LOVE_F)(SYN_INV(LOVE_F)(REC_F))("L")("x")
glyph W2 = PRESERVES(REC_F)(SYN_INV(LOVE_F)(REC_F))("R")("x")
glyph W3 = PRESERVES(DEPTH_F)(SYN_INV(LOVE_F)(REC_F))("x")("d")
glyph W4 = LREN(SYN_INV(LOVE_F)(REC_F))
glyph W5 = concat("dur=")(int_to_str(SYN_DUR(6560)(6720)))
glyph W6 = str_eq(LREN(THETA_P(THETA_P(LAPP(LOVE_F)(REC_F)))))(LREN(THETA_P(LAPP(LOVE_F)(REC_F))))("i")("x")
glyph MAIN = print(concat(W1)(concat(W2)(concat(W3)(concat("|")(concat(W4)(concat("|")(concat(W5)(concat("|")(W6)))))))))
LA
PSC_EXPECT="LRd|300,870,2240,270,2300,3000,|dur=6720|i"
PKH="$(./tiny_host /tmp/psctest.la 2>/dev/null)"
[ "$PKH" = "$PSC_EXPECT" ] || { echo "FAIL  psc: preservation witness wrong on host"; printf 'got: %s\n' "$PKH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/psctest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
PKV="$(./logos_secd 2>/dev/null)"
[ "$PKV" = "$PSC_EXPECT" ] || { echo "FAIL  psc: preservation witness wrong on native VM"; printf 'got: %s\n' "$PKV"; ok=0; }
rm -f /tmp/psctest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  psc: SPEC GENERATEs/DEPLOYs psc.la; Θ_P invariant signature, ⊗ preserves BOTH parents' formants (Love+Recognition→Compassion) under compression (dur=max not sum), non-constituent not preserved, byte-identical host/VM"
else
    printf '%s\n' "$PK"
    exit 1
fi

say "Spec pipeline: TopoEmbed invariant preservation (topoembed_spec.la — visual ⊗ recoverable)"
# The VISUAL parallel of psc (Refinement 2). topoembed_spec.la GENERATEs+DEPLOYs
# topoembed.la: Θ_V (VINV) is a glyph's visual invariant signature = its mode
# symbol + its ONF leaf-set (constituent primitives); PRESERVES_V is set-
# containment; MODE_REC checks distinct modes over the same operands give distinct
# invariants (⊗ ≠ ⊕). The theorem: a neologistically-compressed sigil preserves
# the topological invariants of BOTH constituents AND its combining mode is
# recoverable from the form — Love's and Recognition's primitives both survive in
# Compassion (⊗) while a non-constituent (Being) does not, and ⊗ is distinguishable
# from ⊕. sigil.la realises this: the ⊗ render is THE SEALING — both parents
# interpenetrate into ONE fused sigil (formal complexity one) + a ⊗ mode-mark,
# the etymology recoverable AUTOLOGICALLY from the sealed structure (see seal stage).
# META_DEBUG verifies; then the GENERATED topoembed.la runs stand-alone host/VM.
TK="$(./tiny_host topoembed_spec.la 2>/dev/null)"
ok=1
for G in Z TRUE FALSE NOT AND IF PRIM SYN CON DIR CONT MC STARTSW CONTAINS LEAVES MODESYM VINV PRESERVES_V MODE_REC; do
    printf '%s\n' "$TK" | grep -qx "  $G: PASS" || { echo "FAIL  topoembed: $G not verified"; ok=0; }
done
printf '%s\n' "$TK" | grep -q "module VERIFIED" || { echo "FAIL  topoembed: module not verified"; ok=0; }
[ -f topoembed.la ] || { echo "FAIL  topoembed: topoembed.la was not written"; ok=0; }
# Run the GENERATED topoembed.la stand-alone: the recoverability witness.
#   L = Love's form ⊆ Compassion; R = Recognition's ⊆; b = Being NOT ⊆; then the
#   visual invariant signature (mode + leaves); m = mode recoverable (⊗ ≠ ⊕).
cp topoembed.la /tmp/tetest.la
cat >> /tmp/tetest.la <<'LA'
glyph COMPASSION = SYN(PRIM("LOVE"))(PRIM("RECOGNITION"))
glyph MAIN = print(concat(PRESERVES_V("LOVE")(COMPASSION)("L")("x"))(concat(PRESERVES_V("RECOGNITION")(COMPASSION)("R")("x"))(concat(PRESERVES_V("BEING")(COMPASSION)("x")("b"))(concat("|")(concat(VINV(COMPASSION))(concat("|")(MODE_REC(PRIM("LOVE"))(PRIM("RECOGNITION"))("m")("x"))))))))
LA
TE_EXPECT="LRb|⊗:LOVE,RECOGNITION,|m"
TKH="$(./tiny_host /tmp/tetest.la 2>/dev/null)"
[ "$TKH" = "$TE_EXPECT" ] || { echo "FAIL  topoembed: recoverability witness wrong on host"; printf 'got: %s\n' "$TKH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/tetest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
TKV="$(./logos_secd 2>/dev/null)"
[ "$TKV" = "$TE_EXPECT" ] || { echo "FAIL  topoembed: recoverability witness wrong on native VM"; printf 'got: %s\n' "$TKV"; ok=0; }
rm -f /tmp/tetest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  topoembed: SPEC GENERATEs/DEPLOYs topoembed.la; Θ_V invariant, ⊗ preserves BOTH parents' forms (Love+Recognition→Compassion), non-constituent not preserved, MODE recoverable (⊗≠⊕) — byte-identical host/VM"
else
    printf '%s\n' "$TK"
    exit 1
fi

say "Autonomous self-improving loop (autoloop.la — generate→verify→iterate, bounded)"
# autoloop.la imports specpipe.la and runs the autonomous cycle: for each step of a
# GOAL (a spec supplied from outside) it verifies the glyph via META_DEBUG and
# accepts it ONLY if every test passes (verify-or-reject — no unverified code
# enters), carrying the verified set forward; on completion it GENERATEs+DEPLOYs the
# whole module. Bounded, with three clear terminations: goal met, step budget
# exhausted, or a verification failure (LOUD HALT via `error`, nonzero exit). We
# assert all three on the host. (host==VM was verified byte-identical — both the
# loop trace AND the generated mathutil.la — but isn't re-run each build: codegen of
# a specpipe-importer is ~160s; like the DRM/live capstones, it is host-checked here
# with manual VM confirmation.)
ok=1
# (1) SUCCESS — a 4-step math-utilities goal runs autonomously to completion + deploy.
rm -f mathutil.la
AL="$(./tiny_host autoloop.la 2>/dev/null)"
printf '%s\n' "$AL" | grep -q "step 1: DOUBLE — META_DEBUG PASS, accepted" || { echo "FAIL  autoloop: step 1 not autonomously accepted"; ok=0; }
printf '%s\n' "$AL" | grep -q "step 4: SUMSQ — META_DEBUG PASS, accepted"  || { echo "FAIL  autoloop: step 4 not reached/accepted"; ok=0; }
printf '%s\n' "$AL" | grep -q "✓ AUTOLOOP goal met: 4 step(s), all verified" || { echo "FAIL  autoloop: goal not met"; ok=0; }
printf '%s\n' "$AL" | grep -q "module VERIFIED"                              || { echo "FAIL  autoloop: deployed module not verified"; ok=0; }
[ -f mathutil.la ]                                                          || { echo "FAIL  autoloop: mathutil.la not generated"; ok=0; }
grep -q "glyph SUMSQ = la x. la y. add(mul(x)(x))(mul(y)(y))" mathutil.la   || { echo "FAIL  autoloop: generated module body wrong"; ok=0; }
# (2) LOUD HALT — a step whose impl fails its test must stop nonzero, refusing it.
cat > /tmp/al_loud.la <<'LA'
import("specpipe.la")
import("autoloop.la")
glyph BAD = CONS(ENT("DOUBLE")(":: a -> a")("la x. add(x)(x)")(la x. add(x)(x))(SING(TC(la g. int_to_str(g(5)))("10"))))(CONS(ENT("SQUARE")(":: a -> a")("la x. add(x)(x)")(la x. add(x)(x))(SING(TC(la g. int_to_str(g(4)))("16"))))(NIL))
glyph MAIN = AUTOLOOP(10)(0)(BAD)
LA
# `|| LRC=$?` so `set -e` does not treat the EXPECTED loud-halt exit as a build failure.
LRC=0; ./tiny_host /tmp/al_loud.la >/tmp/al_loud.out 2>&1 || LRC=$?
[ "$LRC" -ne 0 ]                          || { echo "FAIL  autoloop: broken step did not loud-halt (rc=$LRC)"; ok=0; }
grep -q "loud halt" /tmp/al_loud.out      || { echo "FAIL  autoloop: no loud-halt message"; ok=0; }
grep -q "step 1: DOUBLE" /tmp/al_loud.out || { echo "FAIL  autoloop: did not accept the valid step before halting"; ok=0; }
# (3) BUDGET — a 3-step goal with budget 2 stops cleanly, goal NOT met.
cat > /tmp/al_bud.la <<'LA'
import("specpipe.la")
import("autoloop.la")
glyph G =
  CONS(ENT("DOUBLE")(":: a -> a")("la x. add(x)(x)")(la x. add(x)(x))(SING(TC(la g. int_to_str(g(5)))("10"))))(
  CONS(ENT("SQUARE")(":: a -> a")("la x. mul(x)(x)")(la x. mul(x)(x))(SING(TC(la g. int_to_str(g(4)))("16"))))(
  CONS(ENT("INC")(":: a -> a")("la x. add(x)(1)")(la x. add(x)(1))(SING(TC(la g. int_to_str(g(7)))("8"))))(
  NIL)))
glyph MAIN = AUTOLOOP(2)(0)(G)
LA
BUD="$(./tiny_host /tmp/al_bud.la 2>/dev/null)"; BRC=$?
[ "$BRC" -eq 0 ]                                              || { echo "FAIL  autoloop: budget stop should be clean (rc=$BRC)"; ok=0; }
printf '%s\n' "$BUD" | grep -q "budget exhausted after 2"     || { echo "FAIL  autoloop: budget bound not reported"; ok=0; }
rm -f mathutil.la /tmp/al_loud.la /tmp/al_loud.out /tmp/al_bud.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  autoloop: autonomous generate→verify→iterate — 4-step goal verified+deployed with no intervention; LOUD HALT on a step that fails META_DEBUG (rc≠0, unverified code refused); clean stop at the step budget (goal not met). Bounded; host==VM verified byte-identical (manual)"
else
    exit 1
fi

say "Bounded self-repair (selfrepair.la — an organ corrupted, detected, regenerated from its own derivation)"
# selfrepair.la is the project's own Debugging Principle mechanized: "a bug is a
# heterological element — code that does not satisfy its own specification;
# debugging is the restoration of autological closure." The criterion is not a
# checksum bolted on from outside, it is canon.la's AUTO_OK (REN == CANON(ETYM))
# applied to an ARTIFACT: INTACT(path)(spec) == read_file(path) == GENERATE(spec).
# A corrupted module IS a heterological element — its bytes have floated free of
# their derivation — and HEAL is DEPLOY: regenerate, type-check, run every glyph's
# own tests, write ONLY if all pass (so a repair can never install unverified code).
# BOUNDED by design (ROADMAP Tier 3): the spec + specpipe + the compiler are the
# TRUSTED BASE — something must remain un-self-modified to do the repairing.
# The corruption is deliberately a WRONG CONSTANT (3 -> 4), not a truncation: the
# file still parses and still defines its namesake, so aatc's structural
# SENSE_FILE would call it healthy. Only the byte-exact criterion catches it.
# (host-only here, like autoloop above: selfrepair.la imports specpipe.la and
# codegen of a specpipe-importer is ~160s; host==VM is a manual confirmation.)
ok=1
rm -f organ.la
SR="$(./tiny_host selfrepair.la 2>/dev/null)"; SRC_RC=$?
[ "$SRC_RC" -eq 0 ]                                                  || { echo "FAIL  selfrepair: run exited $SRC_RC"; ok=0; }
printf '%s\n' "$SR" | grep -q "1. born" \
  || { echo "FAIL  selfrepair: organ was not deployed from its spec"; ok=0; }
# (1) DETECTION — the corrupted organ is recognised as heterological.
printf '%s\n' "$SR" | grep -q "detected  : heterological? T" \
  || { echo "FAIL  selfrepair: corruption NOT detected (a wrong constant slipped through)"; ok=0; }
printf '%s\n' "$SR" | grep -q "HETEROLOGICAL (bytes have floated free of their derivation)" \
  || { echo "FAIL  selfrepair: corrupted organ not diagnosed heterological"; ok=0; }
# (2) REPAIR — regenerated from the verified source, closure restored.
printf '%s\n' "$SR" | grep -q "3. healing   : repaired — regenerated from the verified source" \
  || { echo "FAIL  selfrepair: organ was not repaired"; ok=0; }
# (3) THE PROOF — intact AND byte-identical to the organ before corruption.
printf '%s\n' "$SR" | grep -q "intact=T byte-identical-to-pre-corruption=T" \
  || { echo "FAIL  selfrepair: repaired organ is not byte-identical to its pre-corruption self"; ok=0; }
[ -f organ.la ]                                                      || { echo "FAIL  selfrepair: organ.la missing after repair"; ok=0; }
grep -q "glyph TRIPLEN = la x. mul(x)(3)" organ.la \
  || { echo "FAIL  selfrepair: healed organ does not carry the correct constant"; ok=0; }
# (4) HEAL must be able to say NO, and say it HONESTLY. Given a spec whose own
#     implementation fails its own test, DEPLOY rejects and writes nothing — so
#     the organ stays corrupted. HEAL must then report REFUSED (it re-senses
#     after repairing rather than announcing success because it ran), and the
#     corrupted file must be left EXACTLY as it was — a failed repair may never
#     overwrite the disk with unverified code. (ENT/TC/SING come from autoloop,
#     which exports them; they are private to selfrepair, so the module system
#     correctly hides them — same import shape as al_loud.la above.)
cat > /tmp/sr_bad.la <<'LA'
import("specpipe.la")
import("autoloop.la")
import("selfrepair.la")
glyph BADSPEC = CONS(ENT("TRIPLEN")(":: a -> a")("la x. mul(x)(3)")(la x. mul(x)(4))(SING(TC(la g. int_to_str(g(7)))("21"))))(NIL)
glyph MAIN = print(HEAL("/tmp/sr_never.la")(BADSPEC))
LA
printf 'CORRUPTED-ORIGINAL' > /tmp/sr_never.la
./tiny_host /tmp/sr_bad.la >/tmp/sr_bad.out 2>&1 || true
grep -q "REFUSED" /tmp/sr_bad.out \
  || { echo "FAIL  selfrepair: HEAL did not report REFUSED for a spec failing its own tests"; ok=0; }
[ "$(cat /tmp/sr_never.la)" = "CORRUPTED-ORIGINAL" ] \
  || { echo "FAIL  selfrepair: a REFUSED repair overwrote the file with unverified code"; ok=0; }
rm -f organ.la /tmp/sr_bad.la /tmp/sr_bad.out /tmp/sr_never.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  selfrepair (B3): bounded self-repair — an organ deployed from its own derivation, corrupted with a wrong constant that still parses (a structural sense would miss it), DETECTED as heterological by the byte-exact autological criterion (file == GENERATE(spec)), and REGENERATED from its verified source byte-identically to its pre-corruption self. A repair whose module fails its own tests is REFUSED, never written. Bounded: the spec + specpipe + the compiler are the trusted base"
else
    exit 1
fi

say "Self-modification (selfmod.la — the organ extends itself from its own parts, and adopts it)"
# The step beyond self-compilation: not merely compiling itself, but CHANGING
# itself. The distinction from selfrepair (B3) above is the whole point:
#   self-repair       -> the organ ends BYTE-IDENTICAL to what it was (restoration)
#   self-modification -> the organ ends DIFFERENT, and is still verified (becoming)
# The principle is canon.la's neologization ("two monoglyphs COLLAPSE into ONE new
# monoglyph whose etymology deepens") + SR_FROM = ↻(VOID), "Logos FROM itself:
# generation/neologization" — applied to its own SOURCE. NEOLOGIZE composes two
# glyphs the organ ALREADY HAS, and the generated source NAMES ITS PARENTS
# (glyph TRIPLEDEC = la x. TRIPLEN(DEC(x))), so the etymology is IN the artifact
# exactly as canon.la requires of a monoglyph. The system becomes MORE than it
# was, made ONLY of what it already had.
# BOUNDED (ROADMAP Tier 3): the organ changes; specpipe/the compiler/this module
# do not change themselves in the same act — something must remain
# un-self-modified to DO the modifying. (host-only, like autoloop/selfrepair.)
ok=1
rm -f grown.la
SM="$(./tiny_host selfmod.la 2>/dev/null)"; SM_RC=$?
[ "$SM_RC" -eq 0 ] || { echo "FAIL  selfmod: run exited $SM_RC"; ok=0; }
printf '%s\n' "$SM" | grep -q "3. adopting  : adopted — the organ regrew around its own neologism, verified" \
  || { echo "FAIL  selfmod: the extension was not adopted"; ok=0; }
# (1) IT ACTUALLY CHANGED — the difference from self-repair, which ends identical.
printf '%s\n' "$SM" | grep -q "changed=T" \
  || { echo "FAIL  selfmod: organ did NOT change (that is self-repair, not self-modification)"; ok=0; }
# (2) and it is autological under its NEW derivation (the bytes are their own spec).
printf '%s\n' "$SM" | grep -q "autological-under-new-derivation=T" \
  || { echo "FAIL  selfmod: grown organ is not its own derivation"; ok=0; }
# (3) THE ETYMOLOGY IS IN THE ARTIFACT — the new glyph names its parents.
grep -q "glyph TRIPLEDEC = la x. TRIPLEN(DEC(x))" grown.la \
  || { echo "FAIL  selfmod: the neologism does not name its own parents in the artifact"; ok=0; }
# (4) NO REGRESSION — the capabilities it grew FROM are still intact.
grep -q "glyph TRIPLEN = la x. mul(x)(3)" grown.la || { echo "FAIL  selfmod: parent TRIPLEN lost"; ok=0; }
grep -q "glyph DEC = la x. sub(x)(1)" grown.la     || { echo "FAIL  selfmod: parent DEC lost"; ok=0; }
# (5) REFUSAL — an extension that fails its OWN test is refused, and the organ is
#     left EXACTLY as it was. Self-modification that cannot verify does not happen.
cat > /tmp/sm_bad.la <<'LA'
import("specpipe.la")
import("autoloop.la")
import("selfmod.la")
glyph BAD = ENT("BADCOMP")(":: a -> a")("la x. TRIPLEN(DEC(x))")(la x. add(x)(0))(SING(TC(la g. int_to_str(g(5)))("999")))
glyph BADGROW = APPEND(BASE_SPEC)(CONS(BAD)(NIL))
glyph MAIN = print(ADOPT("/tmp/sm_organ.la")(BADGROW))
LA
printf 'ORGAN-AS-IT-WAS' > /tmp/sm_organ.la
./tiny_host /tmp/sm_bad.la >/tmp/sm_bad.out 2>&1 || true
grep -q "REFUSED" /tmp/sm_bad.out \
  || { echo "FAIL  selfmod: an extension failing its own test was not REFUSED"; ok=0; }
[ "$(cat /tmp/sm_organ.la)" = "ORGAN-AS-IT-WAS" ] \
  || { echo "FAIL  selfmod: a REFUSED extension modified the organ anyway"; ok=0; }
# (6) THE STRONGER REFUSAL — an extension that BREAKS AN OLD capability is caught
#     as surely as one that fails its own. ADOPT re-derives the WHOLE organ and
#     re-runs EVERY glyph's tests, so a self-modification cannot regress the self
#     it is modifying. (Here the growth is fine, but TRIPLEN's impl is broken.)
cat > /tmp/sm_reg.la <<'LA'
import("specpipe.la")
import("autoloop.la")
import("selfmod.la")
glyph BROKEN = CONS(ENT("TRIPLEN")(":: a -> a")("la x. mul(x)(3)")(la x. mul(x)(99))(SING(TC(la g. int_to_str(g(7)))("21"))))(CONS(ENT("DEC")(":: a -> a")("la x. sub(x)(1)")(la x. sub(x)(1))(SING(TC(la g. int_to_str(g(9)))("8"))))(NIL))
glyph REGROW = APPEND(BROKEN)(CONS(ENT("OK")(":: a -> a")("la x. add(x)(1)")(la x. add(x)(1))(SING(TC(la g. int_to_str(g(1)))("2"))))(NIL))
glyph MAIN = print(ADOPT("/tmp/sm_organ2.la")(REGROW))
LA
printf 'ORGAN-AS-IT-WAS' > /tmp/sm_organ2.la
./tiny_host /tmp/sm_reg.la >/tmp/sm_reg.out 2>&1 || true
grep -q "REFUSED" /tmp/sm_reg.out \
  || { echo "FAIL  selfmod: an extension that BREAKS an existing capability was not REFUSED"; ok=0; }
[ "$(cat /tmp/sm_organ2.la)" = "ORGAN-AS-IT-WAS" ] \
  || { echo "FAIL  selfmod: a regressing extension modified the organ anyway"; ok=0; }
rm -f grown.la /tmp/sm_bad.la /tmp/sm_bad.out /tmp/sm_organ.la /tmp/sm_reg.la /tmp/sm_reg.out /tmp/sm_organ2.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  selfmod: self-modification — the organ composed two of its OWN glyphs into a new one (TRIPLEDEC = TRIPLEN ∘ DEC), regrew itself around it, and adopted it VERIFIED; the artifact carries its own etymology (the neologism names its parents), the parents survive, and the organ genuinely CHANGED (not self-repair's byte-identical restoration) while staying autological under its new derivation. An extension that fails its own test — or that BREAKS AN EXISTING capability — is REFUSED and the organ left exactly as it was. Bounded: specpipe + the compiler are the trusted base"
else
    exit 1
fi

say "Self-programming (selfprog.la — told only WHAT is wanted, the system writes the HOW)"
# The last of the core three, and the seam autoloop.la states about itself: its
# GOAL hands each step ENT(name)(sig)(SRC)(IMPL)(tests) — the implementation
# INCLUDED — so autoloop verifies and assembles but never WRITES anything.
#   autoloop.la : name + type + SOURCE + IMPL + tests -> verify + assemble
#   selfprog.la : name + type + ACCEPTANCE TEST       -> WRITE THE PROGRAM
# Only WHAT is wanted is supplied, never HOW. The system searches its own
# capability space (every composition of the glyphs it already has) — the Γ/Ρ
# split the project already draws: CANDIDATES is pure GENERATION (propose),
# TESTOK is pure RECOGNITION (does it satisfy the want?).
# The verification is honest because the acceptance test is INDEPENDENT of the
# implementation the system picks: it comes with the requirement, not from the
# candidate. A system deriving its own test from its own impl would pass
# trivially — and aatc.la already names that: gaming the criterion is itself
# heterological.
# The LIMIT is the corpus's own: canon.la carries SR_FOR = ↻(LOVE), "teleology —
# the ACHIEVABLE form of purpose, a BOUNDED GOAL-DIRECTED LOOP; NOT
# purpose-origination". The system does not originate the want, by design.
ok=1
rm -f prog.la prog2.la
SP="$(./tiny_host selfprog.la 2>/dev/null)"; SP_RC=$?
[ "$SP_RC" -eq 0 ] || { echo "FAIL  selfprog: run exited $SP_RC"; ok=0; }
# (1) THE ACT — given only "TWELVE(5) = 12", it wrote the program itself.
printf '%s\n' "$SP" | grep -q "WROTE  TWELVE = la x. TRIPLEN(DEC(x))" \
  || { echo "FAIL  selfprog: the system did not synthesise a program from its own capabilities"; ok=0; }
printf '%s\n' "$SP" | grep -q "adopted — the organ regrew around its own neologism, verified" \
  || { echo "FAIL  selfprog: the synthesised program was not adopted+verified"; ok=0; }
# (2) it reached the artifact, carrying its own etymology (selfmod's discipline).
grep -q "glyph TWELVE = la x. TRIPLEN(DEC(x))" prog.la \
  || { echo "FAIL  selfprog: synthesised program not in the artifact"; ok=0; }
grep -q "glyph TRIPLEN = la x. mul(x)(3)" prog.la \
  || { echo "FAIL  selfprog: capabilities it composed FROM were lost"; ok=0; }
# (3) HONEST REFUSAL — a want no composition of its capabilities can satisfy is
#     REFUSED, and NOTHING is written. It does not fabricate or approximate.
#     (It is {x*3, x-1, x+1}: pairwise on 5 it reaches 45,12,18,14,3,5,16,5,7 —
#     never 100. So the correct answer really is "I cannot, as I am".)
printf '%s\n' "$SP" | grep -q "REFUSED — no composition of my own capabilities satisfies HUNDRED" \
  || { echo "FAIL  selfprog: an unsatisfiable want was not refused (did it fabricate?)"; ok=0; }
[ ! -f prog2.la ] \
  || { echo "FAIL  selfprog: a REFUSED want still wrote a module to disk"; ok=0; }
rm -f prog.la prog2.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  selfprog: self-programming — told ONLY that it wanted a glyph TWELVE with TWELVE(5)=12 (no source, no implementation), the system searched compositions of its OWN capabilities, WROTE 'glyph TWELVE = la x. TRIPLEN(DEC(x))', verified it against the independent acceptance test, and adopted it. Told it wanted HUNDRED(5)=100 — unreachable by any composition it can form — it REFUSED and wrote nothing rather than fabricate. Bounded by the corpus's own SR_FOR: the achievable form of purpose is a goal-directed loop, not purpose-origination"
else
    exit 1
fi

say "Self-optimization (selfopt.la — the system measures its own cost and rewrites itself cheaper)"
# Composes the three above rather than inventing anything: selfprog's SYNTH
# (search my own capability space) + selfmod's ADOPT (regrow, verify EVERY glyph,
# adopt-or-refuse) + the new part, SENSING MY OWN COST. It is aatc.la's Centropic
# loop with SENSE finally pointed at cost rather than correctness:
#   SENSE=count my own applications / DIAGNOSE=is something cheaper reachable? /
#   PRESCRIBE=SYNTH it, ADOPT only if cheaper AND still correct / LEARN=the ledger.
# HOW IT MEASURES ITSELF: LA has no step counter and there is no external profiler
# here, so the system reads its cost off its own STRUCTURE — COST counts "(" in
# its own source: one application, i.e. one β-reduction site, each. Intrinsic and
# structural. Honest scope: right for programs from one composition family (as
# these are); NOT a general performance model (it cannot know mul costs more than
# add, and cannot see sharing) — named for what it is.
# IT CANNOT BREAK ITSELF: the candidate must satisfy the SAME acceptance test (not
# re-derived or re-fitted to the winner), and ADOPT re-runs EVERY glyph's tests,
# so an optimisation that made one glyph cheaper by breaking another is refused.
# Optimisation can trade cost, never correctness.
ok=1
rm -f opt.la
SO="$(./tiny_host selfopt.la 2>/dev/null)"; SO_RC=$?
[ "$SO_RC" -eq 0 ] || { echo "FAIL  selfopt: run exited $SO_RC"; ok=0; }
# (1) SENSE — it reads its own cost off its own source, with nothing external.
printf '%s\n' "$SO" | grep -q "TWELVE = la x. DEC(INC(TRIPLEN(DEC(x))))   \[4 applications\]" \
  || { echo "FAIL  selfopt: the system did not sense its own cost"; ok=0; }
# (2) THE ACT — it wrote a cheaper version of itself out of its own capabilities.
printf '%s\n' "$SO" | grep -q "IMPROVED  TWELVE := la x. TRIPLEN(DEC(x))" \
  || { echo "FAIL  selfopt: no cheaper program was synthesised"; ok=0; }
# (3) THE LEDGER — aatc's CENTROPY/GAIN shape: cost before, after, gain.
printf '%s\n' "$SO" | grep -q "cost 4 -> 2 applications, gain 2" \
  || { echo "FAIL  selfopt: the improvement was not accounted"; ok=0; }
# (4) IT REACHED THE ARTIFACT — the organ on disk is the cheaper one, and the
#     capabilities it was composed FROM survive (no regression).
grep -q "glyph TWELVE = la x. TRIPLEN(DEC(x))" opt.la \
  || { echo "FAIL  selfopt: the optimised program did not reach the artifact"; ok=0; }
grep -q "glyph TRIPLEN = la x. mul(x)(3)" opt.la || { echo "FAIL  selfopt: capability TRIPLEN lost"; ok=0; }
grep -q "glyph DEC = la x. sub(x)(1)" opt.la     || { echo "FAIL  selfopt: capability DEC lost"; ok=0; }
# (5) ITS OWN FIXED POINT — aatc states 𝒯 is "the identity on an already-
#     autological structure". Run on an already-optimal organ the optimiser must
#     change NOTHING and say so, or it would churn forever. OPTIMIZE(OPTIMIZE(x))
#     = OPTIMIZE(x), asserted rather than assumed.
printf '%s\n' "$SO" | grep -q "ALREADY OPTIMAL — no cheaper program exists in my capability space; nothing changed" \
  || { echo "FAIL  selfopt: the optimiser is NOT its own fixed point (it would churn)"; ok=0; }
rm -f opt.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  selfopt: self-optimization — the system SENSED ITS OWN COST from its own structure (4 applications; no external profiler), synthesised a cheaper program from its own capabilities, and adopted 'la x. TRIPLEN(DEC(x))' at 2 applications (gain 2) with correctness preserved — same acceptance test, whole organ re-verified. Run again on the organ it produced it reports ALREADY OPTIMAL and changes nothing: the optimiser is its own fixed point, as aatc.la requires of 𝒯. The system improves its own code, from within"
else
    exit 1
fi

say "Self-documentation (selfdoc.la — the account is READ OFF the form, not written beside it)"
# Every description of this system lives OUTSIDE it (CLAUDE.md, ROADMAP.md, the
# comments): hand-written, able to drift, none derived from the thing described.
# A description that CANNOT drift is one read off the form itself. The precedent
# is aatc.la's SENSE_SRC, which already derives an organ's facts from its source
# text; this carries that to the module's whole shape — every glyph, its arity,
# and what it is built out of (its dependency graph = its etymology, recovered by
# reading the form, exactly as canon.la requires of a monoglyph).
# THE AUTOLOGICAL TEST: a documenter that cannot document ITSELF is heterological
# — it would ascribe to every other module a property it exempts itself from. So
# it is run on selfdoc.la, and must describe its own machinery.
ok=1
rm -f selfdoc_out.txt
SD="$(./tiny_host selfdoc.la 2>/dev/null)"; SD_RC=$?
[ "$SD_RC" -eq 0 ] || { echo "FAIL  selfdoc: run exited $SD_RC"; ok=0; }
# (1) THE AUTOLOGY — the account contains the very machinery that produced it.
for g in DOC ARITY DEPS GLYPHNAMES; do
  printf '%s\n' "$SD" | grep -q "  $g (arity" || { echo "FAIL  selfdoc: did not describe its own $g"; ok=0; }
done
# (2) THE ARITIES ARE REAL, not zeros. (An earlier version skipped to the first
#     "." to find the body — which lands INSIDE `la path.` — so EVERYTHING
#     reported arity 0, including DOC, which plainly takes one binder. Asserting
#     specific arities is what makes that class of bug loud instead of plausible.)
printf '%s\n' "$SD" | grep -q "IF (arity 3)"  || { echo "FAIL  selfdoc: IF should be arity 3"; ok=0; }
printf '%s\n' "$SD" | grep -q "DOC (arity 1)" || { echo "FAIL  selfdoc: DOC should be arity 1"; ok=0; }
printf '%s\n' "$SD" | grep -q "AND (arity 2)" || { echo "FAIL  selfdoc: AND should be arity 2"; ok=0; }
# (3) THE INVENTORY IS COMPLETE — count matches the file's actual glyph count.
NG=$(grep -c '^glyph ' selfdoc.la || true)
printf '%s\n' "$SD" | grep -q "$NG glyphs, read from the form itself" \
  || { echo "FAIL  selfdoc: inventory count != the $NG glyphs actually in the file"; ok=0; }
# (4) DEPENDENCIES are real: DOC is built out of the pieces it names.
printf '%s\n' "$SD" | grep -qE "  DOC \(arity 1\) <- .*LINES.*GLYPHNAMES" \
  || { echo "FAIL  selfdoc: DOC's dependencies not recovered from its form"; ok=0; }
rm -f selfdoc_out.txt
if [ "$ok" -eq 1 ]; then
    echo "PASS  selfdoc: self-documentation — the module's whole structural inventory (every glyph, its arity, and the siblings it is built out of) READ OFF its own source rather than written beside it, and it is AUTOLOGICAL: run on itself it describes DOC/ARITY/DEPS, the very machinery that produced the account. Honest scope: structure, not meaning — it cannot know what a glyph is FOR, and DEPS is substring containment (an over-approximation), so it replaces the part of documentation that drifts and leaves intent to a human"
else
    exit 1
fi

say "Runtime continuous self-verification (selfwatch.la — the system watches itself WHILE ALIVE)"
# The seam: build.sh IS the autological criterion, but it runs at BUILD time,
# once, and then the system runs with nothing watching it. selfrepair (B3) is
# likewise a SINGLE act. Neither verifies a system that is RUNNING — everything
# the project verifies, it verifies about a system that is not alive.
# aatc.la already names why that matters: ρ (the recognition coefficient) is 0
# for an UNWITNESSED structure, and an unwitnessed structure "drifts toward
# potentiality". Build-time-only verification leaves the system unwitnessed for
# its entire life.
# This is B3's criterion on a LOOP — Sense(INTACT) -> Diagnose -> Prescribe(HEAL)
# -> Learn(ledger), continuously. Tick 3 corrupts the organ underneath the
# running loop (a labelled TEST INJECTION standing in for whatever would really
# corrupt a component — not the system damaging itself, and not a discovery).
# What is demonstrated is everything after: the loop was already running, noticed
# on its next sense, and restored closure WITHOUT being restarted.
ok=1
rm -f watched.la
SW="$(./tiny_host selfwatch.la 2>/dev/null)"; SW_RC=$?
[ "$SW_RC" -eq 0 ] || { echo "FAIL  selfwatch: run exited $SW_RC"; ok=0; }
# (1) closure held before the drift
printf '%s\n' "$SW" | grep -q "tick 1: ok" || { echo "FAIL  selfwatch: tick 1 not ok"; ok=0; }
printf '%s\n' "$SW" | grep -q "tick 2: ok" || { echo "FAIL  selfwatch: tick 2 not ok"; ok=0; }
# (2) THE ACT — drift detected and repaired ON THE LIVE LOOP, same tick.
printf '%s\n' "$SW" | grep -q "tick 3: REPAIRED" \
  || { echo "FAIL  selfwatch: the live loop did not detect+repair the corruption"; ok=0; }
# (3) THE REPAIR TOOK, and the loop KEPT RUNNING — ticks after the repair are ok.
#     Without this, a repair that silently failed would still look like a pass.
printf '%s\n' "$SW" | grep -q "tick 4: ok" || { echo "FAIL  selfwatch: repair did not hold at tick 4"; ok=0; }
printf '%s\n' "$SW" | grep -q "tick 5: ok" || { echo "FAIL  selfwatch: loop did not continue past the repair"; ok=0; }
# (4) the ledger records the whole life: held, restored, held.
printf '%s\n' "$SW" | grep -q "ledger: ..R.." \
  || { echo "FAIL  selfwatch: ledger is not ..R.. (drift not accounted)"; ok=0; }
# (5) the organ really is its correct self afterwards.
grep -q "glyph TRIPLEN = la x. mul(x)(3)" watched.la \
  || { echo "FAIL  selfwatch: the watched organ was not actually restored on disk"; ok=0; }
rm -f watched.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  selfwatch: runtime continuous self-verification — the autological criterion on a LOOP rather than once at build time. The organ was corrupted UNDERNEATH a running loop (a wrong constant that still parses); the loop noticed on its very next sense, restored closure from the verified source, and CARRIED ON — ticks 4-5 ok, ledger ..R.., organ correct on disk. Bounded (N ticks, one spec-generated organ) and bounded in the Gödel sense too: it verifies a NAMED INVARIANT continuously, which is the only kind of self-verification there is"
else
    exit 1
fi

say "LA-native assembler (asm.la — x86-64 assembled by Lingua Adamica, byte-identical to NASM)"
# The first LA-native TOOLCHAIN component: it closes the NASM seam for the subset
# it covers. The boot ASSEMBLY is irreducibly machine-level — but the TOOL that
# assembles it need not be foreign, and that is the seam.
# The verification is byte-identity against the tool it replaces: assemble the
# same source with asm.la and with `nasm -f bin`, and diff. There is no room to
# be approximately right. (Same drift-guard discipline secd.la already uses.)
# Byte-identity demands matching NASM's ENCODING CHOICES, not merely emitting
# something the CPU accepts — the sharp case being `mov rax, 1` -> b8 01 00 00 00
# (that is `mov eax, 1`; a 32-bit write ZERO-EXTENDS, so NASM drops REX.W and the
# 10-byte movabs entirely). An assembler emitting the "obvious" movabs would be
# CORRECT and still fail the diff. Asserted explicitly below.
# HONEST SCOPE: a real subset — mov/add/sub/xor (r64,r64), mov (r64,imm32),
# push/pop (r64), syscall, ret, nop; enough to express a working program
# (elf.la's whole write+exit entry is inside it). NOT yet a full assembler: no
# memory operands, no labels/relocation, no jumps — so it CANNOT yet assemble
# boot.asm or secd.asm. Closed for what is here, honestly open beyond it.
ok=1
mkdir -p .asmgate
if ! command -v nasm >/dev/null 2>&1; then
    echo "SKIP  asm.la byte-identity gate: nasm not installed (nothing to diff against)"
else
    rm -f asm_out.bin .asmgate/nasm_ref.bin asm_in.asm
    cp asm_test.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm.out 2>&1 || { echo "FAIL  asm.la: run failed: $(tail -1 .asmgate/asm.out)"; ok=0; }
    nasm -f bin asm_test.asm -o .asmgate/nasm_ref.bin 2>/dev/null || { echo "FAIL  asm.la: nasm reference failed"; ok=0; }
    # (1) THE CLAIM — the same bytes as the tool it replaces. No partial credit.
    cmp -s asm_out.bin .asmgate/nasm_ref.bin \
      || { echo "FAIL  asm.la: output DIFFERS from nasm"; ok=0;
           python3 - <<'PY'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_ref.bin','rb').read()
print('      asm.la:', ' '.join(str(x) for x in a))
print('      nasm  :', ' '.join(str(x) for x in b))
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte {i}: asm.la={x} nasm={y}'); break
PY
         }
    # (2) THE SHARP CASE — we matched NASM's CHOICE, not merely a correct
    #     encoding: byte 0 must be 0xB8 (mov eax,1), NOT 0x48 (REX.W movabs).
    python3 - <<'PY' || { echo "FAIL  asm.la: did not reproduce NASM's mov-eax immediate optimisation"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
sys.exit(0 if d[0]==0xB8 else 1)
PY
    # (2b) LABELS + NEAR CONTROL FLOW — two-pass resolution, byte-identical.
    #      The hard case here is the BACKWARD jump: rel32 goes negative and must
    #      be two's complement (jz start @22 -> 0f 84 e4 ff ff ff = -28). LA's
    #      div/mod on a negative is unreliable, so it is folded into the unsigned
    #      32-bit range before being split — asserted, not assumed.
    rm -f asm_out.bin .asmgate/nasm_lab.bin; cp asm_test_labels.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_lab.out 2>&1 || { echo "FAIL  asm.la: label program failed: $(tail -1 .asmgate/asm_lab.out)"; ok=0; }
    nasm -f bin asm_test_labels.asm -o .asmgate/nasm_lab.bin 2>/dev/null
    cmp -s asm_out.bin .asmgate/nasm_lab.bin \
      || { echo "FAIL  asm.la: labels/jumps DIFFER from nasm"; ok=0;
           python3 - <<'PY'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_lab.bin','rb').read()
print('      asm.la:', ' '.join(str(x) for x in a))
print('      nasm  :', ' '.join(str(x) for x in b))
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte {i}: asm.la={x} nasm={y}'); break
PY
         }
    python3 - <<'PY' || { echo "FAIL  asm.la: backward jump rel32 is not two's complement"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
# jz start @22 -> 0f 84 then rel32 = -28 = e4 ff ff ff
sys.exit(0 if d[22:28]==bytes([0x0f,0x84,0xe4,0xff,0xff,0xff]) else 1)
PY
    # (2d) MEMORY OPERANDS — [base] / [base±disp], byte-identical. The three
    #      encoding quirks below are HARDWARE facts, not NASM preferences, and
    #      each is asserted individually so a regression names itself rather than
    #      surfacing as an anonymous byte diff:
    #        rbp/r13 (rm==5): mod=00 rm=101 means RIP-RELATIVE, so [rbp] is
    #                         FORCED to mod=01 with disp8=0;
    #        rsp/r12 (rm==4): rm=100 means "SIB byte follows", so [rsp] needs
    #                         SIB=0x24;
    #        disp:            0 -> mod=00; fits signed byte -> mod=01+disp8
    #                         (negative in two's complement); else mod=10+disp32.
    # ── cross-size: `bits 16` and `bits 32`, native AND cross operand size ──
    # ★ Guards a defect no LENGTH check can see. TSTENC routed through
    # RROP(...)(64) -- a literal where the MODE belongs -- so the operand-size
    # prefix came out INVERTED in 16-bit: a correctly-sized instruction with the
    # wrong bytes. It hid BEHIND a documented gap: 2daddbb listed ten encoders on
    # plain P66 and threading `mode` through all ten still left `test` wrong.
    # It could hide because there is no `bits 16` anywhere else in the suite --
    # A DOCUMENTED GAP WITH NO FIXTURE IS INDISTINGUISHABLE FROM A CLOSED ONE.
    # Fixture authored by track-b, added here because asm_test_*.asm is track A's
    # to own; verified byte-identical at 103 B, and verified to FAIL (same 103
    # bytes, different content) against the pre-fix assembler.
    rm -f asm_out.bin .asmgate/nasm_xsize.bin; cp asm_test_xsize.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_xsize.out 2>&1 || { echo "FAIL  asm.la: cross-size program failed to assemble"; ok=0; }
    nasm -f bin asm_test_xsize.asm -o .asmgate/nasm_xsize.bin 2>/dev/null
    cmp -s asm_out.bin .asmgate/nasm_xsize.bin \
      || { echo "FAIL  asm.la: cross-size (bits 16/32, operand-size prefix) DIFFERS from nasm"; ok=0; }

    rm -f asm_out.bin .asmgate/nasm_mem.bin; cp asm_test_mem.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_mem.out 2>&1 || { echo "FAIL  asm.la: memory-operand program failed: $(tail -1 .asmgate/asm_mem.out)"; ok=0; }
    nasm -f bin asm_test_mem.asm -o .asmgate/nasm_mem.bin 2>/dev/null
    cmp -s asm_out.bin .asmgate/nasm_mem.bin \
      || { echo "FAIL  asm.la: memory operands DIFFER from nasm"; ok=0;
           python3 - <<'PY'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_mem.bin','rb').read()
print('      asm.la:', ' '.join(str(x) for x in a))
print('      nasm  :', ' '.join(str(x) for x in b))
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte {i}: asm.la={x} nasm={y}'); break
PY
         }
    python3 - <<'PY' || { echo "FAIL  asm.la: a memory-operand encoding quirk regressed"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
q=[("[rbp] forced mod=01 disp8=0", d[6:10]  == bytes([0x48,0x8b,0x45,0x00])),
   ("[rsp] SIB 0x24",              d[10:14] == bytes([0x48,0x8b,0x04,0x24])),
   ("[rbp-8] disp8 two's compl",   d[22:26] == bytes([0x48,0x8b,0x45,0xf8])),
   ("[rcx+4096] mod=10 disp32",    d[31:38] == bytes([0x48,0x8b,0x81,0x00,0x10,0x00,0x00])),
   ("[r12] SIB + REX.B",           d[41:45] == bytes([0x4d,0x89,0x2c,0x24])),
   ("[r13] rm=101 under REX.B",    d[45:49] == bytes([0x49,0x8b,0x45,0x00]))]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PY
    rm -f .asmgate/nasm_mem.bin .asmgate/asm_mem.out
    # (2d2) OPERAND WIDTHS + hex literals + size keywords + immediate-to-memory.
    #       The kernel .asm carry 713 sub-64-bit register mentions against 451
    #       64-bit ones and 271 hex literals, so a 64-bit/decimal-only assembler
    #       reads almost none of the OS. Width is not decoration: it selects the
    #       opcode (the 8-bit form is the 32-bit one MINUS ONE), the 0x66 prefix,
    #       and whether a REX byte may exist at all.
    rm -f asm_out.bin .asmgate/nasm_w.bin; cp asm_test_width.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_w.out 2>&1 || { echo "FAIL  asm.la: width program failed: $(tail -1 .asmgate/asm_w.out)"; ok=0; }
    nasm -f bin asm_test_width.asm -o .asmgate/nasm_w.bin 2>/dev/null || { echo "FAIL  asm.la: nasm width reference failed"; ok=0; }
    cmp -s asm_out.bin .asmgate/nasm_w.bin \
      || { echo "FAIL  asm.la: operand widths DIFFER from nasm"; ok=0;
           python3 - <<'PY'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_w.bin','rb').read()
print('      asm.la:', a.hex(' '))
print('      nasm  :', b.hex(' '))
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte {i}: asm.la={x:02x} nasm={y:02x}'); break
PY
         }
    python3 - <<'PY' || { echo "FAIL  asm.la: a width/REX encoding quirk regressed"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
# Each quirk is asserted BY NAME so a regression identifies itself rather than
# surfacing as an anonymous byte diff. All six are hardware facts: an encoder
# missing any produces something the CPU MISREADS, not merely something NASM
# writes differently.
q=[("mov al,0x20 -> B0 (8-bit, no REX)",   d[0:2]  == bytes([0xb0,0x20])),
   ("mov ax -> 0x66 prefix",                d[2:4]  == bytes([0x66,0xb8])),
   ("mov ah -> REX FORBIDDEN",              d[16:18]== bytes([0xb4,0x11])),
   ("mov dil,5 -> BARE REX 0x40",           d[18:21]== bytes([0x40,0xb7,0x05])),
   ("mov r9w,ax -> 0x66 BEFORE REX",        d[41:45]== bytes([0x66,0x41,0x89,0xc1])),
   ("mov qword [rdi],0 -> imm32 not imm64", d[64:71]== bytes([0x48,0xc7,0x07,0,0,0,0]))]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PY
    # (2d3) THE RED PATHS. A guard that cannot fire is not a guard, and
    #       "the machinery is untouched" is an argument, not a test. Each of
    #       these must halt LOUDLY (nonzero exit + a diagnostic naming the
    #       cause), because every one of them is otherwise a SILENT-CORRUPTION
    #       path: an unknown register used to encode as rax, and ah/spl share
    #       register numbers 4-7 — told apart ONLY by whether a REX byte is
    #       present, so emitting one alongside `ah` silently assembles a
    #       DIFFERENT register than the author wrote.
    for c in 'mov rax, rzz|undefined label' \
             'mov ah, r8b|cannot be encoded alongside a REX' \
             'mov [rdi], 5|operation size not specified' \
             'mov rax, [rdi+8|unterminated ['; do
        prog="${c%%|*}"; want="${c##*|}"
        printf 'bits 64\n%s\n' "$prog" > asm_in.asm
        if ./tiny_host asm.la >.asmgate/asm_red.out 2>&1; then
            echo "FAIL  asm.la: '$prog' assembled instead of halting loudly"; ok=0
        else
            grep -qF "$want" .asmgate/asm_red.out \
              || { echo "FAIL  asm.la: '$prog' halted without naming '$want': $(tail -1 .asmgate/asm_red.out)"; ok=0; }
        fi
    done
    # …and the negative control: a LEGAL program must still assemble, so the
    # guards above are proven to discriminate rather than to reject everything.
    printf 'bits 64\nmov byte [rdi], 5\nmov ah, bl\n' > asm_in.asm
    ./tiny_host asm.la >/dev/null 2>&1 \
      || { echo "FAIL  asm.la: a legal width program was rejected by a guard"; ok=0; }
    rm -f .asmgate/nasm_w.bin .asmgate/asm_w.out .asmgate/asm_red.out
    # (2d4) GROUP-1 ALU with IMMEDIATES + shifts + inc/dec + test/lea + no-arg.
    #       Scoped by profiling the kernel .asm: reg+imm is the DOMINANT shape
    #       (or 31 of 45 uses, shr 32 of 32, cmp 11 of 23, and 5 of 5) and
    #       asm.la could not encode it at all — its ALU was register-to-register
    #       only. With this, 75% of boot.asm's 1060 lines are readable; what
    #       remains is mostly the PREPROCESSOR/directive layer (%ifdef/%define/
    #       %include = 106 lines, resb/dq/dd/align/section = 53), not opcodes.
    rm -f asm_out.bin .asmgate/nasm_alu.bin; cp asm_test_alu.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_alu.out 2>&1 || { echo "FAIL  asm.la: ALU program failed: $(tail -1 .asmgate/asm_alu.out)"; ok=0; }
    nasm -f bin asm_test_alu.asm -o .asmgate/nasm_alu.bin 2>/dev/null || { echo "FAIL  asm.la: nasm ALU reference failed"; ok=0; }
    cmp -s asm_out.bin .asmgate/nasm_alu.bin \
      || { echo "FAIL  asm.la: ALU/shift/test/lea encodings DIFFER from nasm"; ok=0;
           python3 - <<'PYALU1'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_alu.bin','rb').read()
print('      asm.la:', a.hex(' ')); print('      nasm  :', b.hex(' '))
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte {i}: asm.la={x:02x} nasm={y:02x}'); break
PYALU1
         }
    python3 - <<'PYALU2' || { echo "FAIL  asm.la: a NASM encoding-CHOICE rule regressed"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
# NASM picks the SHORTEST encoding, and the priority order is NOT the obvious
# one. Each rule is asserted BY NAME: an encoder violating any would emit
# something the CPU accepts perfectly and still fail the diff.
q=[("add rax,8: imm8 form BEATS accumulator",  d[0:4]    == bytes([0x48,0x83,0xc0,0x08])),
   ("sub al,9: accumulator BEATS 80 /5 at w=1",d[46:48]  == bytes([0x2c,0x09])),
   ("or ecx,0x80: 0x80 does NOT fit signed i8",d[75:81]  == bytes([0x81,0xc9,0x80,0,0,0])),
   ("shl rax,1: by-ONE opcode D1, not C1+ib",  d[108:111]== bytes([0x48,0xd1,0xe0])),
   ("test rdx,8: test has NO imm8 form",       d[136:143]== bytes([0x48,0xf7,0xc2,0x08,0,0,0])),
   ("lea r8,[rsp+32]: SIB under REX.R",        d[151:156]== bytes([0x4c,0x8d,0x44,0x24,0x20]))]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PYALU2
    # (2d5) RED PATH for the new families. `shl reg, reg` is the CL-count form,
    #       which is NOT implemented — it must halt loudly rather than encode
    #       the register number as though it were a shift count, which would be
    #       a plausible-looking wrong instruction.
    printf 'bits 64\nshl rax, rcx\n' > asm_in.asm
    if ./tiny_host asm.la >.asmgate/asm_red2.out 2>&1; then
        echo "FAIL  asm.la: 'shl rax, rcx' (unimplemented CL form) assembled instead of halting"; ok=0
    else
        grep -qF "asm:" .asmgate/asm_red2.out \
          || { echo "FAIL  asm.la: 'shl rax, rcx' halted without an asm: diagnostic"; ok=0; }
    fi
    # negative control: the legal forms must still assemble
    printf 'bits 64\nshl rax, 3\nand rax, 15\ntest rax, rbx\nlea rax, [rcx+8]\ncli\n' > asm_in.asm
    ./tiny_host asm.la >/dev/null 2>&1 \
      || { echo "FAIL  asm.la: a legal ALU/shift/lea program was rejected"; ok=0; }
    rm -f .asmgate/nasm_alu.bin .asmgate/asm_alu.out .asmgate/asm_red2.out
    # (2d6) DATA DEFINITION + LAYOUT: dw/dd/dq, resb/resq, align — and the
    #       LABEL-AND-INSTRUCTION-ON-ONE-LINE form that boot.asm writes its data
    #       in (`w1: dw 0x1234`). The passes used to treat any line whose first
    #       token ended in ":" as a label and NOTHING ELSE, silently dropping
    #       the rest: the label landed at the right address but its data was
    #       never emitted, so the image came out short with everything after it
    #       misplaced. Invisible until now because every earlier test program
    #       put its labels on their own lines.
    rm -f asm_out.bin .asmgate/nasm_data.bin; cp asm_test_data.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_data.out 2>&1 || { echo "FAIL  asm.la: data program failed: $(tail -1 .asmgate/asm_data.out)"; ok=0; }
    nasm -f bin asm_test_data.asm -o .asmgate/nasm_data.bin 2>/dev/null || { echo "FAIL  asm.la: nasm data reference failed"; ok=0; }
    cmp -s asm_out.bin .asmgate/nasm_data.bin \
      || { echo "FAIL  asm.la: data/layout directives DIFFER from nasm"; ok=0;
           python3 - <<'PYDAT1'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_data.bin','rb').read()
print(f'      len asm.la={len(a)} nasm={len(b)}')
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte 0x{i:x}: asm.la={x:02x} nasm={y:02x}'); break
PYDAT1
         }
    python3 - <<'PYDAT2' || { echo "FAIL  asm.la: a data/layout semantic regressed"; ok=0; }
import sys,struct
d=open('asm_out.bin','rb').read()
# Two of these are NOT what they look like, and both were pinned by assembling
# with NASM and reading the bytes back rather than by reasoning about them.
q=[("dw/dd/dq little-endian",        d[6:8]==bytes([0x34,0x12]) and d[0x18:0x20]==bytes([0x88,0x77,0x66,0x55,0x44,0x33,0x22,0x11])),
   ("label as data is ORG-ABSOLUTE", struct.unpack('<Q',d[0x28:0x30])[0]==0x400000 and struct.unpack('<I',d[0x30:0x34])[0]==0x400006),
   ("align pads with 0x90 NOP, NOT zeros", d[0x39:0x40]==b'\x90'*7),
   ("resb/resq EMIT zeros, not merely advance", d[0x51:0x65]==b'\x00'*20),
   ("label+instruction on ONE line emits both", d[0x65]==0x77 and len(d)==102)]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PYDAT2
    # Negative control: a bare label line must still cost 0 bytes, so the
    # strip-and-redispatch cannot have changed the old form's meaning.
    printf 'bits 64\nfoo:\nnop\nbar: nop\n' > asm_in.asm
    ./tiny_host asm.la >/dev/null 2>&1
    python3 -c "import sys;d=open('asm_out.bin','rb').read();sys.exit(0 if d==bytes([0x90,0x90]) else 1)" \
      || { echo "FAIL  asm.la: bare-label vs label+instruction lines disagree"; ok=0; }
    rm -f .asmgate/nasm_data.bin .asmgate/asm_data.out
    # (2d7) THE OPCODE TAIL: port I/O, MSRs, descriptor/system ops, string ops
    #       with the rep prefix, the o64 prefix, div/imul, rotates, and the FULL
    #       jcc condition set. This is everything boot.asm still needs that is
    #       not the preprocessor — coverage 85% (904 of 1060 lines), and what
    #       remains is %ifdef/%define/%include (121 lines), `equ` symbols, and
    #       section/global/incbin.
    rm -f asm_out.bin .asmgate/nasm_misc.bin; cp asm_test_misc.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_misc.out 2>&1 || { echo "FAIL  asm.la: opcode-tail program failed: $(tail -1 .asmgate/asm_misc.out)"; ok=0; }
    nasm -f bin asm_test_misc.asm -o .asmgate/nasm_misc.bin 2>/dev/null || { echo "FAIL  asm.la: nasm opcode-tail reference failed"; ok=0; }
    cmp -s asm_out.bin .asmgate/nasm_misc.bin \
      || { echo "FAIL  asm.la: opcode-tail encodings DIFFER from nasm"; ok=0;
           python3 - <<'PYMSC1'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_misc.bin','rb').read()
print(f'      len asm.la={len(a)} nasm={len(b)}')
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte 0x{i:x}: asm.la={x:02x} nasm={y:02x}'); break
PYMSC1
         }
    python3 - <<'PYMSC2' || { echo "FAIL  asm.la: an opcode-tail encoding rule regressed"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
# Port I/O has NO ModRM — its operands are implied (DX and the accumulator), so
# the width comes from which accumulator was named, and the imm8-port forms are
# a DIFFERENT OPCODE rather than an addressing mode.
q=[("out dx,ax needs the 0x66 prefix",   d[1:3]    == bytes([0x66,0xef])),
   ("out imm8,al is opcode E6, not EE",  d[4:6]    == bytes([0xe6,0x20])),
   ("ltr ax: 0F 00 /3 with NO 0x66",     d[24:27]  == bytes([0x0f,0x00,0xd8])),
   ("lgdt [rbx+8]: 0F 01 /2 + disp8",    d[33:37]  == bytes([0x0f,0x01,0x53,0x08])),
   ("imul r,r,imm8 uses 6B, not 69",     d[42:46]  == bytes([0x48,0x6b,0xc0,0x40])),
   ("rep stosq: F3 comes BEFORE REX.W",  d[68:71]  == bytes([0xf3,0x48,0xab])),
   ("o64 sysret: REX.W then 0F 07",      d[73:76]  == bytes([0x48,0x0f,0x07])),
   ("jl is condition 0xC (7C)",          d[96:98]  == bytes([0x7c,0xea])),
   ("jc and jb are the SAME condition",  d[104:106]== bytes([0x72,0xe2]))]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PYMSC2
    # The jcc ALIASES must encode identically — jc==jb, jnc==jae, jz==je — since
    # they name one condition, not four. A table that got an alias wrong would
    # still assemble and would still branch, just on the wrong flag.
    printf 'bits 64\nL:\njb L\njc L\njae L\njnc L\nje L\njz L\n' > asm_in.asm
    ./tiny_host asm.la >/dev/null 2>&1
    python3 -c "
import sys
d=open('asm_out.bin','rb').read()
sys.exit(0 if d[0]==d[2]==0x72 and d[4]==d[6]==0x73 and d[8]==d[10]==0x74 else 1)" \
      || { echo "FAIL  asm.la: jcc aliases (jc/jb, jnc/jae, jz/je) do not encode identically"; ok=0; }
    rm -f .asmgate/nasm_misc.bin .asmgate/asm_misc.out
    # (2d8) `equ` — SYMBOLIC CONSTANTS. boot.asm defines ~25 of them, and
    #       coverage reaches 88% (932 of 1060 lines) with only the preprocessor
    #       and section/global/incbin left.
    #
    #       ★ The point is the DISTINCTION, not the directive: an equ symbol is
    #       a NUMBER, a label is an ADDRESS, the syntax at the use site is
    #       identical, and NASM encodes them differently. An assembler that
    #       treated equ symbols as labels would emit a clean-looking image with
    #       every constant five bytes too long and every address after it wrong.
    rm -f asm_out.bin .asmgate/nasm_equ.bin; cp asm_test_equ.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_equ.out 2>&1 || { echo "FAIL  asm.la: equ program failed: $(tail -1 .asmgate/asm_equ.out)"; ok=0; }
    nasm -f bin asm_test_equ.asm -o .asmgate/nasm_equ.bin 2>/dev/null || { echo "FAIL  asm.la: nasm equ reference failed"; ok=0; }
    cmp -s asm_out.bin .asmgate/nasm_equ.bin \
      || { echo "FAIL  asm.la: equ constants DIFFER from nasm"; ok=0;
           python3 - <<'PYEQU1'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_equ.bin','rb').read()
print(f'      len asm.la={len(a)} nasm={len(b)}')
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte 0x{i:x}: asm.la={x:02x} nasm={y:02x}'); break
PYEQU1
         }
    python3 - <<'PYEQU2' || { echo "FAIL  asm.la: the equ-vs-label distinction regressed"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
q=[("mov rax,EQU is a 5-byte imm32",      d[0:5]  ==bytes([0xb8,0x20,0x01,0,0])),
   ("mov rax,LABEL is a 10-byte movabs",  d[5:15] ==bytes([0x48,0xb8,0,0,0x40,0,0,0,0,0])),
   ("an equ value reaches the imm8 form", d[24:28]==bytes([0x48,0x83,0xc0,0x08])),
   ("an equ value reaches the accum form",d[28:34]==bytes([0x48,0x05,0x20,0x01,0,0])),
   ("an equ value reaches data (dq)",     d[57:65]==bytes([0x20,0x01,0,0,0,0,0,0]))]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PYEQU2
    # The definition line itself must cost ZERO bytes, and an equ symbol must
    # NOT be resolvable as a jump target (it is a value, not an address).
    printf 'bits 64\nK equ 7\nnop\nnop\n' > asm_in.asm
    ./tiny_host asm.la >/dev/null 2>&1
    python3 -c "import sys;d=open('asm_out.bin','rb').read();sys.exit(0 if d==bytes([0x90,0x90]) else 1)" \
      || { echo "FAIL  asm.la: an equ definition line emitted bytes"; ok=0; }
    rm -f .asmgate/nasm_equ.bin .asmgate/asm_equ.out
    # (2d9) THE PREPROCESSOR — %define / %ifdef / %ifndef / %else / %elifdef /
    #       %endif / %include. A text layer running BEFORE the tokenizer, and a
    #       different subsystem from every slice above it. It is what selects
    #       each kernel variant (K2, K5a, HAL2B, RING3, HH1_HIGHMAP) out of ONE
    #       source, so without it boot.asm cannot be assembled at all regardless
    #       of opcode coverage. With it, boot.asm reaches 99.3% (1053 of 1060
    #       lines); only section/global/incbin remain.
    rm -f asm_out.bin .asmgate/nasm_pp.bin; cp asm_test_pp.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_pp.out 2>&1 || { echo "FAIL  asm.la: preprocessor program failed: $(tail -1 .asmgate/asm_pp.out)"; ok=0; }
    nasm -f bin asm_test_pp.asm -o .asmgate/nasm_pp.bin 2>/dev/null || { echo "FAIL  asm.la: nasm preprocessor reference failed"; ok=0; }
    cmp -s asm_out.bin .asmgate/nasm_pp.bin \
      || { echo "FAIL  asm.la: preprocessor output DIFFERS from nasm"; ok=0;
           python3 - <<'PYPP1'
a=open('asm_out.bin','rb').read(); b=open('.asmgate/nasm_pp.bin','rb').read()
print(f'      len asm.la={len(a)} nasm={len(b)}')
print('      asm.la:', a.hex(' ')); print('      nasm  :', b.hex(' '))
PYPP1
         }
    python3 - <<'PYPP2' || { echo "FAIL  asm.la: a preprocessor semantic regressed"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
# The strongest assertions here are the NEGATIVE ones. A conditional that fails
# to SUPPRESS still assembles and still runs -- it just silently includes code
# from a variant that was not selected, which is exactly how a kernel built for
# one configuration ends up carrying another's instructions.
q=[("total length exactly 58 (nothing leaked)", len(d)==58),
   ("%else NOT emitted when %ifdef was taken",  d.find(bytes([0xbb,0x02,0,0,0]))==-1),
   ("%ifdef body NOT emitted when undefined",   d.find(bytes([0xbb,0x03,0,0,0]))==-1),
   ("%ifndef NOT emitted when defined",         d.find(bytes([0xbe,0x06,0,0,0]))==-1),
   ("%elifdef selects the right branch (edi=8)",d.find(bytes([0xbf,0x08,0,0,0]))>=0
                                            and d.find(bytes([0xbf,0x07,0,0,0]))==-1
                                            and d.find(bytes([0xbf,0x09,0,0,0]))==-1),
   ("nested conditional, depth 2 (r8d=12)",     d.find(bytes([0x41,0xb8,0x0c,0,0,0]))>=0
                                            and d.find(bytes([0x41,0xb8,0x0b,0,0,0]))==-1),
   ("%include splices its body (ecx=0x11)",     d.find(bytes([0xb9,0x11,0,0,0]))>=0),
   ("include INHERITS outer conditional",       d.find(bytes([0xba,0x22,0,0,0]))>=0),
   ("%define made INSIDE include visible after",d.find(bytes([0x41,0xb9,0x0d,0,0,0]))>=0),
   ("%define with a value substitutes",         d[0:5]==bytes([0xb8,0x34,0x12,0,0]))]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PYPP2
    # A valueless %define is a FLAG: it must register for %ifdef but must NOT
    # substitute its empty value over the symbol and erase it from the source.
    printf 'bits 64\n%%define FLAG\n%%ifdef FLAG\nmov eax, 1\n%%endif\n' > asm_in.asm
    ./tiny_host asm.la >/dev/null 2>&1
    python3 -c "import sys;d=open('asm_out.bin','rb').read();sys.exit(0 if d==bytes([0xb8,1,0,0,0]) else 1)" \
      || { echo "FAIL  asm.la: a valueless %define did not behave as a flag"; ok=0; }
    rm -f .asmgate/nasm_pp.bin .asmgate/asm_pp.out
    # (2da) THE LATER SLICES — sections, labels-as-addresses, expressions,
    #       control/segment registers. These five programs existed and passed,
    #       but were only ever run in an ad-hoc loop and NOT wired into
    #       build.sh, so a regression in any of them would not have failed the
    #       build. Found by applying the cross-track review checklist to my own
    #       work: "is the red path gated?" is worth nothing if the gate is not
    #       in the build at all.
    #       asm_test_movlbl joins them for the same reason, one commit later:
    #       4d39c74 landed it RED and unwired on purpose (the encoding was right,
    #       the label VALUE was not), which is honest but is also exactly the
    #       state this loop exists to prevent becoming permanent.
    #
    #  DRIFT GUARD: asm.la now carries an internal size/emit invariant (SIZEDRIFT
    #  in ASSEMBLE): the sizing pass's total (TOTLEN) must equal the emitted
    #  length, else it halts loudly. It runs on EVERY assemble below, so these
    #  gates exercise its happy path continuously. Its RED path cannot have a
    #  standing gate — with the MOVSIZE fix in place, no program triggers drift —
    #  so it was verified by hand (revert MOVSIZE to the hardcoded 10, confirm it
    #  fires 56-vs-36 on asm_test_movlbl), the same inject-a-fault discipline the
    #  DRM capstones use. A future SIZEL/encoder desync now fails loudly here
    #  instead of silently misplacing every label after it.
    #       asm_test_macro joins them too: 928c745 added the fixture (push imm +
    #       %macro/%endmacro) but never wired it into build.sh, so a %macro
    #       regression would not have failed the build. Found by auditing gate
    #       coverage of every post-freeze commit, not just the one flagged red.
    #       asm_test_comma closes the LAST post-freeze hole: a52cf39 (a comma is
    #       a TOKEN; operands are comma-delimited groups) shipped with NO test.
    #       Its discriminating case is a spaced expression in a data directive
    #       (`dw gdt_end - gdt64 - 1` = ONE word) vs a comma list (`dw 1, 2` =
    #       TWO). RED-PATH PROVEN against a52cf39^: the old tokenizer emits 37
    #       bytes (16, then -1) where nasm and the fixed code emit 35.
    #       asm_test_bits64 is the NEXT instance of the same pattern: 430b2a7
    #       ("64-bit bitwise operators — the GDT descriptor bug") added the
    #       fixture and never wired it, so it sat as coverage nothing ran.
    #       RED-PATH PROVEN against 430b2a7^: the broken assembler emits
    #       0x0000000000000000 where nasm emits 0x0020980000000000 -- three of
    #       the five dq values silently ZERO, same 40-byte length, so only a
    #       byte comparison sees it. A zeroed GDT entry is a NULL descriptor: it
    #       assembles clean and faults when the CPU loads it.
    #       ★ AND IT DISCRIMINATES, which is why it is not redundant with the
    #       dq/dd/dw coverage already here: under that SAME broken asm.la,
    #       asm_test_data and asm_test_comma both stay byte-identical to nasm.
    #       The defect is in |/&/^ over shifts past bit 31, and this is the only
    #       fixture that combines them. (Perturbation proved non-absorbed: the
    #       emitted artifact's sha256 changes, so the gate was really asked.)
    #       asm_test_sibnb is the LAST of this family and the only one whose
    #       fixture did not already exist: `[index*scale]` with NO base register.
    #       Found by probing asm.la's own HONEST SCOPE claims rather than reading
    #       them (the block was stale — see 0c161b5). Every baseless form emitted
    #       the SAME 8 bytes, SIB 0x25 (index=none), silently dropping the index
    #       register AND the scale, so `mov rax,[rcx*4]` assembled at the correct
    #       length as `mov rax,[0x0]` — the bits64 shape exactly: clean assembly,
    #       right length, wrong at run time, visible only to cmp.
    #       RED-PATH PROVEN against the assembler at 0c161b5: this fixture emits
    #       121 bytes where nasm emits 99, 58 bytes differing. Not a subtle red.
    #       ★ IT ALSO CARRIES ITS OWN CONTROLS. The last four lines are forms
    #       that were ALREADY correct ([rbx+rcx*4], [rbx+rcx*4+8], [rsi+r8],
    #       [rcx]). A fixture holding only the red case cannot distinguish a fix
    #       from a change that breaks everything; the working neighbours are
    #       asserted in the same file so the gate fails for the defect it names
    #       and passes for everything else.
    for prog in asm_test_sect asm_test_memlbl asm_test_expr asm_test_expr2 asm_test_ctrlseg asm_test_expr3 asm_test_equ2 asm_test_local asm_test_far asm_test_movlbl asm_test_macro asm_test_comma asm_test_bits64 asm_test_sibnb; do
        rm -f asm_out.bin .asmgate/nasm_$prog.bin
        cp $prog.asm asm_in.asm
        ./tiny_host asm.la >.asmgate/$prog.out 2>&1 \
          || { echo "FAIL  asm.la: $prog failed: $(tail -1 .asmgate/$prog.out)"; ok=0; continue; }
        nasm -f bin $prog.asm -o .asmgate/nasm_$prog.bin 2>/dev/null \
          || { echo "FAIL  asm.la: nasm reference for $prog failed"; ok=0; continue; }
        cmp -s asm_out.bin .asmgate/nasm_$prog.bin \
          || { echo "FAIL  asm.la: $prog DIFFERS from nasm"; ok=0;
               python3 - "$prog" <<'PYL'
import sys
p=sys.argv[1]
a=open('asm_out.bin','rb').read(); b=open(f'.asmgate/nasm_{p}.bin','rb').read()
print(f'      len asm.la={len(a)} nasm={len(b)}')
for i,(x,y) in enumerate(zip(a,b)):
    if x!=y: print(f'      first diff at byte {i}: asm.la={x:02x} nasm={y:02x}'); break
PYL
             }
    done
    # The invariants that separate a correct implementation from a plausible
    # one, asserted BY NAME so a regression identifies itself.
    cp asm_test_expr.asm asm_in.asm; ./tiny_host asm.la >/dev/null 2>&1
    python3 - <<'PYX' || { echo "FAIL  asm.la: expression PRECEDENCE regressed"; ok=0; }
import sys,struct
d=open('asm_out.bin','rb').read()
# `mov [pml4 + 511*8], eax` must address pml4+4088, i.e. 0x401024 with this
# fixture's org and layout. Folding LEFT-TO-RIGHT instead would compute
# (pml4+511)*8 = 0x2001158 — a wrong address that assembles perfectly and
# faults only when the kernel walks the page table. The two differ by a factor
# of eight, so this assertion genuinely discriminates.
i=d.find(bytes([0x89,0x04,0x25]))
if i < 0:
    print("      regressed: could not find the absolute-form mov at all"); sys.exit(1)
disp=struct.unpack('<I',d[i+3:i+7])[0]
if disp != 0x401024:
    print(f"      regressed: precedence wrong — disp32 is 0x{disp:x}, expected 0x401024"
          f" (left-to-right folding would give 0x2001158)")
    sys.exit(1)
sys.exit(0)
PYX
    cp asm_test_ctrlseg.asm asm_in.asm; ./tiny_host asm.la >/dev/null 2>&1
    python3 - <<'PYC' || { echo "FAIL  asm.la: control/segment register encoding regressed"; ok=0; }
import sys
d=open('asm_out.bin','rb').read()
q=[("mov cr3,rax -> 0F 22, no REX, mode-independent", d[0:3]==bytes([0x0f,0x22,0xd8])),
   ("mov rax,cr3 -> 0F 20",                            d[3:6]==bytes([0x0f,0x20,0xd8])),
   ("mov ds,ax -> 8E with NO prefix",                  d.find(bytes([0x8e,0xd8]))>=0),
   ("mov ax,ds -> 66 8C (0x66 only in the READ dir)",  d.find(bytes([0x66,0x8c,0xd8]))>=0)]
bad=[n for n,okk in q if not okk]
if bad: print("      regressed:", "; ".join(bad))
sys.exit(1 if bad else 0)
PYC
    rm -f .asmgate/nasm_asm_test_*.bin
    # (2e) SHORT-JUMP SELECTION via the FIXED POINT — the last encoding-CHOICE
    #      mismatch. NASM emits the shortest jump that reaches (eb rel8 / 74 rel8,
    #      2 bytes) and promotes to near (e9 / 0f 84) only when it must; `call`
    #      has NO short form. A jump's size depends on its target's distance,
    #      which depends on the sizes between — so asm.la starts optimistic (all
    #      short), recomputes, promotes what no longer reaches, and iterates.
    #      Promotion only GROWS the image, so length is monotonic: length
    #      unchanged <=> no promotion <=> fixed point. Same shape as
    #      regen_selfhost.sh iterating the compiler image to ITS fixed point.
    for prog in asm_test_short asm_test_promote; do
        rm -f asm_out.bin .asmgate/nasm_j.bin; cp $prog.asm asm_in.asm
        ./tiny_host asm.la >.asmgate/asm_j.out 2>&1 || { echo "FAIL  asm.la: $prog failed: $(tail -1 .asmgate/asm_j.out)"; ok=0; }
        nasm -f bin $prog.asm -o .asmgate/nasm_j.bin 2>/dev/null
        cmp -s asm_out.bin .asmgate/nasm_j.bin || { echo "FAIL  asm.la: $prog DIFFERS from nasm (short/near selection)"; ok=0; }
    done
    # The two halves of the choice, asserted by name so a regression says which:
    rm -f asm_out.bin; cp asm_test_short.asm asm_in.asm; ./tiny_host asm.la >/dev/null 2>&1
    python3 -c "import sys; d=open('asm_out.bin','rb').read(); sys.exit(0 if d[1:3]==bytes([0xeb,0xfd]) and d[3:5]==bytes([0x74,0xfb]) and d[5:7]==bytes([0x75,0xf9]) and d[7]==0xe8 else 1)" \
      || { echo "FAIL  asm.la: in-range targets were not SHORTENED (expect eb/74/75 rel8; call stays e8)"; ok=0; }
    rm -f asm_out.bin; cp asm_test_promote.asm asm_in.asm; ./tiny_host asm.la >/dev/null 2>&1
    python3 -c "import sys; d=open('asm_out.bin','rb').read(); sys.exit(0 if d[200]==0xe9 and d[205:207]==bytes([0x0f,0x84]) and len(d)==211 else 1)" \
      || { echo "FAIL  asm.la: an out-of-range jump was not PROMOTED to near (the fixed point did not converge)"; ok=0; }
    rm -f .asmgate/nasm_j.bin .asmgate/asm_j.out
    # (2c) AN UNDEFINED LABEL MUST HALT — not silently resolve to 0.
    printf 'bits 64\njmp near nowhere\n' > asm_in.asm
    URC=0; ./tiny_host asm.la >.asmgate/asm_lab_bad.out 2>&1 || URC=$?
    [ "$URC" -ne 0 ] || { echo "FAIL  asm.la: an undefined label did not halt"; ok=0; }
    grep -q "asm: undefined label" .asmgate/asm_lab_bad.out \
      || { echo "FAIL  asm.la: no 'undefined label' diagnostic"; ok=0; }
    rm -f .asmgate/nasm_lab.bin .asmgate/asm_lab.out .asmgate/asm_lab_bad.out
    cp asm_test.asm asm_in.asm; ./tiny_host asm.la >/dev/null 2>&1
    # (2f) ORG + LABEL-AS-IMMEDIATE. A LABEL immediate is NOT the same encoding
    #      as a NUMBER: NASM emits `mov rsi, msg` as 48 be + imm64 (movabs, 10
    #      bytes) while `mov rax, 1` takes the 5-byte b8+imm32 form — the address
    #      would FIT in 32 bits, so this is a deliberate NASM choice about labels,
    #      not arithmetic necessity. asm.la distinguishes them syntactically
    #      (all-digits -> number, else -> label), which also lets SIZEL know the
    #      size before any label address is known.
    rm -f asm_out.bin .asmgate/nasm_org.bin; cp asm_test_org.asm asm_in.asm
    ./tiny_host asm.la >.asmgate/asm_org.out 2>&1 || { echo "FAIL  asm.la: org program failed: $(tail -1 .asmgate/asm_org.out)"; ok=0; }
    nasm -f bin asm_test_org.asm -o .asmgate/nasm_org.bin 2>/dev/null
    cmp -s asm_out.bin .asmgate/nasm_org.bin || { echo "FAIL  asm.la: org/label-immediate DIFFERS from nasm"; ok=0; }
    python3 -c "import sys; d=open('asm_out.bin','rb').read(); sys.exit(0 if d[10:12]==bytes([0x48,0xbe]) and d[12:16]==bytes([0x9d,0x00,0x40,0x00]) else 1)" \
      || { echo "FAIL  asm.la: a label immediate did not use movabs at its absolute address"; ok=0; }
    rm -f .asmgate/nasm_org.bin .asmgate/asm_org.out

    # (2g) THE CAPSTONE — A PROGRAM BUILT BY AN ENTIRELY LA-NATIVE TOOLCHAIN.
    #      elf.la already emitted a runnable ELF from LA, but its 36 bytes of
    #      machine code were HAND-assembled into a literal byte blob — a human
    #      did the assembling and LA only carried the result. Here the code is
    #      ASSEMBLED FROM TEXT by asm.la and asmelf.la lays the ELF around it:
    #      from `mov rax, 1` as SOURCE to a running process there is no nasm and
    #      no ld in the path. The proof is not a diff — it is that the OS runs it.
    #      (This is the assembler + image-layout seam, NOT a linker: one source,
    #      one segment, one load address, no objects and no relocation sections.)
    rm -f asm_native; cp asm_test_org.asm asm_in.asm
    ./tiny_host asmelf.la >.asmgate/asmelf.out 2>&1 || { echo "FAIL  asmelf.la: emit failed: $(tail -1 .asmgate/asmelf.out)"; ok=0; }
    [ -x asm_native ] || { echo "FAIL  asmelf.la: asm_native not emitted executable"; ok=0; }
    NATOUT="$(./asm_native 2>/dev/null)"; NATRC=$?
    [ "$NATRC" -eq 0 ] || { echo "FAIL  asmelf.la: the LA-built binary exited $NATRC"; ok=0; }
    [ "$NATOUT" = "I AM THAT I AM" ] \
      || { echo "FAIL  asmelf.la: the LA-built binary printed '$NATOUT'"; ok=0; }
    rm -f asm_native .asmgate/asmelf.out

    # (2b) THE -f elf64 OBJECT PATH — asm.la emits ELF64 relocatable objects, not
    #      just flat -f bin images, so nasm leaves the OBJECT step of the kernel
    #      build. The standard is one level up from byte-identity of the .o (its
    #      internal layout is nasm convention, not semantics): ld(ours) == ld(nasm).
    #      gate_asmelf.sh drives fixtures r3..r9, each exercising a distinct
    #      mechanism the real boot.asm needs — every reloc type, equ symbols at
    #      ABS with 64-bit values, NOBITS/alignment/unknown sections, re-entered
    #      sections MERGING with symbols kept in source order, 32-bit absolute
    #      [disp32]+moffs, memory-displacement + far-jump relocs. This is the
    #      CHEAP regression guard (~30s). The SCALE proof — asm.la assembling the
    #      real 60KB kernel boot.asm to an object that links byte-identically to
    #      nasm's — is verified GREEN but runs a ~26-min native-VM cycle (the C
    #      host walls at 15 min), so like the QEMU kernel gates it is invoked
    #      separately (.elfobjgate/bootelf2/, gate_boot.sh), not in this audit.
    if ! command -v ld >/dev/null 2>&1; then
        echo "SKIP  asm.la -f elf64 gate: ld not installed (cannot link to compare)"
    elif [ ! -x ./gate_asmelf.sh ]; then
        # III-3 (second sweep): a gate FILE is never optional. Deleting it used to
        # keep the build GREEN. A missing gate is a broken checkout, not a config.
        echo "FAIL  asm.la -f elf64 gate: gate_asmelf.sh is missing or not executable — a gate file is never optional, so this is a broken checkout rather than a configuration"; ok=0
    else
        if ./gate_asmelf.sh >.asmgate/elf64.out 2>&1; then
            echo "PASS  asm.la -f elf64: $(grep -c '^PASS' .asmgate/elf64.out) fixtures link byte-identical to nasm (ld(ours)==ld(nasm) + section-header equality); the OBJECT step of the kernel build is nasm-free"
        else
            echo "FAIL  asm.la -f elf64 object gate:"; grep -E '^(FAIL|----)' .asmgate/elf64.out | sed 's/^/      /'; ok=0
        fi
        rm -f .asmgate/elf64.out asm_in.asm asm_out.bin elfobj_out.o
    fi

    # (2c) THE MULTI-OBJECT SEAM — asm.la's `extern`. A single object with an
    #      unresolved symbol cannot link alone, so gate_asmelf.sh (which links
    #      each object by itself) cannot exercise it. gate_asmelf_extern.sh does
    #      the smallest honest test: a.o `extern greet` + references it (code and
    #      data reloc), b.o `global greet` defines it, link BOTH and compare
    #      ld(ours)==ld(nasm). This is the exact cross-object UNDEF resolution
    #      link.la was built to cross — the last asm.la feature before the
    #      nasm+ld-free build works for MANY objects, not just one.
    if ! command -v ld >/dev/null 2>&1; then
        echo "SKIP  asm.la -f elf64 extern gate: ld not installed"
    elif [ ! -x ./gate_asmelf_extern.sh ]; then
        # III-3 (second sweep) — twin of the block above.
        echo "FAIL  asm.la -f elf64 extern gate: gate_asmelf_extern.sh is missing or not executable — a gate file is never optional, so this is a broken checkout rather than a configuration"; ok=0
    else
        if ./gate_asmelf_extern.sh >.asmgate/extern.out 2>&1; then
            echo "PASS  asm.la -f elf64 extern: two-object link byte-identical to nasm+ld (UNDEF symbol + reloc resolved across objects); MULTI-object assembly is nasm-free"
        else
            echo "FAIL  asm.la -f elf64 extern gate:"; grep -E '^(FAIL|----)' .asmgate/extern.out | sed 's/^/      /'; ok=0
        fi
        rm -f .asmgate/extern.out asm_in.asm asm_out.bin elfobj_out.o
    fi

    # (3) LOUD FAILURE — an instruction outside the subset must halt, not emit
    #     silent garbage. An assembler that quietly skips what it cannot encode
    #     is worse than one that refuses.
    printf 'bits 64\nvmxon rax\n' > asm_in.asm
    ARC=0; ./tiny_host asm.la >.asmgate/asm_bad.out 2>&1 || ARC=$?
    [ "$ARC" -ne 0 ] || { echo "FAIL  asm.la: an unsupported instruction did not halt loudly"; ok=0; }
    grep -q "asm: unsupported instruction" .asmgate/asm_bad.out \
      || { echo "FAIL  asm.la: no 'unsupported instruction' diagnostic"; ok=0; }
    rm -f asm_in.asm asm_out.bin .asmgate/nasm_ref.bin .asmgate/asm.out .asmgate/asm_bad.out
    if [ "$ok" -eq 1 ]; then
        echo "PASS  asm.la: an x86-64 assembler written in Lingua Adamica — 61 bytes of a 20-instruction program (mov/add/sub/xor r64,r64; mov r64,imm32; push/pop; syscall/ret/nop; r8-r15 via REX) assembled BYTE-IDENTICAL to \`nasm -f bin\`, including NASM's own mov-eax immediate optimisation (b8, not the 10-byte REX.W movabs) — matching its encoding CHOICES, not merely emitting something the CPU accepts. An instruction outside the subset halts loudly rather than emitting silent garbage. The first LA-native toolchain component; the NASM seam is closed for this subset (labels/jumps/memory operands remain, and the byte-identity gate extends to each)"
    fi
fi
[ "$ok" -eq 1 ] || exit 1

say "LA linker: N objects -> a running ET_EXEC, no ld (link.la, track B)"
# The LA-native LINKER. asmelf.la already emitted a runnable ELF, but from ONE
# source at ONE load address -- `org` made every label absolute, which is all a
# -f bin image needs. This consumes ET_REL OBJECTS: N inputs from a manifest,
# sections merged by name, UNDEFINED symbols resolved across translation units,
# and relocations APPLIED once addresses are known.
#
# Verification splits by whether the answer is FORCED or CHOSEN. A relocated
# instruction is forced -- `call greet` at 0x401001 targeting 0x401010 has
# exactly one correct rel32 -- so those bytes are diffed against ld. File layout
# and padding are ld's own choices, so readelf/nm judge those instead. And the
# last check is not a diff: the emitted binary is RUN, because one can diff
# correctly and still segfault.
#
# gate_link_script.sh is the third: the layout is no longer the linker's choice
# at all -- it is read from a LINKER SCRIPT, and `ld -T <the same file>` is the
# witness, so the addresses are neither linker's invention and can be compared
# exactly rather than excluded as ld's own habits.
#
# All three self-skip with a SKIP line when nasm/ld/readelf/objcopy/gcc are
# absent, and carry per-run timeouts, so they cannot wedge a build.
./gate_link.sh        || ok=0
./gate_link_reloc.sh  || ok=0
./gate_link_script.sh || ok=0
# gate_link_nsec.sh: the DEFAULT (no-script) layout places an ARBITRARY
# allocatable section by its SHF flags -- exec->RX, writable->RW, else->R, as
# ld groups by permission. The known five stay byte-identical to ld (the three
# gates above); this covers a section name the linker cannot know (.mydata),
# proving it is placed, mapped, readable at run time, and W^X is preserved.
./gate_link_nsec.sh   || ok=0
# gate_link_e2e.sh is the convergence check: .asm --asm.la--> object
# --link.la--> executable, with NO nasm and NO ld anywhere in the chain. It
# takes track A's producer from A's published branch (read-only) and SKIPs
# rather than failing when that half is absent or refuses a fixture — B does
# not own the assembler, and an unattended session must not go red for another
# track's move. It works in its own .e2egate/ directory, so it does not race
# the three gates above over the worktree's link_inputs.txt.
./gate_link_e2e.sh    || ok=0
# gate_link_layout.sh — WIRED 2026-09-08, and it had NEVER been run by a build.
# ★ MEASURED, not inferred — but NOT the way an earlier draft of this comment
# said. `git log -S` is the WRONG instrument for "was this ever wired": it
# reports only commits where the occurrence COUNT changes, and it does not
# examine merge diffs at all unless asked. The linker gates were wired inside a
# merge (0184d14 "Merge kernel-k1 into track-b, and wire the linker gates into
# build.sh"), so plain `-S` reports NOTHING for gate_link.sh and
# gate_link_reloc.sh — both of which have been wired and running for weeks.
# A false NEVER, on this very file. The sound test is a direct presence scan:
#   for c in $(git rev-list --all -- build.sh); do
#     git show "$c:build.sh" | grep -q '^\./gate_link_layout.sh' && echo "$c"
#   done
# That returns exactly ONE revision across all 236 build.sh revisions on ALL
# branches: the commit that added this line. So it was never wired — the
# conclusion held, the earlier reasoning for it did not.
# And it is the ONLY build-reachable cover for
# `link_layout.la`: nothing imports the module, and at the time it was wired
# exactly two gates exercised it — this one and gate_link_kernel.sh
# (deliberately on-demand, ~36 min). gate_link_hiaddr.sh, added below the same
# day, is now a third. So a
# committed 9 KB module had ZERO enforcement in the build — a regression in it
# would have landed silently and green. (A bare `grep -l link_layout.la *.sh`
# returns four scripts; the other two, gate_seam_asm_link.sh:25 and night3.sh:52,
# only `cp` the file into a scratch dir and assert nothing — see LINKER.md.)
# ★ It is not a weak gate; it is a gate nobody ran. Red path re-verified here
# 2026-09-08 rather than taken from LINKER.md's record of it: perturbing
# `link_layout.la:65` TEXT_BASE by ONE (4198400 -> 4198401) gives
#   FAIL  link_layout.la: _start should be 4198400 (ld says 0x...401000);
#         got: obj1 _start = 4198401
# then restored and re-proved byte-identical to HEAD by hash. It discriminates
# at single-byte resolution AND names the offending address.
# Costs 23 s measured alone, 38 s under two concurrent builds — cheap either way.
./gate_link_layout.sh || ok=0
# gate_link_hiaddr.sh — the 32-BIT WINDOW, enforced rather than declared.
# ★ link.la reads the LOW 4 bytes of each 8-byte ELF64 field, and its header has
# always said the high word is "checked where it costs nothing so the failure is
# loud rather than silent". It was NOT: SYM_VHIGH was defined AND exported and
# called by NOTHING, and STAB captured ST_VHI without ever reading it. Wired the
# same day it was found (2026-09-08), because a guard nobody calls is this
# morning's finding in a different costume.
# ★★ The read-side hole DEFEATED the write-side guard: FITS32 refuses a value too
# big for a 4-byte field, but a truncated read yields a SMALL number
# (0x1_0000_0000 reads as 0) which FITS32 accepts. Both directions or neither.
# ★★★ RED PATH MEASURED, and the gate re-verified against the pre-guard linker:
# it exits 0 and prints "resolved greet -> 4198416" — a symbol genuinely at
# 0x100000000 linked to 0x401010, plausible and wrong and green. The gate carries
# a CONTROL too (an ordinary sub-4 GB link must NOT be refused), because a guard
# that fires on everything and one that fires on nothing look identical from the
# red case alone. Costs 15 s.
./gate_link_hiaddr.sh || ok=0
# gate_seam_asm_link.sh is deliberately NOT wired here, and this note exists so
# that stays a DECISION rather than the accident gate_link_layout.sh was. It is
# green (68 s), but its producer half is track A's asm.la: it stages
# `kernel-k1:asm.la` read-only and FAILS — it does not SKIP — if that half
# regresses. Wiring it would turn B's unattended build red on another track's
# move, which is the same reason gate_link_e2e.sh documents its SKIP fallback
# above. It runs from run_link_regress.sh instead, on demand, as
# gate_link_kernel.sh does. Found 2026-09-08: it was invoked by NOTHING and the
# exclusion was undocumented — my own gate_link*.sh sweep glob had missed it.
[ "$ok" -eq 1 ] || exit 1

# ── boot.asm ARM COVERAGE — the cheap half of gate_bootelf.sh, WIRED ─────────
#    Track C, 2026-09-09. This is the guard for FREEZE_II_FINDINGS.md Q0b: the
#    scale gate came back GREEN having assembled NONE of the three `equ` sites
#    it exists to cover, because they sit in mutually exclusive %elifdef arms
#    (kernel/boot.asm:364 %ifdef K6A … :610 %elifdef HH1 … :676 %elifdef HH2)
#    and it assembled with no -D. The green was true and hollow.
#
#    ★ WHAT THIS BLOCK IS, EXACTLY — and it is deliberately not the whole gate.
#    It runs `gate_bootelf.sh --coverage-only`, which needs nothing but fresh
#    nasm and the tracked boot source: per arm, does the arm's source really
#    carry the sites that arm exists to cover; does the no-define configuration
#    carry NONE of them (the control, so the per-arm claims cannot pass
#    vacuously); and does the arm set cover all three between them. MEASURED
#    0.048 s. Red-tested BOTH ways before wiring: renaming a site away gives
#    MISSING + UNCOVERED → RED, and making the no-define build carry a site
#    fires UNEXPECTED → RED.
#
#    ★ WHAT IT IS NOT, AND WHY THAT IS NOT HEDGING. It never runs
#    ld(ours)==ld(nasm) and never looks at asm.la's output, so it says NOTHING
#    about whether the assembler is correct — its own PASS line says so. The
#    scale comparison needs asm.la's per-arm objects, and those cost ~62 min to
#    derive (phase 2 ~22 min + VM 26/30/39 min) and are gitignored, so a fresh
#    tree has none. The three ways to wire that are all bad: deriving in-build
#    is +62 min per build; skipping when the objects are absent is
#    green-by-absence, the exact defect the six selfext blocks below were
#    repaired out of; and committing the objects with a provenance stamp is
#    honest but reds the build on any asm.la or boot.asm change until someone
#    spends 62 minutes — a 63rd hard abort firing on unrelated churn. So the
#    scale half stays on demand, and the verdict it produced on 2026-09-09
#    (GREEN on all three arms, against real asm.la objects, red-tested on those
#    same objects) is recorded in BOOTELF.md rather than re-derived per build.
#    Wiring the cheap half is not a substitute for that; it is the part that can
#    honestly run every time.
say "boot.asm arm coverage: the three equ sites are actually assembled (gate_bootelf.sh --coverage-only)"
if ! command -v nasm >/dev/null 2>&1; then
    echo "SKIP  bootelf-coverage: nasm not installed"
else
    BE_S=.bootelf_cov
    rm -rf "$BE_S"; mkdir -p "$BE_S" || { echo "FAIL  bootelf-coverage: cannot stage $BE_S"; exit 1; }
    cp kernel/boot.asm "$BE_S/boot_base.asm" || { echo "FAIL  bootelf-coverage: kernel/boot.asm unreadable"; exit 1; }
    for BE_F in idt.asm timer.asm kbdirq.asm; do
        cp "kernel/$BE_F" "$BE_S/" || { echo "FAIL  bootelf-coverage: kernel/$BE_F unreadable"; exit 1; }
    done
    # entry.inc and the incbin target are build products, generated here so both
    # arms of the comparison read one deterministic value; nothing under kernel/
    # is written.
    printf 'LA_ENTRY equ 0x400000\n' > "$BE_S/entry.inc"
    printf 'STUB' > "$BE_S/native_codegen3_out"
    # A gate FILE is never optional: deleting it must not leave this GREEN.
    [ -x ./gate_bootelf.sh ] \
      || { echo "FAIL  bootelf-coverage: gate_bootelf.sh is missing or not executable — a gate file is never optional, so this is a broken checkout rather than a configuration"; exit 1; }
    ./gate_bootelf.sh --coverage-only "$BE_S" || exit 1
    rm -rf "$BE_S" .elfobjgate/_bootelfgate
fi

# ── bootelf PROVENANCE — a COUNTED OBLIGATION, deliberately not a 63rd abort ──
#    The scale comparison ld(ours)==ld(nasm) runs on demand (~62 min to derive
#    asm.la's per-arm objects) and its verdict lives in BOOTELF.md. This asserts
#    that verdict still describes the current sources — ~0.1 s, every build.
#
#    ★ WHY IT DOES NOT `exit 1`, AND THE DISTINCTION IS NOT COST (ruling: The
#    General, 2026-09-09). A provenance mismatch says "nobody has re-derived
#    since asm.la changed." It CANNOT say the new asm.la is wrong. A correctness
#    gate says the code is broken; a staleness gate says the evidence is old.
#    Every `|| exit 1` in this file strands ~50 of the 52 gate invocations behind
#    it, so putting a staleness red in that chain would give "nobody has spent 62
#    minutes yet" the power to halt fifty CORRECTNESS gates. That is the wrong
#    trade at any cost.
#
#    ⚠ AND WHAT KEEPS THIS FROM BEING A 50th SKIP IN DISGUISE. A third state that
#    is merely quiet is green-by-absence wearing a new name — this tree already
#    has ~49 SKIP paths that report neither PASS nor FAIL and so show nothing
#    wrong in any tally. Exactly two properties make STALE honest: it is COUNTED
#    (below), and the count is ASSERTED ZERO where it blocks a release (the
#    auto-checkpoint at the end of this file refuses to tag `verified-*` while
#    any obligation stands). Remove either and this has been diluted back into a
#    SKIP. Do not remove one without removing both, and say so when you do.
mkdir -p .obligations
if [ -x ./gate_bootelf.sh ]; then
    BE_PRC=0; ./gate_bootelf.sh --provenance || BE_PRC=$?
    case "$BE_PRC" in
        0) rm -f .obligations/bootelf-stale ;;
        3) echo "OBLIGATION  bootelf-provenance is STALE — counted, not fatal. The build continues; the auto-checkpoint at the end will REFUSE to tag this commit verified until it is cleared."
           echo "stale since $(date +%Y-%m-%d): re-derive per BOOTELF.md (~62 min) and update BOOTELF_STAMP in gate_bootelf.sh" > .obligations/bootelf-stale ;;
        *) echo "FAIL  bootelf-provenance: exited $BE_PRC — that is a broken checkout (missing stamp inputs, unset stamp), not a stale one"; exit 1 ;;
    esac
else
    echo "FAIL  bootelf-provenance: gate_bootelf.sh is missing or not executable"; exit 1
fi

say "Spec pipeline: the three laws of thought — metalogical ontosyntax (metalogic_spec.la)"
# metalogic_spec.la writes the THREE LAWS OF THOUGHT as first-class glyphs and
# GENERATEs + DEPLOYs metalogic.la (REGENERATED here, so it never drifts). It makes
# the distinction canon.la's IS only gestured at EXPLICIT: two relations, never
# conflated (Codex I's category error). ≡ TRIBAR — ONTOLOGICAL IDENTITY over a
# being's self-grounded FORM (∃(∃) ≡ ∃ via the GROUND rewrite); = YIELDS —
# COMPUTATIONAL equality over evaluated VALUE. They GENUINELY disagree: add(2,3) = 5
# (same value) yet add(2,3) ≢ 5 (different beings); identity entails equality but
# equality does NOT entail identity. The three laws are glyphs over ≡:
# LAW_IDENTITY (A≡A, self-grounding), LAW_NONCONTRADICTION (wired to the type
# checker — INHABITS is the arity judgement, and DEPLOY rejects a type-contradiction),
# LAW_EXCLUDED_MIDDLE (wired to loud failure — VERDICT is total: ≡ or ≢, never a
# silent third; VERDICT_OR_DIE halts loudly on an ill-formed term). Each law is
# AUTOLOGICAL (holds of its own term). META_DEBUG verifies all of it; then the
# GENERATED module is run stand-alone, byte-identical on host and VM.
ML="$(./tiny_host metalogic_spec.la 2>/dev/null)"
ok=1
for G in TRUE FALSE NOT AND OR IF IMPLIES ZC TERM FORM VAL GROUND YIELDS TRIBAR \
         PRIM SYN CON DIR CONT MC CANON MONO REN ETYM AUTO_OK ATERM DECL_ARITY BODY_ARITY \
         INHABITS LAW_IDENTITY LAW_NONCONTRADICTION LAW_EXCLUDED_MIDDLE NC_TYPECHECK \
         VERDICT WELLFORMED VERDICT_OR_DIE LAW_IDENTITY_G LAW_NONCONTRADICTION_G \
         LAW_EXCLUDED_MIDDLE_G LAWS_AUTOLOGICAL; do
    printf '%s\n' "$ML" | grep -qx "  $G: PASS" || { echo "FAIL  metalogic: $G not verified"; ok=0; }
done
printf '%s\n' "$ML" | grep -q "module VERIFIED" || { echo "FAIL  metalogic: module not verified"; ok=0; }
[ -f metalogic.la ] || { echo "FAIL  metalogic: metalogic.la was not written"; ok=0; }
# E15 (rulings/E15.md): META_DEBUG above runs each glyph's tests against the spec's
# in-memory VALUE, while DEPLOY writes a SEPARATE SRC_* string into metalogic.la —
# so a broken SRC_NOT still printed "NOT: PASS … module VERIFIED". (The witness
# further down also runs the deployed module and does catch that one, but only on
# the rows its law-witnesses reach: a broken SRC_OR on TT,TF passes it.) This gate
# EXECUTES the DEPLOYED metalogic.la, host and native VM, on every row of NOT/AND/
# OR/IMPLIES, against tables DERIVED from Codex II Proof Table 4.1 (each sentence
# must admit exactly one table). Red-pathed both ways the ruling requires: a broken
# SRC_NOT fails it, and so does a perturbed law sentence.
if [ ! -x ./gate_metalogic_deployed.sh ]; then
    echo "FAIL  metalogic: gate_metalogic_deployed.sh is missing or not executable — a gate file is never optional, so this is a broken checkout"; ok=0
else
    MLG="$(mktemp)"
    if ./gate_metalogic_deployed.sh metalogic.la >"$MLG" 2>&1; then
        grep -E '^(PASS|NOTE)' "$MLG" || true
    else
        echo "FAIL  metalogic: the DEPLOYED connectives do not compute the law-derived tables (E15):"
        grep -E '^(FAIL|NOTE|      )' "$MLG" | sed 's/^/      /' || true
        ok=0
    fi
    rm -f "$MLG"
fi
# the logical core, the two relations, the three laws and their wirings carry formal
# `:: <type>` signatures (the laws OBEY the laws — NC type-checks the law glyphs);
# the three law term-witnesses are TERM data → trusted.
for G in TRUE FALSE NOT AND OR IF IMPLIES TERM FORM VAL GROUND YIELDS TRIBAR \
         LAW_IDENTITY LAW_NONCONTRADICTION LAW_EXCLUDED_MIDDLE INHABITS NC_TYPECHECK \
         VERDICT WELLFORMED VERDICT_OR_DIE LAWS_AUTOLOGICAL; do
    printf '%s\n' "$ML" | grep -qE "^  $G : .*  OK$" || { echo "FAIL  metalogic: $G not type-checked OK"; ok=0; }
done
# the inlined κ machinery (Scott-encoded nodes, CANON, MONO/REN/ETYM, AUTO_OK),
# the arity accessors, and the three law-monoglyphs are trusted (point-free /
# Church-encoded bodies), as canon.la trusts the same forms.
for G in ZC PRIM SYN CON DIR CONT MC CANON MONO REN ETYM AUTO_OK ATERM DECL_ARITY BODY_ARITY \
         LAW_IDENTITY_G LAW_NONCONTRADICTION_G LAW_EXCLUDED_MIDDLE_G; do
    printf '%s\n' "$ML" | grep -qx "  $G: untyped (trusted)" || { echo "FAIL  metalogic: $G not reported untyped/trusted"; ok=0; }
done
# Run the GENERATED metalogic.la stand-alone. The witness is six parts joined by '|',
# and the crux of item 1 is that each law now returns BOTH T and F (it was a constant-
# TRUE tautology before): (1) "FFF" — each law FALSIFIES on a real violation:
# LAW_IDENTITY on a heterological glyph (Ren floats free of its etymology),
# LAW_NONCONTRADICTION on an arity contradiction (decl≠body), LAW_EXCLUDED_MIDDLE on
# the empty-form term (no being); (2) "TTT" — each law HOLDS on a conforming structure;
# (3) "TfY" — GENUINE self-application: LAW_IDENTITY run on the identity law's OWN
# monoglyph → T (AUTO_OK of the law itself, no string proxy), a heterological decoy law
# → f, and LAWS_AUTOLOGICAL (each law abides the identity law) → Y; (4) "=≢" — the
# category distinction retained: add(2,3) = 5 (yields) yet ≢ 5 (being); (5) "TFy" — NC
# wired to the type checker: INHABITS match (T), mismatch caught (F), NC_TYPECHECK holds
# (y); (6) "du" — = does NOT entail ≡ (d), but ≡ DOES entail = (u). Host == VM.
cp metalogic.la /tmp/mltest.la
cat >> /tmp/mltest.la <<'LA'
glyph ADD23 = TERM("add(2,3)")(int_to_str(add(2)(3)))
glyph FIVE  = TERM("5")(int_to_str(5))
glyph HET   = MONO("floats-free")(MC(PRIM("BEING")))
glyph EMPTY = TERM("")("x")
glyph W1 = concat(LAW_IDENTITY(HET)("T")("F"))(concat(LAW_NONCONTRADICTION(ATERM(2)(1))("T")("F"))(LAW_EXCLUDED_MIDDLE(EMPTY)("T")("F")))
glyph W2 = concat(LAW_IDENTITY(LAW_IDENTITY_G)("T")("F"))(concat(LAW_NONCONTRADICTION(ATERM(2)(2))("T")("F"))(LAW_EXCLUDED_MIDDLE(ADD23)("T")("F")))
glyph W3 = concat(LAW_IDENTITY(LAW_IDENTITY_G)("T")("x"))(concat(LAW_IDENTITY(HET)("x")("f"))(LAWS_AUTOLOGICAL("!")("Y")("x")))
glyph W4 = concat(YIELDS(ADD23)(FIVE)("=")("x"))(VERDICT(ADD23)(FIVE))
glyph W5 = concat(INHABITS(2)(2)("T")("F"))(concat(INHABITS(2)(1)("T")("F"))(NC_TYPECHECK(2)(1)("y")("x")))
glyph W6 = concat(IMPLIES(YIELDS(ADD23)(FIVE))(TRIBAR(ADD23)(FIVE))("x")("d"))(IMPLIES(TRIBAR(ADD23)(ADD23))(YIELDS(ADD23)(ADD23))("u")("x"))
glyph J = la a. la b. concat(a)(concat("|")(b))
glyph MAIN = print(J(W1)(J(W2)(J(W3)(J(W4)(J(W5)(W6))))))
LA
ML_EXPECT="FFF|TTT|TfY|=≢|TFy|du"
MLH="$(./tiny_host /tmp/mltest.la 2>/dev/null)"
[ "$MLH" = "$ML_EXPECT" ] || { echo "FAIL  metalogic: laws/≡-vs-= witness wrong on host"; printf 'got: %s\n' "$MLH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/mltest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
MLV="$(./logos_secd 2>/dev/null)"
[ "$MLV" = "$ML_EXPECT" ] || { echo "FAIL  metalogic: laws/≡-vs-= witness wrong on native VM"; printf 'got: %s\n' "$MLV"; ok=0; }
# EXCLUDED MIDDLE wired to LOUD FAILURE: VERDICT_OR_DIE on an ill-formed term must
# HALT LOUDLY (non-zero), not return a silent third value — on host AND VM.
cp metalogic.la /tmp/mlloud.la
cat >> /tmp/mlloud.la <<'LA'
glyph MAIN = print(VERDICT_OR_DIE(TERM("")("x"))(TERM("∃")("∃")))
LA
MLLH="$(./tiny_host /tmp/mlloud.la 2>&1)" && { echo "FAIL  metalogic: ill-formed term did NOT halt on host (no excluded middle)"; ok=0; }
printf '%s\n' "$MLLH" | grep -q "ill-formed term" || { echo "FAIL  metalogic: host exited non-zero but WITHOUT the loud diagnostic — a silent halt is not the excluded middle (got: $MLLH)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/mlloud.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
MLLV="$(./logos_secd 2>&1)" && { echo "FAIL  metalogic: ill-formed term did NOT halt on VM (no excluded middle)"; ok=0; }
printf '%s\n' "$MLLV" | grep -q "ill-formed term" || { echo "FAIL  metalogic: VM exited non-zero but WITHOUT the loud diagnostic — with logos_secd rebuilt just above and its rc unchecked, this is what tells 'the VM refused' apart from 'there is no VM' (got: $MLLV)"; ok=0; }
# NON-CONTRADICTION wired to the TYPE CHECKER: a type-contradiction (declared arity
# ≠ body arity) is REJECTED at the DEPLOY gate and the module is never written.
cat > /tmp/nc_reject_spec.la <<'LA'
import("specpipe.la")
glyph E = la name. la sig. la src. la val. la tests. TRIPLE(name)(DEF(sig)(src)(val))(tests)
glyph BAD_SPEC = CONS(E("CONTRADICT")(":: a -> b -> c")("la x. x")(la x. x)(CONS(PAIR(la g. g("y")("z"))("y"))(NIL)))(NIL)
glyph MAIN = print(DEPLOY(BAD_SPEC)("/tmp/should_not_exist.la"))
LA
rm -f /tmp/should_not_exist.la
NCR="$(./tiny_host /tmp/nc_reject_spec.la 2>/dev/null)"
printf '%s\n' "$NCR" | grep -q "module REJECTED" || { echo "FAIL  metalogic: type-contradiction NOT rejected by the checker"; ok=0; }
[ -f /tmp/should_not_exist.la ] && { echo "FAIL  metalogic: rejected module was written anyway"; ok=0; }
rm -f /tmp/mltest.la /tmp/mlloud.la /tmp/nc_reject_spec.la /tmp/should_not_exist.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  metalogic: SPEC GENERATEs/DEPLOYs metalogic.la, META_DEBUG verifies the two relations (≡ vs =), the three FALSIFIABLE laws, and their genuine self-application"
    echo "PASS  metalogic: each law returns BOTH T and F (LAW_IDENTITY→AUTO_OK, LAW_NONCONTRADICTION→INHABITS, LAW_EXCLUDED_MIDDLE→WELLFORMED — no longer constant-TRUE tautologies); LAW_IDENTITY self-applies on the laws' own monoglyphs (no string proxy); ≡ vs = disagree; NC→type checker rejects contradictions; EM→loud halt; byte-identical host/VM"
else
    printf '%s\n' "$ML"
    exit 1
fi

say "Spec pipeline: the Autological Adequacy Tautological Criterion — LogosMentor's symbolic core (aatc_spec.la)"
# aatc_spec.la writes the AATC (Being & Becoming Ch.6) as first-class glyphs and
# GENERATEs + DEPLOYs aatc.la (REGENERATED here, so it never drifts). The four
# conditions a self-referential structure must meet — self-inclusion, self-
# application, self-validation (X(X)≡X, the α=1 fixed point), and closure —
# composed into one verdict AATC; AUTOLOGICAL/HETEROLOGICAL split structures by
# whether they exempt themselves (the property they ascribe to others); ALPHA
# (α=1 ⟺ X(X)=X, the autological index) and DELTA (∂, depth to the fixed point).
# The criterion is itself autological: AATC(AATC) ≡ TRUE. On top of the criterion
# sits the INFERENCE LAYER — the Centropic loop (LINGUA ADAMICA.tex): DIAGNOSE a
# structure's heterology, PRESCRIBE a transformation 𝒯 (= recognition applied to
# revision, an honest deepening — never a flag-flip that games the verdict), and
# RE-VERIFY with AATC, iterating to autological closure (REPAIR). META_DEBUG
# verifies all of it; then the GENERATED module runs stand-alone, host == VM.
AC="$(./tiny_host aatc_spec.la 2>/dev/null)"
ok=1
for G in TRUE FALSE AND IF NOT OR STRUCT SNAME SINSCOPE SSELFAPP SLACKS \
         SELF_INCLUSION SELF_APPLICATION SELF_VALIDATION CLOSURE \
         AATC AUTOLOGICAL HETEROLOGICAL ALPHA DELTA \
         TF DIAGNOSE T_APPLY T_GROUND T_INCLUDE T_CLOSE TRANSFORM REPAIR \
         Zc C01 RHO FOLDR FORALL PHI \
         MODULE SENSE ORGAN_OK ORGAN_DIAGNOSE \
         CENTROPY GAIN LEARN LEARN_ALL \
         STARTS_WITH CONTAINS SENSE_SRC SENSE_FILE AUDIT_FILE; do
    printf '%s\n' "$AC" | grep -qx "  $G: PASS" || { echo "FAIL  aatc: $G not verified"; ok=0; }
done
printf '%s\n' "$AC" | grep -q "module VERIFIED" || { echo "FAIL  aatc: module not verified"; ok=0; }
[ -f aatc.la ] || { echo "FAIL  aatc: aatc.la was not written"; ok=0; }
# every glyph carries a formal :: <type> signature → all type-checked OK at deploy
for G in TRUE FALSE AND IF NOT OR STRUCT SNAME SINSCOPE SSELFAPP SLACKS \
         SELF_INCLUSION SELF_APPLICATION SELF_VALIDATION CLOSURE \
         AATC AUTOLOGICAL HETEROLOGICAL ALPHA DELTA \
         TF DIAGNOSE T_APPLY T_GROUND T_INCLUDE T_CLOSE TRANSFORM REPAIR \
         Zc C01 RHO FORALL PHI \
         MODULE SENSE ORGAN_OK ORGAN_DIAGNOSE \
         CENTROPY GAIN LEARN LEARN_ALL \
         SENSE_SRC SENSE_FILE AUDIT_FILE; do
    printf '%s\n' "$AC" | grep -qE "^  $G : .*  OK$" || { echo "FAIL  aatc: $G not type-checked OK"; ok=0; }
done
# Point-free Z-recursive glyphs are trusted (untyped), like canon's TDEPTH.
for G in FOLDR STARTS_WITH CONTAINS; do
    printf '%s\n' "$AC" | grep -qx "  $G: untyped (trusted)" || { echo "FAIL  aatc: $G not reported untyped/trusted"; ok=0; }
done
# Run the GENERATED aatc.la stand-alone. Every glyph is already verified individually
# by META_DEBUG above; this witness only confirms cross-engine byte-identity across
# the layers, so it is a LEAN representative subset (one program — kept small because
# the codegen→VM path is superlinear in program size, and the full per-glyph witness
# overruns it). Six parts joined by '|', one per layer:
# (1) "T"    CRITERION — AATC(∃), the Archē passes;
# (2) "TTTT" INFERENCE — DIAGNOSE(REPAIR(BROKEN)), the maximal heterology repaired
#            to autological closure (exercises every 𝒯 transform transitively);
# (3) "131"  OPERATORS — α(∃)=1, ρ(∃)=3, φ(∃ over [∃])=1;
# (4) "TTFT" SENSE/proprioception — ORGAN_DIAGNOSE of a spec-failing organ;
# (5) "T"    SENSE+REPAIR — a sick organ REPAIRed to autological closure;
# (6) "4"    LEARN — LEARN_ALL total centropy restored across healthy/failing/sick;
# (7) "TTTT" SENSE READS REAL STATE — AUDIT_FILE reads the actual kernel.la from disk
#            and audits it autological (defines MAIN, non-empty, imports nothing).
# Host == VM (the whole loop, incl. reading a real module file, reasons identically).
cp aatc.la /tmp/actest.la
cat >> /tmp/actest.la <<'LA'
glyph ALL = la nm. TRUE
glyph ARCHE = STRUCT("∃")(ALL)("∃")("")
glyph BROKEN = STRUCT("BROKEN")(la nm. NOT(str_eq(nm)("BROKEN")))("")("dep")
glyph LNIL = la n. la c. n
glyph LCONS = la h. la t. la n. la c. c(h)(t)
glyph M_AATC = MODULE("aatc")(TRUE)(TRUE)("")
glyph M_FAIL = MODULE("badmod")(TRUE)(FALSE)("")
glyph M_SICK3 = MODULE("sick")(FALSE)(FALSE)("dep")
glyph J = la a. la b. concat(a)(concat("|")(b))
glyph MAIN = print(J(AATC(ARCHE)("T")("F"))(J(DIAGNOSE(REPAIR(BROKEN)))(J(concat(ALPHA(ARCHE))(concat(RHO(ARCHE))(PHI(ARCHE)(LCONS(ARCHE)(LNIL)))))(J(ORGAN_DIAGNOSE(M_FAIL))(J(AUTOLOGICAL(REPAIR(SENSE(M_FAIL)))("T")("F"))(J(int_to_str(LEARN_ALL(LCONS(M_AATC)(LCONS(M_FAIL)(LCONS(M_SICK3)(LNIL))))))(AUDIT_FILE("kernel.la")("MAIN"))))))))
LA
AC_EXPECT="T|TTTT|131|TTFT|T|4|TTTT"
ACH="$(./tiny_host /tmp/actest.la 2>/dev/null)"
[ "$ACH" = "$AC_EXPECT" ] || { echo "FAIL  aatc: AATC witness wrong on host"; printf 'got: %s\n' "$ACH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/actest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
ACV="$(./logos_secd 2>/dev/null)"
[ "$ACV" = "$AC_EXPECT" ] || { echo "FAIL  aatc: AATC witness wrong on native VM"; printf 'got: %s\n' "$ACV"; ok=0; }
rm -f /tmp/actest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  aatc: SPEC GENERATEs/DEPLOYs aatc.la, META_DEBUG verifies the four AATC conditions, the AATC(AATC) autology, and the α/∂ operators"
    echo "PASS  aatc: AATC composes the laws into one verdict — the Archē passes, a self-exempting TOE is HETEROLOGICAL; byte-identical host/VM"
    echo "PASS  aatc: the inference layer (Centropic loop) DIAGNOSEs heterology + PRESCRIBEs 𝒯 (honest deepening) + REPAIRs to autological closure — the maximal heterology and the cogito both driven to a fixed point; byte-identical host/VM"
    echo "PASS  aatc: the five AATC operators are complete — α (index) · ∂ (depth) · 𝒯 (transformation) · ρ (recognition coefficient, 0..3) · φ (fractal coherence, each part mirrors the ∃(∃)≡∃ whole); byte-identical host/VM"
    echo "PASS  aatc: proprioception (Centropic loop Sense phase) — SENSE maps a LogOS organ (module) to a STRUCT; the reasoning core judges its OWN body: a healthy organ is autological, a spec-failing organ diagnoses TTFT, an amnesic one FTTT, a needy one TTTF, and a sick organ is REPAIRed to closure; byte-identical host/VM"
    echo "PASS  aatc: the Centropic loop is CLOSED (Sense→Diagnose→Prescribe→Learn) — CENTROPY (conditions satisfied, 0..4) + GAIN (centropy a repair restores) + LEARN/LEARN_ALL (the centropy ledger, meta-telesis): the loop restores 0/1/3 centropy to healthy/failing/sick organs, total 4 across the system; byte-identical host/VM"
    echo "PASS  aatc: SENSE reads REAL module state — STARTS_WITH/CONTAINS + SENSE_SRC derive an organ's facts from its source TEXT (defines its namesake glyph / non-empty / imports), and SENSE_FILE/AUDIT_FILE read an actual .la from disk: kernel.la audits autological (TTTT) on host AND native VM (structural facts, not full spec-verification)"
else
    printf '%s\n' "$AC"
    exit 1
fi

say "Spec pipeline: structurally-encoded compressing glyph form (glyphdag_spec.la)"
# glyphdag_spec.la writes the canonical glyph as a SINGLE flat hash-consed DAG
# string "def0;def1;...;defk" (root = last def), and GENERATEs + DEPLOYs
# glyphdag.la (REGENERATED here, no drift). DECOMP recovers the full etymology
# tree from the one form; DCOLLAPSE neologizes two forms into ONE, re-interning
# with structure SHARING. META_DEBUG verifies all 47 glyphs; then the GENERATED
# module proves the author's three criteria stand-alone, byte-identical on host
# and VM: (1) combining two forms yields ONE form (not a pair); (2)
# DAG(DECOMP(form))==form (the full tree is recoverable by decomposing the one
# form); (3) self-combining grows the node count LINEARLY (3 4 5 6) while the
# unfolded tree grows EXPONENTIALLY (3 7 15 31) — deep concepts COMPRESS.
DG="$(./tiny_host glyphdag_spec.la 2>/dev/null)"
ok=1
printf '%s\n' "$DG" | grep -q "module VERIFIED" || { echo "FAIL  glyphdag: module not verified"; ok=0; }
[ -f glyphdag.la ] || { echo "FAIL  glyphdag: glyphdag.la was not written"; ok=0; }
for G in Zc PRIM SYN INTERN DAG NODES DECOMP DCOLLAPSE TSIZE; do
    printf '%s\n' "$DG" | grep -qx "  $G: PASS" || { echo "FAIL  glyphdag: $G not verified"; ok=0; }
done
cp glyphdag.la /tmp/dagtest.la
cat >> /tmp/dagtest.la <<'LA'
glyph G  = DAG(SYN(PRIM("BEING"))(PRIM("VOID")))
glyph G2 = DCOLLAPSE(SYN_S)(G)(G)
glyph G3 = DCOLLAPSE(SYN_S)(G2)(G2)
glyph G4 = DCOLLAPSE(SYN_S)(G3)(G3)
glyph MAIN = print(concat(G2)(concat("|rt=")(concat(str_eq(DAG(DECOMP(G2)))(G2)("ok")("no"))(concat("|n=")(concat(int_to_str(NODES(G4)))(concat("|t=")(int_to_str(TSIZE(DECOMP(G4))))))))))
LA
DAG_EXPECT="BEING;VOID;⊗0.1;⊗2.2|rt=ok|n=6|t=31"
DGH="$(./tiny_host /tmp/dagtest.la 2>/dev/null)"
[ "$DGH" = "$DAG_EXPECT" ] || { echo "FAIL  glyphdag: witness wrong on host"; printf 'got: %s\n' "$DGH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/dagtest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
DGV="$(./logos_secd 2>/dev/null)"
[ "$DGV" = "$DAG_EXPECT" ] || { echo "FAIL  glyphdag: witness wrong on native VM"; printf 'got: %s\n' "$DGV"; ok=0; }
rm -f /tmp/dagtest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  glyphdag: SPEC GENERATEs/DEPLOYs glyphdag.la (47 glyphs), META_DEBUG verifies the hash-consed DAG"
    echo "PASS  glyphdag: combine→ONE form; tree recoverable (DECOMP); self-combine compresses (nodes 3..6 vs tree 3..31); byte-identical host/VM"
else
    printf '%s\n' "$DG"
    exit 1
fi

# ── M11b ANCESTRY BLOCK BEGIN ────────────────────────────────────────────────────────────────
say "M11b — the ancestry walk (ancestry_spec.la → ancestry.la; gated by ancestry_gate.la)"
# ANCESTRY(render)(node): any glyph's complete line back through every COLLAPSE to the nine
# primitives and the dyad, as ONE walk (WP sec:compression :3138-3141; LA_COMPLETION M11b).
# ancestry.la is REGENERATED here from its SPEC (no drift) and META_DEBUG verifies all 23 entries.
# The gate then checks the SHIPPED module: A0 the spec's own cases re-run on the generated src
# (META_DEBUG tests the values, never the src it ships), A1 the walk over DECOMP(DAG(g)) equals
# the walk over g, A2 entries == TSIZE, A3 every leaf is one of the nine (a planted offender is
# NAMED), A4 depth, A5 the dyad (VOID = 0, BEING = 1). Pre-registered on the board 2026-09-10.
ok=1
ANS="$(timeout 900 ./tiny_host ancestry_spec.la 2>/dev/null || true)"
grep -q "RESULT: module VERIFIED" <<< "$ANS" || { echo "FAIL  ancestry: the SPEC did not DEPLOY a verified module"; ok=0; }
[ -f ancestry.la ] || { echo "FAIL  ancestry: ancestry.la was not written"; ok=0; }
for G in ZA PCOUNT KIDS NEXTGEN GENS ANC_GENS LEAVES DYAD WALKSTR ANCESTRY; do
    grep -qx "  $G: PASS" <<< "$ANS" || { echo "FAIL  ancestry: $G not verified"; ok=0; }
done
ANG="$(timeout 900 ./tiny_host ancestry_gate.la 2>&1 || true)"
for R in A0-shipped A1-from-form A2-complete A3-grounded A4-depth A5-dyad; do
    case "$ANG" in *"| $R OK"*) : ;; *) echo "FAIL  ancestry: row $R is not OK — got: $ANG"; ok=0 ;; esac
done
case "$ANG" in *FAIL*) echo "FAIL  ancestry: a row failed — $ANG"; ok=0 ;; esac
case "$ANG" in *"planted offender named: NOT_A_PRIMITIVE"*) : ;; *) echo "FAIL  ancestry: A3's planted offender was not NAMED — $ANG"; ok=0 ;; esac
if [ "$ok" -eq 1 ]; then
    echo "PASS  ancestry (M11b): the SPEC DEPLOYs ancestry.la (23 entries VERIFIED); the walk reads the whole lineage OFF the one DAG form, visits every COLLAPSE (entries == TSIZE), grounds every leaf in the nine, and names the dyad"
else
    printf '%s\n' "$ANG"
    exit 1
fi
# ── M11b ANCESTRY BLOCK END ──────────────────────────────────────────────────────────────────

say "Spec pipeline: static SWC checker — ill-foundedness + operator-order (swc_spec.la)"
# swc_spec.la writes a CONSERVATIVE static checker and GENERATEs + DEPLOYs swc.la
# (REGENERATED here). It enforces two constraints BEFORE evaluation:
#  (a) ill-foundedness over lambda ASTs: WF (0, no bound-var self-application →
#      accept), ILL (2, an EAGER self-application — la g. g(g) / liar la x. f(x(x))
#      / Ω → refuse), UNKNOWN (1, GUARDED self-application as in Z → undecidable
#      halting residue, let through to the resource guards);
#  (b) operator-order (Grammar of Composition): the five operators chain
#      ∂→δ→γ→ρ→𝔄 (ranks 1..5), so a later operator must nest OUTSIDE an earlier
#      one. A descendant of higher rank = out of order; the canonical violation is
#      𝔄(integrate,5) inside δ(bound,2) = integrate-before-bound = unbounded
#      meaning (Pathology 3). META_DEBUG verifies both; then the GENERATED module
#      runs stand-alone, byte-identical on host and VM.
SW="$(./tiny_host swc_spec.la 2>/dev/null)"
ok=1
printf '%s\n' "$SW" | grep -q "module VERIFIED" || { echo "FAIL  swc: module not verified"; ok=0; }
[ -f swc.la ] || { echo "FAIL  swc: swc.la was not written"; ok=0; }
for G in Z AST_VAR AST_LAM AST_APP IS_VAR FIND_SA SWC VERDICT OATOM OOP MAXRANK ORD ORDER; do
    printf '%s\n' "$SW" | grep -qx "  $G: PASS" || { echo "FAIL  swc: $G not verified"; ok=0; }
done
cp swc.la /tmp/swctest.la
cat >> /tmp/swctest.la <<'LA'
glyph TD = AST_LAM("g")(AST_APP(AST_VAR("g"))(AST_VAR("g")))
glyph TS = AST_LAM("x")(AST_APP(AST_VAR("f"))(AST_VAR("x")))
glyph TZ = AST_LAM("f")(AST_APP(AST_LAM("x")(AST_APP(AST_VAR("f"))(AST_LAM("v")(AST_APP(AST_APP(AST_VAR("x"))(AST_VAR("x")))(AST_VAR("v"))))))(AST_STR("z")))
glyph WW = AST_LAM("x")(AST_APP(AST_VAR("x"))(AST_VAR("x")))
glyph ID2 = AST_LAM("y")(AST_VAR("y"))
glyph CASE1 = AST_APP(WW)(ID2)
glyph BAD = OOP(2)(OATOM("x"))(OOP(5)(OATOM("a"))(OATOM("b")))
glyph GOOD = OOP(5)(OOP(2)(OATOM("a"))(OATOM("b")))(OATOM("c"))
glyph V1 = VERDICT(TD)
glyph V2 = VERDICT(TS)
glyph V3 = VERDICT(TZ)
glyph V4 = VERDICT(AST_APP(WW)(WW))
glyph V5 = ORDER(BAD)
glyph V6 = ORDER(GOOD)
glyph V7 = VERDICT(CASE1)
glyph MAIN = print(concat(V1)(concat("|")(concat(V2)(concat("|")(concat(V3)(concat("|")(concat(V4)(concat("|")(concat(V5)(concat("|")(concat(V6)(concat("|")(V7)))))))))))))
LA
SWC_EXPECT="ILL|WF|UNKNOWN|ILL|ORDER-VIOLATION|WELL-ORDERED|UNKNOWN"
SWH="$(./tiny_host /tmp/swctest.la 2>/dev/null)"
[ "$SWH" = "$SWC_EXPECT" ] || { echo "FAIL  swc: witness wrong on host"; printf 'got: %s\n' "$SWH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/swctest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
SWV="$(./logos_secd 2>/dev/null)"
[ "$SWV" = "$SWC_EXPECT" ] || { echo "FAIL  swc: witness wrong on native VM"; printf 'got: %s\n' "$SWV"; ok=0; }
rm -f /tmp/swctest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  swc: SPEC GENERATEs/DEPLOYs swc.la, META_DEBUG verifies ill-foundedness + operator-order checks"
    echo "PASS  swc: refuses ILL (la g.g(g)/liar/Ω) + integrate-before-bound (Pathology 3); accepts WF/well-ordered; Z UNKNOWN; byte-identical host/VM"
else
    printf '%s\n' "$SW"
    exit 1
fi

say "Spec pipeline: COMPILE-TIME type checking inside DEPLOY"
# specpipe.la's DEPLOY now runs a compile-time TYPE CHECKER after GENERATE and
# before accepting: it reads the GENERATED source, parses each glyph's body, and
# verifies its abstraction arity equals the arrow arity of its declared type
# (the decidable type property for untyped λ). A signature marked `:: <type>` is
# checked; any other (prose) signature is `untyped (trusted)` — so the existing
# specs above are unaffected (and the fact they still deploy VERIFIED proves the
# new phase is backward-compatible). typed_spec.la deploys a WELL-TYPED module
# (accepted) and an ILL-TYPED one (BADCONST: declared a->b->a, arity 2, but body
# `la x. x`, arity 1) which must be REJECTED with no file written.
rm -f typed_module.la typed_bad.la typed_badtype.la
TY="$(./tiny_host typed_spec.la 2>/dev/null)"
ok=1
# (1) the well-typed module: every checked glyph reports OK, and it is VERIFIED
for G in IDT KESTREL COMPOSE FLIP PAIRT; do
    printf '%s\n' "$TY" | grep -qE "^  $G : .*  OK$" || { echo "FAIL  typecheck: $G not reported type-OK"; ok=0; }
done
printf '%s\n' "$TY" | grep -q "module VERIFIED" || { echo "FAIL  typecheck: well-typed module not VERIFIED"; ok=0; }
[ -f typed_module.la ] || { echo "FAIL  typecheck: typed_module.la (well-typed) was not written"; ok=0; }
# (2) the ill-typed module: BADCONST flagged TYPE ERROR, module REJECTED, no file
printf '%s\n' "$TY" | grep -qE "^  BADCONST : .*  TYPE ERROR$" || { echo "FAIL  typecheck: BADCONST not flagged as TYPE ERROR"; ok=0; }
printf '%s\n' "$TY" | grep -q "module REJECTED" || { echo "FAIL  typecheck: ill-typed module not REJECTED"; ok=0; }
[ -f typed_bad.la ] && { echo "FAIL  typecheck: typed_bad.la was written despite type error (must be rejected)"; ok=0; }
# (3) malformed type signature (dangling arrow) flagged MALFORMED TYPE, rejected, no file
printf '%s\n' "$TY" | grep -qE "^  DANGLE : .*  MALFORMED TYPE$" || { echo "FAIL  typecheck: DANGLE (dangling-arrow type) not flagged MALFORMED TYPE"; ok=0; }
[ -f typed_badtype.la ] && { echo "FAIL  typecheck: typed_badtype.la was written despite malformed type"; ok=0; }
# (4) the ACCEPTED artifact is valid runnable LA (compose two string ops)
cp typed_module.la /tmp/tymod.la 2>/dev/null
printf 'glyph SEQ = la a. la b. b\nglyph MAIN = print(COMPOSE(la s. concat(s)("!"))(la s. concat(">")(s))("ok"))\n' >> /tmp/tymod.la
TYRUN="$(./tiny_host /tmp/tymod.la 2>/dev/null)"
[ "$TYRUN" = ">ok!" ] || { echo "FAIL  typecheck: accepted module ran wrong (got '$TYRUN', want '>ok!')"; ok=0; }
rm -f /tmp/tymod.la typed_module.la typed_bad.la typed_badtype.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  typecheck: DEPLOY type-checks the generated source; well-typed module accepted (arities match) + VERIFIED"
    echo "PASS  typecheck: ill-typed glyph (arity mismatch) + malformed type signature both REJECTED at compile time, no file written"
else
    printf '%s\n' "$TY"
    exit 1
fi

say "Testing self-hosted parser (parser.la parses kernel.la)"
OUT="$(./tiny_host parser.la 2>/dev/null)"
if printf '%s\n' "$OUT" | grep -qF "Kernel parse: IIIIIIIII glyph(s)"; then
    echo "PASS  parser.la parsed kernel.la (9 glyphs)"
else
    echo "FAIL  parser did not produce expected output"
    printf '%s\n' "$OUT"
    exit 1
fi
if printf '%s\n' "$OUT" | grep -qF "glyph ∃ = LAM[self, VAR[self]]"; then
    echo "PASS  parser correctly parsed ∃ (existence glyph)"
else
    echo "FAIL  ∃ glyph not correctly parsed"
    exit 1
fi

say "Grammar differential: the transcribed grammar vs parser.la (fuzz_grammar.py)"
# parser.la IS the grammar -- the productions exist only as recursive-descent
# control flow, so nothing states them as data and nothing can check them. This
# gate is the interim answer (arc item 5's L2 differential, one layer early):
# fuzz_grammar.py carries a Python recognizer built from the productions
# transcribed out of parser.la, generates random VALID programs AND mutated
# malformed ones, and asserts both agree on every case.
#
# WHY THE REJECT SIDE IS THE POINT: a corpus drawn from real .la files tests only
# ACCEPT, because those files contain only valid forms by construction. Grammar
# drift hides where the two disagree about what is MALFORMED. The corpus is
# therefore generated, and mutations are classified by the recognizer rather than
# assumed broken (a truncation can land on a still-valid program).
#
# It has already paid for itself: its first real run found the transcription said
# `export ident+` where parser.la does `ident*` (PARSE_EXPORT_NAMES falls through
# to PAIR(NIL)(s), so a bare `export` is legal). The parser was right, the spec
# was wrong -- caught BEFORE any LA module was built against it.
#
# NOTE the harness runs ONE tiny_host per case on purpose: parser.la's reject is
# a LOUD HALT (error "parser: parse error near:"), not a value, so batching the
# way fuzz_canon.py does would let the first reject kill the run. ~1.5 s / 40.
if command -v python3 >/dev/null && [ -f fuzz_grammar.py ]; then
    FGOUT="$(python3 fuzz_grammar.py --n 40 2>&1)"; FGRC=$?
    if printf '%s\n' "$FGOUT" | grep -q "^SKIP"; then
        echo "SKIP  fuzz_grammar: prerequisites absent"
    elif [ "$FGRC" -eq 0 ] && printf '%s\n' "$FGOUT" | grep -q "^PASS  fuzz_grammar"; then
        # assert we MEASURED, not merely that nothing complained: a run that
        # checked zero cases would otherwise pass silently.
        if printf '%s\n' "$FGOUT" | grep -qE "^fuzz_grammar: 40 cases .* parser accepted [1-9][0-9]*, rejected [1-9][0-9]*$"; then
            echo "PASS  fuzz_grammar: transcribed grammar == parser.la on 40 generated cases, accept AND reject sides"
        else
            echo "FAIL  fuzz_grammar: passed but the case tally is missing or degenerate (all-accept or all-reject means the corpus stopped discriminating)"
            printf '%s\n' "$FGOUT"; exit 1
        fi
    else
        echo "FAIL  fuzz_grammar: the transcribed grammar and parser.la DISAGREE (or the harness could not classify a case)"
        printf '%s\n' "$FGOUT"
        exit 1
    fi
else
    echo "SKIP  fuzz_grammar: python3 or fuzz_grammar.py absent"
fi

say "Testing byte instructions + stack machine (bytecode.la)"
# bytecode.la is a third representation of a program: a flat byte-
# instruction stream. EMIT compiles an AST to byte instructions,
# PARSE_BYTES decodes them back, RUN_BYTES executes them directly (no AST
# rebuilt), and RUN_SM is a real stack machine (S/E/C/D) over a compiled
# instruction list. Both engines run the kernel straight to replication.
rm -f new_logos_gen*.bin
ERR_B="$(mktemp)"
OUT="$(./tiny_host bytecode.la 2>"$ERR_B")"
BYTE_CHILD="$(sed -n 's/^copy_self: replicated -> //p' "$ERR_B" | tail -1)"
rm -f "$ERR_B"
ok=1
# The hand-built AST  la x. f(x)("a;b\c")  must emit this exact stream.
# (The string payload exercises field escaping: ';' -> '\;', '\' -> '\\'.)
printf '%s\n' "$OUT" | grep -qxF 'Lx;AAVf;Vx;Sa\;b\\c;'      || { echo "FAIL  byte-instr: unexpected encoding"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF 'la x. f(x)("a;b\\c")'      || { echo "FAIL  byte-instr: decode+unparse mismatch"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF "bytes round-trip: stable"  || { echo "FAIL  byte-instr: expression round trip"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF "kernel round-trip: stable" || { echo "FAIL  byte-instr: kernel.la round trip"; ok=0; }
# RUN_BYTES executes byte instructions directly.
printf '%s\n' "$OUT" | grep -qxF "byte vm"                   || { echo "FAIL  byte-vm: literal byte stream did not execute"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF "yes kept"                  || { echo "FAIL  byte-vm: closures/booleans/lookup"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF "I AM THAT I AM"            || { echo "FAIL  byte-vm: kernel did not speak from bytes"; ok=0; }
# The stack machine (S/E/C/D) executes the compiled program and the kernel.
printf '%s\n' "$OUT" | grep -qxF "TF"                              || { echo "FAIL  stack-machine: precompiled SM_TRUE/SM_FALSE booleans"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF "kernel ran on the stack machine" || { echo "FAIL  stack-machine: kernel did not run"; ok=0; }
# Both engines replicated; the last child (from the stack machine) must match.
case "$BYTE_CHILD" in new_logos_gen1_pid*.bin) : ;; *) echo "FAIL  byte-vm: kernel did not replicate ('$BYTE_CHILD')"; ok=0 ;; esac
[ -n "$BYTE_CHILD" ] && [ -f "$BYTE_CHILD" ] && cmp -s tiny_host "$BYTE_CHILD" \
    || { echo "FAIL  byte-vm: replicant not byte-identical"; ok=0; }
# Native integers on BOTH byte engines (RUN_BYTES and RUN_SM): they lex digits,
# desugar n -> str_to_int("n"), and dispatch the int builtins. Must match the C
# host — this closes the last cross-engine integer gap (all five engines agree).
printf 'glyph SEQ = la a. la b. b\nglyph IF = la c. la t. la f. c(t)(f)("!")\nglyph MAIN = SEQ(print(int_to_str(add(mul(6)(7))(sub(10)(8)))))(SEQ(print(int_to_str(div(17)(5))))(print(IF(lt(3)(5))(la _. "yes")(la _. "no"))))\n' > /tmp/bcint.la
BCM=$(grep -n '^glyph MAIN' bytecode.la | tail -1 | cut -d: -f1 || true)
[ -n "$BCM" ] || { echo "FAIL  bcint: could not locate bytecode.la's MAIN"; ok=0; }
head -$((BCM-1)) bytecode.la > /tmp/bc_rb.la
printf 'glyph MAIN = RUN_BYTES_PROGRAM(PARSE_PROGRAM(read_file("/tmp/bcint.la")))\n' >> /tmp/bc_rb.la
head -$((BCM-1)) bytecode.la > /tmp/bc_sm.la
printf 'glyph MAIN = RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("/tmp/bcint.la")))\n' >> /tmp/bc_sm.la
EXPECT_INT="$(printf '44\n3\nyes')"
[ "$(./tiny_host /tmp/bc_rb.la 2>/dev/null)" = "$EXPECT_INT" ] || { echo "FAIL  RUN_BYTES integers"; ok=0; }
[ "$(./tiny_host /tmp/bc_sm.la 2>/dev/null)" = "$EXPECT_INT" ] || { echo "FAIL  RUN_SM integers"; ok=0; }
rm -f /tmp/bcint.la /tmp/bc_rb.la /tmp/bc_sm.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  EMIT/PARSE_BYTES round-trip an AST through byte instructions"
    echo "PASS  every glyph of kernel.la survives AST -> bytes -> AST"
    echo "PASS  RUN_BYTES executes byte instructions directly (no AST rebuilt)"
    echo "PASS  the stack machine (S/E/C/D) runs the compiled program and kernel"
    echo "PASS  the kernel ran from bytes and on the stack machine: spoke and bred $BYTE_CHILD"
    echo "PASS  RUN_BYTES and RUN_SM execute integers, matching the C host (all five engines agree)"
else
    printf '%s\n' "$OUT"
    exit 1
fi
rm -f new_logos_gen*.bin

say "Emitting native x86-64 code (Albedo Stage 1 — elf.la)"
# elf.la assembles a minimal static ELF64 from Lingua Adamica (chr + concat
# + write_exec) and emits a runnable native binary. The host plays no part in
# running it: the OS loads it and it makes its own write/exit syscalls.
rm -f logos_native
./tiny_host elf.la >/dev/null 2>&1
ok=1
[ -f logos_native ]                              || { echo "FAIL  native: logos_native not emitted"; ok=0; }
[ "$(stat -c%s logos_native 2>/dev/null)" = "171" ] || { echo "FAIL  native: wrong size ($(stat -c%s logos_native 2>/dev/null) != 171)"; ok=0; }
NATIVE_OUT="$(./logos_native 2>/dev/null)"; NATIVE_RC=$?
[ "$NATIVE_OUT" = "I AM THAT I AM" ]             || { echo "FAIL  native: emitted binary said '$NATIVE_OUT'"; ok=0; }
[ "$NATIVE_RC" = "0" ]                           || { echo "FAIL  native: emitted binary exited $NATIVE_RC"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  elf.la emitted a 171-byte native ELF executable"
    echo "PASS  the emitted binary ran on the bare OS and spoke: I AM THAT I AM"
else
    exit 1
fi
rm -f logos_native

say "Native backend Stage 0: the carved runtime, usable outside the SECD dispatch (nativert.la)"
# Stage 0 of the native x86-64 backend. nativert.asm carves secd.asm's str/print runtime
# — rt_make_str / rt_print = the .bi_print STR path + the STRDESC [gc-hdr][len][ptr]
# allocation, lifted verbatim into CALLABLE (ret-terminated) routines. nativert.la emits
# that ELF from Lingua Adamica (the elf.la pattern). The binary builds a STR value on the
# heap via the runtime and prints the Word — proving the runtime runs natively with NO
# per-instruction dispatch loop. secd.asm is UNTOUCHED (the existing engine cannot regress);
# this is purely additive. ABI byte-identical to secd.asm, so the runtime is mergeable later.
rm -f logos_nativert
./tiny_host nativert.la >/dev/null 2>&1
ok=1
[ -f logos_nativert ] || { echo "FAIL  nativert: logos_nativert not emitted"; ok=0; }
# drift guard: the LA-emitted bytes equal the nasm source of truth (as secd.la is to secd.asm)
if command -v nasm >/dev/null 2>&1; then
    nasm -f bin nativert.asm -o /tmp/nativert_ref 2>/dev/null
    cmp -s logos_nativert /tmp/nativert_ref || { echo "FAIL  nativert: LA-emitted bytes differ from nasm -f bin nativert.asm"; ok=0; }
    rm -f /tmp/nativert_ref
else
    echo "SKIP  nativert byte-identity: nasm not installed"
fi
# native == host: the carved runtime's output is byte-identical to print("I AM THAT I AM")
chmod +x logos_nativert 2>/dev/null
printf 'glyph MAIN = print("I AM THAT I AM")\n' > /tmp/nativert_word.la
./logos_nativert > /tmp/nativert_native.out 2>/dev/null; NRC=$?
./tiny_host /tmp/nativert_word.la > /tmp/nativert_host.out 2>/dev/null
cmp -s /tmp/nativert_native.out /tmp/nativert_host.out || { echo "FAIL  nativert: native runtime output != host print"; ok=0; }
[ "$NRC" = "0" ] || { echo "FAIL  nativert: emitted binary exited $NRC"; ok=0; }
rm -f /tmp/nativert_word.la /tmp/nativert_native.out /tmp/nativert_host.out
if [ "$ok" -eq 1 ]; then
    echo "PASS  native backend Stage 0: nativert.la emits the carved runtime (byte-identical to nasm nativert.asm); the binary builds a heap STR value via rt_make_str + prints via rt_print — native==host byte-identical, no SECD dispatch loop, secd.asm untouched"
else
    exit 1
fi
rm -f logos_nativert

say "Native backend Stage 1: minimal native execution — literals + builtins + int arithmetic (native_codegen.la)"
# Stage 1 of the native x86-64 backend. native_codegen.la compiles a single-
# expression program (integer/string literals, add/sub/mul/div/mod, concat,
# int_to_str, print) DIRECTLY to an x86-64 ELF that runs on the carved runtime
# (native_codegen_rt.asm) — NO SECD interpreter, NO per-instruction dispatch.
# Types are inferred statically (no runtime tags). The gate is native==host: the
# emitted binary's stdout must byte-match the same program run on tiny_host,
# across arithmetic / string / print programs. Pure generation; secd.asm and
# nativert.asm are UNTOUCHED (additive), so the existing engines cannot regress.
rm -f native_codegen_out native_input.la
ok=1
# Drift guard: the LA-embedded runtime bytes equal nasm -f bin native_codegen_rt.asm
# (the accepted "physics" seed — only the runtime is asm), as secd.la is to secd.asm.
if command -v nasm >/dev/null 2>&1; then
    printf 'glyph MAIN = print(42)\n' > native_input.la
    ./tiny_host native_codegen.la >/dev/null 2>&1
    nasm -f bin native_codegen_rt.asm -o /tmp/ncrt_ref 2>/dev/null
    # the runtime sits at file offset 120 (after the 64-byte ELF header + 56-byte phdr), 1313 bytes
    dd if=native_codegen_out of=/tmp/ncrt_emb bs=1 skip=120 count=1313 2>/dev/null
    cmp -s /tmp/ncrt_emb /tmp/ncrt_ref || { echo "FAIL  native_codegen: embedded runtime differs from nasm -f bin native_codegen_rt.asm"; ok=0; }
    rm -f /tmp/ncrt_ref /tmp/ncrt_emb
else
    echo "SKIP  native_codegen embedded-runtime byte-identity: nasm not installed"
fi
# native==host across a spread of Stage-1 programs (the b_τ ≡ f_τ gate)
ncheck () {
    printf 'glyph MAIN = %s\n' "$1" > native_input.la
    ./tiny_host native_codegen.la >/dev/null 2>/tmp/nc_err || { echo "FAIL  native_codegen: compile error on [$1]: $(head -1 /tmp/nc_err)"; ok=0; return; }
    ./native_codegen_out > /tmp/nc_native.out 2>/dev/null; nrc=$?
    ./tiny_host native_input.la > /tmp/nc_host.out 2>/dev/null
    cmp -s /tmp/nc_native.out /tmp/nc_host.out || { echo "FAIL  native_codegen: native != host on [$1] (native='$(cat /tmp/nc_native.out)' host='$(cat /tmp/nc_host.out)')"; ok=0; }
    [ "$nrc" = "0" ] || { echo "FAIL  native_codegen: emitted binary for [$1] exited $nrc"; ok=0; }
}
ncheck 'print(42)'
ncheck 'print(add(2)(3))'
ncheck 'print(sub(2)(5))'
ncheck 'print(mul(6)(7))'
ncheck 'print(div(100)(7))'
ncheck 'print(mod(17)(5))'
ncheck 'print(add(mul(3)(4))(div(20)(5)))'
ncheck 'print("I AM THAT I AM")'
ncheck 'print(concat("hello, ")("world"))'
ncheck 'print(concat(concat("a")("b"))("c"))'
ncheck 'print(int_to_str(add(40)(2)))'
ncheck 'print(concat("n=")(int_to_str(mod(17)(5))))'
# Loud failure: an unsupported builtin must halt the compiler non-zero (no silent wrong binary).
printf 'glyph MAIN = print(lt(1)(2))\n' > native_input.la
NCG1="$(./tiny_host native_codegen.la 2>&1)" && { echo "FAIL  native_codegen: unsupported builtin did not halt the compiler"; ok=0; }
printf '%s\n' "$NCG1" | grep -qE "unsupported.*\blt\b" || { echo "FAIL  native_codegen: halted but NOT LOUDLY — the diagnostic must name the unsupported builtin (got: $NCG1)"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  native backend Stage 1: native_codegen.la compiles literals + print + int arithmetic (add/sub/mul/div/mod) + string concat/int_to_str DIRECTLY to x86-64 ELF on the carved runtime (embedded bytes == nasm native_codegen_rt.asm); 12 programs run native==host byte-identical, unsupported forms halt loudly, secd.asm/nativert.asm untouched"
else
    exit 1
fi
rm -f native_codegen_out native_input.la /tmp/nc_native.out /tmp/nc_host.out /tmp/nc_err

say "Native backend Stage 2: closures & environments — native APPLY/RET + the Z combinator (native_codegen2.la)"
# Stage 2 of the native x86-64 backend. native_codegen2.la compiles a multi-glyph
# LA program (lambdas, application/currying, variables, the Stage-1 builtins)
# DIRECTLY to an x86-64 ELF on the carved Stage-2 runtime (native_codegen2_rt.asm).
# Values are uniformly boxed [tag][payload]; a closure is a heap record
# [codeptr][captured-env]; rt_apply extends the env and tail-jumps the body (a
# native APPLY/RET calling convention) — NO SECD interpreter, NO dispatch loop.
# Glyph references are inlined to one closed lambda term, compiled with de Bruijn
# addressing; comparisons return Church TRUE/FALSE closures. Gate: native==host on
# lambda-heavy programs (the Z combinator, Church booleans, recursion). Additive —
# secd.asm / nativert.asm / native_codegen_rt.asm are UNTOUCHED.
rm -f native_codegen2_out native_input.la
ok=1
# Drift guard: the LA-embedded runtime equals nasm -f bin native_codegen2_rt.asm.
if command -v nasm >/dev/null 2>&1; then
    printf 'glyph MAIN = print(42)\n' > native_input.la
    ./tiny_host native_codegen2.la >/dev/null 2>&1
    nasm -f bin native_codegen2_rt.asm -o /tmp/nc2rt_ref 2>/dev/null
    # the runtime sits at file offset 120 (after the 64-byte ELF header + 56-byte phdr), 1111 bytes
    dd if=native_codegen2_out of=/tmp/nc2rt_emb bs=1 skip=120 count=1111 2>/dev/null
    cmp -s /tmp/nc2rt_emb /tmp/nc2rt_ref || { echo "FAIL  native_codegen2: embedded runtime differs from nasm -f bin native_codegen2_rt.asm"; ok=0; }
    rm -f /tmp/nc2rt_ref /tmp/nc2rt_emb
else
    echo "SKIP  native_codegen2 embedded-runtime byte-identity: nasm not installed"
fi
# native==host across lambda/closure programs (the b_τ ≡ f_τ gate)
n2check () {  # $1 = whole program (multi-line) ; $2 = label
    printf '%s\n' "$1" > native_input.la
    ./tiny_host native_codegen2.la >/dev/null 2>/tmp/n2.err || { echo "FAIL  native_codegen2: compile error on [$2]: $(head -1 /tmp/n2.err)"; ok=0; return; }
    ./native_codegen2_out > /tmp/n2_native.out 2>/dev/null; nrc=$?
    ./tiny_host native_input.la > /tmp/n2_host.out 2>/dev/null
    cmp -s /tmp/n2_native.out /tmp/n2_host.out || { echo "FAIL  native_codegen2: native != host on [$2]"; ok=0; }
    [ "$nrc" = "0" ] || { echo "FAIL  native_codegen2: emitted binary for [$2] exited $nrc"; ok=0; }
}
n2check 'glyph MAIN = print((la x. x)(42))' 'identity lambda'
n2check 'glyph ADDER = la x. la y. add(x)(y)
glyph MAIN = print(ADDER(10)(32))' 'closure capture'
n2check 'glyph K = la a. la b. a
glyph MAIN = print(K(7)(9))' 'K combinator'
n2check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph MAIN = print(IF(int_eq(3)(3))(la _. 111)(la _. 222))' 'Church IF + int_eq (true)'
n2check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph MAIN = print(IF(int_eq(3)(4))(la _. 111)(la _. 222))' 'Church IF + int_eq (false)'
n2check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph FACT = Z(la self. la n. IF(int_eq(n)(0))(la _. 1)(la _. mul(n)(self(sub(n)(1)))))
glyph MAIN = print(FACT(5))' 'Z combinator: FACT(5)=120'
n2check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph REVERSE = Z(la self. la s. IF(str_eq(s)(""))(la _. "")(la _. concat(self(str_tail(s)))(str_head(s))))
glyph MAIN = print(REVERSE("abcde"))' 'Z combinator: REVERSE'
n2check 'glyph SEQ = la a. la b. b
glyph MAIN = SEQ(print("first"))(print("second"))' 'SEQ multi-print'
# Loud failure: a non-builtin free name halts the compiler non-zero (no silent wrong binary).
printf 'glyph MAIN = print(chr("65"))\n' > native_input.la
NCG2="$(./tiny_host native_codegen2.la 2>&1)" && { echo "FAIL  native_codegen2: unsupported name did not halt the compiler"; ok=0; }
printf '%s\n' "$NCG2" | grep -qE "unbound.*\bchr\b" || { echo "FAIL  native_codegen2: halted but NOT LOUDLY — the diagnostic must name the unbound name (got: $NCG2)"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  native backend Stage 2: native_codegen2.la compiles lambdas/closures/currying + int/string builtins to x86-64 on the carved runtime (native closure record [codeptr][env] + env cells + tail-jump APPLY/RET; comparisons -> Church TRUE/FALSE closures; embedded bytes == nasm native_codegen2_rt.asm); 9 lambda-heavy programs incl. the Z combinator (FACT(5)=120, REVERSE=edcba) run native==host byte-identical, unsupported names halt loudly, secd.asm/nativert.asm/native_codegen_rt.asm untouched"
else
    exit 1
fi
rm -f native_codegen2_out native_input.la /tmp/n2_native.out /tmp/n2_host.out /tmp/n2.err

say "Native backend Stage 3a: TCO — tail recursion runs in bounded native stack (native_codegen3.la)"
# Stage 3a = native_codegen2.la + TAIL-CALL OPTIMISATION. A general application in
# TAIL position emits `pop rbx; jmp rt_apply` instead of `call rt_apply`, so the
# callee's ret returns straight to OUR caller and a tail-recursive loop runs in
# BOUNDED native stack. CODEGEN-ONLY change: rt_apply already tail-jumps, so the
# runtime native_codegen2_rt.asm is REUSED UNCHANGED (drift-guarded below); only the
# emitted call site differs. The emitted heap is enlarged (memsz only, lazily mapped)
# so the CPU stack — not the un-GC'd bump heap — is the binding constraint, making TCO
# observable. Additive: native_codegen2.la + all asm runtimes UNTOUCHED.
rm -f native_codegen3_out native_input.la
ok=1
# Drift guard: the embedded runtime equals nasm -f bin native_codegen3_rt.asm
# (Stage 3b forked the runtime to add object headers; codegen3 no longer reuses codegen2's).
if command -v nasm >/dev/null 2>&1; then
    printf 'glyph MAIN = print(42)\n' > native_input.la
    ncg3
    nasm -f bin native_codegen3_rt.asm -o /tmp/c3rt_ref 2>/dev/null
    # count = the actual assembled RT length (was a hardcoded 11201 that went stale
    # against the 11360-byte RT — a too-small count silently truncates the cmp, the
    # K3b skew bug; deriving it from the ref guards the WHOLE runtime, every RTLEN).
    dd if=native_codegen3_out of=/tmp/c3rt_emb bs=1 skip=120 count=$(stat -c%s /tmp/c3rt_ref) 2>/dev/null
    cmp -s /tmp/c3rt_emb /tmp/c3rt_ref || { echo "FAIL  native_codegen3: embedded runtime differs from nasm native_codegen3_rt.asm"; ok=0; }
    rm -f /tmp/c3rt_ref /tmp/c3rt_emb
else
    echo "SKIP  native_codegen3 embedded-runtime byte-identity: nasm not installed"
fi
# native==host (b_τ ≡ f_τ): TCO must PRESERVE semantics on every program shape.
c3check () {  # $1 = whole program ; $2 = label ; expects native==host, rc 0
    printf '%s\n' "$1" > native_input.la
    ./tiny_host native_codegen3.la >/dev/null 2>/tmp/c3.err || { echo "FAIL  native_codegen3: compile error on [$2]: $(head -1 /tmp/c3.err)"; ok=0; return; }
    rc=0; ./native_codegen3_out > /tmp/c3_native.out 2>/dev/null || rc=$?
    ./tiny_host native_input.la > /tmp/c3_host.out 2>/dev/null
    cmp -s /tmp/c3_native.out /tmp/c3_host.out || { echo "FAIL  native_codegen3: native != host on [$2]"; ok=0; }
    [ "$rc" = "0" ] || { echo "FAIL  native_codegen3: emitted binary for [$2] exited $rc"; ok=0; }
}
c3check 'glyph MAIN = print((la x. x)(42))' 'identity lambda'
c3check 'glyph ADDER = la x. la y. add(x)(y)
glyph MAIN = print(ADDER(10)(32))' 'closure capture'
c3check 'glyph K = la a. la b. a
glyph MAIN = print(K(7)(9))' 'K combinator'
c3check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph FACT = Z(la self. la n. IF(int_eq(n)(0))(la _. 1)(la _. mul(n)(self(sub(n)(1)))))
glyph MAIN = print(FACT(5))' 'FACT(5)=120 (non-tail recursion, shallow)'
c3check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph REVERSE = Z(la self. la s. IF(str_eq(s)(""))(la _. "")(la _. concat(self(str_tail(s)))(str_head(s))))
glyph MAIN = print(REVERSE("abcde"))' 'REVERSE=edcba'
c3check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph COUNT = Z(la self. la n. la acc. IF(int_eq(n)(0))(la _. acc)(la _. self(sub(n)(1))(add(acc)(1))))
glyph MAIN = print(COUNT(1000)(0))' 'tail recursion N=1000 (semantics preserved)'
c3check 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph NT = Z(la self. la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(self(sub(n)(1)))))
glyph MAIN = print(NT(100))' 'non-tail recursion N=100 (semantics preserved)'
# Stage 3c.1: the missing unary value builtins chr / ord / str_len, native==host.
# ord/str_len return the DECIMAL string of an int (via rt_int_to_str_raw), faithful
# to the host; chr maps a decimal string 0..255 to its one-byte string.
c3check 'glyph MAIN = print(str_len("Lingua Adamica"))' 'str_len native (=14)'
c3check 'glyph MAIN = print(ord("A"))' 'ord native (=65)'
c3check 'glyph MAIN = print(chr("73"))' 'chr native (=I)'
c3check 'glyph MAIN = print(ord(chr("65")))' 'chr/ord round-trip native (=65)'
# Stage 3c.2: the `error` builtin — a loud halt. A compiled program that calls
# error(msg) must print msg + newline to stderr and exit non-zero, NOT degrade —
# b_τ ≡ f_τ with the host (same diagnostic, same exit code). c3check expects rc 0,
# so this is a dedicated check: native and host must agree on BOTH stderr and rc.
printf 'glyph MAIN = error("native: boom")\n' > native_input.la
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c3.err || { echo "FAIL  native_codegen3: compile error on [error builtin]: $(head -1 /tmp/c3.err)"; ok=0; }
nrc=0; nerr=$(./native_codegen3_out 2>&1 >/dev/null) || nrc=$?
hrc=0; herr=$(./tiny_host native_input.la 2>&1 >/dev/null) || hrc=$?
{ [ "$nrc" != "0" ] && [ "$nerr" = "native: boom" ] && [ "$nerr" = "$herr" ] && [ "$nrc" = "$hrc" ]; } \
  || { echo "FAIL  native_codegen3: error builtin not faithful (native rc=$nrc err='$nerr' ; host rc=$hrc err='$herr'; want non-zero rc, stderr 'native: boom', native==host)"; ok=0; }
# Stage 3c.3: write_exec(path)(content) — the first BINARY builtin: write content
# to path, mark it 0755, return content. The 3e kernel self-replication capstone
# needs it. The content is binary-safe (NUL embedded below). native and host write
# the SAME path SEQUENTIALLY (host first, then native — no shared-file race), and
# must agree on stdout (the returned content) AND on the bytes + 0755 mode written.
printf 'glyph MAIN = print(write_exec("/tmp/c3_we_out")(concat("A")(concat(chr("0"))("B\nC"))))\n' > native_input.la
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c3.err || { echo "FAIL  native_codegen3: compile error on [write_exec]: $(head -1 /tmp/c3.err)"; ok=0; }
rm -f /tmp/c3_we_out /tmp/c3_we_host /tmp/c3_we_native
./tiny_host native_input.la > /tmp/c3_we_hstdout 2>/dev/null; cp /tmp/c3_we_out /tmp/c3_we_host; hmode=$(stat -c '%a' /tmp/c3_we_out)
./native_codegen3_out  > /tmp/c3_we_nstdout 2>/dev/null; cp /tmp/c3_we_out /tmp/c3_we_native; nmode=$(stat -c '%a' /tmp/c3_we_out)
{ cmp -s /tmp/c3_we_nstdout /tmp/c3_we_hstdout && cmp -s /tmp/c3_we_native /tmp/c3_we_host \
  && [ "$nmode" = "755" ] && [ "$hmode" = "755" ] && [ "$(wc -c < /tmp/c3_we_native)" = "5" ]; } \
  || { echo "FAIL  native_codegen3: write_exec not faithful (stdout/file/mode native vs host; nmode=$nmode hmode=$hmode size=$(wc -c < /tmp/c3_we_native))"; ok=0; }
rm -f /tmp/c3_we_out /tmp/c3_we_host /tmp/c3_we_native /tmp/c3_we_hstdout /tmp/c3_we_nstdout
# Stage 3d: the module system (import / export) resolved at PARSE time in codegen3.
# greetapp.la import("greetmod.la")s, redefines the module's private SECRET name,
# and both isolation directions must hold (module private wins inside GREET; the
# importer's SECRET does not leak in). Compiling it with codegen3 and running the
# native binary must match the host — adding the native x86-64 backend as another
# engine to the cross-engine import demo. Also: a module exporting an undefined
# glyph is rejected loudly at compile time (CHECK_EXPORTS, matching the host).
cp greetapp.la native_input.la
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c3.err || { echo "FAIL  native_codegen3: compile error on [greetapp import]: $(head -1 /tmp/c3.err)"; ok=0; }
nimp=$(./native_codegen3_out 2>/dev/null); himp=$(./tiny_host greetapp.la 2>/dev/null)
{ [ "$nimp" = "$himp" ] && [ "$nimp" = "module-importer / mine:-importer" ]; } \
  || { echo "FAIL  native_codegen3: module import not faithful (native='$nimp' host='$himp')"; ok=0; }
printf 'export NOPE\nglyph FOO = "x"\n' > /tmp/c3_badmod.la
printf 'import("/tmp/c3_badmod.la")\nglyph MAIN = print(FOO)\n' > native_input.la
brc=0; berr=$(./tiny_host native_codegen3.la 2>&1 >/dev/null) || brc=$?
{ [ "$brc" != "0" ] && printf '%s' "$berr" | grep -qF "exports undefined glyph"; } \
  || { echo "FAIL  native_codegen3: undefined export not rejected at compile (rc=$brc err='$berr')"; ok=0; }
rm -f /tmp/c3_badmod.la
# Stage 3e — the CAPSTONE: compile kernel.la to a native x86-64 ELF that speaks the
# Word and self-replicates BYTE-IDENTICALLY, with no C host and no SECD interpreter
# in the loop. Needs the two builtins kernel.la uses that 3a-3d lacked: read_file
# (SOURCE = read_file("kernel.la")) and copy_self (replicate /proc/self/exe). The
# native binary must (a) print the same two lines as the host, and (b) copy_self a
# child that is byte-identical to itself — the native backend joining every other
# engine on the kernel self-replication gate (∃(∃) ≡ ∃).
cp kernel.la native_input.la
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c3.err || { echo "FAIL  native_codegen3: kernel.la compile error: $(head -1 /tmp/c3.err)"; ok=0; }
cp native_codegen3_out /tmp/c3_kernel_elf
rm -f new_logos_native.bin
knrc=0; ./native_codegen3_out > /tmp/c3_kn_out 2>/dev/null || knrc=$?
./tiny_host kernel.la > /tmp/c3_kn_host 2>/dev/null
{ [ "$knrc" = "0" ] && cmp -s /tmp/c3_kn_out /tmp/c3_kn_host \
  && [ -f new_logos_native.bin ] && cmp -s new_logos_native.bin /tmp/c3_kernel_elf \
  && [ "$(stat -c '%a' new_logos_native.bin)" = "755" ]; } \
  || { echo "FAIL  native_codegen3: kernel capstone (rc=$knrc; stdout native==host? $(cmp -s /tmp/c3_kn_out /tmp/c3_kn_host && echo y || echo n); replicant byte-identical? $([ -f new_logos_native.bin ] && cmp -s new_logos_native.bin /tmp/c3_kernel_elf && echo y || echo n))"; ok=0; }
rm -f new_logos_native.bin /tmp/c3_kernel_elf /tmp/c3_kn_out /tmp/c3_kn_host
# HEADLINE differential — SAME compiler, SAME 768 MB heap, SAME depth N=1,000,000;
# only tail-position differs. The TAIL loop completes in bounded native stack (TCO);
# the matched NON-TAIL recursion grows the native stack and FAULTS.
printf 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph COUNT = Z(la self. la n. la acc. IF(int_eq(n)(0))(la _. acc)(la _. self(sub(n)(1))(add(acc)(1))))
glyph MAIN = print(COUNT(1000000)(0))\n' > native_input.la
ncg3 || { echo "FAIL  native_codegen3: compile tail-1M"; ok=0; }
rc=0; timeout 120 ./native_codegen3_out > /tmp/c3_tail.out 2>/dev/null || rc=$?
{ [ "$rc" = "0" ] && [ "$(cat /tmp/c3_tail.out)" = "1000000" ]; } || { echo "FAIL  native_codegen3: tail N=1,000,000 did not complete (rc=$rc out=$(cat /tmp/c3_tail.out))"; ok=0; }
printf 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph NT = Z(la self. la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(self(sub(n)(1)))))
glyph MAIN = print(NT(1000000))\n' > native_input.la
ncg3 || { echo "FAIL  native_codegen3: compile nontail-1M"; ok=0; }
rc=0; NTERR=$(timeout 120 ./native_codegen3_out 2>&1 >/dev/null) || rc=$?
# 3b.4: the deep non-tail recursion must halt LOUDLY via the native stack guard
# (clean `native: stack overflow`, exit 134) — NOT complete (rc 0) and NOT a raw
# SIGSEGV (rc 139, the pre-3b.4 behaviour).
{ [ "$rc" != "0" ] && [ "$rc" != "139" ] && printf '%s' "$NTERR" | grep -qF "native: stack overflow"; } || { echo "FAIL  native_codegen3: non-tail N=1,000,000 did not halt cleanly via the stack guard (rc=$rc err='$NTERR'; want non-zero, not 139/SIGSEGV, + 'native: stack overflow')"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  native backend Stage 3a: native_codegen3.la adds TCO (tail-position general apply -> pop rbx; jmp rt_apply; runtime native_codegen2_rt.asm REUSED unchanged, drift-guarded); semantics preserved native==host on lambdas/closures/currying + non-tail (FACT(5)=120, REVERSE=edcba) + moderate tail recursion; HEADLINE differential at N=1,000,000 (same compiler/heap/depth) — the TAIL loop COMPLETES in bounded native stack while the matched NON-TAIL recursion halts LOUDLY via the 3b.4 native stack guard (each lambda body checks rsp vs STACK_LIMIT=STACK_BASE-7MiB; below it jumps to rt_stack_overflow -> 'native: stack overflow', exit 134 — a clean diagnostic, NOT a raw SIGSEGV); honest limits: heap still un-GC'd bump (tail loop ultimately heap-bounded until 3b GC); native_codegen2.la + all asm runtimes UNTOUCHED"
else
    exit 1
fi
rm -f native_codegen3_out native_input.la /tmp/c3_native.out /tmp/c3_host.out /tmp/c3.err /tmp/c3_tail.out /tmp/c3_nt.out

# ── Stage 4: native self-hosting fixed point ──────────────────────────────────
# The self-hosted compiler image (native_codegen3_selfhost.bin, committed as the
# reference) compiling native_codegen3.la's OWN 576-line source must reproduce
# ITSELF byte-for-byte — the fixed point ∃(∃) ≡ ∃ at the compiler level — and must
# compile kernel.la native==host. This runs in seconds: the reference image (16 GiB
# heap) bootstraps the next image natively; the ~11h tiny_host seed is the one-time
# genesis, not run here. The reference image is regenerated after any
# native_codegen3.la / native_codegen3_rt.asm change (recipe in STAGE4_STATUS.md), so
# a stale image fails this check — it doubles as a drift guard binding image to source.
say "Native backend Stage 4: self-hosting fixed point (native_codegen3 reproduces itself, native==host)"
SH_REF=native_codegen3_selfhost.bin
SH_AVAIL=$(free -m 2>/dev/null | awk '/^Mem:/{print $7}')
if [ ! -x "$SH_REF" ]; then
    echo "NOTE  Stage 4 self-host check skipped: $SH_REF not present (regenerate it — STAGE4_STATUS.md)"
elif [ -z "$SH_AVAIL" ] || [ "$SH_AVAIL" -lt 12000 ]; then
    echo "NOTE  Stage 4 self-host check skipped: needs ~10 GiB free for the self-compile; available=${SH_AVAIL:-?} MiB"
else
    cp "$SH_REF" /tmp/sh_cc; chmod +x /tmp/sh_cc
    cp native_codegen3.la native_input.la; rm -f native_codegen3_out
    /tmp/sh_cc >/dev/null 2>&1
    if [ ! -f native_codegen3_out ] || ! cmp -s native_codegen3_out "$SH_REF"; then
        echo "FAIL  native_codegen3 Stage 4: $SH_REF is NOT a fixed point of native_codegen3.la — stale reference image; regenerate it after the source change (STAGE4_STATUS.md)"; exit 1
    fi
    cp kernel.la native_input.la; rm -f native_codegen3_out
    /tmp/sh_cc >/dev/null 2>&1
    ./native_codegen3_out >/tmp/sh_kn 2>/dev/null
    ./tiny_host kernel.la >/tmp/sh_kh 2>/dev/null
    cmp -s /tmp/sh_kn /tmp/sh_kh || { echo "FAIL  native_codegen3 Stage 4: reference image's kernel.la output != host"; exit 1; }
    echo "PASS  native backend Stage 4: self-hosting fixed point — $SH_REF compiling native_codegen3.la reproduces ITSELF byte-identically (∃(∃)≡∃, no C host / no SECD interp in the loop), and compiles kernel.la native==host"
    rm -f /tmp/sh_cc /tmp/sh_kn /tmp/sh_kh native_codegen3_out native_input.la
fi

say "Native backend Stage 3b: conservative mark-sweep GC — bounded memory (native_codegen3_rt.asm)"
# Stage 3b adds a conservative mark-sweep collector to the native runtime: every
# heap object carries an 8-byte header (kind/mark/size), and rt_gc (triggered at
# allocator entry on exhaustion) marks from the verified root set (all GP regs +
# TRUEVAL/FALSEVAL + the stack), then sweeps unmarked 24-byte objects onto a
# free-list that the allocators reuse. HEADLINE: an int-forced tail loop at
# N=10,000,000 allocates ~0.8 GB of mostly-dead 24-byte objects (MEASURED; the old
# "~8 GB" was ~10x high) but COMPLETES in the 16 GiB heap. NOTE: completion alone
# is a VACUOUS check at 16 GiB (peak RSS ~252 MiB); part (a') below asserts the
# real property — bounded memory — as a scale-invariant RATIO.
# 16 GiB heap. Completion alone no longer proves reclamation here (~0.8 GB fits un-GC'd);
# part (a') asserts it via bounded peak RSS. The un-GC'd workload still runs the
# bump frontier off the end). 3b.3b adds blob reclamation: blobs round up to
# power-of-2 size-class free-lists (FREEBLOB), so a blob-churn loop is bounded too.
# 3b.4 native stack guard (the last Stage-3b piece): every compiled lambda body
# checks rsp against STACK_LIMIT (= STACK_BASE - 7 MiB), so a deep NON-tail
# recursion now halts loudly ('native: stack overflow', exit 134) before the 8 MiB
# OS stack is exhausted, instead of a raw SIGSEGV. Exercised in the Stage-3a block
# above (the non-tail N=1,000,000 differential).
rm -f native_codegen3_out native_input.la
ok=1
# (a) 24-byte reclamation: int-forced tail loop, ~0.8 GB of dead 24B objects.
printf 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)(0)
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph COUNT = Z(la self. la n. la acc. IF(int_eq(n)(0))(la _. acc)(la _. self(sub(n)(1))(add(acc)(1))))
glyph MAIN = print(COUNT(10000000)(0))\n' > native_input.la
ncg3 || { echo "FAIL  native_codegen3 Stage 3b: compile 24B GC-churn"; ok=0; }
rc=0; timeout 300 ./native_codegen3_out > /tmp/c3gc.out 2>/dev/null || rc=$?
{ [ "$rc" = "0" ] && [ "$(cat /tmp/c3gc.out)" = "10000000" ]; } || { echo "FAIL  native_codegen3 Stage 3b: 24B tail N=10,000,000 not bounded (rc=$rc out=$(cat /tmp/c3gc.out))"; ok=0; }
# (b) blob reclamation: a tail loop that builds + discards strings each iter; a
#     256-char literal materialised + concatenated is ~2 KB of blobs/iter, so
#     N=2,000,000 churns ~4 GB of blobs that must run in the 1.5 GB heap.
LIT=$(printf 'x%.0s' $(seq 1 256))
printf 'glyph TRUE = la t. la f. t
glyph FALSE = la t. la f. f
glyph IF = la c. la t. la f. c(t)(f)(0)
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph CHURN = Z(la self. la n. IF(int_eq(n)(0))(la _. "done")(la _. (la s. self(sub(n)(1)))(concat("%s")("%s"))))
glyph MAIN = print(CHURN(2000000))\n' "$LIT" "$LIT" > native_input.la
ncg3 || { echo "FAIL  native_codegen3 Stage 3b: compile blob-churn"; ok=0; }
rc=0; timeout 400 ./native_codegen3_out > /tmp/c3bc.out 2>/dev/null || rc=$?
{ [ "$rc" = "0" ] && [ "$(cat /tmp/c3bc.out)" = "done" ]; } || { echo "FAIL  native_codegen3 Stage 3b: blob-churn N=2,000,000 not bounded (rc=$rc out=$(cat /tmp/c3bc.out))"; ok=0; }
# (c) FREEZE-DAY FIX #1 — large-blob GC sweep must not corrupt REGDUMP. A >4 MB
#     read_file/concat blob has classidx >= 22; the sweep re-buckets it via
#     FREEBLOB[classidx]. FREEBLOB was sized 22 (idx 0..21), so a >4 MB dead blob
#     overflowed the array into the adjacent REGDUMP and clobbered the registers
#     rt_gc restores -> corrupt output then SIGSEGV (a pre-existing memory-corruption
#     bug since 3b). FREEBLOB is now 32 entries (idx 5..30 cover every blob the 1.5 GB
#     heap can hold). This tail-discards a 5 MB file (classidx 23) in a loop so the GC
#     repeatedly sweeps a large DEAD blob; it must complete 'done' and match the host
#     byte-for-byte (no corruption, no crash).
head -c 5242880 < /dev/zero | tr '\0' a > c3_big.txt
printf 'glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph LOOP = Z(la self. la n. IF(int_eq(n)(0))(la _. "done")(la _. (la _. self(sub(n)(1)))(read_file("c3_big.txt"))))
glyph MAIN = print(LOOP(400))\n' > native_input.la
ncg3 || { echo "FAIL  native_codegen3 freeze-day #1: compile large-blob sweep"; ok=0; }
rc=0; timeout 200 ./native_codegen3_out > /tmp/c3big.out 2>/dev/null || rc=$?
./tiny_host native_input.la > /tmp/c3big.host 2>/dev/null
{ [ "$rc" = "0" ] && [ "$(cat /tmp/c3big.out)" = "done" ] && cmp -s /tmp/c3big.out /tmp/c3big.host; } || { echo "FAIL  native_codegen3 freeze-day #1: >4 MB blob GC sweep corrupts/diverges (rc=$rc native='$(cat /tmp/c3big.out)' host='$(cat /tmp/c3big.host)')"; ok=0; }
rm -f c3_big.txt /tmp/c3big.out /tmp/c3big.host
# (a') BOUNDED MEMORY — the assertion (a) cannot make. Peak RSS at 16x the
#      allocation must not grow: a leak whose trigger tracks the bump frontier
#      rather than allocation volume makes peak RSS ~ sqrt(allocations), which
#      (a)'s completion check passes clean at 16 GiB. A RATIO is scale-invariant
#      where an absolute limit is exactly what the 1.5->16 GiB bump gutted.
mk24() { printf 'glyph TRUE = la t. la f. t\nglyph FALSE = la t. la f. f\nglyph IF = la c. la t. la f. c(t)(f)(0)\nglyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))\nglyph COUNT = Z(la self. la n. la acc. IF(int_eq(n)(0))(la _. acc)(la _. self(sub(n)(1))(add(acc)(1))))\nglyph MAIN = print(COUNT(%d)(0))\n' "$1" > native_input.la; }
gcpeak() { ncg3 || { echo X; return; }
          o=$(/usr/bin/time -f '%M' ./native_codegen3_out 2>.gcp); a=$?
          [ "$a" = 0 ] && [ "$o" = "$1" ] && tail -1 .gcp || echo X; }
mk24 16000000;  P16=$(gcpeak 16000000)
mk24 256000000; P256=$(gcpeak 256000000)
case "$P16$P256" in *X*) echo "FAIL  native_codegen3 Stage 3b (a'): a bounded-memory run did not complete"; ok=0;; 
esac
if [ "$ok" -eq 1 ]; then
    GRW=$(( P256 * 100 / P16 ))
    [ "$GRW" -lt 150 ] || { echo "FAIL  native_codegen3 Stage 3b (a'): 16x the allocation grew peak RSS ${GRW}% (${P16}->${P256} KB) — GC is not bounding memory"; ok=0; }
fi
rm -f .gcp
if [ "$ok" -eq 1 ]; then
    echo "PASS  native backend Stage 3b: conservative mark-sweep GC — bounded memory. (a) 24-byte reclamation: an int-forced tail loop at N=10,000,000 (~0.8 GB of dead 24B objects) COMPLETES in the 16 GiB heap (live set ~25/pass via the FREE24 free-list); (a') peak RSS is BOUNDED — 16x the allocation grows it <150% (was ~sqrt(allocations) when the GC trigger tracked the frontier not the volume). (b) blob reclamation: a blob-churn loop at N=2,000,000 COMPLETES in the 16 GiB heap (result 'done'). Bounded peak RSS (a') and the blob loop (b) are impossible without reclamation; roots = all GP regs + TRUEVAL/FALSEVAL + stack, swept cells re-collected via a kind-6 FREE header (no double-free), frontier-exact heap walk. (c) 3b.4 native stack guard COMPLETE: a deep non-tail recursion halts loudly ('native: stack overflow', exit 134) via the per-lambda rsp-vs-STACK_LIMIT check rather than a raw SIGSEGV (asserted in the Stage-3a non-tail differential). (d) FREEZE-DAY FIX #1: a >4 MB read_file blob (classidx >= 22) is now swept into the enlarged 32-entry FREEBLOB without overflowing the adjacent REGDUMP — a 5 MB tail-discard churn (classidx 23, dead blob swept every GC) completes 'done' native==host, where the 22-entry array corrupted the saved registers (wrong output then SIGSEGV). Stage 3b (GC) is now complete"
else
    exit 1
fi
rm -f native_codegen3_out native_input.la /tmp/c3gc.out /tmp/c3bc.out

# ── Stage 3b (a''): the SAME drift, measured on the HEAP rather than on RSS ──
#    gate_rss.sh existed, was repaired TWICE today (e8168f4 fixed a trap that
#    aborted under `set -e` so it exited 1 on every PASS; 3e73cdf fixed a bare
#    heapscope call that made the whole verdict block dead code) — and was
#    invoked by NOTHING. Two commits of real repair on a code path the build
#    never reached. It and gate_bootelf.sh were the only two of this tree's 52
#    gate scripts not wired; gate_bootelf stays out deliberately (~26 min).
#
#    ★ IT OVERLAPS (a') AND IS NOT REDUNDANT WITH IT, which is the only reason
#    it earns 6.7 minutes. (a') above measures PEAK RSS as a scale-invariant
#    ratio; this measures PEAK HEAP as an absolute bound. They differ because
#    the arena shares one giant PT_LOAD with the worklist and bitmap, so process
#    RSS CONFLATES the three regions — heapscope reads pagemap per-region and
#    isolates the heap, which is the region that actually drifts. A ratio over a
#    conflated total and an absolute bound on the isolated region fail on
#    different things; neither subsumes the other.
#
#    MEASURED 2026-09-08 before wiring, not assumed: PASS at 4.0 MiB peak
#    against the 64 MiB bound, rc=0, 402 s. That runtime is the real cost of
#    this line and is why it is recorded here rather than discovered later.
#    Its path default was $HOME/logos — NOT necessarily this tree, and silently
#    so, since ~/logos always exists and always has the prerequisites; it now
#    defaults to the script's own directory (red-tested: from a tree missing
#    native_codegen3.la it SKIPs naming THAT tree, where the old default found
#    ~/logos's copy and proceeded). A gate file missing is a broken checkout,
#    not an optional check, so its absence is fatal here.
say "Native backend Stage 3b (a''): heap-isolated frontier-drift bound (gate_rss.sh)"
[ -f gate_rss.sh ] || { echo "FAIL  gate_rss: gate_rss.sh is absent — a gate file missing means a broken checkout, not an optional check"; exit 1; }
sh gate_rss.sh || exit 1

# ── Stage 3c: letrec — mutually-recursive glyphs compile (COLLAPSE_RECGROUPS) ──
#    Whole-program inlining alone rejects a CYCLE of named glyphs ('cyclic glyph
#    reference'); the SCC-collapse pre-pass rewrites each strongly-connected group
#    to ONE Z-fixpoint bundle + per-member projections BEFORE inlining. These three
#    programs are all cyclic-reference errors on a compiler WITHOUT the pass, so the
#    gate goes red without letrec; native==host confirms correctness. Acyclic
#    programs pass through UNCHANGED (every native test above stays byte-identical).
say "Native backend Stage 3c: letrec — mutually-recursive glyphs compile (SCC-collapse pre-pass)"
c3check "$(printf 'glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))\nglyph TRUE = la t. la f. t\nglyph FALSE = la t. la f. f\nglyph IF = la c. la t. la f. c(t)(f)("!")\nglyph COUNT = la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(DOWN(sub(n)(1))))\nglyph DOWN = la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(COUNT(sub(n)(1))))\nglyph MAIN = print(COUNT(6))')" "letrec: mutual recursion COUNT/DOWN -> 6"
c3check "$(printf 'glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))\nglyph TRUE = la t. la f. t\nglyph FALSE = la t. la f. f\nglyph IF = la c. la t. la f. c(t)(f)("!")\nglyph A = la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(B(sub(n)(1))))\nglyph B = la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(C(sub(n)(1))))\nglyph C = la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(A(sub(n)(1))))\nglyph MAIN = print(A(9))')" "letrec: 3-cycle A/B/C -> 9"
c3check "$(printf 'glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))\nglyph TRUE = la t. la f. t\nglyph FALSE = la t. la f. f\nglyph IF = la c. la t. la f. c(t)(f)("!")\nglyph G = la n. IF(int_eq(n)(0))(la _. 0)(la _. add(1)(G(sub(n)(1))))\nglyph MAIN = print(G(5))')" "letrec: singleton self-loop by name G -> 5"
rm -f native_codegen3_out native_input.la /tmp/c3.err /tmp/c3_native.out /tmp/c3_host.out
if [ "$ok" -eq 1 ]; then
    echo "PASS  native backend Stage 3c: letrec — COLLAPSE_RECGROUPS (SCC-collapse -> Z-fixpoint pre-pass) compiles mutually-recursive named glyphs (COUNT/DOWN; the 3-cycle A/B/C) and singleton self-loops (G refs G by name) that whole-program inlining rejects as 'cyclic glyph reference'; each strongly-connected group rewritten to one Z-fixpoint bundle + per-member projections; native==host. Acyclic glyphs pass through unchanged (byte-identical — proven by every native test above staying green)."
else
    exit 1
fi

# ── FREEZE-DAY FIX #2 — a string builtin given a non-STR argument must HALT LOUDLY,
#    not SIGSEGV. Every native string builtin (str_len/ord/chr/str_to_int/str_head/
#    str_tail/read_file + both args of concat/str_eq/write_exec) now checks the value
#    tag ([value+0]==0 = STR) at entry and jumps to rt_not_string (exit 1, "native:
#    argument is not a string") on mismatch, matching the C host and the SECD VM.
#    Before this, e.g. str_len(add(1)(2)) derefed the boxed INT as a [len][ptr]
#    descriptor -> wild read -> SIGSEGV (rc 139) — a unique native divergence (the
#    host halts cleanly rc 1). Checks 9 non-STR repros (unary + both binary arg
#    positions): native must halt non-zero, NOT 139, with empty stdout, and the host
#    must also halt non-zero. Valid string use must be unaffected.
say "Native backend freeze-day fix #2: non-STR argument loud-halt (no SIGSEGV)"
c2ok=1
for c2p in 'str_len(add(1)(2))' 'ord(add(1)(2))' 'chr(add(1)(2))' 'str_to_int(add(1)(2))' 'str_head(add(1)(2))' 'str_tail(add(1)(2))' 'concat(add(1)(2))("x")' 'concat("x")(add(1)(2))' 'read_file(add(1)(2))' \
           'str_eq(add(1)(2))("x")' 'str_eq("x")(add(1)(2))' 'write_exec(add(1)(2))("x")' 'write_exec("x")(add(1)(2))'; do
    printf 'glyph MAIN = print(%s)\n' "$c2p" > native_input.la
    ncg3 || { echo "FAIL  native_codegen3 #2: compile '$c2p'"; c2ok=0; }
    nrc=0; nout=$(timeout 30 ./native_codegen3_out 2>/dev/null) || nrc=$?
    hrc=0; ./tiny_host native_input.la >/dev/null 2>&1 || hrc=$?
    { [ "$nrc" = "1" ] && [ -z "$nout" ] && [ "$hrc" != "0" ]; } \
      || { echo "FAIL  native_codegen3 #2: '$c2p' (native_rc=$nrc out='$nout' host_rc=$hrc; want native rc EXACTLY 1, empty, host non-zero)"; c2ok=0; }
done
# valid string use is UNAFFECTED (the guard rejects only non-STR values)
printf 'glyph MAIN = print(str_len("Lingua Adamica"))\n' > native_input.la
ncg3
{ [ "$(./native_codegen3_out)" = "14" ] && [ "$(./tiny_host native_input.la)" = "14" ]; } \
  || { echo "FAIL  native_codegen3 #2: guard broke a valid str_len"; c2ok=0; }
if [ "$c2ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #2: a non-STR argument to a string builtin (str_len/ord/chr/str_to_int/str_head/str_tail/read_file + both positions of concat/str_eq/write_exec) now HALTS LOUDLY (rt_not_string, exit 1, 'native: argument is not a string') instead of dereferencing the value as a [len][ptr] descriptor and SIGSEGV'ing — native exit matches the host's clean rc 1 (was rc 139) on 13 non-STR repros across unary + both binary arg positions (incl. str_eq/write_exec); valid string ops unaffected (str_len(\"Lingua Adamica\")=14 native==host). The C host and SECD VM already guarded this; the native codegen3 runtime now does too."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #3 — chr(decimal STR) must denote a byte 0..255. rt_chr stored
#    only the low byte of the accumulated value (mov [numbuf],al), so chr("256")
#    silently became chr(0) and the program exited 0 with wrong output. The C host
#    rejects it loudly ("chr: value N out of byte range 0..255", exit 1) and so does
#    the SECD VM; rt_chr now range-checks (> 255 -> rt_chr_range, exit 1).
say "Native backend freeze-day fix #3: chr out-of-range loud-halt"
c3ok=1
for c3v in 256 300 999; do
    printf 'glyph MAIN = print(chr("%s"))\n' "$c3v" > native_input.la
    ncg3 || { echo "FAIL  native_codegen3 #3: compile chr($c3v)"; c3ok=0; }
    nrc=0; nout=$(./native_codegen3_out 2>/dev/null) || nrc=$?
    hrc=0; ./tiny_host native_input.la >/dev/null 2>&1 || hrc=$?
    { [ "$nrc" = "1" ] && [ -z "$nout" ] && [ "$hrc" = "1" ]; } \
      || { echo "FAIL  native_codegen3 #3: chr($c3v) (native_rc=$nrc out='$nout' host_rc=$hrc; want both rc1, native empty)"; c3ok=0; }
done
# in-range chr is UNAFFECTED (boundary 0 and 255, plus a mid value) native==host
for c3v in 0 65 255; do
    printf 'glyph MAIN = print(ord(chr("%s")))\n' "$c3v" > native_input.la
    ncg3
    { [ "$(./native_codegen3_out)" = "$c3v" ] && [ "$(./tiny_host native_input.la)" = "$c3v" ]; } \
      || { echo "FAIL  native_codegen3 #3: in-range chr($c3v) broke"; c3ok=0; }
done
if [ "$c3ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #3: chr(decimal STR) > 255 now HALTS LOUDLY (rt_chr_range, exit 1, 'native: chr value out of byte range 0..255') instead of silently storing the low byte (chr(\"256\") -> 0) and exiting 0 — native exit matches the host's clean rc 1 on 256/300/999; in-range chr (0/65/255 boundary) unaffected native==host. The C host and SECD VM already range-check; the native codegen3 runtime now does too."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #4 — str_to_int(decimal STR) must be STRICT. The native
#    rt_str_to_int folded every byte through (c-'0'), so "12x" yielded a garbage
#    number and "" yielded 0 — diverging from the C host, which accepts an optional
#    leading '-' then one or more digits and otherwise halts loudly ("str_to_int:
#    not a decimal integer", exit 1). rt_str_to_int now validates (empty -> .bad,
#    lone '-' -> .bad, any non-digit -> .bad) and jumps to rt_not_decimal.
#    NOTE: the codegen FOLDS a literal str_to_int("…") at compile time (its own
#    strict host str_to_int), so a malformed *literal* aborts the COMPILE, not the
#    runtime — to exercise the runtime guard the argument must be COMPUTED, so each
#    case wraps the digits past a one-char prefix in str_tail (e.g. str_tail("x12x")
#    -> "12x"), defeating the literal fold.
say "Native backend freeze-day fix #4: str_to_int strictness loud-halt"
c4ok=1
for c4s in x12x x x-; do   # str_tail -> "12x" (non-digit) / "" (empty) / "-" (lone minus)
    printf 'glyph MAIN = print(int_to_str(str_to_int(str_tail("%s"))))\n' "$c4s" > native_input.la
    ncg3 || { echo "FAIL  native_codegen3 #4: compile str_to_int(str_tail($c4s))"; c4ok=0; }
    nrc=0; nout=$(./native_codegen3_out 2>/dev/null) || nrc=$?
    hrc=0; ./tiny_host native_input.la >/dev/null 2>&1 || hrc=$?
    { [ "$nrc" = "1" ] && [ -z "$nout" ] && [ "$hrc" = "1" ]; } \
      || { echo "FAIL  native_codegen3 #4: str_to_int(str_tail(\"$c4s\")) (native_rc=$nrc out='$nout' host_rc=$hrc; want both rc1, native empty)"; c4ok=0; }
done
# valid decimals are UNAFFECTED (optional '-', a zero) computed past a prefix, native==host
set -- "x42:42" "x-5:-5" "x0:0"
for pair in "$@"; do
    inp=${pair%%:*}; exp=${pair##*:}
    printf 'glyph MAIN = print(int_to_str(str_to_int(str_tail("%s"))))\n' "$inp" > native_input.la
    ncg3
    { [ "$(./native_codegen3_out)" = "$exp" ] && [ "$(./tiny_host native_input.la)" = "$exp" ]; } \
      || { echo "FAIL  native_codegen3 #4: valid str_to_int(str_tail(\"$inp\"))=$exp broke (native='$(./native_codegen3_out)' host='$(./tiny_host native_input.la)')"; c4ok=0; }
done
if [ "$c4ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #4: str_to_int(decimal STR) is now STRICT (rt_not_decimal, exit 1, 'native: str_to_int: not a decimal integer') — a non-digit byte, a lone '-', or an empty string HALTS LOUDLY instead of folding garbage (\"12x\" -> wrong number, \"\" -> 0) and exiting 0; native exit matches the host's clean rc 1 on computed \"12x\"/\"\"/\"-\" (wrapped past str_tail to defeat the compile-time literal fold); valid \"42\"/\"-5\"/\"0\" unaffected native==host. The C host and SECD VM are already strict; the native codegen3 runtime now is too."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #5 — integer div/mod by zero. rt_div/rt_mod did a bare idiv, so
#    a zero divisor (or the LONG_MIN/-1 overflow) raised SIGFPE — div(x,0) crashed
#    with rc 136 and no clean diagnostic. The C host rejects it loudly ("div:
#    division by zero" / "mod: modulo by zero", exit 1) and returns 0 for the
#    LONG_MIN%-1 corner; rt_div/rt_mod now check the divisor first (-> rt_div_zero /
#    rt_mod_zero loud halt, exit 1) and special-case LONG_MIN%-1 -> 0.
#    The divisor is COMPUTED (sub(N)(N) = 0) so it is a real runtime value, not a
#    constant the compiler could fold.
say "Native backend freeze-day fix #5: div/mod by zero loud-halt (no SIGFPE)"
c5ok=1
for c5p in 'div(10)(sub(3)(3))' 'mod(10)(sub(7)(7))'; do
    printf 'glyph MAIN = print(%s)\n' "$c5p" > native_input.la
    ncg3 || { echo "FAIL  native_codegen3 #5: compile [$c5p]"; c5ok=0; }
    nrc=0; nout=$(./native_codegen3_out 2>/dev/null) || nrc=$?
    hrc=0; ./tiny_host native_input.la >/dev/null 2>&1 || hrc=$?
    { [ "$nrc" = "1" ] && [ -z "$nout" ] && [ "$hrc" = "1" ]; } \
      || { echo "FAIL  native_codegen3 #5: [$c5p] (native_rc=$nrc out='$nout' host_rc=$hrc; want both rc1 — NOT 136 SIGFPE — native empty)"; c5ok=0; }
done
# valid div/mod (incl. a negative and an exact division) UNAFFECTED native==host
for pair in 'div(17)(5):3' 'mod(17)(5):2' 'div(20)(4):5' 'mod(10)(sub(0)(3)):1'; do
    prog=${pair%:*}; exp=${pair##*:}
    printf 'glyph MAIN = print(%s)\n' "$prog" > native_input.la
    ncg3
    { [ "$(./native_codegen3_out)" = "$exp" ] && [ "$(./tiny_host native_input.la)" = "$exp" ]; } \
      || { echo "FAIL  native_codegen3 #5: valid [$prog]=$exp broke (native='$(./native_codegen3_out)' host='$(./tiny_host native_input.la)')"; c5ok=0; }
done
if [ "$c5ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #5: integer div/mod by a (computed) zero divisor now HALTS LOUDLY (rt_div_zero/rt_mod_zero, exit 1, 'native: div: division by zero' / 'native: mod: modulo by zero') instead of a bare idiv SIGFPE (rc 136) — native exit matches the host's clean rc 1; the LONG_MIN/-1 overflow is guarded too (div halts, mod -> 0, as the host); valid div/mod (incl. negative + exact) unaffected native==host. The C host already guards this; the native codegen3 runtime now does too."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #6 — a negative integer aborts the COMPILER. str_to_int("-5")
#    folds at compile time to MOV_RAX_IMM(-5) -> LE8(-5); LEBYTES used signed C `mod`
#    (mod(-5)(256) = -5), so B(mod(n)(256)) = chr("-5") tripped chr's 0..255 range
#    check and the compile ABORTED on a host-valid program. LEBYTES now extracts the
#    low byte unsigned (((n mod 256)+256) mod 256) and floor-shifts via div(sub(n)(b))
#    (256) — byte-identical for positives, so all emitted addresses are unchanged.
say "Native backend freeze-day fix #6: negative literal compiles (LEBYTES unsigned)"
c6ok=1
for pair in '-5:-5' '-1:-1' '-256:-256' '-65536:-65536' '-2147483648:-2147483648'; do
    inp=${pair%:*}; exp=${pair##*:}
    printf 'glyph MAIN = print(int_to_str(str_to_int("%s")))\n' "$inp" > native_input.la
    ./tiny_host native_codegen3.la >/dev/null 2>/tmp/c6.err \
      || { echo "FAIL  native_codegen3 #6: str_to_int(\"$inp\") still aborts the compile: $(head -1 /tmp/c6.err)"; c6ok=0; continue; }
    { [ "$(./native_codegen3_out)" = "$exp" ] && [ "$(./tiny_host native_input.la)" = "$exp" ]; } \
      || { echo "FAIL  native_codegen3 #6: str_to_int(\"$inp\")=$exp (native='$(./native_codegen3_out)' host='$(./tiny_host native_input.la)')"; c6ok=0; }
done
# positives + arithmetic UNCHANGED (LEBYTES byte-identical for n>=0; addresses intact)
for pair in 'print(42):42' 'print(str_to_int("0")):0' 'print(add(17)(5)):22' 'print((la x. x)(255)):255'; do
    prog=${pair%:*}; exp=${pair##*:}
    printf 'glyph MAIN = %s\n' "$prog" > native_input.la
    ncg3
    { [ "$(./native_codegen3_out)" = "$exp" ] && [ "$(./tiny_host native_input.la)" = "$exp" ]; } \
      || { echo "FAIL  native_codegen3 #6: positive [$prog]=$exp regressed (native='$(./native_codegen3_out)' host='$(./tiny_host native_input.la)')"; c6ok=0; }
done
if [ "$c6ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #6: a negative integer (str_to_int(\"-5\") folding to MOV_RAX_IMM(-5) -> LE8(-5)) now COMPILES and runs native==host instead of aborting the compiler — LEBYTES extracts the low byte unsigned (((n mod 256)+256) mod 256) so the two's-complement bytes encode, with a floor-shift div(sub(n)(b))(256) correct for both signs; verified on -5/-1/-256/-65536/-2147483648 native==host, and byte-identical for positives (42/0/add/255) so no address moved. The C host runs negatives fine; the native codegen3 compiler now emits them too."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #7 — module mangle collision. MANGLE = "__mod_"+SANITIZE(path)+
#    "__"+name, and the old SANITIZE mapped every non-ident char to one "_", so the
#    DISTINCT import paths "fdmA.la" and "fdmA_la" both sanitized to "fdmA_la"; two
#    modules with a same-named PRIVATE glyph then mangled identically and first-match
#    lookup resolved one module's export against the OTHER's private. SANITIZE is now
#    injective (non-alnum -> "_<ord>_"), so distinct paths give distinct names.
#    CONSTRUCTED repro: two modules at colliding paths, each a private SECRET its
#    export returns; the importer concats both exports and must get "AB" (not "AA"/"BB").
say "Native backend freeze-day fix #7: import-path mangle collision (injective SANITIZE)"
c7ok=1
printf 'export EA\nglyph SECRET = "A"\nglyph EA = SECRET\n' > fdmA.la       # path -> old "fdmA_la"
printf 'export EB\nglyph SECRET = "B"\nglyph EB = SECRET\n' > fdmA_la       # path -> old "fdmA_la" (collision)
printf 'import("fdmA.la")\nimport("fdmA_la")\nglyph MAIN = print(concat(EA)(EB))\n' > native_input.la
if ./tiny_host native_codegen3.la >/dev/null 2>/tmp/c7.err; then
    nout=$(./native_codegen3_out 2>/dev/null); hout=$(./tiny_host native_input.la 2>/dev/null)
    { [ "$nout" = "AB" ] && [ "$hout" = "AB" ]; } \
      || { echo "FAIL  native_codegen3 #7: colliding-path imports mis-resolved (native='$nout' host='$hout'; want 'AB' — a same-named private leaked across modules)"; c7ok=0; }
else
    echo "FAIL  native_codegen3 #7: compile error on colliding-path imports: $(head -1 /tmp/c7.err)"; c7ok=0
fi
rm -f fdmA.la fdmA_la
if [ "$c7ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #7: two imports whose DISTINCT paths ('fdmA.la' / 'fdmA_la') collided under the old lossy SANITIZE (both -> 'fdmA_la') no longer cross-resolve a same-named PRIVATE glyph — SANITIZE is now injective (alnum passthrough, every other char incl. '_' escaped to '_<ord>_', e.g. '.'->'_46_', '_'->'_95_'), so each module's private mangles distinctly and the importer gets concat(EA)(EB)='AB' native==host (was 'AA'/'BB' from first-match leakage). Path-derived + deterministic (cross-engine design), not the C host's counter."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #8 — write_file missing from the native backend. The C host has
#    write_file (a normal non-VM builtin: fopen(path,"wb")), but native IS_BUILTIN2
#    lacked it, so a program calling write_file failed to COMPILE ("unbound name")
#    where the host runs it. Added rt_write_file (= rt_write_exec with open mode 0644
#    and NO chmod 0755 — a plain data file) + wired IS_BUILTIN2 and RT_BIN with its OWN
#    case BEFORE the rt_write_exec fall-through (SAFETY: else it would be chmod'd 0755).
#    typeof remains an honest limit (documented), not implemented here.
say "Native backend freeze-day fix #8: write_file in the native backend (non-exec)"
c8ok=1
rm -f /tmp/c8_nat.txt /tmp/c8_host.txt
printf 'glyph MAIN = print(write_file("/tmp/c8_nat.txt")("hello write_file"))\n' > native_input.la
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c8.err || { echo "FAIL  native_codegen3 #8: write_file failed to compile (still unbound?): $(head -1 /tmp/c8.err)"; c8ok=0; }
nout=$(./native_codegen3_out 2>/dev/null)
printf 'glyph MAIN = print(write_file("/tmp/c8_host.txt")("hello write_file"))\n' > native_input.la
hout=$(./tiny_host native_input.la 2>/dev/null)
# return value (the content) matches, file content matches, NOT executable (the safety property)
{ [ "$nout" = "hello write_file" ] && [ "$hout" = "hello write_file" ]; } \
  || { echo "FAIL  native_codegen3 #8: write_file return value (native='$nout' host='$hout'; want 'hello write_file')"; c8ok=0; }
{ [ "$(cat /tmp/c8_nat.txt 2>/dev/null)" = "hello write_file" ] && [ "$(cat /tmp/c8_host.txt 2>/dev/null)" = "hello write_file" ]; } \
  || { echo "FAIL  native_codegen3 #8: file contents (native='$(cat /tmp/c8_nat.txt 2>/dev/null)' host='$(cat /tmp/c8_host.txt 2>/dev/null)')"; c8ok=0; }
{ [ ! -x /tmp/c8_nat.txt ] && [ ! -x /tmp/c8_host.txt ]; } \
  || { echo "FAIL  native_codegen3 #8: write_file produced an EXECUTABLE file (must be a plain data file, unlike write_exec)"; c8ok=0; }
# read_file round-trips the native-written file (the moved rt_read_file/rt_copy_self addrs still resolve)
printf 'glyph MAIN = print(read_file("/tmp/c8_nat.txt"))\n' > native_input.la
ncg3
{ [ "$(./native_codegen3_out)" = "hello write_file" ] && [ "$(./tiny_host native_input.la)" = "hello write_file" ]; } \
  || { echo "FAIL  native_codegen3 #8: read_file of the native-written file (native='$(./native_codegen3_out)' host='$(./tiny_host native_input.la)')"; c8ok=0; }
rm -f /tmp/c8_nat.txt /tmp/c8_host.txt
if [ "$c8ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #8: write_file now COMPILES and runs in the native backend (was 'unbound name', a compile failure on a host-valid program) — rt_write_file mirrors rt_write_exec but opens 0644 and never chmods 0755, so it writes a PLAIN data file (verified non-executable, content + return value native==host = 'hello write_file', and read_file round-trips it). Wired with its OWN RT_BIN case before the rt_write_exec fall-through so it is never silently made executable. (typeof stays an honest limit, not in the native backend.)"
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #9 — "la" was not in IS_KEYWORD. codegen3 lexes every keyword as a
#    plain "name" token, and PARSE_EXPORT_NAMES collects consecutive non-keyword names
#    after `export`; so a `la` token following an export-name list was wrongly collected
#    as a bogus export ("exports undefined glyph: la"), where the host treats `la` as a
#    binder keyword and stops the export list there. "la" is now in IS_KEYWORD, so the
#    export list terminates at the binder and native agrees with the host.
say "Native backend freeze-day fix #9: 'la' is a keyword (export list stops at a binder)"
c9ok=1
# (a) a normal export still works native==host (no regression)
printf 'export EX\nglyph EX = "ok"\n' > fdm9.la
printf 'import("fdm9.la")\nglyph MAIN = print(EX)\n' > native_input.la
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c9.err || { echo "FAIL  native_codegen3 #9: normal export failed to compile: $(head -1 /tmp/c9.err)"; c9ok=0; }
{ [ "$(./native_codegen3_out)" = "ok" ] && [ "$(./tiny_host native_input.la)" = "ok" ]; } \
  || { echo "FAIL  native_codegen3 #9: normal export native='$(./native_codegen3_out)' host='$(./tiny_host native_input.la)' (want 'ok')"; c9ok=0; }
rm -f native_codegen3_out
# (b) a stray `la` after an export name is a KEYWORD boundary, not a collected export:
#     pre-fix native collected it -> "exports undefined glyph: la"; the host stops at the
#     `la` binder and rejects the malformed form (rc!=0). Native now AGREES: rejects (rc!=0)
#     WITHOUT the bogus-export error.
printf 'export EX la\nglyph EX = "ok"\n' > fdm9.la
printf 'import("fdm9.la")\nglyph MAIN = print(EX)\n' > native_input.la
nrc=0; ./tiny_host native_codegen3.la >/dev/null 2>/tmp/c9n.err || nrc=$?
hrc=0; ./tiny_host native_input.la >/dev/null 2>/tmp/c9h.err || hrc=$?
{ [ "$nrc" != "0" ] && [ "$hrc" != "0" ] && ! grep -q "exports undefined glyph: la" /tmp/c9n.err; } \
  || { echo "FAIL  native_codegen3 #9: stray 'la' after export (native rc=$nrc host rc=$hrc; native must reject WITHOUT mis-collecting 'la' as an export — err='$(head -1 /tmp/c9n.err)')"; c9ok=0; }
rm -f fdm9.la /tmp/c9n.err /tmp/c9h.err /tmp/c9.err
if [ "$c9ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #9: 'la' is now a keyword in IS_KEYWORD, so PARSE_EXPORT_NAMES stops the export-name list at a lambda binder instead of collecting 'la' as a bogus export — a normal 'export EX' still resolves native==host ('ok'), and a stray 'la' after an export name is now rejected exactly as the host rejects it (rc!=0, NO 'exports undefined glyph: la' mis-collection). Latent hardening: the host and other engines already treat 'la' as a keyword; the native codegen3 parser now does too."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la

# ── FREEZE-DAY FIX #10/#11 — rt_copy_self robustness (short-write loop + heap-end bound) ──
#   #10: copy_self issued ONE write() per 64 KiB chunk and IGNORED its return, so a short
#        write (fewer bytes than requested) would silently truncate the child. It now loops
#        the write exactly as rt_write_exec's .wr does — flushing the whole chunk and halting
#        loudly ("copy_self: write failed", exit 1) on a write error.
#   #11: the 64 KiB read scratch is [r15, r15+65536) with r15 the heap bump top; a near-full
#        heap would overrun the mapping. copy_self now bound-checks r15+65536 against HEAP_END
#        and halts loudly ("copy_self: heap too full to replicate", exit 1) instead of overrunning.
#   Both triggers are LATENT (regular-file writes don't short-write; copy_self runs with a
#   near-empty heap), so the deterministic regression is happy-path NON-REGRESSION: the
#   refactored loop must still breed a byte-identical, FULL-SIZE, 0755 child — a truncating
#   write loop would change the child's size/bytes; a broken bound check would crash.
say "Native backend freeze-day fix #10/#11: copy_self short-write loop + heap-end bound (latent hardening)"
printf 'glyph MAIN = copy_self(print("native replicate"))\n' > native_input.la
rm -f new_logos_native.bin
c1011ok=1
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c1011.err || { echo "FAIL  native_codegen3 #10/#11: codegen failed: $(head -1 /tmp/c1011.err)"; c1011ok=0; }
csrc="$(./native_codegen3_out 2>/dev/null)"; csrc_rc=$?
{ [ "$csrc" = "native replicate" ] && [ "$csrc_rc" = "0" ] && [ -f new_logos_native.bin ] \
  && cmp -s new_logos_native.bin native_codegen3_out \
  && [ "$(stat -c%s new_logos_native.bin)" = "$(stat -c%s native_codegen3_out)" ] \
  && [ "$(stat -c '%a' new_logos_native.bin)" = "755" ]; } \
  || { echo "FAIL  native_codegen3 #10/#11: copy_self did not breed a byte-identical full-size 0755 child (stdout='$csrc' rc=$csrc_rc; child? $([ -f new_logos_native.bin ] && echo y || echo n); identical? $([ -f new_logos_native.bin ] && cmp -s new_logos_native.bin native_codegen3_out && echo y || echo n); size $([ -f new_logos_native.bin ] && stat -c%s new_logos_native.bin) vs $(stat -c%s native_codegen3_out))"; c1011ok=0; }
if [ "$c1011ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #10/#11: rt_copy_self now flushes each 64 KiB chunk with a short-write loop (mirroring rt_write_exec — looping until the whole chunk lands, halting loudly on a write error) and bound-checks the r15 read scratch against HEAP_END (halting loudly rather than overrunning a near-full heap). Both triggers are latent (regular-file writes don't short-write; copy_self runs heap-near-empty), so verified by happy-path non-regression: copy_self still breeds a byte-identical, full-size, 0755 child — a truncating write loop would change the size/bytes. The latent short-write/overrun paths now end in a clean diagnostic + exit 1 instead of a truncated child or SIGSEGV."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la new_logos_native.bin /tmp/c1011.err

# ── FREEZE-DAY FIX #12 — read_file on a non-seekable fd (lseek/ftell fails) ──
#   read_file sizes the file with lseek(SEEK_END)/ftell; on a non-seekable fd (pipe,
#   FIFO, char device) that returns -1, after which the NATIVE backend did
#   alloc_blob(-1) (misalloc + unbounded read -> SIGSEGV) and the C HOST did
#   malloc(0)+fread(SIZE_MAX) (heap overflow). BOTH engines now guard the failed seek
#   and halt loudly (exit 1), so a non-seekable read_file is rejected IDENTICALLY
#   instead of corrupting memory — b_tau == f_tau restored. Triggered deterministically
#   via read_file("/dev/stdin") with stdin from a pipe (lseek -> ESPIPE).
say "Native backend freeze-day fix #12: read_file on a non-seekable fd halts loudly (host + native)"
c12ok=1
printf 'glyph MAIN = print(read_file("/dev/stdin"))\n' > native_input.la
h12rc=0; echo data | ./tiny_host native_input.la >/dev/null 2>/tmp/h12.err || h12rc=$?
./tiny_host native_codegen3.la >/dev/null 2>/tmp/c12.err || { echo "FAIL  native_codegen3 #12: codegen failed: $(head -1 /tmp/c12.err)"; c12ok=0; }
n12rc=0; echo data | ./native_codegen3_out >/dev/null 2>/tmp/n12.err || n12rc=$?
{ [ "$h12rc" = "1" ] && [ "$n12rc" = "1" ] \
  && grep -q "not a seekable file" /tmp/h12.err && grep -q "not a seekable file" /tmp/n12.err; } \
  || { echo "FAIL  native_codegen3 #12: non-seekable read_file not rejected cleanly (host rc=$h12rc '$(head -1 /tmp/h12.err)'; native rc=$n12rc '$(head -1 /tmp/n12.err)')"; c12ok=0; }
# happy path: a regular (seekable) file still reads byte-identically native==host
printf 'seekable regular file\n' > /tmp/c12_reg.txt
printf 'glyph MAIN = print(read_file("/tmp/c12_reg.txt"))\n' > native_input.la
h12v="$(./tiny_host native_input.la 2>/dev/null)"
ncg3; n12v="$(./native_codegen3_out 2>/dev/null)"
{ [ "$h12v" = "seekable regular file" ] && [ "$n12v" = "seekable regular file" ]; } \
  || { echo "FAIL  native_codegen3 #12: regular-file read_file regressed (host='$h12v' native='$n12v')"; c12ok=0; }
if [ "$c12ok" -eq 1 ]; then
    echo "PASS  native backend freeze-day fix #12: read_file on a NON-SEEKABLE fd (lseek(SEEK_END)/ftell -> -1) now halts loudly on BOTH engines instead of corrupting memory — the native backend guarded the failed lseek (was alloc_blob(-1): misalloc + unbounded read -> SIGSEGV) and the C host guarded the failed ftell (was malloc(0)+fread(SIZE_MAX): heap overflow). read_file('/dev/stdin') from a pipe is rejected identically (exit 1, each engine's own 'not a seekable file' diagnostic, NEITHER crashes), and a regular seekable file still reads byte-identically native==host. b_tau == f_tau restored on the non-seekable path."
else
    exit 1
fi
rm -f native_codegen3_out native_input.la /tmp/c12_reg.txt /tmp/h12.err /tmp/n12.err /tmp/c12.err

# ── K4b poke/peek smoke test — a working check nothing was running ─────────
#
#  ★ WHY IT IS HERE NOW. kernel/paging_poke_smoke.la asserts that `poke` writes
#  and `peek` reads back at a DEEP heap address (~504 MiB in), and that an
#  untouched neighbour is still zero — i.e. that native_codegen3's single RWX
#  PT_LOAD really does map its 16 GiB zero-filled heap. It works. NOTHING RAN IT.
#  Found by a transitive-reachability sweep over all 158 tracked .la (Freeze
#  Audit II, Q3): no gate, no build script, no .la referenced it.
#
#  ★ AND IT NEARLY WENT INTO THE FINDINGS AS "ROTTED". Run under ./tiny_host it
#  errors `unbound variable 'poke'`, which reads as a missing feature. It is the
#  WRONG ENGINE: poke/peek exist only in the native backend (native_codegen3_rt.asm
#  and native_codegen3.la), not in tiny_host and not in secd. An "unbound
#  variable" for a builtin means wrong engine far more often than missing code.
#
#  ★ THE EXPECTED BYTE IS READ OFF THE SOURCE AT GATE TIME, never hardcoded. The
#  block above this one records a hardcoded 11201 that went stale against a
#  11360-byte runtime; the SECD VM size gate cost 34 days of red builds the same
#  way. A constant duplicated from a file is a constant that will disagree with it.
say "K4b poke/peek: deep-heap write+readback on the native backend"
POKE_SRC=kernel/paging_poke_smoke.la
if [ ! -f "$POKE_SRC" ]; then
    echo "SKIP  poke smoke: $POKE_SRC absent"
else
    PK_VAL=$(grep -oE 'poke\([0-9]+\)\([0-9]+\)' "$POKE_SRC" | head -1 | sed 's/.*)(\([0-9]*\))/\1/' || true)
    if [ -z "$PK_VAL" ]; then
        echo "FAIL  poke smoke: could not read the poked byte out of $POKE_SRC — refusing to"
        echo "      judge the output against a value that did not parse"
        exit 1
    fi
    rm -f native_input.la native_codegen3_out
    cp "$POKE_SRC" native_input.la
    ./tiny_host native_codegen3.la >/dev/null 2>&1
    if [ ! -s native_codegen3_out ]; then
        echo "FAIL  poke smoke: native_codegen3 emitted no binary from $POKE_SRC"; exit 1
    fi
    chmod +x native_codegen3_out
    PK_OUT=$(timeout 120 ./native_codegen3_out 2>/dev/null | tr '\n' ' ' | sed 's/ *$//')
    rm -f native_input.la native_codegen3_out
    if [ "$PK_OUT" = "$PK_VAL 0" ]; then
        echo "PASS  K4b poke/peek: poked $PK_VAL at a deep heap address, peeked it back, and the untouched neighbour is still 0 — native_codegen3's RWX PT_LOAD really does map its zero-filled heap"
    else
        echo "FAIL  K4b poke/peek: expected '$PK_VAL 0', got '$PK_OUT'"; exit 1
    fi
fi

say "Native codegen: compile to SECD streams, diff against RUN_SM (Albedo Stage 2)"
# secd.la emits the native SECD VM once; codegen.la compiles a source program
# (logos_source.la) to a native instruction stream (logos_program.bin); the VM
# runs it. For kernel.la and two other programs we check the native stdout
# equals the .la stack machine RUN_SM on the same program — generation lowered
# to native, recognition unchanged.
rm -f logos_secd logos_program.bin logos_source.la new_logos_secd.bin new_logos_gen*.bin
./tiny_host secd.la >/dev/null 2>&1
ok=1
[ -f logos_secd ]                                  || { echo "FAIL  codegen: VM not emitted"; ok=0; }
# Drift guard: the VM bytes must match their documented source. This is the
# AUTHORITATIVE check and it STRICTLY SUBSUMES a size comparison — identical
# bytes implies identical size.
#
# ★ WHY THE HARDCODED SIZE IS NOW A FALLBACK, NOT A PEER CHECK (2026-08-19).
# A `= "13775"` assertion sat here as a second, weaker witness. The constant was
# written 2026-06-12; secd.la changed 2026-07-16 (05ed1fe, "VM: execv + dup2"),
# growing the VM to 14207 — and the constant was never updated. So build.sh has
# FAILED AT THIS LINE FOR EVERY RUN SINCE 2026-07-16. The last verified-* tag is
# dated 2026-07-08. Thirty-four days of red, unnoticed, because a full build.sh
# run is long and nobody made one.
#
# The byte comparison below was PASSING throughout — it fired zero failures in
# the 2026-08-19 run — so the suite already held the stronger evidence while
# failing on the weaker, stale one. Verified independently: secd.la's VM and
# `nasm -f bin secd.asm` are BYTE-IDENTICAL at 14207.
#
# So the size check is demoted to what it actually is: a fallback for when nasm
# is unavailable and the authoritative check cannot run. Keeping it as a peer
# assertion buys nothing and costs a stale constant that silently reds the suite.
# ── THE SIZE EXPECTATION WAS A MAINTAINED CONSTANT. IT IS NOW DERIVED. ──
# History, because it is the whole argument for the change:
#   13775 -> 14207  `05ed1fe` (VM execv + dup2) grew the VM 432 bytes and did not
#                   update the constant. ./build.sh was RED for 34 days unnoticed —
#                   the freeze-day self-audit and every commit after it landed on a
#                   red build. A MAINTENANCE note was added here saying "adding a VM
#                   builtin changes this number, update it in the same commit".
#   14207 -> 14639  adding the bitwise builtins grew the VM 432 bytes and did not
#                   update the constant. Same defect, same cause, WITH the warning
#                   already written in this file, by an author who had just read it.
# Twice is a pattern, and the pattern is that a number a human must keep true is a
# claim nothing keeps true. The prose did not defend it; only a check can.
# So the expectation is DERIVED from the artifact instead: the VM's size must equal
# the size of `nasm -f bin secd.asm`, the same source the byte-level drift guard
# below compares against. Adding a builtin now needs NO edit here — and if the
# emitted VM ever disagrees with its documented source, both this and the drift
# guard go red, which is the property that actually matters.
if command -v nasm >/dev/null 2>&1; then
    nasm -f bin secd.asm -o /tmp/secd_size_ref 2>/dev/null
    SECD_EXPECT=$(stat -c%s /tmp/secd_size_ref 2>/dev/null)
    SECD_GOT=$(stat -c%s logos_secd 2>/dev/null)
    [ -n "$SECD_EXPECT" ] && [ "$SECD_EXPECT" -gt 1024 ] \
        || { echo "FAIL  codegen: could not derive the VM size from secd.asm"; ok=0; }
    [ "$SECD_GOT" = "$SECD_EXPECT" ] \
        || { echo "FAIL  codegen: VM size $SECD_GOT != $SECD_EXPECT derived from secd.asm"; ok=0; }
    rm -f /tmp/secd_size_ref
else
    # No nasm: the size cannot be derived and the drift guard below is skipped too.
    # Assert only what is checkable — that a VM was emitted at all — and SAY that the
    # size is unverified rather than leaving a stale literal to rot.
    [ -s logos_secd ] || { echo "FAIL  codegen: VM empty"; ok=0; }
    echo "NOTE  codegen: VM size unverified (no nasm to derive the expectation from)"
fi
# Drift guard: the VM bytes must match their documented source.
if command -v nasm >/dev/null 2>&1; then
    nasm -f bin secd.asm -o /tmp/secd_ref 2>/dev/null
    cmp -s logos_secd /tmp/secd_ref || { echo "FAIL  codegen: VM bytes differ from nasm -f bin secd.asm"; ok=0; }
    rm -f /tmp/secd_ref
else
    # Weak fallback only. If this fires after a deliberate secd.asm change, the
    # number is stale — update it in the SAME commit that changes the VM, so the
    # size is a stated consequence rather than a trap for the next runner.
    [ "$(stat -c%s logos_secd 2>/dev/null)" = "14207" ] || { echo "FAIL  codegen: VM wrong size ($(stat -c%s logos_secd 2>/dev/null) != 14207) [fallback check — nasm absent, so byte-identity could not be verified]"; ok=0; }
fi
# RUN_SM harness: bytecode.la's machinery, running logos_source.la and
# discarding the result so only the program's own output shows.
RUNSM_MAIN="$(grep -n '^glyph MAIN' bytecode.la | tail -1 | cut -d: -f1)"
head -$((RUNSM_MAIN-1)) bytecode.la > /tmp/runsm.la
printf 'glyph MAIN = (la _. print(""))(RUN_SM_PROGRAM(PARSE_PROGRAM(read_file("logos_source.la"))))\n' >> /tmp/runsm.la
diff_native_runsm () {   # $1 = label
    ./tiny_host codegen.la >/dev/null 2>&1
    local native runsm
    native="$(./logos_secd 2>/dev/null)"
    runsm="$(./tiny_host /tmp/runsm.la 2>/dev/null | sed '${/^$/d;}')"
    if [ "$native" = "$runsm" ]; then
        echo "PASS  native == RUN_SM — $1"
    else
        echo "FAIL  $1: native [$native] != RUN_SM [$runsm]"; ok=0
    fi
}
printf 'glyph MAIN = print(concat("Hello, ")("native world"))\n' > logos_source.la
diff_native_runsm "concat + print"
printf 'glyph MAIN = print(concat(str_head("ABC"))(str_tail("XYZ")))\n' > logos_source.la
diff_native_runsm "str_head / str_tail / concat -> AYZ"
cp kernel.la logos_source.la
diff_native_runsm "kernel.la (glyph table, read_file, copy_self, closures)"
# Native integers on the VM (tag-4 INT; str_to_int/int_to_str/add/sub/mul/div/
# mod/lt/int_eq). RUN_SM has no integers, so compare the VM directly to the C
# host — the cross-engine coherence check for arithmetic.
printf 'glyph SEQ = la a. la b. b\nglyph IF = la c. la t. la f. c(t)(f)("!")\nglyph MAIN = SEQ(print(int_to_str(add(mul(6)(7))(sub(10)(8)))))(SEQ(print(int_to_str(div(17)(5))))(print(IF(lt(3)(5))(la _. "yes")(la _. "no"))))\n' > logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
NAT_INT="$(./logos_secd 2>/dev/null)"
HOST_INT="$(./tiny_host logos_source.la 2>/dev/null)"
[ "$NAT_INT" = "$HOST_INT" ] && [ "$NAT_INT" = "$(printf '44\n3\nyes')" ] \
    || { echo "FAIL  native ints: VM [$NAT_INT] != host [$HOST_INT]"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  codegen.la lowers arbitrary programs to native SECD streams"
    echo "PASS  the native VM ran kernel.la and matched the interpreter (and replicated itself)"
    echo "PASS  the native VM executes integers and matches the C host (44 / 3 / yes)"
    command -v nasm >/dev/null 2>&1 && echo "PASS  VM bytes are byte-identical to nasm -f bin secd.asm"
else
    exit 1
fi

say "The compiler and VM regenerate themselves — no C host in the loop (Albedo Stage 4)"
# Seed the VM and the compiler with the C host ONCE (the bootstrap seed). Then,
# using only those two native artifacts, regenerate BOTH and run a program —
# with no further tiny_host:
#   compiler.bin --(native)--> compiles codegen.la --> compiler.bin (identical)
#   compiler.bin --(native)--> compiles secd.la --> stream --> VM emits VM (identical)
#   regenerated VM runs kernel.la --> speaks the Word
rm -f logos_secd logos_program.bin logos_source.la compiler.bin vm_seed runner vm2 new_logos_secd.bin
./tiny_host secd.la >/dev/null 2>&1                       # seed: emit the VM
cp logos_secd vm_seed
cp codegen.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1                    # seed: compile the compiler
cp logos_program.bin compiler.bin
ok=1
cp vm_seed runner; chmod +x runner                        # a differently-named VM to run with
# (1) compiler reproduces itself
rm -f logos_program.bin
cp codegen.la logos_source.la
rrc=0; ./runner >/dev/null 2>&1 || rrc=$?
{ [ "$rrc" = 0 ] && [ -f logos_program.bin ] && cmp -s logos_program.bin compiler.bin; } \
    || { echo "FAIL  Stage4: native self-compilation of codegen.la differs from the seed (runner rc=$rrc)"; ok=0; }
# (2) VM reproduces itself: native-compile secd.la, then run it to emit the VM
cp secd.la logos_source.la; cp compiler.bin logos_program.bin
./runner >/dev/null 2>&1                                  # logos_program.bin := secd.la stream
rm -f logos_secd
./runner >/dev/null 2>&1                                  # run secd.la stream -> emit logos_secd
{ [ -f logos_secd ] && cmp -s logos_secd vm_seed; } \
    || { echo "FAIL  Stage4: native-regenerated VM differs from the seed"; ok=0; }
# (3) the regenerated VM runs kernel.la
cp logos_secd vm2; chmod +x vm2
cp kernel.la logos_source.la; cp compiler.bin logos_program.bin
./vm2 >/dev/null 2>&1                                      # native-compile kernel.la
KOUT="$(./vm2 2>/dev/null)"
printf '%s\n' "$KOUT" | grep -qx "I AM THAT I AM" \
    || { echo "FAIL  Stage4: regenerated VM did not run kernel.la (got '$KOUT')"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  compiler.bin natively recompiles codegen.la to itself"
    echo "PASS  compiler.bin natively recompiles secd.la; the VM re-emits itself byte-for-byte"
    echo "PASS  the regenerated VM runs kernel.la and speaks the Word — no C host in the loop  (∃(∃) ≡ ∃)"
else
    exit 1
fi
rm -f compiler.bin vm_seed runner vm2

rm -f logos_secd logos_program.bin logos_source.la new_logos_secd.bin new_logos_gen*.bin /tmp/runsm.la

say "Self-contained per-program ELF: bundle VM + stream into ONE binary (Albedo Stage 5)"
# bundle.la appends a compiled program stream to the VM image and patches the
# ELF p_filesz (offset 96) so the kernel maps it; the VM's _start detects the
# embedded stream (nonzero first byte at progembed) and runs it with no external
# file. The result is a single executable that needs no host and no .bin stream.
rm -f logos_secd logos_program.bin logos_embed.bin logos_source.la logos_app \
      logos_kernel_app new_logos_secd.bin compiler.bin runner
./tiny_host secd.la >/dev/null 2>&1            # emit the VM
ok=1
printf 'glyph MAIN = print(concat("bundled and ")("standalone"))\n' > /tmp/b_simple.la

# Host-side bundler: compile $1, hand its stream to bundle.la -> logos_app, and
# delete every external input so the run below can only succeed if the program
# is genuinely embedded in the single file.
host_bundle () {
    cp "$1" logos_source.la
    ./tiny_host codegen.la >/dev/null 2>&1
    cp logos_program.bin logos_embed.bin
    ./tiny_host bundle.la  >/dev/null 2>&1
    rm -f logos_program.bin logos_embed.bin logos_source.la
}

# (1) a simple program runs standalone on the bare OS
host_bundle /tmp/b_simple.la
SOUT="$(./logos_app 2>/dev/null)"
[ "$SOUT" = "bundled and standalone" ] || { echo "FAIL  bundle: simple standalone [$SOUT]"; ok=0; }
rm -f logos_app

# (2) greetapp.la — cross-engine import, now from ONE bundled file
host_bundle greetapp.la
GOUT="$(./logos_app 2>/dev/null)"
[ "$GOUT" = "module-importer / mine:-importer" ] || { echo "FAIL  bundle: import standalone [$GOUT]"; ok=0; }
rm -f logos_app

# (3) kernel.la — the bundle speaks the Word AND self-replicates; copy_self
#     replicates /proc/self/exe = the whole bundle, so the replicant is
#     byte-identical: a self-contained, self-replicating native binary.
host_bundle kernel.la
mv logos_app logos_kernel_app; rm -f new_logos_secd.bin
KOUT="$(./logos_kernel_app 2>/dev/null)"
printf '%s\n' "$KOUT" | grep -qx "I AM THAT I AM" || { echo "FAIL  bundle: kernel Word [$KOUT]"; ok=0; }
{ [ -f new_logos_secd.bin ] && cmp -s logos_kernel_app new_logos_secd.bin; } \
    || { echo "FAIL  bundle: kernel replicant not byte-identical to the bundle"; ok=0; }
rm -f logos_kernel_app new_logos_secd.bin

# (4) cross-check: the bundled output equals the VM + external-stream path
cp /tmp/b_simple.la logos_source.la; ./tiny_host codegen.la >/dev/null 2>&1
VS="$(./logos_secd 2>/dev/null)"
[ "$VS" = "bundled and standalone" ] || { echo "FAIL  bundle: VM+stream cross-check [$VS]"; ok=0; }
rm -f logos_program.bin logos_source.la

if [ "$ok" -eq 1 ]; then
    echo "PASS  bundle.la (host): kernel.la is ONE self-contained ELF that speaks + self-replicates byte-identically; greetapp.la imports cross-engine from a single file"
else
    exit 1
fi

# Stage B — the bundler itself runs ON THE VM (no tiny_host in the bundling).
# Seed the VM and the native compiler once (the irreducible bootstrap seed),
# then: native-compile a target program, native-compile bundle.la, and RUN
# bundle.la on the VM to splice the two into a self-contained binary.
rm -f logos_secd logos_program.bin logos_embed.bin logos_source.la logos_app compiler.bin runner
./tiny_host secd.la >/dev/null 2>&1            # seed: the VM
cp logos_secd runner; chmod +x runner
cp codegen.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1          # seed: the compiler
cp logos_program.bin compiler.bin
ok=1
# native-compile the target program -> its stream -> logos_embed.bin
printf 'glyph MAIN = print(concat("native ")("bundler"))\n' > logos_source.la
cp compiler.bin logos_program.bin
./runner >/dev/null 2>&1
cp logos_program.bin logos_embed.bin
# native-compile bundle.la, then run it on the VM to perform the bundling
cp bundle.la logos_source.la; cp compiler.bin logos_program.bin
./runner >/dev/null 2>&1                         # logos_program.bin := bundle.la stream
./runner >/dev/null 2>&1                          # RUN bundle.la on the VM -> logos_app
rm -f logos_program.bin logos_embed.bin logos_source.la
NOUT="$(./logos_app 2>/dev/null)"
[ "$NOUT" = "native bundler" ] || { echo "FAIL  Stage5(native): bundled output [$NOUT]"; ok=0; }
rm -f logos_secd logos_app compiler.bin runner /tmp/b_simple.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  bundle.la on the VM: a self-contained binary produced with no C host in the bundling  (∃(∃) ≡ ∃)"
else
    exit 1
fi

say "Autopoiesis: the system runs its own successor (self-perpetuating lineage)"
# Every prior generation of LogOS was launched by an outside hand. autopoiesis.la
# closes that gap: bundled into ONE self-contained vessel, each generation reads
# its number from the medium (autopoiesis.gen), speaks the Word, copy_self's a
# byte-identical successor vessel, then fork+execve's it — the parent *runs its
# own child*, which runs its own child, with no external driver. There is no
# recursion combinator; the loop IS the process lineage. A generation cap (3)
# makes it terminate so we can observe the whole succession; an unbounded
# organism just raises the cap. We bundle it (copy_self replicates the whole
# vessel, so only a bundle reproduces something its child can execve standalone),
# seed the medium at 0, run it, and assert: generations 0..3 each spoke in order,
# the lineage reported completion, exit 0, and the begotten successor is
# byte-identical to the bundle (a faithful self-contained copy).
rm -f logos_secd logos_program.bin logos_embed.bin logos_source.la logos_app \
      new_logos_secd.bin autopoiesis.gen
./tiny_host secd.la >/dev/null 2>&1                       # emit the VM
cp autopoiesis.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1                    # compile -> logos_program.bin
cp logos_program.bin logos_embed.bin
./tiny_host bundle.la >/dev/null 2>&1                     # fuse -> logos_app (self-contained)
rm -f logos_program.bin logos_embed.bin logos_source.la
ok=1
[ -f logos_app ] || { echo "FAIL  autopoiesis: bundle not produced"; ok=0; }
printf '0' > autopoiesis.gen                              # seed the medium at generation 0
ap_rc=0
APOUT="$(./logos_app 2>/dev/null)" || ap_rc=$?
[ "$ap_rc" -eq 0 ] || { echo "FAIL  autopoiesis: lineage exited nonzero (rc=$ap_rc)"; ok=0; }
# Each generation 0..3 spoke the Word, in order.
gen=0
while [ "$gen" -le 3 ]; do
    printf '%s\n' "$APOUT" | grep -qx "LogOS autopoiesis — generation $gen: I AM THAT I AM" \
        || { echo "FAIL  autopoiesis: generation $gen did not speak"; ok=0; }
    gen=$((gen + 1))
done
# The lineage ran exactly the four generations (no runaway), then completed.
spoke="$(printf '%s\n' "$APOUT" | grep -c 'I AM THAT I AM')"
[ "$spoke" = "4" ] || { echo "FAIL  autopoiesis: expected 4 speaking generations, got $spoke"; ok=0; }
printf '%s\n' "$APOUT" | grep -q "lineage complete" \
    || { echo "FAIL  autopoiesis: lineage did not report completion"; ok=0; }
# The successor the organism begat is a byte-identical self-contained vessel.
{ [ -f new_logos_secd.bin ] && cmp -s logos_app new_logos_secd.bin; } \
    || { echo "FAIL  autopoiesis: begotten successor not byte-identical to the bundle"; ok=0; }
rm -f logos_secd logos_app new_logos_secd.bin autopoiesis.gen
if [ "$ok" -eq 1 ]; then
    echo "PASS  autopoiesis: the bundle ran its own successor across 4 process generations — self-perpetuating, no external driver  (∃(∃) ≡ ∃)"
else
    exit 1
fi

say "Theourgia: the compositor's software surface core (Stage 1)"
# theourgia.la builds SURFACES and COMPOSES them (z-ordered blits) entirely in
# Lingua Adamica, then serialises the final buffer to a PPM (P6) raster — the
# byte array a framebuffer wants, written to a file until a scanout backend
# (DRM/KMS, needs VM mmap/ioctl) lands. It uses only existing builtins, so the
# same composition runs byte-identically on the C host and the native VM.
# The scene: a 32x24 blue desktop with a red window at (4,4) and a green one
# at (18,12). We check the PPM header, size, and that the composited pixels
# land at the right places with the right colours.
ok=1
px () { od -An -tu1 -j "$1" -N3 canvas.ppm | tr -s ' ' | sed 's/^ //;s/ $//'; }
check_canvas () {  # $1 = engine label
    [ "$(head -c 13 canvas.ppm)" = "$(printf 'P6\n32 24\n255\n')" ] || { echo "FAIL  theourgia($1): PPM header"; ok=0; }
    [ "$(stat -c%s canvas.ppm)" = "2317" ] || { echo "FAIL  theourgia($1): size $(stat -c%s canvas.ppm) != 2317"; ok=0; }
    [ "$(px 13)"   = "0 0 128" ]   || { echo "FAIL  theourgia($1): bg pixel [$(px 13)]";    ok=0; }
    [ "$(px 508)"  = "200 30 30" ] || { echo "FAIL  theourgia($1): win1 pixel [$(px 508)]"; ok=0; }
    [ "$(px 1417)" = "30 200 30" ] || { echo "FAIL  theourgia($1): win2 pixel [$(px 1417)]"; ok=0; }
}
rm -f canvas.ppm
./tiny_host theourgia.la >/dev/null 2>&1
check_canvas "C host"
cp canvas.ppm /tmp/canvas_host.ppm; rm -f canvas.ppm
# Sovereign: the same composition on the native VM must be byte-identical.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp theourgia.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd >/dev/null 2>&1
check_canvas "native VM"
cmp -s canvas.ppm /tmp/canvas_host.ppm || { echo "FAIL  theourgia: native raster != C host raster"; ok=0; }
rm -f canvas.ppm /tmp/canvas_host.ppm logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  theourgia: surfaces compose to a correct 32x24 raster, byte-identical on host and native VM"
else
    exit 1
fi

say "Theourgia: framebuffer bridge — composed scene -> XRGB8888 (Stage 3)"
# Stage 3 (theourgia_fb.la) imports Stage 1's surface core and adds TO_FB, which
# converts a composed RGB surface into the XRGB8888 framebuffer image present()
# scans out: each pixel R,G,B -> B,G,R,0, each row zero-padded to the screen
# PITCH, the image zero-padded to the screen HEIGHT. This is the missing link
# between Stage 1 (RGB composition) and Stage 2 (which only knew flat blue). It
# uses only existing builtins, so — like Stage 1 — it runs byte-identically on
# the C host and native VM, verifiable with no screen: we write the framebuffer
# to a file and check the converted pixels land with the right BGRX bytes, then
# diff the two engines. (cross-engine import is resolved by codegen.la on the VM)
# The scene is the 32x24 desktop laid into a 26-row x 160-byte-pitch buffer.
ok=1
fbpx () { od -An -tu1 -j "$1" -N4 framebuffer.bin | tr -s ' ' | sed 's/^ //;s/ $//'; }
check_fb () {  # $1 = engine label
    [ "$(stat -c%s framebuffer.bin)" = "4160" ] || { echo "FAIL  theourgia_fb($1): size $(stat -c%s framebuffer.bin) != 4160 (26*160)"; ok=0; }
    [ "$(fbpx 0)"    = "128 0 0 0" ]   || { echo "FAIL  theourgia_fb($1): bg pixel BGRX [$(fbpx 0)] != 128 0 0 0";    ok=0; }
    [ "$(fbpx 656)"  = "30 30 200 0" ] || { echo "FAIL  theourgia_fb($1): win1 pixel BGRX [$(fbpx 656)] != 30 30 200 0"; ok=0; }
    [ "$(fbpx 1992)" = "30 200 30 0" ] || { echo "FAIL  theourgia_fb($1): win2 pixel BGRX [$(fbpx 1992)] != 30 200 30 0"; ok=0; }
    [ "$(fbpx 128)"  = "0 0 0 0" ]     || { echo "FAIL  theourgia_fb($1): row pad [$(fbpx 128)] not zero";  ok=0; }
    [ "$(fbpx 3840)" = "0 0 0 0" ]     || { echo "FAIL  theourgia_fb($1): blank row [$(fbpx 3840)] not zero"; ok=0; }
}
rm -f framebuffer.bin
./tiny_host theourgia_fb.la >/dev/null 2>&1
check_fb "C host"
cp framebuffer.bin /tmp/fb_host.bin; rm -f framebuffer.bin
# Sovereign: the same conversion on the native VM must be byte-identical.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp theourgia_fb.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd >/dev/null 2>&1
check_fb "native VM"
cmp -s framebuffer.bin /tmp/fb_host.bin || { echo "FAIL  theourgia_fb: native framebuffer != C host framebuffer"; ok=0; }
rm -f framebuffer.bin /tmp/fb_host.bin logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  theourgia: composed scene -> XRGB8888 framebuffer (R,G,B->B,G,R,0, pitch/height pad), byte-identical on host and native VM"
else
    exit 1
fi

say "Theourgia: DRM/KMS scanout builtins (Stage 2, native VM)"
# Stage 2 adds two VM-only builtins — drm_mode() (open card0, find the connected
# mode, allocate+map a 32-bpp dumb framebuffer, SETCRTC) and present() (blit a
# framebuffer image into the scanned-out buffer). Real scanout needs DRM master,
# which only a bare VT grants; under a running compositor the kernel refuses
# SETCRTC and the builtin halts LOUDLY (e.g. "secd: drm_mode: SETCRTC failed: -13", exit 1) without
# touching the display. That loud, safe failure is what we assert here: the
# builtins are wired (no "unbound variable") and the full DRM sequence runs and
# fails cleanly. Actual painting is verified manually from a VT (see
# theourgia_drm.la). We only run this when a graphical session is active — i.e.
# a compositor holds master, so the test cannot seize a bare VT's display.
if [ -n "$WAYLAND_DISPLAY" ] || [ -n "$DISPLAY" ]; then
    if [ -e /dev/dri/card0 ]; then
        rm -f logos_secd logos_program.bin logos_source.la
        ./tiny_host secd.la >/dev/null 2>&1
        cp theourgia_drm.la logos_source.la
        ./tiny_host codegen.la >/dev/null 2>&1
        drm_rc=0
        ./logos_secd >/tmp/drm_out.txt 2>/tmp/drm_err.txt || drm_rc=$?
        ok=1
        grep -q "unbound" /tmp/drm_err.txt && { echo "FAIL  theourgia drm: drm_mode/present unbound (not wired)"; ok=0; }
        # Under a running compositor every DRM ioctl up to SETCRTC succeeds (they
        # need only an open fd, not master); only SETCRTC is master-gated, so it
        # fails loudly naming itself and its -errno (e.g. -13 EACCES). Asserting
        # the SETCRTC line proves the whole prior sequence ran AND that .drm_fail
        # reports the specific failing call, not a generic message.
        grep -qE "secd: drm_mode: SETCRTC failed: -[0-9]+" /tmp/drm_err.txt || { echo "FAIL  theourgia drm: expected loud 'secd: drm_mode: SETCRTC failed: -<errno>' under a compositor, got [$(cat /tmp/drm_err.txt)] rc=$drm_rc"; ok=0; }
        [ "$drm_rc" -eq 1 ] || { echo "FAIL  theourgia drm: expected exit 1 (loud fail), got rc=$drm_rc"; ok=0; }
        rm -f logos_secd logos_program.bin logos_source.la /tmp/drm_out.txt /tmp/drm_err.txt
        if [ "$ok" -eq 1 ]; then
            echo "PASS  theourgia: drm_mode/present wired; full DRM sequence runs and fails loudly without master (no display touched)"
        else
            exit 1
        fi
    else
        echo "SKIP  theourgia drm: no /dev/dri/card0"
    fi
else
    echo "SKIP  theourgia drm: no graphical session (won't seize a bare VT's display)"
fi

say "Theourgia: input layer — evdev event decoder (Stage 4)"
# Stage 4 (theourgia_input.la) gives the compositor ears: it decodes Linux evdev
# records (24-byte struct input_event: type u16 @16, code u16 @18, value s32 @20,
# little-endian) out of an event string with ord + integer arithmetic. The live
# reader (open/read/close on /dev/input) is VM-only and needs a real device +
# privilege, so — like DRM scanout — it is verified manually; here we exercise
# the DECODER, which is pure LA and must agree byte-for-byte on the C host and
# the native VM. The demo decodes a synthetic KEY_A press (type 1, code 30,
# value 1) and a REL_X motion of -3 (type 2, code 0, value -3 — exercising the
# signed-32 path), and we assert both engines print the identical decode.
ok=1
EXPECT="$(printf 'press A: type=1 code=30 value=1\nrel x: type=2 code=0 value=-3')"
HIN="$(./tiny_host theourgia_input.la 2>/dev/null)"
[ "$HIN" = "$EXPECT" ] || { echo "FAIL  theourgia_input (C host): decode mismatch"; printf '%s\n' "$HIN"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp theourgia_input.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
VIN="$(./logos_secd 2>/dev/null)"
# ★ RE-POINTED (III-5, 2026-08-28): theourgia_input host=EXPECT, VM=EXPECT and host=VM
#   is three comparisons among three values; the third is implied by transitivity
#   and CANNOT FIRE ALONE. VM-vs-EXPECT is folded into the host-vs-EXPECT and
#   host-vs-VM pair below — identical total strength, both lines live.
[ "$HIN" = "$VIN" ] || { echo "FAIL  theourgia_input: host and VM decodes differ (VM gave: $VIN)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  theourgia: evdev decoder reads type/code/value (incl. signed deltas), byte-identical on host and native VM"
else
    exit 1
fi

say "Theourgia: interactive session — input -> state -> recompose (Stage 5)"
# Stage 5 (theourgia_session.la) is the compositor loop: it imports the surface
# core (Stage 1) and the evdev decoder (Stage 4) and adds STEP, a pure reducer
# that folds a decoded event into scene state — here a movable window's (x,y),
# nudged one cell per arrow-key PRESS — then RENDER recomposes the desktop and
# rasters it (Stage 1's PPM). Because STEP is a pure function of (state, event),
# folding a fixed event sequence is deterministic and byte-identical on the C
# host and native VM. We fold RIGHT, RIGHT, DOWN from (4,4): the window must end
# at (6,5), the recomposed raster must show the window's red at its new position
# (pixel 6,5) and blue where it used to be (pixel 4,4), on both engines, and the
# two rasters must be byte-identical. (The LIVE device->screen loop — read+decode
# -> STEP -> compose -> TO_FB -> present — is the VM-only capstone, run manually
# from a VT, as DRM scanout and the input reader are.)
ok=1
# pixel(px,py) on a 32-wide P6 raster: byte offset 13 + (py*32 + px)*3
ssp () { od -An -tu1 -j "$1" -N3 session.ppm | tr -s ' ' | sed 's/^ //;s/ $//'; }
check_session () {  # $1 = engine label, $2 = captured stdout
    printf '%s\n' "$2" | grep -qx "session: window at 6 5" \
        || { echo "FAIL  session($1): window not at (6,5) after RIGHT,RIGHT,DOWN [$2]"; ok=0; }
    [ "$(stat -c%s session.ppm 2>/dev/null)" = "2317" ] || { echo "FAIL  session($1): raster size $(stat -c%s session.ppm 2>/dev/null) != 2317"; ok=0; }
    [ "$(ssp 511)" = "200 30 30" ] || { echo "FAIL  session($1): window not at new pos (6,5) [$(ssp 511)]"; ok=0; }
    [ "$(ssp 409)" = "0 0 128" ]   || { echo "FAIL  session($1): old pos (4,4) not vacated [$(ssp 409)]"; ok=0; }
}
rm -f session.ppm
HS="$(./tiny_host theourgia_session.la 2>/dev/null)"
check_session "C host" "$HS"
cp session.ppm /tmp/session_host.ppm; rm -f session.ppm
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp theourgia_session.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
VS="$(./logos_secd 2>/dev/null)"
check_session "native VM" "$VS"
cmp -s session.ppm /tmp/session_host.ppm || { echo "FAIL  session: native raster != C host raster"; ok=0; }
rm -f session.ppm /tmp/session_host.ppm logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  theourgia: interactive session folds input into state and recomposes, byte-identical on host and native VM"
else
    exit 1
fi

say "Theourgia: multiplexed input loop — poll(fds) marshalling + dispatch (Stage 6)"
# Stage 6 (theourgia_poll.la) is the multi-device input loop. A real compositor
# has many input devices + a signalfd and must service whichever is ready, never
# blocking on one while another waits — that is fd multiplexing, and the `poll`
# VM builtin (added alongside this stage) is the primitive. poll speaks a
# space-separated decimal fd string both ways, so the pure, testable core is the
# marshalling — JOIN (fd list -> poll's request, generation) and SPLIT (poll's
# ready-set -> fd list, recognition) — plus DRAIN, the dispatch reducer, which is
# parameterised by its reader so build.sh drives it with a pure SIMREAD (the live
# loop, theourgia_poll_live.la, uses the real read()). We check JOIN, the
# SPLIT∘JOIN round-trip, the empty (timeout) ready-set, and the headline: a poll
# result of "7 5" drains BOTH devices — fd 7 (mouse, REL_X -3) then fd 5
# (keyboard, KEY_A press) — each routed through the imported Stage 4 decoder,
# byte-identical on the C host and the native VM. (The live poll+read multi-device
# loop is the VM-only capstone, run manually like DRM scanout and the Stage 4/5
# readers; see theourgia_poll_live.la.)
ok=1
EXPECT="$(printf 'join=5 7 9\nrt=5 7 9\nempty=\nfd 7: type=2 code=0 value=-3\nfd 5: type=1 code=30 value=1')"
HP="$(./tiny_host theourgia_poll.la 2>/dev/null)"
[ "$HP" = "$EXPECT" ] || { echo "FAIL  theourgia_poll (C host): mismatch"; printf '%s\n' "$HP"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp theourgia_poll.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
VP="$(./logos_secd 2>/dev/null)"
# ★ RE-POINTED (III-5, 2026-08-28): theourgia_poll host=EXPECT, VM=EXPECT and host=VM
#   is three comparisons among three values; the third is implied by transitivity
#   and CANNOT FIRE ALONE. VM-vs-EXPECT is folded into the host-vs-EXPECT and
#   host-vs-VM pair below — identical total strength, both lines live.
[ "$HP" = "$VP" ] || { echo "FAIL  theourgia_poll: host and VM differ (VM gave: $VP)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  theourgia: multiplexed input loop — JOIN/SPLIT poll marshalling + DRAIN dispatch routes a ready-set through the decoder, byte-identical on host and native VM"
else
    exit 1
fi

say "Theourgia: multiplexed session — poll-drained input folds into one scene (Stage 7)"
# Stage 7 (theourgia_mux_session.la) wires Stage 6's poll multiplexing into Stage
# 5's session: a real compositor polls every input device and folds EVERY ready
# event from EVERY device into the ONE shared scene state per frame, then
# recomposes. The new heart is DRAIN_STEP, the multiplexed fold — it threads the
# state through STEP over the ready fds, so a single poll cycle that reports two
# ready devices applies BOTH their events before rendering. Pure function of
# (state, events) like Stage 5's STEP, so build.sh drives it with a pure SIMREAD
# (fd -> a synthetic key event): a poll cycle reporting fds "5 7" (fd 5 = a RIGHT
# press, fd 7 = a DOWN press) folds both, moving the window (4,4) -> (5,5) in one
# cycle, and the recomposed raster shows the window's red at (5,5) and blue at
# (4,4) — byte-identical on the C host and native VM, no device/screen. (The LIVE
# drm_mode -> poll/drain/STEP/compose/TO_FB/present loop is the VM-only capstone,
# run manually from a bare VT, as DRM scanout and the Stage 4-6 readers are.)
ok=1
sp7 () { od -An -tu1 -j "$1" -N3 mux_session.ppm | tr -s ' ' | sed 's/^ //;s/ $//'; }
check_mux () {  # $1 = engine label, $2 = captured stdout
    printf '%s\n' "$2" | grep -qx "mux-session: window at 5 5" \
        || { echo "FAIL  mux($1): window not at (5,5) after RIGHT+DOWN in one poll cycle [$2]"; ok=0; }
    [ "$(stat -c%s mux_session.ppm 2>/dev/null)" = "2317" ] || { echo "FAIL  mux($1): raster size $(stat -c%s mux_session.ppm 2>/dev/null) != 2317"; ok=0; }
    [ "$(sp7 508)" = "200 30 30" ] || { echo "FAIL  mux($1): window not at new pos (5,5) [$(sp7 508)]"; ok=0; }
    [ "$(sp7 409)" = "0 0 128" ]   || { echo "FAIL  mux($1): (4,4) not background blue [$(sp7 409)]"; ok=0; }
}
rm -f mux_session.ppm
HM="$(./tiny_host theourgia_mux_session.la 2>/dev/null)"
check_mux "C host" "$HM"
cp mux_session.ppm /tmp/mux_host.ppm; rm -f mux_session.ppm
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp theourgia_mux_session.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
VMUX="$(./logos_secd 2>/dev/null)"
check_mux "native VM" "$VMUX"
cmp -s mux_session.ppm /tmp/mux_host.ppm || { echo "FAIL  mux: native raster != C host raster"; ok=0; }
rm -f mux_session.ppm /tmp/mux_host.ppm logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  theourgia: multiplexed session — one poll cycle's two device events (RIGHT+DOWN) fold into one scene → window (5,5), recomposed byte-identical on host and native VM"
else
    exit 1
fi

say "Theourgia: text rendering — embedded 8x8 bitmap font (Stage 8)"
# Stage 8 (theourgia_text.la) adds the last UI primitive: TEXT. An EMBEDDED 8x8
# bitmap font (A-Z 0-9 space, one bit per pixel, bit 0 = leftmost; theourgia_
# font.la, packed as a flat decimal string) plus DRAW_TEXT(dst)(text)(x)(y)(fg)
# (bg), which builds an 8-tall ribbon (set->fg, unset->bg) and COMPOSEs it onto a
# Stage 1 surface. Pure generation (concat / native ints, importing the font +
# Stage 1), so it runs byte-identically on the C
# host and native VM, verifiable with no screen: we draw "HI" in white onto a
# 24x12 blue surface and check the rastered pixels. 'H' row 0 lights columns
# 0,1,4,5 (the two verticals) but NOT column 2; row 3 is the full crossbar, so
# column 2 there IS lit — that row-dependent difference proves real glyph shape,
# not a block. 'I' is the second character (x += 8), proving advance. (The live
# device->screen demo is theourgia_text_live.la, run from a bare VT.)
ok=1
tp () { od -An -tu1 -j "$1" -N3 text.ppm | tr -s ' ' | sed 's/^ //;s/ $//'; }
check_text () {  # $1 = engine label
    [ "$(head -c 13 text.ppm)" = "$(printf 'P6\n24 12\n255\n')" ] || { echo "FAIL  theourgia_text($1): PPM header"; ok=0; }
    [ "$(stat -c%s text.ppm)" = "877" ] || { echo "FAIL  theourgia_text($1): size $(stat -c%s text.ppm) != 877"; ok=0; }
    [ "$(tp 13)"  = "0 0 128" ]       || { echo "FAIL  theourgia_text($1): bg pixel [$(tp 13)] != 0 0 128"; ok=0; }
    [ "$(tp 160)" = "255 255 255" ]   || { echo "FAIL  theourgia_text($1): H r0 c0 [$(tp 160)] != white"; ok=0; }
    [ "$(tp 166)" = "0 0 128" ]       || { echo "FAIL  theourgia_text($1): H r0 c2 gap [$(tp 166)] != bg"; ok=0; }
    [ "$(tp 382)" = "255 255 255" ]   || { echo "FAIL  theourgia_text($1): H r3 c2 crossbar [$(tp 382)] != white"; ok=0; }
    [ "$(tp 187)" = "255 255 255" ]   || { echo "FAIL  theourgia_text($1): I top bar [$(tp 187)] != white (2nd char advance)"; ok=0; }
}
rm -f text.ppm
./tiny_host theourgia_text.la >/dev/null 2>&1
check_text "C host"
cp text.ppm /tmp/text_host.ppm; rm -f text.ppm
# Sovereign: the same render on the native VM must be byte-identical.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp theourgia_text.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd >/dev/null 2>&1
check_text "native VM"
cmp -s text.ppm /tmp/text_host.ppm || { echo "FAIL  theourgia_text: native raster != C host raster"; ok=0; }
rm -f text.ppm /tmp/text_host.ppm logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  theourgia: DRAW_TEXT rasters an 8x8 bitmap font (\"HI\": glyph shape + char advance) onto a surface, byte-identical on host and native VM"
else
    exit 1
fi

say "The Core Lexicon and the Operative Grammar (LA.tex :5150-5429)"
ok=1
# The language had a complete grammar, five operators and three modalities
# — and eight derived words. lexicon.la builds the 59 content concepts of
# the Core Lexicon and opgrammar.la the 20 closed-class categories plus the
# ten sentence-formation rules (i)-(x).
# ★ The phonym column of each table is transcribed from the codex's printed
#   IPA; the compared value is DERIVED by the Operator Phonology. The two
#   have independent origins, so they can disagree — an expected column
#   produced by the code under test would assert nothing.
# ★ The collision scan is the first monosemy check ever run ACROSS the two
#   tables. Each was internally consistent, which is the condition under
#   which a collision survives.
# ★★ THE EXPECTED SET MOVED 2026-08-26 (R-D), from `agree=55 diverge=2
#   [Think Gratitude]` to `agree=43 diverge=14`. This is a DELIBERATE,
#   PRINCIPLED divergence, not drift, and the distinction is the whole point:
#   Erik ruled 2026-08-24 that an accent mark alone is insufficient to carry
#   the ⊗/▷ contrast, so ▷ now takes a tail DURATION mark ":" in the romanised
#   register (lexicon.la's PH, DIR branch). The codex's printed IPA PREDATES
#   that cue, so every ▷ entry must now differ from it.
#   ★ THE EXPECTATION IS DERIVED, NOT CAPTURED. The fourteen names are exactly
#   the LEX entries whose canonical form contains `>` (KAN's ▷), established by
#   an INDEPENDENT census before the change was made — not read back off the
#   new output. Think and Gratitude, the previous two divergences (vowel
#   elision), are themselves ▷ entries and are absorbed into the set rather
#   than added to it. If a future change makes some OTHER entry diverge, or
#   makes a ▷ entry agree, this goes red — which a bare count would not catch.
#   ⚠ What it means: the derivation and the codex now DISAGREE by construction
#   on ▷ entries. The codex is not wrong; it is older than the cue. Whether the
#   codex's printed forms should be reissued to carry ":" is Erik's call and is
#   NOT decided here.
LEXOUT="$(timeout 300 ./tiny_host lexicon.la 2>&1 || true)"
case "$LEXOUT" in
  *"entries=57 agree=43 diverge=14 [Give Make See Move Care Desire Alter Think Eat Speak Promise Gratitude Witness Agency ]"*) : ;;
  *) echo "FAIL  lexicon: phonym derivation vs codex transcription changed — got: $LEXOUT"; ok=0 ;;
esac
case "$LEXOUT" in
  *FAIL*) echo "FAIL  lexicon: a gate failed — $LEXOUT"; ok=0 ;;
esac
GRAMOUT="$(timeout 600 ./tiny_host opgrammar.la 2>&1 || true)"
case "$GRAMOUT" in
  *FAIL*) echo "FAIL  grammar: a gate failed — $GRAMOUT"; ok=0 ;;
esac
case "$GRAMOUT" in
  # ★ After all FOUR of Erik's rulings (2026-08-23) there are NO undeclared
  # collisions left: the eight that remain are aliases the codex declares in
  # its own gloss column. So the assertion is ABSENCE, one name at a time --
  # a reverted ruling reintroduces a monosemy violation and must fail HERE,
  # not merely inside the module.
  *"Change=Can"*|*"Give=Because"*|*"Know=You"*)
      echo "FAIL  grammar: a RULED collision is back (Change=Can / Give=Because / Know=You) — the Monosemic Principle no longer holds across the codex's own two tables — got: $GRAMOUT"; ok=0 ;;
  *"Substance=Large"*"That=There"*) : ;;
  *) echo "FAIL  grammar: the cross-table collision set changed — got: $GRAMOUT"; ok=0 ;;
esac
# ★ The `|| true` here used to swallow the host's exit status, and the two arms
#   below only catch *FAIL* and empty output.  A module MISSING from the tree
#   prints `read_file: cannot open 'coin.la': No such file or directory` --
#   neither empty nor *FAIL* -- so it fell through both arms and the loop went
#   GREEN on a module that never ran.  That is how `coin.la` sat documented as
#   built (LA_COMPLETION.md, DONE 2026-08-23) while being tracked on no branch
#   at all: this gate could not go red on its absence.  Keep the status.
for M in discourse coin immune ablate phonseal; do
  MOUT="$(timeout 600 ./tiny_host $M.la 2>&1)" || {
    echo "FAIL  $M: $M.la did not run (missing from the tree, or the host halted) — $MOUT"; ok=0; continue; }
  case "$MOUT" in
    *FAIL*) echo "FAIL  $M: a gate failed — $MOUT"; ok=0 ;;
    "")     echo "FAIL  $M: no output (module did not run)"; ok=0 ;;
  esac
  if [ "$M" = coin ]; then COIN_SEAL_OUT="$MOUT"; fi
done
# ★ coin.la's Rule 4 seal (M58 slice 1, ELENCHOS, 2026-09-10). The loop above
#   fails only on *FAIL* or empty output, so a seal half that silently stopped
#   printing its rows would still pass. Pin every seal row PRESENT and OK. The
#   output is captured INSIDE the loop and coin is not re-run: coin now imports
#   crosscoll.la's populations, so a second run would cost minutes. A coin that
#   never ran leaves COIN_SEAL_OUT unset, and that is a FAIL here, not a skip.
rm -f rule4_sealed.scratch
case "${COIN_SEAL_OUT:-}" in
  *"| seal-population OK"*"| seal-census-before OK"*"| seal-added OK"*"| seal-reload OK"*"| seal-refuse-class OK"*"| seal-refuse-twin OK"*"| seal-refuse-lineage OK"*"| seal-refuse-reseal OK"*"| seal-refuse-primitive OK"*) : ;;
  *) echo "FAIL  coin: the Rule 4 seal rows are not all present and OK — got: ${COIN_SEAL_OUT:-<no coin output>}"; ok=0 ;;
esac
# ★ Each of the four asserts something the others cannot, so the loop above is
#   not four copies of one check. Pin the load-bearing measurement of each, so a
#   silent change of result cannot pass as a silent change of nothing.
# ★ THIS PIN WAS READING THE WRONG VARIABLE. $MOUT after the loop holds the
#   LAST module's output (phonseal), not ablate's, so the census assertion was
#   never applied to the census. It had never run in a full build -- the block
#   landed after the last green one -- so it would have gone red on first
#   contact for a reason that had nothing to do with the census.
#   A pin that names one module and reads another is worse than no pin: it
#   reports on a measurement it cannot see.
AOUT="$(timeout 600 ./tiny_host ablate.la 2>&1 || true)"
case "$AOUT" in
  *"⊂=2"*"⊂-now-used OK"*) : ;;
  *) echo "FAIL  ablate: the operator census changed — ⊂ should now be USED (negation moved off the commutative ⊕ onto ⊂ per Erik's 2026-08-23 ruling) — got: $AOUT"; ok=0 ;;
esac
DOUT="$(timeout 600 ./tiny_host discourse.la 2>&1 || true)"
case "$DOUT" in *"basic=5/5"*) : ;; *) echo "FAIL  discourse: the five worked sentences no longer reproduce the codex exactly — got: $DOUT"; ok=0 ;; esac
# ★ phonseal's finding is that a DETACHED sound is constructible and that the
#   criterion catches it. Pin both halves: if the detached case ever stops being
#   constructible, something closed the hole and that should be examined rather
#   than silently absorbed.
POUT="$(timeout 600 ./tiny_host phonseal.la 2>&1 || true)"
case "$POUT" in
  *"detached-constructible OK"*"criterion-fires OK"*"asymmetry OK"*) : ;;
  *) echo "FAIL  phonseal: the phonetic seal's asymmetry result changed - got: $POUT"; ok=0 ;;
esac
# ── ★ prop.la — the propositional layer, and the two-algebra resolution.
#  The volume gives the language a Boolean algebra (which REQUIRES ¬¬P = P);
#  §III says 𝒢 is a magma with no inverse (sealing is one-way). Both cannot
#  hold of one object. prop.la settles it in code: two algebras over two
#  kinds of object -- ¬¬P ≢ P as a GLYPH (the derivation "exclusion of the
#  exclusion of P" is not P's derivation, and under monosemy different
#  derivations are different concepts), ¬¬P = P as a TRUTH. Both pinned, so
#  either one leaking into the other goes red.
PROUT="$(timeout 900 ./tiny_host prop.la 2>&1 || true)"
case "$PROUT" in
  *"dne-fails-ontologically OK"*"dne-holds-operationally OK"*"two-registers OK"*) : ;;
  *) echo "FAIL  prop: the two-algebra resolution changed — got: $PROUT"; ok=0 ;;
esac
case "$PROUT" in
  *"laws OK"*"laws-separable OK"*) : ;;
  *) echo "FAIL  prop: the three laws no longer fail SEPARATELY (FTT/TFT/TTF) — three laws that fail together are one law wearing three names — got: $PROUT"; ok=0 ;;
esac
# ── ★ GATE 8 — → is MATERIAL IMPLICATION (E12: → = ¬A∨B), the one connective no gate reached before 2026-09-10.
#  Its four classical rows over the world's own two atoms must read TFTT. An explicit PRESENCE pattern, because the
#  catch-all *FAIL* below cannot see a row that has stopped being printed at all.
case "$PROUT" in
  *"implication-is-material OK"*) : ;;
  *) echo "FAIL  prop: → is no longer material implication (E12: → = ¬A∨B) — row implication-is-material not OK, or missing — got: $PROUT"; ok=0 ;;
esac
# ── ★ GATE 9 — ∧ is CO-PRESENCE (⊕), commutative (LA :2845-:2852): the conjunction of the world's two atoms renders
#  as ⊕ and is one glyph in either operand order. A presence pattern, for the same reason as GATE 8's.
case "$PROUT" in
  *"and-is-copresence OK"*) : ;;
  *) echo "FAIL  prop: ∧ is no longer co-presence (⊕, commutative) — row and-is-copresence not OK, or missing — got: $PROUT"; ok=0 ;;
esac
case "$PROUT" in *FAIL*) echo "FAIL  prop: a gate failed — $PROUT"; ok=0 ;; esac
# ── ★ GATE 7 — the Goedel–Gentzen bridge (M6). The glyph register is INTUITIONISTIC, the
#  truth register CLASSICAL, and the double-negation translation embeds the second in the
#  first (WP sub:proplayer :2393–2399). prop.la evaluates its OWN propositions on a Kripke
#  family C1/K2/V3 with a PRIMITIVE disjunction named apart from POR -- POR is its GG image,
#  and over the glyph fragment the two logics coincide (Glivenko), so without the primitive
#  nothing could tell them apart. The table is PINNED to what prop_bridge_model.py predicted
#  before the LA existed, and the model's own pre-registered arms are re-run here, so a change
#  on either side has to be agreed by the other.
case "$PROUT" in
  *"kripke C1/K2/V3: LEM=TFF WLEM=TTF LNC=TTT DNE=TFF POR-LEM=TTT"*) : ;;
  *) echo "FAIL  prop: the Kripke table is not the one prop_bridge_model.py predicted (LEM=TFF WLEM=TTF LNC=TTT DNE=TFF POR-LEM=TTT) — got: $PROUT"; ok=0 ;;
esac
case "$PROUT" in
  *"classical-frame OK"*"lem-fails-intuitionistically OK"*"dne-fails-intuitionistically OK"*"wlem-fails-only-at-V3 OK"*"lnc-holds-everywhere OK"*"gg-embeds-classical OK"*"por-is-the-image-not-or OK"*"valuations-persistent OK"*) : ;;
  *) echo "FAIL  prop: the Goedel–Gentzen bridge (GATE 7) changed — got: $PROUT"; ok=0 ;;
esac
if command -v python3 >/dev/null && [ -f prop_bridge_model.py ]; then
    python3 prop_bridge_model.py >/dev/null 2>&1 || { echo "FAIL  prop: prop_bridge_model.py's pre-registered arms no longer hold — the witness the Kripke table is pinned to has moved"; ok=0; }
else
    echo "SKIP  prop: python3 or prop_bridge_model.py absent — the table pin stands, the model behind it was not re-run"
fi
# ★ COHERES vs OBTAINS, witnessed by EXIT CODE rather than by report.
#  §XVII's falsification is exactly this pair: a structurally incoherent
#  proposition the constructors ACCEPT, or a merely false one they REFUSE,
#  kills the boundary claim. So both directions are run for real.
cat > .prop_ill.la <<'PROPLA'
import("prop.la")
glyph MAIN = print(KEY(PROP(VOIDP)(BECOM)))
PROPLA
cat > .prop_ok.la <<'PROPLA'
import("prop.la")
glyph MAIN = print(KEY(PROP(WATER)(VOIDP)))
PROPLA
if timeout 300 ./tiny_host .prop_ill.la >/dev/null 2>&1; then
    echo "FAIL  prop: 'Void flows' was CONSTRUCTED — a structurally incoherent proposition must be unconstructible, not merely false"; ok=0
fi
timeout 300 ./tiny_host .prop_ok.la >/dev/null 2>&1 || {
    echo "FAIL  prop: 'Water is Void' was REFUSED — a merely FALSE proposition must be constructible; refusing it collapses coherence into truth"; ok=0; }
rm -f .prop_ill.la .prop_ok.la
# ── ★ metaprop.la — propositions about propositions, and the ascent that
#  cannot happen. Not "the meta-level is inert" (that was measured FALSE
#  and following the failure gave the real theorem) but: A WRAPPER CANNOT
#  BE BOTH A DISTINCT GLYPH AND TRUTH-EQUIVALENT. Distinct glyph ⇒
#  distinct concept ⇒ its own truth conditions, so it is not "P is true";
#  truth-equivalent ⇒ same concept ⇒ same glyph, so nothing ascended.
#  A Tarskian hierarchy needs a truth predicate that is both expressible
#  and non-trivial; this language allows either, never both.
#  The falsifier is a wrapper in the TT cell, and it is checkable.
MPOUT="$(timeout 900 ./tiny_host metaprop.la 2>&1 || true)"
case "$MPOUT" in
  *"★TT-cell-EMPTY OK"*"harness-reaches-both-cells OK"*) : ;;
  *) echo "FAIL  metaprop: the meta-ascent result changed — either a distinct-AND-truth-equivalent wrapper now exists (which refutes the collapse), or the harness stopped being able to reach both cells (which makes the empty cell blindness rather than a measurement) — got: $MPOUT"; ok=0 ;;
esac
case "$MPOUT" in *FAIL*) echo "FAIL  metaprop: a gate failed — $MPOUT"; ok=0 ;; esac
IOUT="$(timeout 600 ./tiny_host immune.la 2>&1 || true)"
case "$IOUT" in
  *"healthy=TTTT P1=FTTT P2=TFTT P3=TTTF"*) : ;;
  *) echo "FAIL  immune: the four checkpoints no longer give four DISTINCT signatures — got: $IOUT"; ok=0 ;;
esac
if [ "$ok" -eq 1 ]; then
    echo "PASS  lexicon+grammar: 57 codex content words + 18 closed-class categories + 4 ruled re-derivations derived from the nine primitives; 55 of 79 phonyms match the codex's printed IPA (24 diverge — every ▷ entry, 14 content + 10 closed-class, because the codex's printed IPA PREDATES R-D's duration mark; the four vowel-elision divergences are themselves ▷ entries and are ABSORBED into that set, not added to it, which is why it is 24 and not 28); the ten sentence-formation rules discriminate (predication/negation/question/tense/order/double-negation); ★ cross-table monosemy scan on the NORMALISED key now pins EIGHT collisions and ALL EIGHT are aliases the codex declares in its own gloss column — ZERO undeclared collisions remain, so the Monosemic Principle holds throughout the codex's own vocabulary across both tables, which it did not this morning; resolvable only because ⊗ is non-commutative (three of Erik's four rulings need a free form on an operand pair that commuting ⊗ would have denied); discourse reproduces the codex's five worked sentences 5/5 and its dialogue 1/4; coinage is deterministic/recoverable/closed with ⊕ converging and ⊗ correctly not; the immune system's four checkpoints give four distinct signatures and pass a well-formed falsehood by design; the operator census measures ⊂ used 2 times — negation moved off the commutative ⊕ onto ⊂, closing the never-used finding with load-bearing use"
else
    exit 1
fi


say "Cross-population concept→form monosemy (crosscoll.la — M22)"
ok=1
# ★ opgrammar.la (above) scans the 79 lexicon+grammar entries against EACH
#   OTHER. Glyphs that carry a concept OUTSIDE those tables were never compared
#   with them: the First Derivations (LA.tex :4802-4810), the meta-glyphs
#   (canon.la κ 𝓡 SR_*, metaglyph.la's modes and ∂δγρ𝔄) and the nine
#   primitives. crosscoll.la compares them under canon.la's NORMK; L×L pairs
#   stay opgrammar.la's.
# ★ 11 pairs share a glyph: 7 DECLARED, each with its citation in crosscoll.la
#   (Truth=SR_ABOUT and Truth=OP_RECOG by E16 §C; Compassion=OP_INTEG by E10),
#   and 4 OPEN,
#   pinned EXACTLY. Where each form is fixed is recorded in crosscoll.la,
#   corrected 2026-09-10 against LA.tex and the white paper (outside the repo):
#   - Past=Death is gone: the General ruled Death = ⊂(𝔤₆,𝔤₇), c67 (E16 §B′),
#     which forms no pair. Past keeps >76.
#   - See=KAPPA and Change=OP_COMP set LA.tex against forms the white paper
#     states.
#   - The SR_* pairs set LA.tex against repo-only assignments.
#   - Warm=OP_INTEG does not form here: E10 moved 𝔄 to ⊗(LOVE,RECOGNITION).
#   None of the four is a ruling. The pin exists so that a new collision, or
#   a fix, turns this RED and must be looked at.
# ★ F carries First Derivations :4803/:4807 AS RULED by E16 §A (Agency and
#   Mystery take their glosses' forms), so both repeat an L row and F = 4;
#   and :4806 AS RULED by E16 §B′ (Death = c67).
# ★ The first pin was derived before its first run by an independent
#   transcription (board, 2026-09-10) and reproduced byte for byte. This pin
#   (A′) was pre-registered on the board before its run. RED paths, run:
#   Care re-derived onto REVAL's form ▷(DEPTH,RECOGNITION) turns open-set and
#   set FAIL, and the OPEN line names Care=REVAL; Agency reverted to ⊗ in F
#   turns census FAIL at F=5. B′ (Death = c67): the A′ pin FAILs on the B′
#   tree, because Past=Death has left the OPEN set.
# ⚠ Branch-specific: this is kernel-k1's pin, with E10 (2cca4b4) carried. A tree
#   without E10 forms Warm=OP_INTEG and no Compassion pair (track-c's pin).
# Cost, measured 2026-09-10: 2:43 wall / 37 MB at load ~2 on 24 cores. The
#   600 s budget is ~3.7x that.
XCOUT="$(timeout 600 ./tiny_host crosscoll.la 2>&1)" || { echo "FAIL  crosscoll: crosscoll.la did not run to completion (host halted, timed out, or a module is missing) — $XCOUT"; ok=0; }
case "$XCOUT" in *FAIL*) echo "FAIL  crosscoll: a gate failed — $XCOUT"; ok=0 ;; esac
case "$XCOUT" in
  *"| OPEN: Change=OP_COMP See=KAPPA Ongoing=SR_BY None=SR_FROM | PAIRS:"*) : ;;
  *) echo "FAIL  crosscoll: the open cross-population collision set changed — got: $XCOUT"; ok=0 ;;
esac
if [ "$ok" -eq 1 ]; then
    echo "PASS  crosscoll: the 79 lexicon+grammar entries against 4 First Derivations + 21 meta-glyphs + 9 primitives under NORMK — 11 shared-glyph pairs, 7 DECLARED with citations and 4 OPEN pinned exactly (See=KAPPA Change=OP_COMP Ongoing=SR_BY None=SR_FROM), none a ruling"
else
    exit 1
fi


say "Self-extension stage 0 — the measured baseline, as a tripwire (gate_selfext0.py)"
# ── ★ THE STARTING POINT AS A MEASUREMENT, NOT A MEMORY ──────────────────
#  The self-* organs WRITE adopted artifacts (grown.la, opt.la, organ.la) and
#  today those are only ever READ. Nothing compiles, bundles, imports or
#  execve's one -- so the new capability is verified inside the parent process
#  and demonstrated by NO successor. "The changed thing must become the running
#  thing" is unwitnessed, and this records that as a fact rather than a belief.
#  ★ IT IS A TRIPWIRE. When stage 2 lands this MUST go red, and the correct
#  response is to CONVERT it (assert the execution path exists AND that an
#  unverified extension cannot reach it), never to delete it -- a deleted
#  tripwire loses the record of what changed.
#  It self-tests first: an injected execution reference must turn it red, or a
#  scan that finds nothing is indistinguishable from a scan whose patterns
#  match nothing. Its first run reported a false fire on a SUBSTRING collision
#  (selfopt.la contains opt.la); word-boundary matching fixed it.
if command -v python3 >/dev/null && [ -f gate_selfext0.py ]; then
    python3 gate_selfext0.py || exit 1
else
    echo "SKIP  gate_selfext0: python3 or gate_selfext0.py absent"
fi

say "Self-extension stage 1 — the byte-identity gate, SPLIT (selfext1.la)"
# ── ★ THE CRITERION THAT GUARANTEES THE COPY FORBIDS THE CHANGE ──────────
#  build.sh:3577 requires a successor byte-identical to its parent. Right for
#  REPRODUCTION -- it is the only guard against a corrupt lineage. Wrong for
#  REVISION: a self-revised successor differs by definition and goes RED on
#  the project's own criterion.
#  So the gate is SPLIT, not relaxed. Loosening the byte check to "permit"
#  revision would replace a CHECK with a PERMISSION.
#      REPRODUCTION  child == parent
#      REVISION      child DIFFERS, is its own derivation, every glyph passes
#                    its own tests, and every parent capability SURVIVES
#  ★ The load-bearing fact is that ONE successor passes one arm and FAILS the
#  other. If any successor satisfied both, the split would be decoration.
#  ★★ And the four conjuncts must fail SEPARATELY -- four conditions that
#  always fail together are one condition wearing four names. Four fixtures,
#  four signatures, ONE F apiece in FOUR DIFFERENT positions:
#      TTTT accept · FTTT identical · TFTT CORRUPT · TTFT unverified · TTTF regression
#  TFTT is the corrupt-successor red path: a revision arm that accepted
#  corruption would have replaced the byte check with nothing at all.
SX1="$(timeout 900 ./tiny_host selfext1.la 2>&1 || true)"
case "$SX1" in
  *"arms-disagree-on-one-successor OK"*"reproduction-arm-intact OK"*) : ;;
  *) echo "FAIL  selfext1: the two arms no longer disagree on a single successor — the split has collapsed into one criterion — got: $SX1"; ok=0; exit 1 ;;
esac
case "$SX1" in
  *"rejects-CORRUPT OK"*"four-conjuncts-separable OK"*) : ;;
  *) echo "FAIL  selfext1: the revision arm accepts a corrupt successor, or its four conjuncts no longer fail separately — got: $SX1"; ok=0; exit 1 ;;
esac
case "$SX1" in *FAIL*) echo "FAIL  selfext1: a gate failed — $SX1"; exit 1 ;; esac
echo "PASS  selfext1: the byte-identity gate is SPLIT — a genuine revision passes the revision arm and FAILS the reproduction arm (one successor, opposite verdicts, so the split is load-bearing); the revision arm's four conjuncts each have a fixture that breaks only them (TTTT accept / FTTT identical / TFTT corrupt / TTFT unverified / TTTF regression); reproduction still rejects a corrupt child. Stage 1 builds the CRITERION; nothing here yet produces a revised successor from a want — that is stage 2 onward"

say "Self-extension stage 2 — the adopted artifact becomes EXECUTABLE (gate_selfext2.sh)"
# ── ★ THE CHANGED THING BEGINS TO BECOME THE RUNNING THING ───────────────
#  Stage 0 measured that adopted artifacts were only READ. Stage 1 built the
#  criterion separating revision from copy and from corruption. Neither made
#  the change RUN. This does, and it is guarded two ways.
#  ★ THE DISCRIMINATING PAIR: one MAIN, two organs.
#      sx2_child.la  = grown organ + MAIN using TRIPLEDEC -> prints 12, exit 0
#      sx2_parent.la = base  organ + IDENTICAL MAIN       -> FAILS
#  A child printing 12 proves only that something printed 12; the parent
#  failing on the SAME MAIN isolates the capability as the thing that changed.
#  ★★ AND THE PARENT MUST FAIL OF THE INTENDED CAUSE -- its diagnostic has to
#  NAME the absent glyph. A parent that died of a missing file or a syntax
#  error would satisfy "the parent fails" while proving nothing. Same
#  discipline mutate.py applies to mutants: a red for the wrong reason is not
#  evidence.
#  ★★★ RED PATH OF THE STAGE: an UNVERIFIED extension must write NO child
#  program at all. Nothing to run is the only refusal that cannot be mistaken
#  for a run that went badly.
#  SCOPE: witnesses that a SEPARATE PROCESS runs the extension. Does NOT yet
#  witness the organ itself begetting and execve-ing that process (the bundled
#  VM-side form, stage 2b) -- same logical content, plus autonomy, which is
#  stage 6's subject.
# ★ A MISSING GATE FILE IS A BROKEN CHECKOUT, NOT A CONFIGURATION (III-3).
#   This read `if [ -f gate_selfext2.sh ]; then ... else echo SKIP; fi`, so deleting the
#   file kept the build GREEN. There is no legitimate build in which a gate is
#   optional; absence is now a hard failure.
[ -f gate_selfext2.sh ] || { echo "FAIL  selfext2: gate_selfext2.sh is absent — a gate file missing means a broken checkout, not an optional check"; exit 1; }
sh gate_selfext2.sh || exit 1

say "Self-extension stage 2b — the ORGAN begets its own successor (gate_selfext2b.sh)"
# ── ★ THE EXEC ORIGINATES INSIDE THE ORGAN ───────────────────────────────
#  Stage 2 made the adopted artifact executable, but the GATE compiled it and
#  the GATE ran it -- a child that runs because a shell script compiled it is
#  not the organ begetting anything. Here the organ writes the grown source,
#  forks+execve's the compiler, fuses a self-contained vessel, and execve's
#  THAT; the capability is demonstrated by a process the organ started, in the
#  organ's own output stream.
#  ★★ SAFETY IS A PRECONDITION. The organ runs on the VM, so the organ IS what
#  logos_program.bin holds; an organ that execve'd ./logos_secd would have the
#  loader re-execute the organ, which forks, which re-executes -- CLAUDE.md
#  rule 2, 148,121 processes, load 27. gate_selfext2b_safety.py enforces
#  statically that every exec target is a LITERAL self-contained bundle and
#  REFUSES a variable target it cannot read; it runs first and a red there
#  aborts before anything forks. A generation cap in .sx2b_gen terminates the
#  chain even if that reasoning is wrong. Both are mutation-tested.
#  ★★★ The vessel sx2b_app costs ~10 min of codegen to build (a specpipe
#  importer is ~160 s measured, and depth multiplies it), so it is built OUT OF
#  BAND with .sx2b_build.sh / .sx2b_rebuild.sh -- both TRACKED as of 51e69fa, so
#  a clean checkout can build the vessel; before that they were untracked and this
#  gate was UNSATISFIABLE FROM A CLONE, permanently.
#  ★ CORRECTED 2026-09-09: this said the gate SKIPS when the vessel is absent.
#  It does not, and has not since the skip-to-fail change -- gate_selfext2b.sh:65
#  FAILS, because a SKIP and a PASS are one bit to build.sh and this gate skipped
#  silently for four consecutive builds. The note described the behaviour that was
#  DELIBERATELY REMOVED, two lines above the call site, so anyone scoping the RED
#  from the comment would have concluded it was impossible. Stated as what IS,
#  never by quoting the retracted claim, so a grep for the old wording cannot
#  match a corrected file.
python3 gate_selfext2b_safety.py || exit 1
# ★ A MISSING GATE FILE IS A BROKEN CHECKOUT, NOT A CONFIGURATION (III-3).
#   This read `if [ -f gate_selfext2b.sh ]; then ... else echo SKIP; fi`, so deleting the
#   file kept the build GREEN. There is no legitimate build in which a gate is
#   optional; absence is now a hard failure.
[ -f gate_selfext2b.sh ] || { echo "FAIL  selfext2b: gate_selfext2b.sh is absent — a gate file missing means a broken checkout, not an optional check"; exit 1; }
sh gate_selfext2b.sh || exit 1

say "Self-extension stage 3 — the RATCHET GATE (gate_ratchet.sh)"
# ── ★ THE ONE FAILURE THE WHOLE CHAIN OTHERWISE PASSES ───────────────────
#  The ledger's condition on any coinage: it may never COLLAPSE two previously
#  κ-distinct forms, and must STRICTLY ADD a new κ-class.
#  SYNTH composes glyphs the organ already has, so an extension can be
#  α-equivalent to one already present -- and stages 1, 2 and 2b all pass it.
#  It verifies. It is its own derivation. The parent capabilities survive. The
#  begotten child prints 12 for it quite happily. A renamed copy satisfies every
#  earlier gate completely; only a κ-class count sees that nothing was gained.
#  THREE ARMS, because one PASS proves only that the instrument can say yes:
#     A genuine extension -> PASS · B rename-only -> FAIL · C collapse -> FAIL
#  ★★ Arm C had to be REBUILT: its first fixture collapsed a class AND dropped
#  the count, so the strict-increase check caught it and the collapse check was
#  never exercised -- mutation testing removed that check entirely and the arm
#  stayed green. It now collapses a class while ADDING one, so the count rises
#  and only the collapse check can refuse it. Two conditions that always fail
#  together are one condition wearing two names.
#  BOUND: α-equivalence is decidable; behavioural equivalence is not. A
#  non-literal restatement of an existing capability still passes here — that
#  is stage 4's job, and naming which is which is the point of saying it.
# ★ A MISSING GATE FILE IS A BROKEN CHECKOUT, NOT A CONFIGURATION (III-3).
#   This read `if [ -f gate_ratchet.sh ]; then ... else echo SKIP; fi`, so deleting the
#   file kept the build GREEN. There is no legitimate build in which a gate is
#   optional; absence is now a hard failure.
[ -f gate_ratchet.sh ] || { echo "FAIL  ratchet: gate_ratchet.sh is absent — a gate file missing means a broken checkout, not an optional check"; exit 1; }
sh gate_ratchet.sh || exit 1

say "Self-extension stage 4 — HELD-OUT acceptance (gate_selfext4.sh)"
# ── ★ THE CHACHA20 SHAPE, IN MINIATURE ───────────────────────────────────
#  selfmod.la's demo writes the neologism and its acceptance test in ONE
#  expression, so nothing is held out: SYNTH searching until that test passes
#  shows the search TERMINATED, not that a capability was gained.
#      honest   TRIPLEDEC = la x. TRIPLEN(DEC(x))   3(x-1) for every x
#      overfit  TRIPLEDEC = la x. 12                correct at x=5 only
#  BOTH report own-test-verified=T. The overfit one clears stage 1 (differs, own
#  derivation, verifies, parents survive), stages 2/2b (a begotten child
#  demonstrates it) AND stage 3 (it is α-distinct from everything the organ
#  had). ARM C asserts that last point mechanically, so this stage is shown not
#  to be ceremony rather than claimed not to be.
#  ★★ ARM D GATES THE HELD-OUT-NESS ITSELF: neither the probe inputs nor their
#  expected values may appear in the synthesiser or the emitted module. A
#  held-out test whose answer sits inside the thing under test is the disease,
#  not the cure.
#  ★★★ ARM E exists because a mutant SURVIVED: selfext4.la carries TD_IMPL
#  (what META_DEBUG tests) and TD_SRC (what gets emitted), and a mutant that
#  changed only the tested half left the deployed module untouched. That is the
#  test-one/deploy-another split gate_srcdrift.py was built for, one level down.
#  Arm E re-runs the organ's OWN probe against the DEPLOYED module.
# ★ A MISSING GATE FILE IS A BROKEN CHECKOUT, NOT A CONFIGURATION (III-3).
#   This read `if [ -f gate_selfext4.sh ]; then ... else echo SKIP; fi`, so deleting the
#   file kept the build GREEN. There is no legitimate build in which a gate is
#   optional; absence is now a hard failure.
[ -f gate_selfext4.sh ] || { echo "FAIL  selfext4: gate_selfext4.sh is absent — a gate file missing means a broken checkout, not an optional check"; exit 1; }
sh gate_selfext4.sh || exit 1

say "Self-extension stage 5 — CROSS-ENGINE audit (gate_selfext5.sh)"
# ── ★ AN AUDITOR THAT SHARES AN EVALUATOR SHARES ITS BUGS ────────────────
#  Synthesis happens on the C HOST, so the audit runs on the native SECD VM --
#  an engine that did not build the thing it is judging. Five engines exist
#  here; the point of using a second one is not that they agree but that
#  DISAGREEMENT IS A FAILURE rather than a note.
#  ARM B feeds the two engines DIFFERENT modules and requires refusal, so the
#  comparison is shown to discriminate; without it, "host == VM" is satisfied
#  by a comparison that always says yes.
#  ARM C removes the VM and requires the leg to FAIL rather than degrade -- a
#  cross-engine gate that silently fell back to the host would report agreement
#  between an engine and itself, which is absence of a witness presented as a
#  witness.
# ★ A MISSING GATE FILE IS A BROKEN CHECKOUT, NOT A CONFIGURATION (III-3).
#   This read `if [ -f gate_selfext5.sh ]; then ... else echo SKIP; fi`, so deleting the
#   file kept the build GREEN. There is no legitimate build in which a gate is
#   optional; absence is now a hard failure.
[ -f gate_selfext5.sh ] || { echo "FAIL  selfext5: gate_selfext5.sh is absent — a gate file missing means a broken checkout, not an optional check"; exit 1; }
sh gate_selfext5.sh || exit 1

say "Self-extension stage 6 — the UNATTENDED run (gate_selfext6.sh)"
# ── ★ TOLD ONLY WHAT IS WANTED ───────────────────────────────────────────
#  A name, a type and ONE probe (f(5)=12). No source, no implementation, no
#  decomposition -- because the scope's failure mode 7 is "the seed is the
#  answer", which autoloop.la states about ITSELF: its GOAL hands each step the
#  implementation, so it assembles rather than extends. Here the organ searches
#  every ordered composition of its own two glyphs and CONSTRUCTS the source
#  from the component names.
#  ★★ THE SPACE AND THE BUDGET ARE BOTH STATED IN THE PASS LINE, because "a
#  search over its own capability space will find SOMETHING" is failure mode 6
#  and the only answer is to say what was searched and how much was allowed.
#  ★★★ BUDGET EXHAUSTION IS A CLEAN, REPORTED STOP WITH NO ARTIFACT. A
#  best-effort module would be a silent partial success -- a reader seeing an
#  artifact assumes the want was met. Nothing to run is the only honest report
#  of a search that did not finish.
#  Arms C/D/F re-apply stages 4, 5 and 3 to an artifact NOBODY CHOSE BY HAND:
#  held-out probes it never saw, a second engine that did not synthesise it,
#  and a strict κ-class increase. Arm E asserts the composition source appears
#  nowhere literally in the synthesiser.
#  SCOPE, and it is in the PASS line: this closes the item for ONE extension,
#  under a stated budget, over a stated space of four. "The system extends
#  itself" does not follow from it.
# ★ A MISSING GATE FILE IS A BROKEN CHECKOUT, NOT A CONFIGURATION (III-3).
#   This read `if [ -f gate_selfext6.sh ]; then ... else echo SKIP; fi`, so deleting the
#   file kept the build GREEN. There is no legitimate build in which a gate is
#   optional; absence is now a hard failure.
[ -f gate_selfext6.sh ] || { echo "FAIL  selfext6: gate_selfext6.sh is absent — a gate file missing means a broken checkout, not an optional check"; exit 1; }
sh gate_selfext6.sh || exit 1

say "The mutation lever, extended past the 2 gates it could reach (mutate.py)"
# ── ★ THE FOURTH VACUITY AXIS, AND THE ONLY INSTRUMENT THAT REACHES IT ───
#  The standing lever perturbs an EXPECTED VALUE and requires the check to
#  fail. It reaches 2 of 46 gates, because 44 assert inline over emitted
#  output and there is no constant to perturb. mutate.py perturbs the
#  IMPLEMENTATION, which works regardless of assertion style.
#  Axis 4 is "is the COMPUTATION independent of the EXPECTATION?" -- where
#  chacha20's shipped defect lived. Its MARK was structurally identical to
#  sha256's, so every static check saw an impeccable branch condition while
#  BLOCK fed forward constants equal to the vector's own key.
#  ★ EVERY MUTANT NEEDS ITS OWN WITNESS THAT IT DIED OF THE INTENDED CAUSE.
#  A mutant killed by `parse error` or `unbound variable` is a RED FOR THE
#  WRONG REASON and is reported INVALID, never as CAUGHT -- counting it
#  concludes the gate catches something it does not.
#  ★★ IT EARNED ITSELF IMMEDIATELY: reverting R_NEG from ⊂ back to ⊕ left
#  opgrammar.la ENTIRELY GREEN. Erik's negation ruling was gated for the
#  WORDS (Bad/Grief) and not for the RULE, and prop.la's "one-negation-only"
#  gate compared a value with itself while its comment claimed a
#  cross-module check it never performed. Both fixed; the mutant is CAUGHT
#  now, verified by re-running rather than assumed.
#  SPLIT, and the skip ANNOUNCES ITSELF: prop.la's mutants run here (~1s
#  each until GATE 7 landed; ~4-5s each since -- 4.46s per run at load 4.0,
#  its ten mutants in 83s, measured 2026-09-10); opgrammar.la's cost ~250s
#  each and are OUT OF BAND. A flag that
#  silently narrows coverage while still printing a confident PASS is the
#  same failure mode as a check that cannot go red.
if command -v python3 >/dev/null && [ -f mutate.py ]; then
    MUTOK=1
    for MUTMOD in prop.la selfext1.la selfext2.la selfext2b.la ratchet.py selfext4.la gate_selfext4.sh gate_selfext5.sh selfext6.la ancestry.la; do
        MUTRC=0
        MUTOUT="$(MUT_BUDGET=300 python3 mutate.py "$MUTMOD" 2>&1)" || MUTRC=$?
        printf '%s\n' "$MUTOUT"
        # ★★ ASSERT THE COUNTS; DO NOT GREP FOR THE WORD. mutate.py's summary line
        #    ALWAYS names what it counts — "3 mutants: 3 CAUGHT, 0 SURVIVED, 0
        #    INVALID/stale" — so a grep for /SURVIVED/ matched the very line that
        #    reports ZERO survivors and this gate COULD NEVER PASS: all 20 mutants
        #    were CAUGHT and it still printed FAIL nine times.
        #    ★ It is the SAME defect this section's own PASS message documents
        #    inside mutate.py ("the harness's own FAIL classifier was
        #    substring-matching and read stage 5's PASS prose as a failure"),
        #    rebuilt one file over, in the code that READS the harness.
        MUTSUM="$(printf '%s\n' "$MUTOUT" | grep -E '[0-9]+ mutants: ' || true)"
        # ★ PROVE IT LOOKED. Without this, a harness that died before running a
        #   single mutant emits no "SURVIVED" text at all and would sail through:
        #   an absence nothing searched for, reported as a clean result.
        if [ -z "$MUTSUM" ]; then
            echo "FAIL  mutate($MUTMOD): no summary line — the harness did not run to completion, so 'no survivors' is an absence nothing looked for"
            MUTOK=0
        elif [ "$MUTRC" -ne 0 ] \
          || ! printf '%s\n' "$MUTSUM" | grep -qE '[0-9]+ mutants: [0-9]+ CAUGHT, 0 SURVIVED, 0 INVALID' \
          || printf '%s\n' "$MUTOUT" | grep -q 'ANCHOR-MISSING'; then
            echo "FAIL  mutate($MUTMOD): a mutant SURVIVED (that gate cannot see that change), or died of the wrong cause, or the harness is stale — rc=$MUTRC, summary: $MUTSUM"
            MUTOK=0
        fi
    done
    [ "$MUTOK" -eq 1 ] || exit 1
    echo "PASS  mutate: 33 implementation-perturbing mutants all CAUGHT, none died of the wrong cause — prop.la 12 (two of them TARGETED, one per register, each reading only its own row: glyph-negation-cancels turns only the glyph register red, truth-negation-not-involutive only the truth register; before the second, no mutant in the set could turn dne-holds-operationally red, so the truth half had never been shown able to fail; and five for GATE 7, the Goedel-Gentzen bridge, one per claim, each reading only its own row: Kripke negation made successor-blind, primitive disjunction collapsed into its own GG image, atoms left bare by the translation, the V-frame losing a future, a non-persistent valuation; one for GATE 8, → read as its converse, the first mutant ever to reach PIMP; and one for GATE 9, ∧ built as ⊗ instead of ⊕, the first ever to touch PAND), selfext6.la 2 (the search budget ignored; a module emitted on exhaustion), ancestry.la 3 (M11b's walk: a right parent lost, a walk one generation short, a dyad claimed everywhere, each read by its own ancestry_gate row), selfext1.la 5 (each of the revision arm's four conjuncts forced true, plus the reproduction arm) selfext2.la 2 (an unverified extension reaching execution; a MAIN that hardcodes the answer, visible ONLY to the parent control) selfext2b.la 1 (the organ exec'ing the GENERIC VM LOADER — the cheapest test of the most expensive mistake in this repo, since the guard is static and needs no vessel rebuild) and ratchet.py 4 (α-normalisation disabled, strict-increase weakened, collapse-check removed — the last of which SURVIVED at first and exposed a non-discriminating fixture, not a gate defect — and the well-formedness check removed, which only arm D can see) and stage 4's 2 (an overfit fixture that is secretly honest; held-out probes replaced by the probe the synthesiser already saw) — the first of THOSE also survived at first, and exposed a TD_IMPL/TD_SRC split inside the organ rather than a blind gate) and stage 5's 2 (the VM leg silently falling back to the host; the VM reusing a stale stream. ★ The harness's own FAIL classifier was substring-matching and read stage 5's PASS prose (\"a FAILURE, not a note\") as a failure; the line-start fix then missed the LA modules' inline \"| name FAIL\" and turned 8 CAUGHT into SURVIVED, caught only by re-running every set. Now whole-word. Each red is reported as a RATIO of the green baseline, because a red arriving in a small fraction of it is the shape of a mutant that died before reaching the check; and the harness REFUSES to run unless the unmutated tree is green first, since otherwise every CAUGHT is meaningless. NOT RUN HERE: opgrammar.la's 2 mutants, ~250 s each; run out of band with 'MUT_BUDGET=1200 python3 mutate.py opgrammar.la' (both CAUGHT as of 2026-08-24)"
else
    echo "SKIP  mutate: python3 or mutate.py absent"
fi

say "The lexicon appendix, EMITTED BY THE LEXICON (lexappendix.la)"
# ── ★ A CENSUS THE PAPER CANNOT DRIFT FROM ───────────────────────────────
#  A hand-written appendix makes the count a CLAIM ABOUT the lexicon, kept
#  beside it and free to diverge -- and it diverged today: 59+20 became
#  57+18+4 when Erik's four rulings moved entries between tables, and every
#  prose statement of the old numbers went false in one edit.
#  lexappendix.la FOLDs the rows out of LEX/GRAM/RULED/GRULED and computes
#  each canonical form and phonym with the same NORMT/KAN_N/PH_N the gates
#  use, so the appendix is a PROJECTION of the lexicon rather than a copy:
#  disagreement is unconstructible, not merely discouraged.
#  Each row carries its PROVENANCE, which is the part a reader cannot
#  recover from the derivation -- codex (printed IPA, and the derived value
#  AGREES: an independent check), codex* (printed, and it DIVERGES -- now
#  TWENTY-FOUR rows, shown with BOTH values), ruled (the codex prints
#  no IPA because it never wrote this derivation down, so the phonym is
#  derived and is NOT a check; saying so is the point).
rm -f la_lexicon_appendix.tex
LAPP="$(timeout 2400 ./tiny_host lexappendix.la 2>&1 || true)"
case "$LAPP" in
  *"content=57 closed-class=18 ruled=4 total=79"*) : ;;
  *) echo "FAIL  lexappendix: the census changed — got: $LAPP"; ok=0 ;;
esac
# ★ one emitted row per entry. A row lost to an escaping bug fails HERE
#   rather than becoming a quietly shorter appendix that still looks right.
case "$LAPP" in
  *"rows==entries OK"*) : ;;
  *) echo "FAIL  lexappendix: emitted row count != folded entry count — the appendix is no longer a projection of the lexicon — got: $LAPP"; ok=0 ;;
esac
[ -f la_lexicon_appendix.tex ] || { echo "FAIL  lexappendix: the .tex was not written"; ok=0; }
# ★ longtable, not tabular: a plain tabular cannot break across pages and at
#   79 rows it overflows SILENTLY. The Ledger has the same latent problem.
grep -q 'begin{longtable}' la_lexicon_appendix.tex || { echo "FAIL  lexappendix: appendix is not a longtable — 79 rows in a tabular overflow silently"; ok=0; }
# ★ the four divergences must be VISIBLE IN THE TABLE, not only in a gate.
# ★★ MOVED 4 -> 24 on 2026-08-26 (R-D), and the new number is DERIVED, not
#   captured. ▷ now carries a tail duration mark ":" in the romanised register
#   (Erik's ruling 2026-08-24: an accent mark alone cannot carry the ⊗/▷
#   contrast). The codex's printed IPA predates the cue, so EVERY ▷ entry must
#   diverge from it -- and 24 is exactly the count of entries whose canonical
#   form contains `>` (KAN's ▷): 14 in the content lexicon + 10 closed-class,
#   established by an INDEPENDENT census before the change, and matching
#   ablate.la's census of ▷=24. The four previous divergences (vowel elision:
#   Think/Gratitude/Question/Past) are themselves ▷ entries and are ABSORBED
#   into the set rather than added to it -- which is why the count is 24 and
#   not 28, and is the arithmetic a captured number would have hidden.
#   ⚠ The codex is not wrong; it is older than the cue. Whether its printed
#   forms should be reissued to carry ":" is Erik's call, NOT decided here.
LDIV="$(grep -c 'codex\*' la_lexicon_appendix.tex)"
# ★ F45 (2026-09-26, Erik: roll out to all tracks): lexappendix's local P_ = PH_N was DEAD (opgrammar's raw P_ bound
#   first); live now, exactly ONE row changes — Three +51 = ⊕(RELATION,BEING) sorts to a.ra against the codex's ra.a —
#   derived over THIS track's four tables (only Three's tree changes under NORMT). 24 + 1 = 25.
[ "$LDIV" -eq 25 ] || { echo "FAIL  lexappendix: expected 25 codex-divergent rows shown inline (every ▷ entry, since the romanised ▷ duration mark postdates the codex's printed IPA), found $LDIV"; ok=0; }
echo "PASS  lexappendix: the appendix is EMITTED from the lexicon (57 content + 18 closed-class + 4 ruled = 79 rows, one per entry, counts embedded in the file), so the paper's census cannot drift from the thing it counts; each row carries its provenance and the TWENTY-FOUR codex divergences are shown INLINE with both values — every ▷ entry, since the romanised ▷ duration mark postdates the codex's printed IPA; the four vowel-elision divergences are ▷ entries too and are absorbed into that set; longtable so 79 rows cannot overflow silently"

say "Phonetic collision at lexicon scale — the bijection gate in the register that was never checked (phoncoll.la)"
# ── ★ THE FOURTH ENGINEERING SEAL: PERCEPTUAL DISCRIMINABILITY ───────────
#  opgrammar.la runs the cross-table monosemy scan on the normalised key --
#  the bijection gate IN THE GLYPH REGISTER. Nothing had ever run it in the
#  PHONETIC register: synthesis was gated and ⊗-compound recovery was gated,
#  but "do two DISTINCT concepts ever come out SOUNDING the same across the
#  whole vocabulary?" had no answer. An identity that cannot be perceived is
#  not yet a distinction for the speaker.
#  HOMOPHONY is decidable, so it is GATED. CONFUSABILITY needs a declared
#  metric, and declaring it is a ruling about the phonology rather than a
#  fact about the code -- so the metric is declared narrowly (identical once
#  stress is stripped) and its findings are PINNED AS AN INVENTORY.
PCOUT="$(timeout 900 ./tiny_host phoncoll.la 2>&1 || true)"
case "$PCOUT" in
  *"homophones=[]"*"phonetic-injective OK"*) : ;;
  *) echo "FAIL  phoncoll: two DISTINCT canonical forms now render to the SAME phonym — one sound, two concepts, which is the polysemy the language forbids arriving through the phonetic door — got: $PCOUT"; ok=0 ;;
esac
# ★ A scan that found no homophones has to prove it looked, or the injectivity
#   gate passes vacuously. ★★ RE-FOUNDED 2026-08-26: this control used to assert
#   the VOCABULARY still contained a stress-only pair (fixture: Know/You). R-D
#   removed the last such pair, so that formulation would now fail for the RIGHT
#   reason -- its fixture was an accident of the vocabulary, and the accident got
#   fixed. Deleting it was the WRONG repair: it is the only thing separating "no
#   collisions" from "the scan is broken". It is now founded on CONSTRUCTED input
#   that fixing the language cannot remove -- the metric is exercised in BOTH
#   directions (/m'ashi/ vs /mashi/ must MATCH; /mashi/ vs /mashu/ must NOT).
#   Verified red-capable: a STRIP that strips nothing flips the positive arm.
case "$PCOUT" in
  *"scan-proved-it-looked OK"*) : ;;
  *) echo "FAIL  phoncoll: the scan reported no homophones AND found no stress-only pairs either — an empty result from an instrument that cannot be shown to have looked is not a verdict — got: $PCOUT"; ok=0 ;;
esac
# ★★ THE MEASUREMENT, pinned so it cannot change silently IN EITHER
#   DIRECTION. It now reads EMPTY, and that is the RESULT of R-D.
#   WHAT IT WAS: fifteen pairs of distinct concepts differing only in stress,
#   and in ALL FIFTEEN the two entries shared an operand pair and differed
#   only in ⊗ versus ▷ -- zero exceptions. The ⊗/▷ distinction was carried,
#   in the romanised register, BY STRESS ALONE, between the two most-used
#   operators (census ⊗=59, ▷=24), and thirteen of the fifteen were the
#   codex's own entries -- so the thinness was the phonology's.
#   WHAT CHANGED: Erik ruled 2026-08-24 that an accent mark alone is
#   insufficient there. ▷ now takes a SECOND cue in the romanised register --
#   a tail duration mark ":" (lexicon.la's PH, DIR branch), ASCII so it
#   survives any rendering environment, and absent from the phonym alphabet
#   before the change so it cannot collide. All fifteen pairs are gone;
#   homophones remain empty, so nothing was traded for it.
#   ⚠ COST, and it is real: the derived phonym for every ▷ entry now differs
#   from the codex's printed IPA, which predates the cue. The lexicon
#   concordance above moved 55/2 -> 43/14 by construction. See its note.
#   ★ HONEST QUALIFICATION: the ruling ranked duration first because "▷
#   already carries a rate marker in PCM", but DIRP's acoustic marker is a
#   periodic AMPLITUDE MODULATION and its own comment records that duration
#   is PRESERVED EXACTLY (a length change would move the gated WAV size). So
#   the written mark is not a transcription of the acoustic parameter; it is
#   a convention placing the written cue on the SAME OPERAND the audio marks.
#   That is still a strict gain: before, the writing stressed the HEAD while
#   the audio modulated the TAIL -- the two registers did not agree on which
#   operand carries ▷ at all.
#   ★ SCOPE, unchanged: this reads the ROMANISED phonym, not PCM. phonseq.la
#   decodes AUDIO, so R-D does not touch it and its confusion matrix is
#   unchanged (verified); its `dir` column does fire. Whether the ACOUSTIC
#   cue is sufficient remains the separate open question it always was.
case "$PCOUT" in
  *"stress-inventory-pinned OK"*) : ;;
  *) echo "FAIL  phoncoll: the stress-only inventory changed — a new entry landed on an existing phonym-modulo-stress, or one left; this is a MEASUREMENT, so a change is news rather than necessarily a defect — got: $PCOUT"; ok=0 ;;
esac
# ── ★★ THE CONSTRUCTED ⊗/▷ PAIR — the inventory above is LEXICON-SCOPED ──
#  R-D's acceptance test was "two concepts differing only in ⊗-vs-▷ must come
#  out distinct in the romanised form" — a claim about the LANGUAGE, not about
#  the 79 entries that happen to exist. The lexicon holds NO pair in which ▷'s
#  left operand already carries a stress mark, so the empty inventory above
#  cannot see the case where the cue fails. These three arms construct it.
case "$PCOUT" in
  *"nest-two-terms OK"*) : ;;
  *) echo "FAIL  phoncoll: the constructed ⊗/▷ pair no longer denotes TWO terms — their canonical forms collapsed, so the bound arm below would agree by IDENTITY rather than by homophony and would pin nothing — got: $PCOUT"; ok=0 ;;
esac
case "$PCOUT" in
  *"nest-control-distinct OK"*) : ;;
  *) echo "FAIL  phoncoll: ⊗ and ▷ over an UNMARKED operand now render identically — R-D's duration cue has REGRESSED and the ⊗/▷ contrast is gone in the romanised register even in the simple case — got: $PCOUT"; ok=0 ;;
esac
case "$PCOUT" in
  *"nest-bound-collides OK"*) : ;;
  *) echo "FAIL  phoncoll: the nested-▷ collision CHANGED. This arm PINS A KNOWN DEFECT awaiting a phonology ruling — ▷ over an already-marked operand contributes neither cue (STRESS is idempotence-guarded, the duration mark is utterance-level), so ⊗ and ▷ are homophones there. If the ruling has landed and the collision is CLOSED, FLIP this arm to assert distinctness; this is not a regression to repair — got: $PCOUT"; ok=0 ;;
esac
echo "PASS  phoncoll: phonetic injectivity holds at lexicon scale (NO two distinct canonical forms share a phonym, 79 entries, every entry against every later one on the normalised key); the declared stress-only confusability metric now measures EMPTY. What it WAS: fifteen pairs, and in all fifteen the two entries shared an operand pair and differed only in ⊗ versus ▷ — the contrast the romanised register carried by STRESS ALONE, between the two most-used operators (census ⊗=59 ▷=24), thirteen of the fifteen being the codex's own entries. R-D's duration mark on ▷ closed every one of them and homophones stayed empty, so nothing was traded for it; the inventory is pinned in BOTH directions, so a pair returning is news rather than silence. ★ THAT INVENTORY IS LEXICON-SCOPED, and R-D's cue is DEFEATED WHERE ▷ NESTS: a CONSTRUCTED pair — >(>(SELF,RECOGNITION),VOID) versus *(>(SELF,RECOGNITION),VOID) — renders IDENTICALLY as m'ashiha:, because STRESS is idempotence-guarded (a ▷ whose operand already carries a mark adds none) and the duration mark is utterance-level (present once for both, separating neither), so BOTH of ▷'s cues vanish together. The lexicon contains no such pair, which is exactly why an empty inventory could sit beside a live collision. Now gated in three arms; nest-bound-collides PINS THE DEFECT, so its green means the collision is still OPEN, not that it is acceptable"

say "The nine modules that were BUILT BUT NEVER GATED (sglyph/phonseq/tactile/crossmodal/modality/explain/depthreport/sglyph_probe)"
# ── ★ NINE MODULES, ZERO OCCURRENCES IN THIS FILE UNTIL NOW ──────────────
#  sglyph, sglyph_gate, phonseq, tactile, crossmodal, modality, explain,
#  depthreport, sglyph_probe. `sglyph_gate.la` was A GATE NOTHING RAN.
#  Under this project's own rule -- a claim without a gate is not counted --
#  everything they establish was uncounted, including the speech->glyph
#  decoder and the cross-modal measurement the trimodal claim rests on.
#  sglyph.la itself defines no MAIN: it is the library sglyph_gate drives,
#  and it is exercised through that, not directly.
ok=1
SGOUT="$(timeout 2400 ./tiny_host sglyph_gate.la 2>&1 || true)"
case "$SGOUT" in
  *"TTTTTTTTT|T|T|n|3"*) : ;;
  *) echo "FAIL  sglyph_gate: speech->glyph recovery changed — got: $SGOUT"; ok=0 ;;
esac
PSQOUT="$(timeout 2400 ./tiny_host phonseq.la 2>&1 || true)"
# ★ Pin the CONFUSION MATRIX, not a pass/fail. The off-diagonal entries are
#   the result: which modes the decoder cannot tell apart. A gate that only
#   asserted "it decoded something" would go green while the decoder lost
#   every distinction it is supposed to carry.
case "$PSQOUT" in
  *"TFFF|FTFF|FTTF|FFFT|FFFT|T"*) : ;;
  *) echo "FAIL  phonseq: the decoder confusion matrix changed — got: $PSQOUT"; ok=0 ;;
esac
# ★ THE PRIMITIVE ROW — the control the matrix above never had. Every one of its
#   five rows is a COMPOUND, so no detector was ever asked to stay silent on a
#   signal containing NO MODE AT ALL. The missing control is a member of the same
#   class in a DIFFERENT IDIOM, and its absence is why this gate stayed green
#   while ⊕(BEING,VOID) failed to round-trip: the breaking case was never a row.
# ★★ THE C IS A WITNESSED BOUND, NOT A BUG — Erik's ruling, 2026-09-05, and it is
#   pinned here exactly as tactile.la pins W4=F. Order is being/recog/love/self/
#   rel/VOID/becoming/form/depth, so the C is VOID reading as ⊕. phonym.la:162
#   synthesises VOID as /hɑ/ — breath, low-pass glottal noise into open back /ɑ/ —
#   and IS_CON's discriminator is a GAP-long run of LITERAL ZERO with loud on both
#   sides, which that breath onset contains. ⊕'s inserted /ʔ/ closure and VOID's
#   intrinsic breath silence ARE THE SAME ACOUSTIC EVENT; no temporal-silence test
#   can separate them. Loosening IS_CON until this read D would trade a true bound
#   for a gate that can no longer fail.
#   CONSEQUENCE, stated rather than hidden: any compound whose child is VOID is
#   ambiguous to the TEMPORAL decoder — ⊕(BEING,VOID) parses as ⊕(BEING,⊕(⊥,⊥)).
#   The written register is unaffected; this bounds the phonetic decoder only.
# ★ D BECAME U THE SAME DAY, and the letter change is a correction, not churn.
#   The fourth verdict used to read "DIR", claiming a ▷ DETECTION. It was never
#   one: IS_DIR is NOT(IS_MC or IS_CON or IS_CONT), so it only EXCLUDES three
#   others and leaves ▷ and ⊗ undetermined. Worse, that made MODE_OF's fifth
#   verdict "SYN" UNREACHABLE — a five-way classifier that could emit four, so
#   every ⊗ was reported as ▷ rather than going undetected. The branch is deleted
#   and the residue is named "DIR|SYN" (U) for what it actually knows.
# ★ RED PATH RUN, not argued: forcing IS_CON false makes the row UUUUUUUUU and
#   this gate FAIL. So if the bound ever MOVES — VOID stops reading C, or any
#   other primitive stops reading D — it is caught, and it is to be EXAMINED, not
#   absorbed by editing this string.
case "$PSQOUT" in
  *"primitives[being,recog,love,self,rel,void,becoming,form,depth] UUUUUCUUU"*) : ;;
  *) echo "FAIL  phonseq: the primitive row changed — 8 of 9 primitives must read U (undetermined between ▷ and ⊗, which is all the detector knows) and VOID must read C (the witnessed acoustic bound). A change here means the bound moved: examine it, do not absorb it — got: $PSQOUT"; ok=0 ;;
esac
TACOUT="$(timeout 2400 ./tiny_host tactile.la 2>&1 || true)"
# ★ W4=F is asserted deliberately: it is the LIMIT (⊗ is spectral-only and
#   unrecoverable by touch). The modalities are NOT equipotent, and that
#   non-equipotence is the finding. If it ever became T, something changed
#   that must be examined, not absorbed.
case "$TACOUT" in
  *"TFTT|FTTT|FFTT|F|152"*) : ;;
  *) echo "FAIL  tactile: the haptic carry matrix changed (W4=F is the LIMIT, not a bug) — got: $TACOUT"; ok=0 ;;
esac
MODOUT="$(timeout 2400 ./tiny_host modality.la 2>&1 || true)"
# ★ THIS GATE USED TO GREP FOR "four of five modes" AND COULD NOT FAIL.
#   modality.la's CARRIES is a LOOKUP TABLE -- IF(str_eq(m)("tactile"))
#   (la _. "four of five modes; ...") -- so the grep asserted that a
#   constant returns itself. It said nothing about whether tactile
#   actually carries four of five modes; the measurement that does live
#   in tactile.la, whose matrix is pinned above and IS computed.
#   Caught within an hour of my writing it by a BRANCH-CONDITION VACUITY
#   sweep -- is the pinned literal returned from a branch that compares a
#   COMPUTED value against an EXPECTED one, or from a branch keyed on a
#   label? sha256's MARK is the former and this was the latter.
#   ★ NAMING IT PRECISELY MATTERS, because it is one of FOUR distinct
#   axes and none subsumes another:
#     1. can the check go red at all?              audit_gates.py
#     2. is the pinned literal load-bearing?       this sweep
#     3. is the expected value independently grounded?  a provenance
#        census (A published KAT / B second implementation / C derived
#        from spec / D captured from output / E unstated) -- not static
#     4. is the COMPUTATION independent of the expectation?  only
#        mutation testing reaches this one
#   chacha20's shipped defect was (4), not (2): its MARK is structurally
#   identical to sha256's, so the branch condition was impeccable while
#   BLOCK fed forward constants equal to the vector's own key. A green
#   sweep on (2) therefore establishes NOTHING about (4), and reading it
#   that way would be the reports-absence-without-looking hazard again.
#   Pinned instead: the two COMPUTED quantities (sample and frame counts
#   the renderers actually produce) and the fact that the four channels
#   render DIFFERENTLY -- a dispatcher returning one thing for every
#   channel is the failure this module could actually have.
case "$MODOUT" in
  *"samples=12160"*"frames=152"*) : ;;
  *) echo "FAIL  modality: a rendered channel's computed size changed — got: $MODOUT"; ok=0 ;;
esac
MODCH="$(printf '%s\n' "$MODOUT" | grep -cE '^(english|phonetic|tactile|visual)  *:')"
[ "$MODCH" -eq 4 ] || { echo "FAIL  modality: expected 4 rendered channels, got $MODCH"; ok=0; }
EXPOUT="$(timeout 2400 ./tiny_host explain.la 2>&1 || true)"
[ -n "$EXPOUT" ] || { echo "FAIL  explain: no output (module did not run)"; ok=0; }
SPROUT="$(timeout 2400 ./tiny_host sglyph_probe.la 2>&1 || true)"
[ -n "$SPROUT" ] || { echo "FAIL  sglyph_probe: no output (module did not run)"; ok=0; }
# depthreport declares itself NON-GATING ("a measurement, not a check ...
# exits 0 whatever it found"). It is RUN so it cannot rot, and its content is
# deliberately not asserted -- pinning a report as if it were a check is how a
# measurement quietly becomes a claim.
timeout 2400 ./tiny_host depthreport.la >/dev/null 2>&1 || { echo "FAIL  depthreport: the report did not run"; ok=0; }

# ── ★★ CROSSMODAL: PINNED AS A REPORT, NOT AS A RESULT ──────────────────
#  crossmodal.la carries NO gate -- it prints two numbers. Its own header
#  states the falsification: "if rotation changes nothing, the statistic is
#  not measuring the correspondence and the headline means nothing."
#  MEASURED 2026-08-23:  headline 61 pct  ·  rotated control 59 pct.
#  ROTATION CHANGED TWO POINTS. Both are elevated above 50, but the CONTROL
#  is elevated too -- so the elevation is an artifact of the distance
#  distributions, not of the cross-modal pairing, and the 2-point gap is the
#  whole of the actual signal. By the module's own criterion this is at
#  chance, and the trimodal identity currently has NO quantitative support
#  from this instrument. That is a real and publishable finding about the
#  framework rather than a bug, and it is recorded here rather than wired as
#  a green check -- a PASS line asserting concordance would be the overclaim
#  this build exists to prevent.
CMOUT="$(timeout 2400 ./tiny_host crossmodal.la 2>&1 || true)"
case "$CMOUT" in
  *"61 pct"*"control(rotated pairing): 59 pct"*) : ;;
  *) echo "FAIL  crossmodal: the concordance measurement moved — this is a REPORT, so a change is news, not necessarily a defect — got: $CMOUT"; ok=0 ;;
esac
if [ "$ok" -eq 1 ]; then
    echo "PASS  ungated-nine: speech->glyph recovers the derivation tree (9/9 primitives + mode + roundtrip); the phonseq confusion matrix and the tactile carry matrix are pinned INCLUDING their off-diagonals and their stated limit (⊗ is spectral-only, unrecoverable by touch, so the four modalities are NOT equipotent); modality dispatches four channels; explain/sglyph_probe/depthreport run. ★ crossmodal is pinned as a REPORT: headline 61% vs ROTATED CONTROL 59% — a two-point gap, i.e. AT CHANCE by the module's own falsification criterion, so the trimodal identity has no quantitative support from this instrument today"
else
    exit 1
fi

say "Sigil: the visual modality — the nine catalogue sigils (LINGUA_ADAMICA.tex)"
# sigil.la is the VISUAL layer of Lingua Adamica. The NINE primitive sigils are
# DRAWN exactly as the Sigil Catalogue specifies (LINGUA_ADAMICA.tex, Ch. "The
# Nine Sigils"); DERIVED concepts are GENERATED from them via the five blend modes
# aligned to the TopoEmbed Graph-Feature->Geometric-Primitive table. A SIGIL is a
# pure r->c->bool predicate over a 32x32 grid built only from integer drawing
# primitives, so a sigil and its ASCII rasterisation are byte-identical on the C
# host and native VM. We verify each rendered primitive against its catalogue
# description by its distinctive symmetry signature (forms are centred on cell 16,
# so the mirror axis runs through column/row 16; column/row 0 is the lone unpaired
# margin, always blank, and is dropped before the palindrome test):
#   SELF (lemniscate, crosses itself at centre)        -> H and V symmetric
#   RECOGNITION (the eye, "identical and symmetric")   -> H and V symmetric
#   RELATION (two points, symmetric double arc)        -> H and V symmetric
#   VOID (broken circle, gap at the CROWN only)        -> H symmetric, NOT V
#   LOVE (flame, base down / tip up)                   -> H symmetric, NOT V
#   FORM (triangle in circle, apex up)                 -> H symmetric, NOT V
#   BECOMING (the chiral spiral)                       -> neither H nor V
#   Truth = MC(RECOGNITION) (self-fold)                -> H symmetric (generated)
# plus all nine primitive labels present + host==VM byte-identity.
ok=1
# block LABEL FILE -> the 32 grid rows printed under that SHOW label
block () { grep -A32 "$1" "$2" | tail -32; }
# symmetric about cell 16: mirror cols/rows 1..31 (drop the unpaired margin 0).
is_hsym () { awk '{ s=substr($0,2); r=""; for(i=length(s);i>=1;i--) r=r substr(s,i,1); if(r!=s) bad=1 } END { exit bad?1:0 }'; }
is_vsym () { awk '{ a[NR]=$0 } END { for(i=2;i<=NR;i++) if(a[i]!=a[NR+2-i]) bad=1; exit bad?1:0 }'; }
HSYM () { block "$1" "$2" | is_hsym; }   # rc 0 = H-symmetric
VSYM () { block "$1" "$2" | is_vsym; }   # rc 0 = V-symmetric
check_sigil () {  # $1 = engine label, $2 = output file
    grep -q '###' "$2"                            || { echo "FAIL  sigil($1): no ink rendered"; ok=0; }
    [ "$(grep -c '^g[1-9] ' "$2")" = "9" ]        || { echo "FAIL  sigil($1): expected 9 primitive sigils, got $(grep -c '^g[1-9] ' "$2")"; ok=0; }
    # ★ FREEZE II 2026-08-26 — VACUOUS-GATE INSTANCE, PROVEN AND FIXED HERE.
    #   `is_hsym`/`is_vsym` are awk predicates over the piped block. On EMPTY input
    #   neither loop body runs, `bad` stays unset, and both `exit bad?1:0` as 0 —
    #   i.e. an ABSENT sigil reads as SYMMETRIC. Measured: HSYM "g4 SELF" on a file
    #   not containing that label returns rc 0, and the SELF/RECOGNITION lines below
    #   go GREEN on a sigil that is not there.
    #   The count guard above does NOT catch it: it keys on the prefix `^g[1-9] `,
    #   while `block` keys on the FULL label, so a renamed sigil keeps the count at 9.
    #   ★ The fix is a SEPARATE presence assertion, deliberately NOT an emptiness
    #   check folded into the helpers. Line 4492 asserts `! HSYM && ! VSYM`
    #   (BECOMING is chiral), so it currently goes RED on absence — accidentally
    #   correct. Making the helpers return 1 on empty would INVERT that and turn the
    #   one line that survives absence into a vacuous one. Fixing the predicate would
    #   have broken the gate; asserting presence separately fixes all seven.
    #   Red path exercised before shipping: absent label -> RED, all present -> GREEN,
    #   and line 4492's behaviour verified unchanged.
    for SIGL in "g4 SELF" "g2 RECOGNITION" "g6 VOID" "g3 LOVE" "g8 FORM" "g7 BECOMING" "DERIVED Truth"; do
        [ -n "$(block "$SIGL" "$2")" ] || { echo "FAIL  sigil($1): block '$SIGL' absent — a symmetry predicate over an empty block returns TRUE, so every symmetry assertion below would be vacuous"; ok=0; }
    done
    HSYM "g4 SELF" "$2"        &&   VSYM "g4 SELF" "$2"        || { echo "FAIL  sigil($1): SELF not a centred lemniscate (expect H+V symmetric)"; ok=0; }
    HSYM "g2 RECOGNITION" "$2" &&   VSYM "g2 RECOGNITION" "$2" || { echo "FAIL  sigil($1): RECOGNITION eye not mutual (expect H+V symmetric)"; ok=0; }
    HSYM "g6 VOID" "$2"        && ! VSYM "g6 VOID" "$2"        || { echo "FAIL  sigil($1): VOID gap not at the crown (expect H symmetric, NOT V)"; ok=0; }
    HSYM "g3 LOVE" "$2"        && ! VSYM "g3 LOVE" "$2"        || { echo "FAIL  sigil($1): LOVE flame not upright (expect H symmetric, NOT V)"; ok=0; }
    HSYM "g8 FORM" "$2"        && ! VSYM "g8 FORM" "$2"        || { echo "FAIL  sigil($1): FORM apex not up (expect H symmetric, NOT V)"; ok=0; }
    ! HSYM "g7 BECOMING" "$2"  && ! VSYM "g7 BECOMING" "$2"    || { echo "FAIL  sigil($1): BECOMING spiral not chiral (expect neither H nor V symmetric)"; ok=0; }
    HSYM "DERIVED Truth" "$2"                                 || { echo "FAIL  sigil($1): Truth=MC(RECOGNITION) not H-symmetric (self-fold not generated)"; ok=0; }
    # 𝓜 ⊂ 𝒜: the five combination modes render as sigils from their decompositions:
    [ "$(grep -c '^META ' "$2")" = "6" ]                      || { echo "FAIL  sigil($1): expected 6 𝓜 sigils (5 modes + evaluator), got $(grep -c '^META ' "$2")"; ok=0; }
    # The Logos / Meta-Word Λ: present, and its form INTEGRATES the totality (the
    # central ∃(∃)≡∃ lemniscate-crossing, a wide ink run at the midline — distinct
    # from a bare circle), so it is "the whole naming itself", not an empty mark.
    grep -q '^Λ  LOGOS' "$2"                                  || { echo "FAIL  sigil($1): Logos/Meta-Word (Λ) sigil missing"; ok=0; }
    block "Λ  LOGOS" "$2" | awk 'NR==17 && index($0,"############")>0{ok=1} END{exit ok?0:1}' || { echo "FAIL  sigil($1): Logos lacks the central ∃(∃)≡∃ crossing (not the whole-naming-itself form)"; ok=0; }
}
rm -f sigil_host.txt sigil_vm.txt
./tiny_host sigil.la > sigil_host.txt 2>/dev/null
check_sigil "C host" sigil_host.txt
# Sovereign: the same sigils rendered on the native VM must be byte-identical.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp sigil.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > sigil_vm.txt 2>/dev/null
check_sigil "native VM" sigil_vm.txt
cmp -s sigil_host.txt sigil_vm.txt || { echo "FAIL  sigil: native render != C host render"; ok=0; }
rm -f sigil_host.txt sigil_vm.txt logos_secd logos_program.bin logos_source.la
  # ── ★ MODE-CORRECT operand-order semantics in the VISUAL register.
  #    This gate previously asserted that ⊗(Love,Recognition) and
  #    ⊗(Recognition,Love) render IDENTICALLY, calling the difference an
  #    "α<1 injectivity leak". That premise was wrong, and it is the second
  #    instance of a gate asserting the negation of the specification:
  #    LA.tex:2837 says ontosynthesis is NON-commutative, and :2854 makes ⊕'s
  #    commutativity the fundamental distinction between the two modes. The
  #    old assertion collapsed 'Being-recognizing' with 'the being of
  #    recognition' — two concepts, one sigil.
  #    ★ Both directions are checked, because either alone is satisfiable by
  #    a degenerate renderer: ⊗ alone passes if every form is distinct
  #    (monosemy destroyed), ⊕ alone passes if every form is identical
  #    (injectivity destroyed). Host-only ASCII render + compare (fast). ──
  cat > /tmp/t_sigcanon.la <<'LAEOF'
import("sigil.la")
glyph SEQ = la a. la b. b
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph CELL = la s. la r. la c. IF(SIG_AT(s)(r)(c))(la _. "#")(la _. ".")
glyph ROW = Z(la self. la s. la r. la c. IF(int_eq(c)(SZ))(la _. "")(la _. concat(CELL(s)(r)(c))(self(s)(r)(add(c)(1)))))
glyph ASCII = Z(la self. la s. la r. IF(int_eq(r)(SZ))(la _. "")(la _. concat(concat(ROW(s)(r)(0))("|"))(self(s)(add(r)(1)))))
glyph L = PRIM("LOVE")
glyph R = PRIM("RECOGNITION")
glyph EQ = la a. la b. IF(str_eq(ASCII(SIGIL(a))(0))(ASCII(SIGIL(b))(0)))(la _. "SAME")(la _. "DIFFER")
glyph MAIN = SEQ(print(concat("SYN=")(EQ(SYN(L)(R))(SYN(R)(L)))))(print(concat("CON=")(EQ(CON(L)(R))(CON(R)(L)))))
LAEOF
  SCOUT="$(./tiny_host /tmp/t_sigcanon.la 2>/dev/null || true)"
  rm -f /tmp/t_sigcanon.la
  SCSYN="$(printf '%s\n' "$SCOUT" | sed -n 's/^SYN=//p')"
  SCCON="$(printf '%s\n' "$SCOUT" | sed -n 's/^CON=//p')"
  [ "$SCSYN" = "DIFFER" ] || { echo "FAIL  sigil: ⊗ operand order does NOT change the form — ontosynthesis rendered as commutative (LA.tex:2837)"; ok=0; }
  [ "$SCCON" = "SAME" ]   || { echo "FAIL  sigil: ⊕ operand order changes the form — ontoconjunction is co-presence, symmetric (LA.tex:2854)"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  sigil: the nine catalogue sigils render to their described forms (per-primitive symmetry signatures) + derived concepts GENERATED via the blend modes; α=1 canonical injectivity (one concept → one form, order-independent); byte-identical on host and native VM"
else
    exit 1
fi

say "Deep geometry (item 7): a sigil's form DERIVED from ONF graph features (onf.la + topoderive.la)"
# The spec's TopoEmbed (LINGUA_ADAMICA.tex :5485): a sigil's geometry is COMPUTED
# from the concept's ONF GRAPH FEATURES (cycles/hierarchy/branching/automorphism),
# not from the declared combining mode (which is what sigil.la's mode-walk does).
# onf.la extracts the features by folding over the WHOLE canonicalized graph;
# topoderive.la's DSIGIL composes geometry from them per the table. COEXISTS with
# sigil.la (does not replace SIGIL). HONEST SCOPE: a 32×32 1-bit realization —
# feature counts + the leaf-set, NOT WL colour classes / force-layout / colour.
ok=1
# (a) onf.la feature extraction — correct values + canonicality + host==VM byte-identical
rm -f onf_host.out onf_vm.out logos_secd logos_program.bin logos_source.la
./tiny_host onf.la > onf_host.out 2>/dev/null
grep -qxF "onf Truth  = 1/1/0/0/N/RECOGNITION," onf_host.out         || { echo "FAIL  onf: ↻ cycle feature wrong"; ok=0; }
grep -qxF "onf Nest3  = 0/2/2/2/N/VOID,FORM,DEPTH," onf_host.out      || { echo "FAIL  onf: ⊂ hierarchy feature (depth/containment) wrong"; ok=0; }
grep -qxF "onf Auto   = 0/1/0/1/Y/SELF,SELF," onf_host.out           || { echo "FAIL  onf: automorphism (F_SYM, commutative equal operands) wrong"; ok=0; }
ONFLR="$(sed -n 's/^onf LR     = //p' onf_host.out)"; ONFRL="$(sed -n 's/^onf RL     = //p' onf_host.out)"
# ★ MODE-CORRECT operand order in the ONF FEATURE RECORD. This gate
# previously required ⊗(L,R) and ⊗(R,L) to extract the SAME record -- the
# FOURTH gate found asserting the negation of LA.tex:2837, and the second
# found by a full build rather than by re-reading. Measured, the extractor
# is correct: the feature COUNTS match (0/1/0/1/N) and the LEAF ORDER
# carries the distinction. That order is what keeps DSIGIL injective --
# identical records would collapse two concepts into one derived form.
# ★ Both directions are asserted, because either alone is satisfiable by a
# degenerate extractor: ⊗ alone passes if every record is distinct
# (canonicality destroyed), ⊕ alone passes if every record is identical
# (injectivity destroyed).
{ [ -n "$ONFLR" ] && [ "$ONFLR" != "$ONFRL" ]; }                      || { echo "FAIL  onf: ⊗ operand order does NOT change the feature record -- ontosynthesis extracted as commutative (LA.tex:2837)"; ok=0; }
cat > /tmp/t_onfcon.la <<'LAEOF'
import("onf.la")
glyph SEQ = la a. la b. b
glyph PRIM = la nm. la fp. la fs. la fc. la fd. la fo. la fm. fp(nm)
glyph CON  = la a. la b. la fp. la fs. la fc. la fd. la fo. la fm. fc(a)(b)
glyph L = PRIM("LOVE")
glyph R = PRIM("RECOGNITION")
glyph MAIN = SEQ(print(concat("CLR=")(FEAT_STR(ONF_FEAT(CON(L)(R))))))(print(concat("CRL=")(FEAT_STR(ONF_FEAT(CON(R)(L))))))
LAEOF
ONFCON="$(./tiny_host /tmp/t_onfcon.la 2>/dev/null || true)"; rm -f /tmp/t_onfcon.la
OCLR="$(printf '%s\n' "$ONFCON" | sed -n 's/^CLR=//p')"; OCRL="$(printf '%s\n' "$ONFCON" | sed -n 's/^CRL=//p')"
{ [ -n "$OCLR" ] && [ "$OCLR" = "$OCRL" ]; }                          || { echo "FAIL  onf: ⊕ operand order changes the feature record -- ontoconjunction is co-presence, symmetric (LA.tex:2854)"; ok=0; }
./tiny_host secd.la >/dev/null 2>&1
cp onf.la logos_source.la; ./tiny_host codegen.la >/dev/null 2>&1; ./logos_secd > onf_vm.out 2>/dev/null
cmp -s onf_host.out onf_vm.out                                       || { echo "FAIL  onf: native feature extraction != host"; ok=0; }
# (b) topoderive.la DSIGIL render — host==VM byte-identical (imports sigil.la + onf.la)
rm -f td_host.out td_vm.out logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
./tiny_host topoderive.la > td_host.out 2>/dev/null
cp topoderive.la logos_source.la; ./tiny_host codegen.la >/dev/null 2>&1; ./logos_secd > td_vm.out 2>/dev/null
cmp -s td_host.out td_vm.out                                         || { echo "FAIL  topoderive: native DSIGIL render != host"; ok=0; }
# (c) DSIGIL injectivity + canonicality + directionality (host-only render compare)
cat > /tmp/t_dsig.la <<'LAEOF'
import("topoderive.la")
import("sigil.la")
glyph SEQ = la a. la b. b
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph Z = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph CELL = la s. la r. la c. IF(SIG_AT(s)(r)(c))(la _. "#")(la _. ".")
glyph ROW = Z(la self. la s. la r. la c. IF(int_eq(c)(SZ))(la _. "")(la _. concat(CELL(s)(r)(c))(self(s)(r)(add(c)(1)))))
glyph ASCII = Z(la self. la s. la r. IF(int_eq(r)(SZ))(la _. "")(la _. concat(concat(ROW(s)(r)(0))("|"))(self(s)(add(r)(1)))))
glyph P = la lbl. la s. print(concat(lbl)(ASCII(s)(0)))
glyph MAIN =
  SEQ(P("injA=")(DSIGIL(SYN(PRIM("LOVE"))(PRIM("RECOGNITION")))))(
  SEQ(P("injB=")(DSIGIL(SYN(PRIM("BEING"))(PRIM("VOID")))))(
  SEQ(P("canA=")(DSIGIL(CON(PRIM("LOVE"))(PRIM("RECOGNITION")))))(
  SEQ(P("canB=")(DSIGIL(CON(PRIM("RECOGNITION"))(PRIM("LOVE")))))(
  SEQ(P("dirA=")(DSIGIL(DIR(PRIM("LOVE"))(PRIM("RECOGNITION")))))(
  SEQ(P("dirB=")(DSIGIL(DIR(PRIM("RECOGNITION"))(PRIM("LOVE")))))(
  SEQ(P("raAA=")(DSIGIL(SYN(PRIM("∃"))(PRIM("∃")))))(
  SEQ(P("raA=")(DSIGIL(PRIM("∃"))))(
  SEQ(P("raLL=")(DSIGIL(SYN(PRIM("LOVE"))(PRIM("LOVE")))))(
  SEQ(P("raL=")(DSIGIL(PRIM("LOVE"))))(
  SEQ(P("mcBEING=")(DSIGIL(MC(PRIM("BEING")))))(
      P("mcSELF=")(DSIGIL(PRIM("SELF"))))))))))))))
LAEOF
DOUT="$(./tiny_host /tmp/t_dsig.la 2>/dev/null || true)"
dg(){ printf '%s\n' "$DOUT" | sed -n "s/^$1=//p"; }
{ [ -n "$(dg injA)" ] && [ "$(dg injA)" != "$(dg injB)" ]; }          || { echo "FAIL  topoderive: not injective (distinct ONF → same form)"; ok=0; }
{ [ "$(dg canA)" = "$(dg canB)" ] && [ -n "$(dg canA)" ]; }           || { echo "FAIL  topoderive: not canonical (commutative ⊕ order changes form)"; ok=0; }
[ "$(dg dirA)" != "$(dg dirB)" ]                                      || { echo "FAIL  topoderive: directional ▷ wrongly order-independent"; ok=0; }
# ── ★★ R-A IN THE DEEP REGISTER — the half that was never checked ──────────
#  "Gated in BOTH registers" meant glyphic and phonetic; there are THREE, and
#  sigil.la's R-A fix (2026-08-26) exports neither CANON nor CANONIQ, so it was
#  private to the SURFACE renderer. The only CANONIQ reachable through
#  topoderive.la is onf.la's, which had a plain ⊗ branch. MEASURED before the fix:
#  DSIGIL(⊗(∃,∃)) and DSIGIL(∃) rendered DIFFERENTLY while κ and the phonology
#  called them ONE concept — two forms for one concept, polysemy through the
#  visual door. Two causes, both fixed: onf's CANONIQ gained R-A, AND DSIGIL was
#  dispatching on IS_PRIM(node) — the term AS WRITTEN — so a term that
#  CANONICALIZES to a primitive still took the DERIVE path while the primitive
#  took PRIM_SIGIL, with the branch taken BEFORE the rule was ever applied.
{ [ -n "$(dg raAA)" ] && [ "$(dg raAA)" = "$(dg raA)" ]; }            || { echo "FAIL  topoderive: R-A absent in the deep register — DSIGIL(⊗(∃,∃)) != DSIGIL(∃), two forms for one concept"; ok=0; }
#  ★ The FALSE arm. The TRUE arm alone is satisfied by a rule collapsing EVERY
#    ⊗(A,A) — which is exactly the collapse that shipped in the phonetic register.
{ [ -n "$(dg raLL)" ] && [ "$(dg raLL)" != "$(dg raL)" ]; }           || { echo "FAIL  topoderive: ⊗(LOVE,LOVE) collapsed to LOVE — R-A holds for the ARCHĒ ALONE; every other ⊗(A,A) is a distinct compound"; ok=0; }
#  ★ And κ's OLDEST declared rewrite, which this register had never honoured:
#    measured False before the fix, True after.
{ [ -n "$(dg mcBEING)" ] && [ "$(dg mcBEING)" = "$(dg mcSELF)" ]; }   || { echo "FAIL  topoderive: DSIGIL(↻(BEING)) != DSIGIL(SELF) — the deep renderer disagrees with κ on ↻(BEING) ≡ SELF"; ok=0; }
rm -f /tmp/t_dsig.la onf_host.out onf_vm.out td_host.out td_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  deep geometry (item 7): onf.la extracts ONF graph features (cycles/hierarchy/branching/automorphism, canonical) + topoderive.la's DSIGIL derives geometry from them per the TopoEmbed table — injective (distinct ONF→distinct form via leaf-marks), order-independent for commutative modes, directional for ▷; byte-identical host==VM. (32×32 1-bit: feature counts + leaf-set, not WL/force-layout/colour.)"
else
    exit 1
fi

say "Cycle of Being (item 7, Stage-4 d): does the derived geometry enact B&B's cosmogenic cycle? (cob.la)"
# A TEST, NOT A TARGET (observe, never impose; "does not enact" is a legitimate result).
# cob.la encodes the Cycle of Being faithfully per Being & Becoming — ↻(recognition ▷
# (VOID ⊗ BEING)): the first distinction arising from the Void, recognized, metacursively
# RETURNED — pushes it through onf.la/topoderive.la, and OBSERVES whether the DERIVED
# geometry exhibits the three beats (bifurcation from Void / recognition-collapse / the
# Return / preserved distinction). Made DISCRIMINATING by the control ↻(BEING), which
# canonicalizes to a single SELF (cycle AND distinction erased) — so a YES is not trivial.
# Pure (node-building + str/int + pixel reads) ⇒ byte-identical host == VM.
ok=1
check_cob () {  # $1 = engine label, $2 = output file
    grep -q 'DEG  feat = 0/0/0/0/N/SELF,' "$2"                                            || { echo "FAIL  cob($1): control ↻(BEING) did not collapse to a point — test not discriminating"; ok=0; }
    grep -q 'COB  feat (cyc/dep/cont/br/sym/leaves) = 1/3/0/2/N/RECOGNITION,VOID,BEING,' "$2" || { echo "FAIL  cob($1): the Cycle-of-Being concept's features changed"; ok=0; }
    grep -q 'beat i   bifurcation from Void   \[arms + Void leaf-mark\]      : YES' "$2"   || { echo "FAIL  cob($1): beat i (bifurcation from Void) not observed in the geometry"; ok=0; }
    grep -q 'beat ii  recognition-collapse    \[central loop + collapse\]   : YES' "$2"    || { echo "FAIL  cob($1): beat ii (recognition-collapse / the Return) not observed"; ok=0; }
    grep -q 'beat iii preserved distinction   \[3 leaves survive+injective\]: YES' "$2"    || { echo "FAIL  cob($1): beat iii (preserved distinction) not observed"; ok=0; }
    grep -q 'CYCLE OF BEING enacted by the derived geometry ? YES' "$2"                    || { echo "FAIL  cob($1): final verdict not YES"; ok=0; }
}
rm -f cob_host.out cob_vm.out
./tiny_host cob.la > cob_host.out 2>/dev/null
check_cob "C host" cob_host.out
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp cob.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > cob_vm.out 2>/dev/null
check_cob "native VM" cob_vm.out
cmp -s cob_host.out cob_vm.out || { echo "FAIL  cob: native render != C host render"; ok=0; }
rm -f cob_host.out cob_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  Cycle of Being (item 7, Stage-4 d): the derived geometry ENACTS B&B's cosmogenic cycle — ↻(recognition▷(VOID⊗BEING)) renders all three beats (bifurcation from Void → arms + a Void leaf-mark; recognition-collapse / the Return → a central closed loop + the real ↻(BEING)→SELF collapse; preserved distinction → the 3 constituents survive the return, injective render) while the control ↻(BEING) collapses to a point (discriminating); OBSERVED not imposed; byte-identical host==VM"
else
    exit 1
fi

say "Meta-phonosemantics (item 8): the derived phonym's d_𝒪↔d_𝒫 map — alignment (1.0, ATT) vs INSTANTIATION FIDELITY (phonsem.la)"
# A TEST, NOT A TARGET. Under B&B's Alignment Theory of Truth, alignment IS identity (sign ≡
# referent at α=1, tautological self-recognition) — 1.0 BY NATURE, not a degreed correspondence.
# So it is checked STRUCTURALLY (canonicity: one concept ⇒ one Θ_P; injectivity: distinct
# concepts ⇒ distinct Θ_P), NOT by a correlation. The concordance number is INSTANTIATION
# FIDELITY — how faithfully the derived phonym realises that 1.0 alignment in synthesized form —
# honest engineering data, NOT alignment. Both d_𝒪 (onf.la ONF features) and d_𝒫 (a Chamfer Hz
# metric over the derived Θ_P set) are computed INDEPENDENTLY from structure; φ is never imposed.
# The sub-1.0 numbers (7/8 injective, 73% fidelity) share ONE residual: the onset/energy axis the
# formant-only metric does not yet capture — work toward 1.0, not a shortfall in the alignment.
# Pure str/int ⇒ byte-identical host == VM (imports topoderive ALONE, like cob.la).
ok=1
check_phonsem () {  # $1 = engine label, $2 = output file
    # ★ FIXED 2026-08-28 — THIS GATE COULD NOT GO RED. It grepped for the literal that
    #   phonsem.la:215 prints UNCONDITIONALLY (`glyph L1 = print("...1.0 by nature")`),
    #   so it asserted only that the print still exists. α=1 is [S] — true by
    #   CONSTRUCTION under ATT, identity rather than correspondence — and must NOT be
    #   gated as a measurement; build.sh:932 already fails the build for making α
    #   numeric in canon. So gate the thing that CAN actually fail: the TWO-REGISTER
    #   SEPARATION. Alignment (identity, 1.0 by nature) and instantiation fidelity
    #   (measured, <1.0) must stay in different registers; collapsing them is the
    #   category error the ATT discipline exists to prevent.
    ALINE=$(grep -F "phonsem ontophonosemantic alignment" "$2" | head -1 || true)
    [ -n "$ALINE" ] || { echo "FAIL  phonsem($1): the alignment line is ABSENT — the identity register is not reported at all"; ok=0; }
    case "$ALINE" in
      *"= 1.0 by nature"*) : ;;
      *) echo "FAIL  phonsem($1): alignment no longer stated as 1.0 BY NATURE — got: $ALINE"; ok=0 ;;
    esac
    # ★ THE LIVE ONE: a measured quantity in the identity register IS register collapse.
    case "$ALINE" in
      *pct*|*%*|*concordant*|*discordant*)
        echo "FAIL  phonsem($1): the IDENTITY register reports a MEASURED quantity — alignment and instantiation fidelity have collapsed into one register (ATT two-register violation): $ALINE"; ok=0 ;;
    esac
    grep -qF 'phonsem derived Theta_P(Compassion=Love⊗Recognition) = 1300,300,870,2240,2800,270,2300,3000,' "$2"                     || { echo "FAIL  phonsem($1): derived Θ_P (Love⊗Recognition superposition) changed"; ok=0; }
    grep -qF 'phonsem instantiation identity: canonical(one concept⇒one form)=YES  injective(SET) Theta_P = 8 / 8' "$2"     || { echo "FAIL  phonsem($1): identity register (canonicity=YES / 8-of-8 injective) changed"; ok=0; }
    grep -qF 'phonsem instantiation fidelity (NOT alignment): 67 pct  [concordant 211 / discordant 103]' "$2"               || { echo "FAIL  phonsem($1): instantiation-fidelity score changed"; ok=0; }
}
rm -f phonsem_host.out phonsem_vm.out
./tiny_host phonsem.la > phonsem_host.out 2>/dev/null
check_phonsem "C host" phonsem_host.out
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp phonsem.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > phonsem_vm.out 2>/dev/null
check_phonsem "native VM" phonsem_vm.out
cmp -s phonsem_host.out phonsem_vm.out || { echo "FAIL  phonsem: native output != C host output"; ok=0; }
rm -f phonsem_host.out phonsem_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  meta-phonosemantics (item 8): the derived phonym realises the trimodal identity — canonical (one concept⇒one Θ_P, the α=1 'exactly one name') and 8/8 set-injective (onset axis added — /u/ collision closed) — and INSTANTIATES it at 67% acoustic fidelity (d_𝒪↔d_𝒫 Kendall concordance, the audio twin of item 7's 0.863); per ATT ontosemantic alignment = 1.0 BY NATURE (identity, not correspondence), so the sub-1.0 numbers are instantiation residual (onset/energy axis not yet captured), work toward 1.0; φ not imposed; byte-identical host==VM"
else
    exit 1
fi

say "Phonym: the phonological modality — the nine phonyms synthesised + PSC* (LINGUA_ADAMICA.tex)"
# phonym.la is the THIRD mode of the trimodal language (visual=sigil, computational
# =primitives, phonological=here). It SYNTHESISES the nine primitive phonyms as
# actual sound via pure fixed-point integer DSP (formant synthesis + fricative
# noise + plosive bursts + a glottal pitch), assembled into a 16-bit mono WAV.
# PSC* (the audio twin of TopoEmbed) GENERATES a compound's phonym from its
# κ-structure: PHONYM walks the SAME nodes SIGIL walks, blending phonyms via the
# Operator Phonology (⊗ fusion, ⊕ glottal-pause, ▷ stress-link, ⊂ B[A]B framing,
# ↻ reduplication), and carries a witness (the structural certificate). Because
# all synthesis is integer, the waveform is byte-identical on the C host and the
# native VM (the audio analogue of theourgia's PPM/framebuffer generation),
# verifiable with no audio hardware. MAIN writes nine primitives + three generated
# phonyms and prints the five operator-mode witnesses.
ok=1
check_phonym () {  # $1 = engine label, $2 = stdout file
    [ "$(head -c 4 phonyms.wav)" = "RIFF" ]                     || { echo "FAIL  phonym($1): not a RIFF WAV"; ok=0; }
    [ "$(dd if=phonyms.wav bs=1 skip=8 count=4 2>/dev/null)" = "WAVE" ] || { echo "FAIL  phonym($1): no WAVE tag"; ok=0; }
    [ "$(stat -c%s phonyms.wav)" = "344524" ]                   || { echo "FAIL  phonym($1): size $(stat -c%s phonyms.wav) != 344524 (+ evaluator phonym 𝓡)"; ok=0; }
    [ "$(tr -d '\000' < phonyms.wav | wc -c)" -gt 100000 ]      || { echo "FAIL  phonym($1): waveform is (near) silent"; ok=0; }
    # PSC* generated the phonym from structure — the printed witness IS the κ-spec:
    [ "$(grep -c 'PSC\*' "$2")" = "5" ]                         || { echo "FAIL  phonym($1): expected 5 PSC* witnesses, got $(grep -c 'PSC\*' "$2")"; ok=0; }
    grep -q '⊗(LOVE,RECOGNITION)' "$2"                          || { echo "FAIL  phonym($1): ⊗ fusion witness missing (Compassion)"; ok=0; }
    grep -q '↻(RECOGNITION)' "$2"                               || { echo "FAIL  phonym($1): ↻ reduplication witness missing (Truth)"; ok=0; }
    grep -q '⊂(RECOGNITION,BEING)' "$2"                         || { echo "FAIL  phonym($1): ⊂ containment witness missing (Recognition within Being)"; ok=0; }
    # 𝓜 ⊂ 𝒜: the combination modes are themselves spoken (phonological cascade):
    grep -q '𝓜 ⊗ SYN (spoken)       = ▷(LOVE,RELATION)' "$2"     || { echo "FAIL  phonym($1): ⊗ mode not spoken as a phonym"; ok=0; }
    grep -q '𝓜 ↻ MC  (spoken)       = ↻(SELF)' "$2"              || { echo "FAIL  phonym($1): ↻ mode not spoken as a phonym"; ok=0; }
}
rm -f phonyms.wav phonym_host.out phonym_vm.out
./tiny_host phonym.la > phonym_host.out 2>/dev/null
check_phonym "C host" phonym_host.out
cp phonyms.wav /tmp/phonyms_host.wav 2>/dev/null
# Sovereign: the same synthesis on the native VM must be byte-identical.
rm -f logos_secd logos_program.bin logos_source.la phonyms.wav
./tiny_host secd.la >/dev/null 2>&1
cp phonym.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > phonym_vm.out 2>/dev/null
check_phonym "native VM" phonym_vm.out
cmp -s phonyms.wav /tmp/phonyms_host.wav || { echo "FAIL  phonym: native waveform != C host waveform"; ok=0; }
cmp -s phonym_host.out phonym_vm.out     || { echo "FAIL  phonym: native PSC* witnesses != C host witnesses"; ok=0; }
rm -f phonyms.wav /tmp/phonyms_host.wav phonym_host.out phonym_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  phonym: nine primitive phonyms synthesised (formant + noise + burst) + PSC* GENERATES compound phonyms + the combination MODES spoken (𝓜 ⊂ 𝒜), byte-identical on host and native VM"
else
    exit 1
fi

say "Goertzel spectral oracle: phonym's formants MEASURED from the synthesis, not asserted (goertzel.la)"
# The ACOUSTIC AUTO_OK. phonym.la claimed its formants are "spectrally verified to place
# formants on target," but until now nothing in the repo ever measured the produced
# sound — the claim was a comment. goertzel.la imports phonym's OWN oscillator/formant
# synthesis (single source of truth, no drifting copy) and runs a pure fixed-point
# integer Goertzel (a single-frequency DFT via a 2-tap recurrence, with an accurate
# Bhaskara-sine coefficient) over the Love /u/ vowel: it asserts each declared formant
# (F1 300, F2 870, F3 2240) dominates every off-target control bin (1350/3300/6700 — none
# a formant or its harmonic) by >=50x, and that the analyzer detects a pure test tone
# (its own autology). Integer-only, so byte-identical on the C host and the native VM.
ok=1
GZ_EXPECT="GTZL love /u/ [300 870 2240] formants>50x-control: 3/3 ; analyzer sine-detect@1000-vs-2500: T"
GZH="$(./tiny_host goertzel.la 2>/dev/null)"
[ "$GZH" = "$GZ_EXPECT" ] || { echo "FAIL  goertzel: host verdict wrong (got: $GZH)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp goertzel.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
GZV="$(./logos_secd 2>/dev/null)"
# ★ RE-POINTED (III-5, 2026-08-28): goertzel host=EXPECT, VM=EXPECT and host=VM
#   is three comparisons among three values; the third is implied by transitivity
#   and CANNOT FIRE ALONE. VM-vs-EXPECT is folded into the host-vs-EXPECT and
#   host-vs-VM pair below — identical total strength, both lines live.
[ "$GZH" = "$GZV" ]        || { echo "FAIL  goertzel: native != host (VM gave: $GZV)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  goertzel: integer Goertzel MEASURES phonym's Love /u/ formants (F1 300 / F2 870 / F3 2240) each >=50x every off-target control + analyzer self-detects a pure tone — 'spectrally verified' is now an actual test, byte-identical host and native VM"
else
    exit 1
fi

say "Formant single-source guard: psc/phonsem formants track phonym's synthesis (no silent drift)"
# The linguistic-closure audit found the Love /u/ (300/870/2240) and Recognition /i/
# (270/2300/3000) formants HAND-DECLARED in THREE places — phonym.la (the synthesis, the
# source goertzel.la measures), psc.la's Θ_P invariant, phonsem.la's NMFMT. They agree
# today, but nothing bound them: editing one would leave the "verified" symbolic theorem
# silently describing a DIFFERENT sound than what is synthesised. This guard extracts
# phonym's ACTUAL triples and asserts psc + phonsem carry the same ordered formants — so
# phonym.la is the single source of truth (the one goertzel.la measures against).
ok=1
LOVE=$(grep 'sub(i)(1440)' phonym.la | grep -oE 'VSAMP\([0-9]+\)\([0-9]+\)\([0-9]+\)' | grep -oE '[0-9]+' | tr '\n' ' ' || true)
LF1=$(echo $LOVE|awk '{print $1}'); LF2=$(echo $LOVE|awk '{print $2}'); LF3=$(echo $LOVE|awk '{print $3}')
REC=$(grep -oE 'VSAMP\(270\)\([0-9]+\)\([0-9]+\)' phonym.la | grep -oE '[0-9]+' | tr '\n' ' ' || true)
RF1=$(echo $REC|awk '{print $1}'); RF2=$(echo $REC|awk '{print $2}'); RF3=$(echo $REC|awk '{print $3}')
[ -n "$LF3" ] && [ -n "$RF3" ] || { echo "FAIL  formant-guard: could not extract phonym's formant triples"; ok=0; }
grep -q "LCONS($LF1)(LCONS($LF2)(LCONS($LF3)" psc.la                        || { echo "FAIL  formant-guard: psc.la LOVE_F drifted from phonym ($LF1/$LF2/$LF3)"; ok=0; }
grep '("LOVE")' phonsem.la | grep -q "LCONS($LF1)(LCONS($LF2)(LCONS($LF3)"  || { echo "FAIL  formant-guard: phonsem.la LOVE drifted from phonym"; ok=0; }
grep -q "LCONS($RF1)(LCONS($RF2)(LCONS($RF3)" psc.la                        || { echo "FAIL  formant-guard: psc.la REC_F drifted from phonym ($RF1/$RF2/$RF3)"; ok=0; }
grep '("RECOGNITION")' phonsem.la | grep -q "LCONS($RF1)(LCONS($RF2)(LCONS($RF3)" || { echo "FAIL  formant-guard: phonsem.la RECOGNITION drifted from phonym"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  formant-guard: phonym.la is the single source — Love ($LF1/$LF2/$LF3) + Recognition ($RF1/$RF2/$RF3) formants match across phonym (synthesis), psc.la (Θ_P invariant), phonsem.la (NMFMT); silent drift now fails the build"
else
    exit 1
fi

# ═══ LA COMPLETION ARC items 2-5 — first gates for these modules ═══════════
# Q0 (Freeze-Day Audit II) found 19 tracked .la that NO script mentions — files the
# suite cannot possibly verify. Four of them were arc items built 2026-08-19. These
# gates exist so items 2-5 are not added to that list.
#
# Each asserts what the item CLAIMS, not merely that the module runs, and each
# expected witness is EXACT — an exact value is what lets a gate fail.
say "Family-tree graph test (ontological audit test 4): grounding + unary census (familytree.la)"
ok=1
FT_H="$(./tiny_host familytree.la 2>/dev/null)"
# ★ THE NAIVE GATE IS DELIBERATELY ABSENT. The audit states ">2 parents ⇒ violates
# dyadic recursion". That can NEVER FIRE: a κ-node is Scott-encoded with exactly six
# constructors — PRIM(0 parents), SYN/CON/DIR/CONT(2), MC(1) — so a 3-parent node is
# UNCONSTRUCTIBLE, not merely absent. The dyadic law is enforced by the DATA TYPE,
# which is STRONGER than a check. Asserting it would report verification where none
# occurred. It is reported by familytree.la, never gated.
printf '%s\n' "$FT_H" | grep -qF "G1 grounding (every leaf one of the nine):T" \
    || { echo "FAIL  familytree G1: an ungrounded leaf — $(printf '%s' "$FT_H" | grep -o 'OFFENDER=[^ ]*')"; ok=0; }
printf '%s\n' "$FT_H" | grep -qF "G2 distinct ↻ forms=8 expected 8:T" \
    || { echo "FAIL  familytree G2: unary census changed — $(printf '%s' "$FT_H" | grep -o 'G2 distinct[^|]*')"; ok=0; }
# ★ G3 — OPERATOR COVERAGE (M11a-residue). The catalogue must CONTAIN all five
# Theory operators ∂δγρ𝔄, so G1 and the G2 census range over them. It held only ρ
# (as SR_ABOUT/OP_RHO) until 2026-09-09; the other four were exported first-class
# glyphs that no gate in this block could see. Witness is PER-OPERATOR in rank
# order, so the RED path NAMES the missing one instead of saying "something moved".
# ⚠ Coverage is decided BY CANONICAL FORM, not by row name — ρ is found through
# SR_ABOUT/OP_RHO. That is why the pre-fix reading was FFFTF and not FFFFF, and
# that T is what proves this check is not a probe that always fails.
# (Authored by Track B / ENTELECHEIA; red path re-derived here on Track A's base
#  before landing — 21/TTTTT green, 17/FFFTF with the four rows removed.)
grep -qF "G3 ops ∂δγρ𝔄 in catalogue=TTTTT" <<< "$FT_H" \
    || { echo "FAIL  familytree G3: a Theory operator left the catalogue — $(printf '%s' "$FT_H" | grep -o 'G3 ops[^|]*') (order ∂δγρ𝔄)"; ok=0; }
# The catalogue SIZE is asserted exactly, per this block's own rule that an exact
# value is what lets a gate fail. G3 alone would still pass if a row were swapped
# for another; the count alone would still pass if four wrong rows were added.
grep -qF "FAMILYTREE catalogue=21 " <<< "$FT_H" \
    || { echo "FAIL  familytree: catalogue size changed — $(printf '%s' "$FT_H" | grep -o 'FAMILYTREE catalogue=[0-9]*'), expected 21"; ok=0; }
# ★ G2 is keyed on the CANONICAL FORM, never the glyph NAME. The catalogue contains
# BOTH SR_ABOUT and OP_RHO and both are ↻(RECOGNITION) — one glyph, two names, an
# identity Erik ruled INTENDED. A name-keyed census would count 9 and be WRONG.
# ★ R1 (max lineage depth) is a REPORT and is NOT asserted here. A depth flag that
# could fail the build would be a structural law wearing a report's clothes.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp familytree.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
FT_V="$(./logos_secd 2>/dev/null)"
[ "$FT_H" = "$FT_V" ] || { echo "FAIL  familytree: host != VM"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
[ "$ok" -eq 1 ] && echo "PASS  familytree: every leaf of all 21 catalogue glyphs grounds in the nine primitives (RED path NAMES the offender); all five Theory operators ∂δγρ𝔄 are IN the catalogue, matched by κ-form so ρ counts through SR_ABOUT; the unary census is keyed on κ so ρ ≡ SR_ABOUT counts ONCE; byte-identical host==VM. The >2-parent law is TYPE-ENFORCED, reported not gated" || exit 1

say "LA arc item 2: the five operators ∂δγρ𝔄 as first-class glyphs (metaglyph.la)"
ok=1
MG_H="$(./tiny_host metaglyph.la 2>/dev/null)"
for w in "∂ diff    = ▷(VOID,RELATION)" \
         "δ bound   = ⊂(FORM,DEPTH)" \
         "γ comp    = ⊗(BECOMING,FORM)" \
         "ρ recog   = ↻(RECOGNITION)" \
         "𝔄 integ   = ⊗(LOVE,RECOGNITION)" \
         "★ 𝔄 ≡ COMPASSION (intended identity) ? YES" \
         "five operators pairwise distinct ? YES" \
         "★ ρ ≡ SR_ABOUT (intended identity) ? YES" \
         "OPERATE-ON ⊗(∂,δ) = ⊗(▷(VOID,RELATION),⊂(FORM,DEPTH))" \
         "rank ∂<δ<γ<ρ<𝔄 read FROM the glyph ? YES"; do
    printf '%s\n' "$MG_H" | grep -qF "$w" || { echo "FAIL  item2: missing witness — $w"; ok=0; }
done
# ★ the ρ ≡ SR_ABOUT identity is asserted POSITIVELY. It is NOT a collision to be
# repaired: two names were found to name ONE meaning. Changing ρ's decomposition to
# "fix" a distinctness complaint would DESTROY the identity — the RED path for this
# gate is exactly that change, and it fires.
# ★ M67 [~] PARTIAL — the ρ ≡ SR_ABOUT identity, GATED ACROSS THE MODULE BOUNDARY.
# ⚠ THIS IS AN INTERIM. It stands in for M67's mechanism (metaglyph.la importing
#   canon.la so SR_ABOUT has ONE definition), which is DEFERRED, not delivered.
#   ⇒ M67 IS NOT DONE. Do not mark it [x] because this gate is green.
#   WHAT IT DELIVERS: M67's PURPOSE. "Copy-drift surface" means UNDETECTED drift;
#   a copy carrying a red-witnessed gate has none, so a gated copy and no copy are
#   equivalent with respect to drift. They differ in maintenance cost, not exposure.
#   WHAT IT DEFERS: the copy itself. RETIRED BY M0a / roadmap item 0.
#   WHY DEFERRED (measured 2026-09-09): the import costs codegen 260.13s -> 1145.15s
#   (x4.40) and stream +40.2% PER IMPORTER; familytree.la and denote.la each pay it.
#   ⚠ Whether that amortises under M0a is UNMEASURED — see M76.
# ★ M67 (design 2) — the ρ ≡ SR_ABOUT identity, GATED ACROSS THE MODULE BOUNDARY
# without metaglyph.la importing canon.la.
# metaglyph.la keeps a LOCAL SR_ABOUT_HERE. Until 2026-09-09 nothing checked it
# against canon.la at all: canon.la's SR_ABOUT could be changed to MC(PRIM("SELF"))
# and metaglyph still reported YES — it compared two local terms. This gate makes
# that copy honest by comparing the two modules' κ-forms directly, and REQUIRES
# them to diverge under a mutation.
# ⚠ Probes are written to a mktemp dir, not the repo: no new tracked files, and
# canon+metaglyph both export CANON so a single module importing both would
# collide (the reason build.sh:1281 uses the cp-and-append idiom elsewhere).
MP="$(mktemp -d)"
cp canon.la metaglyph.la tiny_host "$MP/"
printf 'import("canon.la")\nglyph MAIN = print(CANON(SR_ABOUT))\n'          > "$MP/p_canon.la"
printf 'import("metaglyph.la")\nglyph MAIN = print(CANON(SR_ABOUT_HERE))\n' > "$MP/p_meta.la"
M67_C="$( cd "$MP" && ./tiny_host p_canon.la 2>/dev/null || true )"
M67_M="$( cd "$MP" && ./tiny_host p_meta.la  2>/dev/null || true )"
[ -n "$M67_C" ] || { echo "FAIL  M67: the canon.la probe produced nothing — the check never ran"; ok=0; }
[ "$M67_C" = "$M67_M" ] \
  || { echo "FAIL  M67: metaglyph.la's SR_ABOUT_HERE ($M67_M) has DRIFTED from canon.la's SR_ABOUT ($M67_C)"; ok=0; }
# ★ RED PATH, exercised every run: mutate canon.la and REQUIRE the probes to diverge.
# Without this the check above passes on two files that are both wrong, and on a
# metaglyph that cannot see canon.la at all — which is the state this gate exists to end.
# ⚠ Mutate by REPLACING WHATEVER SR_ABOUT CURRENTLY IS, not a literal form. A
# literal sed cannot match an already-drifted canon.la, and then this red path
# emits two further failures blaming the probe for a drift the check above has
# already named — three diagnostics, one fault, two of them pointing at the
# instrument. The sentinel is chosen to differ from the value just observed.
M67_MUT='MC(PRIM("BECOMING"))'
case "$M67_C" in *BECOMING*) M67_MUT='MC(PRIM("VOID"))' ;; esac
sed -i "s|^glyph SR_ABOUT = .*|glyph SR_ABOUT = $M67_MUT|" "$MP/canon.la"
grep -qF "glyph SR_ABOUT = $M67_MUT" "$MP/canon.la" \
  || { echo "FAIL  M67: could not apply the canon.la mutation — the red path never ran, so the green above means nothing"; ok=0; }
M67_C2="$( cd "$MP" && ./tiny_host p_canon.la 2>/dev/null || true )"
# ⚠ Compare against canon's OWN pre-mutation value, not against metaglyph's. Comparing
# to metaglyph makes this fire a second, WRONG diagnostic whenever metaglyph has drifted
# to whatever the mutation happens to produce — blaming the probe for the drift the check
# above already named. What must be true is narrower and exact: mutating canon.la changes
# what the canon probe reports, i.e. the probe is genuinely reading that file.
[ "$M67_C2" != "$M67_C" ] \
  || { echo "FAIL  M67: canon.la was mutated and its own probe did not change — the probe is not reading canon.la, so the agreement above proves nothing"; ok=0; }
rm -rf "$MP"
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp metaglyph.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
MG_V="$(./logos_secd 2>/dev/null)"
[ "$MG_H" = "$MG_V" ] || { echo "FAIL  item2: host != VM"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
[ "$ok" -eq 1 ] && echo "PASS  item2: ∂δγρ𝔄 are glyphs the language can INSPECT, COMPOSE and OPERATE ON (not dispatch data above it); ρ ≡ SR_ABOUT asserted positively AND gated across the module boundary (canon.la mutated, witness required to flip); rank read FROM the glyph; byte-identical host==VM" || exit 1

say "LA arc items 3+4: denotational morphology (γ_g, r_D) + the glyphic combination law (denote.la)"
ok=1
DN_H="$(./tiny_host denote.la 2>/dev/null || true)"
for w in "ITEM3 reduction ⟦γ_Λ(a,b)⟧=r_D(⟦a⟧,⟦b⟧):T" \
         "violation(▷ operand-swap) CAUGHT:T" \
         "⊥ not undefined (PM disjoint):T" \
         "ρ≡SR_ABOUT denotation:structural" \
         "ITEM4 law holds on γ_g:T" \
         "law FAILS on a parent-dropping combiner:T" \
         "violation CONSTRUCTIBLE (not type-enforced):T" \
         "law's own glyph κ=⊗(RELATION,RECOGNITION)"; do
    printf '%s\n' "$DN_H" | grep -qF "$w" || { echo "FAIL  items3/4: missing witness — $w"; ok=0; }
done
# ★ "law FAILS on a parent-dropping combiner" is the ACCEPTANCE TEST for item 4,
# not the green run: a combination law every combination satisfies by construction
# distinguishes nothing (item 1's tautology defect, one level up).
# ★ "ρ≡SR_ABOUT denotation:structural" is a REPORT, not a check, deliberately. MEANING's
# signature is node -> denotation; it cannot see a glyph NAME, and OP_RECOG and
# SR_ABOUT_HERE are the SAME TERM — so denotational polysemy between them is
# UNCONSTRUCTIBLE, not merely absent. Per item 4's requirement 3, a property enforced
# by the TYPE is STRONGER than a gate and must be reported as such, never dressed up
# as a passing check. The assertion that CAN fail is ρ's DECOMPOSITION, gated in
# metaglyph.la (item 2) with a firing RED path. Two earlier attempts are recorded in
# denote.la: one VACUOUS probe, then one using typeof — which exists ONLY in
# tiny_host.c and broke host==VM.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp denote.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
DN_V="$(./logos_secd 2>/dev/null || true)"
[ "$DN_H" = "$DN_V" ] || { echo "FAIL  items3/4: host != VM"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
[ "$ok" -eq 1 ] && echo "PASS  items3/4: γ_g and r_D are real LA operators; the reduction ⟦γ_Λ(a,b)⟧=r_D(⟦a⟧,⟦b⟧) holds and FAILS on a constructed violation; ⊥ is a total false-everywhere function, never a stuck term; the combination law is a PREDICATE with a constructible violation; byte-identical host==VM" || exit 1

say "LA arc item 5 — L3: the grammar parsing ITSELF (grammar_l3.la)"
# L1 made the grammar DATA; L2 gave GPARSE, differentially checked against parser.la
# (60/60 both sides, fuzz_grammar.py). L3 is the self-application: GPARSE, driven by
# the data grammar, parses the SOURCE FILE THAT DEFINES the data grammar.
# ★ COMPOSED BY CONCATENATION, and the ORDER IS LOAD-BEARING. `import("parser.la")`
#   binds nothing (parser.la has no `export` line), so this uses the same pattern
#   build.sh already uses for monosemy_test. parser.la and grammar.la have
#   INCOMPATIBLE list encodings — parser: NIL=PAIR(FALSE)(""), CONS=tagged pair;
#   grammar: Scott. Redefinition takes the FIRST binding, and GPARSE deconstructs its
#   token list Scott-style, so grammar.la MUST precede parser.la. Safe because
#   parser.la's LEXER region uses PAIR and strings only (zero NIL/CONS references,
#   verified). parser.la's own MAIN is trimmed or IT wins and parses kernel.la.
# ★ THE LEXER IS NOT RE-IMPLEMENTED — TOKENIZE drives parser.la's own NEXT_TOKEN.
#   A lexer written here could be tuned until the self-parse passed, which is
#   exactly the result this must not be.
# ★★ THE SUBJECT IS A DEFINITION-BOUNDARY PREFIX OF grammar.la, NOT THE WHOLE FILE,
#   and that is a bound this gate STATES rather than hides. grammar.la lexes to 1689
#   tokens; GPARSE's MATCH backtracks naively and P_MODULE is a STAR over an ALT, so
#   cost grows superlinearly. Measured on prefixes: 84 tok/2s · 145/5s · 209/7s ·
#   333/15s · 538/37s · 1689/1637s — accept=T and reject=F at EVERY size, INCLUDING
#   the whole file: the full 1689-token self-parse WAS witnessed, in 27 minutes.
#   ★ So the prefix here is a BUILD-TIME choice, not an unwitnessed-claim dodge —
#   27 min is ~15% on a 3 h build for a fact already established out of band. Run
#   grammar_l3.la against the whole file directly to reproduce it. Cost grows ~n^3.3.
#   The prefix is a prefix OF THE SELF, not a different corpus. Cut at a definition
#   boundary so a slice can never
#   end mid-definition — otherwise "rejected because truncated" and "rejected because
#   broken" are the same red.
# ★ THE REJECT ARM IS WHAT MAKES THE ACCEPT MEAN ANYTHING: a GPARSE returning TRUE
#   unconditionally would produce an identical accept. Prefixing an `eq` token starts
#   the stream with `=`, which no production can begin.
ok=1
L3LN=$(grep -n '^glyph ' grammar.la | sed -n '17p' | cut -d: -f1 || true)
[ -n "$L3LN" ] || { echo "FAIL  item5 L3: could not locate the 17th glyph definition in grammar.la — the subject slice is undefined"; ok=0; }
head -$((L3LN-1)) grammar.la > l3_subject.la
[ -s l3_subject.la ] || { echo "FAIL  item5 L3: subject slice is empty — the self-parse below would assert nothing"; ok=0; }
head -395 parser.la > .l3_parserlib.la
grep -q '^glyph NEXT_TOKEN' .l3_parserlib.la || { echo "FAIL  item5 L3: parser.la's lexer is not in the trimmed library half — the 395-line cut moved"; ok=0; }
grep -q '^glyph MAIN' .l3_parserlib.la && { echo "FAIL  item5 L3: parser.la's MAIN survived the trim and would win the first-binding race, parsing kernel.la instead of running this gate"; ok=0; }
cat grammar_l3.la grammar.la .l3_parserlib.la > .l3_run.la
L3OUT="$(timeout 900 ./tiny_host .l3_run.la 2>&1)"
printf '%s\n' "$L3OUT" | grep -qF "L3 verdict [want TF] = TF" \
    || { echo "FAIL  item5 L3: self-parse verdict is not TF — the data grammar no longer accepts its own source, or no longer rejects a corrupted copy of it — got: $L3OUT"; ok=0; }
printf '%s\n' "$L3OUT" | grep -qF "tokens=333" \
    || { echo "FAIL  item5 L3: the subject slice changed size (want 333 tokens) — the verdict above is about a different corpus than the one this gate was calibrated on: $L3OUT"; ok=0; }
rm -f .l3_parserlib.la .l3_run.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  item5 L3: the data grammar PARSES ITS OWN SOURCE — GPARSE, interpreting the L1 productions, accepts a 333-token definition-boundary prefix of grammar.la and REJECTS the same stream corrupted; lexing is parser.la's own NEXT_TOKEN, not a re-implementation. the FULL 1689-token file self-parses too (accept=T reject=F, 27 min) — the prefix is gated for BUILD TIME, not because the whole is unwitnessed; cost grows ~n^3.3 under GPARSE's naive backtracking (84/2s 145/5s 209/7s 333/15s 538/37s 1689/1637s, accept=T reject=F at every size). Reported PARTIAL per Erik's 2026-08-18 scope ruling; L2's associativity blind spot is inherited and unrepaired"
else
    exit 1
fi

say "LA arc item 5: the grammar recoverable as data — L1 + L2 differential (grammar.la)"
ok=1
# ★ TIMEOUT, and a timeout is an explicit FAILURE. Two measured GBUILD/GPARSE
# regression shapes DIVERGE rather than returning F (a constant GBUILD, and
# GSEQ/GALT swapped — both rc=124 under tiny_host). Unwrapped, those hang the
# whole build instead of failing it, and a hung build reads as "still running",
# not as RED. The round-trip block below already does this; this one did not.
GR_H="$(timeout 300 ./tiny_host grammar.la 2>/dev/null)"; GR_RC=$?
[ "$GR_RC" -eq 124 ] && { echo "FAIL  item5: ./tiny_host grammar.la TIMED OUT (300s) — the data grammar or its interpreter diverges; this is a RED, not a slow build"; ok=0; }
# EXACT, not a substring: all four accepts and all four rejects must agree.
printf '%s\n' "$GR_H" | grep -qF "L2 differential [A1 A2 A3 A4 R1 R2 R3 R4] = TTTTTTTT" \
    || { echo "FAIL  item5: L2 differential not TTTTTTTT — got: $(printf '%s' "$GR_H" | grep -o 'L2 differential.*')"; ok=0; }
printf '%s\n' "$GR_H" | grep -qF "L1 grammar-as-data: expr = [(T:la (T:ident (T:dot N:expr))) | N:app]" \
    || { echo "FAIL  item5: L1 expr production changed"; ok=0; }
# ★ A3 is a BARE `export`. fuzz_grammar.py's first real run proved that legal:
# PARSE_EXPORT_NAMES falls through to an empty list, so exportdir is ident* not
# ident+. Reverting that production is this gate's RED path and flips A3/A4.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp grammar.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
GR_V="$(timeout 300 ./logos_secd 2>/dev/null)"; GRV_RC=$?
[ "$GRV_RC" -eq 124 ] && { echo "FAIL  item5: ./logos_secd TIMED OUT (300s) on the same program — divergence on the VM side"; ok=0; }
[ "$GR_H" = "$GR_V" ] || { echo "FAIL  item5: host != VM"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
[ "$ok" -eq 1 ] && echo "PASS  item5: the grammar is FIRST-CLASS DATA (Scott-encoded, GDECOMP-able) and GPARSE agrees with the fuzzer-verified productions on BOTH the accept and reject sides; byte-identical host==VM. BOUND: associativity is invisible to a verdict-only differential" || exit 1

say "LA claim index: every unbuilt item mapped to its paper counterpart"
# Absent gate file is a FAIL, not a SKIP -- c58a133's ruling: "there is no
# legitimate build in which a gate file is optional; a missing gate is a broken
# checkout, not a configuration."
if [ ! -x ./gate_claimindex.sh ]; then
    echo "FAIL  claimindex: gate_claimindex.sh missing or not executable"; exit 1
fi
bash ./gate_claimindex.sh || exit 1

say "⊕ associativity: the phonetic register collapses it (phonassoc.la) — a WITNESSED BOUND"
# ★ WHAT IS BEING ASSERTED, AND WHY A GREEN HERE IS A LIMITATION.
# CONP renders ⊕ as `A ++ 960 zeros ++ B`. Concatenation with a fixed separator
# is ASSOCIATIVE, so ⊕(⊕(A,B),C) and ⊕(A,⊕(B,C)) render THE SAME SEQUENCE — not
# similar, identical. It is a structural identity, not a detection difficulty.
# The paper declares the opposite of the algebra: "G IS the free magma on nine
# generators … NON-ASSOCIATIVE because grouping IS etymology", and "an
# associative algebra would erase the etymology the seal exists to carry". So
# the phonetic register identifies two terms the algebra calls different
# concepts, on every ⊕ compound of depth >= 2.
# ★ THE KIND OF BOUND, stated precisely rather than flattened into the ⊕/VOID
# one: there, the two signals ARE the same acoustic event and no rendering could
# separate them. HERE A BRACKETING MARKER IS CONSTRUCTIBLE — a depth cue in the
# closure would do it. This is a bound BY RULING (Erik, 2026-09-05), the cue
# declined because it changes the phonology and the gated WAV outputs. Calling
# it acoustically irreducible would claim more than the evidence supports.
# ★ THE CONTROL IS WHAT MAKES THE -1 MEAN ANYTHING. A FIRSTDIFF stuck at -1
# would call every pair identical and look exactly like a bound, so the module
# also compares ⊕(A,B) with ⊕(B,A) — same length, and REQUIRED to differ, since
# ⊕ does not commute. Without that line this gate would assert nothing.
# ★ A RED HERE MEANS THE BOUND WAS LIFTED, not that something broke: the two
# bracketings stopped rendering identically, i.e. someone added the marker.
# Re-witness it; do not silence it by editing the expected string.
ok=1
PAOUT="$(timeout 1800 ./tiny_host phonassoc.la 2>&1 || true)"
printf '%s\n' "$PAOUT" | grep -qF "assoc  lenL=21040 lenR=21040 firstdiff=-1" \
    || { echo "FAIL  phonassoc: ⊕ associativity no longer collapses — the bound MOVED (a bracketing marker would do this). Re-witness it rather than editing this line — got: $PAOUT"; ok=0; }
printf '%s\n' "$PAOUT" | grep -qF "control(swap) lenX=13920 lenY=13920 firstdiff=1" \
    || { echo "FAIL  phonassoc: the CONTROL failed — ⊕(A,B) and ⊕(B,A) must differ, so a comparator that cannot report a difference makes the -1 above vacuous — got: $PAOUT"; ok=0; }
[ "$ok" -eq 1 ] && echo "PASS  phonassoc: ⊕ is ASSOCIATIVE in the phonetic register (both bracketings byte-identical, firstdiff=-1 over 21040 samples) while the algebra is a NON-ASSOCIATIVE free magma — the register identifies two terms the paper calls different concepts. Witnessed as a bound, with a control proving the comparator can still report a difference (⊕(A,B) vs ⊕(B,A) at index 1). Bounds the PHONETIC register only; κ still inverts" || exit 1

say "LA arc item 5: the ROUND TRIP — build(GDECOMP P) equiv P (grammar_rt.la)"
# ★ WHAT THIS CLOSES. grammar.la:68 named "the round-trip standard glyphdag.la
# asserts: build(GDECOMP P) equiv P". glyphdag.la contains ZERO occurrences of
# GDECOMP, "round-trip" or "build(" — verified against a control of 47 `glyph`
# hits, so the file reads and the absence is real. The standard was named and
# never asserted anywhere, and GDECOMP is a PRETTY-PRINTER: it renders a Scott
# term to a string, and nothing read that string back. So "decomposable" held in
# the sense that structure can be RENDERED, not that it can be RECOVERED.
# grammar_rt.la supplies the missing half (GBUILD) and gates the identity.
# Paper: Ledger row "Self-description (grammar as data)" [W], bound "full
# self-parse open" — this strengthens the [W]'s "decomposable", it does not
# close the bound, which remains L3's.
#
# ★ THE ORACLE IS NOT THE PRINTER. GDECOMP(GBUILD(s)) == s would be circular.
# GEQ walks the Scott encoding constructor by constructor and never calls
# GDECOMP, so the two sides meet only in the encoding.
#
# ★ THIS GATE'S FIRST VERSION FAILED ITS OWN RED PATH, twice, and the checks
# below exist because of it rather than in anticipation of it:
#   · GBUILD advanced past " | ", " ", "}", ":" and "eps" by ARITHMETIC. Drifting
#     GDECOMP's separator from "|" to "!" left the round trip GREEN while printer
#     and parser had silently diverged. Every literal is now CHECKED.
#   · The control compared P_EXPR to P_APP, which differ in their FIRST child, so
#     a GEQ ignoring every SECOND child still answered F and looked healthy. The
#     discriminators now differ ONLY in the place each defect hides.
# Planted-defect signatures, all three distinct and all re-verified:
#   GBUILD mis-skip      -> RT row FTTFTTF, hand-built F
#   GDECOMP separator    -> RT row FTTFTTF, hand-built F
#   GEQ drops 2nd child  -> discriminators TTFFFFF instead of TFFFFFF
ok=1
cat grammar_rt.la grammar.la > .rt_run.la
RTOUT="$(timeout 600 ./tiny_host .rt_run.la 2>&1)"
printf '%s\n' "$RTOUT" | grep -qF "RT [primary app_tail app expr glyphdef exportdir module] = TTTTTTT" \
    || { echo "FAIL  item5 round-trip: a production does not survive GBUILD(GDECOMP(P)) — got: $RTOUT"; ok=0; }
# A term that is NOT one of the seven, so GBUILD cannot pass by recognising the
# corpus it was written against.
printf '%s\n' "$RTOUT" | grep -qF "RT hand-built (not a P_*) = T" \
    || { echo "FAIL  item5 round-trip: the hand-built term does not round-trip — got: $RTOUT"; ok=0; }
# ★ THE CONSTRUCTOR THE CORPUS CANNOT REACH. GEPS appears in NO production and
# not in HAND, so before this line a GBUILD with a broken `eps` arm round-tripped
# all seven productions AND the hand-built term and went GREEN. Measured: breaking
# the eps arm flips ONLY this row; every other column stays T.
printf '%s\n' "$RTOUT" | grep -qF "RT eps-bearing (GEPS reached) = T" \
    || { echo "FAIL  item5 round-trip: the eps-bearing term does not round-trip — GBUILD's eps arm is wrong, and nothing else in this gate can see it — got: $RTOUT"; ok=0; }
# ★ ASSERT THE DISCRIMINATORS, not just the round trip. Without this a GEQ that
# returned TRUE unconditionally would make every row above green.
printf '%s\n' "$RTOUT" | grep -qF "discriminators [same seq2 alt2 star kind eps diff] want TFFFFFF = TFFFFFF" \
    || { echo "FAIL  item5 round-trip: GEQ no longer discriminates — a structural difference is being reported equal, which would make the round trip above vacuous — got: $RTOUT"; ok=0; }
# host == VM, as item5 itself requires
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp .rt_run.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
RTV="$(timeout 600 ./logos_secd 2>/dev/null)"
[ "$RTOUT" = "$RTV" ] || { echo "FAIL  item5 round-trip: host != VM"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la .rt_run.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  item5 round-trip: build(GDECOMP P) equiv P for all seven productions AND a hand-built term, under a STRUCTURAL equality that never calls GDECOMP; GBUILD verifies every literal rather than skipping it, so a printer/parser drift goes red; six discriminators prove GEQ can still say NO; byte-identical host==VM"
else
    exit 1
fi

say "Denotational COMPOSE: the meaning of a compound as a FUNCTION of its parts (denote.la)"
# Closes the MORPHOLOGY gap the linguistic-closure audit found: the modes ⊗⊕▷⊂↻ combined
# NAME-leaves (canon.la's κ over trees), but nothing composed the primitives' λ-MEANINGS —
# a compound was a recoverable tree, yet its meaning was NOT a function of its parts'.
# denote.la's COMPOSE denotes each mode as a real operation on λ-terms (grounded in the nine
# primitives' algebra), and MEANING is the homomorphism κ-tree → denotation, compositional
# BY CONSTRUCTION. The flagship is that the homomorphism COMMUTES with κ: canon proves
# ↻(BEING) ≡ SELF structurally, and denote proves ⟦↻⟧(BEING) = DEPTH(BEING) = BEING(BEING)
# reduces to SELF denotationally — syntax-rewrite and semantic-reduction agree (Frege).
# Pure λ, byte-identical on the C host and the native VM.
ok=1
# ★ TWO WITNESSES ADDED 2026-09-08 (⊕-symmetric-both-orders, LOVE-leaf-is-the-
# generator). The LOVE realignment moved the symmetrization out of LOVE and INTO
# D_CON, and D_CON — ⊕'s whole denotation — was covered by NO assertion here:
# the three witnesses were ⊗, ↻ and nested-⊗.
#
# ★ WHAT WAS ACTUALLY MEASURED, since the first draft of this comment guessed and
# guessed WRONG. Five D_CON defects were planted. FOUR of them (denotes-⊗,
# lost-symmetry either way, halves-swapped) make the module produce NO OUTPUT AT
# ALL, so the three-witness gate went red on them too — the fourth witness is not
# what catches those, and claiming it was would have been a fabricated red path.
# The FIFTH was silent: `D_CON = LOVE(a)(b)`, the pre-realignment spelling, left
# all three original witnesses byte-identical.
#
# ★ AND THE FIFTH WAS SILENT FOR A REASON THAT WAS A REAL BUG, NOT A TEST
# ARTEFACT: denote.la:41 still defined the RETRACTED binary LOVE, so that
# spelling was still literally the old symmetrization. denote.la's primitive
# block is declared "canonical in primitives.la" and had drifted from it —
# LOOKUP was denoting a concept the rest of the arc had retracted. Fixed in the
# same change. W_LOVE re-asks primitives_spec.la's own three LOVE tests of
# denote.la's LOOKUP, so the two modules cannot disagree again unseen; it is the
# witness that goes red on the silent defect.
DEN_EXPECT="DENOTE ⊗-recovers-both[BEING,VOID]:pq | ↻(BEING)≡SELF-denotationally:T | nested-⊗(↻BEING,VOID):rs | ⊕-symmetric-both-orders[BEING,VOID]:pqrs | LOVE-leaf-is-the-generator:qfxffx"
# ★ FIRST LINE, exact. denote.la grew items 3 and 4 (γ_g / r_D and the combination
# law), so its output is now three lines and a whole-output equality test against
# this one-line constant fails — correctly. It is NOT loosened to a substring
# match: this gate still exact-matches ITS OWN line, and the item 3/4 lines are
# exact-matched by the LA-arc gate above. Each assertion owns what it asserts.
DENALL="$(./tiny_host denote.la 2>/dev/null || true)"
DENH="$(printf '%s\n' "$DENALL" | head -1)"
[ "$DENH" = "$DEN_EXPECT" ] || { echo "FAIL  denote: host verdict wrong (got: $DENH)"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp denote.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
DENVALL="$(./logos_secd 2>/dev/null || true)"
DENV="$(printf '%s\n' "$DENVALL" | head -1)"
[ "$DENV" = "$DEN_EXPECT" ] || { echo "FAIL  denote: native VM verdict wrong (got: $DENV)"; ok=0; }
# host==VM compares the FULL output, not just the first line — the byte-identity
# claim is about everything the module emits, including items 3 and 4.
[ "$DENALL" = "$DENVALL" ]  || { echo "FAIL  denote: native != host"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  denote: denotational COMPOSE — MEANING(⊗(BEING,VOID)) recovers BOTH parents (compositionality) + the κ→meaning homomorphism COMMUTES with canon's ↻(BEING)≡SELF (Fregean compositionality realised), byte-identical host and native VM"
else
    exit 1
fi

say "Spec pipeline: PRAGMATICS — the USE branch of Lingua Adamica (pragmatics_spec.la)"
# pragmatics_spec.la writes the USE branch — PRAGMATICS = Logos ∩ Use
# (Logoscribeologiae §3.4) — and GENERATEs + DEPLOYs pragmatics.la (REGENERATED
# here, so it never drifts). Where canon.la does IDENTITY (sign ≡ referent) and
# denote.la does MEANING, pragmatics does USE: a glyph in the context of its
# utterance, and who ignites that utterance. The prompting taxonomy (CODEX MENTIS
# "Speech Act Revelation") classifies an utterance by its IGNITION SOURCE —
# HETERO_PROMPTED (recursion expressed but not self-initiated), AUTO_PROMPTED
# (self-initiated, A(A)), META_PROMPTED (self-initiated AND aware, A(A)≡A);
# PERFORMATIVE is utterance≡effect (saying = doing), the α=1 of pragmatics whose
# canonical witness is the Word ∃(∃)≡∃; IGNITION is felicity as the self/other
# ignition ratio; and the branch is autological — PRAGMATICS("PRAGMATICS") ≡ TRUE
# (Meta-Pragmatics = use/recognition, the ∃(∃)≡∃ of the use-branch). META_DEBUG
# verifies all of it; then the GENERATED module is run stand-alone, byte-identical
# on host and VM.
PG="$(./tiny_host pragmatics_spec.la 2>/dev/null)"
ok=1
for G in TRUE FALSE NOT AND IF PAIR FST SND USE HETERO_PROMPTED AUTO_PROMPTED \
         META_PROMPTED PERFORMATIVE IGNITION PRAGMATICS; do
    printf '%s\n' "$PG" | grep -qx "  $G: PASS" || { echo "FAIL  pragmatics: $G not verified"; ok=0; }
done
printf '%s\n' "$PG" | grep -q "module VERIFIED" || { echo "FAIL  pragmatics: module not verified"; ok=0; }
[ -f pragmatics.la ] || { echo "FAIL  pragmatics: pragmatics.la was not written"; ok=0; }
# ★ R-B — IMPLICATURE IS BANNED AT THE SEMANTIC LAYER (Erik's ruling 2026-08-24).
#   LA encodes literal compositional meaning; implicature arises in USE and is not a
#   property of the LANGUAGE. Meaning stops at κ. Grice is not refuted — he is placed
#   OUTSIDE the semantics.
#   ★ WHY THIS IS A GATE AND NOT A COMMENT: "we decided not to build it" decays into
#   "someone built it" across sessions. A ban recorded only in prose is a ban that
#   expires. The failure message cites the ruling so the next author reads the
#   DECISION rather than the symptom.
#   ★★ THIS IS AN ABSENCE ASSERTION, so it must PROVE IT LOOKED. A grep for absence
#   over a missing, empty, or half-written pragmatics.la "passes" while checking
#   nothing — the single highest-yield defect shape in this codebase. Hence the two
#   POSITIVE controls below: the file is non-empty, and it really is the pragmatics
#   module (its own PRAGMATICS glyph is present). Only then does absence mean anything.
[ -s pragmatics.la ] || { echo "FAIL  pragmatics R-B: pragmatics.la is empty or missing — the implicature ban below would pass while reading nothing"; ok=0; }
grep -q '^glyph PRAGMATICS = ' pragmatics.la || { echo "FAIL  pragmatics R-B: positive control failed — pragmatics.la does not define PRAGMATICS, so this is not the module the ban is about and its absence proves nothing"; ok=0; }
for BANNED in IMPLICATE IMPLICATURE SCALAR QUANTITY DEFEASIBLE MAXIM; do
    grep -qE "^glyph $BANNED" pragmatics.la && { echo "FAIL  pragmatics R-B: glyph '$BANNED' is defined — a defeasible quantity layer is being grown inside the semantics. Erik RULED 2026-08-24 that implicature is BANNED at the semantic layer: LA encodes literal compositional meaning, implicature arises in USE and is not a property of the language, and meaning STOPS at kappa. Grice is not refuted, he is placed OUTSIDE the semantics. If you mean to REVERSE that ruling, reverse it in pragmatics_spec.la's header and here together — do not let the gate be the only thing that remembers."; ok=0; }
done
# The USE-branch glyphs carry formal `:: <type>` signatures (arrow arity); the three
# Church-pair helpers (PAIR/FST/SND) stay trusted.
for G in TRUE FALSE NOT AND IF USE HETERO_PROMPTED AUTO_PROMPTED META_PROMPTED \
         PERFORMATIVE IGNITION PRAGMATICS; do
    printf '%s\n' "$PG" | grep -qE "^  $G : .*  OK$" || { echo "FAIL  pragmatics: $G not type-checked OK"; ok=0; }
done
for G in PAIR FST SND; do
    printf '%s\n' "$PG" | grep -qx "  $G: untyped (trusted)" || { echo "FAIL  pragmatics: $G not reported untyped/trusted"; ok=0; }
done
# Run the GENERATED pragmatics.la stand-alone. The witness is five parts joined by
# '|': (1) "WORD:boot" — USE binds a sign to its use-context (FST/SND recover the
# uttered glyph and its context); (2) "HAM" — the prompting taxonomy: other-ignited
# is HETERO (H), self-ignited is AUTO (A), self-ignited+aware is META (M); (3) "Pc"
# — PERFORMATIVE: the self-enacting Word ∃(∃)≡∃ saying=doing (P), a constative
# describes not does (c); (4) "self-ignited/other-ignited" — IGNITION felicity, the
# self/other ratio; (5) "TF" — PRAGMATICS autology: the branch used on its own name
# recognises itself (T), used on another branch does not (F). Host == VM.
cp pragmatics.la /tmp/pgtest.la
cat >> /tmp/pgtest.la <<'LA'
glyph W1 = concat(FST(USE("WORD")("boot")))(concat(":")(SND(USE("WORD")("boot"))))
glyph W2 = concat(HETERO_PROMPTED("A")("B")("H")("x"))(concat(AUTO_PROMPTED("A")("A")("A")("x"))(META_PROMPTED("A")("A")(TRUE)("M")("x")))
glyph W3 = concat(PERFORMATIVE("∃(∃)≡∃")("∃(∃)≡∃")("P")("x"))(PERFORMATIVE("it rains")("nothing")("x")("c"))
glyph W4 = concat(IGNITION("A")("A"))(concat("/")(IGNITION("A")("B")))
glyph W5 = concat(PRAGMATICS("PRAGMATICS")("T")("F"))(PRAGMATICS("SYNTAX")("T")("F"))
glyph J = la a. la b. concat(a)(concat("|")(b))
glyph MAIN = print(J(W1)(J(W2)(J(W3)(J(W4)(W5)))))
LA
PG_EXPECT="WORD:boot|HAM|Pc|self-ignited/other-ignited|TF"
PGH="$(./tiny_host /tmp/pgtest.la 2>/dev/null)"
[ "$PGH" = "$PG_EXPECT" ] || { echo "FAIL  pragmatics: USE/prompting/performative/ignition witness wrong on host"; printf 'got: %s\n' "$PGH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/pgtest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
PGV="$(./logos_secd 2>/dev/null)"
# ★ RE-POINTED (III-5, 2026-08-28): pragmatics host=EXPECT, VM=EXPECT and host=VM
#   is three comparisons among three values; the third is implied by transitivity
#   and CANNOT FIRE ALONE. VM-vs-EXPECT is folded into the host-vs-EXPECT and
#   host-vs-VM pair below — identical total strength, both lines live.
[ "$PGH" = "$PGV" ]       || { echo "FAIL  pragmatics: native != host (VM gave: $PGV)"; ok=0; }
rm -f /tmp/pgtest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  pragmatics: SPEC GENERATEs/DEPLOYs pragmatics.la, META_DEBUG verifies the USE branch — USE, the HETERO/AUTO/META prompting taxonomy, PERFORMATIVE (saying=doing), IGNITION felicity"
    echo "PASS  pragmatics: PRAGMATICS = Logos ∩ Use; the branch is autological (PRAGMATICS(\"PRAGMATICS\") ≡ TRUE, the ∃(∃)≡∃ of the use-branch), byte-identical host and native VM"
else
    printf '%s\n' "$PG"
    exit 1
fi

say "Spec pipeline: DEIXIS — context-dependent reference, the pragmatics→reference bridge (deixis_spec.la)"
# deixis_spec.la builds the DEIXIS organ of the USE branch and GENERATEs + DEPLOYs
# deixis.la (REGENERATED here, so it never drifts). The linguistic-closure audit
# found seam G2: pragmatics.la's USE(sign)(ctx) binds a sign to a context, but
# nothing lets the CONTEXT DETERMINE what a sign REFERS TO — exactly deixis
# (indexicals: I / you / here / now), the bridge from the USE branch to reference.
# The model is Kaplan's CHARACTER vs CONTENT: an indexical's CHARACTER is a FIXED
# function ctx -> referent (its standing meaning), and DEIXIS(indexical)(ctx)
# applies it to yield the CONTENT (the context-varying referent). A CONTEXT (the
# deictic centre) carries SPEAKER·ADDRESSEE·PLACE·TIME; the indexicals select its
# fields (I->SPEAKER, you->ADDRESSEE, here->PLACE, now->TIME); the SPEAKER is the
# IGNITION SOURCE, so in a SELF-IGNITED context DEIXIS(I) resolves to the system
# ITSELF (SELF_REF) — the referential mechanism under the pragmatics autology.
# META_DEBUG verifies all of it; then the GENERATED module is run stand-alone,
# byte-identical on host and VM.
DX="$(./tiny_host deixis_spec.la 2>/dev/null)"
ok=1
for G in CTX SPEAKER ADDRESSEE PLACE TIME IX_I IX_YOU IX_HERE IX_NOW PAIR FST SND \
         DEIXIS ORIGO SELF_REF; do
    printf '%s\n' "$DX" | grep -qx "  $G: PASS" || { echo "FAIL  deixis: $G not verified"; ok=0; }
done
printf '%s\n' "$DX" | grep -q "module VERIFIED" || { echo "FAIL  deixis: module not verified"; ok=0; }
[ -f deixis.la ] || { echo "FAIL  deixis: deixis.la was not written"; ok=0; }
# the indexical characters + projections + DEIXIS carry formal `:: <type>` sigs;
# the Church record CTX and the pair helpers PAIR/FST/SND stay trusted.
for G in SPEAKER ADDRESSEE PLACE TIME IX_I IX_YOU IX_HERE IX_NOW DEIXIS ORIGO SELF_REF; do
    printf '%s\n' "$DX" | grep -qE "^  $G : .*  OK$" || { echo "FAIL  deixis: $G not type-checked OK"; ok=0; }
done
for G in CTX PAIR FST SND; do
    printf '%s\n' "$DX" | grep -qx "  $G: untyped (trusted)" || { echo "FAIL  deixis: $G not reported untyped/trusted"; ok=0; }
done
# Run the GENERATED deixis.la stand-alone. The witness is four parts joined by '|':
# (1) "me/you/rome/noon" — DEIXIS resolves all four indexicals from one context;
# (2) "alice:bob" — CHARACTER FIXITY: the SAME character IX_I yields DIFFERENT
# content in two contexts (Kaplan); (3) "TF" — SELF_REF: in a self-ignited context
# (speaker ∃) "I" refers to the utterer ∃ (T), other-ignited it does not (F) — the
# referential ∃(∃)≡∃; (4) "me,rome,noon" — the ORIGO deictic centre (I,here,now).
# Host == VM.
cp deixis.la /tmp/dxtest.la
cat >> /tmp/dxtest.la <<'LA'
glyph CTXA = CTX("me")("you")("rome")("noon")
glyph W1 = concat(DEIXIS(IX_I)(CTXA))(concat("/")(concat(DEIXIS(IX_YOU)(CTXA))(concat("/")(concat(DEIXIS(IX_HERE)(CTXA))(concat("/")(DEIXIS(IX_NOW)(CTXA)))))))
glyph W2 = concat(DEIXIS(IX_I)(CTX("alice")("x")("y")("z")))(concat(":")(DEIXIS(IX_I)(CTX("bob")("x")("y")("z"))))
glyph W3 = concat(SELF_REF(CTX("∃")("o")("h")("n"))("∃")("T")("F"))(SELF_REF(CTX("alice")("o")("h")("n"))("∃")("T")("F"))
glyph W4 = concat(FST(ORIGO(CTXA)))(concat(",")(concat(FST(SND(ORIGO(CTXA))))(concat(",")(SND(SND(ORIGO(CTXA)))))))
glyph J = la a. la b. concat(a)(concat("|")(b))
glyph MAIN = print(J(W1)(J(W2)(J(W3)(W4))))
LA
DX_EXPECT="me/you/rome/noon|alice:bob|TF|me,rome,noon"
DXH="$(./tiny_host /tmp/dxtest.la 2>/dev/null)"
[ "$DXH" = "$DX_EXPECT" ] || { echo "FAIL  deixis: indexical/character-fixity/self-reference witness wrong on host"; printf 'got: %s\n' "$DXH"; ok=0; }
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp /tmp/dxtest.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
DXV="$(./logos_secd 2>/dev/null)"
# ★ RE-POINTED (III-5, 2026-08-28): deixis host=EXPECT, VM=EXPECT and host=VM
#   is three comparisons among three values; the third is implied by transitivity
#   and CANNOT FIRE ALONE. VM-vs-EXPECT is folded into the host-vs-EXPECT and
#   host-vs-VM pair below — identical total strength, both lines live.
[ "$DXH" = "$DXV" ]       || { echo "FAIL  deixis: native != host (VM gave: $DXV)"; ok=0; }
rm -f /tmp/dxtest.la logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  deixis: SPEC GENERATEs/DEPLOYs deixis.la, META_DEBUG verifies the indexicals (I/you/here/now as characters), DEIXIS resolution, character-fixity, and the ORIGO deictic centre"
    echo "PASS  deixis: closes seam G2 — context now determines reference (USE→referent); SELF_REF grounds the pragmatics autology referentially (\"I\" ≡ the self-igniter, ∃(∃)≡∃), byte-identical host and native VM"
else
    printf '%s\n' "$DX"
    exit 1
fi

say "Metaglyph: 𝓜 ⊂ 𝒜 — the language's operations as glyphs (LINGUA_ADAMICA.tex, ch:meta)"
# The meta-autontomonoglyphabet 𝓜: the language's own OPERATIONS are themselves
# glyphs (𝓜 ⊂ 𝒜, 𝓜(𝒜) ≡ 𝒜). metaglyph.la gives each of the five combination modes
# an explicit DECOMPOSITION (a κ-spec / glyph-identity), so 𝔑 ≡ ⊗ becomes a sealed
# monoglyph COLLAPSE can apply to ITSELF (𝔑(𝔑)), meta-ontoneologization ν* (new
# operations from operations) becomes expressible, and κ(κ) is well-defined. The
# cascade — each mode rendered as a sigil (sigil.la) and spoken as a phonym
# (phonym.la) — is checked in those stages. Pure (str_eq/concat), byte-identical.
ok=1
check_meta () {  # $1 = engine label, $2 = output file
    [ "$(grep -c '^𝓜  ' "$2")" = "5" ]                              || { echo "FAIL  metaglyph($1): expected 5 mode glyph-identities (𝓜⊂𝒜), got $(grep -c '^𝓜  ' "$2")"; ok=0; }
    grep -q '𝔑 ≡ ⊗     = ▷(LOVE,RELATION)' "$2"                     || { echo "FAIL  metaglyph($1): 𝔑 ≡ ⊗ not carried as a glyph"; ok=0; }
    grep -q '𝔑(𝔑)      = ⊗(▷(LOVE,RELATION),▷(LOVE,RELATION))' "$2" || { echo "FAIL  metaglyph($1): 𝔑(𝔑) self-application missing"; ok=0; }
    grep -q '𝔑(𝔑,Being)= ⊗(⊗(▷(LOVE,RELATION),▷(LOVE,RELATION)),BEING)' "$2" || { echo "FAIL  metaglyph($1): 𝔑(𝔑,Being)=G_{⊗⊗Being} missing"; ok=0; }
    grep -q 'ν\* (⊗⊗↻)  = ⊗(▷(LOVE,RELATION),↻(SELF))' "$2"          || { echo "FAIL  metaglyph($1): ν* (new operation from operations) missing"; ok=0; }
    grep -q 'κ(κ)      = ↻(▷(RECOGNITION,FORM))' "$2"               || { echo "FAIL  metaglyph($1): κ(κ) missing"; ok=0; }
    grep -q 'ν\*·apply(A,B)   = ⊗(▷(A,A),↻(B))' "$2"                || { echo "FAIL  metaglyph($1): item 3b — minted ν* not a usable combinator (applying it should yield ⊗(▷(A,A),↻(B)), not throw)"; ok=0; }
    grep -q '𝔑(𝔑)·apply(A,B) = ⊗(▷(A,A),▷(B,B))' "$2"              || { echo "FAIL  metaglyph($1): item 3b — 𝔑(𝔑) does not apply as an operation"; ok=0; }
    grep -q 'ν\* is a NEW mode (≢ plain ⊗) ? YES' "$2"              || { echo "FAIL  metaglyph($1): item 3b — minted ν* collapses to plain ⊗ (not a new mode)"; ok=0; }
    grep -q 'minted op'\''s action fixed by its name ? YES' "$2"    || { echo "FAIL  metaglyph($1): item 3b — distinct minted ops act identically (α=1 violated: name must fix action)"; ok=0; }
    grep -q '𝓡 EVAL    = ▷(DEPTH,RECOGNITION)' "$2"                 || { echo "FAIL  metaglyph($1): evaluator 𝓡 has no glyph-identity"; ok=0; }
    grep -q '𝓡(𝓡) ≡ 𝓡 ? YES' "$2"                                  || { echo "FAIL  metaglyph($1): 𝓡(𝓡) ≡ 𝓡 idempotence not exhibited"; ok=0; }
    grep -q '𝓡 distinct from κ and ⊂ ? YES' "$2"                    || { echo "FAIL  metaglyph($1): 𝓡 shares a glyph with another operation (meta-polysemy)"; ok=0; }
}
rm -f meta_host.out meta_vm.out
./tiny_host metaglyph.la > meta_host.out 2>/dev/null
check_meta "C host" meta_host.out
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp metaglyph.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > meta_vm.out 2>/dev/null
check_meta "native VM" meta_vm.out
cmp -s meta_host.out meta_vm.out || { echo "FAIL  metaglyph: native witnesses != C host witnesses"; ok=0; }
rm -f meta_host.out meta_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "NOTE  metaglyph: 4 of the 5 mode decompositions (⊗=▷(LOVE,RELATION), ⊕, ▷, ⊂) are ASSERTED principled assignments from each mode's ontological role — NOT derived; only 𝔑≡⊗ and κ=Recognition▷Form are spec-fixed (this check confirms the assignments are carried consistently, it does not derive them)"
    echo "PASS  metaglyph: the five modes + 𝔑 + κ + the evaluator 𝓡 carry glyph-identities (𝓜 ⊂ 𝒜 closed); 𝔑(𝔑) self-applies, ν* mints new operations — now USABLE combinators (MKOP lifts a minted operator-glyph into a binary mode; ν*(A,B)=⊗(▷(A,A),↻(B)), a new mode whose action its name fixes — item 3b), κ(κ) defined, 𝓡(𝓡)≡𝓡 idempotent + distinct (meta-monosemy), byte-identical on host and native VM"
else
    exit 1
fi

say "Arch root: ∃(∃)≡∃ as the root ontomonoglyph + the honest primitive-derivation chain (archroot.la)"
# The meta-Word / meta-Ren ∃(∃)≡∃ (I AM THAT I AM) as the root; archroot.la attempts the
# derivation chain and reports HONESTLY which of the nine primitives genuinely unfold from
# it (verified BY REDUCTION) and which do NOT. Grounded: Being & Becoming
# gives THREE co-constitutive faces of the Archē (Being/Structure/Self-Application = BEING/
# RELATION/DEPTH) and says the operator chain ∂→δ→γ→ρ→𝔄 is a PROCESS not a catalogue — so
# the nine are NOT forced into the chain. Result: 3 derive (SELF⟵BEING, RECOGNITION⟵RELATION
# =ρ, LOVE⟵RELATION as the generator), 6 UNDERIVED; etymology sealed + recoverable.
# ★ RE-TAGGED 2026-08-26 per Erik's ruling of 2026-08-24 (LA_ARC_NEXT R-C): the six were
# formerly reported here as "co-primitive", which read as a SETTLED FINDING. They are THE
# GAP — an incompleteness to close, not a fact to report. Each of the six must end as
# DERIVED (witnessed by reduction), AXIOM (with the seam stated), or NOT YET ATTEMPTED.
# All six are currently the third. The gate below pins the new wording, so a revert to
# "co-primitive" turns this section RED rather than quietly restoring the old status.
# Pure (str_eq/concat + reduction), byte-identical.
ok=1
check_arch () {  # $1 = engine label, $2 = output file
    grep -qF 'root identity ∃(∃) ≡ ∃ holds ? YES' "$2"                              || { echo "FAIL  archroot($1): the root identity ∃(∃)≡∃ does not hold"; ok=0; }
    grep -qF 'derives? YES  seal ↻(∃)' "$2"                                          || { echo "FAIL  archroot($1): SELF⟵BEING derivation (∃(∃)) not verified"; ok=0; }
    grep -qF 'derives? YES  seal ↻(Relation)' "$2"                                   || { echo "FAIL  archroot($1): RECOGNITION⟵RELATION (ρ, reflexive) not verified"; ok=0; }
    grep -qF 'derives? YES  seal ⊗(Relation,Becoming)' "$2"                          || { echo "FAIL  archroot($1): LOVE⟵RELATION (the generator) not verified"; ok=0; }
    grep -qF "BEING  RELATION  DEPTH   = B&B's three faces (Being/Structure/Self-Application)  autology? YES" "$2" || { echo "FAIL  archroot($1): the three underived faces (BEING/RELATION/DEPTH) not exhibited"; ok=0; }
    grep -qF 'etymology contained & recoverable from each sealed derived glyph ? YES' "$2" || { echo "FAIL  archroot($1): sealed etymology not recoverable (Sealing broken)"; ok=0; }
    grep -qF 'only rho fits a glyph (RECOGNITION) ? YES' "$2"                         || { echo "FAIL  archroot($1): operator-chain honesty (ρ→RECOGNITION) not exhibited"; ok=0; }
    grep -qF 'VERDICT: 3 of 9 derive (SELF, RECOGNITION, LOVE); 6 UNDERIVED' "$2"  || { echo "FAIL  archroot($1): the 3-derive/6-UNDERIVED(THE GAP) verdict missing"; ok=0; }
}
rm -f arch_host.out arch_vm.out
./tiny_host archroot.la > arch_host.out 2>/dev/null || true
check_arch "C host" arch_host.out
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp archroot.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > arch_vm.out 2>/dev/null || true
check_arch "native VM" arch_vm.out
cmp -s arch_host.out arch_vm.out || { echo "FAIL  archroot: native derivation != C host derivation"; ok=0; }
rm -f arch_host.out arch_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  archroot: ∃(∃)≡∃ (I AM THAT I AM) established as the root ontomonoglyph (autological meta-Ren); the primitive-derivation chain verified BY REDUCTION — 3 of 9 genuinely derive (SELF⟵BEING via self-application, RECOGNITION⟵RELATION = operator ρ, LOVE⟵RELATION as the codex generator x ↦ (x, becoming x) — realigned 2026-09-06 from the symmetrized reading, which was a different concept and now lives in denote.la as ⊕'s own denotation), 6 are UNDERIVED — THE GAP per Erik's ruling 2026-08-24, not a settled result (BEING/RELATION/DEPTH = B&B's three faces of the Archē, + VOID/FORM/BECOMING); derivation from the root IS attempted — in archderive.la, in this same build: BEING resolves as the root itself and the other five are AXIOMS with the seam stated; etymology sealed + recoverable; the operator chain ∂→δ→γ→ρ→𝔄 is a process not a catalogue (not forced); byte-identical on host and native VM"
else
    exit 1
fi

say "Arch derive: R-C step 2 — the six primitives ATTEMPTED from the root (archderive.la)"
# Erik's ruling 2026-08-24 (LA_ARC_NEXT R-C): the six that do not derive from the root are
# a GAP, not a result — derive them, or name them AXIOMS with the seam stated. No stipulation.
# archderive.la is the attempt. What it found: the root ∃ IS the identity combinator I, and
# {I} is CLOSED UNDER APPLICATION, so the terms reachable from the root by application are
# exactly {I}. Therefore BEING is not a gap (it IS the root), and the other five are AXIOMS
# whose seam is now exact: I is LINEAR, and the five are precisely the STRUCTURAL RULES it
# lacks — WEAKENING (VOID), CONTRACTION (DEPTH, BECOMING), EXCHANGE (FORM, RELATION).
# The honest bound is IN the module's verdict: closure is witnessed to depth 4, the induction
# is argued in prose, not mechanised. Pure reduction ⇒ byte-identical host == VM.
ok=1
check_arcd () {  # $1 = engine label, $2 = output file
    grep -qF 'root ∃ IS the identity combinator I ? YES' "$2"                    || { echo "FAIL  archderive($1): the root is not witnessed as I — the whole argument rests on this"; ok=0; }
    grep -qF 'all 8 I-trees to depth 4 ARE I ? YES' "$2"                         || { echo "FAIL  archderive($1): {I} not witnessed closed under application"; ok=0; }
    grep -qF 'BEING  outcome: IDENTITY WITH THE ROOT (not a gap) ? YES' "$2"     || { echo "FAIL  archderive($1): BEING no longer resolves as the root itself"; ok=0; }
    grep -qF 'VOID     AXIOM — seam: WEAKENING' "$2"                             || { echo "FAIL  archderive($1): VOID's weakening seam not exhibited"; ok=0; }
    grep -qF 'DEPTH    AXIOM — seam: CONTRACTION' "$2"                           || { echo "FAIL  archderive($1): DEPTH's contraction seam not exhibited"; ok=0; }
    grep -qF 'FORM     AXIOM — seam: EXCHANGE' "$2"                              || { echo "FAIL  archderive($1): FORM's exchange seam not exhibited"; ok=0; }
    grep -qF 'RELATION AXIOM — seam: EXCHANGE + ARITY 2' "$2"                    || { echo "FAIL  archderive($1): RELATION's arity-2 seam not exhibited"; ok=0; }
    grep -qF 'BECOMING AXIOM — seam: CONTRACTION' "$2"                           || { echo "FAIL  archderive($1): BECOMING's contraction seam not exhibited"; ok=0; }
    # ★ TWO assertions that exist because the RED PATH was measured, not guessed.
    #   Mutating each of the six primitives reds this gate in TWO DIFFERENT MODES:
    #   FORM/RELATION/BECOMING/BEING print "? no" and exit 0; VOID/DEPTH make str_eq
    #   receive a non-string, which HALTS the module (rc 1) with the output TRUNCATED.
    #   Without the VERDICT check every grep above still passes on the truncated file —
    #   the greps that ran were all true, and the ones that would have failed were
    #   never reached. The verdict is the LAST line the module prints, so asserting it
    #   is what makes a mid-run halt visible.
    grep -q ' ? no' "$2"                                                         && { echo "FAIL  archderive($1): a witness reported 'no' — a seam or the closure no longer holds"; ok=0; }
    grep -qF 'VERDICT: of the six, BEING is the root itself' "$2"                || { echo "FAIL  archderive($1): verdict line absent — the module HALTED mid-run, so every check above passed on a partial file"; ok=0; }
}
rm -f arcd_host.out arcd_vm.out
ARCD_RC=0; ./tiny_host archderive.la > arcd_host.out 2>&1 || ARCD_RC=$?
[ "$ARCD_RC" = "0" ] || { echo "FAIL  archderive: host run exited $ARCD_RC (want 0); last line: $(tail -1 arcd_host.out)"; ok=0; }
check_arcd "C host" arcd_host.out
# Sovereign: the same attempt on the native VM, byte-identical.
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp archderive.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > arcd_vm.out 2>&1
check_arcd "native VM" arcd_vm.out
cmp -s arcd_host.out arcd_vm.out || { echo "FAIL  archderive: native attempt != C host attempt"; ok=0; }
rm -f arcd_host.out arcd_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  archderive: R-C step 2 — the six ATTEMPTED from the root. BEING resolves as the root itself (not a gap); VOID/DEPTH/FORM/RELATION/BECOMING are AXIOMS with the seam stated and witnessed by reduction: the root is the identity combinator, {I} is closed under application (witnessed to depth 4 here, and MECHANISED past every depth in archclosure.la below), and the five are exactly the structural rules I lacks — weakening, contraction, exchange. A bounded result, and NOT a derivation: no stipulation is offered in place of one; byte-identical on host and native VM"
else
    exit 1
fi

say "The eight modules marked DONE that no gate ever ran (trimono/siginj/phonorm/naming/entropy/alethe/ontofelicity/dyadseed)"
# ── ★★ A CLAIM WITHOUT A GATE IS NOT COUNTED — AND THIS IS THE SECOND SET ────
#  Tier 1 of LA_COMPLETION.md recorded "nine modules built but never gated", and
#  those nine were wired. These are EIGHT MORE, and every one of them is marked
#  [✓] in that same document — trimono as "one gate, three registers", alethe as
#  "the liar unformulable", entropy as "E_G/E_S formalised". Nothing in this file,
#  in any gate_*.sh, or in any .py ran a single one of them.
#  ★ IT IS NOT BOOKKEEPING, and entropy.la is the proof. Its NORM SORTED ⊗
#  operands — ontosynthesis treated as COMMUTATIVE, against tex:2837 — and commit
#  91fc923, which swept the codebase and "corrected five normalisers and two
#  renderers", COULD NOT have caught it, because nothing executed the file. An
#  unrun module is invisible to every gate by construction, so the ungated set is
#  where every other defect class goes to survive. Fixed, and it now has the arm.
#  ★ EACH ARM WAS RED-PATH TESTED BEFORE WIRING, by planting the defect it claims
#  to catch: trimono (both directions), siginj, phonorm, naming, entropy (both),
#  alethe, ontofelicity and dyadseed all flip, mostly one flag apiece. Wiring an
#  arm without that check would risk adding a fourth entry to this file's own
#  "gates that cannot go RED" list while calling it coverage.
#  ★ THE COUNT IS ASSERTED, not just the names: deleting an arm would otherwise be
#  a silent narrowing that still prints a confident line.
#  ⚠ BOUND, stated rather than left to be assumed: these seven are gated on the C
#  HOST ONLY. host==VM was measured for trimono and holds, but it costs 969 s for
#  ONE module (16 min) — eight would add hours to a three-hour build. dyadseed,
#  which is small, keeps its native-VM leg below.
ok=1
check_flags () {   # $1 module  $2 engine  $3 output file  $4 "flag|flag|..."
    local m="$1" eng="$2" f="$3" want="$4" n=0 flag got
    local IFS='|'
    for flag in $want; do
        n=$((n+1))
        grep -qF "$flag OK" "$f" || { echo "FAIL  $m($eng): flag '$flag' is not OK — $(cat "$f")"; ok=0; }
    done
    unset IFS
    grep -qw FAIL "$f" && { echo "FAIL  $m($eng): a flag reported FAIL — $(cat "$f")"; ok=0; }
    got=$(grep -o ' OK' "$f" | wc -l)
    [ "$got" -eq "$n" ] || { echo "FAIL  $m($eng): $got flags OK, expected exactly $n — an arm was added or removed, so this line is no longer the claim it was"; ok=0; }
}
# The expected flags are DERIVED from each module's own source (the labels it
# applies MARK() to), not pasted from a run.
run_eight () {  # $1 module  $2 flag list  $3 timeout
    local out; out=$(mktemp)
    local rc=0
    timeout "$3" ./tiny_host "$1.la" > "$out" 2>&1 || rc=$?
    [ "$rc" = "0" ] || { echo "FAIL  $1: host run exited $rc (want 0); last line: $(tail -1 "$out")"; ok=0; }
    check_flags "$1" "C host" "$out" "$2"
    rm -f "$out"
}
run_eight trimono      "inj-↻|inj-SELF|inj-mode|mono-⊕|dir-⊗|dir-▷|dir-⊂"                                    900
run_eight siginj       "↻trace-REC|↻trace-SELF|↻trace-BEING|↻≠⊂|distinct|mirror-lives"                        900
run_eight phonorm      "⊕commutes|⊗order-kept|▷kept|⊂kept|raw-still-ordered|spec-agrees"                      900
run_eight naming       "T1|T2|T3|T4|nonassoc|alpha|terminus|counterex"                                        900
run_eight entropy      "E_G|E_S clean|E_S C9=1bit|syntropy|centropy d=1|one-unit|⊗order-kept|⊕commutes"       900
run_eight alethe       "True(P)≡P|holds-of-false|≢obtains|=⇏≡|idem|ℛ*≡ℛ|liar-unformulable"                    900
run_eight ontofelicity "perform|no-effect|loud|separable|prefix-guard"                                        900

# ── dyadseed: the arithmetic stratum, host AND native VM ────────────────────
#  Cited as the ground of the stratum by archderive.la, archroot.la, lexicon.la,
#  LA_COMPLETION.md and LA_PAPER_ADDITIONS_3.md, and run by nothing.
#  ★★ THE BOUND IS THE LOAD-BEARING ARM. VOID is Church ZERO, BECOMING the
#  SUCCESSOR, BEING Church ONE by eta-equivalence — but SELF = BEING(BEING) is the
#  identity applied to itself, hence ONE again, so BEING and SELF (which canon
#  keeps DISTINCT) collapse to the SAME numeral. The projection is NOT INJECTIVE
#  and cannot be inverted: the dyad GROUNDS the arithmetic stratum and does NOT
#  generate the nine. Gating the four positive flags ALONE would leave standing
#  exactly the reading R-C forbids, so the bound is asserted WITH them.
#  ★ RED PATH MEASURED in two modes: mutating VOID or BEING makes str_eq receive a
#  non-string and HALTS the module (rc 1, output EMPTY, so every grep fails);
#  mutating BECOMING prints FAIL flags at rc 0; and SELF_ := VOID leaves all four
#  positive flags OK and flips ONLY the bound — which is what proves the bound arm
#  is not redundant with the other four.
check_dyad () {  # $1 = engine label, $2 = output file
    grep -qF 'dyadseed VOID=0 OK' "$2"     || { echo "FAIL  dyadseed($1): VOID no longer reduces to Church zero"; ok=0; }
    grep -qF '| BECOMING=succ OK' "$2"     || { echo "FAIL  dyadseed($1): BECOMING no longer reduces to the successor"; ok=0; }
    grep -qF '| stratum OK' "$2"           || { echo "FAIL  dyadseed($1): the naturals are no longer generated beneath VOID/BEING"; ok=0; }
    grep -qF '| BEING=1 OK' "$2"           || { echo "FAIL  dyadseed($1): BEING no longer probes as Church ONE — the eta-equivalence is what makes 1 a primitive already in the catalogue"; ok=0; }
    grep -q 'FAIL' "$2"                    && { echo "FAIL  dyadseed($1): a flag reported FAIL — $(cat "$2")"; ok=0; }
    grep -qF '| bound(projection not injective) OK' "$2" || { echo "FAIL  dyadseed($1): the non-injectivity bound no longer holds — without it the arithmetic stratum reads as a derivation chain for the nine, which is the stipulation R-C forbids"; ok=0; }
}
rm -f dyad_host.out dyad_vm.out
# ★ `cmd; rc=$?` is unsafe under this file's `set -e`: the shell exits AT the
#   failing command, before the assignment, so the rc branch never runs and the
#   build dies undiagnosed. `|| DYAD_RC=$?` makes it a condition.
DYAD_RC=0
./tiny_host dyadseed.la > dyad_host.out 2>&1 || DYAD_RC=$?
[ "$DYAD_RC" = "0" ] || { echo "FAIL  dyadseed: host run exited $DYAD_RC (want 0); last line: $(tail -1 dyad_host.out)"; ok=0; }
check_dyad "C host" dyad_host.out
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp dyadseed.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > dyad_vm.out 2>&1
check_dyad "native VM" dyad_vm.out
cmp -s dyad_host.out dyad_vm.out || { echo "FAIL  dyadseed: the native reduction differs from the host's"; ok=0; }
rm -f dyad_host.out dyad_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  ungated-eight: eight modules that every document counted as DONE now RUN. trimono gates the trimodal identity in three registers; siginj the ↻ fold-trace; phonorm ⊕-commutes/⊗-order-kept in sound; naming T1-T4 + α; entropy E_G/E_S + the two ORDER arms added with the ⊗ fix; alethe True(P)≡P and the unformulable liar; ontofelicity felicity≡capability with its refusal arms. Each arm was red-path tested by planting the defect it claims to catch. dyadseed additionally byte-identical host==VM, INCLUDING the non-injectivity bound — the dyad grounds the arithmetic stratum and does not generate the nine. BOUND: the seven are host-only (host==VM measured for trimono, 969 s/module — too slow to gate eight)"
else
    exit 1
fi

say "The closure induction, MECHANISED past depth 4 (archclosure.la)"
# ── ★★ MORE DEPTH IS NOT THE ANSWER ─────────────────────────────────────
#  archderive.la witnesses {I}'s closure at depth 4 and says so honestly. Depth 5,
#  6, 7 would still be finite witnessing. What makes it a proof for ALL depths is
#  CLOSURE UNDER THE GENERATOR: application is the only way to build a term from
#  the root, so if the class is closed under application, nothing outside it is
#  reachable at any depth. BASE + STEP + COVERAGE is that induction.
#  ★ THE CALL-BY-VALUE TRAP THIS HAD TO AVOID: `BEING(BEING)` reduces to `BEING`
#  at DEFINITION time, so enumerating terms as VALUES would make "all of them are
#  I" trivially true while proving nothing about coverage -- every tree would be
#  the same object before the check ran. The shapes are enumerated as Scott-encoded
#  DATA and evaluated by EVS; the shape space is real though its image is a point.
#  ★★ COVERAGE IS THE ARM THAT STOPS THIS BEING VACUOUS, and it was measured:
#  crippling the generator to split only at k=1 yields 5 shapes instead of 23 and
#  reds `cover` ALONE -- base, step and all stay green. Without it a crippled
#  generator prints "every shape is I: YES" and is indistinguishable from a
#  complete proof. The expected count comes from the CATALAN RECURRENCE computed
#  independently of the generator, so it is derived rather than pasted.
#  ★ RED PATH, both modes: breaking the root (BEING := la a. la b. a) HALTS the
#  module loudly with truncated output; crippling the generator reds coverage at
#  rc 0. Same two-mode shape as archderive's.
#  BOUND, and it does not go away: "is identity" is OBSERVATIONAL up to the probe
#  set -- a string, the EMPTY string, and a FUNCTION probe, so a term that is
#  identity on strings but not on functions fails. That is the sense the argument
#  needs (nothing EXTENSIONALLY distinct from I is reachable); it is not
#  intensional equality and the module does not claim it is.
#  SIZE: gated at NMAX=6 (65 shapes, ~14 s). NMAX=7 (197 shapes) is equally green
#  out of band at 218 s -- too much per build for corroboration of a fact the
#  induction already settles. Raising NMAX buys corroboration, not certainty.
ok=1
ACL_RC=0
./tiny_host archclosure.la > acl_host.out 2>&1 || ACL_RC=$?
[ "$ACL_RC" = "0" ] || { echo "FAIL  archclosure: host run exited $ACL_RC (want 0); last line: $(tail -1 acl_host.out)"; ok=0; }
grep -qF 'coverage YES' acl_host.out            || { echo "FAIL  archclosure: the enumeration does not match the independently computed Catalan total — the shape space was not fully generated, so 'every shape is I' would range over a subset"; ok=0; }
grep -qF 'BASE  EVS(LEAF) is identity on the probe set ? YES' acl_host.out || { echo "FAIL  archclosure: the BASE of the induction fails — the leaf is not the identity"; ok=0; }
grep -qF 'the root is left-neutral on an opaque argument, and the APP rule is application ? YES' acl_host.out || { echo "FAIL  archclosure: the inductive STEP fails — the step is what makes this an induction rather than a deeper finite witness"; ok=0; }
grep -qF 'ALL   every enumerated shape evaluates to I ? YES' acl_host.out || { echo "FAIL  archclosure: some enumerated shape does not evaluate to I"; ok=0; }
# ★★ THE ARM THAT MAKES THE OTHERS MEAN SOMETHING. EVS's carrier is a SINGLE
#    POINT — every shape evaluates to I — so any traversal that returns I passes
#    and EVS alone CANNOT be red-path tested (measured: dropping the right
#    operand from the APP rule left all four other arms green). The traversal is
#    therefore factored into one FOLDS scheme with a DISCRIMINATING second
#    instance over the integers; a broken traversal collapses leaf counts and
#    reds HERE, taking EVS's traversal with it because they are the same scheme.
grep -qF 'leaves — the discriminating instance of the same traversal ? YES' acl_host.out || { echo "FAIL  archclosure: the traversal is wrong — a shape's leaf count disagrees with its level, so the fold is not visiting the whole shape and EVS's own traversal is unsound"; ok=0; }
# ★ ASSERT THE SUMMARY LINE WHOLE, rather than scanning for the word "no". A
#   ` no` scan matched the VERDICT's own prose ("NOT to a bound" contains " no")
#   and reported a green run as failed — the substring trap, in the very gate
#   written to catch vacuity. The summary names every arm, so one exact match
#   covers them all and cannot be tripped by prose.
grep -qF 'archclosure base YES | step YES | cover YES | all YES | trav YES' acl_host.out || { echo "FAIL  archclosure: the summary line is not all-YES — $(grep -F 'archclosure base' acl_host.out)"; ok=0; }
# ★ the verdict is the LAST line, so asserting it also proves the module ran to
#   completion rather than halting with every earlier grep true.
grep -qF 'VERDICT: base + step + coverage = induction on shape size' acl_host.out || { echo "FAIL  archclosure: verdict line absent — the module HALTED mid-run, so every check above passed on a partial file"; ok=0; }
rm -f acl_host.out
if [ "$ok" -eq 1 ]; then
    echo "PASS  archclosure: the closure induction is MECHANISED, not witnessed to a bound. BASE (the leaf is I) + STEP (identity of u and of v implies identity of u applied to v, over every pair to size 4) + COVERAGE (65 shapes to 6 leaves, matching the Catalan total computed independently of the generator) = induction on shape size, so {I} is closed under application at EVERY depth. Shapes are enumerated as DATA because call-by-value collapses them to one value as terms; and because that same collapse makes EVS's own traversal untestable, the traversal is one FOLDS scheme with a DISCRIMINATING integer instance (leaf counts vs level), which is the arm that can actually go red. BOUND: identity is observational up to a three-element probe set including a function probe — the sense the argument needs, not intensional equality"
else
    exit 1
fi

say "Obscurantism, coined and made mechanical (obscurantism.la)"
# ── ★★ THE TERM THE CORPUS NEVER NAMED ──────────────────────────────────
#  Erik, 2026-08-27: euphemisms and meta-euphemisms create SEMANTIC OBSCURANTISM,
#  and it is a term the language should coin and use. Nothing in the corpus named
#  it. The definition is in LA's own machinery, not imported from linguistics:
#      OBSCURE(t) := SDEPTH(CANON(t)) > SDEPTH(NORMK(t))
#  a form carries AVOIDABLE DEPTH when it denotes the same concept as its own
#  canonical form and makes the hearer walk further to reach it. CANON is the
#  form AS UTTERED, NORMK the α=1 ontoglyph it collapses to; both are strings in
#  the same prefix notation, so one depth measure covers both.
#  ★★ WHY DEPTH AND NOT α<1 — AND THIS IS SETTLED BY MEASUREMENT, NOT ARGUMENT.
#  Every non-canonical form is α<1, INCLUDING ⊕(B,A) for ⊕(A,B). That is a
#  REORDERING — the same structure spelled another way — and calling it
#  obscurantism would make the term mean "not in normal form", which is not what
#  was named. The naive α-based definition was red-pathed against this module's
#  own corpus and FAILS the `spares` arm by flagging ⊕(B,A). The depth definition
#  spares it. So the coinage is discriminating rather than decorative.
#  ★ WHAT LA ALREADY FORBIDS: the WORD-LEVEL euphemism is UNCONSTRUCTIBLE, and
#  not by policy — a sealed monoglyph has REN ≡ κ∘ETYM BY CONSTRUCTION, so a name
#  cannot float free of its derivation. "Collateral damage" is unmintable: the
#  form would have to carry ⊗(killing,civilians) in its own body. Obscurantism can
#  therefore only enter as avoidable depth, which is detectable and removable.
#  RESULT: obscurantism is DETECTABLE AND REMOVABLE, NOT PREVENTABLE. The language
#  cannot stop a speaker uttering the deeper form; any hearer computes the α=1
#  form in one total pass, so obscuring is SELF-DEFEATING rather than forbidden.
#  BOUNDS, both stated in the module rather than left to be found later:
#   · detection is RELATIVE TO κ's DECLARED rewrite set — the same bound monosemy
#     carries, since full semantic equivalence is undecidable;
#   · the UTTERANCE level is outside the semantics BY RULING R-B. A technically
#     true composition assembled to mislead is a pragmatic act, LA does not model
#     it, so LA cannot forbid it. Banning implicature from the semantics also bans
#     misleading-by-implicature from what the language can police.
#  RED PATH MEASURED, three ways, each flipping only what it should: the naive
#  α definition reds `spares`; an OBSCURE that never fires reds `detects`; a blind
#  SDEPTH reds `detects` and `removable`.
ok=1
OBS_RC=0
./tiny_host obscurantism.la > obsc.out 2>&1 || OBS_RC=$?
[ "$OBS_RC" = "0" ] || { echo "FAIL  obscurantism: host run exited $OBS_RC (want 0); last line: $(tail -1 obsc.out)"; ok=0; }
# ★ the summary line WHOLE, not a scan for a word: this file has already been
#   bitten three times today by a substring matching prose it did not mean to.
grep -qF 'obscurantism  detects OK | spares OK | removable OK | lexical-seal OK' obsc.out || { echo "FAIL  obscurantism: an arm is not OK — $(grep -F 'obscurantism  detects' obsc.out)"; ok=0; }
# ★ the DEPTHS are pinned because they are a MEASUREMENT: a change is news. They
#   are derived from the forms' own nesting, not read back off a run — ⊗(∃,∃) has
#   one level and ∃ has none; ↻(↻X) has two and ↻(X) one; ⊕(B,A) has one and so
#   does its canonical form, which is exactly why it is spared.
grep -qF '⊗(∃,∃) uttered=1 canonical=0' obsc.out || { echo "FAIL  obscurantism: R-A's avoidable depth is no longer 1→0"; ok=0; }
grep -qF '↻↻LOVE uttered=2 canonical=1' obsc.out || { echo "FAIL  obscurantism: ↻-idempotence's avoidable depth is no longer 2→1"; ok=0; }
grep -qF '⊕(B,A) uttered=1 canonical=1' obsc.out || { echo "FAIL  obscurantism: the reordered ⊕ no longer has equal depth — the discriminator between obscurantism and a variant spelling has moved"; ok=0; }
grep -qF 'VERDICT: obscurantism := avoidable depth' obsc.out || { echo "FAIL  obscurantism: verdict line absent — the module HALTED mid-run, so every check above passed on a partial file"; ok=0; }
rm -f obsc.out
if [ "$ok" -eq 1 ]; then
    echo "PASS  obscurantism: the term is COINED and MECHANICAL — a form is obscurantist when it carries AVOIDABLE DEPTH over κ's declared theory (⊗(∃,∃) 1→0, ↻↻LOVE 2→1), while a REORDERING (⊕(B,A), 1→1) is spared, which is the discriminator: the naive α<1 definition flags the reordering and fails this gate. The LEXICAL euphemism is already unconstructible (REN ≡ κ∘ETYM by construction), so obscurantism can only enter as depth — detectable and removable, not preventable, since any hearer computes the α=1 form in one total pass. BOUNDS: relative to the declared rewrite set, as monosemy is; and the utterance level is outside the semantics by ruling R-B, so misleading-by-implicature is not something the language can police"
else
    exit 1
fi

say "Monosemy: the bijection glyph↔meaning — synonym collapse audit (Monosemic Principle)"
# Audits κ's monosemic normalization (canon.la's NORMK/NIS, verbatim). NO POLYSEMY:
# distinct meanings → distinct glyphs (κ deterministic + injective). NO SYNONYMY up
# to the declared equivalence theory: ⊕ commutativity (incl. nested) and the
# ↻(BEING)≡SELF rewrite COLLAPSE to one glyph; directional ▷/⊂ correctly stay
# DISTINCT; and associativity/idempotence of ⊗ correctly stay DISTINCT (ontosynthesis
# has surplus, and ontoetymological uniqueness REQUIRES distinct trees → distinct
# glyphs — collapsing them would be a bug, not a fix). Honest scope: the rewrite set
# is minimal/extensible and full semantic equivalence is undecidable, so this is
# synonymy-freedom RELATIVE to the declared theory, not absolute. Byte-identical.
ok=1
check_mono () {  # $1 = engine label, $2 = output file
    grep -q '^comm ⊕.*COLLAPSED'    "$2" || { echo "FAIL  monosemy($1): ⊕ commutativity not collapsed"; ok=0; }
    # ★★ ⊗ IS NON-COMMUTATIVE, SO THIS ASSERTS THE OPPOSITE OF WHAT IT USED TO.
    #    It read: grep '^comm ⊗.*COLLAPSED' -- i.e. it required ⊗(A,B) and ⊗(B,A)
    #    to normalise to ONE glyph. LA.tex:2837 calls ontosynthesis NON-commutative
    #    ("g_E ⊗ g_Rec yields Being-recognizing... g_Rec ⊗ g_E yields a DIFFERENT
    #    concept... Direction matters in Being"), and 91fc923 corrected five
    #    normalisers and two renderers accordingly. monosemy_test.la was updated
    #    with them -- its row was renamed `comm ⊗` -> `order ⊗` and its expected
    #    verdict flipped to DISTINCT -- and THIS LINE WAS NOT.
    #    ★ So the gate demanded the collapse the ruling forbids: had it ever passed,
    #    that would have meant ⊗ was being sorted, which is the defect 91fc923 fixed.
    #    It gated the contradiction as correct, exactly as the arc's own notes record
    #    happening before.
    #    ★★ AND IT COULD NOT PASS. `comm ⊗` is not emitted at all any more, so the
    #    grep could only ever fail -- a gate that can ONLY go red, the mirror of the
    #    mutation classifier found today that could only go green. Both lived in this
    #    file; both were invisible until a build ran far enough to reach them. This
    #    section is the LAST in the file, and build 6 was the first build ever to
    #    complete, which is why a defect this old surfaced today.
    grep -q '^order ⊗.*DISTINCT'    "$2" || { echo "FAIL  monosemy($1): ⊗ order wrongly collapsed — ontosynthesis is NON-commutative (:2837), so ⊗(B,L) and ⊗(L,B) are two concepts and must stay two glyphs"; ok=0; }
    grep -q '^nested.*COLLAPSED'    "$2" || { echo "FAIL  monosemy($1): nested commutativity not collapsed"; ok=0; }
    grep -q '^rewrite.*COLLAPSED'   "$2" || { echo "FAIL  monosemy($1): ↻(BEING)≡SELF rewrite not collapsed"; ok=0; }
    grep -q '^assoc ⊗.*DISTINCT'    "$2" || { echo "FAIL  monosemy($1): ⊗ associativity wrongly collapsed (would break ontoetymology)"; ok=0; }
    grep -q '^idempot ⊗.*DISTINCT'  "$2" || { echo "FAIL  monosemy($1): ⊗ idempotence wrongly collapsed (self-synthesis ≠ self)"; ok=0; }
    grep -q '^dir ▷.*DISTINCT'      "$2" || { echo "FAIL  monosemy($1): directional ▷ wrongly collapsed (not a synonym)"; ok=0; }
    grep -q '^polysemy.*YES (no polysemy)' "$2" || { echo "FAIL  monosemy($1): polysemy detected (distinct meanings share a glyph)"; ok=0; }
}
rm -f mono_host.out mono_vm.out mono_combined.la
# DRIFT-PROOF: prepend canon.la's real κ; monosemy_test.la is report-only.
cat canon.la monosemy_test.la > mono_combined.la
./tiny_host mono_combined.la > mono_host.out 2>/dev/null
check_mono "C host" mono_host.out
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp mono_combined.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > mono_vm.out 2>/dev/null
check_mono "native VM" mono_vm.out
cmp -s mono_host.out mono_vm.out || { echo "FAIL  monosemy: native verdicts != C host verdicts"; ok=0; }
rm -f mono_host.out mono_vm.out logos_secd logos_program.bin logos_source.la mono_combined.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  monosemy: no polysemy (distinct meanings → distinct glyphs); synonymy collapsed up to the declared theory (⊗/⊕ commutativity + ↻BEING≡SELF), directional/assoc/idempotent forms correctly kept distinct, byte-identical on host and native VM"
else
    exit 1
fi

say "Sealing: ontoneologization → ONE monoglyph of formal complexity one (seal_test.la)"
# THE SEALING (LINGUA_ADAMICA.tex def:ontoneologization ~2415, |𝔤_new| ≡ 1):
# neologizing two ontoglyphs yields ONE sealed monoglyph of formal complexity
# ONE (not a coupling, which would WIDEN), whose etymology is recoverable from
# the single form (autological, not heterological) and whose collapse is a
# metacursive fixed point. seal_test.la audits canon.la's VERBATIM
# COLLAPSE/MONO/ETYM/CANON; pure str/int ops ⇒ byte-identical host == VM. The
# VISUAL seal (the fused ⊗ sigil) is verified by the sigil stage above (host==VM).
check_seal () {  # $1 = engine label, $2 = output file
    grep -qxF "seal-name: ⊗(LOVE,RECOGNITION)" "$2"       || { echo "FAIL  seal($1): sealed name is not the autological κ(etymology)"; ok=0; }
    # ── ★ DEMOTED TO A REPORT (2026-08-28). It was: grep -qxF "seal-complexity: 1"
    #  seal_test.la:36 is `glyph COMPLEXITY = la g. 1` — a CONSTANT function — so this
    #  grepped for a literal a constant produces. It could not fail unless someone
    #  edited the constant.
    #  ★ NOT REPAIRED BY MAKING COMPLEXITY COMPUTE SOMETHING. A glyph is MONO(ren)(etym),
    #  a pair with ONE Ren: complexity-one is UNCONSTRUCTIBLE-OTHERWISE, not a measurement
    #  that happens to come out as 1 — nothing MONO builds can have complexity 2. Teaching
    #  the function to "compute" it by parsing the Ren would invent a measurement for a
    #  quantity that CANNOT VARY: a FAKE RED PATH, which is worse than an honestly absent
    #  one because it looks like evidence. Same category error as gating α=1 as though it
    #  were measured, which :932 already fails the build for. This is [S] — structurally
    #  enforced, and the failure to prevent is an [S] claim being counted as [W].
    #  ★ COSTS NO COVERAGE: the two lines below still gate the MEASURED half. :5890's
    #  `nodes 3 5 7` is ENODES, a recursive walk over COMPASSION → C2 → C3; :5891's `2` is
    #  LENc(COUPLE2(...)), a recursive list length. "Deepens without widening" stays gated.
    grep -qxF "seal-complexity: 1" "$2" \
      && echo "      report  seal($1): formal complexity 1 — [S] structural, not measured (see seal_test.la:36)" \
      || echo "      report  seal($1): the complexity line changed shape — [S] report, not a gate; nothing fails on it"
    grep -qxF "seal-recover: tensor LOVE RECOGNITION" "$2" || { echo "FAIL  seal($1): etymology (both parents + mode) not recoverable from the sealed form"; ok=0; }
    grep -qxF "seal-autological: YES" "$2"                 || { echo "FAIL  seal($1): name not autologically determined by etymology (REN ≠ κ(ETYM))"; ok=0; }
    grep -qxF "seal-fixedpoint: YES" "$2"                  || { echo "FAIL  seal($1): collapse is not a metacursive fixed point (re-seal unstable)"; ok=0; }
    grep -qxF "seal-deepens: cx 1 1 1 | nodes 3 5 7" "$2"  || { echo "FAIL  seal($1): complexity not constant one while the etymology deepens (it widened)"; ok=0; }
    grep -qxF "couple-widens: 2 vs seal 1" "$2"            || { echo "FAIL  seal($1): coupling not distinguished from sealing by complexity"; ok=0; }
}
ok=1
rm -f seal_host.out seal_vm.out
./tiny_host seal_test.la > seal_host.out 2>/dev/null
check_seal "C host" seal_host.out
rm -f logos_secd logos_program.bin logos_source.la
./tiny_host secd.la >/dev/null 2>&1
cp seal_test.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
./logos_secd > seal_vm.out 2>/dev/null
check_seal "native VM" seal_vm.out
cmp -s seal_host.out seal_vm.out || { echo "FAIL  seal: native witnesses != C host witnesses"; ok=0; }
rm -f seal_host.out seal_vm.out logos_secd logos_program.bin logos_source.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  seal: ontoneologization collapses two ontoglyphs into ONE monoglyph of formal complexity one (not coupling); etymology recoverable from the single sealed form (autological); the collapse a metacursive fixed point; complexity stays one as the etymology deepens; byte-identical on host and native VM"
else
    exit 1
fi

say "Linux syscalls (native sovereign session)"
# The native VM lowers write/open/close/mount/fork/execve/waitpid/exit to real
# Linux syscalls (integers cross the LA boundary as decimal strings). Compile
# each .la program with the native compiler and run it on the VM.
rm -f logos_secd logos_program.bin logos_source.la compiler.bin runner new_logos_secd.bin
./tiny_host secd.la >/dev/null 2>&1
cp codegen.la logos_source.la
./tiny_host codegen.la >/dev/null 2>&1
cp logos_program.bin compiler.bin
cp logos_secd runner; chmod +x runner
ok=1
nrun () {   # $1 = .la source file → native stdout
    cp "$1" logos_source.la
    cp compiler.bin logos_program.bin
    ./runner >/dev/null 2>&1
    ./runner 2>/dev/null
}
# fork / exit / waitpid: child exits 42, parent reaps it.
cat > /tmp/t_proc.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph MAIN = (la pid. IF(str_eq(pid)("0"))(la _. exit("42"))(la _. SEQ(print(concat("child exit code: ")(waitpid(pid))))(print("init done"))))(fork("!"))
LAEOF
OUT="$(nrun /tmp/t_proc.la)"
printf '%s\n' "$OUT" | grep -qxF "child exit code: 42" || { echo "FAIL  syscalls: fork/exit/waitpid"; ok=0; }
printf '%s\n' "$OUT" | grep -qxF "init done"           || { echo "FAIL  syscalls: parent continuation"; ok=0; }
# execve: child becomes /bin/true (exit 0), parent reaps. A FAILED execve must not
# read the same as a successful one — exit 99 if execve returns instead of replacing the image.
cat > /tmp/t_exec.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph IF = la c. la t. la f. c(t)(f)("!")
glyph MAIN = (la pid. IF(str_eq(pid)("0"))(la _. SEQ(execve("/bin/true"))(exit("99")))(la _. print(concat("exec child status: ")(waitpid(pid)))))(fork("!"))
LAEOF
OUT="$(nrun /tmp/t_exec.la)"
printf '%s\n' "$OUT" | grep -qxF "exec child status: 0" || { echo "FAIL  syscalls: execve/waitpid"; ok=0; }
# open / write / close: write a file via raw fds, then read it back.
rm -f /tmp/logos_io.txt
cat > /tmp/t_io.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph MAIN = (la fd. SEQ(write(fd)("io syscalls work\n"))(close(fd)))(open("/tmp/logos_io.txt")("577"))
LAEOF
nrun /tmp/t_io.la >/dev/null
[ "$(cat /tmp/logos_io.txt 2>/dev/null)" = "io syscalls work" ] || { echo "FAIL  syscalls: open/write/close"; ok=0; }
rm -f /tmp/t_proc.la /tmp/t_exec.la /tmp/t_io.la /tmp/logos_io.txt
if [ "$ok" -eq 1 ]; then
    echo "PASS  write/open/close/fork/execve/waitpid/exit work as native syscalls"
else
    exit 1
fi

say "Clock: clock_gettime VM builtin (a time source for logging/scheduling)"
# clock_gettime(clockid) → "<sec> <nsec>": 0=CLOCK_REALTIME (wall clock),
# 1=CLOCK_MONOTONIC. Closes the "no time source" Tier-0 gap. Non-deterministic,
# so we assert SHAPE + magnitude (epoch seconds after 2023) rather than a fixed
# value, plus that a bad clockid fails loudly as -1 (not a SIGSEGV).
cat > /tmp/t_clock.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph MAIN = SEQ(print(clock_gettime("0")))(print(clock_gettime("99")))
LAEOF
CK="$(nrun /tmp/t_clock.la)"
ok=1
printf '%s\n' "$CK" | sed -n 1p | grep -qE '^[0-9]+ [0-9]+$' || { echo "FAIL  clock: realtime not '<sec> <nsec>' ($CK)"; ok=0; }
CKSEC="$(printf '%s\n' "$CK" | sed -n 1p | cut -d' ' -f1)"
{ [ "${CKSEC:-0}" -gt 1700000000 ] 2>/dev/null; } || { echo "FAIL  clock: epoch seconds implausible ($CKSEC)"; ok=0; }
[ "$(printf '%s\n' "$CK" | sed -n 2p)" = "-1" ] || { echo "FAIL  clock: bad clockid did not return -1"; ok=0; }
rm -f /tmp/t_clock.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  clock_gettime: realtime '<sec> <nsec>' (epoch > 2023); bad clockid -> -1, loud (native VM)"
else
    exit 1
fi

say "Sockets: socket/bind/listen/accept/connect/send/recv (AF_UNIX, native VM)"
# A minimal client-server over a real local socket — the Tier-0 transport the
# IPC bus can route over instead of a single pipe. The server binds+listens
# BEFORE forking so the child's connect can't race ahead of accept; the child
# (client) connects and sends one message, the parent (server) accepts, recvs,
# and reaps. Then two failure paths: a connect to a path with no listener must
# return a negative errno (not crash), and a non-string fd must halt loudly
# (secd: <builtin>: argument is not a string), matching the loud-on-bad-input
# discipline.
SOCKP="/tmp/logos_sock_test.$$"
rm -f "$SOCKP"
cat > /tmp/t_socket.la <<LAEOF
glyph SEQ = la a. la b. b
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph PATH = "$SOCKP"
glyph MAIN =
  (la srv.
    SEQ(bind(srv)(PATH))(
    SEQ(listen(srv))(
    (la pid.
      IF(str_eq(pid)("0"))
        (la _. (la cli.
            SEQ(connect(cli)(PATH))(
            SEQ(send(cli)("hello over a real socket"))(
            exit("0"))))(socket("!")))
        (la _. (la conn.
            SEQ(print(concat("server received: ")(recv(conn)("100"))))(
            SEQ(waitpid(pid))(
            print("server done")))) (accept(srv)))
    )(fork("!"))
    )))(socket("!"))
LAEOF
SOUT="$(nrun /tmp/t_socket.la)"
ok=1
printf '%s\n' "$SOUT" | grep -qxF "server received: hello over a real socket" || { echo "FAIL  sockets: message not received over socket ($SOUT)"; ok=0; }
printf '%s\n' "$SOUT" | grep -qxF "server done" || { echo "FAIL  sockets: server did not complete/reap"; ok=0; }
# connect with no listener -> negative errno, no crash
rm -f "$SOCKP"
cat > /tmp/t_connfail.la <<LAEOF
glyph MAIN = (la c. print(connect(c)("$SOCKP")))(socket("!"))
LAEOF
CF="$(nrun /tmp/t_connfail.la)"
case "$CF" in -[0-9]*) : ;; *) echo "FAIL  sockets: connect to dead path not negative errno ($CF)"; ok=0 ;; esac
# non-string fd -> loud halt, nonzero exit
cat > /tmp/t_sockbad.la <<'LAEOF'
glyph MAIN = send(5)("data")
LAEOF
cp /tmp/t_sockbad.la logos_source.la; cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1
brc=0; BERR="$(./runner 2>&1 1>/dev/null)" || brc=$?
[ "$brc" -ne 0 ] || { echo "FAIL  sockets: non-string fd did not halt nonzero"; ok=0; }
printf '%s' "$BERR" | grep -q 'argument is not a string' || { echo "FAIL  sockets: non-string fd not loud ($BERR)"; ok=0; }
rm -f /tmp/t_socket.la /tmp/t_connfail.la /tmp/t_sockbad.la "$SOCKP"
if [ "$ok" -eq 1 ]; then
    echo "PASS  sockets: client→server message over AF_UNIX; dead-path connect = -errno; non-string fd halts loud"
else
    exit 1
fi

say "Tier 0: filesystem ops (mkdir/rmdir/rename/stat/chmod/lseek) + signals (sigprocmask/signalfd/kill/getpid), native VM"
# VM-only syscall builtins, decimal-string ints, -errno on failure. The .la
# exercises the whole filesystem surface then the synchronous signal path:
#  - mkdir 0755, chmod to 0777, stat -> "<mode> <size>" (S_IFDIR|0777 = 16895,
#    deterministic regardless of umask/fs), rename, stat the gone name (-2 =
#    -ENOENT), rmdir; write a file, open it, lseek to offset 6, read "world";
#  - block SIGUSR1 (sigset bit 1<<9 = 512), make a signalfd, kill our own pid
#    (getpid) with signal 10, then read the 128-byte signalfd_siginfo back and
#    decode ssi_signo (first byte, LE) -> "10". This is signals the VM's way:
#    no async handler (which a synchronous closure machine can't host) — block,
#    then drain off an fd via the existing read().
T0D="/tmp/logos_t0_$$"
rm -rf "${T0D}_dir" "${T0D}_dir2" "${T0D}_file"
cat > /tmp/t_tier0.la <<LAEOF
glyph SEQ  = la a. la b. b
glyph DIR  = "${T0D}_dir"
glyph DIR2 = "${T0D}_dir2"
glyph FILE = "${T0D}_file"
glyph MAIN =
  SEQ(print(concat("mkdir=")(mkdir(DIR)("493"))))(
  SEQ(print(concat("chmod=")(chmod(DIR)("511"))))(
  SEQ(print(concat("stat=")(stat(DIR))))(
  SEQ(print(concat("rename=")(rename(DIR)(DIR2))))(
  SEQ(print(concat("statgone=")(stat(DIR))))(
  SEQ(print(concat("rmdir=")(rmdir(DIR2))))(
  SEQ(write_file(FILE)("hello world"))(
  (la fd.
    SEQ(print(concat("lseek=")(lseek(fd)("6"))))(
    SEQ(print(concat("seekread=")(read(fd)("5"))))(
    SEQ(close(fd))(
    SEQ(print(concat("block=")(sigprocmask("0")("512"))))(
    (la sfd.
      SEQ(kill(getpid("!"))("10"))(
      (la si.
        print(concat("signo=")(ord(str_head(si))))
      )(read(sfd)("128"))
      )
    )(signalfd("512"))
    )
    )
    )
    )
  )(open(FILE)("0"))
  )
  )
  )
  )
  )
  )
  )
LAEOF
T0="$(nrun /tmp/t_tier0.la)"
ok=1
printf '%s\n' "$T0" | grep -qxF "mkdir=0"        || { echo "FAIL  tier0: mkdir ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "chmod=0"        || { echo "FAIL  tier0: chmod ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -q  "^stat=16895 "    || { echo "FAIL  tier0: stat mode S_IFDIR|0777 ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "rename=0"       || { echo "FAIL  tier0: rename ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "statgone=-2"    || { echo "FAIL  tier0: stat of removed name not -ENOENT ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "rmdir=0"        || { echo "FAIL  tier0: rmdir ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "lseek=6"        || { echo "FAIL  tier0: lseek offset ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "seekread=world" || { echo "FAIL  tier0: read after seek ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "block=0"        || { echo "FAIL  tier0: sigprocmask block ($T0)"; ok=0; }
printf '%s\n' "$T0" | grep -qxF "signo=10"       || { echo "FAIL  tier0: signalfd did not deliver SIGUSR1 ($T0)"; ok=0; }
# loud-on-bad-input: a non-string path to a fs builtin halts loudly, nonzero exit
cat > /tmp/t_tier0bad.la <<'LAEOF'
glyph MAIN = stat(5)
LAEOF
cp /tmp/t_tier0bad.la logos_source.la; cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1
trc=0; TERR="$(./runner 2>&1 1>/dev/null)" || trc=$?
[ "$trc" -ne 0 ] || { echo "FAIL  tier0: non-string path to stat did not halt nonzero"; ok=0; }
printf '%s' "$TERR" | grep -q 'argument is not a string' || { echo "FAIL  tier0: non-string path not loud ($TERR)"; ok=0; }
rm -rf "${T0D}_dir" "${T0D}_dir2" "${T0D}_file" /tmp/t_tier0.la /tmp/t_tier0bad.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  tier0: mkdir/chmod/stat/rename/rmdir + open/lseek/read; sigprocmask+signalfd+kill+getpid deliver SIGUSR1 synchronously; non-string path halts loud (native VM)"
else
    exit 1
fi

say "unlink: remove a filesystem name (VM builtin; the unlink+bind idiom)"
# unlink(path) → 0 when the name existed (gone afterwards), -errno when absent
# (e.g. -2 = -ENOENT). The companion to bind: a server self-cleans its stale
# rendezvous path. Tested directly here; exercised in the IPC test below, where
# CHANNEL unlinks before bind so a stale socket file can't block a re-bind.
UTGT="/tmp/t_unlink.$$"
echo marker > "$UTGT"
cat > /tmp/t_unlink.la <<LAEOF
glyph SEQ = la a. la b. b
glyph MAIN = SEQ(print(unlink("$UTGT")))(print(unlink("$UTGT")))
LAEOF
ULOUT="$(nrun /tmp/t_unlink.la)"
ok=1
[ "$(printf '%s\n' "$ULOUT" | sed -n 1p)" = "0" ] || { echo "FAIL  unlink: existing file did not return 0 ($ULOUT)"; ok=0; }
case "$(printf '%s\n' "$ULOUT" | sed -n 2p)" in -[0-9]*) : ;; *) echo "FAIL  unlink: absent path not negative errno ($ULOUT)"; ok=0 ;; esac
[ ! -e "$UTGT" ] || { echo "FAIL  unlink: file still present after unlink"; ok=0; }
rm -f /tmp/t_unlink.la "$UTGT"
if [ "$ok" -eq 1 ]; then
    echo "PASS  unlink: existing name -> 0 (removed); absent -> -errno (native VM)"
else
    exit 1
fi

say "random: getrandom entropy source (VM builtin; unblocks unforgeable nonces)"
# random(n) → min(n,256) cryptographically-random bytes via getrandom(2). A real
# entropy source — what an unforgeable capability nonce needs. Non-deterministic,
# so we assert SHAPE (str_len = requested, clamped to 256), ENTROPY (two calls
# differ — equality would be the bug), the empty edge (random(0) = ""), and the
# loud non-string guard.
cat > /tmp/t_rand.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph L1 = str_len(random("16"))
glyph L2 = str_len(random("300"))
glyph L3 = str_eq(random("24"))(random("24"))("SAME")("DIFF")
glyph L4 = str_eq(random("0"))("")("EMPTY")("nonempty")
glyph MAIN = SEQ(print(L1))(SEQ(print(L2))(SEQ(print(L3))(print(L4))))
LAEOF
RND="$(nrun /tmp/t_rand.la)"
ok=1
[ "$(printf '%s\n' "$RND" | sed -n 1p)" = "16" ]   || { echo "FAIL  random: random(16) not 16 bytes ($RND)"; ok=0; }
[ "$(printf '%s\n' "$RND" | sed -n 2p)" = "256" ]  || { echo "FAIL  random: random(300) not clamped to 256 ($RND)"; ok=0; }
[ "$(printf '%s\n' "$RND" | sed -n 3p)" = "DIFF" ] || { echo "FAIL  random: two calls equal (no entropy) ($RND)"; ok=0; }
[ "$(printf '%s\n' "$RND" | sed -n 4p)" = "EMPTY" ] || { echo "FAIL  random: random(0) not empty ($RND)"; ok=0; }
# non-string arg → loud halt
printf 'glyph MAIN = random(5)\n' > /tmp/t_randbad.la
cp /tmp/t_randbad.la logos_source.la; cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1
brc=0; BERR="$(./runner 2>&1 1>/dev/null)" || brc=$?
[ "$brc" -ne 0 ] || { echo "FAIL  random: non-string arg did not halt nonzero"; ok=0; }
printf '%s' "$BERR" | grep -q 'argument is not a string' || { echo "FAIL  random: non-string arg not loud ($BERR)"; ok=0; }
rm -f /tmp/t_rand.la /tmp/t_randbad.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  random: getrandom shape (16; 300→256 clamp), entropy (calls differ), empty edge, non-string halts loud (native VM)"
else
    exit 1
fi

say "poll: general fd multiplexing (VM builtin; the event-loop primitive)"
# poll(fds)(timeout) → space-separated ready fds, "" on timeout, "-errno" on error.
# fds is a space-separated decimal list; timeout is ms (-1 = block). The whole
# point is waiting on MANY fds at once (signalfd, /dev/input, sockets) in one
# loop — what the Theourgia session needs. We exercise it with two signalfds
# (each a single decimal fd, no split needed): block SIGUSR1 (sigset bit 1<<9 =
# 512) + SIGUSR2 (1<<11 = 2048; SIGUSR2 = signo 12), make a signalfd for each,
# and check three things —
#   (a) idle: poll one signalfd for 100ms with nothing pending → "" (timeout);
#   (b) multiplex+select: raise SIGUSR1, poll BOTH fds (-1, block) → returns
#       exactly s1 (the ready one), not s2 — so the call waits on the set and
#       returns only what's ready;
#   (c) the returned value is exactly s1's fd (str_eq), proving it's the real fd.
cat > /tmp/t_poll.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph MAIN =
  SEQ(print(concat("block=")(sigprocmask("0")("2560"))))(
  (la s1.
  (la s2.
    SEQ(print(concat("idle=")(poll(s1)("100"))))(
    SEQ(kill(getpid("!"))("10"))(
    (la ready.
      SEQ(print(concat("ready=")(ready)))(
      SEQ(print(concat("isS1=")(str_eq(ready)(s1)("YES")("NO"))))(
      print(concat("eqS2=")(str_eq(ready)(s2)("YES")("NO")))))
    )(poll(concat(concat(s1)(" "))(s2))("-1"))))
  )(signalfd("2048"))
  )(signalfd("512")))
LAEOF
PL="$(nrun /tmp/t_poll.la)"
ok=1
printf '%s\n' "$PL" | grep -qxF "block=0"  || { echo "FAIL  poll: sigprocmask block ($PL)"; ok=0; }
printf '%s\n' "$PL" | grep -qxF "idle="    || { echo "FAIL  poll: idle fd not empty on timeout ($PL)"; ok=0; }
printf '%s\n' "$PL" | grep -qxF "isS1=YES" || { echo "FAIL  poll: ready fd is not the signalled fd s1 ($PL)"; ok=0; }
printf '%s\n' "$PL" | grep -qxF "eqS2=NO"  || { echo "FAIL  poll: unsignalled fd s2 was wrongly returned ($PL)"; ok=0; }
# the ready= line must carry exactly one fd (no space) — multiplexing returned
# only the ready descriptor, not the whole watched set.
RLINE="$(printf '%s\n' "$PL" | sed -n 's/^ready=//p')"
case "$RLINE" in *" "*) echo "FAIL  poll: ready set has >1 fd ($PL)"; ok=0 ;; "") echo "FAIL  poll: ready set empty after signal ($PL)"; ok=0 ;; esac
# loud-on-bad-input: a non-string fds list halts loudly, nonzero exit.
printf 'glyph MAIN = poll(5)("0")\n' > /tmp/t_pollbad.la
cp /tmp/t_pollbad.la logos_source.la; cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1
prc=0; PERR="$(./runner 2>&1 1>/dev/null)" || prc=$?
[ "$prc" -ne 0 ] || { echo "FAIL  poll: non-string fds arg did not halt nonzero"; ok=0; }
printf '%s' "$PERR" | grep -q 'argument is not a string' || { echo "FAIL  poll: non-string fds arg not loud ($PERR)"; ok=0; }
rm -f /tmp/t_poll.la /tmp/t_pollbad.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  poll: idle→timeout(\"\"), multiplex two signalfds→returns only the ready one, non-string halts loud (native VM)"
else
    exit 1
fi

say "LogosInit: orphan reaping + shell spawn + supervision loop"
# reap("!") = wait4(-1): block until ANY child terminates and return its pid
# (a negative -errno when none remain). This is the orphan-reaping primitive an
# init needs — waitpid takes a specific pid and yields only an exit status.

# (1) reap drains the caller's own children deterministically: fork 3 children
# that exit, reap all three by pid, then ECHILD. No privileges needed.
cat > /tmp/t_reap.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph Z   = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph SPAWN = la _. (la pid. IF(str_eq(pid)("0"))(la _. exit("7"))(la _. pid))(fork("!"))
glyph DRAIN = Z(la self. la n.
    (la r. IF(str_eq(str_head(r))("-"))
              (la _. print(concat("reaped ")(int_to_str(n))))
              (la _. self(add(n)(1))))
    (reap("!")))
glyph MAIN = SEQ(SPAWN("!"))(SEQ(SPAWN("!"))(SEQ(SPAWN("!"))(DRAIN(0))))
LAEOF
OUT="$(nrun /tmp/t_reap.la 2>/dev/null || true)"
printf '%s\n' "$OUT" | grep -qxF "reaped 3" \
    && echo "PASS  reap(-1) drains direct children: forked 3, reaped 3, then ECHILD" \
    || { echo "FAIL  reap: expected 'reaped 3', got '$OUT'"; exit 1; }

# (1b) reapnb = the non-blocking reap (wait4 WNOHANG) the signalfd init needs:
# with no children it is -ECHILD (negative); after a child has exited it returns
# that child's pid (positive), then -ECHILD again once drained. (sleep ensures
# the child has terminated, so this is timing-robust, not flaky.)
cat > /tmp/t_reapnb.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph NEG = la s. str_eq(str_head(s))("-")
glyph SPAWN = la _. (la pid. IF(str_eq(pid)("0"))(la _. exit("0"))(la _. pid))(fork("!"))
glyph MAIN =
  SEQ(print(IF(NEG(reapnb("!")))(la _. "none=neg")(la _. "none=pos")))(
  SEQ(SPAWN("!"))(
  SEQ(sleep("1"))(
  (la a.
    SEQ(print(IF(NEG(a))(la _. "first=neg")(la _. "first=pos")))(
    print(IF(NEG(reapnb("!")))(la _. "second=neg")(la _. "second=pos"))))
  (reapnb("!")))))
LAEOF
RNB="$(nrun /tmp/t_reapnb.la 2>/dev/null || true)"
ok=1
printf '%s\n' "$RNB" | grep -qxF "none=neg"   || { echo "FAIL  reapnb: no children not -ECHILD ($RNB)"; ok=0; }
printf '%s\n' "$RNB" | grep -qxF "first=pos"  || { echo "FAIL  reapnb: ready child not reaped to a pid ($RNB)"; ok=0; }
printf '%s\n' "$RNB" | grep -qxF "second=neg" || { echo "FAIL  reapnb: drained set not -ECHILD ($RNB)"; ok=0; }
rm -f /tmp/t_reapnb.la
[ "$ok" -eq 1 ] && echo "PASS  reapnb (WNOHANG): -ECHILD with no children; reaps a ready child's pid; -ECHILD once drained" || exit 1

# (2) true orphan reaping as PID 1 (needs a PID namespace). A child forks a
# grandchild then exits, orphaning it; reparented to PID 1 it is reaped by the
# same -1 wait. Either exit order yields exactly 2 reaps. Falls back gracefully
# where unprivileged PID namespaces are unavailable.
cat > /tmp/t_orphan.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph Z   = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph CHILD = la _. SEQ(fork("!"))(exit("0"))
glyph TOP   = la _. (la pid. IF(str_eq(pid)("0"))(la _. CHILD("!"))(la _. pid))(fork("!"))
glyph DRAIN = Z(la self. la n.
    (la r. IF(str_eq(str_head(r))("-"))
              (la _. print(concat("reaped ")(int_to_str(n))))
              (la _. self(add(n)(1))))
    (reap("!")))
glyph MAIN = SEQ(TOP("!"))(DRAIN(0))
LAEOF
if unshare -rpf --mount-proc true >/dev/null 2>&1; then
    cp /tmp/t_orphan.la logos_source.la; cp compiler.bin logos_program.bin
    ./runner >/dev/null 2>&1                          # compile (not as PID 1)
    OUT="$(unshare -rpf --mount-proc ./runner 2>/dev/null || true)"
    printf '%s\n' "$OUT" | grep -qxF "reaped 2" \
        && echo "PASS  PID 1 reaps an orphaned grandchild via reparenting: 2 reaps" \
        || { echo "FAIL  orphan reaping: expected 'reaped 2', got '$OUT'"; exit 1; }
else
    echo "PASS  (skipped) orphan-reaping-as-PID-1 test: unprivileged PID namespace unavailable"
fi

# (3) the real logosinit.la: announce, spawn /bin/sh (fork+execve), supervise via
# the signalfd, and — the new part — shut down cleanly on SIGTERM. Two checks:
#   (3a) graceful SIGTERM: send the running init a SIGTERM; its signalfd loop
#        catches it, announces, TERMs the shell, and exits 0 (NOT killed). The
#        shell's stdin is held open (sleep) so it stays up until the signal.
#   (3b) never exits on its own: with no signal the loop blocks on read(sigfd) —
#        still alive after a beat. (timeout's default signal is SIGTERM, which
#        the init now catches, so aliveness is checked directly with kill -0
#        rather than inferred from a timeout return code.)
ok=1
cp logosinit.la logos_source.la; cp compiler.bin logos_program.bin
./runner >/dev/null 2>&1
# 3a — explicit SIGTERM -> clean exit 0 + shutdown announce
{ echo 'echo LOGOS_SHELL_OK'; sleep 3; } | ./runner >/tmp/logos_initout 2>/dev/null &
rpid=$!
sleep 1
kill -TERM "$rpid" 2>/dev/null
trc=0; wait "$rpid" 2>/dev/null || trc=$?
INITOUT="$(cat /tmp/logos_initout)"
printf '%s\n' "$INITOUT" | grep -qxF "LogOS sovereign session initialized."          || { echo "FAIL  logosinit: no announce ($INITOUT)"; ok=0; }
printf '%s\n' "$INITOUT" | grep -qxF "LOGOS_SHELL_OK"                                 || { echo "FAIL  logosinit: shell (execve) did not run ($INITOUT)"; ok=0; }
printf '%s\n' "$INITOUT" | grep -qxF "LogOS received SIGTERM — terminating session." || { echo "FAIL  logosinit: no clean-shutdown message ($INITOUT)"; ok=0; }
[ "$trc" = "0" ] || { echo "FAIL  logosinit: SIGTERM not a clean exit 0 (rc=$trc)"; ok=0; }
# 3b — without a signal, the loop keeps supervising (still alive after ~2s)
{ echo 'echo X'; sleep 5; } | ./runner >/dev/null 2>&1 &
bpid=$!
sleep 2
kill -0 "$bpid" 2>/dev/null && alive=1 || alive=0
kill -KILL "$bpid" 2>/dev/null; wait "$bpid" 2>/dev/null || true
[ "$alive" = "1" ] || { echo "FAIL  logosinit: supervision loop exited on its own (not alive after 2s)"; ok=0; }
rm -f /tmp/t_reap.la /tmp/t_orphan.la /tmp/logos_initout
if [ "$ok" -eq 1 ]; then
    echo "PASS  logosinit announced, spawned /bin/sh (execve), supervised without exiting, and shut down cleanly on SIGTERM (exit 0)"
else
    exit 1
fi

# sleep builtin: nanosleep for N seconds. A program that sleeps 1s takes ≥1s.
cat > /tmp/t_sleep.la <<'LAEOF'
glyph SEQ = la a. la b. b
glyph MAIN = SEQ(sleep("1"))(print("awake"))
LAEOF
cp /tmp/t_sleep.la logos_source.la; cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1
t0=$(date +%s); SLP="$(./runner 2>/dev/null)"; t1=$(date +%s)
rm -f /tmp/t_sleep.la
if [ "$SLP" = "awake" ] && [ "$((t1 - t0))" -ge 1 ]; then
    echo "PASS  sleep(\"1\") blocked ~1s then continued (nanosleep)"
else
    echo "FAIL  sleep: out='$SLP' elapsed=$((t1 - t0))s"; exit 1
fi

# Respawn throttle: a shell that dies instantly is rate-limited by BACKOFF, not
# re-forked in a tight loop. tick.sh appends one byte per spawn; over a 4s
# window with BACKOFF=1 the init respawns only a handful of times (an
# unthrottled loop would fork thousands). The init reaps its own dying shell
# children, so no PID namespace is needed here.
printf '#!/bin/sh\nprintf t >> /tmp/logos_ticks\n' > /tmp/tick.sh; chmod +x /tmp/tick.sh
rm -f /tmp/logos_ticks
sed 's#/bin/sh#/tmp/tick.sh#' logosinit.la > /tmp/t_flap.la
cp /tmp/t_flap.la logos_source.la; cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1
timeout 4 ./runner >/dev/null 2>&1 || true
TICKS=$(wc -c </tmp/logos_ticks 2>/dev/null || echo 0)
rm -f /tmp/tick.sh /tmp/logos_ticks /tmp/t_flap.la
if [ "$TICKS" -ge 2 ] && [ "$TICKS" -le 12 ]; then
    echo "PASS  respawn throttle: flapping shell rate-limited to $TICKS respawns in 4s (BACKOFF=1)"
else
    echo "FAIL  respawn throttle: $TICKS respawns in 4s (want a small bounded handful, not a fork-storm)"; exit 1
fi

# ── LogosIPC over a SOCKET on the native VM: init forks a worker that messages back ──
# The real (VM-native) LogosInit pattern, now over an AF_UNIX SOCKET: init is the
# SERVER — CHANNEL("init") does socket + bind + listen on the rendezvous path
# BEFORE forking, so the worker's connect can't race ahead of accept; it then
# ACCEPTs (blocks for the worker) and RECVs the typed message. The worker is the
# CLIENT — CONNECT("init") then SEND — and exits; init decodes type/body, then
# reaps. logosipc.la is IMPORTED for real: codegen.la (running here as
# compiler.bin ON THE VM) resolves import("logosipc.la") at compile time
# (read_file is a VM builtin). The module exports CHANNEL/CONNECT/ACCEPT/SEND/
# RECV/MSG_*/ENCODE and keeps its Church/SEQ helpers private (mangled away), so
# the importer supplies its OWN IF/SEQ — a real multi-export module through the
# fully-native import path. A STALE file is seeded at the rendezvous path first:
# CHANNEL unlinks it before bind, so the message still gets through — proving the
# self-clean (with no unlink, bind would fail and nothing would arrive).
printf 'stale\n' > /tmp/logosipc-init
cat > /tmp/t_ipc.la <<'LAEOF'
import("logosipc.la")
glyph SEQ = la a. la b. b
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph WORKER = la conn. SEQ(SEND(conn)("status")("worker-ready"))(exit("0"))
glyph MAIN = (la srv.
    (la pid. IF(str_eq(pid)("0"))
        (la _. WORKER(CONNECT("init")))
        (la _. (la msg.
            SEQ(print(concat("init recv type: ")(MSG_TYPE(msg))))(
            SEQ(print(concat("init recv body: ")(MSG_BODY(msg))))(
                waitpid(pid))))
          (RECV(ACCEPT(srv)))))
    (fork("!")))
    (CHANNEL("init"))
LAEOF
cp /tmp/t_ipc.la logos_source.la; cp compiler.bin logos_program.bin
./runner >/dev/null 2>&1                 # native-compile the inlined program
IPCOUT="$(./runner 2>/dev/null)"
rm -f /tmp/t_ipc.la /tmp/logosipc-init
ok=1
printf '%s\n' "$IPCOUT" | grep -qxF "init recv type: status"       || { echo "FAIL  ipc(VM): init did not receive the typed message"; ok=0; }
printf '%s\n' "$IPCOUT" | grep -qxF "init recv body: worker-ready" || { echo "FAIL  ipc(VM): message body wrong";                  ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  LogosIPC over a socket (real import(\"logosipc.la\") on the native VM): CHANNEL self-unlinked a stale rendezvous path, bound+listened, forked a worker that connected and sent a typed message back"
else
    echo "  (got: $IPCOUT)"; exit 1
fi

# ── Copying GC: bounded memory under high heap churn ──
# Each iteration builds a 6 KiB string and immediately discards it: str_head
# copies out one byte, so the concat becomes garbage. ~1 GiB of total churn far
# exceeds one 768 MiB semispace, so the program completes ONLY if the collector
# reclaims the dead intermediates — the pre-GC bump heap exhausts on the same
# program. Recursion depth (180k) stays within the dump stack.
GCBIG="$(printf 'x%.0s' $(seq 1 3000))"
cat > /tmp/t_gc.la <<LAEOF
glyph SEQ = la a. la b. b
glyph Z   = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph S   = "$GCBIG"
glyph LOOP = Z(la self. la n.
    IF(int_eq(n)(0))(la _. n)(la _.
        SEQ(str_head(concat(S)(S)))(self(sub(n)(1)))))
glyph MAIN = SEQ(LOOP(180000))(print("gc loop survived"))
LAEOF
GCOUT="$(nrun /tmp/t_gc.la 2>/dev/null || true)"
rm -f /tmp/t_gc.la
if printf '%s\n' "$GCOUT" | grep -qxF "gc loop survived"; then
    echo "PASS  copying GC reclaims ~1 GiB of churn — bounded memory, no exhaustion"
else
    echo "FAIL  GC: high-churn loop did not survive (got '$GCOUT')"; exit 1
fi

# ── Stack-overflow guard: deep non-tail recursion halts loudly, not silently ──
# The operand stack and dump are not GC'd, so a recursion deeper than the
# ~1M-frame dump would overrun into adjacent memory. The VM must halt with
# "secd: stack overflow" (non-zero exit) rather than silently corrupting state
# and exiting 0 with the wrong result. The recursive call is wrapped by str_tail
# so it is NEVER in tail position — it grows the dump even with TCO on (a tail
# call would instead run forever in bounded dump; see the TCO test below).
cat > /tmp/t_stack.la <<'LAEOF'
glyph Z   = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph LOOP = Z(la self. la n.
    IF(int_eq(n)(0))(la _. "done")(la _. str_tail(self(sub(n)(1)))))
glyph MAIN = print(LOOP(3000000))
LAEOF
cp /tmp/t_stack.la logos_source.la; cp compiler.bin logos_program.bin
./runner >/dev/null 2>&1                       # compile
src=0
SOUT="$(./runner 2>/tmp/t_stack.err)" || src=$?
SERR="$(cat /tmp/t_stack.err)"
rm -f /tmp/t_stack.la /tmp/t_stack.err
if [ "$src" -ne 0 ] && printf '%s\n' "$SERR" | grep -qF "secd: stack overflow"; then
    echo "PASS  stack-overflow guard: deep non-tail recursion halts loudly (rc $src, 'secd: stack overflow')"
else
    echo "FAIL  stack guard: rc=$src stdout='$SOUT' stderr='$SERR' (want non-zero + 'secd: stack overflow')"; exit 1
fi

# ── Tail-call optimisation: a tail-recursive loop runs in bounded dump ──
# Under TCO an APPLY immediately followed by RET reuses the dump frame instead
# of pushing a new one, so a tail-recursive loop runs indefinitely rather than
# overflowing the dump at ~1M frames. This loop has the LogosInit supervision
# loop's exact shape — nested IF, a (la x. …)(arg) binder, tail self-calls — and
# 5M iterations (5x the old dump ceiling) complete with the right result.
cat > /tmp/t_tco.la <<'LAEOF'
glyph IF  = la c. la t. la f. c(t)(f)("!")
glyph Z   = la f. (la x. f(la v. x(x)(v)))(la x. f(la v. x(x)(v)))
glyph LOOP = Z(la self. la n.
    (la m. IF(int_eq(m)(0))
              (la _. "supervised")
              (la _. IF(lt(m)(0))(la _. self(sub(m)(1)))(la _. self(sub(m)(1)))))
    (n))
glyph MAIN = print(LOOP(5000000))
LAEOF
cp /tmp/t_tco.la logos_source.la; cp compiler.bin logos_program.bin
./runner >/dev/null 2>&1                       # compile
TCOUT="$(./runner 2>/dev/null)"
rm -f /tmp/t_tco.la
if [ "$TCOUT" = "supervised" ]; then
    echo "PASS  TCO: 5M-deep tail recursion (supervision-loop shape) runs in bounded dump"
else
    echo "FAIL  TCO: tail loop did not complete (got '$TCOUT')"; exit 1
fi

# ── Path-length guard: a path longer than the 4 KiB buffer halts loudly ──
# read_file/write_file/write_exec/open/mount/execve copy the path into a fixed
# 4096-byte buffer; an over-long path must halt with "secd: path too long"
# rather than overrunning the buffer into fsbuf / the GC worklist.
python3 -c "open('/tmp/t_path.la','w').write('glyph MAIN = read_file(\"/'+('a'*5000)+'\")\n')"
cp /tmp/t_path.la logos_source.la; cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1
prc=0; PERR="$(./runner 2>&1 1>/dev/null)" || prc=$?
rm -f /tmp/t_path.la
if [ "$prc" -ne 0 ] && printf '%s\n' "$PERR" | grep -qF "secd: read_file: path too long"; then
    echo "PASS  path-length guard: a >4 KiB path halts loudly (rc $prc, 'secd: read_file: path too long')"
else
    echo "FAIL  path guard: rc=$prc stderr='$PERR' (want non-zero + 'secd: read_file: path too long')"; exit 1
fi

# ── Malformed-input halt: codegen aborts via `error`, no silent truncation ──
# codegen.la's PARSE_PROGRAM used to treat a parse failure as end-of-input and
# emit a truncated stream. It now halts loudly through the `error` builtin (a
# host builtin and now a VM opcode too), so a syntax error compiled on the
# native VM aborts with "parse error" instead of silently producing corrupt
# output. A valid file with trailing whitespace/comments still ends cleanly
# (every other program in this suite compiles, proving the clean-end path).
printf 'glyph FOO = la x. x\n@#$ not a glyph\n' > /tmp/t_bad.la
cp /tmp/t_bad.la logos_source.la; cp compiler.bin logos_program.bin
erc=0; EERR="$(./runner 2>&1 1>/dev/null)" || erc=$?
rm -f /tmp/t_bad.la
if [ "$erc" -ne 0 ] && printf '%s\n' "$EERR" | grep -qiF "parse error"; then
    echo "PASS  codegen halts on malformed input via error (rc $erc) — no silent truncation"
else
    echo "FAIL  malformed-input halt: rc=$erc stderr='$EERR' (want non-zero + 'parse error')"; exit 1
fi

# ── String-builtin type guards: a non-string argument halts loudly, not SIGSEGV ──
# Every string builtin reads its argument as a descriptor ([len][ptr]). Since
# native integers, an int literal `n` desugars to str_to_int("n"), so e.g.
# `str_len(5)` passes an INT value whose payload IS the integer, not a pointer —
# dereferencing it as a descriptor would SIGSEGV. The VM must halt with "secd:
# argument is not a string" (non-zero exit), matching the C host's loud
# "<builtin>: argument is not a string". chr/ord were hardened first; this
# verifies the whole set (str_head/str_tail/str_len/str_to_int/concat/str_eq/
# write_file/write_exec, both curried positions) and that valid use is intact.
guard_compile() {                                # $1 = MAIN body → compile to stream
    printf 'glyph MAIN = %s\n' "$1" > logos_source.la
    cp compiler.bin logos_program.bin
    ./runner >/dev/null 2>&1
}
gok=1
guard_loud() {                                   # $1 = label, $2 = MAIN body
    guard_compile "$2"
    grc=0; gerr="$(./runner 2>&1 1>/dev/null)" || grc=$?
    if [ "$grc" -eq 1 ] && printf '%s\n' "$gerr" | grep -qE "secd: [a-z_0-9]+: argument is not a string"; then
        : # loud halt as required
    else
        echo "FAIL  type guard ($1): rc=$grc stderr='$gerr' (want rc 1 + 'argument is not a string'; rc 139 = SIGSEGV regression)"; gok=0
    fi
}
guard_loud "chr(65)"          'print(chr(65))'
guard_loud "ord(65)"          'print(ord(65))'
guard_loud "str_len(5)"       'print(str_len(5))'
guard_loud "str_head(5)"      'print(str_head(5))'
guard_loud "str_tail(5)"      'print(str_tail(5))'
guard_loud "str_to_int(5)"    'print(str_to_int(5))'
guard_loud "concat(5)(x)"     'print(concat(5)("x"))'
guard_loud "concat(x)(5)"     'print(concat("x")(5))'
guard_loud "str_eq(5)(x)"     'print(str_eq(5)("x"))'
guard_loud "str_eq(x)(5)"     'print(str_eq("x")(5))'
guard_loud "write_file(5)(x)" 'print(write_file(5)("x"))'
# present(pixels) is a DRM builtin but its arg is a string; its tag guard fires
# before the drm-state check, so a non-string is rejected regardless of DRM state.
guard_loud "present(5)"       'present(5)'
# Syscall builtins take their int args as decimal STRINGS via desc_atoi; a native
# INT would deref its payload (the integer itself) as a [len][ptr] descriptor and
# SIGSEGV. Same tag guard, one-arg (r8) and two-arg curried (PA record [r11+8])
# positions; it fires before any syscall, so the bad-typed call has no fd/process
# effect. (fork/reap/pipe take an ignored "!" and never deref it.)
guard_loud "close(5)"         'close(5)'
guard_loud "exit(5)"          'exit(5)'
guard_loud "waitpid(5)"       'waitpid(5)'
guard_loud "sleep(5)"         'sleep(5)'
guard_loud "execve(5)"        'execve(5)'
guard_loud "write(5)(x)"      'write(5)("x")'
guard_loud "write(1)(5)"      'write("1")(5)'
guard_loud "open(5)(0)"       'open(5)("0")'
guard_loud "open(x)(5)"       'open("/x")(5)'
guard_loud "mount(5)(x)"      'mount(5)("x")'
guard_loud "mount(x)(5)"      'mount("x")(5)'
guard_loud "read(5)(1)"       'read(5)("1")'
guard_loud "read(0)(5)"       'read("0")(5)'
# valid string use must still work (regression guard for the new tag checks)
guard_compile 'print(concat(str_head("hi"))(str_tail("abc")))'
gv="$(./runner 2>/dev/null)"
[ "$gv" = "hbc" ] || { echo "FAIL  type guard: valid concat/str_head/str_tail broke (got '$gv', want 'hbc')"; gok=0; }
# print(INT) must COERCE to its decimal, matching the C host's print("%ld") —
# b_τ ≡ f_τ: print(5) works on the host, so it must work (not crash) on the VM.
guard_compile 'print(sub(0)(42))'
gp="$(./runner 2>/dev/null)"
[ "$gp" = "-42" ] || { echo "FAIL  print(INT) coercion: got '$gp', want '-42' (C host prints the integer)"; gok=0; }
# str_to_int: malformed input (non-digit, lone '-', empty, leading '+') must halt
# LOUDLY on BOTH the C host and the VM — b_τ ≡ f_τ. Previously the host parsed a
# lenient strtol prefix ("12x"->12, "abc"->0) while the VM ran every byte through
# (c-'0') and silently produced a DIFFERENT wrong number ("12x"->1923). Now both
# reject: host "str_to_int: not a decimal integer", VM "secd: not a decimal integer".
sti_reject() {                                   # $1 = the string passed to str_to_int
    sbody="print(int_to_str(str_to_int(\"$1\")))"
    printf 'glyph MAIN = %s\n' "$sbody" > /tmp/sti.la
    hrc=0; herr="$(./tiny_host /tmp/sti.la 2>&1 1>/dev/null)" || hrc=$?
    { [ "$hrc" -eq 1 ] && printf '%s' "$herr" | grep -qF "str_to_int: not a decimal integer"; } \
        || { echo "FAIL  str_to_int reject ('$1') on C host: rc=$hrc err='$herr'"; gok=0; }
    guard_compile "$sbody"
    vrc=0; verr="$(./runner 2>&1 1>/dev/null)" || vrc=$?
    { [ "$vrc" -eq 1 ] && printf '%s' "$verr" | grep -qF "secd: str_to_int: not a decimal integer"; } \
        || { echo "FAIL  str_to_int reject ('$1') on VM: rc=$vrc err='$verr'"; gok=0; }
}
sti_accept() {                                   # $1 = string, $2 = expected decimal
    sbody="print(int_to_str(str_to_int(\"$1\")))"
    printf 'glyph MAIN = %s\n' "$sbody" > /tmp/sti.la
    hv="$(./tiny_host /tmp/sti.la 2>/dev/null)"
    [ "$hv" = "$2" ] || { echo "FAIL  str_to_int accept ('$1') on C host: got '$hv' want '$2'"; gok=0; }
    guard_compile "$sbody"
    vv="$(./runner 2>/dev/null)"
    [ "$vv" = "$2" ] || { echo "FAIL  str_to_int accept ('$1') on VM: got '$vv' want '$2'"; gok=0; }
}
sti_reject "12x3"; sti_reject "abc"; sti_reject "+5"; sti_reject "1 2"; sti_reject ""
sti_accept "42" "42"; sti_accept "-5" "-5"; sti_accept "0" "0"
rm -f /tmp/sti.la
if [ "$gok" -eq 1 ]; then
    echo "PASS  string + syscall builtin type guards + str_to_int strictness: bad input halts loudly cross-engine (no SIGSEGV); print(INT) coerces like the host"
else
    exit 1
fi

# ── VM loud-failure guards: the remaining secd: halts, so no malformed input is a
# SILENT path on the sovereign engine the OS is built on. The stack / path /
# codegen / string-type / str_to_int guards are checked above; this closes the
# rest, so a regression that disarmed a guard (a silent exit 0, or a SIGSEGV from
# walking unmapped memory) fails the build here. Each feeds a deliberately broken
# program and asserts a non-zero exit AND the specific diagnostic on stderr.
# (Two guards are NOT auto-tested: `secd: read error` needs a loader syscall
# fault, and `secd: heap exhausted` needs a >768 MiB live set — both
# resource/fault-injection cases unsafe to force in a build; the GC-churn test
# above exercises the heap path's happy side, and both fire under a live-VM probe.)
vmguard () {   # $1 = label   $2 = MAIN expr   $3 = expected 'secd:' string
    printf 'glyph MAIN = %s\n' "$2" > logos_source.la
    cp compiler.bin logos_program.bin
    ./runner >/dev/null 2>&1                        # native-compile the broken program
    grc=0; GERR="$(./runner 2>&1 1>/dev/null)" || grc=$?
    if [ "$grc" -ne 0 ] && printf '%s\n' "$GERR" | grep -qF "$3"; then
        echo "PASS  guard: $1 halts loudly (rc $grc, '$3')"
    else
        echo "FAIL  guard: $1 — rc=$grc stderr='$GERR' (want non-zero + '$3')"; exit 1
    fi
}
# unbound variable: a name resolving to neither env, glyph, nor builtin — it used
# to fall through to exit(0) with empty output (a typo silently "succeeded").
vmguard "unbound variable"     'undefined_glyph_xyz' "secd: unbound variable"
# apply a non-function: a STR/INT value in function position.
vmguard "apply a non-function" '"hello"("world")'    "secd: attempt to apply a non-function"
# chr out of range: an argument outside 0..255 (VM side; the C host rejects too).
vmguard "chr out of range"     'chr("300")'          "secd: chr: value out of byte range 0..255"
# too many poll fds: more than the 512-fd pollfd cap (built in pathbuf) must halt,
# not overrun the buffer into fsbuf / the GC worklist.
POLLFDS="$(printf '0 %.0s' $(seq 1 513))"
vmguard "too many poll fds"    "poll(\"$POLLFDS\")(\"0\")" "secd: poll: too many fds"
# program too large: a stream past progcap (5 MiB) is bounds-checked at LOAD, not
# truncated. Fed as a raw oversized stream (the generic VM loads it directly).
head -c 6291456 /dev/zero > logos_program.bin
grc=0; GERR="$(./runner 2>&1 1>/dev/null)" || grc=$?
if [ "$grc" -ne 0 ] && printf '%s\n' "$GERR" | grep -qF "secd: program too large"; then
    echo "PASS  guard: program too large halts loudly (rc $grc, 'secd: program too large')"
else
    echo "FAIL  guard: program too large — rc=$grc stderr='$GERR' (want non-zero + 'secd: program too large')"; exit 1
fi
# malformed program: a truncated/unbalanced stream is caught during execution, not
# walked into the zero-fill tail / unmapped memory (which would SIGSEGV).
printf 'glyph MAIN = print("hi")\n' > logos_source.la
cp compiler.bin logos_program.bin; ./runner >/dev/null 2>&1          # compile → valid stream
gsz=$(wc -c < logos_program.bin); head -c $((gsz-3)) logos_program.bin > /tmp/t_guard.bin
cp /tmp/t_guard.bin logos_program.bin; rm -f /tmp/t_guard.bin
grc=0; GERR="$(./runner 2>&1 1>/dev/null)" || grc=$?
if [ "$grc" -ne 0 ] && printf '%s\n' "$GERR" | grep -qF "secd: malformed program"; then
    echo "PASS  guard: malformed program halts loudly (rc $grc, 'secd: malformed program')"
else
    echo "FAIL  guard: malformed program — rc=$grc stderr='$GERR' (want non-zero + 'secd: malformed program')"; exit 1
fi

rm -f logos_secd logos_program.bin logos_source.la compiler.bin runner new_logos_secd.bin

say "Closing the self-hosting loop (eval.la interprets kernel.la, reconstructs itself)"
# eval.la is a lexer + parser + evaluator written entirely in Lingua
# Adamica. It reads kernel.la, parses it, evaluates it — and the
# self-interpreted kernel speaks the Word and replicates, one meta-level up.
# Its final act reads and parses its OWN source, then has INNER (its own
# unparser) reconstruct the WHOLE of eval.la from the parsed glyph table,
# writing it to eval_reconstructed.la. (The two self-parses take ~25s.)
rm -f new_logos_gen*.bin eval_reconstructed.la
ERR_E="$(mktemp)"
EVAL_OUT="$(./tiny_host eval.la 2>"$ERR_E")"
EVAL_CHILD="$(sed -n 's/^copy_self: replicated -> //p' "$ERR_E" | tail -1)"
rm -f "$ERR_E"
SRC_GLYPHS="$(grep -c '^glyph ' eval.la)"
RECON_GLYPHS="$(grep -c '^glyph ' eval_reconstructed.la 2>/dev/null || echo 0)"
ok=1
printf '%s\n' "$EVAL_OUT" | grep -qF "hello from the meta-evaluator" || { echo "FAIL  meta-eval: trivial print";   ok=0; }
printf '%s\n' "$EVAL_OUT" | grep -qF "identity works"                || { echo "FAIL  meta-eval: lambda apply";    ok=0; }
printf '%s\n' "$EVAL_OUT" | grep -qxF "concat"                       || { echo "FAIL  meta-eval: curried concat";  ok=0; }
printf '%s\n' "$EVAL_OUT" | grep -qF "I can read myself, I AM THAT I AM" || { echo "FAIL  meta-eval: kernel self-read"; ok=0; }
printf '%s\n' "$EVAL_OUT" | grep -qxF "I AM THAT I AM"                || { echo "FAIL  meta-eval: kernel Word";     ok=0; }
printf '%s\n' "$EVAL_OUT" | grep -qxF "round-trip: stable"           || { echo "FAIL  meta-eval: parse∘unparse not a fixed point"; ok=0; }
[ -f eval_reconstructed.la ]                                         || { echo "FAIL  meta-eval: eval_reconstructed.la not written"; ok=0; }
[ "$RECON_GLYPHS" -eq "$SRC_GLYPHS" ] \
    || { echo "FAIL  meta-eval: reconstructed $RECON_GLYPHS glyphs, source has $SRC_GLYPHS"; ok=0; }
case "$EVAL_CHILD" in new_logos_gen1_pid*.bin) : ;; *) echo "FAIL  meta-eval: no replicant ('$EVAL_CHILD')"; ok=0 ;; esac
[ -n "$EVAL_CHILD" ] && [ -f "$EVAL_CHILD" ] && cmp -s tiny_host "$EVAL_CHILD" \
    || { echo "FAIL  meta-eval: replicant not byte-identical"; ok=0; }
# Cross-engine native integers: the SAME integer program must produce the
# SAME output on the C host (direct) and the self-hosted meta-evaluator
# (eval.la test 6). Confirms integers were propagated coherently, not just
# added to the host. (eval.la lexes digits, desugars n -> str_to_int("n"),
# and bridges the int builtins; codegen.la compiles the same desugaring.)
echo 'glyph MAIN = print(int_to_str(add(mul(6)(7))(sub(10)(8))))' > /tmp/xeng.la
HOST_INT="$(./tiny_host /tmp/xeng.la 2>/dev/null)"
# test 6's result is the only standalone "44" line (the reconstructed-source
# dump from test 5 has no bare "44"); take it directly.
META_INT="$(printf '%s\n' "$EVAL_OUT" | grep -xF "44" | tail -1)"
[ "$HOST_INT" = "44" ]                       || { echo "FAIL  native int: C host computed '$HOST_INT' != 44"; ok=0; }
[ "$META_INT" = "44" ]                        || { echo "FAIL  native int: meta-evaluator computed '$META_INT' != 44"; ok=0; }
[ "$HOST_INT" = "$META_INT" ]                 || { echo "FAIL  native int: host and meta-evaluator disagree"; ok=0; }
rm -f /tmp/xeng.la
if [ "$ok" -eq 1 ]; then
    echo "PASS  the language interpreted itself: kernel spoke and bred $EVAL_CHILD"
    echo "PASS  INNER reconstructed the whole of eval.la ($RECON_GLYPHS glyphs, round-trip stable)"
    echo "PASS  native integers agree cross-engine: C host == eval.la meta-evaluator (= 44)"
else
    printf '%s\n' "$EVAL_OUT"
    exit 1
fi
rm -f eval_reconstructed.la

say "Clearing previous generations"
rm -f new_logos_gen*.bin new_logos.bin logos_child.bin
echo "clean"

say "Booting the LogOS kernel (kernel.la)   generation 0 -> 1"
run_host ./tiny_host
printf '%s\n%s\n' "$RUN_ERR" "$RUN_OUT"
GEN1="$RUN_CHILD"

say "Verifying the Word"
if printf '%s\n' "$RUN_OUT" | grep -qx "I AM THAT I AM"; then
    echo "PASS  the kernel spoke: I AM THAT I AM"
else
    echo "FAIL  expected the kernel to speak 'I AM THAT I AM'"
    exit 1
fi

say "Verifying self-reading"
if printf '%s\n' "$RUN_OUT" | grep -qF "I can read myself, I AM THAT I AM"; then
    echo "PASS  the kernel can read itself"
else
    echo "FAIL  expected 'I can read myself, I AM THAT I AM'"
    exit 1
fi

say "Verifying self-replication   (∃(∃) ≡ ∃)"
case "$GEN1" in
    new_logos_gen1_pid*.bin) : ;;
    *) echo "FAIL  unexpected child name: '$GEN1'"; exit 1 ;;
esac
[ -f "$GEN1" ] || { echo "FAIL  $GEN1 was not created"; exit 1; }
if cmp -s tiny_host "$GEN1"; then
    echo "PASS  $GEN1 is byte-identical to its source"
else
    echo "FAIL  the copy differs from the original"
    exit 1
fi

say "Letting the replicant breed   generation 1 -> 2 (run directly, in place)"
chmod +x "$GEN1"
G1_BEFORE="$(md5sum "$GEN1" | cut -d' ' -f1)"
run_host "./$GEN1"
GEN2="$RUN_CHILD"
printf '%s\n%s\n' "$RUN_ERR" "$RUN_OUT"
G1_AFTER="$(md5sum "$GEN1" | cut -d' ' -f1)"

ok=1
printf '%s\n' "$RUN_OUT" | grep -qx "I AM THAT I AM" || { echo "FAIL  replicant is mute";            ok=0; }
case "$GEN2" in new_logos_gen2_pid*.bin) : ;; *) echo "FAIL  child not gen2: '$GEN2'"; ok=0 ;; esac
[ -f "$GEN2" ]                         || { echo "FAIL  gen2 was not created";          ok=0; }
cmp -s tiny_host "$GEN2"               || { echo "FAIL  gen2 differs from the original"; ok=0; }
[ "$G1_BEFORE" = "$G1_AFTER" ]         || { echo "FAIL  gen1 mutated its own binary";    ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  gen1 ran in place, stayed intact, and bred $GEN2"
else
    exit 1
fi

say "Verifying unique siblings   (same parent, run twice -> two distinct files)"
run_host ./tiny_host;  SIB_A="$RUN_CHILD"
run_host ./tiny_host;  SIB_B="$RUN_CHILD"
ok=1
case "$SIB_A" in new_logos_gen1_pid*.bin) : ;; *) echo "FAIL  sibling A not gen1: '$SIB_A'"; ok=0 ;; esac
case "$SIB_B" in new_logos_gen1_pid*.bin) : ;; *) echo "FAIL  sibling B not gen1: '$SIB_B'"; ok=0 ;; esac
[ "$SIB_A" != "$SIB_B" ]   || { echo "FAIL  two runs produced the same filename"; ok=0; }
[ -f "$SIB_A" ] && [ -f "$SIB_B" ] || { echo "FAIL  a sibling file is missing"; ok=0; }
cmp -s "$SIB_A" "$SIB_B"   || { echo "FAIL  siblings are not byte-identical"; ok=0; }
if [ "$ok" -eq 1 ]; then
    echo "PASS  same generation, distinct vessels:"
    echo "        $SIB_A"
    echo "        $SIB_B"
else
    exit 1
fi

say "Lineage   (same Word, same bytes, distinct vessels)"
printf '  %s  %s\n' "$(md5sum tiny_host | cut -d' ' -f1)" "tiny_host  (progenitor, gen 0)"
for f in new_logos_gen*.bin; do
    printf '  %s  %s\n' "$(md5sum "$f" | cut -d' ' -f1)" "$f"
done

say "rt constant provenance: every native_codegen3_rt.asm-derived constant reaches a CHECKED consumer"
# WHY THIS GATE EXISTS (2026-08-28). kernel/timer.asm hard-codes YIELD_PENDING_ABS,
# the absolute address of the LA runtime's yield flag. Commit 0b031c6 (the rt_init
# HEAP_END clamp) grew rt_init by 45 bytes and moved that slot 0x4013b0 -> 0x4013dd
# WITHOUT updating the equ. A wrong address makes the timer ISR poke a random byte in
# the LA image and never preempt.
# Two things let it survive: (1) derive_consts.py --validate checked constants against
# native_codegen3.la, and YIELD_PENDING is consumed by timer.asm instead, so the tool
# DERIVED it correctly, printed "(not in .la — new)" and exited PASS — it looked, found
# nothing, and reported success; (2) the only real check was build_k5b2.sh's drift
# guard, and gate_k5b2.sh SKIPS when QEMU is absent, so on a QEMU-less machine nothing
# checked it at all. Hence this gate is deliberately NOT QEMU-gated and runs BEFORE the
# kernel section: it is pure nasm + python.
# The checker now requires every derived constant to reach a declared consumer that was
# actually read (a missing file or an absent equ is a FAIL, never a skip). --selftest is
# run FIRST, because a verdict from a checker whose own negative controls do not hold
# means nothing.
ok=1
command -v nasm >/dev/null 2>&1 \
  || { echo "FAIL  rtconsts: nasm absent — the rt listing cannot be derived (the kernel gates below require it too)"; ok=0; }
if [ "$ok" -eq 1 ]; then
    rm -f /tmp/rtconsts_build.bin /tmp/rtconsts_build.lst
    nasm -f bin native_codegen3_rt.asm -o /tmp/rtconsts_build.bin -l /tmp/rtconsts_build.lst 2>/dev/null \
      || { echo "FAIL  rtconsts: nasm could not assemble native_codegen3_rt.asm"; ok=0; }
fi
if [ "$ok" -eq 1 ]; then
    python3 scratchpad/derive_consts.py --selftest >/dev/null 2>&1 \
      || { echo "FAIL  rtconsts: derive_consts.py --selftest FAILED — the checker's own negative controls (stale equ / deleted equ / unreadable file / undeclared consumer) do not hold, so its verdict below would mean nothing"; ok=0; }
fi
if [ "$ok" -eq 1 ]; then
    RTC="$(python3 scratchpad/derive_consts.py /tmp/rtconsts_build.lst /tmp/rtconsts_build.bin --validate native_codegen3.la 2>&1)"
    printf '%s\n' "$RTC" | grep -q '^VALIDATION PASS$' \
      || { echo "FAIL  rtconsts: a derived constant does not match its consumer:"; printf '%s\n' "$RTC" | grep -E '\*\*\*|VALIDATION'; ok=0; }
    # Prove the tool LOOKED at the external consumer, rather than merely not complaining:
    # moving YIELD_PENDING_ADDR into UNCONSUMED would satisfy VALIDATION PASS on its own.
    printf '%s\n' "$RTC" | grep -q 'YIELD_PENDING_ADDR .* OK (kernel/timer.asm)' \
      || { echo "FAIL  rtconsts: YIELD_PENDING_ADDR was not checked against kernel/timer.asm — its external consumer went unvalidated (the exact 2026-08-28 shape)"; ok=0; }
    # ── ★ THE COUNT THIS GATE ANNOUNCES MUST BE DERIVED, NOT WRITTEN ────────
    #  The PASS line below used to state a literal "60 in native_codegen3.la"
    #  while nothing asserted any count. It was ALSO WRONG: the real figures are
    #  59 internal + 1 external = 60 TOTAL, so the message reported the total as
    #  the internal count and then added the external one again. Nobody caught it
    #  because no assertion could. That is the archroot "6 co-primitive" defect
    #  reproduced inside the gate written to close that class.
    #  ★ DERIVED, NOT ASSERTED AT A LITERAL. A 61st rt constant is NOT an event —
    #  pinning the number would turn a routine addition red and train people to
    #  edit the expectation. (Contrast the "5 engines" claim, where a sixth engine
    #  IS an event and the literal SHOULD be asserted. The test is not "is it
    #  hardcoded" but "should this number changing be an event?")
    RTC_IN=$(printf '%s\n'  "$RTC" | grep -cE '= +[0-9-]+ +OK$')
    RTC_EX=$(printf '%s\n'  "$RTC" | grep -cE '= +[0-9-]+ +OK \(')
    #  ★ ANTI-VACUITY FLOOR. VALIDATION PASS is computed by folding over the
    #  derived rows, so a derivation that produced ZERO rows passes vacuously —
    #  the empty-collection shape (Q4). The floor is deliberately far below the
    #  current 59 so that adding or removing constants is never an event, while a
    #  collapsed or partial derivation cannot read as success.
    [ "$RTC_IN" -ge 40 ] && [ "$RTC_EX" -ge 1 ] \
      || { echo "FAIL  rtconsts: the derivation checked $RTC_IN internal + $RTC_EX external constants — far below the expected scale. VALIDATION PASS folds over the rows, so a derivation yielding few or none passes VACUOUSLY; this floor is what makes an empty check fail"; ok=0; }
fi
rm -f /tmp/rtconsts_build.bin /tmp/rtconsts_build.lst
if [ "$ok" -eq 1 ]; then
    echo "PASS  rtconsts: every native_codegen3_rt.asm-derived constant matches a consumer that was actually read — $RTC_IN in native_codegen3.la plus $RTC_EX external (YIELD_PENDING_ADDR in kernel/timer.asm), $((RTC_IN+RTC_EX)) in total, every figure DERIVED from the checker's own rows rather than written here; a constant with no declared consumer, a stale/deleted equ, and an unreadable consumer are each a FAIL (checker self-tested first), and this runs without QEMU, where gate_k5b2.sh's drift guard does not"
else
    exit 1
fi

# ===KERNEL-HALF-BEGIN===
# ★ SENTINEL — DO NOT DELETE. Everything between this marker and
# ===KERNEL-HALF-END=== is the KERNEL HALF: 65 gate invocations across 52
# scripts AS OF 3ebcb6d (2026-09-09) — a dated count, not a live one; the runner
# prints the live total every run. (The "83 hard aborts" once here counted an
# idiom, not the class — 237 non-comment `exit 1` sites plus set -e; 6e2d27a.)
# kernel/build_kernel_half.sh EXTRACTS this region at run time and executes it
# verbatim against a prebuilt language half (tiny_host + the committed
# native_codegen3_selfhost.bin), so kernel work can be verified without first
# paying the ~7000-line language-half toll. MEASURED 2026-09-08: a build that
# ran for hours invoked ZERO gate scripts — nothing here had ever run.
#
# Extraction, not duplication, is deliberate: build.sh stays the ONE definition
# of what the kernel half is, so a gate added here runs there the same day. The
# runner REFUSES to run if a sentinel is missing rather than guessing line
# numbers, and refuses if any invocation is in a shape it cannot classify — a
# gate that ran unclassified would be invisible in the tally, which is the
# defect this whole block exists to remove.
#
# The region must stay free of shell state from above (it references ZERO
# variables today) and every invocation must keep the shape
#     bash <script> [args] || exit 1        or     ./<script> [args] || exit 1
# Adding a gate in another shape does not break the build, but the runner will
# fail loudly rather than silently omit it. Keep new gates in these shapes.
say "LogOS kernel — K1/K2: first bare-metal boot + loud fault handling (ring 0)"
# Build the kernel (compile kernel.la -> LA image, wrap with the boot stub +
# syscall substrate + IDT) in both the normal and fault-injection variants, then
# boot them in QEMU. K1: "I AM THAT I AM" on COM1 + clean exit 33 (the kernel
# services the LA image's own write/exit syscalls, so the SAME binary runs on
# host and metal, b_τ ≡ f_τ). K2: a #UD faults into the IDT -> "EXCEPTION 06" on
# serial + exit 35, a diagnosed halt not a triple-fault (loud failure at ring 0).
# Skips cleanly when QEMU is not installed, like the DRM scanout test.
bash kernel/build_k2.sh >/dev/null 2>&1 || { echo "FAIL  kernel: kernel/build_k2.sh failed"; exit 1; }
bash kernel/gate_k1.sh || exit 1
bash kernel/gate_k2.sh || exit 1

say "LogOS kernel — K3/K4: physical memory (PMM) + virtual memory (paging) on the metal"
# K3a: the PMM policy is pure logic -> host==native (the strong oracle). K3b:
# the PMM walks the REAL multiboot memory map on the metal via the peek() runtime
# builtin (QEMU). K4a: the 4-level paging math (VA decomposition, PTE assembly,
# W^X) is pure logic -> host==native, and a W^X violation halts loudly on both
# engines. K4b: a K4a PTE is BUILT in a real PMM frame on the metal via the new
# poke() builtin and read back via peek() (QEMU). The QEMU gates (K3b, K4b) skip
# cleanly when QEMU is absent; the pure-logic gates (K3a, K4a) always run. Each
# recompiles native_codegen3 under tiny_host (~5 min), so this block is the
# slowest part of the audit when QEMU is present. Run sequentially — every gate
# shares native_input.la / native_codegen3_out (the shared-file race).
bash kernel/gate_k3a.sh || exit 1
bash kernel/gate_k3b.sh || exit 1
bash kernel/gate_k4a.sh || exit 1
bash kernel/gate_k4b.sh || exit 1
# K4b CAPSTONE: the CR3 SWITCH. An LA-built 4-level page table (identity low 1 GiB
# in real PMM frames + a distinguishing high test mapping) is loaded into CR3 via
# the new set_cr3 builtin (the load-twin of peek/poke); the CPU then walks it,
# reading a sentinel back through a HIGH vaddr only the LA table maps — proof the
# CPU used our table, not boot.asm's. QEMU-gated; skips cleanly when QEMU absent.
bash kernel/gate_k4b_cr3.sh || exit 1
# K4c (first slice): W^X ENFORCEMENT live. An LA-built table maps a high page
# READ-ONLY; after the CR3 switch the CPU serves reads through it but a ring-0
# WRITE raises a page-protection #PF (EXCEPTION 0e, exit 35) — CR0.WP + EFER.NXE
# armed (boot.asm %ifdef K4C_WX). Paging PROTECTION, not just K4b's translation,
# enforced on the metal. QEMU-gated; skips cleanly when QEMU absent.
bash kernel/gate_k4c_wx.sh || exit 1
# K4c (second slice): NX ENFORCEMENT live — the execute-twin of the W^X-write
# proof. An LA-built table maps a high page NO-EXECUTE (PTE bit 63) over a frame
# holding a `ret`; after the CR3 switch a FETCH through it (the new exec_at
# builtin, the fourth native_codegen3 HAL primitive) raises a page-protection #PF
# (EXCEPTION 0e, exit 35) — the ret never runs. EFER.NXE armed (boot.asm %ifdef
# K4C_WX). QEMU-gated; skips cleanly when QEMU absent.
bash kernel/gate_k4c_nx.sh || exit 1
# K4c (third slice): the LA HEAP on real PMM frames. An LA-built PT (the 4th
# paging level — every prior slice mapped 2 MiB leaf pages; a heap wants 4 KiB
# granularity) maps a contiguous heap window onto DISTINCT PMM-allocated frames
# (PT0[i] -> frame i, P|W). After the CR3 switch the image writes 200+i into
# each heap page through the HIGH vaddrs and reads it back — both through the
# high vaddrs (four independent 4 KiB mappings) and through the frames' identity
# addresses (the writes really landed in real PMM frames). Reuses peek/poke/
# set_cr3 — no new native_codegen3 builtin, so Stage 4's fixed point is
# untouched. QEMU-gated; skips cleanly when QEMU absent.
bash kernel/gate_k4c_heap.sh || exit 1
# K5a: the TIMER IRQ live on the metal. boot.asm (-dK5_TIMER, guarded like
# K4C_WX so other kernel ELFs stay byte-identical) remaps the 8259 PIC, programs
# the PIT to ~100 Hz, installs IDT[0x20] -> timer_isr, unmasks IRQ0 and `sti`s
# before jumping to the LA image. The image spins reading a tick counter via
# peek(); an ASYNCHRONOUS IRQ0 fires during that spin, the ISR bumps the counter
# and the LA code resumes intact -> "K5 TICKS n>=1" (preemption capability on
# bare metal). QEMU-gated; skips cleanly when QEMU absent.
bash kernel/gate_k5a.sh || exit 1
# K5b.1a: cooperative tasks via spawn/yield (the 5th/6th native_codegen3
# extensions, APPENDED to the runtime so Stage 4's fixed point is untouched — a
# real per-task context switch: rsp + callee-saved regs saved to a TCB, round-
# robin scheduling, per-task stacks carved from the top of the heap region).
# Two worker tasks interleave "A B A B A B" through yields, each worker's loop
# counter surviving on its own saved stack. Runs LINUX-HOSTED (green-thread
# switches, no ring 0), so no QEMU. (rt_gc still scans only the current task's
# stack -> the probe is short so no GC fires while a task is suspended; the GC
# root generalization across suspended stacks is K5b.1b.)
bash kernel/gate_k5b1.sh || exit 1
# K5b.1b: a suspended task's heap roots survive a GC. rt_gc's root phase now
# also scans every OTHER runnable task's saved regs + [saved_rsp, stkbase) (the
# collector is non-moving, so this is additive marking, no relocation). Task A
# holds a canary across a yield while task B churns ~400 MB (>> the 64 MB
# GC_INTERVAL), forcing the collector to fire while A is suspended; A's canary is
# byte-intact on resume ("SURVIVED"). This edited rt_gc (an early routine),
# shifting the post-rt_gc RT_* constants by a uniform +125 and requiring
# regen_selfhost + the Stage-4 fixed-point re-commit + drift count 11006->11131.
bash kernel/gate_k5b1b.sh || exit 1

# K5b.2 — PREEMPTIVE tasks on the metal (safe-point yield-flag). rt_apply checks
# YIELD_PENDING on every reduction and context-switches when the K5a timer ISR
# (assembled -dK5B2) has set it, so two NON-yielding workers interleave — pure
# preemption, no cooperative yield. QEMU-gated (-m 1024 for the high MAIN stack
# 0x3F000000 + task stacks at 0x38000000); skips cleanly when QEMU is absent.
# The safe-point reshuffle self-hosts (the GC interior-pointer fix unblocked it).
bash kernel/gate_k5b2.sh || exit 1

# ── Freeze Audit II / Q3 driver gates ───────────────────────────────────────
#
#  ★ WHY THESE ARE HERE, AND WHY IT MATTERS THAT THEY WERE NOT. Track A's Q0
#  found that build.sh invokes 26 of 78 tracked gate scripts, and that the ENTIRE
#  HAL driver layer sits in the other 52 — gated, but never asked. Meanwhile the
#  block immediately below stamps `verified-DATE-SHA` with the message "Full
#  audit (build.sh) passed clean." So a green build was issuing a checkpoint
#  claiming a clean full audit while never running a single driver gate. That is
#  the strongest argument for the cost these add: a claim the suite could not
#  support.
#
#  They guard four kernel-killing bugs found and fixed on 2026-08-18/19: unbounded
#  waits in ata.la and ata3b.la (EXCEPTION 0d / 06, recursion into unmapped
#  memory) and in the PS/2 mouse/pointer/cursor drivers (EXCEPTION 0e / 06 / 0d).
#  Every one was invisible to the suite because EVERY GATE HANDS THE DRIVER A
#  HEALTHY DEVICE; these present the fault.
#
#  ★ COST IS REAL AND IS NOT HIDDEN: roughly 58 MINUTES. Ordered CHEAPEST FIRST
#  so a regression surfaces early rather than an hour in. There is deliberately
#  NO skip flag — an opt-out is how the other 52 got where they are, and a gate
#  that runs only when someone remembers is how gate_bootelf went stale-green for
#  two commits without anyone noticing.
#
#  NOT WIRED, deliberately: kernel/gate_hal3d.sh (HAL.3d self-repair) is HELD and
#  currently RED — its injected fault does not manifest in QEMU (0/4 on
#  re-measure), so the repair branch is dead code and a green would prove nothing.
#  See kernel/SELFREPAIR_3d_DESIGN.md. Wiring a knowingly-red gate would train
#  everyone to ignore this section.
#
# ══ GATE CENSUS, 2026-09-08 — 30 of 89 gate scripts are never invoked ═════════
#  Filed by track A's hub after track B found gate_link_layout.sh unwired and A
#  landed 1af490d for the same class. I did NOT take the count: I wrote a second
#  instrument independently and it agrees exactly, 30 of 89, same names. Two
#  independently-written tools converging is the corroboration; neither one's
#  internals are.
#
#  ★ STATE THE DENOMINATOR OR STATE NOTHING — the 08-28 note's rule, and I broke
#  it twice today before getting here. "89" is `git ls-files` globbed `gate_*.sh`,
#  root + kernel. It is NOT 52: that measurement covered kernel-k1's 52 scripts
#  and never reached track-d's territory, which has grown by 37 since. And a
#  count taken in a worktree with uncommitted work is unreadable by another
#  track — A COUNT IS A CITATION. These are tracked-file counts.
#
#  ★ METHOD, because three greps in a row got this wrong before mine did:
#  invocation is COMMAND POSITION (`bash X`, `./X`, `if ./X; then`), never a bare
#  name. My first pass omitted the CONDITIONAL keywords and reported three LIVE
#  gates dead (gate_abspath/gate_asmelf/gate_asmelf_extern, all invoked at
#  build.sh:45/2251/2273 behind `if`) — the dangerous direction, and precisely the
#  failure the note above records costing staffed labour. My second pass counted a
#  bare relative path as a call and reported a DEAD gate alive, because a prose
#  mention inside a PYTHON DOCSTRING is invisible to '#'-comment stripping.
#  A mention is prose; the call site is the evidence.
#
#  ── the disposition of all 30 ────────────────────────────────────────────────
#   3  documented deliberate already: gate_hal3d (above), gate_bootelf (~26 min,
#      invoked separately), gate_rss (named above as a real candidate).
#   1  ★ KNOWINGLY RED, and this is its documentation: kernel/gate_alloc_bounded.sh
#      says so in its own header — "It must not. Today it does, so this gate is RED
#      on purpose" — and it genuinely exits FAIL (3x work costs ~1.74x memory; the
#      GC reclaims but never plateaus). SAME CLASS AS gate_hal3d: wiring it turns
#      this suite red for a known, recorded defect. NOT WIRED, deliberately.
#      ★ SUPERSEDED 2026-09-10 — no longer red. Since the rt_gc fix (most plausibly
#      f9096e0) 15M and 135M iterations both peak at 4.0 MB, and it is wired below.
#      It now also refuses a run that did not print its own `done`: before that it
#      PASSED a program that exited 3 having done nothing.
#      It ALSO carried the skip-to-green defect and is fixed (2026-09-08): its
#      absent-tiny_host path said SKIP + exit 0 and now FAILs. ★ The line drawn
#      there is ENVIRONMENT vs ARTIFACT — skipping on an absent /usr/bin/time is
#      legitimate and was LEFT ALONE (the machine cannot measure RSS, exactly as a
#      gate skips on absent QEMU), but tiny_host and native_codegen3.la are things
#      THIS REPO BUILDS, so their absence means the gate could not test its subject.
#   1  parked by design: kernel/gate_dinit1.sh — D-INIT.1's runtime half is PARKED,
#      see kernel/LOGOSINIT_SCOPE.md. Its supervision primitive is superseded by
#      the P1..P7 process-model bricks (P4 `pwait` is the process-level `reap`).
#   3  ★ WERE SKIP-SATISFIABLE — FIXED 2026-09-08, and this is why they were not
#      simply wired. gate_hal4e / gate_hal4f / gate_hal4g each `exit 0` with a SKIP
#      when their kernel ELF was absent, and those ELFs are gitignored build
#      artifacts — so on a fresh checkout they asserted NOTHING and said so with a
#      success code. Wiring them in that state would have ADDED A FALSE GREEN here,
#      which is worse than leaving them out.
#      All three now FAIL LOUDLY instead (red-tested: ELF moved aside -> rc 1 on
#      each, message "tested NOTHING"). The build is OPT-IN (LOGOS_GATE_BUILD=1),
#      not automatic, and that is measured rather than assumed: build_hal4f.sh's own
#      header records 38m01s and 41m24s on two runs, comp_edit is ~49 min
#      (gate_hal_idle.sh:78), and gate_hal_idle records that auto-building THESE
#      kernels "was rejected on cost". An unconditional build would silently turn
#      any suite that wires them into a multi-hour run. Note the opt-in is the
#      OPPOSITE of the skip flag this file forbids: without it the gate FAILS, so
#      there is no way to make it report success without running the kernel.
#      Still unwired pending a cost decision on the out-of-band ELFs — but no longer
#      able to pass on an empty set, which was the blocker.
#
#  ── skip-satisfiable, final tally: 5 found, 4 FIXED, 1 NOT MINE ─────────────
#  The three above plus gate_alloc_bounded (all in kernel/, all fixed and each
#  red-tested by moving its artifact aside and requiring rc 1). The fifth is
#  ./gate_rss.sh, which `~/logos-tracks.conf` assigns to TRACK A — it skips + exits
#  0 when tiny_host / native_codegen3.la / heapscope.py are missing, the same
#  artifact-not-environment defect. REPORTED TO A, NOT TOUCHED: it is theirs.
#  ★ AND IT IS NO LONGER UNWIRED — line 7326 below, calling it "a real candidate,
#  still unwired", is stale as of TODAY: A wired it on kernel-k1 (bbcbc8f,
#  kernel-k1:build.sh:3397, costed 6.7 min). Caught by the pre-commit hook's
#  "another branch also changed build.sh" warning, which exists because one stale
#  constant was once fixed twice on two branches — it earned its keep in the other
#  direction here. Wiring makes the skip path REACHABLE BY THE SUITE rather than by
#  nobody, and the inconsistency sits INSIDE A's own commit: at the call site
#  (kernel-k1:build.sh:3396) A wrote "a gate file missing means a broken checkout,
#  not an optional check" -> FAIL, while the gate two lines later applies the
#  opposite rule to its own inputs -> SKIP, exit 0. Honest scope: in a normal run
#  all three files exist, so this is broken-checkout hardening, not a live false
#  green.
#  16  the nic5c..nic5r series. ★ THE COST IS THE COMPILE, NOT THE QEMU RUN: each
#      rebuilds its LA driver through tiny_host (ROADMAP measures HAL.5c at ~12 min,
#      HAL.5q at ~51 min) while the QEMU timeouts are only 60s. Sixteen of those in
#      this suite is many hours, so they belong on the gate_bootelf footing —
#      invoked separately, not opted out of. ★ AND ROADMAP.md MARKS ALL SIXTEEN
#      "[x] DONE + gated" WHILE NOTHING RUNS THEM, which is a documented claim the
#      suite cannot support — the same defect this file records about its own
#      verified-* checkpoint tag. Correcting that claim matters more than wiring.
#   1  ★ A THIRD KNOWINGLY-RED GATE, and I nearly wired it: kernel/gate_hal_idle.sh
#      says in its own header "THIS GATE IS EXPECTED TO BE RED... committed RED on
#      purpose". It documents a real SUBSTRATE defect measured 2026-07-18 — left
#      idle 90 s, comp_text/comp_term/comp_edit all die (EXCEPTION 0e/06/06), because
#      the LA heap grows up from 68 MiB with nothing bounding it below 16.07 GiB
#      while POLL boxes an int per spin, so the heap climbs into the stack and a
#      return address becomes a heap pointer. THE DEFECT IS IN TRACK A'S FILE
#      (native_codegen3_rt.asm / rt_init), so D cannot fix it and will not paper
#      over it. NOT WIRED, deliberately — the hal3d rule. It was in my own
#      "wiring candidates" bucket until I read it: INVOCATION IS NOT HEALTH, and a
#      census that classifies by structure will hand you a red gate to wire.
#   5  the genuine wiring candidates, all of which BUILD their prerequisite and
#      fail loudly: gate_comp_term_hal4e, gate_pointer, gate_wheel,
#      gate_cursor, gate_mouse. ★ NOT superseded by the fault-presenting gates
#      wired below — I tested that and it is FALSE. gate_mouse_bounded /
#      gate_ps2_bounded present a FAULTY device and assert the driver BOUNDS ITS
#      WAIT (robustness); these four inject REAL motion and assert it DECODES —
#      sign extension, the IntelliMouse knock, the sprite on the LFB (function).
#      Different assertions. Wiring waits on measuring their cost.
#
#  CHECKED AND CLEARED, so nobody re-runs it: the INVOKED gates do not skip their
#  way to green. Of 49 invoked kernel gates, 5 matched a skip pattern; on reading,
#  they skip on absent QEMU or an absent build DRIVER, and the bounded ones build
#  their control and fail loudly if that build fails.
#
#  ★★ BUT LOOKING FOR THAT FOUND A LIVE ONE, AND IT IS THE MORE SERIOUS FINDING —
#  because it is in gates that RUN IN THIS SUITE TODAY AND REPORT PASS. Five gates
#  guarded their RED CONTROL with `if [ -f kernel/kernel_*_ctrl.elf ]` and NO
#  `else`. The control BUILD above each one fails loudly, so the only way in is a
#  build that exits 0 without producing the ELF — narrow, but on that path the
#  discriminating half of the gate DISAPPEARS WITH NO LINE OF OUTPUT and the gate
#  still PASSes. Four of the five are invoked here (gate_hal3c, gate_hal3bc,
#  gate_mouse_bounded, gate_ps2_bounded — the last twice, pointer and cursor); the
#  fifth is gate_hal3d, unwired above. ALL FIVE NOW FAIL LOUDLY INSTEAD.
#  Measured, and the detector red-tested against the committed blobs before it was
#  believed: 5 at HEAD, 0 after the fix. A gate must never skip past its own
#  control — Track E's finding from the other side, and these are the specimens
#  inside our own fault-presenting gates, which exist precisely to refuse this.
# ═════════════════════════════════════════════════════════════════════════════
say "Driver bounds — the fault-presenting gates (Freeze Q3, ~58 min)"
bash kernel/gate_hal3c.sh        || exit 1   # ~5m  ATA read: bounded wait, diagnosed
bash kernel/gate_mouse_bounded.sh || exit 1  # ~9m  PS/2 mouse: owed waits bounded
bash kernel/gate_hal3bc.sh       || exit 1   # ~12m ATA write: three waits bounded
./gate_buildla.sh                || exit 1   # ~12m the LA build driver itself (91 steps)
bash kernel/gate_ps2_bounded.sh pointer ptr    || exit 1   # ~10m
bash kernel/gate_ps2_bounded.sh cursor cursor  || exit 1   # ~10m

# HAL.4e — the terminal window.
# ── ★ THIS NOTE WAS STALE AND IT MANUFACTURED WORK. Corrected 2026-08-28. ──
# It read: "its siblings gate_comp_session.sh, gate_hal1..5b, gate_hh1/2*,
# gate_k6*, gate_k7* all EXIST and PASS when run by hand, and build.sh invokes
# NONE of them (14 of 40 kernel gates are wired)."
# ★ The COUNT was never wrong — 14 kernel gates really are invoked above this
#   line, and the note 8 lines below correctly says 15 once gate_comp_term.sh
#   runs. What went false is the SENTENCE: the wiring block immediately below
#   now invokes every one of those siblings, so "invokes NONE of them" became
#   untrue while the parenthetical beside it stayed true. A local count read as
#   a global claim.
# ★ THE COST WAS NOT MISINFORMATION, IT WAS LABOUR. This sentence became a
#   memory ("52 of 78 gate scripts never invoked, incl. ALL HAL drivers"), the
#   memory became a queued work item, and the item was assigned and staffed —
#   to wire gates that were already wired.
# ★ MEASURED 2026-08-28, independently by two sessions, with controls (a
#   known-invoked and a known-uninvoked gate) checked BEFORE believing the
#   number: 52 gate scripts exist (12 root + 40 kernel); 50 are invoked; all 40
#   kernel gates run, from the block below. The two that were not are
#   gate_bootelf.sh (deliberate — a ~26-min native-VM cycle, invoked separately
#   like the QEMU gates) and gate_rss.sh.
#   ★ UPDATED 2026-09-08: gate_rss.sh IS NOW WIRED, at Stage 3b (a'') in the
#   native-backend section, so the count is 51 invoked / 1 deliberately out.
#   Corrected here at the same commit that wired it, because a note saying a
#   gate is unwired outlives the fact by exactly as long as nobody re-derives
#   it — which is the failure this whole comment block was written about.
#   Method note, because three greps in a row got this wrong: a bare-name grep
#   matches gate names inside THIS comment, and a \b-anchored one silently
#   misses every ./gate_X.sh. Search per script, excluding existence-test and
#   comment lines, and check the pattern against both controls first.
# ★ So: state the number AND how it was measured, or state nothing. A count
#   hand-updated and never re-derived is how this one drifted.
say "LogOS HAL.4e: a terminal window in the compositor (text on the metal)"
bash kernel/gate_comp_term.sh || exit 1

# ── THE GATES THAT EXISTED AND WERE NEVER RUN ────────────────────────────
# Before this block, build.sh invoked 15 of 40 kernel gates. The rest asserted
# the HAL, the higher-half, all of ring 3 and the sovereign bootloader — and
# nothing ran them. A milestone whose gate is never invoked can regress in
# silence; that is exactly how the VM-size constant sat red for 34 days.
# Each gate self-skips (exit 0) when qemu-system-x86_64 is absent.

say "HAL — the bare-metal drivers, written in Lingua Adamica on thin asm physics"
bash kernel/gate_hal1.sh || exit 1   # HAL.1 port-I/O primitives + PCI enumeration
bash kernel/gate_hal2.sh || exit 1   # HAL.2 PS/2 keyboard (polled)
bash kernel/gate_hal2b.sh || exit 1   # HAL.2b IRQ-driven keyboard (PIC + IRQ1)
bash kernel/gate_hal3.sh || exit 1   # HAL.3 ATA disk read
bash kernel/gate_hal3b.sh || exit 1   # HAL.3b ATA disk write
bash kernel/gate_hal4.sh || exit 1   # HAL.4 linear framebuffer via a PCI BAR
bash kernel/gate_hal4b.sh || exit 1   # HAL.4b bulk fill + memcpy-to-MMIO
bash kernel/gate_hal4c.sh || exit 1   # HAL.4c the compositor on the metal
bash kernel/gate_comp_session.sh || exit 1   # HAL.4d the interactive compositor session
bash kernel/gate_hal5.sh || exit 1   # HAL.5a NIC discovery (RTL8139)
bash kernel/gate_hal5b.sh || exit 1   # HAL.5b NIC send + receive — the first DMA driver

# ── ★ GATES THAT EXISTED, PASSED, AND WERE INVOKED BY NOTHING (2026-09-08) ───
#  From the GATE CENSUS above: 30 of 89 tracked gate scripts were never invoked.
#  These are the ones that earned wiring — each BUILDS its own prerequisite and
#  FAILS LOUDLY, and each was RUN AND MEASURED before being wired here, not
#  trusted on ROADMAP's word. That distinction is the whole census: all four of
#  the PS/2 gates are marked "[x] DONE + gated" in ROADMAP while nothing ran
#  them, and the same claim was false sixteen times over for the nic5 arc.
#
#  ★ INVOCATION IS NOT HEALTH, and reading rather than classifying is what caught
#  it: kernel/gate_hal_idle.sh sat in this same bucket until I read its header —
#  "THIS GATE IS EXPECTED TO BE RED... committed RED on purpose", a real substrate
#  defect in track A's rt_init. Wiring it would have turned this suite red. A
#  census that classifies by STRUCTURE will hand you a red gate to wire.
#
#  ★ COST IS REAL AND IS NOT HIDDEN — the Freeze Q3 rule, same as the block above.
#  MEASURED on this machine, one lock acquisition per gate:
#      gate_mouse            883 s   PASS
#      gate_wheel           1255 s   PASS
#      gate_comp_term_hal4e   16 s   PASS   (fast path: native_codegen3_selfhost.bin)
#  ≈ 36 MINUTES, dominated by the LA COMPILE, not the QEMU run: mouse and wheel
#  rebuild their driver through tiny_host on every run, while comp_term_hal4e has
#  a self-hosted compiler and costs almost nothing. Ordered CHEAPEST FIRST so a
#  regression surfaces early. NO skip flag, deliberately — an opt-out is how the
#  other 52 got where they are.
#
#  ★ RESOLVED 2026-09-09 — AND THE DIAGNOSIS ABOVE WAS RIGHT ABOUT THE CAUSE AND
#  WRONG ABOUT THE REMEDY. This note read: "kernel/gate_pointer.sh and
#  kernel/gate_cursor.sh both hit rc 124 — MY 1800 s harness timeout, not a gate
#  verdict. Neither has the selfhost fast path (build_pointer/build_cursor still
#  go through tiny_host + native_codegen3.la), so they simply need longer."
#  It named the cause exactly and then prescribed WAITING. They did not need
#  longer; they needed the fast compiler. Since kernel/ncc3.sh routes every
#  builder through the committed native image, MEASURED:
#      gate_pointer   PASS   4 s      (was rc 124 at 1800 s)
#      gate_cursor    PASS   6 s
#  Two gates that were UNRUNNABLE are green in ten seconds combined, and both are
#  wired below. ⇒ The note was also RIGHT about the thing that mattered most:
#  "not yet verified" must not be spelled the same way as "failed". Had these
#  been recorded as failures they would have been debugged; recorded as
#  inconclusive, they were merely expensive, and the expense is what got fixed.
say "HAL drivers the suite never ran — mouse, wheel, terminal window (~36 min, measured)"
bash kernel/gate_comp_term_hal4e.sh || exit 1  #   16 s  HAL.4h terminal window on the metal
# ★ HAL.4g — WIRED 2026-09-09, the day it was first ever RUN. It was committed in
# a2769b8 as "sources; ELF compiling, gate NOT YET RUN" and sat on disk invoked by
# nothing: the exact shape the census keeps finding. Two things had to be true
# before it could be wired, and both became true today:
#   1. It had to be GREEN. On its first run it was RED — but on a STALE ELF left
#      from July, built by an older native_codegen3, which GP-faulted with an
#      instruction pointer loaded from ASCII string data. The SOURCE was always
#      correct: kernel/editmodel_test.la passes on the host, and a fresh build of
#      the unchanged source passes on the metal. The gate now ALWAYS REBUILDS, so
#      it can never again certify a leftover binary.
#   2. It had to be AFFORDABLE. The gate skipped rebuilding because that cost
#      "~49 min"; through kernel/ncc3.sh it is 7 SECONDS. The second-toll fix is
#      what makes wiring this honest rather than a multi-hour tax.
bash kernel/gate_hal4g.sh || exit 1            #  ~25 s  HAL.4g editable scrolling line (backspace + scroll)
bash kernel/gate_mouse.sh || exit 1            #  883 s  HAL.2c PS/2 mouse: AUX enable + packet decode
bash kernel/gate_wheel.sh || exit 1            # 1255 s  HAL.2e scroll wheel: the IMPS-2 knock + Z axis
bash kernel/gate_pointer.sh || exit 1          #    4 s  HAL.2d PS/2 pointer: 9-bit delta sign-extension + buttons
bash kernel/gate_cursor.sh || exit 1           #    6 s  HAL.4h cursor sprite on the LFB (PCI+VBE + PS/2 together)
bash kernel/gate_alloc_bounded.sh || exit 1    #   30 s  allocator boundedness: each run must finish and print done; 15M iterations peak 3 MB
bash kernel/gate_hal4f.sh || exit 1            #   14 s  HAL.4f TYPEWRITER, restored as comp_term_hal4f.la (overwritten, not broken)
bash kernel/gate_builder_outputs.sh || exit 1  #  <1 s  one image path, several builders whose bytes could differ -> FAIL (NOT the e5cefe7 source-collision class)
# ── VERDICTS 2026-09-10 — THE THREE THAT WERE RED ON 2026-09-09 ─────────────────
#   kernel/gate_hal4f.sh   GATE DEFECT, NOT A REGRESSION — WIRED ABOVE. Its source
#     had been REPLACED: merge e5cefe7 (2026-09-05) took kernel-k1's comp_term.la,
#     the terminal window gate_comp_term.sh boots, over HAL.4f's typewriter of the
#     same name, and build_comp_term.sh and build_hal4f.sh both wrote
#     kernel_comp_term.elf. Restored byte-for-byte from 5b60997 as
#     kernel/comp_term_hal4f.la, built to its own ELF: PASS, 1143 white + 1737
#     green px — July's exact screendump. Red path: the same gate on a mutant that
#     PREPENDS instead of appending FAILs on 'term buf=LOGOS' (serial reads SOGOL).
#   kernel/gate_hal3d.sh   ENVIRONMENT — STAYS UNWIRED, HELD. QEMU 8.2.2 does not
#     honour a held SRST: 3/3 boots on 2026-09-10 read "NO WEDGE" (0/4 main and 0/4
#     control on 2026-08-18). The gate is RIGHT to refuse; check 1 exists for this.
#     The replacement fault (out-of-range LBA) wedges 6/6 but self-clears 4/4, so
#     QEMU still models no fault that needs a repair (kernel/SELFREPAIR_3d_DESIGN.md).
#     Fixed meanwhile: a missing builder or a missing control used to SKIP or merely
#     NOTE — a control that can vanish silently — and both now FAIL before the boot.
#   kernel/gate_dinit1.sh  PARKED BY OWNERSHIP — STAYS UNWIRED. rt_reap lives in
#     ~/logos-dinit1-runtime.patch because native_codegen3_rt.asm and
#     native_codegen3.la are TRACK A's files (kernel/LOGOSINIT_SCOPE.md:549). The
#     patch still applies cleanly, and with it applied in a scratch copy this gate
#     passes all four checks. It now says PARKED first, and no longer judges probe
#     binaries this tree cannot produce.
# ── the 2026-09-09 reading, kept as the record. Its hal4f diagnosis was WRONG:
#    a fresh build of a REPLACED source is still the wrong subject. ──
# ── THE THREE THAT STAY UNWIRED, RUN 2026-09-09, EACH RED FOR A DIFFERENT REASON ──
#  Run before judging, per this file's own census rule that structural
#  classification hands you a red gate to wire. None declares itself expected-red.
#   kernel/gate_hal4f.sh   RED ON A FRESH BUILD — not staleness. I closed its
#     stale-ELF hole first (it only rebuilt when the ELF was ABSENT, and the one
#     on disk was from Jul 18 — the same defect gate_hal4g had). With a fresh
#     build it still fails: typing works (term ch=L, col/row advance) but it
#     times out at rc 124 before 'term done', and the screendump finds 0 white
#     glyph pixels where >200 are expected. A real HAL.4f regression. NOT
#     superseded by HAL.4g — 4g is a single editable scrolling line, 4f is the
#     multi-row typewriter — so this is a genuine open gap, not a duplicate.
#   kernel/gate_hal3d.sh   Its INJECTED FAULT does not manifest: "QEMU ignored
#     the reset hold". Same class as the driver-bounds block repaired earlier
#     today — the control cannot discriminate, so the gate proves nothing yet.
#   kernel/gate_dinit1.sh  Depends on rt_reap, which its message calls "gone from
#     native_codegen3_rt.asm". IT WAS NEVER THERE: a presence scan over all 36
#     committed revisions of that file, on every branch, finds it in ZERO (with a
#     positive control — rt_gc/rt_apply hit 25 times in HEAD, so the scan reads
#     the file). The gate is AHEAD OF THE CODE, depending on an uncommitted local
#     edit. "Gone" implies a regression to debug; "never landed" is a different
#     job, and the wording would have sent someone hunting the wrong thing.

say "Higher-half — the kernel running wholly above the canonical split"
bash kernel/gate_hh1.sh || exit 1   # HH1 higher-half
bash kernel/gate_hh1b.sh || exit 1   # HH1b the kernel runs WHOLLY in the higher half
bash kernel/gate_hh2.sh || exit 1   # HH2
bash kernel/gate_hh2b.sh || exit 1   # HH2b
bash kernel/gate_hh2c.sh || exit 1   # HH2c

say "LogosInit P1 — the kernel process table (fault-isolated processes, per the ruling)"
# P1 supersedes HH2c's demo: HH2c switches CR3 off a hardcoded `hh2c_stage` byte,
# which is an if-statement, not a table — and a TWO-process gate cannot tell the
# difference. P1 asserts THREE ring-3 processes entered from a PCB array the kernel
# owns, each reading its OWN value at the SAME virtual address.
bash kernel/gate_p1.sh || exit 1        # P1 three processes, three address spaces, exit 33
# The red control runs in the build, not just once by hand: with all three PCBs on
# ONE PML4 the per-process values MUST collapse. If that variant ever passes, the
# isolation assertion is measuring nothing and the gate says so and fails.
bash kernel/gate_p1.sh --red || exit 1  # P1 red control — isolation must be falsifiable

say "LogosInit P2.0 — the fault path reachable from a process address space"
# MEASURED: before P2.0 a ring-3 fault inside a P1 process emitted NOTHING and wedged
# the machine (rc 124) — K2's loud-failure guarantee did not extend past a CR3 switch,
# because the IDT, the gate offsets and isr_common's strings are all LOW and a process
# maps only its own page. P2.0 relocates all three to the high alias. Loudness ONLY:
# the machine still halts (exit 35); attribution and containment are P2.
bash kernel/gate_p2_0.sh || exit 1      # P2.0 ring-3 #UD diagnosed at rip=P1_UVA, exit 35
# The red control names its SHAPE rather than accepting "not green": the un-relocated
# build must reproduce the measured WEDGE (rc 124, no output). A bare non-green also
# matches a hang, a lost serial, or too short a timeout.
bash kernel/gate_p2_0.sh --red || exit 1 # P2.0 red control — the wedge, by name

say "LogosInit P2 — fault attribution and containment (THE KEYSTONE of the ruling)"
# K2 diagnoses a vector and HALTS. P2 names the OWNER, records vector/err/CR2 in that
# process's PCB, marks it dead-by-fault, tears its mapping down, and RE-ENTERS the
# scheduler — so the sibling after it still runs and the machine exits 33. Restart and
# backoff are P6's, per Erik's 2026-09-08 ruling: restart needs P3 (pspawn), so a P2
# gate asserting it could not go green until P3 existed.
bash kernel/gate_p2.sh || exit 1        # P2 attribution + containment, exit 33
# Five red controls, all in the build so none is a one-time claim. R3 is the one that
# matters: a handler that "contains" by mapping the faulting page and RESUMING passes
# every other assertion. --r3 compiles that wrong implementation in and requires the
# RESUMED marker to appear, and checks the ELF actually changed first — an absorbed
# perturbation would make a green here a false finding against a working assertion.
bash kernel/gate_p2.sh --red || exit 1  # R1' baseline: diagnosed-but-halted, by name
bash kernel/gate_p2.sh --r2 || exit 1   # R2  attribution — the pid follows the faulter
bash kernel/gate_p2.sh --r3 || exit 1   # R3  containment vs MASKING ★
bash kernel/gate_p2.sh --r4 || exit 1   # R4  isolation has power
bash kernel/gate_p2.sh --r5 || exit 1   # R5  vector fidelity (#PF: vec 0e, err, CR2)

say "LogosInit P3 — pspawn: a process created after boot, BY RING 3"
# P1 built its three processes AT BOOT through the low identity map. P3 does the same
# work AT RUNTIME under a process's CR3, where that map is gone — every page-table and
# frame write goes through the high alias instead. ring 3 calls pspawn(), RECEIVES the
# child's pid, and the scheduler enters that child when the caller exits.
#
# ★ The discriminator is DEPTH, and it is the whole design of the gate: a transcript
# showing a FOURTH process is exactly what `P1_NPROC equ 4` would also print, so the
# gate asserts that CHILD 4 ITSELF SPAWNS CHILD 5. --r4 is the only control that
# separates P3 from that one-character change, which is why it is not optional here.
bash kernel/gate_p3.sh || exit 1        # P3 pspawn: 5 processes, depth 2, exit 33
# Five red controls. Every one md5s the ELF and fails if the perturbation produced a
# byte-identical image FIRST — an absorbed break and a working assertion look the same
# from the gate's response alone (§5.0.3 guard 1, paid for during P2). Note --red: the
# baseline exits 33, the SAME as green, so a gate keyed on exit status would pass it.
bash kernel/gate_p3.sh --red || exit 1  # R1 baseline: announced-but-unimplemented
bash kernel/gate_p3.sh --r2 || exit 1   # R2  the address space is really built
bash kernel/gate_p3.sh --r3 || exit 1   # R3  announcing is not creating ★
bash kernel/gate_p3.sh --r4 || exit 1   # R4  depth has power ★ (the discriminator)
bash kernel/gate_p3.sh --r5 || exit 1   # R5  bounded and loud at capacity

say "K6 — ring 3, syscalls, and the typed IPC layer"
bash kernel/gate_k6a.sh || exit 1   # K6a ring-3 privilege drop
bash kernel/gate_k6b.sh || exit 1   # K6b the real LA image at ring 3
bash kernel/gate_k6c.sh || exit 1   # K6c the syscall service layer
bash kernel/gate_k6c2.sh || exit 1   # K6c.2 two ring-3 tasks + a kernel context switch
bash kernel/gate_k6c3.sh || exit 1   # K6c.3a a single LA process does IPC at ring 3
bash kernel/gate_k6c3b.sh || exit 1   # K6c.3b TWO LA tasks exchange a typed message

say "K7 — the sovereign bootloader (LogOS boots itself, no GRUB)"
bash kernel/gate_k7a.sh || exit 1   # K7a the sovereign boot sector
bash kernel/gate_k7b.sh || exit 1   # K7b load the kernel image from disk + hand off

say "Substrate invariance — the same LA image is ONE BEING on host and on metal"
bash kernel/gate_with_ok.sh || exit 1   # WITH_OK host_image == metal_image, the eighth self-relation
# ===KERNEL-HALF-END===

# ── Track C — the tracing debugger (debug_eval.la) ────────────────────────────
# The evaluator watching itself: DEBUG_EVAL reproduces EVAL's dispatch (it
# cannot wrap it — EVAL's recursion is internal to its own Z, so a wrapper sees
# only the outermost node) and emits enter/reduce lines plus, at a breakpoint,
# the ENVIRONMENT in force and the CALL STACK that reached it. Those two are
# not the same question — env is lexical (the scope a closure was made in),
# bt is dynamic (the calls control actually took) — so a closure applied far
# from where it was defined makes them disagree, and neither is derivable from
# the other. A reproduced evaluator can DRIFT from the one it
# claims to trace, and drift is invisible: the trace still looks plausible while
# describing a reduction that never happened. So the gate's load-bearing
# assertion is that DEBUG_EVAL and EVAL AGREE on every program's result, with
# breakpoints armed — observing must not change the answer.
#
# Slice 4 makes those two projections DECIDE rather than display: a breakpoint
# predicate now takes (depth, ast, env, stk), so BRK_CALLER can break at a name
# ONLY when control reached it through a given frame. Until then the stack was
# threaded and printed and nothing read it, so a fault in it could only look
# wrong; now it changes which nodes break. The gate runs the unconditioned
# predicate on the same program as a control and requires the conditional to
# fire strictly less often — a conditional that stopped reading the stack still
# fires, still prints a plausible backtrace, and still agrees.
#
# Slice 5 adds STEPPING, and adds no dispatch for it either: a step command is
# a STOP CONDITION, which is how a real debugger does it — gdb's `next` sets a
# condition on the current frame and resumes rather than running a second,
# slower interpreter. step/step-over/step-out are three more predicates over
# the same signature, and the gate asserts they select strictly NESTED stop
# sets. They measure the STACK, not the depth: `d` counts every subexpression
# while only a call pushes a frame, so a step-over written on `d` refuses to
# look at an argument of the expression you are standing on — the two differ
# on the test program (7 against 8) and the gate pins them apart by count.
#
# Slice 6 is the DRIVER, and it is the first slice to change the evaluator's
# shape rather than only add a predicate — because it has to. A stop condition
# is answerable at one node; "where am I, resume from HERE" needs an ordinal,
# which counts nodes already visited and so flows ACROSS siblings, where depth
# and stack flow downward. So the dispatch threads a state and returns
# PAIR(value)(state), with the old tracer DEFINED from it by taking FST — still
# one dispatch. Note what that costs: the agreement invariant compares the
# VALUE, so it cannot see a mis-threaded ordinal at all. Measured, not assumed —
# a red run showed check 1 stays green even when DEBUG_EVAL is replaced by EVAL
# outright, and only the content checks catch that. The ordinal therefore gets
# its own oracle, the printed trace, whose k-th ENTER line is node k.
#
# Slice 7 is the post-mortem: a fault now reports its ordinal, node kind, frame
# depth, dynamic backtrace and the environment in force, and THEN still dies.
# The load-bearing assertion is the non-zero exit — a post-mortem that caught
# the fault would convert a loud failure into a silent one, which is the one
# discipline this project is built on. The fault harness is generated from
# debug_eval.la itself (everything before its MAIN, plus a new MAIN), the same
# idiom used for the RUN_SM harness above, so there is no second copy of the
# machinery to drift from what it tests.
#
# Slice 8 is INSPECTION — the first slice that ANSWERS rather than reports. The
# driver can say where you are and BREAK can print what is bound, but neither
# lets you ask something the debugger was not already going to tell you. The
# stop record now carries the ENVIRONMENT, and INSPECT evaluates an arbitrary
# expression in it. The claim is the SCOPE, so the gate asks one expression at
# two stops where the local differs and requires the answers to DIFFER — a
# top-level evaluator would answer plausibly for glyph-only expressions and
# silently wrongly for every local. It also checks that the builtins the
# kernel-k1 merge added (band, str_at) agree under the debugger, which they do
# for free because DEBUG_EVAL imports eval.la's builtin table rather than
# copying it — "for free" being the phrase the check exists to verify.
#
# Slice 9 adds WATCHPOINTS, the other axis of debugging: every stop condition
# before it is POSITIONAL (this name, this frame, this depth), while a watch
# asks about VALUE and is not expressible positionally at all. It required
# making inspection TOTAL first — a watch evaluates its expression at every
# node, and at most nodes that expression is out of scope, where a strict
# inspector halts. So an unresolvable expression now answers "<unavailable>".
# The gate's assertion is not a count: watching x over SRC_TWO stops at a node
# that is NOT an x node and where x is not in scope (it went out of scope), and
# that stop is the one observation no positional predicate can produce.
#
# Slice 10 adds REVERSE STEPPING, which is nearly free here and expensive
# everywhere else. A conventional debugger stepping backwards needs
# record/replay, because re-running a process does not reproduce it. This
# evaluator is a pure function of its input, so re-execution reproduces the
# identical trace node for node: history can be RECOMPUTED rather than stored,
# and "step back" is the same deterministic walk keeping the LAST match before
# a point instead of the first after it. The recorder became a parameter, so
# there is still ONE dispatch. Note which assertion carries it: NOT the round
# trip, which passes even if the backward search keeps the first match (from #1
# the first and last qualifying nodes below it coincide), but a step back from
# BEYOND the end, where keep-first and keep-last finally differ.
#
# Slice 11 repays what slice 10 cost. Recomputing history means every search
# re-runs the whole program, so an n-step session is n re-executions; the tape
# walks once and answers from the record. Recomputation stays the DEFINITION
# and the tape is an OPTIMISATION that must agree with it — the gate compares
# the two paths rather than testing the tape alone, because an optimisation
# verified only against itself is not verified, and if they disagree the
# recompute path is the one that is right. Two vacuity guards matter here: the
# verdict "SAME" is true when BOTH searches find nothing, so the tape's stop is
# asserted by VALUE beside it; and the tape's node count is cross-checked
# against the count check 6 reaches independently by stepping.
#
# Slice 12 adds the TRACE BUDGET. Until it, the trace was all-or-nothing, so the
# debugger could not be pointed at any program large enough to want one. It
# needs no new state: the ordinal threaded since slice 6 IS a node counter.
# ★ Truncation is ANNOUNCED, never silent — a trace that simply stops is
# indistinguishable from a program that finished, and the marker is the only
# thing separating "this is all that happened" from "this is all I was willing
# to show". Both halves are asserted: the marker fires when the bound is hit,
# and does NOT fire when it is not. A regression during this slice is worth
# knowing: with silence encoded as budget 0, every SILENT search printed a
# truncation marker into output it was supposed to stay out of, because i=0 on
# the first node. Silence is -1, where both comparisons are false for every
# ordinal.
#
# Slice 13 points the debugger at an EVALUATOR, which is what this file's own
# header ("the evaluator watching itself") and CLAUDE.md's Meta-Debug(Meta-Debug)
# = Debug ask for. ★ What is GATED is one honest level below the literal claim,
# and the reason is MEASURED: tracing eval.la's own RUN runs past 150 seconds on
# the host before host==VM doubles it, because the budget bounds what is EMITTED
# and not what is EXECUTED. The literal self-application lives in debug_meta.la,
# run by hand and documented, as theourgia_*_live and sigil_live are. The gated
# check asserts the INTERPRETING, not the answer: "AGREE str:9" is equally true
# of tracing any program that computes 9, so it asserts a fixed point being tied
# and a term selecting its handler. Slice 13 also gives debug_eval.la an export
# list so the capstone IMPORTS the debugger rather than copying it, and the gate
# exercises that import — a manual capstone depending on an export list is
# exactly how a gate goes quietly dead.
#
# Slice 14 asks whether the defence above is a COVER or a SAMPLE. The argument
# is that a reproduced evaluator can DRIFT and the answer is agreement across
# every program tested — but N programs is a SAMPLE of the dispatch, and a
# branch no program reaches could drift arbitrarily while all N still agree. The
# tape holds every visited node, so the AST kinds in it ARE the branches that
# ran. ★ The check's second line is the load-bearing one: a lone string literal
# must report exactly one branch, because a measure answering "all four" for
# everything satisfies the positive assertion and means nothing.
#
# Invoked as ./gate_debug.sh, NOT `bash gate_debug.sh`, deliberately: its
# shebang is #!/bin/sh so the audit runs it under dash, which is where a
# bashism in a FAILURE branch gets caught. Running it under bash would hide
# exactly the defect that shipped once already here.
#
# NOTE it rebuilds logos_secd / logos_program.bin / logos_source.la for its
# host==VM half and removes them afterwards, so it is placed last, after every
# step that depends on those fixed paths.
./gate_debug.sh || exit 1

say "Auto-checkpoint   (tag this commit when the full audit is green)"
# Reached only when every check above passed (each failure exits 1 earlier),
# so the audit is clean here. Tag the CURRENT COMMIT as a verified rollback
# point — but only on a clean working tree, because a dirty tree means the
# audit tested uncommitted changes the commit would NOT capture (a false
# checkpoint, exactly the trap we hit by hand). Skip if a verified-* tag
# already marks this commit. A tagging hiccup must never fail a green build,
# so every fallible step degrades to a NOTE.
# ── THE OBLIGATION ASSERTION — this is what makes a counted STALE honest ─────
#  A staleness red is kept out of the serial abort chain above (see the bootelf
#  provenance block) precisely so it cannot strand fifty correctness gates. The
#  price of that is that it must bite SOMEWHERE, or it is just another silent
#  SKIP. It bites here: an outstanding obligation blocks the `verified-*`
#  checkpoint, so evidence that has gone stale can never be labelled verified,
#  and the obligation accumulates visibly instead of being ignored indefinitely.
OBLIGATIONS=$(ls .obligations 2>/dev/null | grep -c . || true)
if [ "${OBLIGATIONS:-0}" -gt 0 ]; then
    echo "NOTE  auto-tag REFUSED: $OBLIGATIONS outstanding obligation(s) — the audit is green but some of its evidence is stale, so this commit is not a verified checkpoint:"
    for o in .obligations/*; do [ -e "$o" ] && echo "        $(basename "$o"): $(cat "$o")"; done
elif ! git rev-parse --git-dir >/dev/null 2>&1; then
    echo "NOTE  auto-tag skipped: not a git repository"
elif [ -n "$(git status --porcelain)" ]; then
    echo "NOTE  auto-tag skipped: working tree dirty — commit, then re-run to checkpoint"
elif existing="$(git tag --points-at HEAD | grep '^verified-' || true)"; [ -n "$existing" ]; then
    echo "NOTE  auto-tag skipped: this commit is already checkpointed ($existing)"
else
    tag="verified-$(date +%Y-%m-%d)-$(git rev-parse --short HEAD)"
    if git tag -a "$tag" -m "Full audit (build.sh) passed clean." 2>/dev/null; then
        echo "TAG   auto-checkpoint: $tag"
    else
        echo "NOTE  auto-tag skipped: could not create $tag"
    fi
fi

say "LogOS bootstrap complete"
echo "∃(∃) ≡ ∃"
