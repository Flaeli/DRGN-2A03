<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright 2026 Flaeli (Dragon Silicon) -->
# Provenance and verification inputs

DRGN-2A03 is an independently implemented, digital NTSC RP2A03G core. Original production HDL, test harnesses and tools are Copyright 2026 Flaeli (Dragon Silicon) and carry `SPDX-License-Identifier: Apache-2.0`. See [LICENSE](LICENSE). This license does not apply to anything fetched into `build/`.

## Authorship and AI assistance

DRGN-2A03 is a Dragon Silicon project by Flaeli and Hyperion. Flaeli directed it: he set the scope and accuracy goals, approved every milestone specification, decided every design question (some with Hyperion's guidance), and performed the bench validation. Hyperion is Flaeli's AI assistant, running Anthropic Claude Opus 5.5 under Hermes Agent. Hyperion wrote the milestone briefs and source rules, coordinated the work, and reviewed it. The RTL, test harnesses and tools were written by OpenAI GPT-6.2 coding agents: `gpt-6.2-astra` implemented the APU, CPU, DMA and package I/O; `gpt-6.2-sol` made the review fixes, the release packaging, and the 1.1 and 1.1.1 changes. The RTL text is predominantly model output; human edits are limited to occasional comments.

The release results come from running the standalone suite; they are not estimates or agent self-reports. “Independent” refers to development without borrowing from unauthorized third-party implementations, not to development without AI assistance. Under current US Copyright Office guidance, copyright in AI-generated material may be limited; the Apache-2.0 grant covers whatever rights the copyright holder has.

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

## Source exposure during development

Development session records are retained privately and not published: worker briefs, agent tool calls, and transcripts. Some tool outputs in those records were truncated during the sessions; the tool calls themselves were kept. The records show the following exposure to other 6502/NES implementations:

- **Board resource estimates (December 3, before any 2A03 RTL existed):** Arlet's 6502 and `fpga_nes` were downloaded and synthesized, and `fpga_nes` HDL was read directly, including the opening section of its APU. NES_MiSTer was cloned for the same purpose; its license header and module list were viewed and a Yosys parse failed. Its module bodies were not read.
- **Arlet as a temporary board CPU:** while the original APU was being tested, Arlet ran as a separate CPU, and targeted reads of its write-enable, RDY and store lines were made for board-level integration. These reads continued into early APU bring-up. That CPU and its board experiments are outside this package.
- **CPU (December 6) and DMA and package I/O (December 6–7):** the sessions that wrote these read no third-party HDL.
- **Release and later fixes (December 8–9):** no third-party HDL was read.
- **T65 and Visual 2A03:** encountered only as web-search snippets. No HDL or netlist content appears in any recorded tool call.

These records establish exposure, not reuse. They cannot show what the models absorbed in training.

## Third-party similarity audit

A dedicated audit compared the 15 production files (`rtl/2a03/`, `rtl/output/`) against 361 HDL files from ten projects at pinned commits: Arlet's 6502 and 65C02 microcode cores, `fpga_nes`, NES_MiSTer (including T65), fpganes, andkorzh's RP2A03 clone and 6502, ag_6502, the Visual6502-derived aholme core, and the CC0 Breaks reference. The methods were:

- Dolos with its Verilog parser.
- A winnowing (MOSS-style) comparison of raw and identifier-normalized token streams.
- An identifier and state-name comparison against the VHDL T65.
- A search for shared comment phrases.

Three calibration controls checked that the methods work. Copied code was detected: the known fpganes → NES_MiSTer lineage showed exact runs of up to 3,749 tokens. A 30-line block from `fpga_nes`, planted in a copy of `apu_pulse.sv` with every identifier renamed, raised the longest normalized run from 20 to 123 tokens. A baseline of 738 pairs from unrelated projects set the expected noise level.

Against that baseline:

- The longest exact match between DRGN-2A03 and any corpus file is 15 tokens, from generic always-block and reset syntax. The longest identifier-normalized match is 52 tokens; pairs from unrelated projects reach 111.
- No comment phrase of six or more words is shared with any project. T65 shares no distinctive identifiers or state names.
- Dolos's largest fragment, 531 tokens between `apu_mixer.sv` and NES_MiSTer's `composite_decoder.sv`, is the same lookup-table `case` structure with different values: the pulse mixer table versus a sine table.

All 677 spans above the baseline were classified as generic HDL syntax or declarations. The mixer table regenerated byte for byte from `tools/apu_tables.py`.

The audit ran on December 11, 2026 in an OpenAI Codex cloud environment, so it was performed by an AI, not a human reviewer. Hyperion then matched its candidate hashes to this repository and inspected the top-ranked spans. Token comparison cannot detect a careful manual paraphrase; the exposure records above address that risk. The audit scripts, corpus pins, hash manifests and results are available on request; open an issue. They include a reproduction script that regenerates every comparison locally.

## Earlier reviews

The 1.0 release review correlated worker briefs, tool records and Git changes. It reviewed the module boundaries and compared the release RTL against the pinned Arlet and `fpga_nes` HDL, with and without identifier normalization. The overlapping token runs were generic HDL syntax or declarations. An earlier ChatGPT audit reported 117 targeted file-pair comparisons with no suspicious matches; its report was not retained, so treat that result as unverified. An independent functional audit of 1.1 reproduced the published test results and found four defects, which are fixed in 1.1.1 (see the [changelog](CHANGELOG.md)).

## Limits of the evidence

A finite source comparison is not a proof of independence. Retained records cannot establish what happened outside them, or what the models learned in training. Independent similarity checks are welcome; please open an issue with results.

Historical die-model comparisons used a separately patched Breaks copy to correct reference HDL issues. Short matching windows were useful for cross-checking bus and DAC timing; a known incorrect Breaks JSR target in `1-len_ctr` prevents treating that run as a matched stimulus. This release does not rerun the differential, and its pass counts are from the standalone suite only.
