// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
// A clock enable marks the end of the high data phase. Measure the spacing
// between enables and dither low widths to 3/8 of the interval. Assumes a
// periodic input or adjacent integer periods (e.g. 27/28 clocks at 50 MHz).
module rp2a03_m2(input wire clk,reset,phi,test_mode,output reg m2=0);
    reg [7:0] age=0,low_width=10;
    reg [2:0] fraction=0;
    wire [8:0] interval={1'b0,age}+9'd1;
    wire [10:0] scaled={2'b0,interval}+{1'b0,interval,1'b0}+{8'b0,fraction};
    always @(posedge clk) begin
        if(reset && !test_mode) begin age<=0; low_width<=10; fraction<=0; m2<=0; end
        else if(phi) begin
            age<=0; {low_width,fraction}<=scaled; m2<=0;
        end else begin
            if(!(&age)) age<=age+1'b1;
            if(interval>={1'b0,low_width}) m2<=1;
        end
    end
endmodule
