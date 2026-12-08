// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
module apu_noise(input wire clk,reset,phi,lock_channels,quarter,live,wr,input wire [1:0] addr,
                 input wire [7:0] data,output wire halt,output wire [3:0] level);
    function automatic [11:0] period(input [3:0] idx);
        case (idx)
            0: period=4;
            1: period=8;
            2: period=16;
            3: period=32;
            4: period=64;
            5: period=96;
            6: period=128;
            7: period=160;
            8: period=202;
            9: period=254;
            10: period=380;
            11: period=508;
            12: period=762;
            13: period=1016;
            14: period=2034;
            15: period=4068;
        endcase
    endfunction
    reg [5:0] control;
    reg mode;
    reg [3:0] index_reg;
    // No reset transistor on the random shifter. All-zero power-up escapes
    // via the NOR detector. The frequency LFSR, unlike this register, clears.
    reg [14:0] shift=0;
    reg [11:0] timer;
    wire [3:0] volume;
    assign halt=control[5];
    assign level=lock_channels || (live && !shift[0]) ? volume : 4'b0;
    apu_env env(clk,reset,phi,quarter,wr && addr==3,control,volume);
    always @(posedge clk) begin
        if (reset) begin control<=0; mode<=0; index_reg<=0; // 11-bit maximal LFSR winds from zero to its first reload
            // in 2047 APU periods; use an equivalent binary down counter.
            timer<=4093; end
        else if (phi) begin
            if (timer==0) begin
                timer<=period(index_reg)-1'b1;
                shift<={!lock_channels && ((shift==0) || (shift[0]^(mode ? shift[6] : shift[1]))),shift[14:1]};
            end else timer<=timer-1'b1;
            if (wr && addr==0) control<=data[5:0];
            if (wr && addr==2) begin mode<=data[7]; index_reg<=data[3:0]; end
        end
    end
endmodule
