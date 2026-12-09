// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
module apu(input wire clk,reset,phi,wr,rd,input wire [4:0] addr,input wire [7:0] data,
           output wire [7:0] status,output wire irq,output wire dma_req,dma_load,output wire [15:0] dma_addr,
           input wire test_write,dma_get,dma_ack,input wire [7:0] dma_data,
           output wire [3:0] sqa,sqb,triangle,noise,output wire [6:0] dmc,
           output wire signed [15:0] sample
           , output wire signed [15:0] unfiltered
           );
    function automatic [7:0] length_value(input [4:0] idx);
        case (idx)
            0: length_value=10;
            1: length_value=254;
            2: length_value=20;
            3: length_value=2;
            4: length_value=40;
            5: length_value=4;
            6: length_value=80;
            7: length_value=6;
            8: length_value=160;
            9: length_value=8;
            10: length_value=60;
            11: length_value=10;
            12: length_value=14;
            13: length_value=12;
            14: length_value=26;
            15: length_value=14;
            16: length_value=12;
            17: length_value=16;
            18: length_value=24;
            19: length_value=18;
            20: length_value=48;
            21: length_value=20;
            22: length_value=96;
            23: length_value=22;
            24: length_value=192;
            25: length_value=24;
            26: length_value=72;
            27: length_value=26;
            28: length_value=16;
            29: length_value=28;
            30: length_value=32;
            31: length_value=30;
        endcase
    endfunction
    reg lock_channels;
    always @(posedge clk) if(reset) lock_channels<=0; else if(phi && test_write) lock_channels<=data[7];
    reg put;
    always @(posedge clk) if (reset) put<=0; else if (phi) put<=!put;
    wire quarter,half,frame_irq,dmc_irq,dmc_active;
    apu_frame frame(clk,reset,phi,put,wr && addr==23,rd && addr==21,data,quarter,half,frame_irq);
    wire [3:0] live,halt;
    reg [3:0] enabled;
    always @(posedge clk) if (reset) enabled<=0; else if (phi && wr && addr==21) enabled<=data[3:0];
    genvar i;
    generate for (i=0;i<4;i=i+1) begin: lengths
        reg [7:0] length;
        assign live[i]=length!=0;
        always @(posedge clk) begin
            if (reset) length<=0;
            else if (phi) begin
                if (wr && addr==21 && !data[i]) length<=0;
                else if (wr && addr==4*i+3 && enabled[i] && (!half || !live[i])) length<=length_value(data[7:3]);
                else if (half && live[i] && !halt[i]) length<=length-1'b1;
            end
        end
    end endgenerate
    apu_pulse #(.FIRST(1)) p1(clk,reset,phi,lock_channels,put,quarter,half,live[0],wr && addr[4:2]==0,addr[1:0],data,halt[0],sqa);
    apu_pulse p2(clk,reset,phi,lock_channels,put,quarter,half,live[1],wr && addr[4:2]==1,addr[1:0],data,halt[1],sqb);
    apu_triangle tr(clk,reset,phi,lock_channels,test_write,quarter,live[2],wr && addr[4:2]==2,addr[1:0],data,halt[2],triangle);
    apu_noise ns(clk,reset,phi,lock_channels,quarter,live[3],wr && addr[4:2]==3,addr[1:0],data,halt[3],noise);
    apu_dmc dm(clk,reset,phi,lock_channels,wr,addr,data,dma_req,dma_load,dma_addr,dma_get,dma_ack,dma_data,dmc_active,dmc_irq,dmc);
    assign irq=frame_irq || dmc_irq;
    assign status={dmc_irq,frame_irq,1'b0,dmc_active,live};
    apu_mixer mix(clk,reset,phi,sqa,sqb,triangle,noise,dmc,sample
                  ,unfiltered
                  );
endmodule
