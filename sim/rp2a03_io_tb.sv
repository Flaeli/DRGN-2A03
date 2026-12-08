// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module rp2a03_io_tb;
    reg clk=1,reset=1,phi=1,tst=0,page=0,rw=1,ext=0;
    reg [4:0] regnum=0; reg [7:0] dout=0,din=0;
    wire [7:0] q; wire [2:0] outp; wire n1,n2,m2,m2_cold;
    rp2a03_io io(clk,reset,phi,tst,page,rw,regnum,dout,din,ext,
                5'h03,5'h15,8'h83,4'h1,4'h2,4'h3,4'h4,7'h55,outp,n1,n2,q);
    rp2a03_m2 pin(clk,reset,phi,tst,m2);
    rp2a03_m2 cold_pin(clk,1'b1,phi,1'b1,m2_cold);
    task tick; begin #1; clk=0; #1; clk=1; #1; end endtask
    task expect_q(input [7:0] value); begin tick; if(q!==value) $fatal(1,"reg %h: %h not %h",regnum,q,value); end endtask
    integer i,j,high;
    initial begin
        tick; if(m2_cold!==0) $fatal(1,"cold-start M2 with TST high");
        reset=0; rw=0; page=1; regnum=22; dout=8'ha5; expect_q(8'ha5);
        if(outp!==5 || {n1,n2}!==3) $fatal(1,"OUT/RW");
        rw=1; expect_q(8'ha3); if({n1,n2}!==1) $fatal(1,"OE1");
        regnum=23; expect_q(8'hb5); if({n1,n2}!==2) $fatal(1,"OE2");
        regnum=21; expect_q(8'ha3); regnum=24; expect_q(8'hb5);
        for(i=24;i<32;i=i+1) begin regnum=i[4:0]; expect_q(8'hb5); end
        page=0; ext=1; din=8'hce; expect_q(8'hce); ext=0; expect_q(8'hce);
        page=1; regnum=23; ext=1; din=8'hb6; expect_q(8'hb4); ext=0;
        tst=1; regnum=24; expect_q(8'h21); regnum=25; expect_q(8'h43); regnum=26; expect_q(8'hd5);
        // Fixed 24-clock periods; after acquisition the package pin must
        // go low on phi and remain high for the final 15 clocks, not 12.
        tst=0;
        for(j=0;j<4;j=j+1) begin
            high=0;
            for(i=0;i<24;i=i+1) begin phi=i==0; tick; high=high+m2;
                if(j>=2 && (m2!==(i>=9) || m2_cold!==(i>=9))) $fatal(1,"M2 at %d",i);
            end
            if(j>=2 && high!=15) $fatal;
        end
        $display("PASS OUT, OE, open bus, diagnostic DAC reads and 15/24 M2 including cold TST high"); $finish;
    end
endmodule
