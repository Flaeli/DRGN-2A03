// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
//
// Exact-rate decimator from 2A03 time to a fixed output rate (default 48 kHz).
// A fractional accumulator selects one CPU cycle in every CPU_HZ/PCM_HZ, so
// over any window the number of output samples is exactly
// floor(cycles * PCM_HZ / CPU_HZ) (+1 for the first). It counts phi, not wall
// time: if the core is frozen (phi withheld), the output stream is unchanged,
// only delayed. Put a FIFO after it if the consumer runs on wall time.
//
// Connect `unfiltered` from rp2a03; pcm_ce pulses for one master clock when
// that value belongs to the selected CPU cycle (three master edges after its
// phi, matching the mixer pipeline). phi must be spaced >= 4 master clocks.
// Point sampling: no anti-alias filter (the APU's own square waves alias, as
// in most players); feed pcm into apu_output_filter for the console response.
module apu_resample48 #(
    parameter [20:0] CPU_HZ = 21'd1789773,
    parameter [20:0] PCM_HZ = 21'd48000
) (
    input wire clk, reset, phi,
    input wire signed [15:0] unfiltered,
    output wire signed [15:0] pcm,
    output wire pcm_ce
);
    reg [20:0] phase;
    reg [2:0] delay;
    wire due = phase >= CPU_HZ - PCM_HZ;
    always @(posedge clk) begin
        if (reset) begin
            phase <= 0;
            delay <= 0;
        end else begin
            if (phi) phase <= due ? phase - (CPU_HZ - PCM_HZ) : phase + PCM_HZ;
            delay <= {delay[1:0], phi && due};
        end
    end
    assign pcm_ce = delay[2];
    assign pcm = unfiltered;
endmodule
