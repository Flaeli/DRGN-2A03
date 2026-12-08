// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
// All positions are in CPU cycles. Q/H are enables sampled with phi.
module apu_frame(input wire clk,reset,phi,put,wr,rd_status,input wire [7:0] data,
                 output wire quarter,half,output reg irq);
    reg [15:0] count;
    reg mode, inhibit;
    reg last_mode = 0, last_inhibit = 0;
    reg [2:0] delay_count;
    wire restart = delay_count == 1;
    wire last = mode ? count == 37280 : count == 29828;
    assign half = restart ? last_mode : (count == 14912 || last);
    assign quarter = half || (!restart && (count == 7456 || count == 22370));
    always @(posedge clk) begin
        if (reset) begin
            count <= 0; irq <= 0; mode <= last_mode; inhibit <= last_inhibit;
            delay_count <= 0;
        end else if (phi) begin
            if (rd_status) irq <= 0;
            if (!mode && !inhibit && count >= 29827 && count <= 29829) irq <= 1;
            // The delayed write pulse itself is the first sequencer CPU cycle.
            if (restart) count <= 1;
            else if (mode ? count == 37281 : count == 29829) count <= 0;
            else count <= count + 1'b1;
            if (restart) mode <= last_mode;
            if (delay_count != 0) delay_count <= delay_count - 1'b1;
            if (wr) begin
                last_mode <= data[7]; last_inhibit <= data[6]; inhibit <= data[6];
                if (data[6]) irq <= 0;
                delay_count <= put ? 3 : 4;
            end
        end
    end
endmodule
