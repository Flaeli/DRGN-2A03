// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module apu_output_modes_tb;
    reg clk=0, reset=1, sample_ce=0;
    always #10 clk=~clk;
    reg [1:0] mode=0;
    reg signed [15:0] sample=0;
    wire signed [15:0] pcm;
    wire pcm_valid;
    apu_output_filter dut (.*);

    integer emitted=0, cycle=0;
    integer expected[0:6], deadline[0:6];
    always @(posedge clk) if (!reset) begin
        if (pcm_valid === 1'b1) begin
            if (emitted>=7 || cycle!=deadline[emitted] || $isunknown(pcm) ||
                int'(pcm)<expected[emitted]-1 || int'(pcm)>expected[emitted]+1)
                $fatal(1,"frame %0d at cycle %0d: PCM=%0d",emitted,cycle,pcm);
            emitted=emitted+1;
        end else if (pcm_valid !== 1'b0 || (emitted<7 && cycle>=deadline[emitted]))
            $fatal(1,"missing valid for frame %0d at cycle %0d",emitted,cycle);
        cycle=cycle+1;
    end

    task send(input [1:0] selection, input signed [15:0] value, input integer gap);
        mode=selection; sample=value; sample_ce=1;
        @(negedge clk); sample_ce=0;
        repeat(gap-1) @(negedge clk);
    endtask

    initial begin
        // First-sample responses from the published corners with zero history.
        expected[0]=-321;   deadline[0]=0;
        expected[1]=6561;   deadline[1]=32;
        expected[2]=2222;   deadline[2]=33;
        expected[3]=6561;   deadline[3]=64;
        expected[4]=11971;  deadline[4]=70;
        expected[5]=-6561;  deadline[5]=96;
        expected[6]=-11971; deadline[6]=102;
        repeat(2) @(negedge clk); reset=0;
        send(0,-321,16);
        send(1,12000,16);  // RAW -> NES on sample_ce
        send(0,2222,16);   // RAW arrives as the preceding NES result is consumed
        send(1,12000,4);
        mode=2;           // Request a different mode while NES is still processing
        repeat(12) @(negedge clk);
        send(2,12000,16);
        send(1,-12000,16);
        send(2,-12000,16);
        repeat(16) @(negedge clk);
        if (emitted!=7) $fatal(1,"expected seven frames, got %0d",emitted);
        $display("PASS filter mode changes: seven ordered PCM frames with valid strobes at minimum spacing");
        $finish;
    end
    initial #4000 $fatal(1,"mode bench watchdog");
endmodule