// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module apu_output_filter_tb;
    reg clk = 0;
    always #10 clk = !clk;
    reg reset = 1, sample_ce = 0;
    reg [1:0] mode = 0;
    reg signed [15:0] sample = 0;
    wire signed [15:0] pcm;
    apu_output_filter dut (.pcm_valid(), .*);

    integer input_file, output_file, result, value, selection, index;
    initial begin
        input_file = $fopen("filter.in", "r");
        output_file = $fopen("filter.out", "w");
        if (!input_file || !output_file) $fatal(1, "missing filter stimulus or output");
        for (index = 0; index < 500000; index++) begin
            result = $fscanf(input_file, "%d %d", selection, value);
            if (result == -1 || (result == 0 && $feof(input_file))) begin
                $fclose(input_file);
                $fclose(output_file);
                if (index == 0) $fatal(1, "empty filter stimulus");
                $finish;
            end
            if (result != 2) $fatal(1, "malformed filter stimulus");
            @(negedge clk);
            reset = selection < 0;
            if (reset) selection = -1 - selection;
            else if (selection != int'(mode)) $fatal(1, "mode switch without fresh stimulus");
            mode = selection[1:0];
            sample = value[15:0];
            @(negedge clk);
            reset = 0;
            sample_ce = 1;
            @(negedge clk);
            sample_ce = 0;
            repeat (16) @(negedge clk);
            if (dut.state != 0) $fatal(1, "filter failed to finish before next sample");
            $fdisplay(output_file, "%0d", $signed(pcm));
        end
        $fatal(1, "filter stimulus exceeded limit");
    end
    initial #210_000_000 $fatal(1, "filter bench watchdog");
endmodule
