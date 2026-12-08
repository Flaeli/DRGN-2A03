// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
module apu_triangle(input wire clk,reset,phi,lock_channels,test_write,quarter,live,wr,input wire [1:0] addr,
                    input wire [7:0] data,output wire halt,output wire [3:0] level);
    reg [7:0] control = 0; // $4008 (notably length halt) survives soft reset
    reg [6:0] linear_count;
    reg reload;
    reg [4:0] step;
    reg [10:0] timer,period;
    assign halt=control[7];
    // PHI2 transparent load/step precedes the bus-end sample. A frequency
    // register write coincident with TFLOAD supplies the *new* reload bits.
    wire advance=!lock_channels && live && linear_count!=0 && timer==0;
    wire [4:0] visible=phi && !reset && test_write ? data[4:0] :
                       phi && !reset && advance ? step+5'd1 : step;
    assign level=visible[4] ? visible[3:0] : ~visible[3:0];
    always @(posedge clk) begin
        if (reset) begin linear_count<=0; reload<=0; step<=0; timer<=0; period<=0; end
        else if (phi) begin
            if (quarter) begin
                if (reload) linear_count<=control[6:0];
                else if (linear_count!=0) linear_count<=linear_count-1'b1;
                if (!control[7]) reload<=0;
            end
            if (timer==0) begin
                timer<={wr && addr==3 ? data[2:0] : period[10:8],
                        wr && addr==2 ? data : period[7:0]};
                if (!lock_channels && live && linear_count!=0) step<=step+1'b1;
            end else timer<=timer-1'b1;
            if (test_write) step<=data[4:0];
            if (wr) case (addr)
                0: control<=data;
                2: period[7:0]<=data;
                3: begin period[10:8]<=data[2:0]; reload<=1; end
                default: ;
            endcase
        end
    end
endmodule
