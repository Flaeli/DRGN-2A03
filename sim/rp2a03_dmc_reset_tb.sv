// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module rp2a03_dmc_reset_tb;
    reg clk=0, reset=1;
    always #5 clk=~clk;
    wire [15:0] addr;
    wire rw;
    wire [6:0] dac;
    reg [7:0] din=0;
    reg [7:0] direct_load;
    integer boot=0, gets=0, cycle=0, previous_get=0;
    reg started=0, dac_written=0;
    rp2a03 dut(.clk(clk),.reset(reset),.phi(1'b1),.nirq(1'b1),.nnmi(1'b1),.rdy(1'b1),.test_mode(1'b0),
        .addr(addr),.rw(rw),.dout(),.din(din),.ext_selected(addr>=16'h8000),.joy1(5'b0),.joy2(5'b0),
        .m2(),.noe1(),.noe2(),.out_pins(),.sqa(),.sqb(),.triangle(),.noise(),.dmc(dac),.sample(),.unfiltered());

    // Programs selected by the reset vector: cold start, configure and play,
    // enable without rewriting the config, trigger a non-looping IRQ, or
    // load the DAC without starting DMA.
    always @(posedge clk) case (addr)
        16'hfffc: din<=0;
        16'hfffd: din<=8'h80+8'(boot);
        16'h8000,16'h8100,16'h8105,16'h810a,16'h810f,16'h8200,16'h8300,16'h8305,16'h830a: din<=8'ha9; // LDA #imm
        16'h8001,16'h8110,16'h8201,16'h830b: din<=8'h10;
        16'h8101: din<=8'hcf; // IRQ enable, loop, rate 15 (54 CPU cycles)
        16'h8106: din<=8'h42; // $D080
        16'h810b: din<=8'h02; // 33 bytes
        16'h8301: din<=8'h8f; // IRQ enable, no loop
        16'h8306: din<=8'h00; // one byte
        16'h8002,16'h8102,16'h8107,16'h810c,16'h8111,16'h8202,16'h8302,16'h8307,16'h830c: din<=8'h8d; // STA $40xx
        16'h8103,16'h8303: din<=8'h10;
        16'h8108: din<=8'h12;
        16'h810d,16'h8308: din<=8'h13;
        16'h8003,16'h8112,16'h8203,16'h830d: din<=8'h15;
        16'h8004,16'h8104,16'h8109,16'h810e,16'h8113,16'h8204,16'h8304,16'h8309,16'h830e: din<=8'h40;
        16'h8205: din<=8'h4c; // Park at $8205 while the looped sample plays.
        16'h8206: din<=8'h05;
        16'h8207: din<=8'h82;
        16'h8400: din<=8'ha9; // LDA #direct_load
        16'h8401: din<=direct_load;
        16'h8402: din<=8'h8d; // STA $4011
        16'h8403: din<=8'h11;
        16'h8404: din<=8'h40;
        default: din<=8'hea; // NOP (also a defined DMA byte)
    endcase

    always @(posedge clk) if (!reset) begin
        cycle=cycle+1;
        if (!rw && addr==16'h4015) started=1;
        if (!rw && addr==16'h4011) dac_written=1;
        if (rw && addr>=16'hc000 && addr<16'hfffa) begin
            if (!started) $fatal(1,"unexpected DMA before $4015: %h", addr);
            if (addr !== (boot==0 ? 16'hc000 : 16'hd080+16'(gets%33)))
                $fatal(1,"boot %0d DMA #%0d: got %h",boot,gets+1,addr);
            if (boot==2) begin
                if (gets==0 && {dut.nes.dm.remaining,dut.nes.dm.irq_enable} !== {12'd33,1'b1})
                    $fatal(1,"length or IRQ enable did not survive reset");
                if (gets>=2 && cycle-previous_get!=8*54) $fatal(1,"rate did not survive reset");
            end
            gets=gets+1;
            previous_get=cycle;
        end
    end

    task reboot(input integer next_boot);
        reset=1; boot=next_boot; gets=0; started=0; dac_written=0;
        repeat(4) @(negedge clk);
        if (dut.req !== 1'b0 || dut.nes.dm.active !== 1'b0 || dut.nes.dm.irq !== 1'b0)
            $fatal(1,"reset did not stop playback and clear pending IRQ");
        reset=0;
    endtask

    task check_dac_reset(input [7:0] value);
        direct_load=value;
        reboot(4);
        wait (dac_written);
        // Let the CPU leave the write data phase before observing the DAC.
        repeat(2) @(negedge clk);
        if (dac !== value[6:0]) $fatal(1,"$4011 write %h: DAC=%h",value,dac);
        reboot(4);
        repeat(2) @(negedge clk);
        if (dac !== {6'd0,value[0]})
            $fatal(1,"$4011 write %h then reset: DAC=%h expected %h",value,dac,{6'd0,value[0]});
    endtask

    initial begin
        reboot(0);
        if (dac !== 7'd0) $fatal(1,"cold DAC did not start at zero");
        wait (gets==1);
        @(negedge clk);
        if (dut.req !== 1'b0 || dut.nes.dm.active !== 1'b0) $fatal(1,"cold sample did not end after one byte");
        reboot(1);
        wait (gets==1);
        @(negedge clk);
        if (dut.nes.dm.active !== 1'b1) $fatal(1,"fixture did not reset an active DMC");
        reboot(2);
        wait (gets==34);
        @(negedge clk);
        reboot(3);
        wait (gets==1);
        @(negedge clk);
        if (dut.nes.dm.irq !== 1'b1) $fatal(1,"fixture did not assert a terminal DMC IRQ");
        reboot(3);
        check_dac_reset(8'h40);
        check_dac_reset(8'h41);
        check_dac_reset(8'h7e);
        check_dac_reset(8'h7f);
        $display("PASS package DMC reset: cold defaults; restarted $D080/33-byte sample loops at programmed rate; pending IRQ clears");
        $display("PASS $4011 warm reset: 40/41/7e/7f produce 0/1/0/1 on the package DAC output");
        $finish;
    end
    initial #250000 $fatal(1,"DMC reset watchdog: boot=%0d gets=%0d",boot,gets);
endmodule