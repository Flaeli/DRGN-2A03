<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright 2026 Flaeli (Dragon Silicon) -->
# Changelog

## 1.1.1 (unreleased)

- Preserve DMC `$4010`, `$4012`, and `$4013` configuration across package reset while stopping playback and clearing its pending IRQ. FPGA configuration still initializes these registers to zero.
- Preserve bit 0 of the DMC DAC (`$4011`) across package reset while clearing bits 6:1. The DAC starts at zero on FPGA configuration.
- Correct the mixer timing documentation: `unfiltered` updates at issue +2 and `sample` at issue +3. No mixer or resampler retiming.
- Accept the first PCM frame on a filter mode change, preserve an in-flight frame, and check `pcm_valid` in the response and mode-switch regressions.
- Stage and validate new pinned reference checkouts before publishing them. Failed downloads can be retried without altering any existing checkout.
- Correct two README statements: the decimator sample count holds from phase zero, not over an arbitrary window, and the December 7 FPGA bench used the pre-1.0 integrated RTL, not the 1.1 files.
- **Provenance:** name the models and agents used and how authorship divides; list the development-time source exposure, including a previously unlisted NES_MiSTer module listing; summarize a third-party similarity audit against ten projects.

## 1.1 (2026-12-09)

- **`unfiltered` output on `rp2a03`:** the nonlinear mix before the DC blocker, one master clock ahead of `sample`.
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
