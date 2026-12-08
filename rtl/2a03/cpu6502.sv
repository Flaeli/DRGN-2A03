// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
// RP2A03 CPU. The sequencer names the response arriving from the previous
// accepted bus cycle. Each transition issues exactly one new bus transfer.
module cpu6502(input wire clk, reset, phi, rdy, irq, nmi,
               input wire [7:0] din, output reg [15:0] addr,
               output reg [7:0] dout, output reg rw, sync
`ifdef CPU_VECTOR_TEST
               ,input wire seed, input wire [15:0] seed_pc,
               input wire [7:0] seed_a,seed_x,seed_y,seed_s,seed_p,
               output wire [7:0] end_a,end_x,end_y,end_s,end_p,
               output wire [15:0] end_pc
`endif
);
    localparam [6:0] O_ADC=7'd0, O_ALR=7'd1, O_ANC=7'd2, O_AND=7'd3, O_ANE=7'd4, O_ARR=7'd5;
    localparam [6:0] O_ASL=7'd6, O_AXS=7'd7, O_BCC=7'd8, O_BCS=7'd9, O_BEQ=7'd10, O_BIT=7'd11;
    localparam [6:0] O_BMI=7'd12, O_BNE=7'd13, O_BPL=7'd14, O_BRK=7'd15, O_BVC=7'd16, O_BVS=7'd17;
    localparam [6:0] O_CLC=7'd18, O_CLD=7'd19, O_CLI=7'd20, O_CLV=7'd21, O_CMP=7'd22, O_CPX=7'd23;
    localparam [6:0] O_CPY=7'd24, O_DCP=7'd25, O_DEC=7'd26, O_DEX=7'd27, O_DEY=7'd28, O_EOR=7'd29;
    localparam [6:0] O_INC=7'd30, O_INX=7'd31, O_INY=7'd32, O_ISC=7'd33, O_JAM=7'd34, O_JMP=7'd35;
    localparam [6:0] O_JSR=7'd36, O_LAS=7'd37, O_LAX=7'd38, O_LDA=7'd39, O_LDX=7'd40, O_LDY=7'd41;
    localparam [6:0] O_LSR=7'd42, O_LXA=7'd43, O_NOP=7'd44, O_ORA=7'd45, O_PHA=7'd46, O_PHP=7'd47;
    localparam [6:0] O_PLA=7'd48, O_PLP=7'd49, O_RLA=7'd50, O_ROL=7'd51, O_ROR=7'd52, O_RRA=7'd53;
    localparam [6:0] O_RTI=7'd54, O_RTS=7'd55, O_SAX=7'd56, O_SBC=7'd57, O_SEC=7'd58, O_SED=7'd59;
    localparam [6:0] O_SEI=7'd60, O_SHA=7'd61, O_SHX=7'd62, O_SHY=7'd63, O_SLO=7'd64, O_SRE=7'd65;
    localparam [6:0] O_STA=7'd66, O_STX=7'd67, O_STY=7'd68, O_TAS=7'd69, O_TAX=7'd70, O_TAY=7'd71;
    localparam [6:0] O_TSX=7'd72, O_TXA=7'd73, O_TXS=7'd74, O_TYA=7'd75;
    localparam [3:0] M_abs=4'd0, M_acc=4'd1, M_ax=4'd2, M_ay=4'd3, M_imm=4'd4, M_imp=4'd5;
    localparam [3:0] M_ind=4'd6, M_ix=4'd7, M_iy=4'd8, M_rel=4'd9, M_zp=4'd10, M_zx=4'd11;
    localparam [3:0] M_zy=4'd12;
    localparam [5:0] S_READY=6'd0, S_FETCH=6'd1, S_IMPLIED=6'd2, S_OPER=6'd3, S_HI=6'd4, S_ZINDEX=6'd5;
    localparam [5:0] S_PTR=6'd6, S_PTRHI=6'd7, S_INDEX=6'd8, S_READ=6'd9, S_OLD=6'd10, S_WRITE=6'd11;
    localparam [5:0] S_BRANCH=6'd12, S_BRCROSS=6'd13, S_JSR_D=6'd14, S_JSR_H=6'd15, S_JSR_L=6'd16, S_JSR_END=6'd17;
    localparam [5:0] S_JMP_LO=6'd18, S_JMP_HI=6'd19, S_PULL_D=6'd20, S_PULL_V=6'd21, S_RT_LO=6'd22, S_RT_HI=6'd23;
    localparam [5:0] S_RTS_D=6'd24, S_INT_PAD=6'd25, S_INT_H=6'd26, S_INT_L=6'd27, S_INT_P=6'd28, S_VEC_LO=6'd29;
    localparam [5:0] S_VEC_HI=6'd30, S_RST1=6'd31, S_RST2=6'd32, S_RST3=6'd33, S_RST4=6'd34, S_RST5=6'd35;
    localparam [5:0] S_JAM1=6'd36, S_JAM2=6'd37, S_JAM3=6'd38, S_JAM4=6'd39, S_JAMMED=6'd40;
    function automatic [6:0] operation(input [7:0] code);
        case (code)
            8'h61,8'h65,8'h69,8'h6d,8'h71,8'h75,8'h79,
            8'h7d: operation=O_ADC;
            8'h4b: operation=O_ALR;
            8'h0b,8'h2b: operation=O_ANC;
            8'h21,8'h25,8'h29,8'h2d,8'h31,8'h35,8'h39,
            8'h3d: operation=O_AND;
            8'h8b: operation=O_ANE;
            8'h6b: operation=O_ARR;
            8'h06,8'h0a,8'h0e,8'h16,8'h1e: operation=O_ASL;
            8'hcb: operation=O_AXS;
            8'h90: operation=O_BCC;
            8'hb0: operation=O_BCS;
            8'hf0: operation=O_BEQ;
            8'h24,8'h2c: operation=O_BIT;
            8'h30: operation=O_BMI;
            8'hd0: operation=O_BNE;
            8'h10: operation=O_BPL;
            8'h00: operation=O_BRK;
            8'h50: operation=O_BVC;
            8'h70: operation=O_BVS;
            8'h18: operation=O_CLC;
            8'hd8: operation=O_CLD;
            8'h58: operation=O_CLI;
            8'hb8: operation=O_CLV;
            8'hc1,8'hc5,8'hc9,8'hcd,8'hd1,8'hd5,8'hd9,
            8'hdd: operation=O_CMP;
            8'he0,8'he4,8'hec: operation=O_CPX;
            8'hc0,8'hc4,8'hcc: operation=O_CPY;
            8'hc3,8'hc7,8'hcf,8'hd3,8'hd7,8'hdb,8'hdf: operation=O_DCP;
            8'hc6,8'hce,8'hd6,8'hde: operation=O_DEC;
            8'hca: operation=O_DEX;
            8'h88: operation=O_DEY;
            8'h41,8'h45,8'h49,8'h4d,8'h51,8'h55,8'h59,
            8'h5d: operation=O_EOR;
            8'he6,8'hee,8'hf6,8'hfe: operation=O_INC;
            8'he8: operation=O_INX;
            8'hc8: operation=O_INY;
            8'he3,8'he7,8'hef,8'hf3,8'hf7,8'hfb,8'hff: operation=O_ISC;
            8'h02,8'h12,8'h22,8'h32,8'h42,8'h52,8'h62,
            8'h72,8'h92,8'hb2,8'hd2,8'hf2: operation=O_JAM;
            8'h4c,8'h6c: operation=O_JMP;
            8'h20: operation=O_JSR;
            8'hbb: operation=O_LAS;
            8'ha3,8'ha7,8'haf,8'hb3,8'hb7,8'hbf: operation=O_LAX;
            8'ha1,8'ha5,8'ha9,8'had,8'hb1,8'hb5,8'hb9,
            8'hbd: operation=O_LDA;
            8'ha2,8'ha6,8'hae,8'hb6,8'hbe: operation=O_LDX;
            8'ha0,8'ha4,8'hac,8'hb4,8'hbc: operation=O_LDY;
            8'h46,8'h4a,8'h4e,8'h56,8'h5e: operation=O_LSR;
            8'hab: operation=O_LXA;
            8'h04,8'h0c,8'h14,8'h1a,8'h1c,8'h34,8'h3a,
            8'h3c,8'h44,8'h54,8'h5a,8'h5c,8'h64,8'h74,
            8'h7a,8'h7c,8'h80,8'h82,8'h89,8'hc2,8'hd4,
            8'hda,8'hdc,8'he2,8'hea,8'hf4,8'hfa,8'hfc: operation=O_NOP;
            8'h01,8'h05,8'h09,8'h0d,8'h11,8'h15,8'h19,
            8'h1d: operation=O_ORA;
            8'h48: operation=O_PHA;
            8'h08: operation=O_PHP;
            8'h68: operation=O_PLA;
            8'h28: operation=O_PLP;
            8'h23,8'h27,8'h2f,8'h33,8'h37,8'h3b,8'h3f: operation=O_RLA;
            8'h26,8'h2a,8'h2e,8'h36,8'h3e: operation=O_ROL;
            8'h66,8'h6a,8'h6e,8'h76,8'h7e: operation=O_ROR;
            8'h63,8'h67,8'h6f,8'h73,8'h77,8'h7b,8'h7f: operation=O_RRA;
            8'h40: operation=O_RTI;
            8'h60: operation=O_RTS;
            8'h83,8'h87,8'h8f,8'h97: operation=O_SAX;
            8'he1,8'he5,8'he9,8'heb,8'hed,8'hf1,8'hf5,
            8'hf9,8'hfd: operation=O_SBC;
            8'h38: operation=O_SEC;
            8'hf8: operation=O_SED;
            8'h78: operation=O_SEI;
            8'h93,8'h9f: operation=O_SHA;
            8'h9e: operation=O_SHX;
            8'h9c: operation=O_SHY;
            8'h03,8'h07,8'h0f,8'h13,8'h17,8'h1b,8'h1f: operation=O_SLO;
            8'h43,8'h47,8'h4f,8'h53,8'h57,8'h5b,8'h5f: operation=O_SRE;
            8'h81,8'h85,8'h8d,8'h91,8'h95,8'h99,8'h9d: operation=O_STA;
            8'h86,8'h8e,8'h96: operation=O_STX;
            8'h84,8'h8c,8'h94: operation=O_STY;
            8'h9b: operation=O_TAS;
            8'haa: operation=O_TAX;
            8'ha8: operation=O_TAY;
            8'hba: operation=O_TSX;
            8'h8a: operation=O_TXA;
            8'h9a: operation=O_TXS;
            8'h98: operation=O_TYA;
            default: operation=O_BRK;
        endcase
    endfunction
    function automatic [3:0] mode(input [7:0] code);
        case (code)
            8'h0c,8'h0d,8'h0e,8'h0f,8'h20,8'h2c,8'h2d,
            8'h2e,8'h2f,8'h4c,8'h4d,8'h4e,8'h4f,8'h6d,
            8'h6e,8'h6f,8'h8c,8'h8d,8'h8e,8'h8f,8'hac,
            8'had,8'hae,8'haf,8'hcc,8'hcd,8'hce,8'hcf,
            8'hec,8'hed,8'hee,8'hef: mode=M_abs;
            8'h0a,8'h2a,8'h4a,8'h6a: mode=M_acc;
            8'h1c,8'h1d,8'h1e,8'h1f,8'h3c,8'h3d,8'h3e,
            8'h3f,8'h5c,8'h5d,8'h5e,8'h5f,8'h7c,8'h7d,
            8'h7e,8'h7f,8'h9c,8'h9d,8'hbc,8'hbd,8'hdc,
            8'hdd,8'hde,8'hdf,8'hfc,8'hfd,8'hfe,8'hff: mode=M_ax;
            8'h19,8'h1b,8'h39,8'h3b,8'h59,8'h5b,8'h79,
            8'h7b,8'h99,8'h9b,8'h9e,8'h9f,8'hb9,8'hbb,
            8'hbe,8'hbf,8'hd9,8'hdb,8'hf9,8'hfb: mode=M_ay;
            8'h09,8'h0b,8'h29,8'h2b,8'h49,8'h4b,8'h69,
            8'h6b,8'h80,8'h82,8'h89,8'h8b,8'ha0,8'ha2,
            8'ha9,8'hab,8'hc0,8'hc2,8'hc9,8'hcb,8'he0,
            8'he2,8'he9,8'heb: mode=M_imm;
            8'h00,8'h02,8'h08,8'h12,8'h18,8'h1a,8'h22,
            8'h28,8'h32,8'h38,8'h3a,8'h40,8'h42,8'h48,
            8'h52,8'h58,8'h5a,8'h60,8'h62,8'h68,8'h72,
            8'h78,8'h7a,8'h88,8'h8a,8'h92,8'h98,8'h9a,
            8'ha8,8'haa,8'hb2,8'hb8,8'hba,8'hc8,8'hca,
            8'hd2,8'hd8,8'hda,8'he8,8'hea,8'hf2,8'hf8,
            8'hfa: mode=M_imp;
            8'h6c: mode=M_ind;
            8'h01,8'h03,8'h21,8'h23,8'h41,8'h43,8'h61,
            8'h63,8'h81,8'h83,8'ha1,8'ha3,8'hc1,8'hc3,
            8'he1,8'he3: mode=M_ix;
            8'h11,8'h13,8'h31,8'h33,8'h51,8'h53,8'h71,
            8'h73,8'h91,8'h93,8'hb1,8'hb3,8'hd1,8'hd3,
            8'hf1,8'hf3: mode=M_iy;
            8'h10,8'h30,8'h50,8'h70,8'h90,8'hb0,8'hd0,
            8'hf0: mode=M_rel;
            8'h04,8'h05,8'h06,8'h07,8'h24,8'h25,8'h26,
            8'h27,8'h44,8'h45,8'h46,8'h47,8'h64,8'h65,
            8'h66,8'h67,8'h84,8'h85,8'h86,8'h87,8'ha4,
            8'ha5,8'ha6,8'ha7,8'hc4,8'hc5,8'hc6,8'hc7,
            8'he4,8'he5,8'he6,8'he7: mode=M_zp;
            8'h14,8'h15,8'h16,8'h17,8'h34,8'h35,8'h36,
            8'h37,8'h54,8'h55,8'h56,8'h57,8'h74,8'h75,
            8'h76,8'h77,8'h94,8'h95,8'hb4,8'hb5,8'hd4,
            8'hd5,8'hd6,8'hd7,8'hf4,8'hf5,8'hf6,8'hf7: mode=M_zx;
            8'h96,8'h97,8'hb6,8'hb7: mode=M_zy;
            default: mode=M_imp;
        endcase
    endfunction
    typedef struct packed {
        logic [15:0] pc, ea;
        logic [7:0] a,x,y,s,p,lo,operand,mask;
        logic [6:0] op;
        logic [3:0] am;
        logic [5:0] state;
        logic crossed, hwint, nvec, resetvec;
    } context_t;
    context_t q='0, n;
    reg nmi_last, edge_pending, ack_nmi, polled_irq, pin_irq, polled_nmi;
    // A branch that stays on-page does not poll again on the added cycle.
    wire branch_hold=q.state==S_OPER && q.am==M_rel && branch_taken(q.op,q.p);
    wire accept=phi && (!rw || rdy);
    wire [6:0] decoded=operation(din);
    wire [3:0] addressing=mode(din);
    wire [7:0] index_reg=(q.am==M_ay || q.am==M_iy || q.am==M_zy) ? q.y : q.x;
    wire [8:0] indexed={1'b0,q.lo}+{1'b0,index_reg};
    wire [15:0] target=q.pc+{{8{din[7]}},din};
    wire [15:0] stack={8'h01,q.s};
    function automatic store_op(input [6:0] op);
        case(op)
          O_STA,O_STX,O_STY,O_SAX,O_SHA,O_SHX,O_SHY,O_TAS: store_op=1;
          default: store_op=0;
        endcase
    endfunction
    function automatic modify_op(input [6:0] op);
        case(op)
          O_INC,O_DEC,O_ASL,O_LSR,O_ROL,O_ROR,O_DCP,O_ISC,O_SLO,O_SRE,O_RLA,O_RRA: modify_op=1;
          default: modify_op=0;
        endcase
    endfunction
    task automatic issue(input [15:0] address,input [5:0] response);
        begin addr=address; n.state=response; end
    endtask
    task automatic push(input [7:0] value,input [5:0] response);
        begin issue(stack,response); n.s=q.s-1'b1; rw=0; dout=value; end
    endtask
    task automatic pop(input [5:0] response);
        begin n.s=q.s+1'b1; issue({8'h01,n.s},response); end
    endtask
    task automatic fetch_next;
        begin
            sync=1; issue(n.pc,S_FETCH);
            if(q.state!=S_VEC_HI && (polled_nmi || polled_irq)) begin
                n.hwint=1; n.nvec=polled_nmi; ack_nmi=polled_nmi;
            end else begin n.hwint=0; n.pc=n.pc+1'b1; end
        end
    endtask
    task automatic nz(input [7:0] value);
        begin n.p[7]=value[7]; n.p[1]=(value==0); end
    endtask
    task automatic compare8(input [7:0] l,r);
        begin n.p[0]=(l>=r); nz(l-r); end
    endtask
    task automatic add8(input [7:0] value,input carry);
        reg [8:0] sum;
        begin
            sum={1'b0,q.a}+{1'b0,value}+{8'd0,carry}; n.a=sum[7:0];
            n.p[0]=sum[8]; n.p[6]=~(q.a[7]^value[7]) & (q.a[7]^sum[7]); nz(n.a);
        end
    endtask
    task automatic execute_read(input [7:0] v);
        reg [7:0] t;
        begin t=0; case(q.op)
            O_LDA: begin n.a=v; nz(v); end
            O_LDX: begin n.x=v; nz(v); end
            O_LDY: begin n.y=v; nz(v); end
            O_LAX: begin n.x=v; n.a=v; nz(v); end
            O_LAS: begin n.s=v&q.s; n.x=n.s; n.a=n.s; nz(n.s); end
            O_AND,O_ANC: begin n.a=q.a&v; nz(n.a); if(q.op==O_ANC) n.p[0]=n.a[7]; end
            O_ORA: begin n.a=q.a|v; nz(n.a); end
            O_EOR: begin n.a=q.a^v; nz(n.a); end
            O_ADC: add8(v,q.p[0]);
            O_SBC: add8(~v,q.p[0]);
            O_CMP: compare8(q.a,v); O_CPX: compare8(q.x,v); O_CPY: compare8(q.y,v);
            O_BIT: begin n.p[7:6]=v[7:6]; n.p[1]=((v&q.a)==0); end
            O_ALR: begin t=q.a&v; n.p[0]=t[0]; n.a=t>>1; nz(n.a); end
            O_ARR: begin t=q.a&v; n.a={q.p[0],t[7:1]}; nz(n.a); n.p[0]=n.a[6]; n.p[6]=n.a[6]^n.a[5]; end
            O_AXS: begin t=q.a&q.x; n.x=t-v; compare8(t,v); end
            O_ANE: begin n.a=(q.a|8'hee)&q.x&v; nz(n.a); end
            // LXA/ATX: analog bus fight. RP2A03 behaves as magic $FF (blargg 03-immediate), so A=X=operand.
            O_LXA: begin n.a=v; n.x=n.a; nz(n.a); end
            default: ; // bus-active NOP
        endcase end
    endtask
    task automatic modify(input [7:0] v);
        reg [7:0] result;
        begin case(q.op)
            O_INC,O_ISC: result=v+1'b1;
            O_DEC,O_DCP: result=v-1'b1;
            O_ASL,O_SLO: begin result=v<<1; n.p[0]=v[7]; end
            O_ROL,O_RLA: begin result={v[6:0],q.p[0]}; n.p[0]=v[7]; end
            O_LSR,O_SRE: begin result=v>>1; n.p[0]=v[0]; end
            default: begin result={q.p[0],v[7:1]}; n.p[0]=v[0]; end
        endcase
        dout=result; nz(result);
        case(q.op)
            O_SLO: begin n.a=q.a|result; nz(n.a); end
            O_RLA: begin n.a=q.a&result; nz(n.a); end
            O_SRE: begin n.a=q.a^result; nz(n.a); end
            O_RRA: add8(result,v[0]); O_ISC: add8(~result,q.p[0]);
            O_DCP: compare8(q.a,result);
            default: if(q.am==M_acc) n.a=result;
        endcase end
    endtask
    task automatic access_ea(input [15:0] address);
        begin
            n.ea=address; issue(address,S_READ);
            if(store_op(q.op)) begin
                rw=0; n.state=S_WRITE;
                case(q.op)
                    O_STA: dout=q.a; O_STX: dout=q.x; O_STY: dout=q.y;
                    O_SAX: dout=q.a&q.x;
                    default: begin
                        case(q.op)
                            O_SHX: dout=q.x&q.mask; O_SHY: dout=q.y&q.mask;
                            default: dout=q.a&q.x&q.mask;
                        endcase
                        if(q.op==O_TAS) n.s=q.a&q.x;
                        if(q.crossed) addr[15:8]=dout;
                    end
                endcase
            end
        end
    endtask
    function automatic branch_taken(input [6:0] op,input [7:0] flags);
        case(op)
            O_BPL: branch_taken=!flags[7]; O_BMI: branch_taken=flags[7];
            O_BVC: branch_taken=!flags[6]; O_BVS: branch_taken=flags[6];
            O_BCC: branch_taken=!flags[0]; O_BCS: branch_taken=flags[0];
            O_BNE: branch_taken=!flags[1]; default: branch_taken=flags[1];
        endcase
    endfunction
    always @* begin
        n=q; addr=q.pc; dout=0; rw=1; sync=0; ack_nmi=0;
        case(q.state)
        S_READY: fetch_next();
        S_FETCH: begin
            n.op=decoded; n.am=addressing; n.crossed=0;
            if(q.hwint || decoded==O_BRK) begin
                issue(q.pc,S_INT_PAD); if(!q.hwint) n.pc=q.pc+1'b1;
            end else if(decoded==O_JAM) issue(q.pc,S_JAM1);
            else if(addressing==M_imp || addressing==M_acc) issue(q.pc,S_IMPLIED);
            else begin issue(q.pc,S_OPER); n.pc=q.pc+1'b1; end
        end
        S_IMPLIED: begin
            case(q.op)
                O_PHA,O_PHP: push(q.op==O_PHA ? q.a : (q.p|8'h30),S_WRITE);
                O_PLA,O_PLP,O_RTS,O_RTI: issue(stack,S_PULL_D);
                default: begin
                    case(q.op)
                        O_ASL,O_LSR,O_ROL,O_ROR: modify(q.a);
                        O_CLC: n.p[0]=0; O_SEC: n.p[0]=1;
                        O_CLD: n.p[3]=0; O_SED: n.p[3]=1;
                        O_CLI: n.p[2]=0; O_SEI: n.p[2]=1; O_CLV: n.p[6]=0;
                        O_INX: begin n.x=q.x+1'b1; nz(n.x); end
                        O_DEX: begin n.x=q.x-1'b1; nz(n.x); end
                        O_INY: begin n.y=q.y+1'b1; nz(n.y); end
                        O_DEY: begin n.y=q.y-1'b1; nz(n.y); end
                        O_TAX: begin n.x=q.a; nz(n.x); end
                        O_TXA: begin n.a=q.x; nz(n.a); end
                        O_TAY: begin n.y=q.a; nz(n.y); end
                        O_TYA: begin n.a=q.y; nz(n.a); end
                        O_TXS: n.s=q.x;
                        O_TSX: begin n.x=q.s; nz(n.x); end
                        default: ;
                    endcase
                    fetch_next();
                end
            endcase
        end
        S_OPER: begin
            n.lo=din;
            case(q.am)
                M_imm: begin execute_read(din); fetch_next(); end
                M_rel: if(branch_taken(q.op,q.p)) begin n.ea=target; issue(q.pc,S_BRANCH); end else fetch_next();
                M_zp: access_ea({8'h00,din});
                M_zx,M_zy,M_ix: issue({8'h00,din},S_ZINDEX);
                M_iy: begin n.ea={8'h00,din}; issue(n.ea,S_PTR); end
                default: if(q.op==O_JSR) issue(stack,S_JSR_D);
                         else begin issue(q.pc,S_HI); n.pc=q.pc+1'b1; end
            endcase
        end
        S_ZINDEX: if(q.am==M_ix) begin n.ea={8'h00,indexed[7:0]}; issue(n.ea,S_PTR); end
                  else access_ea({8'h00,indexed[7:0]});
        S_PTR: begin n.lo=din; issue({8'h00,q.ea[7:0]+8'd1},S_PTRHI); end
        S_HI,S_PTRHI: begin
            if(q.op==O_JMP) begin
                if(q.am==M_ind) begin n.ea={din,q.lo}; issue(n.ea,S_JMP_LO); end
                else begin n.pc={din,q.lo}; fetch_next(); end
            end else if(q.am==M_ax || q.am==M_ay || q.am==M_iy) begin
                n.crossed=indexed[8]; n.mask=din+1'b1;
                n.ea={din+{7'd0,indexed[8]},indexed[7:0]};
                if(indexed[8] || store_op(q.op) || modify_op(q.op)) issue({din,indexed[7:0]},S_INDEX);
                else access_ea(n.ea);
            end else access_ea({din,q.lo});
        end
        S_INDEX: access_ea(q.ea);
        S_READ: if(modify_op(q.op)) begin n.operand=din; issue(q.ea,S_OLD); rw=0; dout=din; end
                else begin execute_read(din); fetch_next(); end
        S_OLD: begin issue(q.ea,S_WRITE); rw=0; modify(q.operand); end
        S_WRITE: fetch_next();
        S_BRANCH: begin n.pc=q.ea;
            if(q.pc[15:8]!=q.ea[15:8]) issue({q.pc[15:8],q.ea[7:0]},S_BRCROSS);
            else fetch_next();
        end
        S_BRCROSS: fetch_next();
        S_JSR_D: push(q.pc[15:8],S_JSR_H);
        S_JSR_H: push(q.pc[7:0],S_JSR_L);
        S_JSR_L: issue(q.pc,S_JSR_END);
        S_JSR_END,S_JMP_HI: begin n.pc={din,q.lo}; fetch_next(); end
        S_JMP_LO: begin n.lo=din; issue({q.ea[15:8],q.ea[7:0]+8'd1},S_JMP_HI); end
        S_PULL_D: pop(q.op==O_RTS ? S_RT_LO : S_PULL_V);
        S_PULL_V: begin
            if(q.op==O_PLA) begin n.a=din; nz(din); end else n.p=(din&8'hef)|8'h20;
            if(q.op==O_RTI) pop(S_RT_LO); else fetch_next();
        end
        S_RT_LO: begin n.lo=din; pop(S_RT_HI); end
        S_RT_HI: begin n.pc={din,q.lo};
            if(q.op==O_RTS) begin issue(n.pc,S_RTS_D); n.pc=n.pc+1'b1; end else fetch_next();
        end
        S_RTS_D: fetch_next();
        S_INT_PAD: push(q.pc[15:8],S_INT_H);
        S_INT_H: push(q.pc[7:0],S_INT_L);
        S_INT_L: begin push((q.p&8'hef)|(q.hwint ? 8'h20 : 8'h30),S_INT_P);
            if(edge_pending) begin n.nvec=1; ack_nmi=1; end
        end
        S_INT_P: begin issue(q.resetvec ? 16'hfffc : q.nvec ? 16'hfffa : 16'hfffe,S_VEC_LO); n.p[2]=1; end
        S_VEC_LO: begin n.lo=din; issue(q.resetvec ? 16'hfffd : q.nvec ? 16'hfffb : 16'hffff,S_VEC_HI); end
        S_VEC_HI: begin n.pc={din,q.lo}; n.nvec=0; n.resetvec=0; fetch_next(); end
        S_RST1: issue(q.pc,S_RST2);
        S_RST2: issue(q.pc,S_RST3);
        S_RST3,S_RST4,S_RST5: begin issue(stack,q.state+1'b1); n.s=q.s-1'b1;
            if(q.state==S_RST5) n.state=S_INT_P;
        end
        S_JAM1: issue(16'hffff,S_JAM2);
        S_JAM2: issue(16'hfffe,S_JAM3);
        S_JAM3: issue(16'hfffe,S_JAM4);
        S_JAM4,S_JAMMED: issue(16'hffff,S_JAMMED);
        default: issue(q.pc,S_RST1);
        endcase
    end
    always @(posedge clk) begin
        if(reset) begin
            q.state<=S_RST1; q.p<=q.p|8'h24; q.resetvec<=1; q.nvec<=0; q.hwint<=0;
            nmi_last<=nmi; edge_pending<=0; polled_irq<=0; pin_irq<=0; polled_nmi<=0;
        end else begin
            if(phi) nmi_last<=nmi;
            if(phi && nmi && !nmi_last) edge_pending<=1;
            else if(accept && ack_nmi) edge_pending<=0;
            if(phi) pin_irq<=irq;
            if(accept) begin
                q<=n;
                if(!branch_hold) begin
                    // A page-fix cycle adds a second poll; a short IRQ at the
                    // first poll cannot be revoked by the second poll.
                    polled_irq<=(q.state==S_BRANCH && polled_irq) || (pin_irq && !n.p[2]);
                    polled_nmi<=((q.state==S_BRANCH && polled_nmi) || edge_pending) && !ack_nmi;
                end
            end
        end
`ifdef CPU_VECTOR_TEST
        if(seed) begin q<='0; q.pc<=seed_pc; q.s<=seed_s; q.a<=seed_a; q.x<=seed_x;
            q.y<=seed_y; q.p<=seed_p; q.state<=S_READY; polled_irq<=0; edge_pending<=0; pin_irq<=0; polled_nmi<=0;
        end
`endif
    end
`ifdef CPU_VECTOR_TEST
    assign end_a=n.a,end_x=n.x,end_y=n.y,end_s=n.s,end_p=n.p;
    assign end_pc=sync ? addr : q.pc;
`endif
endmodule
