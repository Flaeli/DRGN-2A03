// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
// NTSC DMA bus arbitration. A phase names the upcoming transaction, not a
// generated clock. addr/rw are visible even on a halt/dummy/alignment cycle.
module apu_dma(input wire clk,reset,phi,req,load_sample,
    input wire [15:0] cpu_addr, sample_addr, input wire cpu_rw,
    input wire [7:0] cpu_out, bus_response,
    output wire [15:0] addr, output wire rw, output wire [7:0] dout,
    output wire ready,fetch,ack);
    reg put;
    reg sprite_pending,sprite_active,have_byte;
    reg [7:0] page,index;
    localparam IDLE=0, WAIT_READ=1, DUMMY=2, GET=3;
    reg [1:0] state;
    reg [2:0] load_delay;
    reg returned;
    wire load_due=load_delay==1;
    wire start=req && !returned && (load_due || (load_delay==0 && put));
    wire halt_dmc=state==WAIT_READ || (state==IDLE && start);
    wire dmc_get=state==GET && !put;
    wire oam_get=sprite_active && !put && !dmc_get;
    wire oam_put=sprite_active && put && have_byte;
    assign ready=!(cpu_rw && (sprite_pending || sprite_active || halt_dmc || state!=IDLE));
    assign addr=dmc_get ? sample_addr : oam_get ? {page,index} : oam_put ? 16'h2004 : cpu_addr;
    assign rw=cpu_rw && !oam_put;
    assign dout=oam_put ? bus_response : cpu_out;
    assign fetch=phi && dmc_get;
    assign ack=phi && returned;
    always @(posedge clk) begin
        if(reset) begin
            put<=0; state<=IDLE; load_delay<=0; returned<=0;
            sprite_pending<=0; sprite_active<=0; have_byte<=0; index<=0; page<=0;
        end else if(phi) begin
            put<=!put; returned<=dmc_get;
            if(load_delay!=0) load_delay<=load_delay-1'b1;
            if(load_sample) load_delay<=put ? 3 : 4;
            case(state)
                IDLE: if(start) state<=cpu_rw ? DUMMY : WAIT_READ;
                WAIT_READ: if(!req) state<=IDLE; else if(cpu_rw) state<=DUMMY;
                DUMMY: state<=GET;
                GET: if(dmc_get) state<=IDLE;
            endcase
            if(!cpu_rw && cpu_addr==16'h4014) begin
                page<=cpu_out; index<=0; sprite_pending<=1;
            end
            if(sprite_pending && cpu_rw) begin sprite_pending<=0; sprite_active<=1; end
            if(oam_get) have_byte<=1;
            if(oam_put) begin
                have_byte<=0; index<=index+1'b1;
                if(&index) sprite_active<=0;
            end
        end
    end
endmodule
