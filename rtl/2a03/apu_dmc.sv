// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
module apu_dmc(input wire clk,reset,phi,lock_channels,wr,input wire [4:0] addr,input wire [7:0] data,
               output wire req,load_sample,output reg [15:0] dma_addr,input wire get,ack,input wire [7:0] dma_data,
               output wire active,output reg irq,output wire [6:0] level);
    function automatic [8:0] period(input [3:0] idx);
        case (idx)
            0: period=428;
            1: period=380;
            2: period=340;
            3: period=320;
            4: period=286;
            5: period=254;
            6: period=226;
            7: period=214;
            8: period=190;
            9: period=160;
            10: period=142;
            11: period=128;
            12: period=106;
            13: period=84;
            14: period=72;
            15: period=54;
        endcase
    endfunction
    // $4010/$4012/$4013 have power-on defaults but survive package reset.
    reg irq_enable=0,loop_sample=0;
    reg [3:0] index_reg=0;
    reg [7:0] start_reg=0,length_reg=0;
    reg full,silent;
    reg [9:0] timer; // includes the initial traversal of the nine-bit frequency LFSR
    reg [6:0] dac=0;
    // W4011 directly loads the DAC during the write data phase, before the
    // trailing bus edge. Keep that value after the register is deselected.
    assign level=(phi && !reset && wr && addr==17) ? data[6:0] : dac;
    reg [7:0] buffer_byte,shift;
    reg [11:0] remaining;
    reg [2:0] bit_index;
    assign active=remaining!=0;
    assign req=active && !full;
    wire start_sample=wr && addr==21 && data[4] && !active;
    // A restart with a buffered byte waits for the ordinary reload cadence.
    assign load_sample=start_sample && !full;
    always @(posedge clk) begin
        if (reset) begin
            timer<=1020;
            buffer_byte<=0; shift<=0; bit_index<=0; remaining<=0; full<=0; silent<=1;
            // $4011 retains its low bit on reset, unlike at power-on.
            dac[6:1]<=0; irq<=0; dma_addr<=16'hc000;
        end else if (phi) begin
            if (timer==0) begin
                timer<={1'b0,period(index_reg)}-1'b1;
                if (!lock_channels && !silent) begin
                    if (shift[0] && dac<=125) dac<=dac+7'd2;
                    if (!shift[0] && dac>=2) dac<=dac-7'd2;
                end
                shift<={1'b0,shift[7:1]};
                if (bit_index==7) begin
                    silent<=!full; full<=0;
                    if (full) shift<=ack ? dma_data : buffer_byte;
                end
                bit_index<=bit_index+1'b1;
            end else timer<=timer-1'b1;
            // The bus issue ends the sample (status/IRQ visible on the next
            // cycle); a synchronous memory supplies that byte one cycle later.
            if (ack) buffer_byte<=dma_data;
            if (req && get) begin
                full<=1;
                dma_addr<={1'b1,dma_addr[14:0]+1'b1};
                remaining<=remaining-1'b1;
                if (remaining==1) begin
                    if (loop_sample) begin dma_addr<={2'b11,start_reg,6'b0}; remaining<={length_reg,4'b0001}; end
                    else if (irq_enable) irq<=1;
                end
            end
            if (wr) case (addr)
                16: begin irq_enable<=data[7]; loop_sample<=data[6]; index_reg<=data[3:0]; if (!data[7]) irq<=0; end
                17: dac<=data[6:0];
                18: start_reg<=data;
                19: length_reg<=data;
                21: begin
                    irq<=0;
                    if (!data[4]) remaining<=0;
                    else if (start_sample) begin dma_addr<={2'b11,start_reg,6'b0}; remaining<={length_reg,4'b0001}; end
                end
                default: ;
            endcase
        end
    end
endmodule
