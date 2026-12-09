// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
// Digital NTSC package. Issue the transaction on phi, supply synchronous
// memory data before the next phi. ext_selected describes the issue address.
module rp2a03 #(parameter REGISTER_RESPONSE=0)(input wire clk,reset,phi,nirq,nnmi,rdy,test_mode,
    output wire [15:0] addr, output wire rw, output wire [7:0] dout,
    input wire [7:0] din, input wire ext_selected,input wire [4:0] joy1,joy2,
    output wire m2,noe1,noe2,output wire [2:0] out_pins,
    output wire [3:0] sqa,sqb,triangle,noise,output wire [6:0] dmc,
    output wire signed [15:0] sample
    , output wire signed [15:0] unfiltered
    );
    wire [15:0] cpu_addr,dma_addr;
    wire [7:0] cpu_out,response,status;
    wire cpu_rw,dma_ready,fetch,ack,req,load_sample,irq,sync;
    wire ready=dma_ready && (rdy || !cpu_rw);
    reg held;
    reg [7:0] saved;
    // Sparse-CE hosts can retime a synchronous memory return on an idle
    // master edge. Dense (including phi=1) remains the default contract.
    wire [7:0] bus_byte,cpu_in;
    generate if(REGISTER_RESPONSE) begin : sparse
        reg [7:0] phys,core;
        always @(posedge clk) if(!phi) begin phys<=response; core<=held ? saved : response; end
        assign bus_byte=phys; assign cpu_in=core;
    end else begin : dense
        assign bus_byte=response; assign cpu_in=held ? saved : response;
    end endgenerate
    always @(posedge clk) begin
        if(reset) begin held<=0; saved<=0; end
        else if(phi) begin
            held<=!ready;
            if(!held && !ready) saved<=bus_byte;
        end
    end
    // The embedded core starts its seven bus cycles after the two-phase
    // reset release; APU dividers already count those two cycles.
    reg [1:0] reset_pipe;
    always @(posedge clk) if(reset) reset_pipe<=3; else if(phi) reset_pipe<=reset_pipe>>1;
    wire core_rdy=rdy && dma_ready;
    cpu6502 mos(clk,reset || reset_pipe[0],phi,core_rdy,irq || !nirq,!nnmi,cpu_in,cpu_addr,cpu_out,cpu_rw,sync);
    apu_dma dma(clk,reset,phi,req,load_sample,cpu_addr,dma_addr,cpu_rw,cpu_out,bus_byte,
                addr,rw,dout,dma_ready,fetch,ack);
    // The core supplies the high decode even when DMA drives the address pads.
    wire io_page=cpu_addr[15:5]==11'h200;
    // OAM's $2004 put drives the pad direction, not the APU register decoder.
    wire io_write=io_page && !cpu_rw;
    wire test_write=test_mode && io_write && addr[4:0]==26;
    apu nes(clk,reset,phi,io_write,io_page && rw,addr[4:0],dout,status,irq,
            req,load_sample,dma_addr,test_write,fetch,ack,bus_byte,sqa,sqb,triangle,noise,dmc,sample
            ,unfiltered
            );
    rp2a03_io io(clk,reset,phi,test_mode,io_page,rw,addr[4:0],dout,din,ext_selected,
                 joy1,joy2,status,sqa,sqb,triangle,noise,dmc,out_pins,noe1,noe2,response);
    rp2a03_m2 clock_pin(clk,reset,phi,test_mode,m2);
endmodule
