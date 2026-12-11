# LogOS debug checklist

Branch `claude/focused-allen-qiqp8q`. Status: `[ ]` not yet checked · `[x]` checked, passes · `[!]` bug found (see notes) · `[L]` needs Claude Code on your computer (real screen, keyboard, or GPU).

Coverage: where each file is tested today (`build.sh` mentions it, or which `gate_*.sh` runs it).

## Core language: host, kernel, self-hosting engines

- [ ] `app.la` — build.sh, gate_logoskit.sh, gate_wm_core.sh
- [ ] `autopoiesis.la` — build.sh
- [ ] `bitwise_test.la` — build.sh
- [ ] `buildla.la` — **no test anywhere**
- [ ] `bundle.la` — build.sh, gate_logosservices.sh
- [ ] `bytecode.la` — build.sh
- [ ] `codegen.la` — build.sh, gate_bootelf.sh, gate_crypto.sh, gate_selfext2b.sh, gate_selfext5.sh, gate_selfext6.sh, gate_sha256.sh, gate_wm_bringup.sh, gate_wm_common.sh
- [ ] `elf.la` — build.sh, gate_logoscrypt.sh
- [ ] `eval.la` — build.sh, gate_sha256.sh
- [ ] `greetapp.la` — build.sh
- [ ] `greetmod.la` — build.sh
- [ ] `kernel.la` — build.sh
- [ ] `logosinit.la` — build.sh
- [ ] `parser.la` — build.sh
- [ ] `seal_test.la` — build.sh
- [ ] `secd.la` — build.sh, gate_crypto.sh, gate_selfext2b.sh, gate_selfext5.sh, gate_selfext6.sh, gate_sha256.sh, gate_wm_bringup.sh, gate_wm_common.sh
- [ ] `stdlib.la` — build.sh
- [ ] `str_at_test.la` — build.sh

## Native backends and assembler

- [ ] `asm.la` — build.sh, gate_asmelf.sh, gate_asmelf_extern.sh, gate_bootelf.sh
- [ ] `asmelf.la` — build.sh
- [ ] `asmelfobj.la` — gate_asmelf.sh, gate_asmelf_extern.sh
- [ ] `elfobj.la` — gate_asmelf.sh, gate_asmelf_extern.sh, gate_bootelf.sh
- [ ] `native_codegen.la` — build.sh
- [ ] `native_codegen2.la` — build.sh
- [ ] `native_codegen3.la` — build.sh, gate_rss.sh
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
- [ ] `logoscrypt.la` — gate_aletheiafs.sh, gate_logoscrypt.sh, gate_logosnet.sh, gate_logospkg.sh, gate_logossession.sh, gate_logossign.sh, gate_logostorrent.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh
- [ ] `logossha3.la` — gate_sha3.sh
- [ ] `logossign.la` — gate_logoscrypt.sh, gate_logossign.sh
- [x] `poly1305.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh · gate_crypto.sh passed
- [x] `sha256.la` — gate_aletheiafs.sh, gate_crypt_ref.sh, gate_logoscrypt.sh, gate_logossec.sh, gate_logosservices.sh, gate_sha256.sh, gate_sha256_padding.sh · gate_crypto.sh passed
- [ ] `x25519.la` — gate_logosnet.sh, gate_logostorrent.sh, gate_x25519.sh
- [ ] `x25519_gen.la` — gate_x25519.sh

## OS layers

- [x] `aletheiafs.la` — gate_aletheiafs.sh, gate_logossession.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh · gate_aletheiafs.sh passed (482 s)
- [ ] `evdev.la` — build.sh
- [ ] `evdev_spec.la` — build.sh
- [ ] `ipc_demo.la` — build.sh
- [ ] `logos_realsess.la` — gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh
- [ ] `logoscap.la` — build.sh
- [ ] `logosipc.la` — build.sh, gate_logossec.sh, gate_logosservices.sh
- [ ] `logosledger.la` — gate_logosservices.sh
- [ ] `logosnet.la` — gate_logosnet.sh, gate_logostorrent.sh
- [ ] `logospkg.la` — gate_logospkg.sh
- [ ] `logossec.la` — gate_logossec.sh, gate_logossession.sh, gate_logossign.sh, gate_sha3.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh, gate_x25519.sh
- [ ] `logosservices.la` — gate_logosservices.sh
- [ ] `logossession.la` — gate_logossession.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh
- [ ] `logostime.la` — gate_logosservices.sh
- [ ] `logostorrent.la` — gate_logostorrent.sh

## Theourgia, window manager, LogosKit

- [ ] `lk_firstuser.la` — gate_lk_firstuser.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh
- [ ] `lk_login.la` — gate_lk_firstuser.sh, gate_lk_login.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `lk_settings.la` — gate_logoskit.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `logosh.la` — gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_shell.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `logoskit.la` — gate_lk_firstuser.sh, gate_lk_login.sh, gate_logoskit.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `theourgia.la` — build.sh
- [ ] `theourgia_drm.la` — build.sh
- [ ] `theourgia_fb.la` — build.sh
- [ ] `theourgia_font.la` — gate_wm_termfont.sh
- [ ] `theourgia_input.la` — build.sh
- [ ] `theourgia_mux_session.la` — build.sh
- [ ] `theourgia_mux_session_live.la` — **no test anywhere**
- [ ] `theourgia_poll.la` — build.sh
- [ ] `theourgia_poll_live.la` — build.sh
- [ ] `theourgia_render.la` — gate_logoskit.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_render.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `theourgia_session.la` — build.sh
- [ ] `theourgia_term.la` — gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh, gate_wm_term.sh
- [ ] `theourgia_termfont.la` — gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_render.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh, gate_wm_termfont.sh
- [ ] `theourgia_text.la` — build.sh
- [ ] `theourgia_text_live.la` — build.sh
- [ ] `theourgia_text_session_live.la` — **no test anywhere**
- [ ] `theourgia_tile.la` — gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh, gate_wm_tile.sh
- [ ] `theourgia_wm.la` — gate_lk_firstuser.sh, gate_lk_login.sh, gate_logoskit.sh, gate_wm_core.sh, gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `theourgia_wm_live.la` — gate_wm_bringup.sh, gate_wm_live.sh, gate_wm_livestart.sh
- [ ] `theourgia_wm_sim.la` — gate_wm_fieldcost.sh, gate_wm_freeze.sh, gate_wm_jobs.sh, gate_wm_keys.sh, gate_wm_leak.sh, gate_wm_live.sh, gate_wm_session.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `theourgia_wm_simsess.la` — gate_wm_live.sh, gate_wm_simcfg.sh, gate_wm_simsess.sh
- [ ] `wm_livestart.la` — gate_wm_live.sh, gate_wm_livestart.sh, gate_wm_simsess.sh

## Spec pipeline and generated modules

- [ ] `aatc.la` — build.sh
- [ ] `aatc_spec.la` — build.sh
- [ ] `autoloop.la` — build.sh, gate_selfext6.sh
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
- [ ] `selfext2.la` — build.sh, gate_ratchet.sh, gate_selfext2.sh
- [ ] `selfext2b.la` — build.sh
- [ ] `selfext4.la` — build.sh, gate_selfext4.sh, gate_selfext5.sh
- [ ] `selfext6.la` — build.sh, gate_selfext6.sh
- [ ] `selfmod.la` — build.sh, gate_selfext4.sh
- [ ] `selfopt.la` — build.sh
- [ ] `selfprog.la` — build.sh
- [ ] `selfrepair.la` — build.sh
- [ ] `selfwatch.la` — build.sh
- [ ] `sglyph.la` — build.sh
- [ ] `sglyph_gate.la` — build.sh
- [ ] `sglyph_probe.la` — build.sh
- [ ] `sigil.la` — build.sh
- [ ] `sigil_live.la` — **no test anywhere**
- [ ] `sigil_seal_live.la` — **no test anywhere**
- [ ] `siginj.la` — **no test anywhere**
- [ ] `tactile.la` — build.sh
- [ ] `topoderive.la` — build.sh
- [ ] `trimono.la` — **no test anywhere**

## Findings

- **F1 — native backend binaries need a 16.3 GiB virtual mapping.** `native_codegen3*.la` emit an ELF whose `p_memsz` is 0x414003110. On a machine with 16 GB RAM and the default heuristic overcommit (`vm.overcommit_memory=0`) the kernel refuses it: `execve` returns ENOMEM and the shell reports a segfault. Works with `vm.overcommit_memory=1` or more RAM. Not changed: the heap size is a design choice. **Design question for you:** shrink the reserved heap, or document the overcommit requirement?
- **F2 — `gate_claimindex.sh` fails:** 28 unbuilt items in `LA_COMPLETION.md` have no row in `LA_CLAIM_INDEX.md`. `build.sh` does not run this gate. Filling the rows means mapping each item to its white-paper counterpart, which needs the codex. Tagged `[L]` for a session with the codices at hand.
- **Gate runner note:** `gate_asmelf.sh` and `gate_asmelf_extern.sh` expect `./tiny_host` already built (`build.sh` builds it first), and `gate_bootelf.sh` takes arguments, so these three are only meaningful when called from `build.sh`. Rerun after building.
