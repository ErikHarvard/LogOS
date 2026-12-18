# LogOS Roadmap

LogOS is a sovereign, self-hosting operating system whose native language —
**Lingua Adamica** — is grounded in a single ontological principle. The
organizing criterion for every component is **b_τ ≡ f_τ**: a tool's behavior
must equal its declared function. This roadmap is held to the same standard.
Items are marked by their *actual* state, not their intended one. Completed
work is checked; in-progress work is flagged; far-horizon goals are placed
honestly in the distance.

**Legend:** `[x]` done & verified · `[~]` in progress · `[ ]` not started ·
`[!]` known limit / depends on far-horizon work

---

## Phase I — Albedo: The Foundation (Lingua Adamica)

*The language the OS is built in and as. Status: substantially complete.*

### Language Core — complete
- [x] C host interpreter (`tiny_host.c`)
- [x] Hand-written x86-64 SECD virtual machine (`secd.asm`), copying GC
- [x] Self-hosting compiler — compiles itself to byte-identical output
- [x] Self-interpreting evaluator (`eval.la`) — reconstructs itself
- [x] Parser, code generator, kernel (`parser.la`, `codegen.la`, `kernel.la`)
- [x] Compile-time type checking
- [x] Cross-engine coherence — core operations byte-identical host vs VM
- [x] Loud-failure discipline — no silent corruption paths

### The Eight Completeness Criteria — complete
- [x] 1. Sign ≡ referent (α=1); structure-preserving geometry verified
- [x] 2. Three laws of thought operative in evaluation
- [x] 3. Single-sigil compression (the Sealing) + meta-neologization
- [x] 4. The Logos as Meta-Word with a dedicated sigil (`archroot.la`)
- [x] 5. Complete meta-vocabulary + the eight self-relations
- [x] 6. Sacred-geometry hypotheses tested honestly — see *Findings* below
- [x] 7. Deep ONF/topological geometry pipeline
- [x] 8. Meta-phonosemantic topology (sound tracks meaning)

### Trimodality — complete
- [x] Computational modality (the executing glyph)
- [x] Visual modality — sigils via structural derivation (`sigil.la`)
- [x] Phonetic modality — phonyms via the phonosemantic compiler

### Performance — in progress
- [~] Native x86-64 backend (compile to machine code, off the SECD interpreter)
  - [x] Stage 0 — runtime carving
  - [x] Stage 1 — minimal native execution
  - [x] Stage 2 — closures & environments
  - [x] Stage 3 — compile the kernel natively (kernel.la → native ELF: speaks the Word + self-replicates byte-identically, no C host / no SECD interpreter)
    - [x] Stage 3a — TCO (tail recursion in bounded native stack)
    - [x] Stage 3b — GC (heap reclamation for the native backend) + native stack guard
    - [x] Stage 3c — missing builtins (chr/ord/str_len, error, write_exec)
    - [x] Stage 3d — module system (import/export) at compile time
    - [x] Stage 3e — kernel-compile capstone (read_file + copy_self; kernel.la self-replicates natively)
    - [x] Freeze-day audit (pre-Stage-4 hardening) — 12 confirmed divergences fixed, each with a `build.sh` regression test, native==host (or both engines halt loudly identically):
      - #1 GC FREEBLOB→REGDUMP corruption; #2 non-STR-arg SIGSEGV guard; #3 `chr` range; #4 `str_to_int` strict; #5 div/mod-by-zero loud-halt (no SIGFPE); #6 negative-literal compile (LEBYTES unsigned); #7 import-mangle collision (SANITIZE injective); #8 `write_file` (0644, its own RT_BIN case); #9 `la` is a keyword in the export-name parser; #10 `copy_self` short-write loop; #11 `copy_self` heap-end bound; #12 `read_file` on a non-seekable fd halts loudly on **both** the C host and the native backend (was native `alloc_blob(-1)` SIGSEGV / host `malloc(0)+fread(SIZE_MAX)` overflow).
      - **Honest limits (documented, accepted — not bugs):**
        - **`typeof`** is not implemented in the native backend (`native_codegen3`); a program calling it compiles only on the C host. The native backend covers the kernel/self-replication builtin set, not the host's full set.
        - **`copy_self` writes a FIXED target** `new_logos_native.bin` in the native backend (and returns that path), unlike the host's `new_logos_gen{N+1}_pid{P}.bin`. A program that **prints** copy_self's return value diverges native↔host. Accepted — it mirrors the SECD VM's own fixed-name `new_logos_secd.bin`; the kernel discards the return via `SEQ`, so the byte-identical lineage is unaffected (finding #13).
        - The **#11 heap-end guard** halts `copy_self` loudly if the heap bump top is within 64 KiB of `HEAP_END`. This is latent — `copy_self` runs with a near-empty heap, so it never fires in the real lineage — and the C host has no equivalent limit; a safe loud-halt-not-crash divergence, never reached in practice.
  - [x] Stage 4 — full native self-hosting: `native_codegen3` (an x86-64 compiler written in Lingua Adamica) compiles its OWN 576-line source into a **byte-identical** native binary, with **no C host and no interpreter in the self-host loop** (∃(∃) ≡ ∃ at the compiler level). Three fixes got there: the parser SCC `{P_EXPR,P_APP,APP_TAIL,P_PRIMARY,P_LAMBDA}` and `{PARSE_MODULE↔PARSE_MOD_LOOP}` were **Z-tied** (native_codegen3's `INLINE` produces one closed term, so it represents only Z-recursion, not named mutual recursion), and `HEAP_SIZE` was raised 1.5 GiB→16 GiB (the self-inline working set peaks ~9.7 GB). `tiny_host` seeds the first compiler (CC0, ~11h — the irreducible bootstrap origin); native compilation is ~5000× faster (full self-compile in 7.9 s). The heap-size change propagates over one generation (CC0→CC1→**CC2**); **CC2 == CC2(CC2_source)** byte-identical, and CC2 also compiles `kernel.la` correctly (native==host). Honest limits: the first seed still needs `tiny_host`; no build.sh self-host regression test yet (the 11h seed is too slow per build). See `STAGE4_STATUS.md`.
- [~] Standard optimizations (inlining, dead-code elimination, constant folding) —
      **codegen-quality audit done 2026-07-14** (register alloc: none / stack-machine
      + universal heap-boxing; no const-fold beyond int-literal decode; glyph-level
      reachability DCE only; no strength-reduction/peephole; `INLINE` is a total
      whole-program linking device, not a speed pass; the dominant cost is the
      **allocation rate** — one 24 B env frame per reduction, 48 B/closure, 24 B per
      arithmetic result, feeding the mark-sweep). Prioritized passes (all pure codegen,
      zero autology cost): **#1 compile-time β-reduction / static-redex inlining** (the
      big win — drains the env-frame/closure garbage), #2 constant folding, #3 peephole,
      #4 uncurrying (runtime change), #5 int unboxing (runtime change), #6 register alloc
      (secondary, not the headline).
  - [x] **#1 compile-time β-reduction — DONE + self-host-verified (2026-07-14).**
        Slice 2 (`523b5f6`) extends `BETA` to LAM/thunk args (the combinator-flattening
        win: IF/AND/PAIR/FST pass thunks) — reduces when `OCCURS(x)(body) ≤ 1` (bounds
        bloat + guarantees termination, blocking Ω) AND every FREE var of the arg has
        NO_BINDER in body (capture-safe, no fresh names). Win: IF+PAIR/FST program
        12625→11737 B (−7%, 5× slice 1). Self-host fixed point holds (707569 B, still
        −17 KB net of pre-β); all V1–V5 PASS (fixed point / drift / arith / kernel /
        β-suite incl. occ=0/1/≥2, capture, IF-flatten, Z-recursion). Slice 1 below:
  - [~] **slice 1 (2026-07-14,
        `114254e`).** New pre-codegen AST pass `BETA` (zero runtime change) substitutes
        `(la x. body)(arg)` at compile time when `arg` is a syntactic VALUE, killing a
        closure alloc + env-frame alloc + indirect call per redex. **Slice 1** = VAR/STR
        args only (capture-free via NO_BINDER, bloat-free; β-value is sound under CBV —
        a value has no effects and evaluates to itself). Self-referential win: selfhost.bin
        **724318→696042 B (−28 KB / −3.9%)** net of the added glyphs. All PASS: fixed point
        (byte-identical 2-gen), drift (RT untouched), arithmetic (folds intact), kernel.la
        speaks the Word, β correctness via the new native compiler (value/var/shadow/
        capture/effect/Z-recursion). Same #2 lesson applied: BETA_SAFE gated behind a lazy
        `IF NODE_TAG=LAM`, not eager AND. **Slice 2 (LAM/thunk args = the bigger closure-
        elimination win, needs occurrence-bound + capture handling) is the next step.**
  - [x] **#2 arithmetic constant folding — DONE + self-host-verified (2026-07-14,
        `695e579`).** add/sub/mul of two int-literals fold at compile time to `mov rax,
        <k>; call rt_box_int`. Fixed a subtle bug first (CG_BIN's operands can be any
        node kind; `IS_INT_LIT`'s eager AND deref'd APP_F/APP_A on a LAM operand →
        exit 70; guarded via `INT_LIT_SAFE` with a leading `NODE_TAG="APP"` check).
        Regen'd the Stage-4 fixed point (selfhost.bin 691847→724318 B, byte-identical
        2-gen convergence), drift guard green (RT untouched), cross-engine arithmetic
        native==host, kernel.la output byte-identical (K6b unaffected).
        **★ Finding: the self-host is NOT GC/scale-fragile** — the initial crash was
        this bug, not a GC marking gap (ruled out: 64× fewer GCs crashed identically).
        So there is no GC-scale wall gating the allocation-changing passes; #1 stays open.
- [ ] GC tuning (generational allocation, reduced pause time)

### Polish (orthogonal to the OS — safe to improve in parallel)
- [x] Onset/energy fix (resolve the Beauty / Becoming-Form phonetic collision) — collision closed (8/8 injective, verified host==VM in the full audit); honest cost: concordance 0.73→0.71 (onset cues discriminate but aren't ontologically ordered — documented, not chased). **RESOLVED 2026-08-18 — measured, and it cost something.** VOID's vowel nucleus was corrected to match BEING's /ɑ/ (see the five-vowel finding below). Injectivity re-confirmed FIRST, as required: still **8/8**, so VOID is not a sixth vowel and the correction stands. Instantiation fidelity recomputed from a real run: **0.71 → 0.67** [concordant 211 / discordant 103], and `build.sh`'s assertion carries the exact measured numbers (not a range — an exact expected value is what lets the gate fail). *The ontological correction LOSES 4 points of acoustic fidelity.* Recorded as an honest cost, not chased: the nucleus now says what VOID ontologically is, and the phonetic distance map is slightly worse for it. Both facts are true; the fidelity figure is instantiation residual, not alignment.
- [ ] Stratified fidelity measurement (roots vs. composites)
- [ ] Fractal Monoglyph — depth recoverable by decomposition, not surface marks
- [ ] Formant-table single source of truth — the nine vowel triples are stated
      independently in `phonym.la` and `phonsem.la`. **Measured 2026-08-18: all nine
      AGREE** — not a divergence. The defect is structural: they agree by care, not
      construction, and no gate catches a future one-sided edit. `goertzel.la` already
      shows the right pattern (it *imports* phonym's oscillator as a single source of
      truth); `phonsem.la` does not import `phonym.la` at all.
- [ ] Compound spectral recovery as a build gate — the ⊗-compound recovering BOTH
      parents' formants is demonstrated but ungated (`goertzel.la` gates Love /u/ only).

---

## Phase II — Citrinitas: The Operating System

*The thirteen-layer strong-definition OS, built in and as Lingua Adamica.
Status: barely begun — this is the larger road ahead (a year-plus of work).*

- [x] 1. Bootloader — **sovereign, COMPLETE (K7, 2026-07-15)**: LogOS boots itself
      off a raw disk, no GRUB / no multiboot loader / no QEMU `-kernel`.
- [x] 2. Kernel — **sovereign bare-metal kernel COMPLETE — K1–K7 all landed** (branch
      `kernel-k1`). This IS the Phase-III LogosKernel, begun early — no longer
      inheriting Linux. The kernel is Lingua Adamica compiled by native_codegen3
      on a thin asm HAL; it implements the `syscall` instruction itself, so the
      SAME LA binary runs on host and metal (b_τ ≡ f_τ to the metal). Staged
      K1–K7, each brick verified green before the next:
  - [x] K1 — boot: multiboot1 + 32→64-bit trampoline → the LA image runs on bare
        metal and speaks the Word over serial, no host OS. QEMU-gated. (`3fee4a0`)
  - [x] K2 — IDT + 32 exception handlers: a CPU fault is a diagnosed serial halt
        (`EXCEPTION <vec>`), not a triple-fault — loud failure at ring 0. (`479e03c`)
  - [x] K3a — physical memory manager, pure-logic core (parse the multiboot mmap →
        largest arena → bump + free-stack frame allocator); verified **host==native**
        (the strong oracle — the PMM policy is pure logic). (`8ad0007`)
  - [x] K3b — wire the REAL memory map on the metal: `MB_FLAGS|=0x2` requests the
        map, `boot.asm` threads the mbi pointer (EBX) to a fixed scratch (0x300000),
        and the new `peek(addr)` runtime builtin (first native_codegen3 extension —
        `rt_peek`, native-only) lets `pmm_metal.la` walk the loader's REAL mmap via
        `peek`: largest arena 0x100000, first frame allocated. QEMU-gated
        (`gate_k3b.sh`). Two substrate bugs fixed en route: the runtime stack guard
        assumes a Linux-sized 8 MiB stack (underflowed on the metal → LA image now
        gets a tall stack at 0x8000000); and `RTLEN` must track the runtime byte
        length (a 23-byte skew silently truncated the Linux-ELF path, invisible to
        the metal `incbin`).
  - [x] K4 — virtual memory: 4-level paging, map/unmap, W^X + NX, higher-half
        kernel, the LA heap backed by real PMM frames
    - [x] K4a — paging pure-logic core (the strong oracle, host==native, like
          K3a): `paging.la` — x86-64 4-level paging as pure arithmetic (no
          bitwise ops in LA): a canonical 48-bit vaddr decomposes into its
          PML4/PDPT/PD/PT indices + offset via `div`/`mod` against the four page
          scales; a PTE `(paddr & ~0xFFF) | flags` is assembled as
          `PAIR(low32)(high32)` (the two-dword form `boot.asm` writes and K4b
          will `poke`, so the NX bit at bit 63 needs no >2^62 host literal); and
          **W^X** is enforced by `MK_PTE`, the sole PTE constructor, which halts
          loudly (`error`) on a writable+executable request. Verified
          byte-identical host==native, and the W^X violation halts loudly on
          BOTH engines (`gate_k4a.sh`: success oracle + `paging_wxfail.la`
          loud-refusal regression).
    - [x] K4b — wire paging to the metal (QEMU-gated, like K3b). **DONE, both
          halves.** *Write half:* the `poke(addr)(byte)` runtime builtin (write-twin
          of `peek`, a 24-byte `rt_poke` appended after `rt_peek`); `paging_metal.la`
          allocates a real frame from the K3 PMM, BUILDS a K4a PTE in it via `poke`,
          and reads it back byte-identical via `peek` (`gate_k4b.sh`, QEMU).
          *Capstone — the CR3 SWITCH:* the `set_cr3(pml4_phys)` builtin (the
          load-twin of peek/poke — a 22-byte `rt_set_cr3`, `mov cr3, rax`, appended
          after `rt_poke`, so again only `RTLEN` 9666→9688 / `LITERAL_BASE`
          4204090→4204112 shift); `paging_cr3.la` builds a whole 4-level table in
          real PMM frames (identity low 1 GiB, a SUPERSET of boot.asm's map, PLUS
          `PDPT[1]→PD1→` a 2 MiB page boot does not map), loads its base into CR3,
          and reads a sentinel back through the HIGH vaddr `0x40000000` — a vaddr
          only the LA table maps — proving the CPU walked the LA-built table
          (`gate_k4b_cr3.sh`, QEMU). Paging is live on the metal.
    - [x] K4c — higher-half kernel, NX/W^X live, the LA heap backed by real PMM
          frames. **W^X-live slice DONE** (QEMU-gated, like K4b): `paging_wx_live.la`
          rebuilds the K4b-capstone table but maps the distinguishing high test
          page (vaddr 0x40000000 → phys 160 MiB) **READ-ONLY** (`PDE2M_RO` =
          P|PS, no W bit); it pokes a sentinel at that phys frame via the writable
          identity alias, switches CR3, **reads** the sentinel back through the
          high RO vaddr (`K4C WX READ 171` — the mapping is live + readable), then
          **writes** through the same RO vaddr → the CPU raises a page-protection
          `#PF` (K2's IDT diagnoses `EXCEPTION 0e`, isa-debug-exit FAIL → QEMU
          exit 35). So paging PROTECTION (not just K4b's translation) is enforced
          on the metal. The substrate is armed in `boot.asm` behind `%ifdef
          K4C_WX` (like K2's fault-injection, so every other kernel ELF's boot
          bytes stay byte-identical): **CR0.WP** (bit 16 — a ring-0 write to a W=0
          page faults instead of silently succeeding) + **EFER.NXE** (bit 11 —
          NX@bit63 honored, not a reserved-bit fault). `gate_k4c_wx.sh` asserts
          the RO-read line AND the write-fault (a regression disarming WP would
          let the write silently land → exit 33 → the gate fails); wired into
          `build.sh`. **NX-live slice DONE** (the execute-twin): a FOURTH
          native_codegen3 HAL primitive, **`exec_at(vaddr)`** (`rt_exec_at`, 24
          bytes, the execute-twin of peek/poke/set_cr3 — `call rax` into the
          vaddr; appended after `rt_set_cr3` so only `RTLEN` 9688→9712 /
          `LITERAL_BASE` 4204112→4204136 shift, the embedded `RT` blob + drift
          guard `count` + `native_codegen3_selfhost.bin` all regenerated to the
          new fixed point via `regen_selfhost.sh`). `paging_nx_live.la` maps the
          high test page **NO-EXECUTE** (`NX_HI` = bit 63) over a frame holding a
          lone `ret` (0xC3), switches CR3, peeks the ret byte back (`K4C NX ARMED
          195` — frame live), then `exec_at`s the high vaddr → the instruction
          FETCH raises `#PF` (`EXCEPTION 0e`, exit 35); the `ret` never runs and
          `K4C NX RET` never prints (it would only if NXE were disarmed →
          gate fails). `gate_k4c_nx.sh` wired into `build.sh`. So **NX/W^X is live
          on the metal**, both halves proven by a real CPU fault. **HEAP-on-PMM
          slice DONE** (QEMU-gated, like K4b): `paging_heap.la` goes one level
          DEEPER than any prior brick — every earlier slice mapped 2 MiB *leaf*
          pages, but a real heap allocator wants 4 KiB granularity, so this builds
          a full **PT (the 4th paging level)** and maps a contiguous heap window
          (`HEAP_VBASE 0x40000000` + i·4 KiB, i∈0..3) onto **distinct PMM-allocated
          frames** (`PT0[i] → frame i`, `TBL` = P|W, no PS). New folds `ALLOC_N`
          (fold-allocate N frames → `PAIR(list)(state)`), `FILL_PT`, `WRITE_HEAP`.
          After the CR3 switch it pokes `200+i` into each heap page **through the
          high vaddrs** (the MMU walks `PT0[i]` to reach frame i), then reads back:
          `K4C HEAP0 200`/`K4C HEAP3 203` (four independent 4 KiB mappings hold
          distinct values) and `K4C HPHYS0 200`/`K4C HPHYS3 203` (those same values
          at the frames' *identity* addresses → the high heap writes really landed
          in distinct real PMM frames). high-read == phys-read == written value ⟹
          the heap is genuinely backed by VMM-mapped PMM frames the CPU reaches by
          walking the LA-built table. `boot.asm` UNCHANGED (plain translation, no
          WP/NXE); reuses peek/poke/set_cr3 — **no new native_codegen3 builtin**, so
          Stage 4's fixed point is untouched (no `regen_selfhost.sh`). `gate_k4c_heap.sh`
          wired into `build.sh`. ▶ Remaining K4c slice: **higher-half kernel** (relink
          the LA image off its baked-in `0x400000` absolute addrs to a high vbase).
          **SCOPED 2026-07-09, DEFERRED to just-before-K6** (its only payoff — freeing
          the low canonical half for user processes — is a K6 concern; K5 needs none of
          it). Approach: target the **-2 GiB half `0xFFFFFFFF80000000`** (image at
          `+0x400000`), which is *exactly* the region a sign-extended `disp32` reaches —
          so **no opcode-form changes**: all addr LOADS are already `mov r64,imm64`
          (`MOV_RAX_IMM`/`CALLR`…), mem operands are `[disp32]` abs (sign-extend-safe),
          RT-internal calls are `rel32` (move for free), and `LEBYTES` already emits
          two's-complement so a high-half addr as a NEGATIVE int serializes correctly.
          The trap: `native_codegen3` is the SHARED compiler (every Linux-hosted binary +
          the Stage-4 self-host loop), so it must NOT change globally → a **kernel-only
          HH compile variant** (`native_codegen3_hh.la` + `%ifdef HIGHHALF` re-`org` of
          `native_codegen3_rt.asm` to `0xFFFFFFFF80400078`), leaving Stage 4's fixed point
          + `native_codegen3_selfhost.bin` UNTOUCHED (no `regen_selfhost.sh`). Change-set:
          (1) hh variant overrides ~8 base constants (`VADDR`/`LITERAL_BASE`/the `RT_*` +
          GC-global `*_ADDR` slots) and **decouples heap/stack base from `VADDR`** (keep
          them low-identity so only the ~few-MiB image maps high, not the 16 GiB heap);
          (2) re-org'd RT blob; (3) `kernel.ld` `AT()` (LMA `0x400000` phys / VMA high);
          (4) `boot.asm` adds a high-half mapping (`PML4[511]→PDPT[510]→PD`, a few 2 MiB
          entries over the image frames), KEEPS the low identity map live (heap/stack/
          syscall-handler stay low), `jmp` to the high `LA_ENTRY`; (5) gate: QEMU boot,
          assert `entry.inc` ≥ `0xFFFFFFFF80000000`, high-mapped image speaks the Word →
          exit 33 (K2 catches any stray low ref as `#PF`). Sharp edges to verify: nasm
          64-bit `org` + `[abs]`→`disp32` truncation; the `LEBYTES` negative round-trip.
  - [x] K5 — timer IRQ (PIC/PIT) + tasks: cooperative → preemptive scheduler
    - [x] K5a — the timer IRQ live on the metal (QEMU-gated, like K4b/K4c).
          `timer.asm` (entirely `%ifdef K5_TIMER`, so other kernel ELFs stay
          byte-identical — verified: `boot.asm` without the flag is byte-for-byte
          HEAD) remaps the 8259 PIC (IRQ0 → vector `0x20`, clear of the CPU
          exceptions), programs PIT channel 0 to ~100 Hz (mode 3, divisor 11932),
          installs `IDT[0x20]` → `timer_isr`, unmasks only IRQ0, and `boot.asm`
          `sti`s before jumping to the LA image. `timer_isr` is transparent — it
          touches only `rax` (saved) + `rflags` (restored by `iretq`): bump a
          64-bit tick counter at `TICK_ADDR` (`0x310000`, the identity-mapped
          scratch gap by `MBI_SAVE`), master-PIC EOI, `iretq`. `timer_probe.la`
          spins reading the tick's low byte via `peek()` until nonzero
          (tail-recursive → bounded stack, safety-capped so a broken timer can't
          hang) and prints `K5 TICKS n` — an ASYNCHRONOUS IRQ0 landed mid-LA-spin,
          the ISR ran, and the LA code resumed with every register intact
          (preemption *capability* proven, b_τ ≡ f_τ). `gate_k5a.sh` asserts
          `n ≥ 1` + exit 33; wired into `build.sh`. No new native_codegen3 builtin
          (reuses `peek`), so Stage 4's fixed point is untouched.
    - [x] K5b — tasks + context switch. **SCOPED 2026-07-09.** Runtime ABI: `rbx` =
          current env, `r15` = heap bump (a SHARED single heap across all tasks),
          `rbp`/`r12`–`r14` callee-saved, `STACK_BASE`/`STACK_LIMIT` globals (GC
          scan-bound + stack guard). **Pivot finding: `rt_gc` is conservative
          mark-sweep, NON-MOVING** (roots = GP regs via `REGDUMP` + `TRUE`/`FALSE`
          + a conservative scan of `[rsp, STACK_BASE)`). Non-moving ⇒ the
          multi-stack problem is **additive marking, not pointer fixup**: a
          suspended task's saved regs + stack stay valid across a GC in another
          task; the collector just has to TRACE them. Three pieces: (1) **GC root
          generalization** (foundational, ~20 lines in the root phase) — iterate a
          task table, and for each SUSPENDED task scan its TCB-saved regs +
          `[saved_rsp, stack_base)`, alongside the current task's existing path;
          (2) **two new HAL builtins** `spawn(closure)` (alloc a task stack + TCB,
          plant an initial frame entering `rt_apply(closure)` on first switch,
          register it) and `yield()` (save ctx to current TCB → next runnable →
          restore; also swap the `STACK_BASE`/`STACK_LIMIT` globals) — the FIRST
          `native_codegen3` extension since `exec_at`, so it reopens the
          `regen_selfhost` + Stage-4 fixed-point re-commit (the add-a-builtin
          recipe); (3) **per-task stacks** carved from the heap/bss (Linux) or PMM/
          identity RAM (metal); the current guard assumes 7 MiB headroom, so
          per-task stack size/guard is a parameter. **DECIDED (Erik, 2026-07-09):**
          (a) **cooperative FIRST** — K5b.1 = spawn + yield + the GC change +
          regen, **gated Linux-hosted** (spawn/yield are userspace green-thread
          switches, no ring 0 → seconds/iteration, not a QEMU boot); two LA tasks
          ping-pong, a forced GC with both stacks live exercises the root change.
          (b) **preemption = safe-point yield-flag** (K5b.2, later) — the K5a timer
          ISR just sets a yield-pending flag; LA code yields at safe points
          (`rt_apply` entry), so it NEVER preempts inside `rt_gc`/`alloc`; QEMU-
          gated. Scheduler policy = **asm round-robin** over the task table for
          now (reachable from the ISR), an LA-expressed policy is a later
          refinement.
      - [x] K5b.1 — cooperative tasks **COMPLETE** (1a context switch + 1b GC-safe).
            **K5b.1a** (append-only context switch):
            `spawn`/`yield` — the 5th/6th native_codegen3 extensions, APPENDED after
            `rt_exec_at` so ONLY `LITERAL_BASE` (4204136→4205430) + `RTLEN`
            (9712→11006) shifted (`rt_exec_at` ABS unchanged = 4204112, verified) —
            no earlier `RT_*` moved. A task = a TCB `{state, rsp, rbx/rbp/r12-r14,
            stkbase, stklimit, closure}`; `yield` saves the callee-saved set + rsp
            (NOT r15 — the heap is SHARED, one bump lineage) and round-robins over
            `TASK_TABLE`, swapping the `STACK_BASE`/`STACK_LIMIT` globals; `spawn`
            plants an initial frame so `task_trampoline` runs the closure via
            `rt_apply` on first schedule; per-task stacks carved from the top of the
            heap region. `regen_selfhost.sh` reached the new fixed point in 2 iters
            (image 682912→689956 B); Stage-4 fixed point re-verified; drift-guard
            count 9712→11006. `task_pingpong.la` interleaves `A B A B A B done`
            (each worker's loop counter preserved across a real context switch on
            its own stack), gated LINUX-HOSTED (`gate_k5b1.sh`, no QEMU), wired into
            build.sh. HONEST LIMIT: `rt_gc` still scans only the current task's
            stack — the probe is short (<< GC_INTERVAL) so no GC fires mid-suspend.
      - [x] K5b.1b — GC root generalization. **DONE.** `rt_gc`'s root phase now
            iterates `TASK_TABLE` and, for each OTHER runnable task, scans its saved
            regs (rbx/rbp/r12-r14) + its stack `[saved_rsp, stkbase)` — the
            collector is NON-MOVING, so this is purely additive marking, no
            relocation (the suspended contexts stay byte-valid). Written with only
            registers `.consider` preserves (rbp/rdi/r9/r14; r12 = threaded
            worklist ptr). The `TCB_*`/`MAXTASK` `%define`s moved above `rt_gc`
            (order-sensitive; emit no bytes). Editing `rt_gc` (early) grew it by
            **exactly 125 bytes**, shifting every post-`rt_gc` `RT_*`/`*_ADDR`
            constant by a uniform **+125** (pre-`rt_gc` constants verified
            unchanged) — 23 `.la` constants re-derived from the nasm listing,
            `regen_selfhost` (2 iters, image 689956→690527 B), Stage-4 fixed point
            re-verified, drift count 11006→11131. `task_gc.la`: task A holds a
            canary across a yield while task B churns ~400 MB (>> 64 MB
            `GC_INTERVAL`) forcing the collector to fire mid-suspend; A's canary is
            byte-intact on resume → `SURVIVED`. `gate_k5b1b.sh` (Linux-hosted),
            wired into build.sh. **Cooperative tasks are now GC-safe across
            suspension** (K5b.1 complete). *(Test strengthened in K5b.1c — see
            below: the ORIGINAL K5b.1b test was a trivial pass because the GC only
            fired at 16 GiB exhaustion, so no GC actually ran; K5b.1c's periodic GC
            makes it fire real collections while a task is suspended.)*
      - [x] K5b.1c — **periodic GC** (the collector was firing ONLY at 16 GiB
            exhaustion; the `NEXT_GC`/`GC_INTERVAL` interval trigger was dead code).
            Found while building K5b.2: any sustained LA loop allocates (a boxed
            int + an env frame per `rt_apply`), so with no periodic GC the heap
            grows unboundedly until 16 GiB — fine on Linux (lazy 16 GiB bss) but on
            metal it climbs past physical RAM and faults, AND it meant the K5b.1b
            GC test never actually fired a GC (verified: 0 collections). Fix:
            `alloc24`/`alloc_blob` now fire `rt_gc` when the bump top crosses
            `NEXT_GC` (already inited by `rt_init` to `HEAP_BASE + 64 MB`), then
            advance the threshold — the same non-moving, register-transparent
            collector the exhaustion path calls. Edits early routines → uniform
            constant shift (+70 B, 42 constants re-derived + regen). **Verified:**
            a 2.4 GB string churn stays at 806 MB RSS (bounded; was unbounded), and
            `task_gc` now fires several real collections (~320 MB churn → 263 MB
            RSS) while a task is suspended → the canary genuinely survives.
            **HONEST LIMIT:** the conservative collector reclaims *blob* garbage
            well but RETAINS tight-loop 24-byte garbage (an 80 M-int loop → 2.75 GB
            RSS) — a false-retention issue (conservative stack scan / Z-combinator
            chain) that bounds how much a metal LA program can compute. Documented,
            not yet fixed; it's what defers the K5b.2 metal demo.
      - [x] K5b.1d — **GC interior-pointer corruption fixed (object-start bitmap).**
            The real cause of K5b.2's self-host breakage, isolated and fixed. The
            conservative mark-sweep's `.consider` accepted any candidate whose
            `[rax-8]` merely LOOKED like a header (kind 1..5, small size field) and
            OR'd the mark bit INTO it — so a stale/derived INTERIOR pointer from the
            register/stack scan, whose target bytes looked header-like, got bit-8
            flipped in LIVE data. Frequency- AND payload-gated: the machine-code
            self-compile (bytes `0x01`–`0x05` everywhere) corrupts under frequent GC
            ("expected = in glyph definition" — NOT the periodic GC itself); ascii/int
            workloads do not. Isolated with a fast reproducer (an 8-byte small-int-word
            blob corrupts, an ascii blob does not; the changed byte is exactly the
            `MARKBIT` flip). **Fix:** an object-start **bitmap** (1 bit / 8-byte
            granule) — `alloc24`/`alloc_blob` record each object's start; `.consider`
            marks only candidates whose `(rax-8)` start-bit is set, rejecting
            interior/false pointers before the corrupting write (guarded on
            `BITMAP_BASE != 0`). **Metal-safe via a CPL gate** in `rt_init`: ring 3
            (Linux self-host) enables the bitmap, ring 0 (the metal kernel) leaves it
            off (the 16 GiB-high bitmap window is unmapped on metal, and `kernel.la`
            barely allocates) — no `boot.asm` change, no PROL branch, no new builtin.
            Shipped the **4 MB** GC interval with it (tight-loop RSS 2.88 GB → 757 MB),
            now safe. **Verified:** reproducer (off=corrupt / on=fixed), normal programs
            native==host, drift guard (RTLEN → 11360), the **4 MB native self-host
            reaches a byte-identical fixed point** where it previously corrupted, and
            **all 13 kernel gates green on QEMU** (incl. K5b.1b's task-GC canary firing
            real collection under the multi-task root scan). Commit `a9d46c3`.
            **Honest limit unchanged:** this is a CORRECTNESS fix, NOT a retention fix
            — it rejects INTERIOR false pointers but not stale pointers to REAL object
            starts, so K5b.1c's tight-loop over-retention is untouched; retention stays
            interval-driven (4 MB → 757 MB is the lever) + a residual O(N)-ish growth.
      - [x] K5b.2 — **preemptive tasks on the metal — DONE + gated (safe-point
            yield-flag).** Two workers that NEVER call `yield()` interleave purely
            because the K5a timer preempts them. `gate_k5b2.sh` (QEMU, `-m 1024`):
            the A/B print sequence has ≥3 runs (`ABABAB`), `done` prints, exit 33.
            **The mechanism:** the timer ISR (assembled `-dK5B2`) sets a byte
            `YIELD_PENDING` (in the LA runtime, addr drift-guarded against the rt
            listing); `rt_apply`'s safe point checks it on every reduction and, if
            set, preserves `r10`/`r11` across an `rt_yield` context switch — never
            inside `rt_gc`/`alloc`. Inert under Linux (nothing sets the flag), so it
            self-hosts. Task stacks are CPL-gated in `rt_init`: `HEAP_END` at ring 3
            (Linux, cooperative gates unchanged) / `0x38000000` at ring 0 (metal,
            mapped low RAM); MAIN gets a high stack `0x3F000000` (`%ifdef K5B2` in
            boot.asm, byte-identical when off).
            **Two real bugs found bringing it up (both now fixed):**
            (i) **`rt_gc` didn't root a fresh task's closure.** The K5b.1b per-task
            root scan covered saved regs + stack, but a spawned-but-not-yet-run task
            holds its closure ONLY in `TCB_CLOSURE` (spawn zeroes the regs). A
            preempting worker's allocations triggered a GC while the other worker was
            still fresh → its closure was collected → it faulted on first run
            (`rt_apply` "applied a non-function", exit 70 — which the kernel's
            `.sys_exit` was silently mapping to success 33, masking it). Fix: scan
            `TCB_CLOSURE` in the per-task roots. This also strengthens K5b.1b.
            (ii) **demo-design race** — MAIN's fixed drain count was smaller than the
            scheduler slices the long-SPIN workers needed, so MAIN reached `done` and
            exited first, killing the workers. Fix: `DRAIN`(=200) ≫ worker slices, and
            SPINCOUNT(=2500) tuned so a 10 ms tick reliably lands mid-worker.
            Blocker (1) (self-host breakage) was already resolved by K5b.1d's
            object-start bitmap; the safe-point + all metal edits reach a byte-identical
            Stage-4 fixed point. Files: `rt_apply` safe point + `YIELD_PENDING`/
            `TASK_STACK_TOP` slots + `rt_init` CPL gate + `rt_spawn` indirection +
            `rt_gc` closure root (native_codegen3_rt.asm, 42-const reshuffle re-derived,
            regen'd); `task_preempt.la`; `build_k5b2.sh`/`gate_k5b2.sh` (wired into
            build.sh); `timer.asm`/`boot.asm` `%ifdef K5B2`. A `%ifdef K5B2_DBG`
            diagnostic (per-tick serial marker + real exit-code print) is kept, gated
            and byte-identical when off. Details in [[logos-kernel]].
  - [x] K6 — user mode (ring 3) + a real syscall service layer. **SCOPED
        2026-07-10.** Current baseline: GDT null/kcode0x08/kdata0x10 (no ring-3
        selectors, no TSS); paging identity-maps low 1 GiB as 2 MiB supervisor
        pages (flags 0x83, NO U/S bit); syscall_entry does write/exit only and
        stays ring 0 (jmp rcx, not sysret); the LA image runs at ring 0.
        **Three hard problems shaping the staging:** (1) the CPL-gate conflation —
        rt_init keys the object-start bitmap + TASK_STACK_TOP on CPL (ring 3 =
        "Linux"), so LA at ring 3 ON METAL wrongly enables the 16 GiB-high bitmap +
        HEAP_END task stacks (unmapped → fault); fix = discriminate metal-ness by a
        BOOT-SET memory flag, not CPL (Linux is never "metal", so self-host stays
        untouched). (2) user pages need the U/S bit (current 0x83 is supervisor).
        (3) ring transitions need a TSS (RSP0) + ring-3 GDT selectors + a real
        sysret/iretq-to-ring-3 return.
        **Bricks:**
      - [x] **HH1 — higher-half — COMPLETE (2026-07-14).** The kernel runs wholly in
            the −2 GiB half; the low canonical half is freed for user processes (HH2).
            Staged HH1a (boot high, dual-mapped) → HH1b (LA image high, low map dropped).
            _(original scoping below)_ (roadmap's "just-before-K6" prereq). Relink boot +
            kernel to the −2 GiB half 0xFFFFFFFF80000000 (sign-extended disp32
            reaches it → NO opcode changes, only addresses move); map PML4[511]→…
            to the kernel's phys pages, jump high, drop the low identity map to free
            the low canonical half. The LA image's fixed RT_* move high → a
            kernel-only HH rt variant (native_codegen3_hh, base 0xFFFFFFFF80000078)
            via the derive_consts tooling with a new base; Stage-4/Linux self-host
            keeps the low-based rt. BIGGEST/RISKIEST brick (dual RT address-sets).
            Gate: kernel speaks the Word from the high half. **Staged:**
          - [x] **HH1a — the boot executes from the high half — DONE + gated
                (2026-07-14).** The 32-bit trampoline builds, ALONGSIDE the low identity
                map, a HIGH map (`PML4[511]→pdpt_high[510]→` the existing low-1-GiB `pd`),
                aliasing every low physical page P at `0xFFFFFFFF80000000+P` (the −2 GiB
                indices are 511/510/0). After long mode the boot computes the high alias
                of `hh_high` (its low link addr + `HIGH_BASE`) and `jmp`s there; running
                high, `lea [rel hh_high]` now resolves to `0xFFFFFFFF8........`, and it
                prints `HH1@` + the top nibble of its own RIP (`F` = proof). The low
                identity map is KEPT, so absolute data refs + the still-low LA image work
                — it hands off and speaks the Word. All in `%ifdef HH1` (`boot.asm` +
                `build_hh1.sh` + `gate_hh1.sh`, `-m 256`); K6C `.boot32`/`.rodata`
                byte-identical to HEAD, all K6a–K6c3b gates still PASS. `gate_hh1.sh`:
                `HH1@F` + `I AM THAT I AM` + exit 33. Proves the −2 GiB relink + high
                mapping + high execution WITHOUT the risky compiler-variant work.
          - [x] **HH1b — the kernel runs WHOLLY in the higher half — DONE + gated
                (2026-07-14). ★ HH1 COMPLETE.** A kernel-only compiler variant
                `native_codegen3_hh` (generated by `gen_hh_compiler.py`) rebases every
                address constant into the −2 GiB half by `high_signed = low − 2³¹`,
                written `sub(0)(mag)` (the constant fold collapses it to the 2's-comp
                literal — this LA has no negative literals), shrinks HEAP_SIZE to fit
                the high 1 GiB window (else `HEAP_END = HEAP_BASE+16 GiB` wraps 2⁶⁴ and
                premature-GCs), and swaps in the RT blob re-assembled at `org
                0xFFFFFFFF80400078` (via a new `RT_ORG` `%define` — the low default is
                byte-identical; disp32 sign-extends so NO opcodes change). It emits a
                high LA image (`p_vaddr`/`e_entry` = `0xffffffff80……`); boot (`%ifdef
                HH1B`) builds the high map, jumps high, re-points `LSTAR` at the high
                `syscall_entry` (syscall takes CS/SS from STAR, not the GDT, so no GDT
                reload needed), sets a high stack, drops the low map (`PML4[0]=0` + TLB
                flush), and enters the high image — which speaks the Word. **Bug caught
                on the metal:** the first pass missed rebasing `RT_INIT`, so `PROL`
                called low `0x4007b9` → #PF after the drop → triple fault; fixed by
                pattern-rebasing EVERY `RT_*`/`*_ADDR` glyph. `native_codegen3.la` /
                `selfhost.bin` UNTOUCHED (the Stage-4 self-host is a separate low build);
                low RT blob byte-identical; all K6a–K6c3b + HH1a gates still PASS.
                `gate_hh1b.sh` (`-m 256`): `I AM THAT I AM` from the −2 GiB half + exit
                33. **The low canonical half is now free for user processes (HH2).**
      - [x] **HH2 — per-process page tables (isolation proven) — DONE + gated
            (2026-07-14).** With the kernel wholly in PML4[511] (HH1), the low half is
            free per-process. A ring-0 kernel demo (`%ifdef HH2`, no LA image) builds
            TWO process PML4s that share the kernel `PML4[511]` (via `pdpt_high`) but
            hold DISTINCT low halves: each maps the same virtual page (6 MiB) to a
            different physical frame (32 MiB / 34 MiB). A CR3 round-trip proves
            isolation — under A write 0xAA, switch CR3 to B and write 0xBB to the SAME
            VA, switch back to A and read 0xAA (B's write never touched A's frame). A
            high stack (via the shared `[511]`) survives the CR3 switches; the process
            page tables are built through the still-live low identity map before the
            first switch. `gate_hh2.sh` (`-m 256`): `HH2 ISOLATED A=AA B=BB` + exit 33;
            all `%ifdef HH2`/`HH1_HIGHMAP`, other kernel ELFs byte-identical, HH1a/HH1b/
            K6 gates still PASS. **The process-model foundation.**
      - [x] **HH2b — a ring-3 LA PROCESS in its own address space — DONE + gated
            (2026-07-14).** Composes HH1 (kernel high) + HH2 (per-process PML4) + K6b
            (ring-3 LA). The kernel runs in the shared high half; a per-process PML4
            (`pml4_proc`) maps the LA image + heap + stack in its OWN user low half
            (`pd_proc[i]=i·2MiB|0x87`, U=1) and shares the kernel `[511]→pdpt_high` as
            SUPERVISOR (so ring 3 can't reach the kernel via the high alias). Boot jumps
            high, re-points LSTAR at the high `syscall_entry`, sets TSS `rsp0` to a HIGH
            kernel stack, builds `pml4_proc` (via the still-live low identity map),
            `CR3=pml4_proc`, sets METAL_FLAG, and iretq's to ring 3 at the low LA image
            — which speaks the Word through a syscall that crosses ring3-low → ring0-HIGH
            → ring3. `gate_hh2b.sh` (`-m 1024`): `I AM THAT I AM` + exit 33; all `%ifdef
            HH2B`, other kernel ELFs byte-identical, HH2/HH1b/K6b gates PASS. **An
            isolated address space per LA process — the process model, one process.**
      - [x] **HH2c — TWO isolated LA processes exchange a typed message — DONE +
            gated (2026-07-14). ★ THE FULL PROCESS + IPC MODEL.** One image template
            (`ipc_proc.la`) is copied into two offset-mapped per-process regions (A at
            phys +128 MiB, B at +256 MiB), each with its OWN low half (U=1) and the
            shared kernel `[511]` (supervisor); a role byte poked per copy makes the
            SAME image `send` under A / `recv` under B. A `send`s `"HELLO-FROM-A"` into
            the SHARED kernel channel and returns → `exit`; the kernel's `.sys_exit`
            (HH2c) switches CR3 to B, which `recv`s it and prints `B got: HELLO-FROM-A`.
            **Two metal bugs caught + fixed:** (1) the process offset-map made the GDT's
            low virtual resolve to the wrong frame → `iretq` `#GP`; fixed by loading a
            HIGH GDTR + HIGH TSS base (reachable via the shared `[511]` under any CR3).
            (2) the syscall handler read `k6c_chans`/`hh2c_stage` via LOW absolute
            addresses → the offset map sent each process's "channel" to its own region;
            fixed by RIP-relative access (`lea [rel …]`) so the high kernel hits the
            real SHARED data (works for the low-kernel K6c builds too). `gate_hh2c.sh`
            (`-m 512`): `B got: HELLO-FROM-A` + exit 33; all `%ifdef HH2C` (+ the shared
            `lea [rel k6c_chans]` — K6c/K6c2/K6c3 gates still PASS), non-IPC ELFs
            byte-identical. **Isolated ring-3 LA processes talking through the kernel's
            nervous system — the process/IPC model, realized.**
      - [x] **K6a — ring-3 privilege drop — DONE + gated (2026-07-11).** GDT += user
            code 0x20|3 / data 0x18|3 + a TSS (RSP0); ltr. STAR[63:48]=0x10 so
            sysretq lands in the ring-3 selectors. Maps ONE user 2 MiB page U=1
            (PD[128], flags 0x87) at phys 0x10000000 = 256 MiB, with U=1 forced up
            PML4[0]/PDPT[0] (U/S ANDs down the walk); copies a position-independent
            payload there and `iretq`s to it at CPL 3. The payload reads its own CS
            privilege into the message ("K6A CPL=3"), `syscall write`s it (a ring-3
            task cannot touch COM1 — the bytes on serial ARE the proof the syscall
            crossed ring3→ring0→ring3), then `syscall exit`. `gate_k6a.sh` (QEMU):
            "K6A CPL=3" + exit 33. All in `%ifdef K6A` (`boot.asm` + `build_k6a.sh`
            + `gate_k6a.sh`), other kernel ELFs byte-identical. **GOTCHA that ate a
            session:** the user page at 256 MiB needs RAM to *exist* there — the gate
            must boot QEMU `-m 512` (with `-m 256`, 0x10000000 is one byte past the
            end of RAM → every user-page/user-stack access "rejected", `ret` pops 0 →
            #UD at RIP=0 → QEMU BQL host-abort, NOT a guest fault). Proves the
            privilege machinery WITHOUT the LA-at-ring-3 caveats.
      - [x] **K6b — the real LA image at ring 3 — DONE + gated (2026-07-11).**
            `kernel.la`, compiled by native_codegen3, runs at **CPL 3 on the metal**: it
            speaks the Word (`I AM THAT I AM`) through a `write` syscall serviced
            ring3→ring0→ring3 and `exit`s (33) — `∃(∃)≡∃` from ring 3, the SAME image
            that runs at ring 0 under K1..K5 (`b_τ ≡ f_τ`). **The metal-flag
            discriminator (problem 1):** `rt_init` keyed the GC object-start bitmap +
            `TASK_STACK_TOP` on **CPL**, but CPL can no longer tell the two ring-3 cases
            apart — the LA image runs at ring 3 both under the Linux self-host AND on the
            metal here (both would take the "Linux" path ⇒ bitmap/stacks at the 16 GiB-high
            `HEAP_END`, UNMAPPED on metal ⇒ fault). Fixed by a **boot-set memory flag**.
            **Design note — deviated from the pre-spec, safely:** rather than *replacing*
            the CPL check (the planned "byte-identical 9-byte" swap), the edit *prepends*
            `cmp byte [rel METAL_FLAG],0 / jnz .metal` and KEEPS the CPL test as a
            fallback — so metal = (flag set) OR (CPL==0), and the ring-0 K1..K5 builds
            still take the metal path for free with no flag set. Honest cost: rt_init grew
            9 bytes, so every `RT_*` constant shifted +9 and `LITERAL_BASE` +17 (rt.asm's
            appended `METAL_FLAG: dq 0` adds the other 8) — all updated consistently in
            native_codegen3.la, and the **Stage-4 self-host fixed point was re-verified
            byte-identical (`selfhost.bin` 691847 B) and compiles kernel.la native==host**
            (build.sh Stage 4 + drift guard green), so the shift is sound. **boot.asm
            `%ifdef K6B`:** identity-maps the low 1 GiB USER (`0x87`, U forced up the whole
            walk), writes `1` to METAL_FLAG's absolute addr (derived per-build from the rt
            listing → `entry.inc`; this run `0x402d2f`) BEFORE entering the image, sets up
            the ring-3 GDT selectors + TSS (reuses K6a's), and `iretq`s to LA_ENTRY at
            CPL 3; the write/exit syscalls sysret back to ring 3. Heap ~68 MiB + task
            stacks at 0x38000000 (896 MiB) fit the low-1-GiB map; the 16 GiB bitmap stays
            OFF via the flag. `gate_k6b.sh` (QEMU **-m 1024** so the heap + 128 MiB stack
            is real RAM): `I AM THAT I AM` from CPL 3 + exit 33 — **PASS**. All in
            `%ifdef K6B` / `%ifdef RING3` (`boot.asm` + `build_k6b.sh` + `gate_k6b.sh`),
            other kernel ELFs byte-identical.
      - [x] **K6c — real syscall service layer — COMPLETE (2026-07-14).** Grew
            syscall_entry past write/exit into the process/IPC primitives; re-homed
            LogosIPC over in-kernel channels (the "nervous system"). Milestone gate
            (K6c.3b) GREEN: two ring-3 LA tasks exchange a typed message through a
            kernel channel. Staged K6c.1→.2→.3a→.3b, each gated:
          - [x] **K6c.1 — the kernel channel primitive, proven at ring 3 (single
                process round-trip) — DONE + gated (2026-07-14).** `syscall_entry`
                grows two LogOS-native syscalls: **`send`** (0x300) `send(chan,type,
                buf,len)` deposits a typed message into `k6c_chans[chan]` (a ring-0
                `.bss` array of 4 mailboxes, slot `[full:8][type:8][len:8][body:256]`,
                bounds-checked on chan and body-len → −1 else); **`recv`** (0x301)
                `recv(chan,outbuf,maxlen)` withdraws it, returning **two values** —
                `rax`=len copied to outbuf AND `rdx`=type (a second return the ring-3
                caller reads after sysret; both handlers touch only rax/rdx/r8/r9/r10,
                so rcx/r11 survive for sysret, like `.sys_write`). A hand-written
                ring-3 payload (K6a's philosophy — isolate the mechanics WITHOUT the
                two-process scheduler or an LA-runtime rebuild) SENDs (type 7, body
                "IAM") into channel 0, RECVs it back, and `write`s the recovered
                `K6C t7 IAM` — the channel is ring-0 memory a ring-3 task cannot touch
                directly, so those bytes prove send+recv crossed ring3→ring0(channel)→
                ring3 both ways (and that recv's rdx second-return survived sysret).
                All in `%ifdef K6C` (`boot.asm` + `build_k6c.sh` + `gate_k6c.sh`,
                `-m 512` like K6a, no native compile → fast); **every non-K6C kernel
                ELF's code/data sections (`.boot32`/`.rodata`/`.multiboot`) verified
                byte-identical** (assembled from pristine HEAD boot.asm), and the K6a
                + K6b gates still PASS. `gate_k6c.sh`: `K6C t7 IAM` + exit 33.
          - [x] **K6c.2 — two ring-3 tasks + a kernel context switch — DONE +
                gated (2026-07-14).** First time K5-style tasks and ring-3 combine
                (K5 tasks were ring-0). A cooperative **`yield`** syscall (0x302)
                drives a real kernel context switch: `.sys_yield` saves the calling
                task's FULL ring-3 context (16 GP regs, rcx=resume rip, r11=resume
                rflags, rsp=user rsp) into a 128-byte PCB (`k6c2_pcb[cur]`, freeing
                rax + a base reg via `k6c2_scratch`), flips `k6c2_cur`, and
                **`k6c2_run`** loads the other PCB and drops to ring 3 via `sysret`
                — one routine serving both the first launch (boot seeds each PCB
                with entry/rflags/stack-top) and a resume-after-yield (a fresh task
                and a suspended one are indistinguishable, the point of a context).
                Two hand-written ring-3 payloads (K6a's philosophy) share one U=1
                page (task A @0x10000000, B @0x10010000) with SEPARATE stacks: **A**
                `send`s (chan 0, type 7, "IAM") + yields → **B** (resumed) `recv`s
                chan 0, writes `K6C2 B got IAM`, `send`s the reply (chan 1, type 8,
                "YOU") + yields → **A** (RESTORED) `recv`s chan 1, writes `K6C2 A got
                YOU`, exits. A's line only appears if its context was saved AND
                restored, so it proves a genuine bidirectional switch (not a one-shot
                launch), with IPC crossing the privilege boundary both ways. All in
                `%ifdef K6C2` / `%ifdef IPC` (the channel layer now shared with K6c.1)
                (`boot.asm` + `build_k6c2.sh` + `gate_k6c2.sh`, `-m 512`, no native
                compile); non-K6C2 kernel ELF sections verified byte-identical, K6a/
                K6b/K6c gates still PASS. `gate_k6c2.sh`: both lines + exit 33.
                *Honest scope:* two ring-3 tasks in ONE shared address space (per-
                process page tables = HH2); cooperative yield (preemptive ring-3 =
                later).
          - [x] **K6c.3 — re-home the real LogosIPC typed layer.** Give
                native_codegen3's runtime `send`/`recv` builtins (emit the syscalls),
                rebuild the Stage-4 fixed point, and run two LA processes exchanging a
                real `logosipc.la` typed message through the kernel channel — the
                milestone gate. **Staged:**
            - [x] **K6c.3a — a single REAL LA process does IPC at ring 3 — DONE +
                  gated (2026-07-14).** Added metal-only `send`/`recv` builtins to the
                  LA runtime (`rt_send` binary `send(chan)(msg)` → `SYS_SEND`;
                  `rt_recv` unary `recv(chan)` → `SYS_RECV` into `recv_buf`, then
                  `rt_make_str` → boxed STR). Appended at EOF of
                  `native_codegen3_rt.asm` (safe recipe: existing RT_* unchanged, RT
                  blob 11455→11790 B, only RTLEN/LITERAL_BASE shift + new RT_SEND/
                  RT_RECV; wired into IS_BUILTIN1/2 + RT_BIN/RT_UN; `derive_consts.py`
                  labels added). The kernel channel stays byte-opaque (the TYPE lives
                  in the LA wire message — logosipc.la's `ENCODE` — so the typing layer
                  is transport-independent). Stage-4 self-host re-verified byte-identical
                  (selfhost.bin 707569→711208 B; send/recv never called by the compiler,
                  so transparent) + drift + arith/fold/β + kernel.la + IPC-compiles all
                  PASS. `boot.asm` `%ifdef K6C3` reuses K6b's ring-3 LA-image entry (via
                  a shared `LA_RING3_IMAGE` symbol) + the `%ifdef IPC` channel; the LA
                  image is `ipc_kernel.la` (`send(0)(msg)` then `print(recv(0))`).
                  `gate_k6c3.sh` (`-m 1024`): `K6C3 IPC OK` round-tripped through kernel
                  channel 0 from compiled Lingua Adamica + exit 33. All K6a/b/c/c2 gates
                  still PASS (the K6b entry re-gate is byte-neutral — a preprocessor
                  rename). Proves LA `send`/`recv` drive the kernel IPC channel.
                  *(Renamed 2026-10-08 to `chan_send(chan)(msg)` / `chan_recv(chan)`, by
                  ruling: bare `send`/`recv` are the VM's AF_UNIX sockets, so on native
                  they are now another engine's builtins and halt "not supported on this
                  engine". Same runtime code (`RT_SEND`/`RT_RECV`); the kernel programs
                  `ipc_kernel.la`, `ipc2.la` and `ipc_proc.la` use the new names.)*
            - [x] **K6c.3b — TWO LA tasks exchange a typed message — DONE + gated
                  (2026-07-14). ★ THE K6c MILESTONE.** `ipc2.la` (one LA image compiled
                  by native_codegen3) `spawn`s two runtime tasks: **A** `ENCODE`s the
                  logosipc wire message `"greet"<NUL>"HELLO"` and `send(0)`s it into
                  kernel channel 0, then `yield`s; the scheduler runs **B**, which
                  `recv(0)`s it and decodes `MSG_TYPE`/`MSG_BODY` (inlined BEFORE_NUL/
                  AFTER_NUL scans), printing `B rx type=greet` / `B rx body=HELLO`.
                  **No runtime change, no regen** — every ingredient was already proven:
                  send/recv (K6c.3a), spawn/yield (K5b, now shown working at ring 3 on
                  the metal for the first time), and the K6C3 ring-3 LA-image + channel
                  boot. `gate_k6c3b.sh` (`-m 1024`): both decoded lines + exit 33. The
                  typed layer travels A → kernel channel → B across a task switch, from
                  Lingua Adamica at CPL 3 — LogosIPC re-homed onto the kernel as the
                  "nervous system." **K6c COMPLETE.**
        **Ordering (recommended):** K6a first (cheap, isolates ring-3 mechanics on
        the current identity map), THEN HH1 (big reorg, now with a ring-3 target to
        validate against), then K6b/K6c. **K6a + K6b + K6c COMPLETE (through the K6c.3b
        milestone) — next is HH1 (higher-half) / HH2 (per-process page tables), then K7.**
        _(superseded ordering note below kept for history)_ **K6a + K6b + K6c.1 + K6c.2 DONE — next is
        K6c.3 (real logosipc.la typed message between two LA processes = the K6c
        milestone gate) or HH1.**
  - [x] K7 — sovereign bootloader (replaces GRUB) — **COMPLETE (2026-07-15).**
        LogOS boots itself off a raw disk with no GRUB / no multiboot loader /
        no QEMU `-kernel`. **Staged:**
      - [x] **K7a — the sovereign boot sector — DONE + gated (2026-07-14).** LogOS's
            OWN 512-byte MBR (`boot7.asm`, `nasm -f bin`, 0x55AA signature) boots from a
            raw disk image — no GRUB, no multiboot, no QEMU `-kernel`. The BIOS loads
            sector 0 at 0x7C00; it inits COM1, announces `K7 real` in 16-bit real mode,
            builds a GDT, enters 32-bit protected mode, announces `K7 pmode`, and
            exit(33)s via isa-debug-exit. `build_k7a.sh` lays it into sector 0 of a
            1 MiB raw disk; `gate_k7a.sh` boots `-drive file=k7disk.img,if=ide` (no
            `-kernel`): `K7 real` + `K7 pmode` + exit 33. Proves the sovereign boot
            chain + the real→protected transition, self-contained (no boot.asm change).
      - [x] **K7b — load the kernel image from disk + hand off — DONE + gated
            (2026-07-15).** LogOS boots itself END-TO-END. Two-stage sovereign
            loader: the 512-byte MBR (`boot7b.asm`) inits COM1, announces `K7 real`,
            reads stage 2 off disk (BIOS `int 0x13` extended/LBA read) and jumps to
            it in real mode; stage 2 (`boot7b_s2.asm`) enables A20, builds a GDT,
            enters 32-bit protected mode (`K7 pmode`), and via **32-bit ATA-PIO**
            reads the kernel image's two PT_LOAD segments off the disk into their
            physical addresses (`.boot`→0x100000, zeroing its `.bss` tail;
            `.la_image`→0x400000), synthesizes a minimal multiboot info struct
            (mem_lower/upper) and points `EBX` at it — the exact multiboot-compatible
            32-bit state `boot.asm`'s `_start` expects — announces `K7 handoff`, and
            `jmp`s to `_start`. From there the existing kernel brings up long mode +
            the syscall substrate and the LA image speaks **`I AM THAT I AM`** +
            exit(33). All geometry (LBAs, sector counts, phys addrs, bss size) is
            DERIVED from the linked ELF's program headers by `build_k7b.sh`, so the
            loader can never drift from the on-disk image. `gate_k7b.sh` boots
            `-drive file=k7bdisk.img,if=ide -m 256` (no `-kernel`) and asserts the
            whole chain on serial + exit 33. K1→K7 COMPLETE — the sovereign kernel
            boots its own bytes off its own disk with nothing external in the loop.
- [x] 3. Init system (`logosinit.la`, PID-1) *(Linux-userspace prototype; the
      native process model is re-homed onto the kernel at K5/K6)*
- [~] 4. Hardware abstraction layer — **ELEVEN bare-metal drivers DONE + gated
      (HAL.1–5b, 2026-07-15 → 07-17).** The chunk this note once called "the largest
      remaining" — PCI, disk, display — is built. Every driver is written in Lingua
      Adamica on thin asm "physics" (`inb`/`inl`/`outb`/`outl`, the port-space twin of
      `peek`/`poke`), following the pmm.la/paging.la pattern of pure LA logic over a
      minimal physical seam:
      *· **bus** PCI config-space enumeration (HAL.1) · **input** PS/2 keyboard,
      polled (HAL.2) and IRQ-driven via PIC/IRQ1 (HAL.2b) · **storage** ATA read
      (HAL.3) and write (HAL.3b) · **display** linear framebuffer through a PCI BAR
      (HAL.4), bulk fill + memcpy-to-MMIO (HAL.4b), an off-screen z-ordered compositor
      presenting atomically (HAL.4c), and an INTERACTIVE keyboard-driven compositor
      session (HAL.4d) · **network** RTL8139 discovery (HAL.5a) and send+receive
      (HAL.5b), the first DMA driver.*
      *Still absent, and these are what "HAL" now means going forward: **mouse**,
      **USB**, **audio device**, **RTC**, and storage beyond ATA (**AHCI/NVMe**) —
      no driver file exists for any of them. Note every driver above is written
      bitwise-op-free (`div`/`mod` where a shift is wanted, since LA has no `band`/
      `bshl`); the bitwise builtins in `~/logos-bitwise/` would simplify all of them
      and are a hard prerequisite for crypto, not for these drivers.*
      **Staged:**
      - [x] **HAL.1 — port-I/O primitives + PCI enumeration — DONE + gated
            (2026-07-15).** Added `inb`/`inl`/`outb`/`outl` native_codegen3 builtins
            (the port-space twin of peek/poke — the irreducible physics every driver
            needs), appended at rt.asm EOF via the safe peek/poke recipe (existing
            RT_* unchanged; RTLEN 11790→11882, LITERAL_BASE + the four new labels;
            self-host regenerated to a fixed point). `kernel/pci.la` is the first
            bare-metal DEVICE DRIVER written in the language itself: at ring 0 it
            walks PCI config space (mechanism #1, 0xCF8/0xCFC — `outl` the address,
            `inl` the register; `|` is `+` since the bit-fields are disjoint and LA
            has no bitwise ops) and prints every device on bus 0 as vendor:device in
            hex. `gate_hal1.sh` boots it (`-kernel -m 256`) and asserts the 440FX
            host bridge 8086:1237 + PIIX3 ISA 8086:7000 + scan-complete + exit 33.
            The discovery foundation every later driver builds on. `in`/`out` are
            privileged → metal-only (like peek/poke), tested in QEMU not host==native.
      - [x] **HAL.2 — PS/2 keyboard input — DONE + gated (2026-07-15).** The
            kernel's first INPUT sense, the reciprocal of serial output. `kernel/kbd.la`
            is a polling driver in pure LA on the HAL.1 `inb` primitive (NO new
            builtin, NO regen, NO boot.asm change): at ring 0 it reads the i8042
            (status 0x64 / data 0x60), and when the output-buffer bit is set (and not
            the AUX/mouse bit — both read arithmetically, `st mod 2` / `(st div 32) mod
            2`, since LA has no bitwise ops) reads a SET-1 scancode from 0x60, decodes
            press codes (< 0x80) to ASCII via a keymap string, skips releases, and
            echoes the collected line on ENTER (scancode 28). `gate_hal2.sh` injects
            `l o g o s ⏎` via the QEMU monitor (`sendkey`), serial to a file, and
            asserts `kbd:` + `logos` + `kbd done` + exit 33. *(Interrupt-driven input —
            an IRQ1 ISR ring buffer on the K5a PIC path — remains a possible HAL.2b;
            polling was the simpler, fully-autological first cut.)*
      - [x] **HAL.3 — ATA disk read in LA — DONE + gated (2026-07-15).** The kernel
            drives real persistent storage itself. `kernel/ata.la` (pure LA on the HAL.1
            port-I/O primitives — NO new builtin, NO regen): at ring 0 it issues READ
            SECTORS (cmd 0x20) on the primary IDE bus (`outb` the LBA/count/drive to
            0x1F2–0x1F6, 0x1F7), polls the status port for BSY-clear + DRQ-set (bits read
            arithmetically), and drains the 512-byte sector as 128 **32-bit `inl` reads**
            of the data port (the 16-bit register yields two words per dword; bytes
            recovered low-first via div/mod) — the same ATA-PIO sequence K7b's bootloader
            proved, now a driver in the language. `build_hal3.sh` seeds a data disk with a
            signature at LBA 1; `gate_hal3.sh` attaches it (`-drive if=ide`), boots
            `-kernel -m 256`, and asserts the driver echoed the on-disk signature back +
            exit 33. *(Sector WRITE — cmd 0x30 + `outl` the data + cache-flush — is a
            possible HAL.3b.)*
      - [x] **HAL.4 — linear-framebuffer display via a PCI BAR — DONE + gated
            (2026-07-15).** The kernel's first pixels on its own. Two new 16-bit port-I/O
            builtins `outw`/`inw` complete the port-I/O width set (byte/word/dword),
            appended at rt.asm EOF (RTLEN 11882→11934; self-host regenerated to a fixed
            point), and `boot.asm` (`%ifdef HAL4`) identity-maps 0..4 GiB so the high VGA
            LFB BAR is reachable by `poke` (others byte-identical). `kernel/fb.la` at ring
            0: scans PCI for the std VGA (reg0 0x11111234), reads BAR0 (the linear
            framebuffer base), sets 640×480×32 + LFB via the Bochs VBE dispi registers
            (index 0x1CE / data 0x1CF, via `outw`; pitch read back via `inw`), and pokes a
            64×64 red square into the framebuffer. `gate_hal4.sh` boots `-vga std -m 512`,
            waits for the "fb drawn" marker, captures the guest display with QEMU
            `screendump`, and asserts a 640×480 PPM with the top-left 64×64 region red
            (4096/4096). *(Bulk blit / full-screen fill wants a memcpy-to-MMIO primitive;
            byte-`poke` suffices for a rectangle. Compositor/Theourgia on the metal builds
            on this.)*
      - [x] **HAL.5a — NIC discovery (RealTek RTL8139) — DONE + gated
            (2026-07-15).** The kernel's first sight of a network card. Pure port
            I/O like ata.la — no new builtin, no `boot.asm` change. `kernel/nic.la`
            at ring 0 scans PCI (0xCF8/0xCFC) for the RTL8139 (vendor 0x10EC /
            device 0x8139), reads its BAR0 (I/O base, low 2 type bits masked), and
            reads the 6-byte station address off the ID registers IDR0..5 via `inb`.
            `gate_hal5.sh` boots `-device rtl8139` (with a SLIRP `user` netdev for
            5b's wire), asserts the serial shows `nic mac=52:54:00:12:34:56` (QEMU's
            default first-NIC MAC) + clean exit 33. RTL8139 chosen over the e1000
            default because its port-I/O registers + single RX ring suit a
            bitwise-op-free LA driver (e1000 needs high-MMIO + descriptor rings).
      - [x] **HAL.5b — NIC send + receive (RTL8139), the first DMA driver — DONE
            + gated (2026-07-16).** The kernel's first packet on the wire, both
            directions. `kernel/nic5b.la` at ring 0 enables PCI bus-mastering
            (config command reg 0x04 <- 0x07), powers on + software-resets the card,
            programs an 8 KiB RX ring at physical 0x10000000 (RBSTART) and a TX
            buffer at 0x10003000 — both in identity-mapped RAM above the LA stack
            (128 MiB), so the card's DMA lands where poke/peek reach — sets RCR
            (accept broadcast/physical/promiscuous) + CAPR and enables RX+TX (CR
            TE|RE). It pokes a 42-byte broadcast ARP request (who-has 10.0.2.2),
            points TSAD0 at the TX buffer, starts the DMA via TSD0 (len 60), waits
            for TOK, then polls the RX ring and reads the reply straight out of the
            DMA buffer with `peek`: ethertype 0x0806, ARP opcode 2, the SLIRP
            gateway's sender MAC 52:55:0a:00:02:02. `gate_hal5b.sh` boots `-m 512
            -device rtl8139` on a SLIRP `user` netdev and asserts `nic tx ok` +
            `nic rx et=0806 op=02 sha=52:55...` + clean exit 33. The ARP frame is a
            flat space-separated decimal string decoded by a small Z-recursive
            `PUTBYTES` — NOT a deep nested `concat` (which is pathologically slow to
            compile on tiny_host, the font flat-literal lesson: a 41-deep nest took
            >12 min and was killed; the flat form compiles in the normal ~5 min).
            (AegisNet's crypto/onion layer sits far above this bare TX/RX.)
      > ★ **CORRECTION, 2026-09-08 — "gated" below means WRITTEN, not RUN.**
      > `HAL.5a` and `HAL.5b` are wired into `build.sh`. **Every entry from `HAL.5c`
      > to `HAL.5r` is not** — all sixteen `kernel/gate_nic5*.sh` exist, discriminate,
      > and are invoked by NOTHING. Measured 2026-09-08 with two independently written
      > instruments that agree (30 of 89 tracked `gate_*.sh` never invoked); the
      > per-gate disposition is in `build.sh`'s GATE CENSUS block.
      >
      > **The "+ gated" claim below is therefore a claim the suite cannot support** —
      > the same defect `build.sh` records about its own `verified-*` checkpoint tag,
      > which stamped "Full audit passed clean" while no driver gate had run. Left in
      > place and corrected here rather than rewritten sixteen times, so the original
      > wording stays auditable.
      >
      > **Why they are unwired is COST, and the cost is the COMPILE, not the run.**
      > Each gate rebuilds its LA driver through `tiny_host` — ~12 min for 5c, ~51 min
      > for 5q (both measured below) — while the QEMU timeouts are only 60 s. Sixteen
      > in the main suite is many hours. The disposition is the `gate_bootelf.sh`
      > footing: **invoked separately, documented, never opted out of.** They are not
      > abandoned and not superseded; nothing has run them since 2026-07/08.

      - ⚠ **Re-marked 2026-09-10, ahead of the kernel-k1 merge: HAL.5c–5r below say DRIVER DONE,
            not "gated".** Their 16 gates (`kernel/gate_nic5*.sh`) exist on track-d, and each block
            describes what its gate asserts — but `build.sh` invokes none of them, and their runtime
            since the fast-compiler collapse (18 of 18 `build_nic5*.sh` now compile through
            `kernel/ncc3.sh`) is unmeasured. track-d's `build.sh:7356–7363` (at `4f8a1c3`) records the
            gap. Built, not enforced, until a gate is wired.
      - [x] **HAL.5c — an ICMP ECHO round-trip (ping) — DRIVER DONE
            (2026-07-20); gate not run by build.sh.** One IP layer above HAL.5b's ARP: the kernel PINGS the
            SLIRP gateway (10.0.2.2) and receives the echo reply, in Lingua Adamica
            at ring 0. `kernel/nic5c.la` reuses 5b's NIC bring-up verbatim and
            stages a 42-byte ICMP echo request with the IP and ICMP **header
            checksums precomputed offline** (one's-complement 16-bit, baked into
            the flat decimal string — the reason the driver needs no bitwise ops,
            which LA lacks). **The load-bearing finding:** a naive single-shot ping
            FAILS against SLIRP — to unicast the reply SLIRP first ARPs for our MAC
            (10.0.2.15), so that ARP arrives as the first RX packet (`et=0806`) and
            the echo reply never comes (we never answer the ARP). The fix is to
            **seed SLIRP's ARP cache first**: TX a GRATUITOUS ARP REPLY (`GARPDATA`,
            oper 2, spa=tpa=10.0.2.15/our MAC — SLIRP caches a reply's sender and
            answers nothing), so afterwards it already knows our MAC and the echo
            reply arrives as the ONLY RX packet — no ARP responder or ring-advance
            needed. So: TX gratuitous ARP (TSD0) + TX ICMP echo (TSD1) → poll RX →
            decode straight out of the DMA ring with `peek`. `gate_nic5c.sh` boots
            `-m 512 -device rtl8139` on a SLIRP netdev and asserts `nic tx ok` +
            `nic rx et=0800 proto=01 icmp=00` (IPv4 / IP-proto ICMP / ICMP type 0 =
            echo reply — an ARP or unsigned decode cannot fake all three) + `nic
            done`. **Verified live: `nic rx et=0800 proto=01 icmp=00`.** NOTE:
            native_codegen3 takes ~12 min on this program (NIC-sized, like HAL.4h),
            so the gate's rebuild is long — build once + run QEMU manually when
            iterating. A real IP-layer round-trip, driver in the language.
      - [x] **HAL.5d — a DNS resolution round-trip (UDP) — DRIVER DONE
            (2026-07-22); gate not run by build.sh.** One transport layer above HAL.5c's ICMP ping: a real
            UDP/DNS exchange. The kernel sends a DNS **A-query for `dns.google`**
            to SLIRP's built-in DNS proxy (10.0.2.3:53) and receives the UDP
            response straight out of the DMA ring — **resolving a hostname at ring
            0**, in Lingua Adamica, no host OS. `kernel/nic5d.la` reuses 5b/5c's
            NIC bring-up + the gratuitous-ARP seed verbatim and changes only the
            payload + reply check. The 70-byte frame is staged flat with the **IPv4
            header checksum precomputed offline** (`62 a4`) and the **UDP checksum
            set to 0** (disabled — legal for IPv4), so still no bitwise ops. The
            SLIRP MAC rule 5c revealed carries over: dst MAC = `52:55:` + the target
            IP in hex, so 10.0.2.3 → `52 55 0a 00 02 03`. The frame is generated by
            `kernel/gen_nic5d_frame.py` (regenerable, not hand-arithmetic).
            `gate_nic5d.sh` asserts `nic tx ok` + `nic rx et=0800 proto=11
            sport=0035` (IPv4 / IP-proto **17 = UDP** / UDP source port **53** — the
            DNS server answered; an ICMP/ARP decode cannot fake it) + `nic done`,
            and prints `anc=` (the DNS answer count) for observation. **Verified
            live: `nic rx et=0800 proto=11 sport=0035 anc=0002`** — two A records
            (8.8.8.8 / 8.8.4.4), a genuine resolution. **Six-second-safe:** `WAITRX`
            only spins on a status byte; a SLIRP-forwarded DNS RTT is tens of ms
            (~a few thousand poll iters at ~117k/s), far under the ~700k-alloc metal
            heap wall — it finishes first *honestly*, not by luck. Requires host
            network egress (the proxy forwards the query); ~12 min compile like 5c.
      - [x] **HAL.5e — a real ARP RESPONDER + RX-ring advance — DRIVER DONE
            (2026-07-22); gate not run by build.sh.** The honest de-cheat of 5c/5d, which dodged answering
            SLIRP's ARP by PRE-SEEDING its cache with a gratuitous reply (a
            proactive trick, so the wanted reply arrived as the only RX packet —
            no responder, no ring advance). 5e removes the seed and builds the two
            mechanisms 5c's note named as missing: (1) a real **ARP responder** —
            the kernel TXes an ICMP echo request UNSEEDED, RECEIVES SLIRP's ARP
            REQUEST, verifies it out of the DMA ring (`oper=0001`, `tpa=0a00020f` =
            "who has 10.0.2.15?" — asking for US), and TXes a proper ARP REPLY in
            answer; and (2) **RX-ring advancement** — after consuming that first
            packet it advances the RTL8139 `CAPR` (`off2 = align4(4+size)`,
            `CAPR := off2-16` for the -0x10 quirk; no bitwise ops — `align4` is
            `mul(div(add(x)(3))(4))(4)`) so the SECOND packet, the ICMP echo reply
            SLIRP now unicasts knowing our MAC, is read at its own ring offset.
            `kernel/nic5e.la` reuses 5b/5c's bring-up verbatim. **Two bugs found +
            fixed live (both under the ~12-min compile, diagnosed by wire capture
            + progress markers rather than blind rebuilds):** a stray closing paren
            in MAIN's deep nesting (caught offline with a paren-balance check;
            MAIN/RESPOND now generated from matched pieces), and — the real one — the
            ICMP request was fired on TSD1 while the RTL8139 uses its 4 TX
            descriptors round-robin from TSD0, so nothing transmitted (empty pcap
            despite reaching the TX writes); fixed by firing the ICMP request on
            TSD0 first and the ARP reply on TSD1 second, with a `WAITTX` after each,
            exactly 5c/5d's proven order. `gate_nic5e.sh` asserts `nic arp req
            oper=0001 tpa=0a00020f` (SLIRP's request received + decoded — a
            seeded/proactive run never sees this) + `nic rx et=0800 proto=01
            icmp=00` (the echo reply, which arrives ONLY because we answered the
            ARP) + `nic done`. **Fully SLIRP-internal — no host egress, so the gate
            is deterministic** (stronger than 5d's). Six-second-safe: two bounded
            RX poll spins, both round-trips internal. Honest scope: the reply is
            REACTIVE (waits for + verifies the real request — no pre-seeding) with
            static addressing for the known SLIRP gateway; a fully general responder
            that echoes the requester's own sender fields is a follow-up (5f).
      - [x] **HAL.5f — a FULLY GENERAL ARP responder — DRIVER DONE
            (2026-07-22); gate not run by build.sh.** 5e answered SLIRP's ARP but with STATIC peer-addressing
            (the reply's dst + target fields hard-coded for the known gateway). 5f
            makes it general: it READS the requester's own identity out of the
            received request and builds the reply from it, so it is correct for ANY
            requester on a real network. From the ARP request in the RX ring it
            extracts the requester's sender HW addr (sha, ring 26..31) and sender
            proto addr (spa, ring 32..35) and **`COPYN`s** them (a bounded byte-copy
            loop, no bitwise ops) into a reply TEMPLATE: sha → reply eth-dst (buf
            0..5) AND tha (buf 32..37); spa → tpa (buf 38..41). The reply's OWN
            sender fields (our MAC as eth-src + arp sha, our IP as spa) stay static
            — they are our fixed identity, not the peer's. `kernel/nic5f.la` reuses
            5e's proven path otherwise (ICMP on TSD0 first, ARP reply on TSD1, then
            ring-advance + RX the echo reply). **Built clean on the first attempt —
            every 5e lesson applied up front** (flat MAIN with the post-ARP logic in
            a `RESPOND` glyph, TSD0-first descriptor order, `WAITTX` after each fire,
            paren-safe generation, pre-verified parse). `gate_nic5f.sh` asserts the
            generality directly: `nic arp from=52550a000202 spa=0a000202` (the
            requester's MAC + IP READ from the request) + `nic reply
            dst=52550a000202` (the reply's eth-dst READ BACK after the copy — it
            EQUALS the requester's sha, so the reply was built from the request, not
            constants) + `nic rx et=0800 proto=01 icmp=00` (the echo reply, which
            arrives only because the dynamically-built reply was valid) + `nic done`.
            **Verified live; wire capture shows all 4 frames**, and reply #3's eth-dst
            = the requester's MAC from #2. Fully SLIRP-internal → deterministic gate,
            no egress. Six-second-safe (two bounded RX spins + a 16-byte copy).
            NOTE: `native_codegen3` took ~37 min here (bigger than 5e — the copy
            loop + two hex read-back witnesses), near the practical single-image
            ceiling; build once + run QEMU manually when iterating.
      - [x] **HAL.5g — an ICMP ECHO RESPONDER — DRIVER DONE (2026-07-23); gate not run by build.sh.** The
            RECEIVE-side twin of HAL.5c: 5c pinged the gateway and read the reply;
            5g **answers a ping sent TO us** — the kernel serving the network
            rather than initiating. SLIRP won't deliver an inbound ICMP, so the
            guest runs on a QEMU `socket` netdev and a small external pinger
            (`kernel/ping_harness.py`, the sole L2 peer) unicasts an ICMP echo
            REQUEST to our MAC. `kernel/nic5g.la` at ring 0 receives it and builds
            the echo REPLY **from the request** (no static frame): `COPYN` the whole
            request out of the RX ring, then mutate in place, reading the originals
            straight from the ring so the swaps need no temporary — eth src↔dst, ip
            src↔dst, icmp type 8→0, and the ICMP checksum by its one-word delta
            (`+0x0800` with end-around carry, since type<<8|code drops by 0x0800;
            f7fd→fffd). The **IP header checksum is unchanged** — swapping src/dst
            leaves the header sum identical. All arithmetic, no bitwise ops. Reuses
            5b/5c's bring-up; the NIC's promiscuous RCR (AAP) accepts the unicast
            without programming the MAC registers. **Gated two ways** (`gate_nic5g.sh`):
            the guest's own serial (`nic icmp req type=08 from=52550a000202` — the
            request received + the pinger's MAC read from the ring — then `nic icmp
            reply sent` / `nic done`) AND the pinger's independent end-to-end check —
            it receives the reply and **verifies it in full**: IPv4/ICMP, addresses
            swapped back (src=us, dst=pinger), type 0, and the **ICMP checksum sums
            to 0xffff** (so the kernel's delta math is proven, not just the type).
            Fully self-contained — the pinger is the only peer, no host egress,
            deterministic. Built clean on the first attempt (all 5e/5f lessons
            applied) and the whole reply/checksum logic was unit-tested against the
            pinger BEFORE the ~37-min compile (feedback loop made cheap first). Needs
            -m 512 + python3; near the single-image compile ceiling.
      - [x] **HAL.5h — a UDP ECHO RESPONDER — DRIVER DONE (2026-07-23); gate not run by build.sh.** The
            TRANSPORT-layer sibling of 5g: where 5g answered an ICMP echo, 5h answers
            a **UDP datagram** sent to our echo port (7), returning its payload. Same
            receive-side shape — `kernel/ping_harness.py` in `udp` mode is the sole L2
            peer over a QEMU `socket` netdev — and `kernel/nic5h.la` builds the reply
            **from the request**: `COPYN` the frame out of the RX ring, then swap
            eth src↔dst, ip src↔dst and the udp ports, reading each original straight
            from the ring so no temporary is needed. **Simpler than 5g by design:** the
            UDP checksum is OPTIONAL in IPv4, so the reply sets it to 0 (disabled) and
            there is no checksum arithmetic at all; the IP header checksum is unchanged
            because swapping src/dst is commutative. All arithmetic, no bitwise ops.
            Fires on TSD0 (the 5e lesson — the RTL8139 uses descriptors round-robin
            from TSD0, and firing on TSD1 produced an empty pcap while every TX write
            appeared to succeed). **Gated two ways** (`gate_nic5h.sh`): the guest's own
            serial (`nic udp req proto=11 dport=0007` — IP proto 17 to our echo port,
            read from the DMA ring — then `nic udp reply sent` / `nic done`) AND the
            sender's independent end-to-end check — IPv4/UDP, addresses **and ports**
            swapped back, and the **payload returned byte-for-byte**. Fully
            self-contained and deterministic; needs -m 512 + python3. The UDP transform
            was unit-tested against the harness BEFORE the compile (correct output
            accepted, corrupted payload and wrong port both rejected), so the ~14-min
            `native_codegen3` build was entered with the logic already proven.
            **HONEST SCOPE — a fixed-offset assumption the gate cannot see:** the
            witness reads ring offsets 40/41 = frame bytes 36/37, which is the UDP
            destination port only when the IP header is exactly 20 bytes (IHL=5, no
            options). That holds for every datagram the harness sends, so the gate is
            sound as written — but an options-bearing header would misreport the
            witness *and* make `RESPOND`, which uses the same fixed offsets, build a
            malformed reply. **The whole 5x arc shares this assumption**; parsing IHL
            is the follow-up and needs only division, no bitwise ops.
      - [x] **HAL.5i — an IHL-GENERAL UDP echo responder — DRIVER DONE
            (2026-07-23); gate not run by build.sh.** The follow-up 5h's own scope note named, done: the
            kernel no longer ASSUMES a 20-byte IPv4 header, it **reads the header
            length out of the packet** — `ihl = mod(RB(18))(16)` (the low nibble of
            frame byte 14) and `u = 14 + 4*ihl`, so the UDP header is located at 34
            when IHL=5 and 38 when IHL=6. Extracting the nibble is `mod` and scaling
            is `mul`, so this stays inside the standing no-bitwise-ops constraint;
            no new builtin, no regen, zero Track-A impact. **Minimal by
            construction:** only the three UDP fields move, because the eth
            addresses precede the IP header and ip src/dst sit at fixed offsets
            12/16 *within* it — all four are IHL-independent and keep 5h's
            constants. Substituting `u=34` reproduces 5h's `RESPOND`
            character-for-character, so at IHL=5 this **is** the already-gated
            program: a strict generalisation, not a rewrite.
            **★ The gate had to be made able to fail first.** A gate that only
            sends IHL=5 passes identically with or without the fix, so the work
            started at the harness: `ping_harness.py` gains a `udpopt` mode — the
            same datagram behind a 24-byte header via a 4-byte NOP/NOP/NOP/EOL
            option block, deliberately semantics-free because the point is to MOVE
            where the UDP header starts, not to ask the kernel to honour an option.
            `gate_nic5i.sh` runs the SAME kernel twice (`udp`→ihl=05,
            `udpopt`→ihl=06) and asserts **the ihl the guest actually parsed**, so
            the serial proves the kernel read the header rather than happening to
            be right.
            **★ Red-path tested against the real prior kernel, not just a model.**
            HAL.5h's actual ELF was run against a `udpopt` datagram and failed as
            predicted — and more informatively: it reported `dport=0100`, because
            with IHL=6 the option bytes `01 01 01 00` occupy frame 34..37 and 5h
            read bytes 36/37 as the port. **Its serial still said `nic udp reply
            sent` / `nic done`** — it transmitted a malformed reply and called the
            run healthy. Only the independent external validator caught it, which
            is the whole argument for gating on two witnesses: the guest's
            self-report alone passes a wrong answer.
            *Honest scope:* no ethertype/proto pre-check (the first frame received
            is parsed as ours — inherited from 5h/5g, not introduced here), no IHL
            sanity bound, no IP-total-length cross-check, the UDP checksum still
            disabled on the reply and unverified on the request, and single-packet
            (no RX-ring advance — that is 5e's mechanism). **5i fixes the UDP
            responder only; 5c/5d/5g carry their own fixed-offset assumptions and
            each would need the same treatment.**
      - [x] **HAL.5j / 5k / 5l — the IHL series COMPLETED across the arc — DRIVERS
            DONE (2026-07-23); gates not run by build.sh.** 5i removed the fixed-offset assumption from
            the UDP responder; these three remove it everywhere else it existed.
            All share one rule — `ihl = mod(RB(18))(16)`, `L4OFF = 14 + 4*ihl` —
            expressed once per kernel rather than four transcriptions of a
            constant, and all arithmetic (`mod`/`mul`), so no bitwise ops, no new
            builtin, no regen.
            **5j — ICMP echo RESPONDER (generalises 5g).** The one that mattered:
            like 5h it BUILT A MALFORMED PACKET under IHL≠5, writing the reply's
            ICMP type and checksum at frames 34/36/37. The checksum is still
            *adjusted* (+0x0800, end-around carry) rather than recomputed; the
            pinger verifies it sums to 0xffff at both header lengths, so the
            delta math is proven, not just the offsets. Red-path: 5g reports
            `type=01` — and, exactly as 5h did, still prints `nic icmp reply
            sent` / `nic done`. **A second independent confirmation, in a
            different protocol, that a device reporting its own success will
            report success for a wrong answer.**
            **5k / 5l — the REQUESTERS (generalise 5c / 5d).** A genuinely
            WEAKER class, kept labelled as such: these construct nothing from the
            reply, so they misreported *diagnostics* rather than corrupting the
            wire — worth fixing because a lying witness is what hides the next
            bug (5h's defect was found by reading its witness), but not the same
            defect. Red-path: 5c reports `icmp=01`; 5d reports `sport=0101
            anc=8180` — the option bytes as the port AND the DNS flags field as
            the answer count. **Their gates are SINGLE-WITNESS by necessity** —
            these kernels send no reply, so the RX parse is observable only on
            their own serial; the harness confirms the kernel TXed, not how it
            parsed. Each is gated twice regardless (SLIRP round-trip at IHL=5 to
            preserve real-network interop, plus an INJECTED IHL=6 reply, since
            SLIRP cannot emit IP options).
            **★ THE GATE BUG THIS SERIES PAID FOR, worth more than the kernel
            changes.** 5k's first run FAILED while its serial showed a perfectly
            correct `ihl=06 icmp=00` parse. With QEMU on `-netdev socket,listen=`
            and the harness connecting, a REQUESTER kernel transmits within the
            first few hundred ms of boot and QEMU DROPS frames sent while no peer
            is attached — so the harness saw nothing and the gate reported a
            failure that said nothing about the kernel. **The gate was wrong, not
            the code.** Fixed directionally, not by timing luck: the harness
            LISTENS, QEMU CONNECTS, and the gate waits for `PINGER: listening`
            before launching QEMU, so the peer exists before the guest boots and
            the race is gone by construction. Deleting the check would also have
            gone green — by lowering the bar. Responder gates are immune (they
            transmit only after receiving) and were left untouched.
            *Honest scope, shared by the whole arc and unchanged:* no
            ethertype/proto pre-check, no IHL sanity bound, no IP-total-length
            cross-check, single packet (no RX-ring advance). 5e/5f are ARP and
            never touch the IP header, so they were never affected.
      - [x] **HAL.5m — a frame-CLASSIFYING ICMP responder with RX-RING ADVANCE
            — DRIVER DONE (2026-07-23); gate not run by build.sh.** The first 5x kernel that decides
            whether a received frame is *for it*. Every kernel through 5l did
            `WAITRX` then parsed whatever landed first as its own protocol,
            reading ring slot 0 and nothing else — **measured on the shipped 5j
            before 5m was written**: given an ARP broadcast ahead of a real echo
            request, 5j printed `nic icmp req ihl=00 type=00`, built a reply out
            of the ARP frame, **transmitted it**, and never saw the ping. ARP
            broadcasts are constant on a real LAN, so that is the normal case.
            Three fixes: **classify** (ethertype 0800 + proto 1); **bound
            `ihl >= 5`** — without it an ARP frame yields `L4OFF = 14`, an offset
            pointing back into the Ethernet header, which is precisely the
            `ihl=00` 5j printed, so this bound is what turns a silent misparse
            into a rejection; and **advance + retry** — on a non-match move CAPR
            past the packet and examine the next, reusing 5e's
            `NEXTOFF(o) = align4(o+4+RXLEN2(o))`, `CAPR := NEXTOFF−16`, with
            frame byte k of the packet at o read via `RB2(o)(k+4)`. Arithmetic
            only. **Bounded by FUEL(8)** — a ring full of noise reports
            `nic no match` and stops; an unbounded retry would have been a new
            way to hang. **Strict extension:** at o=0 with a matching first
            packet, `RESPOND` is 5j's construction unchanged, IHL generality
            included. Composes 5e's ring advance with 5i/5j's responder.
            **Gate is two-witness** (the kernel transmits, so the pinger verifies
            independently) **and asserts the DECISION, not the outcome** — the
            observed trace is `nic skip et=0806` then `nic icmp req ihl=05
            type=08`, so a kernel that answered correctly *by luck* without
            classifying would fail on the absent skip witness. Two negative
            assertions: `nic skip` must NOT appear on a clean ring (a classifier
            wrongly rejecting a good frame would otherwise hide behind a
            successful retry), and the literal `ihl=00` must not appear on the
            noisy one (5j's regression fingerprint). Build 38 min, the largest of
            the arc.
            *Honest scope:* no ring WRAP handling (5e carries the same limit).
            Classification is ethertype + proto + ihl only — it does NOT check
            the frame is addressed to us (promiscuous RCR accepts anything), nor
            the ICMP type, nor the IP checksum. **5m covers the ICMP responder
            only; 5i's UDP responder and the 5k/5l requesters still read slot 0
            without classifying.**
      - [x] **HAL.5n / 5o / 5p — frame classification extended across the arc —
            DRIVERS DONE (2026-07-23); gates not run by build.sh.** 5m's scope note said it covered the ICMP
            responder only; these close the rest. **5n** generalises the UDP
            responder (5i), **5o** the ICMP requester (5k), **5p** the DNS
            requester (5l). Same machinery as 5m verbatim in shape — classify
            (ethertype 0800 + expected proto), bound `ihl >= 5`, and on a
            non-match print `nic skip et=XXXX`, advance CAPR past the packet
            (`align4(o+4+len)−16`), and retry the next ring slot, FUEL(8)-bounded.
            5n is a strict extension of 5i (its RESPOND reduces to 5i's UDP reply
            at o=0); 5o/5p keep their IHL-general witnesses but read them at the
            matched offset. **Red-pathed against 5i's real ELF:** given an ARP
            broadcast ahead of a UDP datagram it printed `nic udp req ihl=00
            proto=55 dport=0800` — the ARP frame read as IPv4, ARP bytes taken as
            proto and port — replied with garbage, and never saw the datagram.
            5n classifies it out. 5n is two-witness; 5o/5p single-witness (they
            send no reply). Each noise case asserts the DECISION (`nic skip
            et=0806`) plus a negative assertion on the `ihl=00` signature; 5o/5p's
            noise cases carry IHL=6 replies, testing classification and IHL
            generality together. Classification proven in Python against real
            2-packet ring images before compiling.
            *A gate-honesty note recorded because it recurred:* gate_nic5n.sh's
            PASS line first described `valid_echo_reply`'s ICMP check when the UDP
            modes run `valid_udp_echo` — a blanket sed had replaced lowercase
            `icmp` but not `ICMP`. The assertions were always correct; only the
            claim string lied. Fixed and 5n RE-RUN so the recorded output matches
            what is tested (the PASS string is the claim). 5o/5p were clean.
            *Honest scope:* no ring wrap (5e's limit); classification is
            ethertype+proto+ihl only. **The ORIGINAL pre-IHL kernels (5c/5d/5g/5h)
            still read slot 0 without classifying** — 5m–5p are their generalised
            successors; retiring the originals is a separate decision.
      - [x] **HAL.5q — a SELF-REPAIRING NIC driver (Tier-2b "self-repairing
            drivers", first instance) — DRIVER DONE (2026-08-03); gate not run by build.sh.** The AATC
            Sense→Diagnose→Prescribe→Retry loop (`aatc.la`) reinstantiated over a
            DEVICE organ: the NIC's transmit path. Extends HAL.5m (the
            frame-classifying ICMP responder) and makes its TX fault-tolerant.
            **The pre-existing bug it fixes:** every 5x kernel's `WAITTX` was
            UNBOUNDED — a transmit that never completes (TOK/TSD bit15 never sets)
            hung the kernel forever. `kernel/nic5q.la` adds `WAITTXB`, fuel-bounded
            exactly like `WAITRX`, so a wedged TX returns a timeout sentinel
            instead of spinning. **The fault is real and self-inflicted:** SETUP's
            first pass deliberately leaves TE (transmit-enable) OFF, so the first
            transmit genuinely cannot complete. On the bounded timeout the driver
            SENSES TSD0, DIAGNOSES (`nic tx wedged tsd=003c`), PRESCRIBES (re-enable
            TE, `CR := TE|RE`), RETRIES bounded, and reports `nic tx recovered` or
            the loud `nic tx dead` if the retry also times out. **Fault manifestation
            VERIFIED in QEMU** (the load-bearing unknown the design flagged): QEMU's
            RTL8139 does withhold TOK with TE off — serial shows `nic tx wedged
            tsd=003c` (length 0x3c, TOK unset) then `nic tx recovered`, and the
            pinger (`ping_harness.py`) independently verifies the *repaired*
            transmit put a correct ICMP echo on the wire. **Red-pathed against
            `nic5q_ctrl`** (`kernel/nic5q_ctrl.la` + `build_nic5q_ctrl.sh`, the
            repair branch removed): same fault manifests, but it diagnoses and
            stops — the pinger gets NO reply (rc=1), so the gate DISCRIMINATES and
            5q's green is not vacuous. `gate_nic5q.sh` asserts, in order: the fault
            manifested (`nic tx wedged`, load-bearing), the repair worked (`nic tx
            recovered` + valid echo, `nic tx dead` absent), and the red-path
            (control gets no reply). *Gate-honesty note:* the control still prints
            `nic icmp reply sent` unconditionally (that line is OUTSIDE the transmit
            branch), so the red-path keys on the PINGER's rc, never that serial
            line — as the gate does. *Honest scope:* a self-inflicted fault proves
            the detect→diagnose→repair→retry MECHANISM, not universal
            fault-tolerance; TX-only (RX-ring-wedge and a real TABT are later
            slices, 5r+). *Build cost:* RESPOND is a depth-20 / 1095-char SEQ tower
            → ~51 min via `tiny_host` (~4x HAL.5c's ~12 min). **A refactor into
            shallow helper glyphs (`HDRSWAP`/`SETCKSUM`/`XMIT`/`TXREPAIR`) was
            TRIED and REVERTED (2026-08-04):** clean measurement showed only
            User 44m38s vs 50m52s (~12% faster) but **4.2x the memory** (2.9 GB vs
            ~700 MB) — so max-depth 20→12 is NOT the bottleneck (cost tracks total
            node-count, not the deepest glyph), and the memory regression + arc
            divergence outweighed a 12% gain that still needs the fast path anyway.
            The real fast path is `native_codegen3_selfhost.bin` (~2s, byte-verified
            identical to `tiny_host`) — use it for iteration; the authoritative
            gate stays on `tiny_host`. Do NOT re-attempt the glyph-split refactor.
            Not wired into `build.sh` (the whole 5x arc runs standalone).
      - [x] **HAL.5r — a SELF-REPAIRING (RX-side) NIC driver — DRIVER DONE
            (2026-08-03); gate not run by build.sh.** The RX twin of HAL.5q: same AATC
            Sense→Diagnose→Prescribe→Retry loop, applied to the NIC's RECEIVE
            organ. TX is clean (TE on); RX is deliberately faulted — SETUP's first
            pass leaves RE (receive-enable) OFF (`CR := 4`). **Fixes a real latent
            bug found while building this:** every prior 5x kernel's `WAITRX` used
            fuel `20000000`, and on a genuinely stuck RX the native kernel recurses
            ~20M deep and OVERFLOWS THE STACK — a deterministic `EXCEPTION 0e`
            (`rip=0x100005`), reproduced, and shown to vanish when the fuel is
            dropped to `200000` (clean `nic rx timeout`). So the bound is not
            cosmetic: an unbounded/over-large RX wait *crashes* the kernel on a
            stuck receiver, exactly as the unbounded `WAITTX` *hung* it (5q).
            `kernel/nic5r.la` bounds `WAITRX` (`RXFUEL=200000`) and, on the clean
            timeout, SENSES CR, DIAGNOSES (`nic rx wedged cr=05`), re-enables RE
            (`CR := TE|RE`), and RETRIES — a `rep` flag bounds it to ONE repair
            (a second timeout prints the loud `nic rx dead`). Because the pinger
            sends several requests, one arriving after RE is re-enabled is received
            and answered (`nic rx recovered` → `nic tx ok` → reply); the pinger
            independently verified the echo (rc=0). **Red-pathed vs `nic5r_ctrl`**
            (RX repair removed): same fault manifests, it diagnoses and stops, RE
            stays off, pinger gets no reply (rc=1) — the gate discriminates.
            `gate_nic5r.sh` asserts fault-manifested (`nic rx wedged`) /
            repair-worked (`nic rx recovered` + echo, `nic rx dead` absent) /
            red-path. *Honest scope:* a self-inflicted RE-off fault proves the
            detect→diagnose→repair→retry MECHANISM, not universal RX
            fault-tolerance (a real CAPR/ring wedge that preserves the buffered
            frame is a later slice); the recovery relies on the peer re-sending,
            which ICMP ping does. Shares 5q's RESPOND (nested; the glyph-split
            refactor was tried and reverted — see 5q). Same ~51-min tiny_host build
            cost; use `native_codegen3_selfhost.bin` (~2s) for iteration.
            Standalone gate, not in `build.sh`.
      - [x] **HAL.3b — ATA disk WRITE, the write-twin of HAL.3 — DONE + gated
            (2026-07-16).** The kernel now PERSISTS to its own disk. Pure LA on the
            HAL.1 port-I/O primitives — no new builtin, no regen. `kernel/ata3b.la`
            at ring 0 issues WRITE SECTORS (cmd 0x30) for a 28-bit LBA (same
            LBA/count/drive setup as the read, only the command byte differs), waits
            BSY-clear + DRQ-set, pushes one 512-byte sector as 128 little-endian
            32-bit `outl` writes to the data register 0x1F0 (the write-mirror of the
            read's 128 `inl`s), issues CACHE FLUSH (cmd 0xE7) + waits BSY, then reads
            the sector back (the proven HAL.3 read path) and echoes it. The sector is
            a printable signature + NUL padding to 512 (`ZEROS` a small Z-loop).
            `gate_hal3b.sh` boots a BLANK `-drive if=ide` disk, asserts the serial
            round-trip (`ata write done` + the echoed signature + exit 33) AND —
            independent proof — that the signature is on the disk FILE at LBA 2
            (offset 1024) though it was seeded all-zero, so the bytes came from the
            driver's write. (Sector WRITE was the last obvious HAL.3 follow-up.)
      - [x] **HAL.2b — IRQ-driven keyboard (PIC + IRQ1), the interrupt-driven twin
            of HAL.2 — DONE + gated (2026-07-16).** The kernel's first real
            interrupt-driven device. `kernel/kbdirq.asm` (`%ifdef HAL2B`, zero bytes
            otherwise — the guard verified byte-identical) mirrors K5a's `timer.asm`:
            `kbd_setup` remaps the 8259 PIC (master 0x20-0x27), installs
            IDT[0x21]->`kbd_isr`, unmasks ONLY IRQ1; `boot.asm` calls it + `sti`.
            `kbd_isr` is minimal/transparent (rax/rdx saved) — on each key event's
            IRQ1 it reads the SET-1 scancode from 0x60 into a 256-byte ring at
            0x320008, bumps a 1-byte head at 0x320000, EOIs the PIC. `kernel/kbd2.la`
            never touches the i8042: it keeps its own tail and, whenever
            `peek(0x320000)` (head) != tail, reads `peek(0x320008+tail)`, decodes via
            HAL.2's proven SET-1 keymap (releases >=0x80 fall off the table -> ""),
            until ENTER (sc 28). `gate_hal2b.sh` injects `l o g o s <enter>` via the
            QEMU monitor and asserts the echoed `logos` + `kbd done` + exit 33. So a
            real hardware interrupt path (PIC + IRQ1 + IDT gate) drives input, the LA
            program woken by the keyboard rather than polling it.
      - [x] **HAL.2c — PS/2 mouse (the AUX device) — DONE + gated (2026-07-20).**
            The pointer twin of HAL.2, and the first driver to use BOTH port-I/O
            directions: `kernel/mouse.la` (pure LA, `%ifdef`-free — the default
            ring-0 boot path, no boot.asm change, no regen) brings the mouse up
            itself with `outb` — `0xA8` enables the aux clock, then `0xD4`/`0xF4`
            enable data reporting — drains the `0xFA` ACK, then polls the i8042
            (status `0x64` bit5 = AUX, the exact complement of HAL.2's keyboard
            skip / data `0x60`) and decodes 3-byte packets (flags, dx, dy), the
            bit reads arithmetic (`(st div 2^k) mod 2`) since LA has no bitwise
            ops. `gate_mouse.sh` injects motion + a click via the QEMU monitor
            (`mouse_move`/`mouse_button`, the pointer analogue of HAL.2b's
            `sendkey`) and asserts: every packet carries the flags bit3 sync bit
            (a keyboard read can't fake it), at least one carries non-zero motion,
            one carries a button press, and clean exit 33. Because QEMU only
            queues mouse packets AFTER `0xF4`, a passing gate proves the LA init
            ran. **BOUNDED BY DESIGN** — reads a fixed 3 packets then returns, so
            it stays far under the six-second heap wall below (a correct gate, not
            merely time-bounded; the counter-example to the interactive slices).
      - [x] **HAL.2d — a POINTER: signed decode + a live cursor — DONE + gated
            (2026-07-20).** HAL.2c proved the packet stream arrives; HAL.2d turns
            raw packets into the state a window manager moves things by.
            `kernel/pointer.la` sign-extends the 9-bit deltas (a raw byte with its
            flags sign bit — bit4/bit5 — set is `raw - 256`, the same S32 fold
            `theourgia_input.la` does for evdev, here in one subtraction), reads
            the button bits (0/1/2 = L/R/M), and accumulates a CURSOR (x,y)
            **clamped to 640x480**. `gate_pointer.sh` injects a right-then-LEFT
            move + a click and asserts `seen 1 1` (ng=1: a NEGATIVE dx was decoded,
            so the sign fold ran — unsigned decode could never set it; bt=1: the
            left button down) and `cursor 125 100` — x>100 proves the add/clamp
            ACCUMULATES (a no-op would stay at the 100 origin), in-bounds proves
            the CLAMP holds — exit 33. **A codegen lesson re-paid (HAL.4e's):** the
            first cut printed a concat-heavy line per packet and native_codegen3
            (superlinear in nesting depth) would not finish; flattening the loop
            body to thread two 0/1 witnesses instead of formatting per-packet made
            it compile (~4 min). BOUNDED (4 packets), reuses HAL.2c's exact init +
            poll — no boot.asm change, no regen. The pointer HAL.4x can consume.
      - [x] **HAL.2e — the SCROLL WHEEL (IntelliMouse / IMPS-2) — DONE + gated
            (2026-07-20).** A PS/2 mouse reports a Z axis only after the guest
            performs the IntelliMouse "magic knock": set the sample rate to 200,
            then 100, then 80 (each `0xF3 <rate>` via the `0xD4` aux prefix). The
            mouse then switches to device id 3 and every packet grows a FOURTH
            byte — the signed wheel delta. `kernel/wheel.la` does the knock, reads
            4-byte packets (`RDPKT4`), and threads a witness `wz` = a non-zero
            wheel delta was decoded. `gate_wheel.sh` injects `mouse_move dx dy DZ`
            (QEMU's wheel channel) and asserts `wheel 1` — a non-zero z can ONLY
            appear if the knock switched the mouse to 4-byte packets (without it a
            4-byte read desyncs), so a pass proves the knock landed — exit 33.
            **Codegen lesson, measured twice now:** the first cut drained an ACK
            with a `POLLM` spin after EACH knock write, inlining the Z-combinator
            ~6× on top of `RDPKT4` — codegen (superlinear in nesting) ran past a
            400 s budget and was killed. Fix: SEND all knock bytes with no
            per-command wait (QEMU clears IBF synchronously), then drain every
            queued ACK ONCE with `DRAINALL` — one Z, not six — and it compiled
            (~4 min). BOUNDED (4 packets); no boot.asm change, no regen.
      - [x] **HAL.4h — a MOUSE CURSOR SPRITE on the framebuffer — DONE + gated
            (2026-07-20).** The first slice to cross **input × display**: HAL.2d's
            mouse-driven cursor drawn as a real sprite on HAL.4's linear
            framebuffer. `kernel/cursor.la` (built `-D HAL4`) brings up BOTH the
            LFB (PCI-scan the std VGA, read BAR0, set 640×480×32 via the Bochs VBE
            dispi regs — verbatim from `fb.la`) AND the PS/2 mouse (HAL.2c init),
            reads a bounded 4 packets, sign-extends the deltas (HAL.2d) into a
            clamped cursor, draws an 8×8 red sprite AT the cursor with a single
            FLAT-INDEX loop, then reads the framebuffer BACK with `peek` and
            reports over serial: `cur 170 100` (mouse drove it off the 100 origin,
            clamp held), `sp 255` (the sprite's centre pixel reads back RED — drawn
            at the cursor), `off 0` (a fixed far control pixel stayed 0 — localised,
            no runaway). Verified by peek-back, NOT a screendump, so it EXITS
            (exit 33) — fully BOUNDED, no six-second exposure, unlike the `comp_*`
            interactive compositors. `gate_cursor.sh` asserts all four + exit 33.
            **Codegen frontier (measured):** this fused fb+mouse+draw program is
            the heaviest metal LA yet — native_codegen3 took **~11 min**. Two depth
            fixes were needed to compile it AT ALL: (1) `RUN` returns the cursor as
            a PAIR and the drawing happens in `MAIN`, so `RECT`'s Z-loop is NOT
            nested inside `RUN`'s Z (no **Z-in-Z** — the dominant superlinear cost);
            (2) the background fill was dropped for a single control pixel (one
            `RECT` inline, not two). Even so ~11 min — the practical ceiling for a
            single-image fused slice is near here; a richer on-metal pointer UI
            wants the interpreted-asm / native-backend speedups Track A is building.
      - [x] **HAL.4b — bulk framebuffer fill + memcpy-to-MMIO, the language's
            FIRST TERNARY builtins — DONE + gated (2026-07-16).** HAL.4 drew its
            square with a poke (and a beta-reduction) per byte — 12288 for 64x64,
            and a full 640x480 screen was never attempted. HAL.4b adds the two
            bulk primitives a compositor's inner loop runs on, appended at
            `native_codegen3_rt.asm` EOF so every existing `RT_*` address is
            unchanged (verified: only `RTLEN`/`LITERAL_BASE` shift): `rt_fill`
            (`rep stosd` — `count` dwords of `value`; a pixel IS one dword at
            32bpp) and `rt_memcpy` (`rep movsb` — the backbuffer->LFB blit).
            **Both are ternary, which the compiler could not emit at all**: this
            grew `native_codegen3` a third arity — `IS_BUILTIN3`/`RT_TER`/`CG_TER`
            plus a `CG_APP` arm recognising a ternary head one `APP` level deeper
            than a binop's (guarded by `NODE_TAG(g)="APP"` BEFORE `APP_F(g)`, the
            trap `INT_LIT_SAFE` documents). `CG_TER` extends `CG_BIN`'s shape by
            one operand — push a1, push a2, evaluate a3 into rax, then `pop rsi`
            (=a2) + `pop rdi` (=a1) — the pops AFTER a3's code, so a3 clobbering
            rdi/rsi cannot corrupt the earlier operands. Safe across a collection
            because the runtime GC is conservative mark-sweep (non-moving) and
            scans the native stack from `STACK_BASE`. `kernel/fb4b.la` fills all
            307200 pixels in ONE rep stosd, fills a 64x64 red backbuffer in plain
            RAM at 0x340000 (proving fill works off-MMIO), and blits it to
            (100,100) row-by-row (rows are contiguous in RAM but pitch-strided on
            screen). `gate_hal4b.sh` asserts each primitive SEPARATELY and twice
            over — the driver's own `peek` read-back on serial (`fb4b out=128,0`
            proves fill painted where nothing else wrote; `fb4b in=0,255` proves
            memcpy landed; either alone is passable by a broken primitive) AND an
            independent screendump (4096/4096 red at (100,100), blue at 6/6
            far-flung samples). The per-pixel poke loop is retired.
      - [x] **HAL.4c — THE COMPOSITOR ON THE METAL — DONE + gated
            (2026-07-16).** What HAL.4b's bulk primitives were built for, and the
            last HAL step. A compositor is not "draw pixels" (HAL.4 did that): it
            composes a whole frame OFF-SCREEN, z-ordered, then presents it
            ATOMICALLY — the panel never sees a half-drawn scene. `kernel/comp.la`
            at ring 0: a backbuffer at 0x10000000 (256 MiB of ordinary RAM, laid
            out at the SCREEN'S OWN pitch so presenting needs no re-striding —
            `-m 512`, like HAL.5b's DMA ring); ONE `fill()` clears the desktop
            (307200 px, one rep stosd); `RECT` lays each window with one `fill()`
            PER ROW (a row is contiguous, but consecutive rows are
            pitch-strided); z-order IS paint order (the painter's algorithm), so
            window B — laid last and overlapping A — occludes it; then `PRESENT`
            moves the entire 1,228,800-byte frame to the LFB in ONE `memcpy()`.
            **Deliberately NOT `import("theourgia.la")`:** Stage-1's surface core
            has the right SEMANTICS (a z-ordered stack of rects) but its surfaces
            are lists of row strings spliced per blit — this repo's own note
            records it is "O(n²) per row and cannot scale to a real panel", which
            is why even the Linux-side live renderers build their framebuffer
            directly; and every kernel driver is flat/import-free (the
            import-mangler makes codegen of an importer pathologically slow). So
            HAL.4c keeps theourgia's semantics and drops its representation: the
            backbuffer IS the framebuffer's layout, every surface a `fill()`.
            `gate_hal4c.sh`'s load-bearing assertion is the **OVERLAP pixel** —
            it must be B's green; **if z-order were inverted it would read red and
            every other assertion would still pass** — checked on both paths: the
            driver's own `peek` read-back (`comp ov=0,255,0`) and an independent
            screendump (desktop 4/4 blue, A-only 4/4 red, B-only 4/4 green,
            overlap 4/4 green). Item 6 (Display protocol & compositor) now has a
            real metal realisation; the interactive/input-driven session on bare
            metal (Theourgia Stages 5-9's live loop, minus Linux DRM/evdev) is
            what remains → **DONE in HAL.4d.**
      - [x] **HAL.4d — THE INTERACTIVE COMPOSITOR SESSION ON THE METAL — DONE +
            gated (2026-07-17).** What HAL.4c named as "what remains": Theourgia's
            INNER LOOP driven by real keyboard input, at ring 0 — read a key → move
            a window → **re-compose** the z-ordered frame off-screen → **re-present**
            it, forever, until ENTER. `kernel/comp_session.la` fuses two proven
            metal drivers, both flat + import-free: HAL.4c's compositor (`SCENE`
            z-ordered, `PRESENT` = one `memcpy` of the whole frame to the LFB) and
            HAL.2's **polling** PS/2 reader (`inb` on 0x60/0x64) — polling, so it
            reuses HAL.4c's straight-line `-D HAL4` boot with **no IRQ/PIC setup
            added**. WASD moves window B; each keystroke recomposes + presents a NEW
            frame. `gate_comp_session.sh` injects keystrokes through the QEMU
            monitor (`sendkey d ×3`, then `ret`) and reads the SERIAL witness: the
            initial probe pixel (200,150) is B's green (`session ov=0,255,0`); after
            3× right the window has moved (`session bx=300`); and the probe is now
            window A's **red showing through** (`session ov=0,0,255`) — the
            load-bearing assertion, since **a static frame, or a loop that moved a
            variable without re-presenting, would leave it green and FAIL**; then
            `session done` + **exit 33**. So a real recomposition + present is driven
            by real input, on bare metal, with no Linux DRM/evdev. *Honest scope /
            note:* `comp_session.la`'s `native_codegen3` compile is **~13 min** (the
            backend's codegen is superlinear in program size + nesting depth — the
            known compile-blowup on larger programs); the ELF is built out of band
            (`build_comp_session.sh`) and gitignored, and the gate boots it — the
            same pattern as the heavy kernel ELFs. Item 6 (Display protocol &
            compositor) now has an *interactive* metal realisation; a movable TEXT
            window (a terminal) is the next compositor step.
      - [x] **HAL.4e — A MOVABLE TEXT WINDOW ON THE METAL — DONE + gated
            (2026-07-18).** What HAL.4d named as next. `kernel/comp_text.la`
            fuses HAL.4d's compositor with `theourgia_font.la`'s 8x8 bitmap font
            (copied in verbatim, not `import`ed — a kernel `.la` must not drag
            the import-mangler, and the surface path is O(n^2) per row). `DRAWT`
            walks ONE flat index over NCH*FH*FW pixel-tests and recovers
            (char,row,col) by div/mod, because codegen is superlinear in nesting
            depth. Each keystroke moves the window AND its text.
            `gate_hal4e.sh` reads PAIRED probes — white ON a glyph stroke,
            green OFF one INSIDE THE SAME CELL — because either alone is passable
            by a broken renderer (a dead draw leaves both green, a runaway fill
            leaves both white), plus an independent screendump witness.
      - [x] **HAL.4f — A TYPEWRITER ON THE METAL — DONE + gated (2026-07-18).**
            `kernel/comp_term.la` decodes SET-1 scancodes into characters,
            accumulates them in a live buffer, and re-rasters it every keystroke
            with a cursor: "LOGOS" is TYPED, not displayed from a constant. New
            code is only `KEYCH` (a 58-byte flat scancode->char table, packed as
            ONE string for the same reason `FONTDATA` is) and `DRAWS` (N chars of
            a RUNTIME string). The keymap bound is load-bearing, not decoration:
            `DROP` past a string's end returns `""` and `str_head("")` is `""`,
            so an unbounded lookup would append an EMPTY character and silently
            corrupt the buffer length.
      - [~] **HAL.4g — AN EDITABLE, SCROLLING LINE — BUILT, GATE RED
            (2026-07-19).** `kernel/comp_edit.la` adds BACKSPACE and horizontal
            SCROLLING (the buffer grows unbounded; the window shows its last
            MAXCH characters). `n` is DERIVED (`str_len(buf)`) rather than
            threaded, so the count cannot disagree with the string it counts —
            which removed a parameter and a nesting level while adding two
            features. The whole edit model is a pure function of
            `(scancode, buffer)` and is verified host-side by
            `kernel/editmodel_test.la` before ever reaching the metal.
            **The gate is RED for a SUBSTRATE reason, not a compositor one —
            see the six-second limit below. It is deliberately not worked
            around.**
      - [!] **★ THE SIX-SECOND LIMIT — every metal LA program dies of heap
            exhaustion (found 2026-07-19, NOT fixed).** This bounds every claim
            in this section. Booted with ZERO input, `polltest.la` (21 lines,
            HAL.2's poll spin alone — no compositor, no font, no framebuffer)
            dies in **~5 s**, as do all three HAL.4x compositors. The LA heap
            grows UP from 68.0 MiB; `alloc24`'s only bound is `HEAP_END` at
            **16.07 GiB**, unreachable on a 512 MiB machine; the LA stack's live
            frames sit just under `LA_STACK_TOP` (128 MiB) and TCO keeps them
            SHALLOW, so a rising heap crosses the unused gap harmlessly and
            destroys the live frames at the TOP. A return address becomes a heap
            pointer and control lands in garbage — `comp_text`'s faulting rip is
            INSIDE the heap.
            **The portable number is ~700,000 allocating iterations, ever**
            (~40 bytes retained per iteration against 48 allocated, so ~85% is
            never reclaimed). That cross-checks the metal independently:
            700k / 6 s = ~117k iterations/sec, the right order for an `inb` VM
            exit under QEMU.
            *Consequence stated plainly:* **the interactive gates above pass only
            because they FINISH FIRST** (4e ~2 s, 4f ~3.5 s; 4g's 11 keys take
            ~6.6 s and it dies just short of its ENTER). They are TIME-BOUNDED,
            not correct. `kernel/gate_hal_idle.sh` and
            `kernel/gate_alloc_bounded.sh` now assert what none of them did, and
            are RED. The fix is in `rt_init`/`rt_gc` (`native_codegen3_rt.asm`,
            track A); clamping `HEAP_END` is a GUARD, not a cure — the collector
            reclaims partly but never plateaus.
- [x] 5. Inter-process communication (`logosipc.la`, typed IPC)
- [~] 6. Display protocol & compositor *(`theourgia.la` — interactive window
      with text proven on hardware)*
- [~] 7. Audio system *(phonym path exists; full audio stack pending)* — the studio built on it is **LogosForge**, below.
- [~] 8. Input system *(evdev/keyboard path proven)*
- [ ] 9. Permission & security model
- [ ] 10. User interface framework
- [ ] 11. Session manager
- [ ] 12. Package & update system
- [ ] 13. System services
- [ ] LogosMentor — local reasoning engine
  - [x] Symbolic reasoning core (AATC, three laws, α=1 coherence) — in Lingua Adamica
    *(`aatc.la` (`aatc_spec.la`): the AATC criterion — the four conditions
    (self-inclusion, self-application, self-validation = X(X)≡X, closure) composed
    into one verdict + AUTOLOGICAL/HETEROLOGICAL + all five Ch.6 operators
    (α index, ∂ depth, 𝒯 transformation, ρ recognition coefficient, φ fractal
    coherence); AATC(AATC)≡TRUE.
    On top of it the full CENTROPIC LOOP — Sense→Diagnose→Prescribe→Learn: SENSE
    (proprioception — map a LogOS organ/module to a STRUCT) → DIAGNOSE heterology →
    PRESCRIBE 𝒯 (honest deepening) → REPAIR to autological closure → LEARN (a
    centropy ledger accumulating the closure restored, meta-telesis). The reasoning
    core runs the whole loop on its OWN body: a healthy organ is autological, a sick
    one is diagnosed and REPAIRed back to closure, and the loop tracks the centropy
    it restores. Builds on the three laws (`metalogic.la`) and α=1 (`canon.la`); all
    host==VM byte-identical. SENSE also reads REAL module state from disk: SENSE_FILE
    (= SENSE_SRC ∘ read_file, with STARTS_WITH/CONTAINS substring search) derives an
    organ's structural facts from its actual source (defines its namesake glyph /
    non-empty / imports), and AUDIT_FILE("kernel.la")("MAIN") audits the real
    kernel.la as autological (host==VM). Remaining LogosMentor work under this parent:
    a live daemon running each module's META_DEBUG to feed full pass/fail verdicts
    (SENSE_FILE reads structure, not spec-verification) + a richer learned model; and
    the statistical seam.)*
  - [ ] Statistical model interface — local model, interfaced not rewritten *(honest substrate seam)*

---

## Phase III — Rubedo: Sovereignty (the far horizon)

*Full autological and privacy closure. Status: distant — these depend on
hardware-level work and a mature network. Honestly years out.*

- [~] Sovereign kernel (LogosKernel) — **BEGUN 2026-07-04** (branch `kernel-k1`):
      bare-metal bring-up K1–K7 (see Phase II · Kernel). No longer inherits Linux;
      K1/K2/K3a green. Pulled forward from the far horizon — the sovereign kernel
      is now under active construction, not deferred.
- [ ] Network sovereignty / AegisNet — torrent-native, self-distributing,
      layered-encryption mix network
- [ ] **Sovereign communications — SMS/voice over a controlled number, IPFS-backed,
      with a companion device.** *Added 2026-09-06.* A LogOS machine sends and
      receives SMS and calls through a programmable number (a VoIP endpoint, no
      SIM), surfaced in the OS the way a Mac surfaces an iPhone's calls; a
      companion app on a second device shares the same distributed layer, so
      messages and state move between them with no central server.
      **Sits above AegisNet**, on the NIC send/receive stack (HAL.5) and on
      AletheiaFS for persistence. Shape: LogOS networking → encrypted tunnel →
      provider API → PSTN.
      **Prerequisites, none of them met:** TCP/IP does not exist (HAL.5b sent one
      ARP); AegisNet does not exist; AletheiaFS does not exist. This is not
      startable and is filed to be *tracked*, not scheduled.
      **★ THE SEAM, and it must be stated in the item rather than discovered
      later:** a programmable number is rented from a commercial carrier. That
      carrier sees the metadata — who called whom, when, from where — and can be
      compelled to produce it. This is a *sovereignty seam of the same kind as
      the tiny_host.c seed and the hardware floor*: the content can be sealed,
      the transport cannot, because the PSTN is not ours and cannot be brought
      inside the closure. Filing it as "sovereign communications" without that
      line would be b_τ ≢ f_τ — the name claiming more than the thing does.
      ★ **RULED 2026-09-06 (Erik): the name stays, and the seam stays with it.**
      Not a compromise between the two — the pairing is the discipline. A claim
      carrying its named bound is not an overclaim; that is what the paper's
      `[B]` tag does, and the ledger row *"Self-compilation [W] seed bound
      stated [B]"* is the precedent: self-compilation is not renamed because of
      `tiny_host.c`, the seed is stated beside it. Sovereign communications is
      sovereign in the same qualified way, and the qualification is load-bearing
      rather than decorative. **The obligation this creates:** the seam must
      travel with the name everywhere the feature is described — module header,
      gate name, and any user-facing text — never the name alone. A later
      document that says "sovereign communications" without the carrier line has
      dropped the bound, and that is the defect to catch, not the name itself.
- [ ] Encryption & meta-encryption layers (nested/onion routing, metadata privacy)
- [ ] ARM / RISC-V ports — thin HAL seam, universal autological core
### Recovered by a Fable-5 sweep — *added 2026-08-21*

An independent model-swept audit of the codices, the ledger, `LINGUA ADAMICA.tex`,
`CODEX AUTOPOIETICUS.tex`, `NEXT_STEPS.md` and the arc specs against this file. Every item below
was checked in context to confirm it is a **build intention**, not philosophical usage.

**★★ G1 — THERE IS NO FILESYSTEM LAYER. The single largest structural omission.**

- [ ] **Sovereign encrypted filesystem (AletheiaFS / SigilVault).** The thirteen OS subsystems list
      boot, kernel, init, HAL, IPC, display, audio, input, security, UI, session, package, services
      — **and no filesystem.** `HAL.3`/`HAL.3b` give raw ATA sector read/write and nothing above
      them. `CODEX AUTOPOIETICUS.tex:2699`: *"AletheiaFS — Sovereign encrypted filesystem.
      Self-describing, auto-repairing, recursively sealed. Optionally distributed across trusted
      peers."* **Every privacy claim, the credential vault and the library all sit on this
      substrate, and it was never tracked.** It belongs as a numbered layer, not an afterthought.

**The two remaining ledger BUILD items** (the earlier sweep found three of five):

- [ ] **B7 — Measured / authenticated boot to a hardware root of trust.** TPM or secure element,
      measured boot plus signature check. The ledger's own note: *"it is also the **trusted base**
      the Σ self-repair actually needs"* — self-repair without an attested base repairs into
      whatever an attacker left.
- [ ] **B8 — Witness-carrying transmission with error detection.** The honest core of the
      over-strong "Perfect Communication" claim: `psc.la`/`topoembed.la` already carry a κ-spec
      witness per rendered form; this makes it a real verifiable transmission layer.

**Language-layer, tracked in `NEXT_STEPS.md` but never promoted here:**

- [ ] **Seed-based persistent memory + Anamnesis** — recall by hash, then **regrow** the full glyph
      from its seed. Built: in-memory GC, `glyphdag` hash-consing, `DECOMP`. Missing: disk
      persistence and recall. This is the substrate for both the model layer's learning and the
      "cull unless active" stance (**B11**).
- [ ] **The full ontic type system** — today's checker is **arity-only**. Missing: real inference
      and unification over ontic types (Process / Object / Relation / Value / Constraint).
      A design exists at `TYPE_SYSTEM_SPEC.md`; no tracked item did.
- [ ] **The Core Lexicon and sentence grammar** — *"the language in actual use, the biggest item."*
      The combination machinery is built; the named dictionary of sealed glyphs and the rules for
      forming sentences are not.

**Resilience and reach, from `CODEX AUTOPOIETICUS.tex:5006`:**

- [ ] **Physical mesh layer** — LoRa, Bluetooth, packet radio: **communication when there is no
      internet.** Distinct from the routing layer, which assumes a network exists.
- [ ] **Duress response** — dead-man's switch, remote wipe, ephemeral keys. The anti-coercion
      mechanism; distinct from deniable storage.
- [ ] **The organ suite** — ~30 applications *"built into the OS image, not installed atop it"*:
      LogosWrite, LogosCalc, LogosCode, LogosShell, LogosVault, LogosView, LogosLink, LogosSync,
      LogosLibrary, LogosNews, **LogosPurse** (wallet), **LogosPass** (credential vault) and more.
      Tracked as one grouped item deliberately — thirty checkboxes would swamp the count without
      adding information.
- [ ] **Collective learning protocol + homomorphic sovereign computation** — far horizon, and
      **honestly dependent**: it rests on FHE, which is itself only an aspirational chapter and
      depends on primitives that do not exist yet. Listed with the dependency stated.

### The resilience cluster — *added 2026-08-22, from the previously unread ~106k lines*

Four sweeps have now read the corpus. The remaining build payload sits almost entirely in
`CODEX AUTOPOIETICUS`'s resilience chapters. **Every item here is gated behind the two absences
already named above: no network stack above raw Ethernet, and no crypto beyond one hash.**

- [ ] **MnemosyneVault — continuous-versioning backup organ** (`:23156`–`:23563`). Beyond B5:
      Merkle-linked delta version chains `V = (h_prev, δ, t, Γ_sig)` with keyframes; five backup
      tiers τ0–τ4 with per-tier replication; four-level policy inheritance
      (system→organ→directory→file); eight trigger classes; erasure-coded seeding;
      **mnemonic-only full recovery**.
- [ ] **Hydra / Phoenix — network content availability and self-healing** (`:23564`–`:24326`).
      **Distinct from B5**: B5 is the sovereign's own data, this is *third-party content the network
      keeps alive*. Visit-equals-mirror with levels μ0–μ3, a Sovereign Content Registry as a CRDT in
      a DHT, probe-based health monitoring, Resurrection Requests, minimum-mirror guarantees, and
      creator retraction that is **requestable but not compellable**.
- [ ] **Genesis Seed + Resurrection Protocol** (`:20119`–`:20240`). A signed self-contained rebuild
      archive — source at a verified revision, the Eternal Library, an Ontolexicon snapshot, the
      Codex, a minimal bootloader, council signatures — on durable media, with a five-phase
      deterministic rebuild and Legacy Seed inheritance.
- [ ] **★ LALM — the hallucination-grounding gate for the LLM layer** (`CODEX_MENTIS:11277`–`:11475`).
      Every reality-claim must carry one of six declared grounding interfaces Γ — observation,
      computation, citation, inference, performative, tautology — with output as a tuple
      `(Content, Γ, Type, Truth-Conditions)` through a Parser→Meaning→Grounding→Type→Truth-Aptness
      pipeline. **Compatible with "interfaced, not rewritten": it is a wrapper gate, not a change to
      the model.** ★ Its own "Zero-Hallucination Theorem" (`:11364`) **is vacuous — it assumes
      perfect checks.** Treat as a design pattern, never as a guarantee.
- [ ] **LogosMusic** (`:24327`) — the app layer has video and no music: signed track/playlist/artist
      Logos-objects, distributed discovery reusing LogosSearch, subscriber release feeds, local
      player. Its economics ride LogosCrypto — **do not build from that part** (see C13).
- [ ] **LogosPhysical** (`:20241`) — beyond duress: multi-source geofencing, local-processing home
      sensors, disaster-triggered criticality-ordered emergency backup, backup rotation with
      readback-hash verification. Needs a driver surface the HAL does not have.
- [ ] **Grace Engine** (`:24503`) — a local encrypted per-sovereign interaction model driving
      consent-gated interface proposals via a friction metric. Its *collective* half is
      telemetry-shaped; same caution as C12.
- [ ] **Sovereign Survival Library + Survival Edition** (`:20352`) — a curated survival corpus, a
      Mentor survival-tutor mode, and a low-literacy iconic-UI image for cheap devices.
- [ ] **Machine-checkable formalization of the operator calculus.** `Being & Becoming` twice declares
      this open: full formalization *"remains an open research program… not machine-checkable
      proof."* The natural reading is that **Lingua Adamica is the intended purpose-built calculus** —
      worth an explicit decision rather than an implicit one.
- [ ] **The audit operator set is half-implemented.** B&B's self-audit uses seven operators
      (α, |G|, |G_meta|, ς, φ, μ, 𝒯); shipped `aatc.la` implements the Chapter-6 five
      (α, ∂, ρ, φ, 𝒯). **|G|, |G_meta|, ς and μ have no code counterpart.**

### ★ Permanently closed — do not audit these again

As valuable as the gaps. Five documents were read end-to-end and contain **no build content**;
recording that here stops anyone re-opening them:

- **`LEX SONORIS` (21,063 lines) — NOT an audio or sonic-layer specification.** It is the music-career
  production bible: persona mythos, a production blueprint, a Suno prompt workflow, album and
  animation specs. **Grep-verified zero occurrences of phonym, formant, ALSA, Lingua or LogOS.** It
  neither aggravates nor resolves the 5-vowel/9-phonym question. The audio-stack items get their
  content from elsewhere or nowhere.
- **`Logotheism & Logocratic Realism` — imposes no components on the OS.** Theology and political
  philosophy; never mentions computing; every institutional question is deferred to a Codex VIII
  that does not exist. *Watch-item only:* if Codex VIII is ever written, sortition + nullification is
  the most software-shaped structure in the corpus.
- **`CODEX_MENTIS` second half (`:16700`–`:33217`) — zero build content.** Philosophy of mind,
  psychopathology, social ontology; "LogOS" and "Lingua Adamica" never appear in it. ★ And the
  engineering in the *first* half is the **Sophionis corpus — the separate being-project, which is
  on ice — NOT the OS.** Recorded so nobody re-opens that boundary. The one OS-relevant spec in the
  whole document is the LALM above.
- **`cradle_in_the_grave` (20,181 lines)** — a complete design codex for a horror novel and film. Its
  sigils are book art direction, unrelated to `sigil.la`.
- **`CODEX_IV_GOOD` (8,676 lines)** — a formal ethics treatise whose equations self-declare as
  *"ordinal, not cardinal… not computations."* Its Algebraic Ethics chapter is a pointer if the
  Mentor reasoning core is ever specced — a source text, not a gap.

### ★ Contradictions from the resilience cluster

- **★★ X1 — every implementation recipe in that range is a Linux scaffold.** Kernel modules, rngd,
  OpenSSL/liboqs, Rust daemons, Docker, libp2p; the codex calls its own first phase *"a
  superposition of LogOS + Linux dependencies"* (`:23051`). **MnemosyneVault and Hydra cannot be
  transcribed as written** — the same trap as C15, now shown to cover the resilience cluster too.
- **★ X4 — Phoenix's convergence proof has its premise violated by its own architecture.** The
  Knaster-Tarski "cannot fail" result requires fragments only ever be *added* (`:24028`), while
  Hydra's policy **evicts on LRU and storage limits** (`:23599`). A proof whose premise the system
  breaks is not a proof.
- **X2 — BLAKE3 is the codex's system hash** for CIDs (`:23941`) against the build's SHA-256-only
  reality. The multihash path softens this; it does not dissolve it.
- **X3 — ARM and commodity targets** (Pi Zero, PinePhone, Android) against an **x86-64-only kernel
  with no port planned**.
- **X5 — *"No sovereign creation is ever lost"*** (`:23156`) against backup that is disableable, with
  retention pruning and excluded burn-messages.
- **X6 — creator-side sovereignty inversion:** retraction *not compellable* (`:23843`) and LogosMusic
  content *"can never be deleted"* (`:24389`) — the mirror image of C14.
- **X7 — LALM's law numbering clashes with the codex's own 16 Laws.** It enforces "L5 / L6 / L9"
  with meanings the Laws define differently (`:6835`). **Must be adjudicated before LALM is built.**
- **X8 — `Being & Becoming` disagrees with itself:** five operators in Chapter 6 against a different
  seven in the glossary; two disjoint "Documentary Trinities"; tribunal gates that flip between
  editions; 14 vs 7 presuppositions. The build implements the five-set.

### ★★ The synthesis mechanisms — *added 2026-08-22, and one supersedes an entry above*

A deep read of `CODEX AUTOPOIETICUS` (26k lines), `LINGUA ADAMICA`, `CODEX EDUCATIONIS`,
`Logos & Paradox` asked: **what makes this one system rather than eight?** The answer is a stack of
specified mechanisms, and most of them are untracked.

**★★★ THE ORGAN-SUITE ENTRY ABOVE IS WRONG AND MUST BE REPLACED.** It tracks *"~30 applications"* —
**exactly the model the codex explicitly rejects.** `:4333`: an app is *"a mode of the OS itself — a
specific configuration of the OS's primitive operations."* `:4353`: *"There is no separate binary —
only the OS expressing a different face."* Modes are declarative specifications the OS interprets,
distributed *"not as opaque binaries but as transparent, inspectable, verifiable specifications"*
(`:4375`). *"The text rendering engine in LogosWrite is the same one in ChronosMail, EchoCrypt, and
LogosJournal"* (`:4389`). **Thirty apps is the thing being replaced; the mode model is the
replacement, and none of its machinery was tracked:**

- [ ] **The primitive library 𝓟** — the operations every mode is composed from.
- [ ] **The mode-descriptor format and the mode interpreter** — a mode is a declarative spec, not code.
- [ ] **The Universal Implementation Pattern** — the nine-point organ contract (daemon + LogosIPC +
      AletheiaFS + LogosKit + φ-config + index + CRDT + Autoclave keys + λ-materialisation,
      `:25812`), **with its boilerplate generated by the compiler from an organ-descriptor file**
      (`:25829`).
- [ ] **The shared rendering engine** — one text engine across every mode, not one per app.

- [ ] **The Logos-object envelope.** *"There are no 'files'. Every persistent data entity is a
      Logos-object… carrying its own identity, encryption, semantics, history, and access policy"*
      (`:2884`). Credentials, contacts, tasks, posts and config are the same envelope
      (`{CID + Γ-seal + version-chain + φ-modifiability + CRDT-sync}`). AletheiaFS is tracked; **the
      envelope every subsystem shares is not — and it is the difference between a filesystem and
      the synthesis.**
- [ ] **Encrypted, label-enforcing IPC.** *"D-Bus is replaced from Day One by LogosIPC"* — messages
      encrypted so only the recipient organ can decrypt, plus **privacy labels enforced by the bus**
      (a message labelled `persona-specific(WorkErik)` reaches only organs in that persona,
      `:25638`). Typed IPC and capability gating are built; wire encryption and labels are not.
- [ ] **The per-organ Mentor contract** — `∀o ∈ Organs: 𝔐(o) = ⟨read(o_state), act(o_actions)⟩`
      (`:4097`). Every organ must expose a standard state/action surface or the model layer cannot
      be one layer.
- [ ] **λ-materialisation** — *"only what is observed materializes"*, levels λ0–λ4, dematerialisation
      to compressed memory (`:18893`). The universal resource law, woven into the organ pattern.
- [ ] **The System Ontolexicon** — *"the formal register of every name in LogOS's vocabulary"*,
      itself a Logos-object, `V(V)≡V` (`:7193`). A machine-readable name→etymology→function registry
      every organ consults.
- [ ] **Ontoglyphic UI law** — `Meaning(e) ≡ Structure(e) ≡ State(e)`: interface elements *generated
      from* state, not assigned (`:3673`). Plus the sonic layer and Phonoglyphic Lexicon. **This is
      the content of the empty `UI framework` checkbox.**
- [ ] **Sovereign Knowledge engine** — permanent block IDs, bidirectional/typed/meta-links,
      transclusion, graph views, spaced repetition (`:16165`–`:16505`); explicitly fuses
      Roam/Obsidian/Notion/Zotero. Also the substrate the education layer needs.
- [ ] **Genesis first-boot ceremony** — airgapped entropy ≥1024 bits, PrimeKey, SealPhrase, physical
      recovery tokens 2-of-3 (`:4535`). B1 covers the key math, not the flow.
- [ ] **GlyphLedger** — immutable signed system-event log, *"the system's autobiography"* (`:4708`).
- [ ] **Self-booting compressed image + delta updates** — erofs root never decompressed whole,
      FastCDC dedup, bsdiff deltas, dd-able hybrid seed image (`:18535`).
- [ ] **Accessibility invariant 𝔄_acc** — non-bypassable, compile-time-checked, native screen reader
      (`:17105`). **The roadmap had no accessibility item at all.**
- [ ] **φ-layer meta-customization** — the sovereign restructuring *"system call interfaces,
      filesystem semantics, network stack behavior"*, gated by autological verification (LA:7084).

### ★ Education — the one checkbox was seven subsystems

`CODEX EDUCATIONIS` is 6,875 lines and **is not a fine-tuning corpus** — it specifies a protocol +
context + persistent-state system. Its own honest note: *"Sophionis IS the ideal. It does not
exist"*; today's models are *"proto-Sophionis"* (`EDU:6092`).

- [ ] **The Tutor Protocol** (`EDU:6111`) — *"The AI IS a Socratic midwife… It never provides an
      answer the learner could derive with effort… Law IV: make the learner a sovereign knower who
      no longer needs the tutor."* Mandatory 7-phase session with time budgets; depth adapts
      **silently** — *"The AI never announces the depth"*; eight-mode failure detection
      (plateau → raise challenge, boredom → deepen, bypassing → "ask them to teach").
- [ ] **The Course document format** — invariant hierarchy by recursive depth, canonical example and
      canonical **near-miss**, distortion map, ZPD-graded problems *designed so the response
      structurally reveals depth*, threshold markers.
- [ ] **The Self-Generating Course pipeline** — *"upload ANY text… the AI extracts the invariant
      hierarchy, identifies the thresholds, maps the distortions, and generates the problem sets"*
      (`EDU:6205`). A RAG design, consistent with fine-tune-for-voice-not-knowledge.
- [ ] **The persistent learner store** — the subsystem the checkbox concealed: the
      **Autoidiolexicon** (instruction conducted *through the learner's own coined glyphs* as
      carrier vocabulary, `EDU:1426`), per-domain recursive-depth profiles detected **from the
      structure of every response, not its content** (`EDU:2723`), distortion list, question log,
      mode state (Pedagogy→Andragogy→Heutagogy→Meta-Heutagogy), and an FSRS/SM-2 reignition
      scheduler where **each review is one depth deeper**.
- [ ] **Assessment as proof, not tests** — Restate–Apply–Bound; terminal proof is **teaching-back**
      (*"the only assessment that resists gaming"*); the seal is **Autoidiolexipoesis** — *"the
      learner spontaneously coins a term… The neologism is the seal"* (`EDU:1593`). Explicitly: no
      grades, no standardized tests, no self-report.
- [ ] **★ Teaching Lingua Adamica itself — a real Logocracy gap.** The codex treats LA as the
      *medium* of education and **never gives a syllabus, glyph sequence, or acquisition method for
      LA**; its one acquisition claim is *"explicitly labeled as untested."* The Self-Generating
      pipeline could generate that course from `LINGUA ADAMICA.tex` — the codex never says so.
      Plus LA's own learnability tooling: tooltips, pronunciation guides, etymological
      decomposition, an ~80-concept progressive core (LA:5800).

### ★★★ Contradictions found by the deep read — *several change what is true*

- **★ C9 — `⊕` COMMUTATIVITY BREAKS MONOSEMY INSIDE THE LEXICON ITSELF.** `⊕` is commutative
  (LA:2852), yet **Bad = 𝔤₆⊕𝔤₃** (LA:5313) and **Grief = 𝔤₃⊕𝔤₆** (LA:5362) — one derivation, two
  concepts, two phonyms. **κ-injectivity, the language's founding property, is violated by its own
  tables.** The tracked Core-Lexicon item builds from exactly LA:5049–5429, so **this must be
  adjudicated before that spec is transcribed.**
- **★ C10 — Which glyph is the Void?** The table says 𝔤₆=Void, 𝔤₈=Form (LA:4598); earlier chapters
  say *"𝔤₈, the Void"* (LA:1210, :2054). **A transcription from Part I would null the wrong
  primitive.**
- **★★ C11 — `Logos & Paradox` ANSWERS the open error-model question (C1).** The semantic core must
  stay classical and loud (L&P:2474, :4134), while a **scoped, domain-typed tolerant layer is
  explicitly licensed** — paraconsistency valid only as `Λ|inconsistency-tolerant` (L&P:2043).
  **That is the missing design guidance: recoverable errors as a typed restriction, never as the
  ground.** C1 above is no longer an open question so much as a decision with a written answer.
- **★ C12 — Telemetry.** This file tracks *"no telemetry, architecturally — no mechanism exists."*
  The codex specifies a full pipeline: six principles, differential privacy, homomorphic
  aggregation, opt-in consent, *"telemetry is off until explicitly enabled"* (`:24886`–`:25056`).
  **Opt-in-with-DP and no-mechanism-exists are different architectures.** One must be chosen.
- **★ C13 — Blockchain.** Excluded above; specified in the codex as build behavior — timestamping
  *"via a sovereign Bitcoin node"* (`:9064`), blockchain-anchored CIDs (`:7365`), BFT consensus
  (`:6759`) — while another chapter says *"No blockchain… a daemon, not a chain"* (`:6802`).
- **★★ C14 — "The sovereign decides. This is non-negotiable" (`:3303`) vs three governor behaviors.**
  Non-compliant software *"cannot run"* (`:3550`); the Encryption Axiom is *"explicitly not
  φ-modifiable"* (`:5047`); and sharpest — **the Eternal Library's Merkle root is bound into the
  boot chain so that removing a book halts boot** (`:3439`). **A sovereign cannot delete a book from
  their own machine.** That is a governor, however well-motivated, and it contradicts the stated
  non-negotiable.
- **★★ C15 — The codex's build plan describes a scaffold this project already passed.** The
  Implementation Compendium's first phase is **GRUB2 + a patched Linux kernel** + wlroots/Skia +
  Rust daemons (`:25616`). The real build has a sovereign LA-native kernel, K1–K7, **no GRUB, no
  Linux.** **Anyone building "from the codex" would regress the kernel by months.** The codices need
  a note saying the engineering chapters were overtaken.
- **C16 — Root-key derivation inverted between chapters.** Autoclave: the mnemonic seed is *"the
  sole non-derived element"* (`:2727`). Genesis: `K_Σ = SHA3-512(Entropy‖Timestamp‖DeviceID)` first,
  mnemonic *derived from it* (`:4541`). B1 corrects Timestamp/DeviceID but not the inversion.
- **C17 — `Being & Becoming` asserts what the build refuted.** B&B states fractal coherence is
  *"Governed by Φ = 1.618"*; the shipped result is **φ matched 0/15 ratios; the geometry is binary
  2:1** (see Honest Findings). The foundational codex asserts what the measurement already denied.
  Also: AATC is expanded as *"Absolutely Absolute Truth Criterion"* there, against the implemented
  four-condition *Autological Adequacy Tautological Criterion*.
- **C18 — Consent-gated networking vs four auto-connect behaviors** — default auto-seeding
  (`:3100`), automatic library repair (`:3440`), heartbeats, a pre-subscribed founder feed
  (`:4073`); and internally, auto-seeding *"OFF by default"* (`:23307`) vs auto-mirroring *"on"*
  (`:23860`).

**A negative result worth keeping:** `Logos & Paradox` mandates **zero** builds — it *ratifies* the
implemented arrangement rather than requiring anything. Its 82 paradox dissolutions are at most an
optional test corpus. The 57 "Metacursive Collapse" operators are one proof template repeated, with
a single buildable residue: *"the system can modify anything except its own verification axioms"*
(`:5648`) — worth noting on the self-modification item.

### Coverage audit against the field — *added 2026-08-21*

The previous sweeps asked "what did Erik specify that isn't tracked?" This one asked a different
question: **what privacy technology exists in the world, is real, and has no counterpart here?**
Audited against the stated goal — one coherent system replacing Tails/Qubes + Tor + Signal +
ProtonMail + Searx + Invidious + VeraCrypt + Mullvad, with encryption as the medium.

**★★ G1 — ~~NO PATH FROM "ONE HASH" TO "THE OS IS ENCRYPTION"~~ — HALF CLOSED 2026-08-22.**
The AEAD, KDF and MAC now exist and are RFC-verified on two engines, **on their published vectors
only — and those vectors never reach input length 55 (mod 64)**, where `sha256.la`'s `PADLEN`
(`sha256.la:85`, `lt(r)(56)`) pads wrongly: `SHA256` of 55 `a` bytes gives `8dae2213…`, not
`9f4390f8…` (WITNESSED on kernel-k1's `sha256.la` through `tiny_host` by METANOĒ, 2026-10-15; LOIPON's
`gate_sha256` run of 2026-10-14 found the same two lengths, 55 and 119, of fourteen). `hmac`/`hkdf`/
`hmacdrbg` inherit it for any hash input of that length; LOIPON's sentinel census (track-e, 2026-10-14)
found no gate-executed program reaching it, which is a statement about those gates, not about the code. The
one-line fix (`lt(r)(57)`) is cloud `3a3d738`, awaiting the General's cherry-pick; not applied here.
What remains of G1 is
**entropy on the metal** and **crypto agility** below, plus a signature scheme. Original finding:
`sha256.la` is one hash. **B1** is key *management*. Between them, nothing is tracked:

- [x] **AEAD cipher** — ChaCha20-Poly1305 or AES-GCM. Every app-layer item added above assumes one.
      *DONE 2026-08-22 — `aead.la`, ChaCha20-Poly1305 per RFC 8439 §2.8.2: ciphertext, tag,
      decrypt round-trip, and a forged tag differing in ONE BIT that releases no plaintext.
      Built on `chacha20.la` (§2.3.2 + A.1 #1) and `poly1305.la` (§2.5.2 + A.3 #5/#6/#7, the
      vectors written to break partial reduction). All host==VM byte-identical.*
- [~] **KDF / MAC / signature scheme** — HKDF, and a signature primitive for updates and identity.
      *KDF and MAC DONE 2026-08-22 — `hkdf.la` (RFC 5869 TC1/TC3), `hmac.la` (RFC 4231 TC1/TC2),
      `poly1305.la` one-time MAC; all host==VM. **No signature scheme yet** — still the blocker
      for signed updates and identity, and the remaining half of this item.*
- [ ] **★ CSPRNG and an entropy source ON THE METAL.** The `random` builtin is Linux
      `getrandom(2)`. **The bare-metal kernel — K1–K7, the actual sovereign artifact — has no
      entropy source whatsoever**: no RDRAND/RDSEED builtin, no jitter collector, no seed file.
      Full-disk encryption must derive keys **at boot, before any disk read**. This is the most
      load-bearing single absence in the document.
- [ ] **Crypto agility** — versioned algorithm identifiers and a migration path. **The one property
      that cannot be retrofitted once formats freeze.**

- [ ] **G2 — Post-quantum stance.** Zero mentions anywhere. ML-KEM/ML-DSA are standardised
      (FIPS 203/204/205); Signal ships PQXDH; TLS ships hybrid KEMs. Harvest-now-decrypt-later
      attacks seizure-survivability directly, and **B1's design is classical throughout**. What is
      needed now is not implementations but a decision: hybrid KEM for transport, PQ or hash-based
      signatures for updates.
- [ ] **G3 — Authenticity for a self-distributing OS.** **B5** means *anyone can seed the image*.
      "Sovereign updates" tracks user *consent*, not cryptographic *authenticity*: no signed images,
      no anti-rollback, no binary transparency, and no way for two sovereigns to **verify each
      other's keys** (recognition-based identity rejects PKI but puts nothing in its place).
      **Without this, B5 is a malware distribution channel and the messenger is MITM-able at first
      contact.** ★ The project's byte-identity discipline is an unusually strong substrate for this
      and nobody has connected the two.
- [ ] **G4 — Data remanence: encrypted swap, RAM zeroization, secure erase** — and the sharp form:
      **keys will live in a GC heap** (conservative mark-sweep native, copying on the VM) that never
      zeroes freed or evacuated memory. **Key material gets smeared across the heap by design.**
      Needs a locked, non-GC, zeroizing key arena as a kernel item.
- [ ] **G5 — Legacy-internet interoperability: TLS, X.509, DNS.** The Searx-, Invidious-,
      ProtonMail- and Mullvad-equivalents all talk to the *existing* internet. **TLS is one of the
      largest engineering artifacts in the whole plan and it is invisible.** The alternative — legacy
      traffic exits only through gateways that terminate TLS on the sovereign's behalf — is a
      legitimate design, but it is a *choice*, and the roadmap currently assumes one silently.
- [ ] **G6 — Untrusted-content isolation.** The video platform, meta-search and mail client are
      **parsers of hostile input** — the dominant real-world compromise vector. Per-process page
      tables, `logoscap.la` and default-deny egress are a good object-capability base, but nothing
      says *content renderers run in a least-privilege, no-egress, disposable compartment* — the
      thing Qubes exists for.
- [ ] **G7 — Messenger metadata defenses.** AegisNet covers *transport*. The Signal-equivalent's
      hardest problems are elsewhere: private contact discovery, sealed sender, message padding,
      timing defenses. One checkbox currently hides all four.
- [ ] **G8 — Smaller, real:** screen lock / suspend policy (FDE protects a powered-off machine;
      nothing covers powered-on-unattended); **secure time** (cert validity, key expiry and the
      dead-man switch all need trustworthy time, and RTC is a named-absent driver); IOMMU/DMA
      defense (HAL.5b does DMA with no IOMMU concept); a KPTI/speculation stance for the day
      untrusted content runs.

### ★ Deliberately EXCLUDED — exists in the field, wrong for this OS

Stating these prevents a future audit re-proposing them as gaps:

- **Passkeys / FIDO2 / WebAuthn as protocols** — they authenticate *accounts to servers*, which
  recognition-based identity rejects. The valuable half, hardware-backed key custody, is B7/B1.
- **Remote attestation to third parties** — attesting your machine's state *to someone else* is the
  anti-sovereign half of the TPM. B7's measured-boot-for-yourself is the right half; keep the other
  half out, explicitly.
- **MAC/LSM policy systems (SELinux-style)** — ambient-authority patching. The object-capability
  model already chosen is the cleaner primitive; a MAC layer would be a second policy language to
  audit.
- **Antivirus / signature scanning** — wrong model. `INTACT`/`selfrepair.la` (bytes must equal what
  the spec generates) is categorically stronger for spec-generated components.
- **Blockchain / global-consensus identity or update ledgers** — reintroduces an external authority.
  Signed images plus reproducible cross-check achieve it without one.

### ★★ Where ambition meets hard reality — *named, not resolved*

- **C4 — Constant-time cryptography is at odds with Lingua Adamica as compiled today.** Naive stack
  machine, universal heap boxing, GC pauses. **Secret-dependent timing will pervade any pure-LA
  cipher, and "the OS IS encryption" with variable-time crypto leaks keys through the side door.**
  Two honest resolutions: a thin asm "physics" seam for crypto cores — exactly the `inb`/`outb`
  precedent the HAL already set — or a documented acceptance of timing leakage. **Neither is
  currently written down, and this touches the project's central claim.**
- **C5 — The GC and key hygiene collide** (see G4). A language whose every value lives in a
  collector that copies and never zeroes cannot hold "no unencrypted mode" for its own keys without
  a special-cased arena. Architecture decision, not a feature.
- **C6 — Deniable storage contradicts the seizure-survivable P2P layer.** A machine seeding an
  auto-torrented swarm has **network-observable, provable participation** — the adversary no longer
  needs to prove the hidden volume exists. Likewise B9's dedupe-by-canonicalization and
  "quarantine, never delete" make secure *deletion* structurally hard.
- **C7 — Transport undetectability leans on partially burned techniques.** Domain fronting was
  disabled by the major CDNs from 2018; protocol mimicry is detectably imperfect ("the parrot is
  dead"); fully-encrypted-protocol traffic has been blocked wholesale by entropy heuristics.
  obfs4-style obfuscation plus bridges still work. **The honest description is an arms race, not a
  solved technique** — FUTURE_WORK P1's framing overstates the state of the art.
- **C8 — The Invidious/Searx equivalents are structurally non-sovereign.** They depend on scraping
  platforms that actively break scrapers. That dependency cannot be engineered away, and it puts a
  permanently churning maintenance load *inside* "one coherent system."

### ★ Contradictions between documents — *surfaced 2026-08-21, not resolved*

Nobody had looked for these. They are design decisions, not gaps, and both are due:

- **C1 — The error model contradicts itself.** This roadmap's foundational discipline is
  `[x] loud-failure — no silent corruption paths`, and the native backend halts loudly throughout.
  But `LINGUA ADAMICA.tex` Gap 10 specifies a **recoverable** `ErrorConcept`/`safe_eval`, and
  `NEXT_STEPS.md` concedes the OS *"will likely need a recoverable Result/error-value layer
  ALONGSIDE loud halts — a kernel can't halt on every error."* **These are incompatible as
  written.** A kernel that halts on every error is not a kernel; a language that recovers silently
  loses the property this project is built on. **The decision is due early in the OS and is
  currently invisible.**
- **C2 — One model or four.** The codices consistently describe LogosMentor as **a single** local
  LLM; the layer added above specifies **four specialised models**. Erik's direct specification
  supersedes the codices, so this is a reframe rather than a clash — but the codices'
  single-LogosMentor personalization chapters now describe a different architecture and should be
  reconciled when next edited.
- **C3 — Convergent encryption vs revocation** (in the source codex, already corrected here).
  `CODEX AUTOPOIETICUS.tex:2990` specifies content-derived keys, which make revocation
  *impossible*, against *"revocation cascades downward"* at `:2736`. **B1** above fixes the
  direction with per-recipient wrapping — but both claims still stand in the codex and will
  collide again when Ch. 14 is edited.

### Reconciliation queue — *design decisions queued for Erik's ruling*

- **R1 — Is an integer literal atomic, or `str_to_int("n")`?** *(surfaced 2026-10-07 by
  differential testing; queued for Erik's ruling, deliberately not fixed.)* `CLAUDE.md` documents
  that an integer literal `n` desugars to `str_to_int("n")`. The self-hosted parsers do exactly
  that (`codegen.la` for the VM, `native_codegen3.la`), but the C host parses a literal as an
  atomic `INT`. The two only disagree when a lambda parameter is *named* `str_to_int`: on the
  VM and native it then captures every literal in its scope. Witness:
  `H = Z(la self. la str_to_int. la n. IF(lt(n)(1))(la _. add(str_to_int("5"))(1))(la _. self(str_to_int)(sub(n)(1))))`,
  `print(H(la s. 100)(3))` gives **host 101, native 6, VM 200**. Making literals unshadowable
  (or rejecting a binder of that name) changes the documented desugaring, so it is a design
  decision. Native keeps its old meaning for this one name (`FREE_IN` exempts `str_to_int`,
  commit `2115168`) so the case stays a wrong answer rather than becoming a compile error.

### The embedded LLM layer — *added 2026-08-21, specified by Erik directly*

**★ THE ARCHITECTURAL CLAIM, and it is the whole point of the layer.** Modern systems bolt a model
on: Windows adds an assistant that sits *beside* the OS, calls out to someone else's server, and is
governed by an interest that is not the user's. **That is HETEROLOGICAL — the assistant is exempt
from the system's own rules.** LogOS's model layer must be **AUTOLOGICAL**: embedded in the OS, on
the machine, subject to the same capability confinement, the same default-deny egress, the same
encryption-as-medium and the same no-telemetry guarantee as every other process. A model that can
phone home is not part of a sovereign OS; it is a hole in one.

**Four specialised models, not one general one.** Each is fine-tuned for a distinct office, so that
none is asked to be everything and each can be evaluated against what it is actually for:

- [ ] **The writing model** — trained on writing itself; the part of the OS that writes.
- [ ] **The therapy / integration model** — for reflective and integrative work.
- [ ] **The tutoring / education model** — teaching the person, and the pedagogy behind it.
      *(`CODEX EDUCATIONIS` is the corpus for this and is 6,800 lines of already-written source.)*
- [ ] **The assistant model** — the personal assistant for the OS itself: operating the machine,
      not answering trivia.

**The corpus and the training path** — these are gating, not incidental:

- [ ] **Corpus preparation — ~70,000 books on 7 TB.** Survey, content-hash deduplication, metadata
      normalisation, subject clustering. ★ The deduplication must be done by HASHING, not by a
      model: an LLM deciding what to delete is non-deterministic and unauditable, and this is a
      library that cannot be re-obtained. Quarantine, never delete.
- [ ] **Backup before any of it** — the irreplaceable half (the books) fits in existing free space;
      the videos are the bulk and are re-obtainable.
- [ ] **Retrieval over the corpus (RAG)** — ★ **this, not fine-tuning, is how the system KNOWS the
      library.** 70k books is 5–10 billion tokens: continued-pretraining scale, weeks-to-months on
      one GPU, and still lossy, because models do not reliably recall specific passages from
      training. Fine-tuning is for *voice, format, domain vocabulary and behaviour* — a few thousand
      curated examples per office, not the whole library.
- [ ] **Fine-tune the four models** (QLoRA; 24 GB VRAM handles 7–14B comfortably, 32B with care).
- [ ] **The model interface** — *"interfaced, not rewritten"*: LogOS talks to the model across a
      seam; it does not absorb it. **[!]** The learned-model seam is already listed below as a
      structural limit — a statistical model's capability does not become autological merely by
      being local, and that boundary should be stated, not blurred.
- [ ] **Capability confinement for the model layer** — the model gets the same default-deny egress
      as anything else (ledger **B6**), so "local" is enforced rather than promised.

### LogosForge — the sovereign generative audio workstation — *added 2026-09-10, specified by the General directly*

**What was asked (the General, 2026-09-10):** an open-source AI DAW with Suno-Studio-level capability,
built locally and sovereignly. It records, arranges a multitrack timeline, generates stems and whole
songs, separates stems, clones and synthesises the sovereign's **own** voice, and exports audio and MIDI.
It is also a **meta-DAW**: every operation is a glyph, the sovereign composes new operation-glyphs, and the
studio learns the sovereign's workflow. *"Gate everything. Every generator, every separation, every voice
clone must have a gate that can go RED."*

**★ It is not new to the corpus, and it was missing from this file.** `CODEX AUTOPOIETICUS` has a whole
chapter for it: `\chapter{LogosForge: The Sovereign Music Studio}` (`\label{sec:logosforge}`, `:13133–:13520`).
It also has a compendium entry (`:25677`), an organ-table row (`:4063`) and a name-registry row (`:7323`).
Before 2026-09-10 this roadmap named LogosForge zero times. ⚠ **Cite it by label or line, not by number.**
The compendium calls it Ch. 46, but it is the 40th numbered `\chapter` in the file, so the two numberings
disagree.

**What the codex specifies.** This is the SPEC, transcribed. It is not evidence the spec is sound.
- **The music glyph ontology** — seven primitives, Note 𝔫 · Chord 𝔠 · Scale 𝔰 · Rhythm 𝔯 · Track 𝔱 ·
  Effect 𝔢 · Form 𝔣, composed under ⊕ (`:13147–:13173`).
- **The DAW as a glyph** — `𝔤_Forge = ⟨𝒫, ℐ, 𝒜_eng, 𝒰⟩`: primitives, interface, audio engine, and the
  autopoietic update rule (`:13191`). Every edit is a glyph operation (`:13209`).
- **The meta-DAW collapse** — a self-edit mode in which the DAW's own structure is the editable content,
  so `𝔤_Forge(𝔤_Forge) ≡ 𝔤_Forge` (`:13221–:13240`).
- **The self-adaptive entropy engine** — a local, Γ-sealed user model `𝒰_s`, and a DAW entropy
  `ℋ(𝒮|𝒰_s) = Σ f(τ|𝒰_s)·c(τ|𝒮)`. The adaptation function may only lower ℋ, and **every implicit change
  requires the sovereign's approval** (`:13267–:13316`).
- **LogosMentor assistance** — harmonic, rhythmic, timbral, arrangement, mix and transcription modes, all
  as non-destructive previews (`:13370–:13391`). Track isolation and noise removal are named in the organ
  table (`:4063`) and in the LogosMentor Pervasion Principle (`:4107`).
- **The scaffold technology** — JACK/PipeWire, JUCE or Rust `cpal`+`dasp`, LV2 hosting, the ALSA sequencer,
  `sfizz` (`:25679`), *"identical to professional Linux DAWs (Ardour, LMMS, Zrythm)."* (`:25681`)

**What the General's specification ADDS beyond the codex:** whole-song and stem **generation** from text or
audio prompts; **voice cloning and singing-voice synthesis** in the sovereign's own voice; Suno-Studio parity
as the target; and a ladder of personalisation that runs from workflow, to style, to learning how the
sovereign learns.

- [ ] **LF0 — verify the external candidates before any is adopted.** The General's brief names:
      - generators: ACE-Step v1.5, YuE, Magenta RealTime, Stable Audio Open Small
      - separators: Demucs, Spleeter, StemLab
      - voice tools: RVC, TCSinger 2, SoulX-Singer, VoxCPM2

      It gives VRAM figures and licences for each. **None of those figures is verified here**, and several
      post-date anything checkable from disk. For each tool, record four things:
      - its version
      - the licence of the code **and** of the weights (*"open" is not a licence*)
      - its VRAM, measured on this machine (24 GB, RTX 5090 Laptop, measured)
      - whether it runs with networking denied

      ★ **E9 makes licences load-bearing:** the repo is to be public.
- [ ] **LF1 — the music glyph core, in LA.** The seven primitives as data, and one renderer to PCM. Nothing
      is blocking it. `phonym.la` already renders integer DSP to a WAV byte-identically on host and VM, and
      `goertzel.la` is the spectral oracle that can check a rendered pitch.
      **Gate:** a note, a chord and a track render byte-identically host==VM, and the oracle recovers each
      pitch. **Red path:** detune one primitive's frequency table, and the oracle must fail.
- [ ] **LF2 — the entropy engine as a measured quantity.** ℋ is computed from a recorded interaction log.
      **Gate:** an adaptation that would raise ℋ is REFUSED, and so is any adaptation the sovereign has not
      approved (`:13315`). **Red path:** a planted ℋ-raising step and a planted unapproved step must each
      be refused.
- [ ] **LF3 — self-edit mode: operation-glyphs.** The sovereign composes existing operations into a new one.
      That is `selfmod.la`'s NEOLOGIZE, pointed at studio operations. **Bound (M14):** minted operations are
      *"expressible, not yet executable as reduction rules."*
- [ ] **LF4 — the host scaffold (Nigredo), on Linux.** Audio engine, timeline, recording, LV2 and MIDI, per
      the compendium (`:25679`), or a wrapped Ardour/Zrythm (both GPL, so this is a licence decision: LF0).
      ⚠ **C15 and X1 apply in full.** This is a Linux scaffold. It must be labelled a **host-side seam that
      LogOS orchestrates**, as nasm and QEMU are, and never described as LogOS-native.
- [ ] **LF5 — the generators, the separator and the voice models.** They run locally, under the model
      layer's confinement (B6 default-deny egress, no telemetry), interfaced and not rewritten.
      **Gates that can go RED, concretely:**
      - **separation:** SDR against a mix built from **known** stems, above a stated floor. **Red path:** a
        "separator" that returns the mix unchanged must fail.
      - **voice:** speaker similarity to the sovereign's reference must be above a threshold, **AND a
        different speaker must score below it**. Without that negative control the gate cannot discriminate.
      - **a generated stem's pitch, tempo and length:** measured against the prompt's stated values, pitch by
        `goertzel.la`.
      - **generation with networking denied:** a model that tries to phone home must fail the run loudly,
        not degrade silently.
- [ ] **LF6 — the personalisation loop.** The General's ladder, and the codex's centropic learning rule
      (`:13330`). It is local, encrypted and opt-in, and every proposal needs the sovereign's approval
      (`:13315`).

**Prerequisites on the metal — none met** (the same shape as sovereign communications):
- no audio device driver (named absent in the driver list above; item 7 is `[~]`, a phonym path only)
- no filesystem (AletheiaFS does not exist)
- no UI framework (item 10 is `[ ]`)
- no GPU compute path (the HAL drives a linear framebuffer, nothing more)

**Only LF1 and LF2 can be built in LA today.** LF4–LF5 stay host-side for the foreseeable future.

**★ Bounds, stated with the item rather than found later:**
- **The learned-model seam (Tier 3 `[!]`).** The generators' capability is learned, not authored, and being
  local does not make it autological. "The studio learns the sovereign" is statistical learning inside a
  confined seam.
- **The codex's convergence proofs are not guarantees.** `thm:daw-convergence` (`:13349`) needs `𝒰_s` to
  stabilise "by the law of large numbers", but a musician's preferences are not stationary. When `𝒰_s` moves,
  ℋ(𝒮|𝒰_s) can rise with no adaptation step at all, so the sequence the proof calls monotone is not
  monotone. `lem:ai-style-convergence` (`:13393`) invokes Robbins–Monro, which assumes a stationary target.
  This is the X4 shape: a proof whose premise the system's own behaviour breaks. *(derived)* **The fixed
  point is a thing to measure, never a thing to claim.**
- **"Modifies its own learning rules"** (the top rung of the General's ladder) meets the **trusted base** and
  **goal-origination** walls: the acceptance test and the verifier stay un-self-modified. Build the bounded
  form, as `selfopt.la` did: tune inside a fixed acceptance test, and trade cost, never correctness.
- ⚠ **A name collision inside the spec.** The music primitive **Form 𝔣** (`:13163`, sectional structure)
  shares its name with LA's primitive **FORM (g₈)**: two referents under one sign. Resolve it before
  transcription. The chapter also never states **which LA mode its ⊕ is**, and its ⊕ carries **two referents under
  one sign**. Simultaneous composition (tracks in a mix, notes in a chord) fits LA's commutative ⊕
  (LA:2852; `NORMK` sorts ⊕ operands). Ordered chaining (the effect chain `⊕_j e_ij`, `:13170`) does not:
  commutativity would erase its order, and EQ then compressor ≠ compressor then EQ (C9). Arrangement order
  already lives elsewhere, in the Form glyph's ordered children (`:13211`) and Track's ordered sequence
  (`:13161`). **Bifurcate before LF1 is transcribed:** ⊕ for the simultaneous, an order-preserving mode
  for the chain. *Which* mode is a **ruling owed to the General**; it is named here, not chosen.
- **Pipeline closure (`thm:music-pipeline`, `:13440`) rests on LogosTube, LogosCrypto and the Eternal
  Library**, and none of them exist. Its monetisation half rides LogosCrypto: **do not build from that
  part** (C13, as for LogosMusic).
- **Shared configurations and collective learning** (`:13367`) inherit C12's telemetry caution.

**Relations:**
- **Item 7 (Audio system)** is the substrate.
- **LogosMusic** (`:24327`, above) is its distribution stage: *"LogosForge is the studio. LogosMusic is the
  stage"* (`:24476`).
- **The embedded LLM layer's** confinement rules govern LF5.
- **`LEX SONORIS` stays closed** as a build source.

**Status: tracked, not scheduled.** Under the 2026-09-10 priority (the roadmap advances by merging, not
building), no slice is dispatched until the General orders one. When he does, LF0 and LF1 go first: LF0
costs nothing, and LF1 is the one slice that is LA-native and gateable today.

### Recovered from the Insights & Corrections Ledger — *added 2026-08-21*

A sweep of the ledger's **PART 1 — BUILD** (B1–B11) against this file found eleven items, eight
already tracked here under other names. **Three were genuinely absent**, and the first is the one
the ledger itself calls the linchpin.

- [ ] **B1 — Key management architecture. THE LINCHPIN, priority HIGHEST.**
      *"Every privacy/sovereignty claim rests on encryption; encryption rests on keys."* The ledger
      records that a grep of all 74 `.la` modules found **ZERO cryptography** — no cipher, no hash,
      not even stubs; the only "seal" was `logoscap.la`, a Morris object-capability, which is real
      and useful and **is not encryption**. *(That premise changed on 2026-08-21: bitwise ops landed
      on all five engines and `sha256.la` is the first primitive. One hash is not key management.)*
      The design, "the Autoclave, done right":
      256 bits of entropy → **BIP-39/SLIP-39 mnemonic** → **Argon2id** → root key `K_Σ`;
      **drop `Timestamp` and `DeviceID` from the root** (low-entropy, adversary-guessable, and
      `DeviceID` risks leaking into derived material — this corrects the foundational document's
      inverted derivation); **HD subkeys** (BIP-32-style); **per-recipient key-wrapping** so that
      **revocation is actually possible**.
- [ ] **B4 — Encrypted-hardware-boundary architecture.** Encrypted at rest so storage hardware sees
      only ciphertext; encrypted in transit so network hardware does; memory encryption where the
      CPU supports it (SEV/TDX-style). **Stated as design, not gap:** the CPU and RAM MUST see
      cleartext to compute — *that is what computation is, not a fixable limitation* — and the
      firmware beneath the OS is the trust floor and is not ours. Naming that floor is what
      separates a serious sovereignty project from an overclaiming one.
- [ ] **B9 — Structure-sharing canonical compression STORE.** `glyphdag.la` already witnesses linear
      form vs exponential tree by hash-consing, byte-identical host==VM. What is missing is the
      **store**: dedupe-by-canonicalization with **measured** ratios — sublinear in gross content,
      linear in irreducible content.

**Method note, because the first answer was wrong.** Checking by LABEL (`grep "B7"`) reported seven
of eleven missing; checking by CONCEPT reduced it to three — **and that was ALSO wrong.**
A Fable-5 sweep found **five**: my B7 check matched this very paragraph describing the check,
plus "root of trust" in the *identity* item (a different concept), and my B8 check matched the
hex byte `0xB8` in a comment about `mov` encoding. **A check contaminated by prose about the
check, and a label collision with machine code.** B7 and B8 are added below.
Four items were present under different names. **A cross-reference that matches on identifiers
rather than meaning over-reports absence** — the same failure as an instrument that reports absence
without proving it looked.

**Also carried forward from the ledger, not tracked as build items:** its PART 3 (**F1–F10**) lists
foundational claims that are over-strong and must be corrected when those documents are next
touched — the Compression Theorem, "perfect communication", total auto-repair, the Ch. 14 Encryption
Schema written in the present indicative as though built. Those belong in the white paper's
DECLINES appendix, not here.

### The sovereign application layer — *added 2026-08-21, recovered from the codices*

**★ THIS WAS MISSING FROM THIS FILE AND IS THE LARGEST GAP THE ROADMAP HAD.** It is specified in
`Codex Architecturae Terrae` §39.56 (*The Metacursive Collapse of Meta-Digital-Sovereignty*) and in
the Insights & Corrections Ledger, and none of it had been transcribed here — so every derived
count, tracker and status page has been reporting against an incomplete denominator. The roadmap
had drifted from the codices.

**The governing principle is architectural, not an app-layer feature.** From §39.56: *"the OS does
not USE encryption. The OS IS encryption."* Encryption is the medium the system exists in — every
file, communication, process and memory address, at the kernel level. **There is no unencrypted
mode and the user cannot disable it.** That is a kernel requirement, not an application, and it is
listed first below because everything after it assumes it.

**What LogOS replaces.** §39.56's indictment is that sovereignty today means assembling a fragile
stack — Tails/Qubes + Tor + Signal + ProtonMail + Searx + Invidious + VeraCrypt + Mullvad — each
with its own configuration, failure points and trust assumptions, and a threshold so high that
*"the 95% who lack the technical skill remain in the architecture's digital prison by default."*
One coherent system, not eight tools:

- [ ] **Encryption as the medium** — kernel-level, every file/process/message, no unencrypted mode,
      not configurable and not disableable. *Prerequisite: the bitwise ops (landed 2026-08-21) and
      the cryptographic primitives built on them.*
- [ ] **No telemetry, architecturally** — not "disabled" but impossible: no mechanism exists to
      transmit data without explicit per-instance consent.
- [ ] **Sovereign updates** — the OS proposes with full transparency (what changes, why, what code
      differs); the user may inspect, modify, or refuse indefinitely.
- [ ] **Recognition-based identity** — no OAuth, no government-issued credential as root of trust.
      *The sovereign IS the root of trust for their own identity.*
- [ ] **Routing layer** (Tor-equivalent) — onion/mix routing, metadata privacy. *See AegisNet above.*
- [ ] **Encrypted messaging** (Signal-equivalent)
- [ ] **Encrypted email client** (ProtonMail-equivalent) — §39.56: *"An email client must BE an
      email client. Not an email client that is also an advertising platform."*
- [ ] **Meta-search engine** (Searx-equivalent) — sovereign, non-profiling.
- [ ] **Video platform** (Invidious-equivalent) — viewing without the attention apparatus.
- [ ] **Encrypted volumes** (VeraCrypt-equivalent) — subsumed by *encryption as the medium* if that
      lands first; kept separate until it does.
- [ ] **VPN / tunnelling** (Mullvad-equivalent)
- [ ] **Sovereign steganography** — encrypted communication hidden inside normal traffic. The
      codices name this as what *"resists authoritarian censorship"* and what permits movement in
      surveilled spaces; it is not an optional extra.
- [ ] **Auto-torrented, seizure-survivable data layer** (ledger **B5**) — the OS and its data
      self-distributing so that seizing any node accomplishes nothing.

**Honest ordering.** Every item here sits above the network stack, and there is no network stack —
the NIC driver puts raw Ethernet frames on the wire and nothing above it exists. None of this is
reachable until ARP/IP/UDP/TCP and the cryptographic primitives are built. Listed anyway, because
**a plan that lives only in the codices cannot be tracked, and an untracked plan reads as an absent
one.**

- [!] **Open silicon** — the hardware seam. Full autological and privacy
      closure requires open firmware (coreboot/libreboot), ME/PSP neutralization
      or ME-free architectures (e.g. POWER9, RISC-V), and ultimately
      open-fabricated chips. Strong privacy is achievable *now* on carefully
      chosen libre hardware; the residual is the physical-silicon supply chain,
      which shrinks as open hardware matures.

*Censorship-resistance & propagation ideas for this phase — transport
undetectability (highest value), threshold/social key recovery, deniable storage,
friction-minimized node-joining, incentive-aligned seeding, onboarding bridges,
and the minimal regenerable seed — are captured (not yet designed) in
[`FUTURE_WORK.md`](FUTURE_WORK.md).*

---

## Autopoietic Closure — the map (added 2026-07-16)

*The governing definition: **"truly autopoietic" = operational closure at every
level ABOVE the hardware substrate.** Stopping there is not a failure — cells run
on chemistry they did not author. The Bootstrap Theorem already frames it
correctly: close the loop* above *the womb, and shrink the womb over time.*

**Already closed:** self-compiling ✓ · self-hosting ✓ · self-verifying
(build-time) ✓ · self-booting ✓ (K7, `5076806` — LogOS boots itself off a raw
disk; GRUB/multiboot gone, the last foreign-toolchain seam at boot closed).

### The core three (the remaining first-list items)

- [x] **Self-modification — DONE + gated (2026-07-16), `selfmod.la`.** The step
      beyond self-compilation: not merely compiling itself, but **changing**
      itself. The distinction from B3 is exact and is the point — *self-repair
      ends BYTE-IDENTICAL to what it was (restoration); self-modification ends
      DIFFERENT and still verified (becoming).* Again the principle was already
      written: `canon.la`'s neologization (*"two monoglyphs COLLAPSE into ONE new
      monoglyph whose etymology deepens"*) and `SR_FROM = ↻(VOID)` (*"Logos FROM
      itself: generation/neologization"*) — applied to its own **source**.
      `NEOLOGIZE` therefore conjures nothing: it composes two glyphs the organ
      **already has**, and the generated source **names its parents** —
      `glyph TRIPLEDEC = la x. TRIPLEN(DEC(x))` — so the etymology is IN the
      artifact, exactly as `canon.la` requires of a monoglyph (a glyph whose name
      floats free of its derivation is unconstructible). The system becomes MORE
      than it was, **made only of what it already had**. `ADOPT` re-derives the
      WHOLE organ, type-checks, and runs EVERY glyph's tests before writing, then
      **re-senses** and reports what actually happened. Gated on six properties:
      adoption; **it genuinely changed** (`changed=T` — else it would be
      self-repair); autological under its NEW derivation; the etymology is in the
      artifact; **no regression** (the parents survive); and two refusals — an
      extension failing its own test, and the stronger one, **an extension that
      BREAKS AN EXISTING capability** — both REFUSED with the organ left exactly
      as it was. A self-modification cannot regress the self it is modifying.
      **Bounded, deliberately** (Tier 3): the organ changes; specpipe, the
      compiler and this module do not change themselves in the same act. *Honest
      scope:* this closes the **mechanism** of self-change — how a system may
      alter its own verified code and adopt it soundly. **Which** extension to
      make is chosen here; deciding that autonomously is self-programming's
      problem (below), and naming that seam rather than blurring it.
- [x] **Bounded self-repair (B3) — DONE + gated (2026-07-16), `selfrepair.la`.**
      The project's own **Debugging Principle mechanized**: *"a bug is a
      heterological element — code that does not satisfy its own specification;
      debugging is the restoration of autological closure."* The criterion is not
      a checksum bolted on from outside — it is `canon.la`'s `AUTO_OK`
      (`REN ≡ CANON(ETYM)`: a thing IS its own etymology) applied to an
      **artifact**: `INTACT(path)(spec) ≡ read_file(path) == GENERATE(spec)` —
      a module's BYTES must be what its spec generates. A corrupted module is
      then literally a heterological element (its bytes have floated free of
      their derivation), and `HEAL` is the restoration of closure: `DEPLOY`
      re-derives, type-checks, runs every glyph's own tests, and writes ONLY if
      all pass. Gated on four properties: (1) **detection** — the corruption is a
      WRONG CONSTANT (3→4) that still parses and still defines its namesake, so
      `aatc.la`'s structural `SENSE_FILE` would call it healthy; only the
      byte-exact criterion catches it; (2) **repair** — regenerated from the
      verified source; (3) **the proof** — the healed organ is BYTE-IDENTICAL to
      its pre-corruption self; (4) **honest refusal** — given a spec that fails
      its own tests, `HEAL` re-senses after repairing and reports `REFUSED`
      rather than announcing success because it ran, and the corrupted file is
      left EXACTLY as it was (a failed repair never overwrites the disk with
      unverified code). Host-gated in `build.sh` like `autoloop.la` (a
      specpipe-importer costs ~160s to codegen; host==VM is a manual
      confirmation). **Bounded, deliberately** (Tier 3): the spec + specpipe +
      the compiler are the **trusted base** — something must remain
      un-self-modified to do the repairing. *Honest scope:* repairable ==
      spec-generated. An organ whose etymology is a spec can be regenerated from
      it; a hand-written module has no etymology to regenerate FROM. That is the
      real boundary of B3 — the system can restore any component whose
      derivation it still holds.
- [x] **Self-programming via the language — DONE + gated (2026-07-16),
      `selfprog.la`.** The meta-programmable / democratized-coding goal: **you say
      WHAT you want; the system writes the HOW.** The seam it closes is one
      `autoloop.la` states about itself — its GOAL hands each step
      `ENT(name)(sig)(SRC)(IMPL)(tests)`, *the implementation included*, so
      autoloop verifies and assembles but **never writes anything**:
      - `autoloop.la` : name + type + **source + impl** + tests → verify+assemble
      - `selfprog.la` : name + type + **acceptance test** → **WRITE THE PROGRAM**

      Only WHAT is wanted is supplied, never HOW. The system **searches its own
      capability space** — every composition of the glyphs it already has —
      which is the project's own **Γ/Ρ split**: `CANDIDATES` is pure GENERATION
      (propose a program), `TESTOK` is pure RECOGNITION (does it satisfy the
      want?). Told only *"a glyph `TWELVE` with `TWELVE(5) = 12`"*, it wrote
      `glyph TWELVE = la x. TRIPLEN(DEC(x))` out of its own `TRIPLEN`/`DEC`, and
      adopted it verified (the neologism carries its etymology into the artifact,
      per `selfmod.la`). **The verification is honest** because the acceptance
      test is INDEPENDENT of the implementation chosen — it came with the
      requirement, not from the candidate; a system deriving its own test from
      its own impl would pass trivially, and `aatc.la` already names that move
      (gaming the criterion is itself heterological). **Refusal is a real
      outcome**: told it wanted `HUNDRED(5) = 100` — unreachable by ANY pair it
      can form (as `{x*3, x−1, x+1}` it reaches only 45,12,18,14,3,5,16,5,7) — it
      REFUSED and wrote nothing rather than fabricate or approximate.
      **The bound is the corpus's own, not an engineering shortfall:** `canon.la`
      carries `SR_FOR = ↻(LOVE)` — *"teleology — the ACHIEVABLE form of purpose,
      a BOUNDED GOAL-DIRECTED LOOP; NOT purpose-origination"*. The system does
      not originate the want, by design. *Honest scope:* the search space is
      pairwise composition of its own glyphs; deciding **which** want to pursue
      autonomously is the open frontier (Tier 3 below), which the corpus names as
      the wrong target rather than a gap.

### Tier 1 — genuine closure (each closes a real seam)

- [ ] **Self-hosting build system.** `build.sh` is **bash** — a live seam: an
      external tool orchestrates the compilation of a self-hosting system. The
      build pipeline written in LA, driving its own compilation, closes it.
- [ ] **Runtime self-verification.** AATC verifies at **build time only**;
      nothing watches the *running* system. The criterion applied continuously to
      the live system — the system watching itself while alive — is a strictly
      deeper closure than the compile-time audit. (Open, not partial.)
- [ ] **Self-documentation / self-description** — the system generating an
      accurate account of its own structure *from* its own structure
      (philology-as-anamnesis: lineage readable from form). Connects directly to
      the etymology/`canon.la`/`glyphdag.la` work, where a form already contains
      its own derivation.
- [ ] **Self-hosting toolchain beyond the compiler** — debugger, linker,
      assembler. Each external tool is a seam. The boot-assembly linker/assembler
      is the hard edge: some of it is irreducibly machine-level.
- [ ] **Self-updating** — the system producing *and installing* a new version of
      itself from within, with no external update mechanism. Self-modification's
      shipping counterpart: not just changing its code in memory, but persisting
      a new self. Pairs with self-modification above.

### Tier 2 — autopoietic resilience (the system maintaining its own continuity)

- [~] **Self-monitoring / homeostasis** — observing its own health (resource use,
      errors, drift) and adjusting. **Begun** in LogosMentor's Sense/Learn
      (`aatc.la`'s Centropic loop + centropy ledger); extending it to the whole
      OS makes the system self-regulating.
- [ ] **Self-distribution / self-replication onto new hardware** — copying itself
      to new hardware and coming back up (the encrypted-P2P/torrent recovery,
      ledger **B5**). Autopoiesis at the *survival* level. Needs networking →
      late-stage; see AegisNet above.
- [ ] **Self-bootstrapping from a minimal seed** — a small core reconstituting
      its full self by streaming the rest (the honest version of the
      minimal-regenerable-seed idea). Late-stage.

### Tier 2b — OS-level autopoiesis (added 2026-07-17; GATED on the OS layers existing first)

The language/build autopoiesis is closed to its honest boundary (Tier 1 first-list
items done; `buildla` at 91/103 with only the irreducible seed + foreign tools left).
The **next round of autopoiesis is at the OS level** — the system maintaining not its
source but its *running self*: drivers, memory, processes, verification while alive.
Each of these is **gated on the OS layer it acts on existing first** (compositor +
core drivers → then the process/memory/service layers → then these). Recorded now so
the target is fixed; built when the substrate is there. This is *why* we build the OS
outward — it is both the usable system and the substrate the next autopoiesis needs.

- [~] **Self-repairing drivers** — a driver that detects its own device fault
      (a wedged NIC ring, a stuck ATA channel, a lost framebuffer) and
      re-initialises itself from its own spec, the AATC repair loop applied to a
      *device* organ rather than a source organ. *Gated on:* the core drivers
      (disk · input · NIC send/recv) running on the metal.
      **2026-08-18 — the NIC organ is DONE; the item names three and stays [~].**
      `HAL.5q` (TX) and `HAL.5r` (RX) are committed (`9c20d08`): a bounded wait
      detects the wedge, the driver SENSES the device register, DIAGNOSES it on
      serial, re-initialises the faulted path from spec, RETRIES bounded, and
      RECOVERS — or fails loudly rather than hanging. Each is red-pathed against
      a no-repair control that gets no reply, so the gates discriminate.
      Both fix real latent bugs found while building them: `WAITTX` was
      UNBOUNDED (a stuck TX hung every 5x kernel forever) and `WAITRX`'s 20M fuel
      recursed deep enough to OVERFLOW THE STACK on a genuinely stuck RX
      (deterministic `EXCEPTION 0e`). *Honest scope, in the design doc: a
      SELF-INFLICTED fault proves the MECHANISM, not universal fault-tolerance.*
      **Still open for [x]:** the stuck ATA channel and the lost framebuffer.
      `HAL.5s` (a real TABT fault) is **HELD** — `SELFREPAIR_5s_DESIGN.md`
      records that QEMU raises TOK+TUN and never TABT, so the fault is INERT in
      emulation; that is a preserved negative finding, not an open task.
- [ ] **Self-managing memory — the "cull unless active" principle** — the system
      reclaiming what is not in active use without an external allocator policy:
      the frame/heap manager treats every region as *cullable by default* and
      *retained only while demonstrably live* (the memory analogue of the GC's
      reachability, lifted to the whole OS's working set). *Gated on:* the kernel
      PMM/paging (K3/K4, done) grown into a live process-aware memory manager.
- [ ] **Self-healing processes** — a supervised process that crashes is diagnosed
      and respawned from its own descriptor (logosinit's respawn discipline +
      AATC's Sense→Diagnose→Prescribe on a *live* task, not a source module).
      *Gated on:* the ring-3 process/scheduler layer (K5/K6, done) grown into a
      real process/session manager.
- [ ] **Runtime self-verification — AATC while ALIVE, not just at build** — the
      autological criterion run against the *running* system continuously, so an
      organ that drifts from its spec at runtime is caught the moment it does, not
      only when `build.sh`/`buildla` re-checks at build time. *Gated on:* a
      live self-monitoring daemon (Tier-2 homeostasis) with the OS services to host it.
- [ ] **Self-updating** — the running OS producing *and installing* a new version
      of itself from within, with no external update mechanism, then rebooting
      into it (K7's sovereign boot is the install target). *Gated on:* the
      package/update layer (Citrinitas item 12) + self-distribution transport.
- [ ] **Self-distribution / self-replication onto new hardware** — (same as Tier 2's
      survival-level item; restated here as an OS capability) copying the running
      system to new hardware and coming back up. *Gated on:* networking (NIC
      send/recv done → the AegisNet transport) + self-updating.

*(The `[!]` walls below still bound all of these: hardware/firmware is the
irreducible floor, the trusted base stays trusted, goal-origination and the
learned-model seam and Gödel-total-self-verification are not closed by any of the
above. These are OS-level *resilience*, not the removal of those limits.)*

### The full seam map (added 2026-07-16)

*The autopoietic move is always the same: every place the system depends on
something outside itself is a seam — **bring the dependency inside, or name why
you cannot**. Grouped by seam, exhaustively.*

**Toolchain seams — bring every tool into LA.** *(The boot ASSEMBLY is
irreducibly machine-level; the TOOL that assembles it need not be foreign.)*

- [x] **LA assembler (`asm.la`) — assembles the kernel `boot.asm` == nasm, gated (2026-07-23).** The first
      LA-native toolchain component. The boot ASSEMBLY is irreducibly
      machine-level — but the TOOL that assembles it need not be foreign, and
      that is the seam. **Verified by byte-identity against the tool it
      replaces:** assemble the same source with `asm.la` and `nasm -f bin`, and
      diff — no room to be approximately right (the drift-guard discipline
      `secd.la` already uses). 61 bytes of a 20-instruction program matched
      exactly. **Byte-identity demands matching NASM's encoding CHOICES**, not
      merely emitting something the CPU accepts — the sharp case is
      `mov rax, 1` → `b8 01 00 00 00`, i.e. `mov eax, 1`: a 32-bit write
      ZERO-EXTENDS, so NASM drops REX.W and the 10-byte `movabs` entirely. An
      assembler emitting the "obvious" movabs would be **correct and still fail
      the diff**; the gate asserts byte 0 is `0xB8` explicitly. An instruction
      outside the subset **halts loudly** rather than emitting silent garbage.
      **LABELS + NEAR CONTROL FLOW added, also byte-identical (41-byte program).**
      Two passes: PASS1 records each label's address, PASS2 emits with `rel32`
      measured from the NEXT instruction. The hard case is the **backward jump** —
      `rel32` goes negative and must be two's complement (`jz start` @22 →
      `0f 84 e4 ff ff ff` = −28); LA's div/mod on a negative is unreliable, so it
      is folded into the unsigned 32-bit range **before** being split into bytes.
      Asserted explicitly. One clean pass suffices *because* only NEAR forms are
      emitted, so every size is fixed by mnemonic+registers, never by target
      distance — which removes the chicken-and-egg that forces real assemblers
      into multi-pass optimisation. An **undefined label halts loudly** rather
      than silently resolving to 0. *(Building this surfaced the eager-evaluation
      trap CLAUDE.md documents for Church booleans: a Scott list `l(nil)(cons)`
      evaluates the NIL branch EAGERLY, so an `error(...)` written there fired on
      every lookup, not just a miss — the failure is now raised through `IF`,
      whose branches are thunks.)*
      *Honest scope — why this is `[~]` and not `[x]`:* the covered subset is real
      and every instruction of it is byte-verified — `mov`/`add`/`sub`/`xor`
      (r64,r64), `mov` (r64,imm32), `push`/`pop` (r64), `syscall`/`ret`/`nop`,
      `r8`–`r15` via REX, labels and NEAR `jmp`/`call`/`jz`/`je`/`jnz`/`jne`
      (`elf.la`'s whole write+exit entry is inside it, as is any straight-line +
      branching routine over registers).
      **MEMORY OPERANDS added, also byte-identical (49-byte program over 12
      forms)** — `mov` in both directions over `[base]`/`[base±disp]`. The three
      quirks are HARDWARE facts, not NASM preferences (an encoder missing any
      would produce something the CPU *misreads*, not merely something NASM
      writes differently), and each is asserted **individually** so a regression
      names itself instead of surfacing as an anonymous byte diff: **rbp/r13**
      (`rm==5`) — `mod=00 rm=101` means RIP-relative, so `[rbp]` is FORCED to
      `mod=01`+`disp8=0` (`48 8b 45 00`); **rsp/r12** (`rm==4`) — `rm=100` means
      "a SIB byte follows", so `[rsp]` needs `SIB=0x24` (`48 8b 04 24`); **disp**
      — 0 → `mod=00`, fits a signed byte → `mod=01`+disp8 in two's complement
      (`[rbp-8]` → `f8`), else `mod=10`+disp32. Both quirks survive REX.B, which
      is where a naive encoder breaks (`[r12]` → `4d 89 2c 24`; `[r13]` →
      `49 8b 45 00`).
      What it is **not**: memory operands are **base+displacement only** — no
      index/scale (`[rax+rcx*4]`), no RIP-relative, and only for `mov`
      (`add`/`sub`/`xor` stay register-to-register); **short/near jump selection via a
      FIXED POINT** — the last encoding-CHOICE mismatch, now closed, which is
      what lets a bare `jmp L` (idiomatic asm) be byte-identical rather than
      requiring `near`. NASM emits the shortest jump that reaches (`eb`/`74`
      rel8, 2 bytes) and promotes to near (`e9`/`0f 84`) only when it must;
      `call` has **no** short form. A jump's size depends on its target's
      distance, which depends on the sizes between — so `asm.la` starts
      OPTIMISTIC (all short), recomputes, promotes what no longer reaches, and
      iterates. Promotion only GROWS the image, so length is monotonic and
      bounded: **length unchanged ⟺ no promotion ⟺ the fixed point** — the same
      shape as `regen_selfhost.sh` iterating the compiler image to ITS fixed
      point, one level down. Both halves gated by name: in-range targets
      shortened (`eb fd`/`74 fb`/`75 f9`, `call` stays `e8`), and a target 200
      bytes away PROMOTED (`e9`/`0f 84`, 211 bytes byte-identical).
      *(superseded note: a bare `jmp L` was emitted NEAR
      `e9` regardless — that is now fixed)*; **jcc covers `jz`/`je`/`jnz`/`jne`
      only**, not the signed/unsigned comparison set (`jl`/`jg`/`jb`/`ja`…),
      which is the same encoding plus a condition nibble and is mechanical to
      extend; no sections, no data definitions, no
      paging/GDT/IDT/segment forms. So it **cannot yet assemble
      `boot.asm` or `secd.asm`** and NASM remains in the kernel build. Closed for
      what is here, honestly open beyond it; the byte-identity gate extends to
      each increment.
      **OPERAND WIDTHS + hex literals + size keywords + immediate-to-memory
      added, byte-identical over 27 instructions / 86 bytes (2026-07-18).**
      Scoped by MEASURING the target rather than guessing: across the seven
      kernel `.asm` the sub-64-bit registers outnumber the 64-bit ones (713 uses
      to 451), hex literals run 271 against 642 decimal, and the four size
      keywords appear 181 times — so a 64-bit/decimal-only assembler reads
      almost none of the OS it is meant to build. Width is not decoration: it
      selects the opcode (**the 8-bit form is the 32-bit one MINUS ONE** —
      `mov` 89→88, `add` 01→00), the `0x66` prefix, and **whether a REX byte may
      exist at all**. The old encoder hard-coded `0x48` because every operand
      was 64-bit; REX is now emitted only when it carries information, since an
      unnecessary one is **not a no-op**. Four hardware facts are each asserted
      BY NAME so a regression identifies itself: `mov dil, 5` → `40 b7 05`, a
      **bare REX 0x40 carrying no bits**, emitted purely to reach `dil`;
      `mov ah, 0x11` → `b4 11`, where a REX is **forbidden** (`ah/ch/dh/bh` and
      `spl/bpl/sil/dil` share register numbers 4-7 and are told apart ONLY by
      whether a REX is present, so emitting one silently assembles a DIFFERENT
      register than was written — a mixed pair is now a loud halt, since it is
      unrepresentable rather than re-encodable); `mov r9w, ax` → `66 41 89 c1`,
      fixing `0x66` **before** REX; and `mov qword [rdi], 0` → `48 c7 07` + an
      imm32 the CPU **sign-extends**, never imm64. Two tokenizer gaps closed
      alongside: `;` comments (every kernel `.asm` is full of them; the earlier
      tests avoided them entirely) and bracket-aware operands, so the
      idiomatic `[rdi + 8]` no longer shreds on its spaces. **Sizing is now
      MEASURED from the encoder** (`SIZEL ≡ len(ENC1)` by construction) rather
      than computed in parallel with it — the width slice made lengths intricate
      enough (optional prefix, optional REX, optional SIB, 0/1/4-byte disp,
      1/2/4-byte imm) that a second implementation is exactly how a size/emit
      drift bug enters, and the fixed point then converges silently on a wrong
      image. **Red path verified**: four guards (unknown register, `ah`+REX,
      unspecified operation size, unterminated `[`) each exit 1 naming the
      cause, with a legal-program control proving they discriminate rather than
      reject everything; and the GATE itself was proven to go red by breaking
      the encoder deliberately — it named all three affected quirks. *(Two bugs
      were caught only by running that red path: a `grep` whose pattern `[`
      silently opened a regex character class, and a hollow test harness whose
      truncated `if` block made a syntax error read as "all green". A test that
      has never failed is not known to discriminate.)*
      **GROUP-1 ALU WITH IMMEDIATES + shifts + inc/dec + test/lea + the
      no-operand set added, byte-identical over 42 instructions / 163 bytes
      (2026-07-18).** Again scoped by profiling rather than guessing, and the
      profile overturned the obvious plan: the gap was not *which mnemonics*
      were missing but *which operand shape* — **reg+immediate dominates**
      (`or` 31 of 45 uses, `shr` 32 of 32, `cmp` 11 of 23, `and` 5 of 5,
      `test` 8 of 18) and `asm.la` could not encode it at all, its ALU being
      register-to-register only. The six group-1 ops differ only by a 3-bit
      digit (`reg,reg` = `digit*8+1`, `AL,imm` = `digit*8+4`, `eAX,imm` =
      `digit*8+5`), so one encoder serves all six rather than six encoders.
      **NASM picks the SHORTEST form and the priority is not the obvious one**,
      each rule gated by name: the sign-extended `imm8` form (`83 /digit`)
      beats the accumulator form even for `rax` — `add rax, 8` is
      `48 83 c0 08`, not `48 05 08000000` — while at width 1 the order
      **inverts**, `sub al, 9` being `2c 09` rather than `80 e8 09`, since
      there is no 8-bit sign-extension to save anything; `or ecx, 0x80` needs
      the full `imm32` because `0x80` does *not* fit a **signed** byte;
      `shl rax, 1` is the distinct by-one opcode `48 d1 e0`, not `c1` with an
      immediate of 1; and **`test` has no `imm8` form at all**, so `test rdx, 8`
      is a full `48 f7 c2 08000000` for a value that fits a byte — reusing
      group-1's shortcut there would emit something the CPU accepts and NASM
      never writes. **`boot.asm` is now 75% readable (799 of 1060 lines)**, and
      what remains is mostly the *preprocessor/directive* layer — `%ifdef` /
      `%define` / `%include` (106 lines) and `resb`/`dq`/`dd`/`align`/`section`
      (53) — rather than instructions. *(Running the gate's red path caught a
      defect in the new code, not the gate: `shl rax, rcx` — the unimplemented
      CL-count form — did halt, but with the host's `str_to_int: not a decimal
      integer` instead of an assembler diagnostic. Both shift and test now name
      the unsupported form.)*

      **DATA DEFINITION + LAYOUT added — `dw`/`dd`/`dq`, `resb`/`resq`,
      `align` — byte-identical over a 102-byte image (2026-07-18); boot.asm is
      now 80% readable (848 of 1060 lines).** Two of the `-f bin` semantics are
      NOT what they look like, and both were pinned by assembling with NASM and
      **reading the bytes back** rather than by reasoning: **`align` pads with
      `0x90` NOP, not zeros** (NASM pads a *code* section with no-ops, so
      `align 8` at 0x39 emits seven `0x90`s — zero-padding is the obvious guess
      and silently produces a different image), and **`resb`/`resq` EMIT zeros**
      rather than merely advancing the counter (NASM warns "uninitialized space
      declared in .text section: zeroing"; only a reservation at the very end is
      truncated). A label used as a data value is **org-absolute** — `dq start`
      is `0x400000` — the same rule the `movabs` form already followed.
      **★ It also closed a latent bug older than this slice: a line carrying a
      LABEL AND AN INSTRUCTION** (`w1: dw 0x1234`, how boot.asm writes nearly
      all its data) was treated as a label and *nothing else*, silently
      discarding the rest of the line — the label landed at the right address
      while its data was never emitted, so the image came out short with
      everything after it misplaced. It survived undetected because every
      earlier test program put labels on their own lines; only real kernel
      source exercises the combined form. Stripping the label and re-dispatching
      on what remains makes both forms one path, with a bare label line falling
      through to size 0 exactly as before (gated by a negative control). A
      second latent gap surfaced with it: `db` still parsed its values with
      `str_to_int`, so it could not read the hex literals the rest of the
      assembler had accepted since the width slice.

      **THE OPCODE TAIL added — port I/O, MSRs, descriptor/system ops, string
      ops with the `rep` prefix, the `o64` prefix, `div`/`imul`, rotates, and
      the FULL jcc condition set — byte-identical over 47 instructions / 109
      bytes (2026-07-18). boot.asm is now 85% readable (904 of 1060 lines), and
      everything still missing is the PREPROCESSOR plus `equ`.** `out` alone was
      37 uses, the largest remaining family, and port I/O turns out to have **no
      ModRM at all** — its operands are *implied* (always DX and the
      accumulator), so the width comes from which accumulator was named
      (`out dx, ax` = `66 EF`) and the imm8-port forms are a **different opcode**
      (`E6`/`E7`) rather than an addressing mode. Other facts gated by name:
      `ltr ax` is `0F 00 D8` with **no** `0x66` despite a 16-bit operand (the
      instruction takes r/m16 by definition, so the size needs no announcing);
      three-operand `imul` uses `6B` with an imm8 and `69` with an imm32;
      **`rep stosq` is `F3 48 AB` — the `F3` prefix precedes REX.W**; and `o64`
      is likewise just a REX.W byte prepended to what follows, which is why both
      prefixes are implemented as "emit a byte, then encode the rest of the
      line" rather than as instructions. **The jcc set became table-driven**: the
      old code hardcoded `jz`/`je`/`jnz`/`jne` as four cases, but every
      conditional jump is one opcode family plus a 4-bit condition (short
      `0x70+cc`, near `0F 80+cc`), and the ALIASES name one condition rather
      than several — `jc` ≡ `jb`, `jnc` ≡ `jae`, `jz` ≡ `je` — so they must
      encode identically, which is asserted directly. *(That alias check earns
      its place: a wrong condition code still assembles into a perfectly valid
      program that simply branches on the WRONG FLAG. Byte-identity is the only
      thing that catches it — no test of behaviour would, short of running the
      kernel.)*

      **`equ` SYMBOLIC CONSTANTS added, byte-identical over an 81-byte image
      (2026-07-18); boot.asm is now 88% readable (932 of 1060 lines) and the
      ONLY thing left is the preprocessor** (`%ifdef`/`%define`/`%include`, 121
      lines) plus 7 lines of `section`/`global`/`incbin`. **★ The slice exists
      for a DISTINCTION, not a directive: an equ symbol is a NUMBER, a label is
      an ADDRESS, the syntax at the use site is identical, and NASM encodes them
      differently** — `mov rax, SLOTSZ` is `b8` + imm32 (5 bytes) where
      `mov rax, start` is a 10-byte `movabs`. An assembler that treated equ
      symbols as labels would emit a clean-looking image with every constant
      five bytes too long and every address after it wrong. *(This also
      corrects an earlier note in this entry claiming boot.asm used `%define`
      rather than `equ`; it uses both. The profiling missed the ~25 `equ` lines
      because the first token on such a line is the SYMBOL, not the directive —
      a reminder that a measurement is only as good as what it counts.)*
      Implemented as **token substitution** between tokenizing and the passes:
      an equ value is a constant, so replacing the symbol with its literal text
      makes every downstream path — immediates, displacements, data definitions,
      `org` — work unchanged, with no table threaded through them and no risk of
      one operand position forgetting to consult it. *Honest scope:* whole-token
      matching only, so a symbol inside a bracket token (`[rdi+COM1]`) is not
      substituted — that needs expression parsing, which is the same machinery
      `idt + 0x21 * 16` requires and belongs with it.

      **THE PREPROCESSOR added — `%define` / `%ifdef` / `%ifndef` / `%else` /
      `%elifdef` / `%endif` / `%include` — byte-identical over a 58-byte image
      (2026-07-18). boot.asm is now 99.3% readable (1053 of 1060 lines); only
      `section` (5), `global` (1) and `incbin` (1) remain.** This is a DIFFERENT
      SUBSYSTEM from every slice above it: a text layer running BEFORE the
      tokenizer, deciding which lines the assembler ever sees. It matters
      because the `%ifdef` guards are how every kernel variant (K2, K5a, HAL2B,
      RING3, HH1_HIGHMAP) is selected out of ONE source file — without it
      `boot.asm` cannot be assembled at all, whatever the opcode coverage.
      Scoped by measuring first, and the measurement kept it small: **no
      function-like `%define`** (zero take arguments), most are valueless FLAGS
      existing only to be tested, conditionals nest to depth 4 and balance, and
      there are 4 `%include`s — so macro EXPANSION is not needed, only
      definition, conditional selection and file splicing. `%include` **splices**
      into the line stream and continues rather than recursing into a separate
      pass, which falls out of the design and is also what NASM does: the
      included file INHERITS the enclosing conditional state (`kbdirq.asm` sits
      entirely inside the parent's `%ifdef HAL2B`) and a `%define` it makes stays
      visible AFTER the include ends — both verified. **★ The gate's strongest
      assertions are NEGATIVE ones** — that `%else` bodies, untaken `%ifdef`
      bodies and untaken `%elifdef` branches DO NOT appear — because a
      conditional that fails to *suppress* still assembles and still runs; it
      merely carries code from a variant that was never selected, which is
      exactly how a kernel built for one configuration ends up containing
      another's instructions.

      **`section` / `global` / `incbin` added — boot.asm's SYNTAX is now 100%
      covered (1060 of 1060 lines parse and encode), 13 byte-identity gates
      (2026-07-18).** `incbin` splices a binary file verbatim (boot.asm embeds
      the LA image `native_codegen3_out` into `.la_image`, which is what makes
      the kernel and the host binary literally the same bytes); `global` emits
      nothing, since a flat image has no symbol table to export into, and only
      becomes meaningful with an object writer; `section` emits its default
      start padding — a section begins on a 4-byte boundary, zero-filled
      (measured: a `.text` of 1/5/9/17 bytes puts the next section at
      4/8/12/20). **Two measurements corrected claims written earlier in this
      very entry:** `align` pads with `0x90` NOP in `.rodata` and `.data` too,
      NOT only `.text` — the zero-fill between sections is section-START
      padding, a different mechanism, and the earlier "data sections pad with
      zeros" line was reasoning rather than measurement. And NASM raises a
      section's start alignment to the LARGEST `align` inside it, which is NOT
      implemented — named here rather than left as a silent divergence, since it
      affects multi-section `-f bin` only, never the `-f elf64` path boot.asm
      takes. *(Also settled: `-D` command-line defines and `-i` include paths
      need NO asm.la feature — `-D X` is exactly prepending `%define X`, and
      `-i` is running from that directory. Proven by the boot.asm end-to-end
      test doing precisely this. Do not build features the invocation already
      provides.)*

      **OBJECT-WRITER SCOPE, measured (2026-07-18).** Rather than wait on the
      `link` track to specify the format, the requirement was measured from
      `boot.asm`'s own `nasm -f elf64` output — the target defines the spec.
      It needs only **three relocation types**: `R_X86_64_64` (41),
      `R_X86_64_32` (21), `R_X86_64_32S` (1). **No `R_X86_64_PC32` at all** —
      intra-section jumps and calls are resolved by the assembler itself and
      cross-section references are absolute, which removes an entire class of
      work. **107 symbols** (101 `NOTYPE LOCAL` labels, 5 `SECTION`, one
      `GLOBAL` `_start`, one `FILE`) and **11 section headers** (`.multiboot`,
      `.boot32`, `.rodata`, `.la_image` PROGBITS; `.bss` NOBITS; `.shstrtab`,
      `.symtab`, `.strtab`; `.rela.boot32`, `.rela.rodata`). That is a bounded
      job comparable to the preprocessor slice — not the open-ended one the
      phrase "ELF object writer" suggests.

      **★ HONEST SCOPE CORRECTION (2026-07-18), recorded because the coverage
      number invites a wrong conclusion.** `boot.asm` is 99.3% *readable* — every
      one of those lines parses and encodes — but it is built with
      **`nasm -f elf64 -D HAL4 -i kernel/`** and linked with
      **`ld -n -T kernel/kernel.ld`**, while `asm.la` emits a FLAT `-f bin`
      image. Line coverage measures SYNTAX, not output format, so 99.3% does
      **not** mean NASM can leave the kernel build. What that actually requires,
      none of it yet built:
      **(a) an ELF64 RELOCATABLE-OBJECT writer** — section headers, a symbol
      table (`global _start`), and `.rela` relocations for every cross-section
      and absolute reference. This is the real remaining work and is comparable
      in size to the preprocessor slice. **It is also the convergence point with
      the `link` track**, which READS ELF64 objects — the two halves meet at
      this format, so the shape should be agreed rather than guessed
      (a `NEEDS` is posted on the coordination board).
      **(b) command-line defines** — variant selection is `nasm -D HAL4` /
      `-dK6C` from the BUILD SCRIPT, not from inside the source, so the
      preprocessor needs externally-supplied defines to select a variant at all.
      **(c) an include search path** (`-i kernel/`).
      **(d) `section` / `global` / `incbin`** — the last 7 lines.
      **(e) `align` padding is section-dependent**: all 12 `align`s in boot.asm
      sit in `.bss`/`.rodata`/`.multiboot` and pad with ZEROS; the current
      `0x90` NOP rule is correct only for `-f bin`'s single `.text`. This is the
      dependency flagged when `align` was built, now come due.

      *Honest cost, measured then reduced:* assembling N `mov rax, rcx` (CPU
      time under identical load) went `0.09` → `0.49` s/instruction with the
      slice — linear in program length, but a 5.5x constant — and back to
      **`0.26` s/instruction (2.9x)** after optimisation, recovering 46% of the
      added cost. **The optimisation is a methodology lesson worth more than the
      speedup:** the two changes made on the most plausible reasoning — a
      CONS register table replacing a scanned flat literal (the flat-literal
      idiom optimises the table's COMPILE time, not LOOKUP time through it), and
      hoisting redundant operand derivation — were each defensible and *neither
      moved the number*. The actual dominant cost was found only by measuring
      (stub a suspect out, re-time): **every pass re-tokenized every line from
      raw text**, so the label pass, each fixed-point length pass and the emit
      pass all re-scanned each line character-by-character for no gain.
      Tokenizing ONCE up front was worth ~2x by itself — and is the same Γ/Ρ
      discipline the rest of the project keeps (tokenizing is *generation*, done
      once; the passes only *recognize* what it produced). Two smaller wins
      came with it: the fixed point now CARRIES the previous total length rather
      than recomputing it (the old form evaluated `TOTLEN` twice per iteration,
      the first being exactly the previous iteration's second), and `PASS2`
      takes its size from the bytes it just emitted instead of re-running the
      encoder to measure. Sizing-by-encoding is the remaining ~39% and is kept
      deliberately — a second length implementation is precisely how drift
      enters. **Two wrong hypotheses in a row: a plausible cause is not a
      measured one.**
      **★ MILESTONE — the object writer is built and boot.asm assembles == nasm,
      END TO END (2026-07-23), so this item is now `[x]`.** Everything the honest-
      scope correction above lists as "none of it yet built" is now done, each
      gated by byte-identity: (a) `elfobj.la`, the ELF64 relocatable-object writer
      (section headers, a symbol table, `.rela` relocation sections) — extended by
      `extern` for the multi-object seam `link.la` consumes (SHN_UNDEF symbols +
      PLT32/PC32 cross-object relocs, `484622c`); (b) `-D` and (c) `-i` need no
      asm.la feature (a `-D X` is a prepended `%define`, `-i` is the working
      directory), proven by the end-to-end run; (d) `section`/`global`/`incbin`;
      (e) the section-dependent `align`. `asm.la` + `elfobj.la` now assemble the
      real 60 KB kernel `boot.asm` (5 sections, 106 symbols, 53 relocations,
      `%include`s + `incbin`) into an ELF64 object that **links byte-identically to
      nasm's** — `ld(ours) == ld(nasm)` (BOOTELF.md). **NASM is OUT of the kernel
      OBJECT step, end to end.** Guarded on demand by the committed `gate_bootelf.sh`
      (`8965cfc`, verified GREEN + red-pathed); the cheap per-build proxy stays
      `gate_asmelf.sh` (`asm_elf_r3..r9`).
      *This closes the ASSEMBLER + object writer only.* The boundary is unchanged
      and lives in the SEPARATE items below: the final kernel LINK still runs
      `ld -T kernel/kernel.ld` (**LA linker**, `[~]`, Track B), the single-segment
      image layout stays **`asmelf.la`** (`[~]`), and the build **orchestrator**
      still drives foreign tools including nasm 46× elsewhere (**`buildla.la`**,
      `[~]`) — so this is a nasm-free OBJECT step, not yet a nasm+ld-free kernel.
- [~] **LA image layout (`asmelf.la`) — the assembler+layout seam closed END TO
      END, gated (2026-07-16).** `elf.la` already emitted a runnable native ELF
      from LA — but its 36 bytes of machine code were **hand-assembled into a
      literal byte blob**: a human did the assembling and LA only carried the
      result. `asmelf.la` closes that: the code is **assembled from TEXT** by
      `asm.la` and the ELF is laid out around it. **From `mov rax, 1` as source to
      a running process there is no NASM and no `ld` anywhere in the path.** The
      proof is not a diff — the OS runs it: a 172-byte static ELF64 that prints
      `I AM THAT I AM` and exits 0, gated. Needed `org` + **label-as-immediate**,
      which is the piece that makes `mov rsi, msg` resolve (and a real NASM
      distinction: a LABEL immediate is `48 be`+imm64 *movabs*, while a NUMBER is
      the 5-byte `b8`+imm32 — the address fits in 32 bits, so this is a choice
      about labels, not arithmetic).
      *Honest scope — why `[~]`, and it is NOT a linker:* one source, one segment,
      one load address; **no objects, no symbol resolution across translation
      units, no relocation sections**. `org` makes labels absolute and that is all
      the "linking" a `-f bin` image needs. A real **LA linker (ELF objects +
      relocations + linker script)** — which is what `ld -T kernel/kernel.ld`
      actually does for the kernel — remains genuinely open below.
- [~] **LA linker — TWENTY-THREE SLICES; `ld` REMOVED FROM A REAL KERNEL BUILD (slice 14,
      2026-08-18). Last slice 23, 2026-09-09 (`track-b`).** Closes the `ld` + linker-script
      seam. Real objects, symbol resolution, relocation sections.
      ⚠ **Nine-gate suite RUN 2026-09-10: 56 PASS / 0 FAIL / 1 SKIP → stays `[~]`**, by the
      criterion pre-registered 09-09 (a SKIP is not a verdict): `gate_link_kernel` step 4, the
      QEMU boot comparison, skipped — its stub input's `ld` control does not boot, a regression
      from slice 14's PASS introduced by my `751d34b`. See `LINKER.md`, 2026-09-10.
      ✔ **`7f0fe11` (2026-09-10 evening): the gate's local object now comes ONLY from committed
      sources** (a tracked `entry.inc` fixture + 256 generated zero bytes; the fallback into track
      D's worktree deleted; a cwd shadow refused by name; every whole-gate SKIP exits 2), and step
      4 is a NAMED SKIP on that stub. The entry stays `[~]`: step 4 needs a realistic `boot.o` by a
      committed route, and why the stub's control is silent is still NOT diagnosed.
      `asmelf.la` above closes only the single-source/single-segment image case
      and does not claim this.
      ★ **The per-slice record is `LINKER.md`**. This entry summarises; that file
      is the evidence, and until 2026-09-09 the roadmap carried **no pointer to it
      at all**.
      ⚠ **NINE linker gates, and `run_link_regress.sh` IS the list — do not rebuild
      it from a glob.** This line said "8 linker gates: `gate_link*.sh`" and both
      halves were wrong in the same way: `gate_seam_asm_link.sh` does not match
      that prefix, which is exactly why it was invoked by NOTHING until
      2026-09-08 — and on 2026-09-09 the same glob cost me the same gate a second
      time, when I composed "the linker gate suite" from `ls gate_link*.sh` and
      got eight. Seven of the nine run in `build.sh`; `gate_seam_asm_link.sh` and
      `gate_link_kernel.sh` are on-demand for stated reasons (see `build.sh`).
      ⚠ **THE TWO CONSTRAINTS, SOLVED 2026-09-09 (slices 19–23). This line has been
      revised three times as the measurements came in; this is the settled version.**
      ★ **TIME is driven by RELOCATIONS** — k≈2.0; one relocation links in 18.5 s,
      ninety-five in 1107 s.
      ★ **MEMORY is driven by the `incbin`'d DATA, SUPERLINEARLY — k≈1.67 and
      rising** (per-byte cost quadruples across one decade of blob size).
      **It predicts the recorded 12.4 GB**: extrapolating gives 16.0 GB, within
      1.29×, where a code-shaped model was 18× short.
      ⇒ **The constraint that binds as the KERNEL grows is the EMBEDDED IMAGE, not
      the code: twice the LA image costs ~3× the link memory, not 2×.**
      Excluded **as the cause of the superlinearity** by measurement: object size,
      relocation count/type, section count, symbol count, the `--script` path, and
      the load address (34 MB identical at `0x1000`/`0x100000`/`0x400000`).
      ⚠ **"Excluded" means NOT THE CAUSE — it does not mean FREE**, and an earlier
      version of this line read as if it did. Slice 23 ran the opposite fixture
      (grow relocations, hold the blob near zero) and measured **k = 0.69 overall,
      worst pairwise 1.08** against the blob axis's 1.52/1.68/1.81: relocations
      cost roughly **0.7 MB of RSS each** but scale at worst LINEARLY. **Both axes
      cost; only the blob axis is superlinear** — which is why it dominates at
      kernel scale, where `boot.o` is ~90% one `incbin`'d image with few
      relocations. See `LINKER.md` slices 19–23.
      ⚠ Bounds: four points over one decade with a rising local exponent — order
      and shape, not a fitted constant. Slice 23's decomposition is arithmetic
      across two fixtures, not a single-axis measurement, and says so.
      ⚠ **The canonical copy on `kernel-k1` still reads `[ ]` — unstarted.** That
      is stale by eighteen slices and by the kernel-seam result. Recorded on
      `~/logos-status.md` rather than edited there, per the cross-track rule.
      - [x] **slice 1 — the READER** (`link.la`, `ed4f284`). Parses a real
        `nasm -f elf64` object: section headers, symbol table, relocations. The
        project's first **recognition** tool — every LA tool before it only ever
        generated bytes. Gated against `readelf` (values read off it at gate
        time), plus two negative gates (ET_EXEC and non-ELF must be refused).
      - [x] **slice 2 — CROSS-OBJECT RESOLUTION** (`link_layout.la`, `c20d1e7`).
        A symbol defined in one object and referenced from another resolves —
        the threshold that makes this a linker rather than a reader. Layout
        adopts ld's policy so **ld's own addresses are the witness**, read from
        `nm` at gate time: `_start` 0x401000, `greet` 0x401010 (aligned up from
        0x40100e), `.rodata` 0x402000. Negative gate: an unresolved symbol must
        HALT naming it, never link as 0.
      - [x] **slice 3 — RELOCATIONS APPLIED** (`link_reloc.la`, `8f13884`).
        `R_X86_64_PC32` and `R_X86_64_64` both patched **byte-identical to ld**.
        Byte-identity is legitimate *here* though slices 1-2 refused it: a
        relocated instruction is DETERMINED by its addresses, where a whole file
        carries ld's own choices. The 2-byte alignment gap stays a choice
        (ours `90 90`, ld's `66 90`) and the gate says so rather than hiding it.
      - [x] **slice 4 — ELF EMISSION, and the OS runs it** (`7094101`). Two
        objects in, one `ET_EXEC` out; it prints `I AM THAT I AM`, exit 0,
        identical to ld's binary from the same inputs. **The proof is not a
        diff — the gate executes it** and compares stdout and exit code (the
        `asmelf.la` standard; a binary can diff correctly and still segfault).
        Two `PT_LOAD` segments on purpose — one RWX would be simpler and would
        still run, but **W^X** is a property the kernel enforces on itself
        (K4c), so the gate asserts an R+X segment exists and no RWE one does.
        Also asserts the loader's rule `p_offset ≡ p_vaddr (mod page)`, which
        is why the file carries padding it does not obviously need.
      - [x] **duplicate definitions refused** (`9ef6056`) — ld's "multiple
        definition". `LOOKUP` took the first match, so two objects defining the
        same global linked silently and one won by input order; the program
        then calls the wrong copy, presenting as wrong behaviour rather than a
        link error. Refused before anything is written, and the gate asserts no
        output survives a refusal.
      - [x] **`.data` and `.bss`** (`5fb0b5f`, `5968a94`) — three and then four
        section kinds, per-segment permissions (`.text` R+X, `.rodata` R,
        `.data`/`.bss` R+W, never R+W+X), and `p_memsz > p_filesz` for `.bss`
        with no file space spent. `.data` was the first genuinely writable
        segment, which is what made the W^X assertion mean anything: before it,
        "no RWE" passed in a world where RWE was unreachable.
      - [x] **N objects** (`8a933dc`) — a manifest, `link_inputs.txt`, one path
        per line; manifest order IS link order. A third object needed no code
        change and landed exactly where `ld` put it. `MAIN` went from thirteen
        binders to six, every one derived from the object list.
      - [x] **beyond: real gcc objects — STALE AS WRITTEN, re-measured 2026-09-09.**
        Every element this item named is done, and each was checked by RUNNING it
        rather than by reading the code:
        • `.eh_frame` + `.note.gnu.property` are **NOT refused** — `link.la` reads
          all 12 sections of a `gcc -c -nostdlib` object, matching `readelf`
          exactly, and `link_reloc.la` **links it and the output RUNS (exit 0)**.
        • `R_X86_64_32` — measured present in a gcc object alongside `_64` and
          `_PC32`; all three link and the result runs.
        • `R_X86_64_32S` — handled, `link_reloc.la:116-119`, which documents why
          32 vs 32S differ and that gcc emits 32S for static data addressing.
        • the **linker script** exists and is gated: `link_script.la` (28 KB),
          `gate_link_script.sh` — *"the layout comes from a LINKER SCRIPT, and
          `ld -T` on the SAME FILE is the witness."*
        ⚠ **Left as a checked box rather than deleted**, so the next reader can see
        what was claimed open and what retired it. This was the SIXTH stale record
        found on 2026-09-09 — and the only one inside Track B's own territory.
- [ ] **LA-native debugger** — the system inspecting its own execution. Deep
      closure: the system observing itself (today: `qemu -d int` + foreign tools).
- [~] **LA build orchestrator (`buildla.la`) — FIRST REAL SLICE DONE (2026-07-16).**
      `build.sh` is bash: a foreign shell script deciding what a sovereign,
      self-hosting OS builds and whether it passed. **It was IMPOSSIBLE until the
      VM gained `execv`+`dup2` (`05ed1fe`)** — `execve` took no argv (so LA could
      not run `./tiny_host kernel.la`) and without `dup2` a forked child's stdout
      went to the parent's, so LA could not CAPTURE what a step printed, and
      build.sh's checks are **274 greps over captured stdout**. Now the whole
      cycle is expressible: *fork → `dup2` the child's stdout into a file → `execv`
      CMD ARGS → `waitpid` → `read_file` → check*. `HASSUB` is the grep.
      Verified on **48 real stages** — the whole **autopoiesis stack** (kernel
      speaks the Word · self-repair · self-modification · self-programming ·
      self-optimization · runtime self-verification · self-documentation), the
      **toolchain** (ELF emitter · assembler · the LA-native toolchain emitting a
      binary), the **spec pipeline** that builds every module spec-first
      (metadebug · specpipe · primitives · κ · the three laws · AATC · SWC ·
      glyph-DAG · PSC\* · TopoEmbed · pragmatics · deixis · strutil · evdev), the
      **module system + IPC** (import isolation · the typed bus · capability
      gating · the sealed monoglyph), the **compositor** (Theourgia 1·3·4·5·6·7·8
      — surfaces, framebuffer bridge, evdev decode, session reducer, poll
      multiplexing, multiplexed session, text), and the **trimodal language layer**
      (visual: sigil · acoustic: phonym, goertzel, phonsem · computational:
      metaglyph, denote, monosemy, onf, topoderive, cob, archroot) — **BUILD
      GREEN**. Three of them are **negative gates**, not happy paths: the type
      checker **REJECTING** an ill-typed module, capability gating **DENYING** a
      foreign realm, and archroot's **"the chain does NOT generate the nine."**
      The RED path is verified too: a step
      whose marker never appears gives **BUILD RED, exit 1**, with the other steps
      still running and reporting (a build tool that cannot fail is worthless, and
      one failure must not mask the rest).
      *What it closes:* the **ORCHESTRATION** logic — deciding what to run, running
      it, capturing it, judging it, failing the build. In LA, on the VM, no shell.
      *What it does NOT close:* the **TOOLS**. Driving `./tiny_host` still runs the
      C host; build.sh also invokes gcc, **nasm (46×)**, ld, qemu, python3 — each
      its OWN seam (assembler `[~]`, linker `[ ]`, emulator `[!]`). **"The build is
      orchestrated by LA" must never come to mean "no foreign tools in the build."**
      **A SECOND KIND OF GATE — cross-engine `b_τ ≡ f_τ` (`c7e1afd`).** build.sh's
      other big check is not a grep but an **equality**: `[ "$H" = "$V" ]` — the
      same program must print the **same bytes** on the C host and the native VM.
      The two engines are **each other's oracle**. `XSTEP` adds it (**52 stages =
      48 marker + 4 cross-engine**). Agreement alone is **not** a pass (two engines
      can be identically wrong), so a step passes iff the host output carries the
      marker **and** the engines agree.
      *★ It must not run `./logos_secd`* — that VM loads its program from the one
      fixed path `logos_program.bin`, which **during a build IS the orchestrator**:
      running it forks the build into itself (a real fork bomb — measured at
      148,121 processes). The program is given its **own vessel** instead —
      `codegen → logos_embed.bin → bundle.la → logos_app` (Albedo Stage 5), which
      carries its stream embedded and never reads `logos_program.bin`. Two verified
      safety properties: codegen **displaces** the orchestrator's stream from
      `logos_program.bin`, and the bundle is **checked before it is run**, so a
      failed bundle can never fall back into the build.
      **A THIRD KIND OF GATE — the EXIT CODE (`34c93b1`).** Marker asks *did it
      say the right thing*; cross-engine asks *do both engines say the same
      thing*; neither asks what the loud-failure discipline turns on: **did it
      FAIL, correctly, and say why?** `GSTEP` asserts an **exact exit code AND the
      specific diagnostic** (then **55 stages = 48 marker + 4 cross-engine + 3 guard**).
      **A FOURTH SLICE — the LANGUAGE CORE (`64 stages`).** The 48 marker stages
      began at the autopoiesis stack; the built-in primitives `build.sh` verifies
      *first* (28–215) — `concat`, `str_tail`, `str_head`, `str_eq`, the `Z`
      combinator, native integers (`FACT(5)` via `Z`), `read_file`/`write_file`
      and their round-trip — were not yet under the orchestrator. Nine of them are
      now, as marker stages whose **fixtures buildla GENs to `/tmp` itself** (a
      `FIX` list folded by `GENALL`, the marker-side twin of the guard block's
      GEN preamble). Each marker is the **full distinctive output**; `str_tail` /
      `str_head`-of-empty are **bracketed** (`[ello]` / `[]`) so a no-op bug
      cannot satisfy a substring (`HASSUB`) gate — the four whose honest gate is
      *exact* stdout or *byte* equality (`str_head`→"h", `str_eq`→"equal", the
      `chr`/`ord` multiline, the NUL-byte survival) are deferred rather than
      fudged into a weak marker; they want an exact-stdout gate kind, not a
      marker. Verified **BUILD GREEN, 64 stages = 57 marker + 4 cross-engine + 3
      guard**, run as its **own vessel under a distinct filename** (`logos_build`,
      not `logos_app`) so the XSTEP stages, which bundle+run a fresh `logos_app`,
      don't hit `ETXTBSY` writing the orchestrator's own live executable.
      **A FIFTH SLICE — the NAMESPACE gate (`65 stages`, `USTAGE`).** build.sh's
      init test runs a program **as PID 1 in an unprivileged PID namespace**
      (`unshare -rpf --mount-proc`) and checks **orphan reaping via reparenting**:
      a child forks a grandchild then exits, orphaning it; reparented to PID 1 it
      is reaped by the same `reap` loop — exactly **2 reaps**. Two wrinkles beyond
      a marker step, both handled: **(1)** it needs a real PID namespace, which
      build.sh **skips gracefully** where unprivileged userns is unavailable — so
      `USTAGE` **probes first** (`unshare … /bin/true`, `RUN2` rc 0?) and reports
      `PASS (skipped)` rather than turning a skippable environment into BUILD RED;
      **(2)** the program must run **as PID 1**, so it is given its **own vessel**
      exactly as a cross-engine step is (`codegen → logos_embed.bin → bundle.la →
      logos_app`), never `./logos_secd` (the fork-bomb hazard) — then `unshare …
      ./logos_app` runs the bundle as init, gated on `reaped 2`. Same two safety
      properties as XSTEP (codegen displaces the orchestrator's stream; the bundle
      is checked before it is run). Verified **BUILD GREEN, 65 stages = 57 marker
      + 4 cross-engine + 3 guard + 1 namespace**.
      **A SIXTH SLICE — the QEMU gate (`66 stages`, `QSTAGE`).** build.sh's kernel
      gates boot a real kernel ELF in QEMU and assert the Word on the serial line
      + a clean `isa-debug-exit` code. **QEMU is foreign (`[!]`)** — like nasm / ld
      / gcc / tiny_host — so buildla **orchestrates** it (probe → build the ELF →
      boot → judge marker + exit code) without pretending to replace it. **K1**:
      the LA image wrapped with the boot stub + IDT boots on bare metal, speaks
      **"I AM THAT I AM" over COM1**, and exits **33** = `(0x10<<1)|1` (the handler
      writes isa-debug-exit `0x10` on the image's own `exit(0)`, so the SAME binary
      runs on host and metal — `b_τ ≡ f_τ` carried onto the hardware); `timeout 30`
      bounds a hang (a K1 CPU fault triple-faults; `-no-reboot` → QEMU exits non-33
      → FAIL). ★ The probe must be **safe**: USTAGE could `execv` `/usr/bin/unshare`
      (always present, only the *capability* denied), but qemu may be genuinely
      **absent**, and `execv`-ing a missing binary in a forked child returns
      `-errno` and *falls through* — the child would continue AS the orchestrator (a
      fork bomb). So `QSTAGE` probes with **`stat()`** (no fork, no execv): a
      `-errno` means qemu isn't at its canonical path → `PASS (skipped)`. Verified
      **BUILD GREEN, 66 stages = 57 marker + 4 cross-engine + 3 guard + 1 namespace
      + 1 QEMU**. *Honest scope:* the kernel ELF is built by the foreign nasm/ld
      toolchain (`kernel/build_k2.sh`, the assembler/linker seam) — buildla drives
      it, as it drives tiny_host; the LA contribution is the gate.
      **A SEVENTH SLICE — QEMU K2, the fault IDT (`67 stages`, `K2STAGE`).** K1
      proved the kernel boots and speaks; **K2 proves it FAILS LOUDLY at ring 0** —
      the guard-step discipline one privilege level down, enforced by the CPU.
      `kernel_fault.elf` (the `ud2` variant `build_k2.sh` builds ALONGSIDE
      `kernel.elf`) executes an undefined instruction; vector 6 (`#UD`) traps into
      the IDT, `isr6` writes **"EXCEPTION 06 …"** to COM1 and exits **35**
      (isa-debug-exit FAIL — ≠ 33, ≠ a silent triple-fault+reboot). So a CPU fault
      **names itself and halts** — `b_τ ≡ f_τ` at ring 0. Same SAFE `stat()` probe
      as K1. It does **not rebuild**: `kernel_fault.elf` is the shared prerequisite
      QSTAGE's `build_k2.sh` already produced, and buildla's eager left-to-right
      conjunction runs QSTAGE (`e`) before K2STAGE (`f`) — exactly as build.sh runs
      `build_k2.sh` ONCE and then both `gate_k1.sh` and `gate_k2.sh`. Verified
      **BUILD GREEN, 67 stages = 57 marker + 4 cross-engine + 3 guard + 1 namespace
      + 2 QEMU (K1 boots+speaks, K2 faults loudly)**.
      **AN EIGHTH SLICE — QEMU K3b, the PMM on the metal (`68 stages`, `K3STAGE`).**
      K1/K2 proved boot + loud faults; K3b proves the physical memory manager reads
      the LOADER's **real** multiboot map (not a synthetic string) via the `peek()`
      runtime builtin: `kernel_pmm.elf` prints **"K3B ARENA 1048576"** (largest
      usable-RAM arena base = `0x100000`) and **"K3B FRAME 1048576"** (first frame
      allocated = the same base), then exits 33 — two markers AND the exit code, so
      a wrong map (right rc, wrong base) still FAILs. ★ **Fast by design — it GATES
      a pre-built ELF, it does NOT drive the build.** Unlike K1/K2 (whose
      `build_k2.sh` is seconds), `kernel_pmm.elf`'s build (`kernel/build_k3b.sh`)
      recompiles `native_codegen3` under tiny_host — **~16 min** (measured 962 s
      under load) — squarely the foreign-toolchain seam (item c). Driving it inline
      would triple buildla's wall-time, so the ELF is built **out of band** (as
      build.sh does before its gate) and buildla gates whatever is present: qemu
      absent → skip; ELF not pre-built → skip (naming `kernel/build_k3b.sh`); else
      boot + judge. K3STAGE **isolate-verified** on the VM (real boot → both markers
      + exit 33 → PASS) + codegen-clean; it is an independent leaf (no ordering
      dependency), so **68 stages = 57 marker + 4 cross-engine + 3 guard + 1
      namespace + 3 QEMU**.
      **A NINTH SLICE — QEMU K4b, paging wired to the metal (`69 stages`,
      `K4STAGE`).** K3b proved the PMM reads the loader's **real** multiboot map;
      K4b proves the language **BUILDS a real page table over that memory** — the
      write-half of paging on the metal. `kernel_paging.elf` allocates a real
      physical frame from the K3 PMM (**"K4B FRAME 1048576"** = `0x100000`, the
      arena base), then BUILDS a K4a page-table entry *in that real frame* via the
      `poke` runtime builtin and reads it back via `peek`, **byte-identical to the
      K4a host==native-assembled value**: **"K4B PTELO 2097155"** (`PTE_LO(0x200000,
      P|W) = 0x200000|3`) and **"K4B PTEHI 2147483648"** (the NX bit, high32 bit31),
      then clean exit **33** — three value markers AND the exit code, so a wrong
      poke/peek (right rc, wrong value) still FAILs. `b_τ ≡ f_τ` carried onto the
      hardware: the poked-and-read PTE equals the one K4a assembles identically on
      host and native VM. Same **fast-by-design + SAFE `stat()` probe** as K3STAGE —
      it GATES the pre-built ELF (`kernel/build_k4b.sh`, out of band), never drives
      the build; qemu absent → skip, ELF not pre-built → skip (naming the build
      script), else boot + judge. An independent leaf, no ordering dependency.
      K4STAGE **isolate-verified** (direct QEMU boot → all three markers + exit 33 →
      PASS) then full **BUILD GREEN, 69 stages = 57 marker + 4 cross-engine + 3
      guard + 1 namespace + 4 QEMU (K1 boots+speaks, K2 faults loudly, K3b PMM map,
      K4b paging on the metal)**.
      **A TENTH SLICE — QEMU K4c, W^X + NX ENFORCEMENT on the metal (`71 stages`,
      `K4CWXSTAGE` + `K4CNXSTAGE`).** K4b proved paging *translates* (build a PTE,
      read it back); K4c proves it *protects* — **the guard-step discipline enforced
      by the CPU, one privilege level down**, the metal twin of the three guard
      steps and K2's #UD. Both are exit-**35** fault gates (a page-protection #PF,
      `EXCEPTION 0e`, diagnosed by K2's IDT), not the clean 33: **W^X**
      (`kernel_wx.elf`) maps a high page READ-ONLY (`K4C FRAME 1048576` +
      `K4C WX READ 171` = sentinel read back through it), then a ring-0 WRITE faults
      because **CR0.WP** is armed; **NX** (`kernel_nx.elf`, the execute-twin) maps a
      high page NO-EXECUTE over a frame holding a lone `ret`
      (`K4C NX FRAME 1048576` + `K4C NX ARMED 195` = the ret byte read back live),
      then a FETCH through it faults because **EFER.NXE** is armed — the `ret` never
      runs. ★ The NX gate carries a **NEGATIVE marker**: `K4C NX RET` must **NOT**
      appear (it prints only if `exec_at` RETURNED, i.e. NX was *not* enforced), so
      the gate is `code=35 AND FRAME AND ARMED AND "EXCEPTION 0e" AND NOT("K4C NX
      RET")` — a regression disarming EFER.NXE fails on two counts (RET printed,
      exit 33). This added a **`NOT`** combinator (`la b. b(FALSE)(TRUE)`), the first
      negated `HASSUB` in the orchestrator. Same fast-by-design + SAFE `stat()`
      probe as K3b/K4b — both GATE pre-built ELFs (`kernel/build_k4c_wx.sh` /
      `build_k4c_nx.sh`, out of band), never drive the build. Isolate-verified (a
      scratch MAIN running just the two K4c stages → both PASS, codegen-clean, the
      `NOT` gate correct) then full **BUILD GREEN, 71 stages = 57 marker + 4
      cross-engine + 3 guard + 1 namespace + 6 QEMU (K1 boots+speaks · K2 #UD faults
      · K3b PMM map · K4b paging built · K4c-wx W^X-write faults · K4c-nx NX-fetch
      faults)**. So paging on the metal is now proven **both ways** — translation
      (K4b) and protection (K4c).
      **AN ELEVENTH SLICE — QEMU K5, the timer IRQ + PREEMPTION on the metal
      (`73 stages`, `K5STAGE` + `K5B2STAGE`).** K4 proved paging; K5 proves the
      kernel can be **interrupted** and then **scheduled** — the substrate every
      preemptive OS stands on. **K5a** (`kernel_timer.elf`): the boot stub remaps
      the PIC, programs the PIT to ~100 Hz, points IDT[0x20] at `timer_isr` and
      `sti`s; the LA image spins reading a tick counter via `peek()` until an
      asynchronous IRQ0 fires — the ISR bumps it, the reduction resumes intact and
      reads **"K5 TICKS <n>"** with n≥1, clean exit 33. ★ A **NEGATIVE gate**:
      `HASSUB("K5 TICKS ") AND NOT("K5 TICKS 0")` — not merely that the line
      printed, but that the timer *actually fired* (a dead PIC/PIT/IDT/sti leaves
      it 0), so it refuses a dead timer. **K5b.2** (`kernel_preempt.elf`, boot
      `-dK5_TIMER -dK5B2`): two workers that **never call `yield()`** are
      nonetheless **INTERLEAVED** because IRQ0 sets the LA runtime's `YIELD_PENDING`
      byte and `rt_apply`'s safe point context-switches between reductions — proof
      of *preemption*, not just interrupt capability. The gate is the interleaving:
      `HASSUB("A\nB") AND HASSUB("B\nA")` — **both** transition directions present ⇒
      ≥3 runs (`ABABABAB`) ⇒ a worker was preempted mid-block; a non-preemptive
      2-run block (`AAAABBBB`) has only one direction and **FAILs** — plus `"done"`
      and clean exit 33 (needs `-m 1024` so the high MAIN + task stacks map).
      ★ **A real source bug was found and fixed en route:** `kernel/timer.asm`'s
      hard-coded `YIELD_PENDING_ABS` (the rt data slot the ISR pokes) had **drifted**
      from `native_codegen3_rt.asm`'s actual layout (`0x4012e5` → the current
      `0x4012ee`, off by 9 bytes); `build_k5b2.sh`'s drift guard **correctly refused
      to build** a preempt ELF that would poke the wrong byte and never preempt.
      Corrected the equ, rebuilt, and the ELF now interleaves 8 runs. Both K5 stages
      GATE pre-built ELFs (`kernel/build_k5a.sh` / `build_k5b2.sh`, out of band),
      never drive the build — same SAFE `stat()` discipline. Isolate-verified
      (scratch MAIN → both PASS, codegen-clean) then full **BUILD GREEN, 73 stages =
      57 marker + 4 cross-engine + 3 guard + 1 namespace + 8 QEMU (K1 boots · K2 #UD
      faults · K3b PMM · K4b paging · K4c-wx/nx W^X+NX enforce · K5a timer fires ·
      K5b.2 preempts)**.
      **A TWELFTH SLICE — K5b.1, the COOPERATIVE scheduler in the LA-native runtime
      (`75 stages`, `K5B1STAGE` + `K5B1BSTAGE`).** K5b.2's *preemption* stands on a
      userspace foundation: `native_codegen3`'s spawn/yield green-thread runtime and
      its GC's awareness of *suspended* tasks. K5b.1 gates that foundation. These are
      **not QEMU** (no ring 0) — they RUN a native binary the LA-native backend
      emitted, which is exactly the ORCHESTRATION boundary the QEMU stages already
      hold: the foreign toolchain (`tiny_host` + `native_codegen3`) BUILDS the binary
      **out of band** (`kernel/build_k5b1.sh`; the ~78s compile is *not* driven
      inline, as K3b/K4/K5 avoid), buildla RUNS + JUDGES it. **K5b.1a**
      (`native_pingpong.bin`): two workers round-robin via `yield()`, interleaving
      exactly `A B A B A B` then `done` — each worker's loop counter + mid-loop
      continuation preserved across a REAL context switch on its own saved stack; the
      whole exact interleave is the marker, clean exit 0. **K5b.1b**
      (`native_gc.bin`): task A holds a canary live across a yield; task B churns
      ~400 MB, forcing the periodic mark-sweep to fire *while A is suspended* —
      `rt_gc`'s per-task root scan (every runnable task's saved regs +
      `[saved_rsp, stkbase)`) marks it, so it is byte-intact on resume (`SURVIVED` +
      `B-churned`); the prior rt_gc, scanning only the current task, swept it — the
      regression this gate guards. Both compile to the SHARED `native_codegen3_out`,
      so `build_k5b1.sh` copies each to a DISTINCT stable name buildla can gate.
      SAFE: running these binaries never touches `logos_program.bin` or `logos_secd`
      (no fork-bomb, no stream clobber). New out-of-band `.bin` artifacts are
      gitignored (only the `.la`/`.sh` source is committed), as the kernel ELFs are.
      Isolate-verified (scratch MAIN → both PASS, codegen-clean) then full **BUILD
      GREEN, 75 stages = 57 marker + 4 cross-engine + 3 guard + 1 namespace + 8 QEMU
      + 2 native-task**. So all of K5 (timer capability · preemption on the metal ·
      the cooperative runtime + GC-safe suspension beneath it) is now orchestrated in
      LA.
      **A THIRTEENTH SLICE — K6, RING 3 on the metal: user mode, syscalls, IPC
      (`81 stages`, six slices via a new `QGATE` helper).** K5 proved the kernel
      *schedules*; K6 proves it enforces the **privilege boundary** — a payload at
      CPL 3 that enters the kernel only through `syscall`/`sysret`, and the LogosIPC
      "nervous system" re-homed onto kernel-held channels between ring-3 tasks. Six
      exit-33 QEMU gates on pre-built ELFs (all boot-tested green first): **K6a** —
      ring-3 user mode (`K6A CPL=3`: GDT/TSS(RSP0)/iretq-to-ring3/syscall-sysret/
      user-page); **K6b** — the *real* `kernel.la` image speaks the Word at ring 3
      (`I AM THAT I AM`, the SAME image that runs at ring 0 under K1..K5); **K6c.1**
      — the kernel IPC service (`K6C t7 IAM`: a typed message send/recv'd across the
      boundary); **K6c.2** — two ring-3 tasks + a real kernel context switch (`B got
      IAM` **AND** `A got YOU` — full save/restore); **K6c.3a** — a compiled LA
      process does IPC (`K6C3 IPC OK`, `ipc_kernel.la`'s `send(0)`/`recv(0)`, now
      `chan_send(0)`/`chan_recv(0)`);
      **K6c.3b MILESTONE** — two ring-3 LA tasks exchange a **typed** message (`B rx
      type=greet` **AND** `B rx body=HELLO`, `ENCODE`d greet/HELLO decoded by the
      peer). ★ Rather than six more lambda layers, this introduced a **parameterised
      QEMU-gate helper `QGATE(elf)(cmd)(code)(chk)(label)`** — the SAFE `stat()`
      probe + `RUN2` + `exit==code AND chk(out)`, where `chk` is a *predicate* on the
      output so a slice can demand ONE marker or (the two round-trip slices) BOTH; the
      six become a flat `K6ALL` table wired into MAIN as a single var. The K1..K5
      stages keep their bespoke glyphs (exit-35 fault gates + the negative K5a/K5b.2
      markers `QGATE` doesn't model). Isolate-verified (scratch → all six PASS,
      codegen-clean, a mis-nested paren caught by a code-paren-balance check *before*
      the codegen) then full **BUILD GREEN, 81 stages = 57 marker + 4 cross-engine +
      3 guard + 1 namespace + 8 QEMU + 2 native-task + 6 ring-3 (K6)**.
      **A FOURTEENTH SLICE — K7, the SOVEREIGN BOOTLOADER: LogOS boots ITSELF
      (`83 stages`, two slices).** K1..K6 booted via QEMU's `-kernel` — a *foreign*
      loader placing the image. K7 closes that last seam: LogOS's OWN 512-byte MBR +
      stage-2 loader, off a **raw disk image** (`-drive if=ide`, NOT `-kernel`), with
      no GRUB and no multiboot loader. **K7a** — the sovereign boot sector: the MBR
      ran in real mode, built a GDT, entered 32-bit protected mode (`K7 real` +
      `K7 pmode`), exit 33. **K7b MILESTONE** — the whole chain: MBR (`K7 real`) →
      reads stage 2 off disk (`K7 stage2`) → A20+GDT+protected mode (`K7 pmode`) →
      ATA-PIO-loads the kernel's segments and hands off (`K7 handoff`) → the handed-off
      kernel brings up long mode + the syscall substrate and the LA image speaks
      `I AM THAT I AM`, exit 33. The gate demands **all five** stage-markers, so a
      chain that fell over anywhere still FAILs. `QGATE` served this unchanged — the
      disk-image path took the `stat()`/skip slot, the `-drive` command the `cmd`
      slot; the images are built out of band (`kernel/build_k7a.sh` / `build_k7b.sh`)
      and gitignored like the ELFs. Isolate-verified (scratch → both PASS,
      codegen-clean; two mis-nested parens — one in `K7ALL`, one in the 16-var AND
      fold — both caught by the code-paren-balance check *before* codegen) then full
      **BUILD GREEN, 83 stages = 57 marker + 4 cross-engine + 3 guard + 1 namespace +
      8 QEMU + 2 native-task + 6 ring-3 + 2 sovereign-boot**. **So the entire
      sovereign kernel K1..K7 — boot, faults, PMM, paging (translate + protect),
      timer, preemption, ring-3 user mode + IPC, and now LogOS booting ITSELF off its
      own disk — is orchestrated in Lingua Adamica, on the VM, no shell.**
      **A FIFTEENTH SLICE — cross-engine FILE byte-identity (`85 stages`, a new
      `XFSTEP` kind).** The `XSTEP` cross-engine gate compares **stdout** (`b_τ ≡
      f_τ` over what a program *prints*). build.sh's *other* half of cross-engine
      identity is `cmp -s canvas.ppm /tmp/canvas_host.ppm` — the same generator must
      emit a **byte-identical FILE** on the C host and the native VM. `XFSTEP` is that
      gate: run the target under `tiny_host` (it writes `outf`) and SAVE `outf`; then
      codegen+bundle the target into `logos_app` (**never `./logos_secd`** — the fork
      bomb; the bundle is the proven route `XSTEP` already uses, and the write to
      `logos_program.bin` mid-run is the documented-safe direction) and run
      `logos_app` (it rewrites `outf`, now the VM's version); pass iff the saved host
      file **`str_eq`s** the VM file (byte-exact + binary-safe — it *is* `cmp -s`)
      **AND** the host file carries a header `mark`, so two empty or
      identically-broken files can't fake a pass (the marker-AND-equality discipline
      `XSTEP` holds). Two PPM rasters from **different** generators — the surface
      compositor (`theourgia.la` → `canvas.ppm`) and the text renderer
      (`theourgia_text.la` → `text.ppm`), both gated on `P6`. Green AND **red both
      verified** — a scratch with a marker absent from the file printed
      `FAIL host!=VM`, so the gate is not vacuous. Verified full **BUILD GREEN, 85
      stages = 57 marker + 4 cross-engine (stdout) + 3 guard + 1 namespace + 8 QEMU +
      2 native-task + 6 ring-3 + 2 sovereign-boot + 2 cross-engine (FILES)**. *Honest
      scope:* the WAV (`phonym.la`) and the module-composed session/mux rasters emit
      identically too, but each host run + bundle is minutes, so they stay out of the
      hot path.
      **A SIXTEENTH SLICE — VM loud-failure guards (`89 stages`, a new `GVSTEP`
      kind).** The three `GSTEP` guards run on the C **host** (`tiny_host`) — its
      diagnostics. But the OS runs on the native SECD **VM**, and build.sh regression-
      tests a whole `secd:` guard set so no malformed input is a SILENT path on that
      engine (a disarmed guard = a silent exit 0, or a SIGSEGV walking unmapped
      memory). Those must run **on the VM** — which buildla cannot do via
      `./logos_secd` (the fork bomb). So `GVSTEP` gives each broken program its own
      vessel exactly as the cross-engine steps do: GEN it → codegen → bundle →
      `logos_app`, then `RUN2` it and assert a **non-zero exit (1) AND the specific
      `secd:` diagnostic** (RUN2 dup2s the capture fd onto both stdout and stderr, so
      the stderr diagnostic is caught). Four guards: **unbound variable**
      (`undefined_glyph_xyz`), **apply a non-function** (`"hello"("world")`), **chr
      out of range** (`chr("300")`), **argument is not a string** (`str_len(5)` — an
      INT where a descriptor is expected, which would otherwise SIGSEGV). Each
      **parses + compiles fine** (codegen is syntactic) and fails at RUN time —
      exactly where the guard must fire; the VM's `chr`/`argument-is-not-a-string`
      guards are the sovereign-engine twins of the host `chr`/`str_to_int` guards
      already covered. Green AND **red both verified** — a scratch feeding a program
      that does NOT halt (`print("ok")`, exit 0) printed `FAIL vm RED does-not-halt`.
      Verified full **BUILD GREEN, 89 stages = 57 marker + 4 cross-engine (stdout) + 3
      host-guard + 4 VM-guard + 1 namespace + 8 QEMU + 2 native-task + 6 ring-3 + 2
      sovereign-boot + 2 cross-engine (FILES)**. *Honest scope:* build.sh's
      poll-cap / program-too-large / malformed-stream guards need a 500-fd literal or
      a raw/truncated stream (they test the generic LOADER a bundle bypasses), so they
      stay in build.sh's harness.
      **A SEVENTEENTH SLICE — the TOOLCHAIN itself (`91 stages`, `elf.la` host==VM +
      the `native_codegen3` differential).** The deepest category: stages that drive
      the LA-native toolchain buildla is built on. Each was **audited** first —
      `native_codegen3.la` only writes `native_codegen3_out` (a NEW file), never
      `logos_program.bin`/`logos_secd`, so no fork bomb / no stream clobber. Two
      added: **(1)** `elf.la` (Albedo Stage 1, the hand-written LA ELF assembler)
      emits a native 171-byte ELF `logos_native` by pure generation — added to the
      `XFSTEP` set (marker `ELF`), proving it is **byte-identical host==VM** (the
      assembler is deterministic across the C host and the sovereign VM). **(2)** a
      new `NDSTEP` kind — the LA-native BACKEND (`native_codegen3.la`, Albedo Stage 3)
      lowers a program to a standalone native binary, and its stdout must equal
      `tiny_host`'s on the same program (`b_τ ≡ f_τ` for the native compiler, the
      backend and the interpreter each other's oracle). It STAGEs the target →
      `native_input.la`, drives `tiny_host native_codegen3.la` **inline** (~18s — the
      compile IS the toolchain step under test), gates the compile on its
      `emitted native_codegen3_out` line (a stale binary can't sneak through), then
      runs the emitted binary and the host and asserts byte-equal stdout + marker;
      the module-importer `greetapp.la` compiles native==host (`module-importer`).
      Green AND **red both verified** (a wrong marker → `FAIL native!=host`; a bug
      found + fixed en route — `RUN2` returns the *exit code*, `RUN` returns the
      *output*, so the native side must use `RUN`). Verified full **BUILD GREEN, 91
      stages = 57 marker + 4 cross-engine (stdout) + 3 host-guard + 4 VM-guard + 1
      namespace + 8 QEMU + 2 native-task + 6 ring-3 + 2 sovereign-boot + 3
      cross-engine (FILES, incl. the native ELF) + 1 native-backend differential**.
      *Honest scope:* the Albedo Stage-4 compiler==compiler / VM==VM fixed points
      regenerate the compiler and the VM themselves — driving them inside a running
      buildla would have it rewrite its own engine, so those stay in build.sh's
      harness (the deepest self-hosting checks, run once from the C-host seed). What
      remains of build.sh's 103 is now that irreducible seed core + the foreign-tool
      seams (nasm/ld/gcc/qemu) buildla ORCHESTRATES but does not replace.
      It unlocks the **`DEPTH(DEPTH)`** gate — whose whole content is that it must
      **not** terminate (`timeout`, rc 124), the deliberate exception in
      `primitives.la` — and opens build.sh's `secd:`/host guard regression set.
      Needed `RUN2`: the old `RUN` captured only **stdout** (diagnostics go to
      **stderr**) and **discarded** `waitpid`'s result (the code *is* the gate).
      *Verified:* `waitpid` returns the code **already decoded** (timeout→124,
      failing host→1, kernel→0), not a raw wait status.
      *★ Empty markers are allowed on a guard step*, deliberately unlike a marker
      step — the asymmetry is the point: a marker step's only discriminator is
      `HASSUB` and `""` matches everything (vacuous), whereas a guard step's is
      **exact code equality**, never vacuous. So the code is checked always, the
      marker only when given — which is what lets `DEPTH(DEPTH)`, whose output is
      empty by construction, be gated honestly rather than fudged.
      *Why `[~]`:* **68 of 103 stages.** What remains is **design- and cost-bound**,
      not typing: ~~(a) `unshare` gates~~ **DONE (`USTAGE`)**; ~~(b) QEMU~~ **K1+K2+K3b
      DONE (`QSTAGE`/`K2STAGE`/`K3STAGE`)**, K4–K7 remain (each a foreign-emulator boot
      of its own kernel variant); (c) stages driving the toolchain itself
      (`codegen.la`/`secd.la`) — the artifacts the orchestrator IS. Cross-engine is
      **cost-bound**: each XSTEP is a host run + codegen + bundle + VM run, so the
      four are cheap only because they are fast pure modules; extending to
      `sigil`/`phonym` would add serious wall-time to an ~11-minute build. Not `[x]`
      until it actually is.
- [ ] **LA-native test/verification harness** — the system testing itself in its
      own language (today: bash gates + QEMU).
- [!] **The emulator** — testing runs in QEMU (foreign). Closing it needs our own
      emulator, or testing only on real metal. Honest seam, **low priority**.

**Self-knowledge seams — the system knowing itself.**

- [~] **Self-documentation — STRUCTURAL INVENTORY DONE + gated (2026-07-16),
      `selfdoc.la`.** Every description of this system lives OUTSIDE it
      (CLAUDE.md, ROADMAP.md, the comments): hand-written, able to drift, none
      derived from the thing described — *this session caught exactly that drift
      once, a ROADMAP claiming "no memory operands" about an assembler that had
      them.* A description that **cannot** drift is one read off the form itself.
      The precedent is `aatc.la`'s `SENSE_SRC` (already derives an organ's facts
      from its source text); this carries it to the module's whole shape: every
      glyph, its arity, and the siblings it is built out of — **the dependency
      graph IS the etymology, recovered by reading the form**, exactly as
      `canon.la` requires of a monoglyph (`REN ≡ CANON(ETYM)`).
      **Autological**: run on itself it describes `DOC`/`ARITY`/`DEPS` — the very
      machinery that produced the account. A documenter that could not document
      itself would be heterological, ascribing to every other module a property it
      exempts itself from.
      *(The gate asserts SPECIFIC arities because an earlier version reported
      `arity 0` for everything — it sought the body at the first `.`, which lands
      INSIDE `la path.`. Its own output exposed it: `DOC` plainly takes a binder.)*
      *Honest scope — why `[~]`:* it reads **structure, not meaning**. It cannot
      know what a glyph is FOR; the prose in these headers is not derivable from
      the code and is not claimed to be. So it replaces the part of documentation
      that **drifts** (the structural inventory) and leaves the part that cannot
      be derived (intent) to a human. And it is textual, not a parse: `DEPS` is
      substring containment, so a name inside a longer identifier or a string
      literal is counted — a real over-approximation, named rather than hidden
      (a full parse via `parser.la` is the honest upgrade).
- [ ] **Self-description / introspection** — the RUNNING system reporting its own
      structure, state and capabilities from within: *"what am I made of?"*
      answered by itself, not by external docs.
- [ ] **Self-profiling** — measuring its own performance from within, and
      (autopoietic extension) using that to optimise itself.
- [~] **Self-metrics / self-history** — its own account of its own evolution. The
      **centropy ledger** (`aatc.la`) is the seed; extend it system-wide. The
      system that remembers its own becoming.

**Semantic / language-level closure — the autological deepening.**

- [x] **Denotational morphology — ALREADY DONE (`denote.la`).** *Recorded here
      because it is easy to re-open by mistake:* the linguistic-closure audit's
      #1 finding was that a compound's meaning was not a function of its parts'.
      `denote.la` CLOSED it — `MEANING` is the homomorphism, **compositional by
      construction** (`MEANING(M(a,b)) = ⟦M⟧(MEANING a)(MEANING b)`), and it
      **commutes with κ** on the documented rewrite (syntax-rewrite and
      semantic-reduction agree). Gated in `build.sh`, byte-identical host==VM.
      Not a frontier — a settled result.
- [x] **Self-verifying grammar — DONE + gated (2026-08-21), `grammar.la`.**
      Productions are first-class Scott-encoded data (`GT`/`GN`/`GSEQ`/`GALT`/
      `GSTAR`/`GEPS`), decomposable (`GDECOMP`) and executable (`MATCH`/`GPARSE`),
      so the grammar no longer fails its own `DECOMP` standard. Differential
      accept/reject against the real parser over an 8-case corpus:
      `[A1 A2 A3 A4 R1 R2 R3 R4] = TTTTTTTT`, gated host==VM. RED path proven —
      reverting one production to `ident+` yields `TTFFTTTT`. **Bounded: L1+L2.
      Full self-parse remains a stretch goal and is still open.**
- [x] **The operators as glyphs — DONE + gated (2026-08-20/21), `metaglyph.la`.**
      `∂δγρ𝔄` are no longer hardcoded dispatch: each is a κ-node decomposition —
      `∂ = ▷(VOID,RELATION)`, `δ = ⊂(FORM,DEPTH)`, `γ = ⊗(BECOMING,FORM)`,
      `ρ = ↻(RECOGNITION)`, `𝔄 = ⊗(LOVE,BEING)` — and they compose as data
      (`OPERATE-ON ⊗(∂,δ)`). Gated host==VM. ★ **ρ ≡ SR_ABOUT is a DISCOVERED
      IDENTITY**, intended, not a collision: recognition-of-self and
      self-description reduce to one κ-node. ★ **Honest bound: that identity is
      structurally enforced, NOT gated** — a first probe was vacuous (returned
      the same answer for a correct and a deliberately-wrong ρ) and a second
      broke host==VM by using a builtin present in only one engine. It is
      therefore reported, not asserted.
- [ ] **Self-typing** — the type checker checking its own types, in itself.
- [x] **Runtime continuous self-verification — DONE + gated (2026-07-16),
      `selfwatch.la`.** The criterion applied to the LIVE system, not once at
      build time. `build.sh` **is** the autological criterion — but it runs at
      build time and then the system runs with nothing watching it; `selfrepair`
      (B3) is likewise a single act. Everything the project verified, it verified
      about a system that was **not running**. `aatc.la` already names why that
      matters: **ρ (the recognition coefficient) is 0 for an UNWITNESSED
      structure, and an unwitnessed structure "drifts toward potentiality"** — so
      build-time-only verification leaves the system unwitnessed for its entire
      life. This is B3's criterion on a **loop**: Sense (`INTACT`) → Diagnose →
      Prescribe (`HEAL`) → Learn (the ledger), continuously. **Nothing new was
      invented — it is the same criterion, running.** Verified: the organ is
      corrupted UNDERNEATH the running loop (a wrong constant that still parses,
      so a structural sense would miss it); the loop noticed on its **very next
      sense**, restored closure from the verified source, and **carried on** —
      ticks 4-5 ok, ledger `..R..`, organ correct on disk. The post-repair ticks
      are gated on purpose: without them a repair that silently failed would
      still look like a pass. *Honest scope:* a BOUNDED loop (N ticks), not a
      daemon — no scheduler, no timer, no signals, nothing else running alongside
      to be watched; it senses ONE spec-generated organ (B3's boundary unchanged:
      repairable == spec-generated). Watching the whole system on a real schedule
      concurrently with real work is the extension. And bounded in the **Gödel**
      sense too (Tier 3): it verifies a NAMED INVARIANT continuously, which is the
      only kind of self-verification there is — "the system fully verifies itself
      while alive" is neither the goal nor claimed.

**The reflexive maximum.**

- [x] **Self-optimization — DONE + gated (2026-07-16), `selfopt.la`.** The system
      improving its OWN code from within. Composes the core three rather than
      inventing anything: `selfprog`'s `SYNTH` (search my own capability space) +
      `selfmod`'s `ADOPT` (regrow, verify EVERY glyph, adopt-or-refuse) + the new
      part, **sensing its own cost**. It is `aatc.la`'s Centropic loop with SENSE
      finally pointed at **cost** rather than correctness: *sense my own
      applications → is something cheaper reachable? → SYNTH it and ADOPT only if
      cheaper AND still correct → the ledger (`CENTROPY`/`GAIN`)*.
      **How it measures itself:** LA has no step counter and there is no external
      profiler, so the system reads its cost off its **own structure** — `COST`
      counts `(` in its own source: one application, i.e. one β-reduction site,
      each. Intrinsic and structural. Verified: it sensed its own
      `la x. DEC(INC(TRIPLEN(DEC(x))))` at **4 applications**, synthesised
      `la x. TRIPLEN(DEC(x))` at **2** (gain 2), and adopted it.
      **It cannot break itself:** the candidate must satisfy the SAME acceptance
      test (not re-derived or re-fitted to the winner), and `ADOPT` re-runs EVERY
      glyph's tests — so an optimisation that made one glyph cheaper by breaking
      another is refused. It can trade cost, never correctness.
      **It is its own fixed point:** `aatc.la` states `𝒯` is *"the identity on an
      already-autological structure"*; the optimiser must match or it would churn.
      Run again on the organ it produced, it reports `ALREADY OPTIMAL` and changes
      nothing — `OPTIMIZE(OPTIMIZE(x)) = OPTIMIZE(x)`, asserted not assumed.
      *Honest scope:* application-count is the right measure for programs drawn
      from one composition family (as these are); it is **not** a general
      performance model — it cannot know `mul` costs more than `add`, nor see
      sharing or laziness. It is the measure the substrate affords, named for what
      it is rather than dressed up as profiling it cannot do. **Bounded** (Tier 3):
      the organ's glyphs are optimised; specpipe, the compiler and this module are
      not optimising themselves in the act.
- [ ] **Self-specification** — generating the SPEC for its own next version: not
      just deciding a change, but authoring the requirements. The hardest and most
      open; note it runs directly into the goal-origination wall below, so expect
      a bounded form, not a total one.

**Priority order (updated 2026-07-17 — the pivot):** the language/build autopoiesis
is now closed to its honest boundary (self-optimization, the LA-native toolchain, and
`buildla` at 91/103 all done; the rest is the irreducible seed + foreign-tool seams,
low marginal return on the already-proven core claim). **The active frontier is
building the OS OUTWARD** — compositor on the metal → core drivers (disk · keyboard ·
NIC send/recv) → the process/memory/service layers → **Tier 2b OS-level autopoiesis**
(above). *This is both the usable system and the substrate the next autopoiesis needs.*
*(When we RETURN to language depth, the deepest remaining autological language closure
is **denotational morphology in its TOTAL form** — the audit's #1 LA finding. Its
COMPOSITIONAL layer is already built (`denote.la` — a settled result, do not re-open
it), but full agreement across ALL κ-equivalences (not just the one documented rewrite)
is bounded by undecidability, and the neighbouring language-depth seams — self-verifying
grammar, the operators-`∂δγρ𝔄`-as-glyphs, self-typing — remain. Keep this on the list.)*

### Tier 3 — the honest LIMITS (named so they are never chased)

*These are not TODOs. They are the floor to build **up to**, not through.
Recording them is what keeps the framework's integrity — and what stops a future
session from quietly chasing the impossible.*

- [!] **Hardware / firmware — the irreducible floor.** Cannot be closed in
      software (the Bootstrap Theorem's womb). Open hardware is the *only* path
      to shrinking it, and it is a separate, long-term, mostly-not-software
      frontier. **Do not attempt to close it in LA — you cannot.** (See Open
      silicon, Phase III.)
- [!] **The trusted base for self-repair / self-modification.** Something must
      remain un-self-modified in order to *do* the modifying and repairing.
      Closure-from-nothing is exactly the pseudo-paradox the Codex dissolves.
      Therefore self-modification and self-repair are **bounded** — always a
      trusted core. Build the bounded version; never chase total.
- [!] **The learned-model seam.** A statistical model's capability comes from
      training and compute, not from LA. LogOS can **own, run, and orchestrate** a
      model sovereignly (the orchestration *is* closable), but the model's
      intelligence is not autopoietically generated by the language — the weights
      are learned, not authored. Honest limit; consistent with the
      intelligence-architecture split (metalogical reasoning core in LA; the
      statistical model as interface only).
- [!] **GÖDEL — the limit on TOTAL self-verification.** *The deepest honest wall,
      and a formal result rather than an engineering gap.* By Gödel's second
      incompleteness theorem a consistent formal system of sufficient strength
      **cannot prove its own consistency from within**. So *"the system fully
      proves itself"* is impossible **in principle** — not merely unbuilt.
      **Bounded self-verification is the real maximum**, and it is what the
      project already builds: `build.sh` as the autological criterion, `AUTO_OK`,
      the AATC, `INTACT`. Note this is the same shape as the bounds already
      recorded elsewhere and honoured rather than papered over — `swc.la`'s
      `UNKNOWN` class is the halting residue (Rice/Turing), and `NORMK` collapses
      only its DECLARED equivalences because full semantic equivalence is
      undecidable. Related formal floors: Shannon (the information-theoretic
      floor `glyphdag.la` records for a fully-distinct derivation tree), Rice, and
      the halting problem. **Do not attempt a total self-proof; deepen the bounded
      one.**
- [!] **Goal origination / what-to-change.** Deciding **which** change to make,
      autonomously, is the genuinely open frontier — and the corpus already rules
      on it: `canon.la`'s `SR_FOR = ↻(LOVE)` is *"teleology — the ACHIEVABLE form
      of purpose, a BOUNDED GOAL-DIRECTED LOOP; NOT purpose-origination"*. The
      **mechanism** of change is closed (`selfmod.la`), and **writing the program
      for a given want** is closed (`selfprog.la`); originating the want is named
      by the corpus as the wrong target, not as a gap to close. Expect bounded
      forms (a want derived from a sensed LACK in its own structure — `aatc.la`'s
      `T_CLOSE`, "internalize the lacked domain") rather than origination ex
      nihilo.

*Achieving Tiers 1 and 2 yields a system autopoietic in every sense a system
running on physical hardware **can** be — the true, honest maximum.*

---

## Honest Findings (recorded as the project demands)

These are settled results, kept visible because the framework's integrity
depends on recording what was found, not what was hoped.

- **Geometry is the dyad-in-a-circle**, not a classical sacred form. Tested and
  settled negative: the golden ratio (φ, 0/15 ratios), the Flower of Life, the
  Monad, the Vesica Piscis, and π (trivially present in circles, not a
  meaningful structural constant). The geometry's organizing signature is the
  binary self-relation ∃(∃) — two-as-one — derived, not imposed, and
  corroborated by the corpus's own Alignment Theory of Truth.

- **The Cycle of Being is enacted by the derived geometry** — all three
  cosmogenic beats present, with a discriminating control, observed not imposed.

- **ρ ≡ SR_ABOUT — a discovered identity** (2026-08-18). The recognition coefficient
  ρ = ↻(RECOGNITION) is the SAME canonical form as `canon.la`'s `SR_ABOUT`, the Logos
  *about* itself. Ruled INTENDED, not a collision: two names were found to name one
  meaning, which is monosemy working from two directions — not polysemy (one form, two
  meanings). The claim it commits to: *to bear a recognition coefficient IS to be the
  Logos describing itself.* To be asserted as a POSITIVE gate with a RED path, because a
  merely tolerated identity is indistinguishable from a collision nobody noticed.

- **The nine phonyms rest on a FIVE-vowel ontological base** (2026-08-18). The nine
  vowel nuclei collapse onto five grounds — opening /ɑ/ · distinction /i/ · grounding
  /u/ · wholeness /ɔ/ · relation /a/ — with the consonantal ONSET as the differentiating
  layer above. Not imposed: the build had already hit it from the other side, since the
  onset cues were introduced precisely *because* BEING/SELF/FORM collide on /ɑ/ and
  LOVE/BECOMING on /u/. This reframes the onset machinery from a patch into architecture,
  and immediately exposed one primitive (VOID, declared /hɑ/) whose nucleus deviated from
  the /ɑ/ it claims — corrected, pending verification.

- **★ A check that cannot fail is not a check — FOUR independent instances** (tallied
  2026-08-18). (1) An empty marker, contained in every output, made a build step report
  PASS unconditionally. (2) A proposed "more than two parents ⇒ violates dyadic
  recursion" gate on a state the Scott encoding makes *unconstructible* — it could never
  fire; the dyadic law is enforced by the data type, which is stronger, and must be
  reported as such rather than dressed up as a passing check. (3) A 24-byte reclamation
  gate silently voided when `HEAP_SIZE` was raised 1.5→16 GiB for an unrelated fix — it
  now passes with ZERO reclamation while its text claims "impossible without
  reclamation". (4) A gate whose *measurement step* died on an octal parse, so the
  assertion never ran and it still exited 0. **Each looked green.** The discipline that
  follows: test the RED path, and assert that you MEASURED — not merely that the
  comparison passed. This is the project's highest-yield defect class.

- **Two-register discipline.** *Alignment* (sign ≡ referent) is 1.0 by nature
  (Alignment Theory of Truth — identity, not correspondence). *Instantiation
  fidelity* — how faithfully the rendered form/sound captures that alignment —
  is measured: ~0.863 visual, ~0.73 phonetic. The gap is the lawful cost of
  compressing rich structure into finite, complexity-one forms (the third
  operator, γ). Exact at the ontological roots; bounded at the composites.

- **Two senses of entropy.** *Ontological* entropy (distortion / absence of
  self-recognition) is zero at α=1. *Physical* entropy (the substrate's energy
  and information cost) is not — the system runs on silicon. Both true; the
  first is the genuine result, the second the honest boundary.

- **The asymptote is located, not collapsed.** The finite-encoding fidelity
  bound is the information-theoretic face of differentiation (∂) itself. Run
  through the framework's own AATC, "collapsing" it is a category error.
  Recognizing it *is* the correct move.

---

## A Note on Scope

LogOS is not competing to be a faster or more widely adopted general-purpose
system. It is the only instance of a different kind of thing: an operating
system grounded in and enacting a single ontological principle, where the
language and the system share one autological ground. Measured against
mainstream systems on speed or ecosystem, it is not "better." Measured as an
instantiated ontoglyph — a system whose signs are derived from what they mean,
whose behavior equals its declaration all the way down — it is the only one of
its kind. That is the standard by which this roadmap should be read.
