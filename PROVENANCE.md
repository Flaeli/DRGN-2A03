<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright 2026 Flaeli (Dragon Silicon) -->
# Provenance and verification inputs

DRGN-2A03 is an independently implemented, digital NTSC RP2A03G core. Original production HDL, test harnesses and tools are Copyright 2026 Flaeli (Dragon Silicon) and carry `SPDX-License-Identifier: Apache-2.0`. See [LICENSE](LICENSE). This license does not apply to anything fetched into `build/`.

## AI assistance

Flaeli directed the project. Hyperion and AI coding agents contributed to RTL implementation, test harnesses, debugging, documentation, and release review. The release results come from running the standalone suite; they are not estimates or agent self-reports. “Independent” refers to development without borrowing from unauthorized third-party implementations, not to development without AI assistance.

## Independent development policy

Use published chip specifications, behavioral documentation, public CPU behavior tables, test data and the approved CC0 Breaks die reference. Tests specify observable behavior; they are not a source of production HDL. Do not consult or translate other 6502/NES implementations (including Arlet, `fpga_nes`, MiSTer NES, T65 and Visual6502/Visual 2A03 netlists) when writing or changing this RTL. Document new behavioral sources and keep verification inputs pinned and outside the tracked tree.

Primary behavioral references are the NESdev Wiki pages for [CPU and pinout](https://www.nesdev.org/wiki/CPU), [unofficial opcodes](https://www.nesdev.org/wiki/CPU_unofficial_opcodes), [interrupts](https://www.nesdev.org/wiki/CPU_interrupts), [APU channels and registers](https://www.nesdev.org/wiki/APU), [mixer formulas](https://www.nesdev.org/wiki/APU_Mixer), [DMA](https://www.nesdev.org/wiki/DMA), [standard controller](https://www.nesdev.org/wiki/Standard_controller), [open bus](https://www.nesdev.org/wiki/Open_bus_behavior), and [CPU test mode](https://www.nesdev.org/wiki/CPU_Test_Mode). These are living behavioral references; their page text and figures are not redistributed here. The mixer table source in this repository is generated from the behavioral formulas by `tools/apu_tables.py`, not copied from another core. The optional output filter (`rtl/output/`, 1.1) implements the first-order corner frequencies documented on the same mixer page as prewarped bilinear sections; its coefficients are derived in its comments and verified against the analytic response by `tools/check_output_filter.py`. The 48 kHz decimator is an original fractional accumulator.

## Upstream pins

| Upstream | Exact revision | Role and licensing boundary |
|---|---|---|
| [SingleStepTests/65x02](https://github.com/SingleStepTests/65x02/tree/2f6980a2d95757486c7bee24355c360e40e2a224) | `2f6980a2d95757486c7bee24355c360e40e2a224` | `nes6502/v1` instruction and bus vectors; MIT at this pin. Neither vectors nor their converted cache are distributed here. |
| [christopherpow/nes-test-roms](https://github.com/christopherpow/nes-test-roms/tree/95d8f621ae55cee0d09b91519a8989ae0e64753b) | `95d8f621ae55cee0d09b91519a8989ae0e64753b` | CPU/APU/DMA/controller ROM suites by blargg and other authors. A collection without a single repository-wide license grant at this pin. Respect upstream per-suite terms; no ROMs, sources, converted ROM images, or music are distributed here. |
| [emu-russia/breaks](https://github.com/emu-russia/breaks/tree/6aee24fb08390e5e6e1188756418f1c0a11ebff6) | `6aee24fb08390e5e6e1188756418f1c0a11ebff6` | CC0-1.0 die-derived reference used in development, not a release dependency. No reference HDL, differential harness, or patches are shipped here. |

The standalone suite fetches only the first two upstreams into `build/vendor/` via `tools/fetch_refs.py` and refuses a mismatched origin, revision, or dirty checkout. CPU cases are converted locally; ROMs are mapped to local RAM fixtures. Do not redistribute these local artifacts under the Apache license. Test coverage and the `$AB` oracle adjustment are explained in the [README](README.md).

## Release review and limits of the evidence

The original development history introduced the APU, CPU, then DMA and package I/O in distinct steps. Early board experiments downloaded and synthesized third-party cores for resource estimates, and temporarily integrated Arlet as a separate CPU while testing the original APU. Historical logs show direct reads of `fpga_nes` HDL in the resource probe and targeted reads of Arlet internals for board-level RDY/timing integration; the latter continued into early APU bring-up. Those records are exposure, not evidence that implementation code was inserted in the standalone core. The distinct third-party CPU and the surrounding board experiments are outside this package.

The release review correlated available worker briefs, tool records, and Git changes, reviewed the current module boundaries, and compared the release RTL against the pinned Arlet and `fpga_nes` CPU-side HDL with and without identifier normalization. It did not identify credible unauthorized implementation reuse; the overlapping token runs were generic HDL syntax or declarations. A separate earlier audit reported no suspicious matches across its wider comparison set. A finite source comparison is not a proof of independence, and recorded commands and retained transcripts cannot establish what happened outside the available evidence.

Historical die-model comparisons used a separately patched Breaks copy to correct reference HDL issues. Short matching windows were useful for cross-checking bus and DAC timing; a known incorrect Breaks JSR target in `1-len_ctr` prevents treating that run as a matched stimulus. This release does not rerun the differential, and its pass counts are from the standalone suite only.
