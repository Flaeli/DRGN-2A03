<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright 2026 Flaeli (Dragon Silicon) -->
# Changelog

## 1.1 (2026-12-09)

- **`unfiltered` output on `rp2a03`:** the nonlinear mix before the DC blocker, with the same timing as `sample`.
  CPU, APU, DMA and I/O behavior is unchanged. **Compatibility:** the port is appended last on `rp2a03`, `apu` and
  `apu_mixer`. Named connections keep working (add `.unfiltered()` to silence unconnected-port lint). Positional
  instantiations need one extra trailing connection (an empty `,` is enough), or tools such as Icarus reject them.
- **Optional output stage in `rtl/output/`:**
  - `apu_resample48` is an exact-rate decimator to 48 kHz that counts `phi`, so the output is independent of stalls.
  - `apu_output_filter` gives RAW / NES (90 Hz + 440 Hz high-pass, 14 kHz low-pass) / FAMICOM (37 Hz high-pass)
    responses with two 9-bit multipliers and no block RAM.
- **Tests:** `tools/test_output.py` (resampler count and pipeline alignment against the real mixer; filter step and
  frequency response against the analytic model). It is part of `tools/test_2a03.py`.
- **Docs:** output-stage integration, and how to run the core from memory that can stall (freeze `phi` and buffer the
  audio, not `rdy`).

## 1.0 (2026-12-08)

Initial standalone release.
