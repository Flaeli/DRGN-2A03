<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright 2026 Flaeli (Dragon Silicon) -->
# DRGN-2A03

**A Dragon Silicon project by Flaeli & Hyperion**

**Release 1.1**: adds the raw `unfiltered` mix output and an optional NES/Famicom output stage. See the [changelog](CHANGELOG.md).

**1.1.1 patch (unreleased):** preserves DMC sample configuration across reset, fixes output filter mode changes, and makes fresh reference downloads retryable.

I set out to build my own CPU and instruction set for another project, then realized how neat it might be to stash a 2A03 and 6502 core inside the FPGA to run as a soundcard of sorts. I hope to get my projects into real silicon someday, and perhaps this is the first gateway. Rebuilding the chipset from public sources seemed like an attainable goal, and if you need a 2A03 core to toss on your FPGA, I hope this proves useful and saves you a bunch of time.

My testbed is [this Altera Cyclone 10 LP (10CL016) dev board](https://www.amazon.com/gp/product/B0F4QJW8GY) with an I²S interface to get sound out. The core uses about 3,470 of the chip's 15,408 logic elements, so there should be room for the PPU (coming soon) as well. Good luck, and I hope you make something fun and wonderful from this. If it helps you, or if you have a request PLEASE open an issue and let me know, any feedback is greatly appreciated. —Flaeli

Developed under Flaeli’s direction with AI assistance from Hyperion and coding agents. AI assistance included writing RTL and test code, debugging, documentation, and release review. See [Provenance](PROVENANCE.md) for the sources and verification process.

An independent Dragon Silicon implementation of the digital NTSC Ricoh RP2A03G: a 6502-family CPU, audio processing unit (APU), DMA arbiter, and controller I/O in synthesizable SystemVerilog. The design keeps the CPU-visible bus cycles explicit, including dummy accesses, and exposes the five unmixed channel levels for integration. The production core has no ROM images, vendor primitives, or third-party HDL dependencies. It is not a complete NES or an official Nintendo or Ricoh product.

## What it implements

- **CPU:** all 256 opcode encodings: the official 6502 instruction set, unofficial NOPs, the read/modify/write combinations (SLO, RLA, SRE, RRA, DCP, ISC), LAX/SAX, ANC/ALR/ARR/AXS, XAA/LXA, LAS, AHX/TAS/SHX/SHY, the alternate immediate SBC, and JAM/KIL. The decimal flag can be stored but does not select BCD arithmetic. JAM halts instruction progression until reset, with bus reads modeled. Unstable opcodes use deterministic digital rules, not a model of analog bus contention.
- **APU:** two pulse channels with envelope, sweep and length counters; triangle with linear and length counters; noise with both LFSR modes; and DMC with direct level, playback, looping, DMA and IRQ. The frame sequencer supports four- and five-step operation. A fixed-point nonlinear mixer with a DC blocker provides a signed 16-bit sample alongside the raw DAC codes.
- **DMA:** writes to `$4014` schedule OAM DMA; halt and parity alignment precede the 256 read/write pairs to `$2004`. DMC and OAM contend on one physical bus; a DMC get takes priority over a conflicting OAM get. Halt, dummy and alignment cycles can expose the held read to other devices. DMC fetch, terminal-count/IRQ and synchronous data return are distinct events.
- **Interrupts and I/O:** active-low external IRQ and NMI; APU frame and DMC IRQs join the CPU interrupt path. `$4016` writes update the three OUT bits. `$4016`/`$4017` reads expose the controller selects and sample five external bits; external shift registers are not included. The digital bus keeper retains undriven bits with no decay. `$4015` status is read internally and does not replace the external pad byte. Diagnostic mode exposes DAC readback at `$4018`–`$401A` and triangle/lock control at `$401A`.
- **Output stage (optional, 1.1):** the raw nonlinear mix is available as `unfiltered` (before the core's DC blocker). `rtl/output/` adds an exact-rate 48 kHz decimator (`apu_resample48`) and a console response filter (`apu_output_filter`: RAW, NES 90 Hz/440 Hz high-pass + 14 kHz low-pass, or Famicom 37 Hz high-pass) that uses two 9-bit multipliers and no block RAM.

## Source layout

```text
rp2a03                    Package, reset sequencing and bus response
├── cpu6502               Instruction and bus-cycle sequencer
├── apu_dma               OAM and DMC arbitration
├── apu                   Register map and channel routing
│   ├── apu_frame         Frame sequencer and IRQ
│   ├── apu_pulse × 2     Duty, sweep and apu_env
│   ├── apu_triangle      Triangle sequencer and linear counter
│   ├── apu_noise         LFSR and apu_env
│   ├── apu_dmc           Delta playback and requests
│   └── apu_mixer         Nonlinear lookup tables and DC blocker
├── rp2a03_io             OUT, /OE, status mux and open bus
└── rp2a03_m2             Digital M2 output

rtl/output (optional)
├── apu_resample48        Exact-rate decimation to 48 kHz in 2A03 time
└── apu_output_filter     RAW / NES / FAMICOM console response at 48 kHz
```

Compile all 13 `rtl/2a03/*.sv` files with `rp2a03` as the top; add `rtl/output/*.sv` only if you use the output stage. No synthesis defines or external memory initialization files are needed. `sim/` contains the standalone benches; `tools/` contains the runners and the mixer generator.

## Integration

Use one master `clk` and a `phi` **clock enable**, not a second clock. Pulse `phi` once per NTSC CPU cycle (approximately 1.789773 MHz). `reset` is active high and synchronous: hold it across a rising and a falling master edge to reset both the main logic and controller strobes. Keep asynchronous inputs within your design's synchronization and timing budget.

Package reset stops DMC playback and clears its pending IRQ but retains `$4010`, `$4012`, and `$4013`. The DMC DAC (`$4011`) retains bit 0 and clears bits 6:1. These registers start at zero at FPGA configuration via HDL register initialization; a target that does not implement power-up initialization must provide equivalent power-on state or have software initialize them before starting playback.

`addr`, `rw` (1 = read), and `dout` describe the **arbitrated physical transaction** at the rising edge with `phi=1`. Attach memory and side effects there, including for DMA and repeated reads. Assert `ext_selected` for a read responder at the *issuing* address, not for the delayed response. Capture external read data into `din` on that same edge and hold it until the next enabled edge. Do not use CPU `rdy` to gate external memory: it holds CPU reads, not writes or DMA. `REGISTER_RESPONSE=0` permits consecutive enables; `REGISTER_RESPONSE=1` captures the resolved response on idle master edges, so provide stable data at least one such edge before the next `phi`.

For controller I/O, settle `phi` and the bus decode before the preceding falling edge of `clk`; `/OE1` and `/OE2` are latched there. Return `joy1`/`joy2` in time for the enabled rising edge. The selects can hold across adjacent reads or briefly change as DMA changes the address, reproducing the tested G-revision controller bit deletion. For M2 use a periodic, sparse enable (up to 256 master clocks between enables); 24 gives 15 high master clocks per period. The default dense configuration can run bus cycles with `phi=1`, but M2 then stays low. Audio `sample` is registered three master edges after its `phi` issue edge.

Minimal instance for a system without controllers, external interrupt sources, or diagnostic mode. The system supplies `clk`, `reset`, `phi`, the address decode `mem_selected`, and the synchronous read return `mem_rdata`:

```systemverilog
wire [15:0] bus_addr;
wire        bus_read;
wire [7:0]  bus_wdata;
wire signed [15:0] audio_sample;

rp2a03 #(.REGISTER_RESPONSE(0)) core (
    .clk(clk), .reset(reset), .phi(phi),
    .nirq(1'b1), .nnmi(1'b1), .rdy(1'b1), .test_mode(1'b0),
    .addr(bus_addr), .rw(bus_read), .dout(bus_wdata),
    .din(mem_rdata), .ext_selected(mem_selected && bus_read),
    .joy1(5'b0), .joy2(5'b0),
    .m2(), .noe1(), .noe2(), .out_pins(),
    .sqa(), .sqb(), .triangle(), .noise(), .dmc(), .sample(audio_sample),
    .unfiltered()
);
```

`sample` is the mix with a ~70 Hz DC blocker, ready to use. `unfiltered` (new in 1.1) is the same nonlinear mix with no DC blocker, for systems that apply their own output response. If `phi` is sampled at rising edge E, `unfiltered` updates just after E+2 and `sample` just after E+3. This timing is unchanged from 1.1. With consecutive enables, delay `unfiltered` by one master clock if you need both values for the same CPU cycle in parallel. The port is appended last: named instances keep working, and positional instances need one extra trailing connection (an empty `,` is enough).

### Optional output stage

For 48 kHz audio with the console's output response, decimate the raw mix in 2A03 time and filter it:

```systemverilog
wire signed [15:0] raw_mix, pcm48, audio;
wire pcm48_ce, audio_valid;
// ... rp2a03 core ( ..., .unfiltered(raw_mix) );
apu_resample48 rate (.clk(clk), .reset(reset), .phi(phi),
                     .unfiltered(raw_mix), .pcm(pcm48), .pcm_ce(pcm48_ce));
apu_output_filter tone (.clk(clk), .reset(reset), .sample_ce(pcm48_ce),
                        .mode(2'd1),          // 0 RAW, 1 NES, 2 FAMICOM
                        .sample(pcm48), .pcm(audio), .pcm_valid(audio_valid));
```

`apu_resample48` counts `phi`, not wall time: starting from phase zero, after N cycles it has emitted ⌊N × 48000 / 1789773⌋ samples, allowing for its fixed output pipeline. Each sample is the mix level of its selected CPU cycle. An arbitrary observation window inherits the accumulator phase, so a short window can contain one more or one fewer sample. Space `phi` at least four master clocks apart. It point-samples without an anti-alias filter, like most players.

For `apu_output_filter`, space `sample_ce` pulses at least 16 master clocks apart and set `mode` to the desired mode on the input edge. The first sample in a different mode starts with zero filter history; changing `mode` does not discard a sample already in flight. Sample `pcm` on each rising edge with `pcm_valid` high (two consecutive high edges carry two frames). RAW normally passes through on the input edge; if a previous filtered frame is due on that edge, the RAW frame follows one clock later. Reset discards pending frames. Put a FIFO after the filter if the consumer (I²S, USB) runs on wall time.

### Running from memory that can stall

If program or sample memory can stall (external flash, PSRAM, a cache), **don't** stall the core with `rdy`: that holds CPU reads while the APU keeps running, which shifts register writes against the sound. Instead **withhold `phi`** until the data is ready, so the whole chip (CPU, APU, DMA, frame counter) freezes together and nothing it can observe depends on memory latency. Let `phi` run faster than 1.789773 MHz afterwards to catch up, and pace the average with an audio FIFO between `apu_resample48` (2A03 time) and the output (wall time): run while the FIFO is below its high-water mark, hold otherwise. The output stream is then a deterministic function of the program alone.

## Build and verification

Use Python 3, Git, Icarus Verilog (`iverilog` and `vvp`), Verilator with `--timing` support, GNU Make and a C++ toolchain. From the repository root:

```sh
verilator --lint-only --top-module rp2a03 rtl/2a03/*.sv
python3 tools/test_2a03.py
```

Run gates individually with `python3 tools/test_cpu.py`, `python3 tools/test_output.py` (output stage), `python3 tools/apu_roms.py` (APU), or `python3 tools/apu_roms.py --cpu`, `--dma` or `--joy`. The first full run fetches the exact revisions in [PROVENANCE.md](PROVENANCE.md); allow about 2 GiB of free disk for local checkouts, decoded vector cache and simulator products. These stay under ignored `build/`. To check the complete generated mixer file, run `python3 tools/apu_tables.py --check`; omit `--check` to regenerate it.

New reference downloads use an atomic no-replace directory rename (Linux, macOS, or Windows on a supporting filesystem). If a checkout left by an older fetcher is incomplete, the tool leaves it untouched; inspect it and move it aside before retrying.

### Release 1.1 results

Full `tools/test_2a03.py` on 2026-12-09 (Python 3.13.5, Verilator 5.032, Icarus Verilog 12.0, GCC 14.2.0), exit 0, with
pinned references identical to 1.0. Every 1.0 gate reproduced its 1.0 result:

| Gate | Observed result |
|---|---|
| CPU instruction vectors | **2,560,000 / 2,560,000** |
| CPU / APU / DMA / controller ROMs | **32 / 32**, **14 / 14**, **7 / 7**, **4 / 4**; controller characterization unchanged (59 conflicts, 14 errors per 1,000) |
| Directed tests, lint, mixer tables | all pass, unchanged |
| `apu_resample48` | 400,000 CPU cycles with random `phi` spacing of 4–28 master clocks → exactly **10,727** samples, each equal to its cycle's mixer level. A deliberately mis-timed variant (one edge early) is rejected. |
| `apu_output_filter` | **15** step and tone cases, 153,984 samples: tones within **0.003 dB / 0.013°** of the analytic response; step error ≤ 8.9 LSB (limit 12) |

The 1.0 table below is kept for reference.

### Initial release results

Measured from a fresh standalone checkout with empty dependency and build caches, using Python 3.13.5, Verilator 5.032, Icarus Verilog 12.0 and GCC 14.2.0. The full suite exited 0.

| Gate | Observed result |
|---|---|
| CPU instruction vectors | **2,560,000 / 2,560,000**; exactly 10,000 for each of 256 opcodes |
| CPU ROMs | **32 / 32** |
| APU ROMs | **14 / 14** |
| DMA ROMs | **7 / 7** |
| Controller ROMs | **4 / 4**; characterization ROMs measured 59 conflicts and 14 errors per 1,000 in their respective fixtures |
| Directed tests | **6 Icarus runs** plus directed CPU RDY/IRQ/NMI checks; 514 OAM traces, 8 delayed DMC load cases, 8 package `/OE` scenarios in each of 3 configurations |
| Verilator lint | Standalone `rp2a03` passed without warnings |
| Mixer consistency | Full generated file matched; 31 pulse and 203 triangle/noise/DMC entries |

The separate Verilator ROM-bench builds emitted nonfatal `TIMESCALEMOD` warnings because the timed bench declares a timescale and the delay-free production modules do not. For an independent rerun with no converted-vector cache reuse, start from a fresh checkout or remove the locally generated `build/cpu-vectors/` directory first.

## FPGA bench validation

An integrated sound build containing the 2A03 RTL of December 7, 2026, before the 1.0 extraction, was fitted on an Intel Cyclone 10 LP (`10CL016YE144C8G`). On that date, the integrated image passed the JTAG IDCODE and BYPASS checks and loaded into the FPGA without an SVF mismatch. After reset, audio traveled from the FPGA over I²S to a Pico USB audio bridge. Flaeli listened to every segment of the test sequence and confirmed it sounded correct. This was an end-to-end playback check on physical hardware, not an exhaustive electrical or cycle-level test.

In a separate simulation regression, two successive revisions of that build matched in their board-level I²S renders, byte for byte across 959,999 signed 16-bit stereo frames at 48 kHz. This compared two simulated builds, **not** a physical FPGA capture against simulation.

The FPGA evidence applies to that integrated build. The `unfiltered` port and `rtl/output/` stage added in 1.1, and the 1.1.1 DMC reset changes, are verified in simulation only. The standalone release suite above was run in simulation; no new standalone bitstream was fitted or loaded for this release. Board files, bitstreams, and audio are not included.

## Accuracy boundaries

The instruction vectors check bus address, direction and data per cycle, end registers and specified RAM. They are not an interrupt or DMA oracle. The ROM harness uses a fixed-phase, non-rendering PPU/I/O model with no mapper emulation; the controller ROMs happen to use fixed PRG and a single CHR bank. Controller conflict counts characterize that fixture, not all NES systems. The unstable `$AB` (LXA/ATX) expectation is intentionally the NES `$FF` behavior (A=X=operand); the harness adjusts the expected A/X/N/Z for just that opcode while retaining the vector bus checks. Other undocumented opcodes are deterministic; behavior on every part and at every voltage is not implied.

Only tested timings and contention windows are qualified. Further work includes rare DMC stop/restart races and other 2A03/2A07 revisions. A digital M2 pulse and sampled I/O are not electrical pad timing; there is no oscillator, metastability, analog bus decay or original DAC/output network. The mixer tables are the NESdev nonlinear approximation. The optional output filter models the documented first-order corners of the console output path, not its exact analog network, component tolerances or the Famicom expansion-audio path.

## References and license

See [PROVENANCE.md](PROVENANCE.md) for the NESdev references, pinned tests, historical CC0 die-model comparison and independent-development policy. Original source is Copyright 2026 Flaeli (Dragon Silicon), under the [Apache License 2.0](LICENSE).
