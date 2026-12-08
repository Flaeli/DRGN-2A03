// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module rp2a03_oe_tb;
    parameter SPARSE=1, REGISTER_RESPONSE=SPARSE;
    reg clk=1,reset=1,phi=0;
    reg [7:0] mem[65536],din=0;
    wire [15:0] addr;
    wire rw,noe1,noe2;
    integer scenario,cycle;
    // JMP $4016 can fetch EOR #imm from the first port and the operand
    // from the second. The OAM case supplies STA ($00),Y at $4014, so
    // the first read following its $4014 write is the opcode at $4016.
    wire [4:0] joy1=scenario==3 ? 5'h09 : 5'h02;
    wire ext_selected=addr[15:5]!=11'h200 || (scenario==7 && addr==16'h4014);
    rp2a03 #(.REGISTER_RESPONSE(REGISTER_RESPONSE)) chip(.clk(clk),.reset(reset),.phi(phi),
        .nirq(1'b1),.nnmi(1'b1),.rdy(1'b1),.test_mode(1'b0),.addr(addr),.rw(rw),.dout(),
        .din(din),.ext_selected(ext_selected),.joy1(joy1),.joy2(5'h02),.m2(),
        .noe1(noe1),.noe2(noe2),.out_pins(),.sqa(),.sqb(),.triangle(),.noise(),.dmc(),.sample());

    always @(posedge clk) if(phi && rw && ext_selected) din<=mem[addr];
    reg [1:0] expected_pins=2'b11, selection;
    reg [1:0] expected_reads[32];
    integer reads,read_count,rises1,rises2,edge_count1,edge_count2;
    integer writes,write_count,dmc_gets,oam_puts,rom_dummy,rom_final,covered=0;
    reg saw_transient;
    always @(posedge noe1) if(!reset) rises1=rises1+1;
    always @(posedge noe2) if(!reset) rises2=rises2+1;
    always @(noe1 or noe2) if(!reset && (clk!==0 || phi!==1))
        $fatal(1,"unqualified /OE transition, case %0d",scenario);

    task step(input bit enable);
        begin
            phi=enable;
            #2;
            if(!reset && !enable && rw && addr==16'h4016 && !chip.held) saw_transient=1;
            if(!reset && enable) begin
                // Read identities and totals are fixed by the program and
                // DMA timeline below, not by the package's /OE decoder.
                selection=2'b11;
                if(rw && (addr==16'h4016 || addr==16'h4017 ||
                    (scenario==7 && addr[15:8]==8'h02 && (addr[4:0]==22 || addr[4:0]==23)))) begin
                    selection=addr[0] ? 2'b10 : 2'b01;
                    if(reads>=read_count || selection!==expected_reads[reads])
                        $fatal(1,"unexpected read %h, case %0d cycle %0d",addr,scenario,cycle);
                    reads=reads+1;
                end
                if(!rw && addr==16'h4016) writes=writes+1;
                if(rw && addr==16'hc000) dmc_gets=dmc_gets+1;
                if(!rw && addr==16'h2004) oam_puts=oam_puts+1;
                if(rw && addr==16'h8016) rom_dummy=rom_dummy+1;
                if(rw && addr==16'h8116) rom_final=rom_final+1;
                expected_pins=selection;
            end
            clk=0;
            #2;
            if(!reset && {noe1,noe2}!==expected_pins)
                $fatal(1,"/OE case %0d cycle %0d phi=%b at %h: got %b%b expected %b",
                    scenario,cycle,phi,addr,noe1,noe2,expected_pins);
            clk=1;
            #2;
            if(!reset && {noe1,noe2}!==expected_pins) $fatal(1,"/OE changed at issue");
        end
    endtask

    task code(input integer offset,input [39:0] bytes,input integer count);
        for(integer i=0;i<count;i=i+1) mem[16'h8000+offset+i]=bytes[8*(count-i-1)+:8];
    endtask

    initial begin
        for(scenario=0;scenario<8;scenario=scenario+1) begin
            reset=1; step(1); reset=0;
            expected_pins=2'b11;
            reads=0; rises1=0; rises2=0; writes=0; dmc_gets=0; oam_puts=0; rom_dummy=0; rom_final=0;
            read_count=0; edge_count1=0; edge_count2=0; write_count=0; saw_transient=0;
            for(integer i=0;i<65536;i=i+1) mem[i]=0;
            for(integer i=0;i<16;i=i+1) mem[16'h8000+i]=8'h02;
            mem[16'hfffd]=8'h80;
            expected_reads[0]=2'b01; expected_reads[1]=2'b01; expected_reads[2]=2'b01;
            case(scenario)
                0: code(0,40'ha2d6bd4080,5); // LDX #$d6; LDA $8040,X
                1: begin
                    code(0,40'ha217bdff40,5); // page-cross dummy $4016, final $4116
                    read_count=1; edge_count1=1;
                end
                2: begin
                    code(0,40'ha218bdff3f,5); // page-cross dummy $3f17, final $4017
                    expected_reads[0]=2'b10; read_count=1; edge_count2=1;
                end
                3: begin
                    code(0,40'h4c1640,3); // EOR opcode then operand, $4016 and $4017
                    expected_reads[1]=2'b10; read_count=2; edge_count1=1; edge_count2=1;
                end
                4: begin
                    code(0,40'ha200fe1640,5); // INC $4016,X: dummy, read, two writes
                    read_count=2; edge_count1=1; write_count=2;
                end
                5: begin
                    code(0,40'hee1640,3); // INC $4016: read, two writes
                    read_count=1; edge_count1=1; write_count=2;
                end
                6: begin
                    code(0,40'ha9108d1540,5); code(5,40'had1640,3);
                    read_count=3; edge_count1=2; // two held reads, get $c000, retry
                end
                7: begin
                    code(0,40'ha902a000,4); code(4,40'h4c1440,3);
                    mem[16'h4014]=8'h91; mem[0]=8'h14; mem[1]=8'h40;
                    // The held high address aliases each OAM get whose low
                    // five bits are $16/17, with a put between selections.
                    for(integer i=0;i<8;i=i+1) begin
                        expected_reads[2+2*i]=2'b01; expected_reads[3+2*i]=2'b10;
                    end
                    expected_reads[18]=2'b01;
                    expected_reads[19]=2'b10; // JAM's dummy read after the retried opcode
                    read_count=20; edge_count1=10; edge_count2=9;
                end
            endcase
            for(cycle=0;cycle<560;cycle=cycle+1) begin
                if(SPARSE!=0) repeat(26+cycle%2) step(0);
                step(1);
            end
            if(reads!=read_count || rises1!=edge_count1 || rises2!=edge_count2 || writes!=write_count ||
                dmc_gets!=(scenario==6) || oam_puts!=(scenario==7 ? 256 : 0))
                $fatal(1,"case %0d: reads %0d, rises %0d/%0d, writes %0d, DMC gets %0d, OAM puts %0d",
                    scenario,reads,rises1,rises2,writes,dmc_gets,oam_puts);
            if(scenario==0 && REGISTER_RESPONSE!=0 && !saw_transient) $fatal(1,"missed transient stimulus");
            if(scenario==0 && (rom_dummy!=1 || rom_final!=1)) $fatal(1,"missed indexed ROM reads");
            covered=covered+1;
        end
        if(covered!=8) $fatal(1,"incomplete /OE coverage");
        $display("PASS 8 package /OE scenarios: REGISTER_RESPONSE=%0d, SPARSE=%0d",REGISTER_RESPONSE,SPARSE);
        $finish;
    end
    initial #1000000 $fatal(1,"/OE watchdog");
endmodule
