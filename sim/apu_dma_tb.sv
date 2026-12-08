// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module apu_dma_tb;
    reg clk=0,reset=1,req=0,r=1,load_sample=0;
    reg [7:0] data=0,response=0;
    reg [15:0] a=0;
    wire [15:0] addr; wire rw,ready,fetch,ack; wire [7:0] dout;
    apu_dma dma(clk,reset,1'b1,req,load_sample,a,16'hc081,r,data,response,addr,rw,dout,ready,fetch,ack);
    task tick; begin #2; clk=1; #2; clk=0; #2; end endtask
    task fresh; begin reset=1; req=0; r=1; a=0; tick; reset=0; end endtask
    integer c,n,parity,gets,puts,stall,collision,extra,fetches,writes;
    initial begin
        // Sweep both $4014 parities and a DMC reload at each OAM put,
        // including the last two puts where the cost is NOT two clocks.
        for(parity=0;parity<2;parity=parity+1) for(collision=-1;collision<256;collision=collision+1) begin
            fresh; if(parity!=0) tick;
            a=16'h4014; r=0; data=8'h70; tick;
            a=16'h2007; r=1; gets=0; puts=0; stall=0; fetches=0; #1;
            while(!ready) begin
                if(addr==16'h2004 && !rw && puts==collision) req=1;
                #1;
                if(fetch) begin
                    if(addr!==16'hc081 || !rw) $fatal(1,"DMC source");
                    fetches=fetches+1;
                end else if(!rw) begin
                    if(addr!==16'h2004 || puts>=gets || dout!==(puts[7:0]^8'h59)) $fatal(1,"OAM put");
                    puts=puts+1;
                end else if(addr!=16'h2007) begin
                    if(addr!=={8'h70,gets[7:0]} || gets!=puts) $fatal(1,"OAM get");
                    gets=gets+1;
                end
                if(ack) req=0;
                response=addr[7:0]^8'h59; tick; stall=stall+1;
                if(stall>520) $fatal(1,"stuck");
            end
            extra=collision<0 ? 0 : collision==254 ? 1 : collision==255 ? 3 : 2;
            if(gets!=256 || puts!=256 || stall!=513+parity+extra || fetches!=(collision>=0))
                $fatal(1,"collision %d parity %d length %d",collision,parity,stall);
        end
        // First-load delay on both parities and up to three postponed halts.
        for(parity=0;parity<2;parity=parity+1) for(writes=0;writes<4;writes=writes+1) begin
            fresh; if(parity!=0) tick;
            a=16'h4015; data=16; r=0; load_sample=1; tick; load_sample=0; req=1; a=16'h4016; r=1;
            for(n=1;n<(parity!=0 ? 3 : 4);n=n+1) begin #1; if(!ready) $fatal(1,"early halt"); tick; end
            for(n=0;n<writes;n=n+1) begin r=0; a=0; #1; if(!ready || rw) $fatal(1,"lost write"); tick; end
            r=1; a=16'h4016; stall=0; #1;
            while(!ready) begin
                if(!rw || addr!==(fetch ? 16'hc081 : 16'h4016)) $fatal(1,"halted read");
                tick; stall=stall+1; if(stall>4) $fatal;
            end
            if(!ack || stall!=3+(writes%2)) $fatal(1,"load length %d",stall);
        end
        $display("PASS 514 OAM traces (both parities, every collision offset); 8 delayed DMC loads"); $finish;
    end
endmodule
