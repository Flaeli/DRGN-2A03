// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
// apu_resample48 + apu_mixer: exact sample count and pipeline alignment.
`timescale 1ns/1ps
module apu_resample48_tb;
    localparam longint CPU_HZ = 1789773, PCM_HZ = 48000;
    localparam int CYCLES = 400000;
    reg clk = 0;
    always #10 clk = !clk;
    reg reset = 1, phi = 0;
    reg [3:0] p1 = 0, p2 = 0, t = 0, n = 0;
    reg [6:0] d = 0;
    wire signed [15:0] sample, unfiltered, pcm;
    wire pcm_ce;
    apu_mixer mixer (clk, reset, phi, p1, p2, t, n, d, sample, unfiltered);
    apu_resample48 dut (.clk(clk), .reset(reset), .phi(phi), .unfiltered(unfiltered), .pcm(pcm), .pcm_ce(pcm_ce));

    // Expected value for each selected CPU cycle, captured once the mixer has
    // settled for that cycle (just before the next phi).
    longint phase = 0, emitted = 0, selected = 0;
    reg signed [15:0] expect_q [$];
    integer spacing, gap, i, errors = 0;
    bit pending = 0;
    initial begin
        repeat (4) @(negedge clk);
        reset = 0;
        // Prime both ports with silence, then issue distinct levels on two
        // consecutive enables. Observe the published +2/+3 port latencies.
        phi = 1;
        @(negedge clk); phi = 0;
        repeat (4) @(negedge clk);
        phi = 1; p1 = 1;
        @(negedge clk);
        if ({unfiltered,sample} !== {16'd0,16'd0}) $fatal(1,"issue edge changed mix");
        p1 = 2;
        @(negedge clk); phi = 0;
        if ({unfiltered,sample} !== {16'd0,16'd0}) $fatal(1,"mix changed before issue + 2");
        @(negedge clk);
        if ({unfiltered,sample} !== {16'd380,16'd0}) $fatal(1,"first raw sample latency");
        @(negedge clk);
        if ({unfiltered,sample} !== {16'd752,16'd380}) $fatal(1,"adjacent enables aliased");
        @(negedge clk);
        if ({unfiltered,sample} !== {16'd752,16'd752}) $fatal(1,"second DC-blocked sample latency");
        reset = 1;
        @(negedge clk); reset = 0;
        repeat (4) @(negedge clk);
        for (i = 0; i < CYCLES; i++) begin
            // Present new channel levels and issue phi.
            p1 = $urandom; p2 = $urandom; t = $urandom; n = $urandom; d = $urandom;
            phi = 1;
            pending = phase >= CPU_HZ - PCM_HZ;
            phase = pending ? phase - (CPU_HZ - PCM_HZ) : phase + PCM_HZ;
            @(negedge clk);
            phi = 0;
            spacing = 4 + ($urandom % 25);              // 4..28 master clocks
            for (gap = 1; gap < spacing; gap++) @(negedge clk);
            if (pending) begin
                expect_q.push_back(unfiltered);          // settled level of this cycle
                selected++;
            end
        end
        repeat (8) @(negedge clk);
        if (emitted != selected) $fatal(1, "emitted %0d, selected %0d", emitted, selected);
        if (selected != (CYCLES * PCM_HZ) / CPU_HZ) $fatal(1, "count %0d != floor(%0d*%0d/%0d)", selected, CYCLES, PCM_HZ, CPU_HZ);
        for (i = 0; i < selected; i++) if (got_q[i] !== expect_q[i]) errors++;
        if (errors) $fatal(1, "%0d misaligned samples", errors);
        $display("PASS apu_resample48: %0d CPU cycles, %0d samples = floor(N*48000/1789773), all aligned to their cycle's mixer level",
                 CYCLES, emitted);
        $finish;
    end
    reg signed [15:0] got_q [$];
    always @(posedge clk) if (pcm_ce) begin
        got_q.push_back(pcm);
        emitted++;
    end
    initial #2_000_000_000 $fatal(1, "watchdog");
endmodule
