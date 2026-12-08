// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
module apu_env(input wire clk,reset,phi,quarter,start, input wire [5:0] control,
               output wire [3:0] volume);
    reg restart;
    reg [3:0] decay, divider;
    assign volume = control[4] ? control[3:0] : decay;
    always @(posedge clk) begin
        if (reset) begin restart<=0; decay<=0; divider<=0; end
        else if (phi) begin
            if (quarter) begin
                if (restart) begin decay<=15; divider<=control[3:0]; restart<=0; end
                else if (divider==0) begin
                    divider<=control[3:0];
                    if (decay!=0 || control[5]) decay<=decay-1'b1;
                end else divider<=divider-1'b1;
            end
            if (start) restart<=1;
        end
    end
endmodule
