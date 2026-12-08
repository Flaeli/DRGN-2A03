// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
// A transaction is issued on phi. The external memory's response for that
// address remains valid until the next phi; all masks/selects are pipelined
// with it. The data keeper tracks physical pads (not internal $4015 data).
module rp2a03_io(input wire clk,reset,phi,test_mode,io_page,rw,
    input wire [4:0] regnum, input wire [7:0] dout,ext_data,
    input wire ext_selected, input wire [4:0] joy1,joy2,
    input wire [7:0] status, input wire [3:0] sqa,sqb,triangle,noise,
    input wire [6:0] dmc, output reg [2:0] out_pins,
    output reg noe1,noe2, output wire [7:0] response);
    wire read_joy1=rw && io_page && regnum==22;
    wire read_joy2=rw && io_page && regnum==23;
    // Qualify the decode before the issuing edge, after the previous
    // synchronous return has settled. Hold continuous selections across
    // DMA halt/dummy/alignment cycles, as the RP2A03G's ungated decoder does.
    always @(negedge clk) begin
        if(reset) {noe1,noe2}<=2'b11;
        else if(phi) {noe1,noe2}<={ !read_joy1, !read_joy2 };
    end
    reg [7:0] keeper, pad_bits, pad_mask, internal_bits,internal_mask;
    reg external_q,put,out_pending;
    reg [2:0] out_stage;
    // Wired-AND on simultaneously driven controller/ROM pins (digital model).
    wire [7:0] pads=external_q ? ext_data & (pad_bits | ~pad_mask) :
                                 (keeper & ~pad_mask) | (pad_bits & pad_mask);
    assign response=(pads & ~internal_mask) | (internal_bits & internal_mask);
    always @(posedge clk) begin
        if(reset) begin
            out_pins<=0; put<=0; out_pending<=0; out_stage<=0; keeper<=0; pad_bits<=0; pad_mask<=0;
            internal_bits<=0; internal_mask<=0; external_q<=0;
        end else if(phi) begin
            put<=!put;
            if(!put && out_pending) begin out_pins<=out_stage; out_pending<=0; end
            keeper<=pads; external_q<=rw && ext_selected;
            pad_mask<=0; pad_bits<=0; internal_mask<=0; internal_bits<=0;
            if(!rw) begin
                pad_bits<=dout; pad_mask<=8'hff;
                if(io_page && regnum==22) begin
                    out_stage<=dout[2:0]; out_pending<=put;
                    if(!put) out_pins<=dout[2:0];
                end
            end else if(io_page) begin
                if(read_joy1 || read_joy2) begin
                    pad_bits<={3'd0,read_joy1 ? joy1 : joy2}; pad_mask<=8'h1f;
                end
                if(test_mode) begin internal_bits<=pads; internal_mask<=8'hff; end
                case(regnum)
                  21: begin internal_bits<=(status & 8'hdf) | (pads & 8'h20); internal_mask<=8'hff; end
                  24: if(test_mode) internal_bits<={sqb,sqa};
                  25: if(test_mode) internal_bits<={noise,triangle};
                  26: if(test_mode) internal_bits<={pads[7],dmc};
                  default: ;
                endcase
            end
        end
    end
endmodule
