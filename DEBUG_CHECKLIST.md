# LogOS debug checklist

Branch `claude/focused-allen-qiqp8q`. Status: `[ ]` not yet checked · `[x]` checked, passes · `[!]` bug found (see notes) · `[L]` needs Claude Code on your computer (real screen, keyboard, or GPU).

Coverage: where each file is tested today (`build.sh` mentions it, or which `gate_*.sh` runs it).

## Core language: host, kernel, self-hosting engines

- [x] `app.la` — build.sh, gate_logoskit.sh, gate_wm_core.sh · gate_logoskit.sh passed 2026-12-11
- [ ] `autopoiesis.la` — build.sh
- [ ] `bitwise_test.la` — build.sh
- [ ] `buildla.la` — **no test anywhere**
- [x] `bundle.la` — build.sh, gate_logosservices.sh · gate_logosservices.sh passed 2026-12-11
- [ ] `bytecode.la` — build.sh
- [x] `codegen.la` — build.sh, gate_bootelf.sh, gate_crypto.sh, gate_selfext2b.sh, gate_selfext5.sh, gate_selfext6.sh, gate_sha256.sh, gate_wm_bringup.sh, gate_wm_common.sh · gate_selfext6.sh passed 2026-12-11
- [ ] `elf.la` — build.sh, gate_logoscrypt.sh
- [x] `eval.la` — build.sh, gate_sha256.sh · gate_sha256.sh passed 2026-12-11
- [ ] `greetapp.la` — build.sh
- [ ] `greetmod.la` — build.sh
- [ ] `kernel.la` — build.sh
- [ ] `logosinit.la` — build.sh
- [ ] `parser.la` — build.sh
- [ ] `seal_test.la` — build.sh
- [x] `secd.la` — build.sh, gate_crypto.sh, gate_selfext2b.sh, gate_selfext5.sh, gate_selfext6.sh, gate_sha256.sh, gate_wm_bringup.sh, gate_wm_common.sh · gate_selfext6.sh passed 2026-12-11
- [ ] `stdlib.la` — build.sh
- [ ] `str_at_test.la` — build.sh

## Native backends and assembler

- [x] `asm.la` — build.sh, gate_asmelf.sh, gate_asmelf_extern.sh, gate_bootelf.sh · gate_asmelf.sh passed 2026-12-11
- [ ] `asmelf.la` — build.sh
- [x] `asmelfobj.la` — gate_asmelf.sh, gate_asmelf_extern.sh · gate_asmelf.sh passed 2026-12-11
- [ ] `elfobj.la` — gate_asmelf.sh, gate_asmelf_extern.sh, gate_bootelf.sh
- [ ] `native_codegen.la` — build.sh
- [ ] `native_codegen2.la` — build.sh
- [x] `native_codegen3.la` — build.sh, gate_rss.sh · gate_rss.sh passed 2026-12-11
- [x] `native_codegen3_letrec.la` — **no test anywhere** · 7 programs native == host incl. mutual recursion (EVEN/ODD) and a 200k tail loop; needs vm.overcommit_memory=1 on a 16 GB machine (finding F1)
- [x] `native_codegen3_share.la` — **no test anywhere** · same 7 programs native == host; F1 applies
- [ ] `nativert.la` — build.sh

## Crypto

- [x] `aead.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh · gate_crypto.sh passed
- [x] `chacha20.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh · gate_crypto.sh passed
- [x] `crypt_ref.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logospkg.sh, gate_logossec.sh, gate_logosservices.sh · gate_crypt_ref.sh passed
- [ ] `entropy.la` — build.sh
- [x] `hkdf.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh · gate_crypto.sh passed
- [x] `hmac.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh · gate_crypto.sh passed
- [x] `hmacdrbg.la` — **no test anywhere** · NIST SP 800-90A vector OK on the C host (2026-12-11, 20 min); oracle agrees; no automated gate yet
- [x] `logoscrypt.la` — gate_aletheiafs.sh, gate_logoscrypt.sh, gate_logosnet.sh, gate_logospkg.sh, gate_logossession.sh, gate_logossign.sh, gate_logostorrent.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh · gate_logossession.sh passed 2026-12-11
- [x] `logossha3.la` — gate_sha3.sh · gate_sha3.sh passed 2026-12-11
- [x] `logossign.la` — gate_logoscrypt.sh, gate_logossign.sh · gate_logoscrypt.sh passed 2026-12-11
- [x] `poly1305.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh · gate_crypto.sh passed
- [x] `sha256.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh, gate_sha256.sh, gate_sha256_padding.sh · gate_crypto.sh passed
- [x] `x25519.la` — gate_logosnet.sh, gate_logostorrent.sh, gate_x25519.sh · gate_logostorrent.sh passed 2026-12-11
- [x] `x25519_gen.la` — gate_x25519.sh · gate_x25519.sh passed 2026-12-11

## OS layers

- [x] `aletheiafs.la` — gate_aletheiafs.sh, gate_logossession.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh · gate_aletheiafs.sh passed (482 s)
- [ ] `evdev.la` — build.sh
- [ ] `evdev_spec.la` — build.sh
- [ ] `ipc_demo.la` — build.sh
- [x] `logos_realsess.la` — gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh · gate_wm_simsess.sh passed 2026-12-11
- [ ] `logoscap.la` — build.sh
- [x] `logosipc.la` — build.sh, gate_logossec.sh, gate_logosservices.sh · gate_logossec.sh passed 2026-12-11
- [x] `logosledger.la` — gate_logosservices.sh · gate_logosservices.sh passed 2026-12-11
- [x] `logosnet.la` — gate_logosnet.sh, gate_logostorrent.sh · gate_logostorrent.sh passed 2026-12-11
- [x] `logospkg.la` — gate_logospkg.sh · gate_logospkg.sh passed 2026-12-11
- [x] `logossec.la` — gate_logossec.sh, gate_logossession.sh, gate_logossign.sh, gate_sha3.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh, gate_x25519.sh · gate_logossession.sh passed 2026-12-11
- [x] `logosservices.la` — gate_logosservices.sh · gate_logosservices.sh passed 2026-12-11
- [x] `logossession.la` — gate_logossession.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh · gate_logossession.sh passed 2026-12-11
- [x] `logostime.la` — gate_logosservices.sh · gate_logosservices.sh passed 2026-12-11
- [x] `logostorrent.la` — gate_logostorrent.sh · gate_logostorrent.sh passed 2026-12-11

## Theourgia, window manager, LogosKit

- [x] `lk_firstuser.la` — gate_lk_firstuser.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh · gate_wm_simsess.sh passed 2026-12-11
- [x] `lk_login.la` — gate_lk_firstuser.sh, gate_lk_login.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_freeze.sh passed 2026-12-11
- [x] `lk_settings.la` — gate_logoskit.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_freeze.sh passed 2026-12-11
- [x] `logosh.la` — gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_shell.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_freeze.sh passed 2026-12-11
- [x] `logoskit.la` — gate_lk_firstuser.sh, gate_lk_login.sh, gate_logoskit.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_freeze.sh passed 2026-12-11
- [ ] `theourgia.la` — build.sh
- [L] `theourgia_drm.la` — build.sh · needs a real VT, GPU and keyboard
- [ ] `theourgia_fb.la` — build.sh
- [x] `theourgia_font.la` — gate_wm_termfont.sh · gate_wm_termfont.sh passed 2026-12-11
- [ ] `theourgia_input.la` — build.sh
- [ ] `theourgia_mux_session.la` — build.sh
- [L] `theourgia_mux_session_live.la` — **no test anywhere** · needs a real VT, GPU and keyboard
- [ ] `theourgia_poll.la` — build.sh
- [L] `theourgia_poll_live.la` — build.sh · needs a real VT, GPU and keyboard
- [x] `theourgia_render.la` — gate_logoskit.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_render.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_freeze.sh passed 2026-12-11
- [ ] `theourgia_session.la` — build.sh
- [x] `theourgia_term.la` — gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh, gate_wm_term.sh · gate_wm_freeze.sh passed 2026-12-11
- [x] `theourgia_termfont.la` — gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_render.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh, gate_wm_termfont.sh · gate_wm_freeze.sh passed 2026-12-11
- [ ] `theourgia_text.la` — build.sh
- [L] `theourgia_text_live.la` — build.sh · needs a real VT, GPU and keyboard
- [L] `theourgia_text_session_live.la` — **no test anywhere** · needs a real VT, GPU and keyboard
- [x] `theourgia_tile.la` — gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh, gate_wm_tile.sh · gate_wm_freeze.sh passed 2026-12-11
- [x] `theourgia_wm.la` — gate_lk_firstuser.sh, gate_lk_login.sh, gate_logoskit.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_freeze.sh passed 2026-12-11
- [x] `theourgia_wm_live.la` — gate_wm_bringup.sh, gate_wm_live.sh, gate_wm_livestart.sh · gate_wm_livestart.sh passed 2026-12-11
- [x] `theourgia_wm_sim.la` — gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_freeze.sh passed 2026-12-11
- [x] `theourgia_wm_simsess.la` — gate_wm_live.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh · gate_wm_simsess.sh passed 2026-12-11
- [x] `wm_livestart.la` — gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh · gate_wm_simsess.sh passed 2026-12-11

## Spec pipeline and generated modules

- [ ] `aatc.la` — build.sh
- [ ] `aatc_spec.la` — build.sh
- [x] `autoloop.la` — build.sh, gate_selfext6.sh · gate_selfext6.sh passed 2026-12-11
- [ ] `canon.la` — build.sh
- [ ] `canon_spec.la` — build.sh
- [ ] `deixis.la` — build.sh
- [ ] `deixis_spec.la` — build.sh
- [ ] `evdev_spec.la` — build.sh
- [ ] `glyphdag.la` — build.sh
- [ ] `glyphdag_spec.la` — build.sh
- [ ] `metadebug.la` — build.sh
- [ ] `metalogic.la` — build.sh
- [ ] `metalogic_spec.la` — build.sh
- [ ] `pragmatics.la` — build.sh
- [ ] `pragmatics_spec.la` — build.sh
- [ ] `primitives.la` — build.sh
- [ ] `primitives_spec.la` — build.sh
- [ ] `psc.la` — build.sh
- [ ] `psc_spec.la` — build.sh
- [ ] `specpipe.la` — build.sh
- [ ] `strutil_spec.la` — build.sh
- [ ] `swc.la` — build.sh
- [ ] `swc_spec.la` — build.sh
- [ ] `topoembed.la` — build.sh
- [ ] `topoembed_spec.la` — build.sh
- [ ] `typed_spec.la` — build.sh

## Language theory, modalities, self-extension (remaining modules)

- [ ] `ablate.la` — build.sh
- [ ] `alethe.la` — **no test anywhere**
- [ ] `archclosure.la` — build.sh
- [ ] `archderive.la` — build.sh
- [ ] `archroot.la` — build.sh
- [ ] `cob.la` — build.sh
- [ ] `coin.la` — build.sh
- [ ] `crossmodal.la` — build.sh
- [ ] `denote.la` — build.sh
- [ ] `depthreport.la` — build.sh
- [ ] `discourse.la` — build.sh
- [ ] `dyadseed.la` — build.sh
- [ ] `explain.la` — build.sh
- [ ] `familytree.la` — build.sh
- [ ] `goertzel.la` — build.sh
- [ ] `grammar.la` — build.sh
- [ ] `grammar_l3.la` — build.sh
- [ ] `grammar_rt.la` — build.sh
- [ ] `immune.la` — build.sh
- [ ] `l3_subject.la` — build.sh
- [ ] `ladder.la` — build.sh
- [ ] `lexappendix.la` — build.sh
- [ ] `lexicon.la` — build.sh
- [ ] `metaglyph.la` — build.sh
- [ ] `metaprop.la` — build.sh
- [ ] `modality.la` — build.sh
- [ ] `monosemy_test.la` — build.sh
- [ ] `naming.la` — **no test anywhere**
- [ ] `obscurantism.la` — build.sh
- [ ] `onf.la` — build.sh
- [ ] `ontofelicity.la` — **no test anywhere**
- [ ] `opgrammar.la` — build.sh
- [ ] `phonassoc.la` — build.sh
- [ ] `phoncoll.la` — build.sh
- [ ] `phonorm.la` — **no test anywhere**
- [ ] `phonseal.la` — build.sh
- [ ] `phonsem.la` — build.sh
- [ ] `phonseq.la` — build.sh
- [ ] `phonym.la` — build.sh
- [ ] `prop.la` — build.sh
- [ ] `selfdoc.la` — build.sh
- [ ] `selfext1.la` — build.sh
- [x] `selfext2.la` — build.sh, gate_ratchet.sh, gate_selfext2.sh · gate_ratchet.sh passed 2026-12-11
- [ ] `selfext2b.la` — build.sh
- [x] `selfext4.la` — build.sh, gate_selfext4.sh, gate_selfext5.sh · gate_selfext5.sh passed 2026-12-11
- [x] `selfext6.la` — build.sh, gate_selfext6.sh · gate_selfext6.sh passed 2026-12-11
- [x] `selfmod.la` — build.sh, gate_selfext4.sh · gate_selfext4.sh passed 2026-12-11
- [ ] `selfopt.la` — build.sh
- [ ] `selfprog.la` — build.sh
- [ ] `selfrepair.la` — build.sh
- [ ] `selfwatch.la` — build.sh
- [ ] `sglyph.la` — build.sh
- [ ] `sglyph_gate.la` — build.sh
- [ ] `sglyph_probe.la` — build.sh
- [ ] `sigil.la` — build.sh
- [L] `sigil_live.la` — **no test anywhere** · needs a real VT, GPU and keyboard
- [L] `sigil_seal_live.la` — **no test anywhere** · needs a real VT, GPU and keyboard
- [ ] `siginj.la` — **no test anywhere**
- [ ] `tactile.la` — build.sh
- [ ] `topoderive.la` — build.sh
- [ ] `trimono.la` — **no test anywhere**

## Bare-metal kernel (`kernel/`, K1–K7, HAL, compositor)

Run in QEMU by the `kernel/gate_*.sh` gates that `build.sh` calls. `[L]` = also needs real hardware.

- [x] `kernel/ata.la` — gate_hal3.sh, gate_hal3b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/ata3b.la` — gate_hal3b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/comp.la` — gate_hal4c.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/comp_session.la` — build_comp_session.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/comp_term.la` — build_comp_term.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/fb.la` — gate_hal4.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/fb4b.la` — gate_hal4b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/ipc2.la` — gate_k6c3b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/ipc_kernel.la` — gate_k6c3.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/ipc_proc.la` — build_hh2c.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/kbd.la` — gate_hal2.sh, gate_hal2b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/kbd2.la` — gate_hal2b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/kernel.la` — gate_comp_session.sh, gate_comp_term.sh, gate_hal1.sh, gate_hal2.sh, gate_hal2b.sh, gate_hal3.sh, gate_hal3b.sh, gate_hal4.sh, gate_hal4b.sh, gate_hal4c.sh, gate_hal5.sh, gate_hal5b.sh, gate_hh1.sh, gate_hh1b.sh, gate_hh2.sh, gate_hh2b.sh, gate_hh2c.sh, gate_k1.sh, gate_k2.sh, gate_k3a.sh, gate_k3b.sh, gate_k4a.sh, gate_k4b.sh, gate_k4b_cr3.sh, gate_k4c_heap.sh, gate_k4c_nx.sh, gate_k4c_wx.sh, gate_k5a.sh, gate_k5b1.sh, gate_k5b1b.sh, gate_k5b2.sh, gate_k6a.sh, gate_k6b.sh, gate_k6c.sh, gate_k6c2.sh, gate_k6c3.sh, gate_k6c3b.sh, gate_k7a.sh, gate_k7b.sh, gate_with_ok.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/nic.la` — gate_hal5.sh, gate_hal5b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/nic5b.la` — gate_hal5b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/paging.la` — gate_hal1.sh, gate_hh1.sh, gate_k4a.sh, gate_k4b.sh, gate_k4b_cr3.sh, gate_k4c_wx.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/paging_cr3.la` — build_k4b_cr3.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/paging_heap.la` — build_k4c_heap.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/paging_metal.la` — build_k4b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/paging_nx_live.la` — build_k4c_nx.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/paging_poke_smoke.la` — **no test anywhere**; run by hand 2026-12-11 via native_codegen3: prints 173 then 0 as specified (needs F1 overcommit)
- [x] `kernel/paging_wx_live.la` — build_k4c_wx.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/paging_wxfail.la` — gate_k4a.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/pci.la` — gate_hal1.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/pmm.la` — gate_hal1.sh, gate_k3a.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/pmm_metal.la` — build_k3b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/task_gc.la` — gate_k5b1b.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/task_pingpong.la` — gate_k5b1.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/task_preempt.la` — build_k5b2.sh · all 40 kernel gates passed in QEMU 2026-12-11
- [x] `kernel/timer_probe.la` — build_k5a.sh · all 40 kernel gates passed in QEMU 2026-12-11

## Findings

- **F4 — fixed (a5dc0aa):** `build.sh` aborted on any headless machine (SSH, bare VT, CI): under `set -u` the DRM guard read `$WAYLAND_DISPLAY` bare.
- **F5 — fixed (702b68a):** `gate_selfext2b.sh` could never pass on this branch: its vessel build scripts `.sx2b_build.sh`/`.sx2b_rebuild.sh` were only tracked on `kernel-k1`. Ported; the gate passes.

- **F1 — native backend binaries need a 16.3 GiB virtual mapping.** `native_codegen3*.la` emit an ELF whose `p_memsz` is 0x414003110. On a machine with 16 GB RAM and the default heuristic overcommit (`vm.overcommit_memory=0`) the kernel refuses it: `execve` returns ENOMEM and the shell reports a segfault. Works with `vm.overcommit_memory=1` or more RAM. Not changed: the heap size is a design choice. **Design question for you:** shrink the reserved heap, or document the overcommit requirement?
- **F2 — `gate_claimindex.sh` fails:** 28 unbuilt items in `LA_COMPLETION.md` have no row in `LA_CLAIM_INDEX.md`. `build.sh` does not run this gate. Filling the rows means mapping each item to its white-paper counterpart, which needs the codex. Tagged `[L]` for a session with the codices at hand.
- **Gate runner note:** `gate_asmelf.sh` and `gate_asmelf_extern.sh` expect `./tiny_host` already built (`build.sh` builds it first), and `gate_bootelf.sh` takes arguments, so these three are only meaningful when called from `build.sh`. Rerun after building.
- **F3 — fixed (5347c1f):** with GNU `time` missing, `build.sh`'s Stage 3b (a\') arm reported "a bounded-memory run did not complete", blaming the GC. It now names the missing tool.
- **build.sh coverage on 2026-12-11:** two passes, about 96 of ~236 sections green, no LogOS failure. The rest did not run here (first pass stopped at F3, second at the 2-hour job limit). Run `./build.sh` on your computer with GNU `time` installed to cover the remainder.
- **Gates on 2026-12-11:** 42 of 47 pass. `gate_bootelf.sh` and `gate_selfext2b.sh` need setup `build.sh` provides, `gate_wm_common.sh` is a library, `gate_claimindex.sh` is F2.
