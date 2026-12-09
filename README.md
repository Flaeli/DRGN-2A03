<!-- SPDX-License-Identifier: Apache-2.0 -->
<!-- Copyright 2026 Flaeli (Dragon Silicon) -->
# DRGN-2A03

**A Dragon Silicon project by Flaeli & Hyperion**

**Release 1.0**

I set out to build my own CPU and instruction set for another project, then realized how neat it might be to stash a 2A03 and 6502 core inside the FPGA to run as a soundcard of sorts. I hope to get my projects into real silicon someday, and perhaps this is the first gateway. Rebuilding the chipset from public sources seemed like an attainable goal, and if you need a 2A03 core to toss on your FPGA, I hope this proves useful and saves you a bunch of time.

My testbed is [this Altera Cyclone 10 LP (10CL016) dev board](https://www.amazon.com/gp/product/B0F4QJW8GY) with an I²S interface to get sound out. The core uses about 3,470 of the chip's 15,408 logic elements, so there should be room for the PPU (coming soon) as well. Good luck, and I hope you make something fun and wonderful from this. —Flaeli

Developed under Flaeli’s direction with AI assistance from Hyperion and coding agents. AI assistance included writing RTL and test code, debugging, documentation, and release review. See [Provenance](PROVENANCE.md) for the sources and verification process.

An independent Dragon Silicon implementation of the digital NTSC Ricoh RP2A03G: a 6502-family CPU, audio processing unit (APU), DMA arbiter, and controller I/O in synthesizable SystemVerilog. The design keeps the CPU-visible bus cycles explicit, including dummy accesses, and exposes the five unmixed channel levels for integration. The production core has no ROM images, vendor primitives, or third-party HDL dependencies. It is not a complete NES or an official Nintendo or Ricoh product.

## What it implements

- **CPU:** all 256 opcode encodings: the official 6502 instruction set, unofficial NOPs, the read/modify/write combinations (SLO, RLA, SRE, RRA, DCP, ISC), LAX/SAX, ANC/ALR/ARR/AXS, XAA/LXA, LAS, AHX/TAS/SHX/SHY, the alternate immediate SBC, and JAM/KIL. The decimal flag can be stored but does not select BCD arithmetic. JAM halts instruction progression until reset, with bus reads modeled. Unstable opcodes use deterministic digital rules, not a model of analog bus contention.
- **APU:** two pulse channels with envelope, sweep and length counters; triangle with linear and length counters; noise with both LFSR modes; and DMC with direct level, playback, looping, DMA and IRQ. The frame sequencer supports four- and five-step operation. A fixed-point nonlinear mixer with a DC blocker provides a signed 16-bit sample alongside the raw DAC codes.
- **DMA:** writes to `$4014` schedule OAM DMA; halt and parity alignment precede the 256 read/write pairs to `$2004`. DMC and OAM contend on one physical bus; a DMC get takes priority over a conflicting OAM get. Halt, dummy and alignment cycles can expose the held read to other devices. DMC fetch, terminal-count/IRQ and synchronous data return are distinct events.
- **Interrupts and I/O:** active-low external IRQ and NMI; APU frame and DMC IRQs join the CPU interrupt path. `$4016` writes update the three OUT bits. `$4016`/`$4017` reads expose the controller selects and sample five external bits; external shift registers are not included. The digital bus keeper retains undriven bits with no decay. `$4015` status is read internally and does not replace the external pad byte. Diagnostic mode exposes DAC readback at `$4018`–`$401A` and triangle/lock control at `$401A`.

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
```

Compile all 13 `rtl/2a03/*.sv` files with `rp2a03` as the top. No synthesis defines or external memory initialization files are needed. `sim/` contains the standalone benches; `tools/` contains the runners and the mixer generator.

## Integration

Use one master `clk` and a `phi` **clock enable**, not a second clock. Pulse `phi` once per NTSC CPU cycle (approximately 1.789773 MHz). `reset` is active high and synchronous: hold it across a rising and a falling master edge to reset both the main logic and controller strobes. Keep asynchronous inputs within your design's synchronization and timing budget.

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
    .sqa(), .sqb(), .triangle(), .noise(), .dmc(), .sample(audio_sample)
);
```

## Build and verification

Use Python 3, Git, Icarus Verilog (`iverilog` and `vvp`), Verilator with `--timing` support, GNU Make and a C++ toolchain. From the repository root:

```sh
verilator --lint-only --top-module rp2a03 rtl/2a03/*.sv
python3 tools/test_2a03.py
```

Run gates individually with `python3 tools/test_cpu.py`, `python3 tools/apu_roms.py` (APU), or `python3 tools/apu_roms.py --cpu`, `--dma` or `--joy`. The first full run fetches the exact revisions in [PROVENANCE.md](PROVENANCE.md); allow about 2 GiB of free disk for local checkouts, decoded vector cache and simulator products. These stay under ignored `build/`. To check the complete generated mixer file, run `python3 tools/apu_tables.py --check`; omit `--check` to regenerate it.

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

The same 13 production RTL files shipped here were fitted in the E3r DragonSound USB integration on an Intel Cyclone 10 LP (`10CL016YE144C8G`). On December 7, 2026, the integrated image passed the JTAG IDCODE and BYPASS checks and loaded into the FPGA without an SVF mismatch. After reset, audio traveled from the FPGA over I²S to a Pico USB audio bridge. Flaeli listened to every segment of the test sequence and confirmed it sounded correct. This was an end-to-end playback check on physical hardware, not an exhaustive electrical or cycle-level test.

In a separate simulation regression, the E3 and E3r board-level I²S renders matched byte for byte across 959,999 signed 16-bit stereo frames at 48 kHz. This compared two simulated builds, **not** a physical FPGA capture against simulation.

The FPGA evidence applies to the integrated build. The standalone release suite above was run in simulation; no new standalone bitstream was fitted or loaded for this release. Board files, bitstreams, and audio are not included.

## Accuracy boundaries

The instruction vectors check bus address, direction and data per cycle, end registers and specified RAM. They are not an interrupt or DMA oracle. The ROM harness uses a fixed-phase, non-rendering PPU/I/O model with no mapper emulation; the controller ROMs happen to use fixed PRG and a single CHR bank. Controller conflict counts characterize that fixture, not all NES systems. The unstable `$AB` (LXA/ATX) expectation is intentionally the NES `$FF` behavior (A=X=operand); the harness adjusts the expected A/X/N/Z for just that opcode while retaining the vector bus checks. Other undocumented opcodes are deterministic; behavior on every part and at every voltage is not implied.

Only tested timings and contention windows are qualified. Further work includes rare DMC stop/restart races and other 2A03/2A07 revisions. A digital M2 pulse and sampled I/O are not electrical pad timing; there is no oscillator, metastability, analog bus decay or original DAC/output network. The supplied mixer is an approximation, not a recreation of the console’s analog filtering.

## References and license

See [PROVENANCE.md](PROVENANCE.md) for the NESdev references, pinned tests, historical CC0 die-model comparison and independent-development policy. Original source is Copyright 2026 Flaeli (Dragon Silicon), under the [Apache License 2.0](LICENSE).
