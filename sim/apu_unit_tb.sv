// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module apu_unit_tb;
    reg clk=0, reset=1, phi=1, wr=0, rd=0, get=0, ack=0, use_dma=0;
    always #5 clk=~clk;
    reg [4:0] addr=0;
    reg [7:0] data=0,dma_data=0;
    wire [7:0] status;
    wire irq,req,load_sample,fetch,returned;
    wire [15:0] dma_addr;
    wire [3:0] a,b,t,n;
    wire [6:0] d;
    wire signed [15:0] sample;
    apu dut(clk,reset,phi,wr,rd,addr,data,status,irq,req,load_sample,dma_addr,1'b0,
            use_dma ? fetch : get,use_dma ? returned : ack,dma_data,a,b,t,n,d,sample,);
    apu_dma dma(.clk(clk),.reset(reset),.phi(phi),.req(req),.load_sample(load_sample),
                .cpu_addr(wr ? {11'h200,addr} : 16'h8000),.sample_addr(dma_addr),.cpu_rw(!wr),
                .cpu_out(data),.bus_response(dma_data),.addr(),.rw(),.dout(),.ready(),
                .fetch(fetch),.ack(returned));
    task tick; begin @(negedge clk); end endtask
    task put(input [4:0] regno,input [7:0] val); begin addr=regno;data=val;wr=1;tick;wr=0;end endtask
    task fresh; begin reset=1;tick;reset=0;end endtask
    task frame_write(input [7:0] val,input bit parity); integer i,delay; begin
        while(dut.put!=parity) tick;
        put(23,val);delay=parity?3:4;
        for(i=1;i<=delay;i=i+1) begin
            if (dut.frame.restart !== (i==delay)) $fatal(1,"4017 delay parity=%d age=%d",parity,i);
            if (i==delay && {dut.quarter,dut.half} !== {2{val[7]}}) $fatal(1,"immediate frame clocks"); tick;
        end
    end endtask
    task reload_after_write(input integer offset,input bit rewrite,output integer cycles);
        begin
            // Program the retained registers explicitly; keep the original start parity.
            fresh; put(16,8'h8f); put(18,0); put(19,1); tick; put(21,16);
            if(dma.load_delay==0) $fatal(1,"sample start did not arm load delay");
            while(dut.dm.bit_index!=7 || dut.dm.timer!=2) tick;
            repeat(offset) tick;
            if(dut.dm.active!==1 || dut.dm.full!==(offset<3)) $fatal(1,"reload setup %d",offset);
            put(rewrite ? 21 : 27,16);
            if(dma.load_delay!==0) $fatal(1,"redundant enable armed load delay at offset %d",offset);
            cycles=0;
            while(!fetch && cycles<8) begin tick; cycles=cycles+1; end
            if(!fetch || dma_addr!==16'hc001) $fatal(1,"missing ordinary reload");
        end
    endtask
    task frame_sequence(input bit five); integer i,last; reg q,h; begin
        frame_write(five?8'hc0:8'h40,five); last=five?37280:29828;
        for(i=1;i<=last;i=i+1) begin
            h=i==14912 || i==last; q=h || i==7456 || i==22370;
            if ({dut.quarter,dut.half} !== {q,h}) $fatal(1,"frame %d cycle %d clocks %b%b",five,i,dut.quarter,dut.half);
            tick;
        end
    end endtask
    integer i,j,k,edges,oldstep,control_delay,rewrite_delay;
    reg [7:0] pattern;
    reg [14:0] lfsr;
    reg [4:0] tri_step;
    reg [6:0] expected_d;
    initial begin
        tick;reset=0;
        frame_sequence(0); frame_sequence(1);
        $display("PASS complete four/five-step frame sequences and both write parities");
        for(j=0;j<4;j=j+1) begin
            fresh; put(21,3);put(0,{j[1:0],6'h3f});put(2,15);put(3,8);
            case(j) 0:pattern=8'h02;1:pattern=8'h06;2:pattern=8'h1e;3:pattern=8'hf9;endcase
            while(dut.p1.step!=1) tick;
            for(i=0;i<256;i=i+1) begin
                if (a!==(pattern[(1+i/32)%8]?4'd15:4'd0)) $fatal(1,"pulse period/duty %d/%d",j,i);
                tick;
            end
        end
        put(0,8'h21); put(3,8); frame_write(8'hc0,1); // start envelope, divider=1
        if (dut.p1.volume!==15) $fatal(1,"envelope start");
        frame_write(8'hc0,0); if(dut.p1.volume!==15) $fatal(1,"envelope divider");
        frame_write(8'hc0,1); if(dut.p1.volume!==14) $fatal(1,"envelope decay");
        put(2,40);put(6,40);put(7,8);put(1,8'h89);put(5,8'h89);frame_write(8'hc0,1);
        if(dut.p1.period!==19 || dut.p2.period!==20) $fatal(1,"pulse negate carry");
        put(2,7);if(!dut.p1.muted) $fatal(1,"short timer not muted");
        put(3,7);put(1,1);if(!dut.p1.muted) $fatal(1,"disabled sweep overflow not muted");
        $display("PASS four pulse duties, timer, envelope, sweep carry and both mute cases");
        fresh;put(21,4);put(8,2);put(10,0);put(11,8);frame_write(8'hc0,0);
        if(dut.tr.linear_count!==2) $fatal(1,"linear reload");
        tri_step=dut.tr.step+1'b1; // sample inside the transparent data phase
        for(i=0;i<64;i=i+1) begin
            if(t !== (tri_step[4]?tri_step[3:0]:~tri_step[3:0])) $fatal(1,"ultrasonic triangle");
            tick;tri_step=tri_step+1'b1;
        end
        frame_write(8'hc0,1);frame_write(8'hc0,0);tri_step=dut.tr.step;
        repeat(40) tick; if(dut.tr.step!==tri_step || dut.tr.linear_count!==0) $fatal(1,"triangle hold");
        $display("PASS triangle reload, ultrasonic steps, linear expiry and held DAC");
        for(j=0;j<2;j=j+1) begin
            fresh;put(21,8);put(12,8'h3e);put(14,{j[0],7'b0});put(15,8);
            while(dut.ns.timer!=0) tick;
            lfsr=dut.ns.shift;
            for(i=0;i<128;i=i+1) begin
                lfsr={(lfsr==0) || (lfsr[0]^(j?lfsr[6]:lfsr[1])),lfsr[14:1]};
                repeat(4) begin tick; if(dut.ns.shift!==lfsr || n!==(lfsr[0]?4'd0:4'd14)) $fatal(1,"noise %d/%d",j,i); end
            end
        end
        $display("PASS noise 128 shifts in each mode, spacing and polarity");
        fresh;put(16,8'h8f);put(17,64);put(18,8'hc2);put(19,0);put(21,16);
        if (!req || dma_addr!==16'hf080) $fatal(1,"DMC request");
        dma_data=8'hac;get=1;tick;get=0;
        if (!irq || req || status[4]) $fatal(1,"DMC sample completion");
        if(dut.dm.buffer_byte!==0) $fatal(1,"DMC consumed get data before ack");
        dma_data=8'h53;ack=1;tick;ack=0;
        if(dut.dm.buffer_byte!==dma_data) $fatal(1,"DMC missed delayed return");
        while(dut.dm.silent) tick;
        expected_d=64;
        for(i=0;i<8;i=i+1) begin
            repeat(53) begin tick;if(d!==expected_d) $fatal(1,"DMC rate");end
            expected_d=expected_d+(dma_data[i]?2:-2);tick;
            if(d!==expected_d) $fatal(1,"DMC bit %d",i);
        end
        put(21,0);if (irq) $fatal(1,"DMC IRQ clear");
        $display("PASS DMC get then delayed ack, rate, eight LSB-first deltas and sample IRQ");
        use_dma=1;
        for(i=0;i<5;i=i+1) begin
            reload_after_write(i,0,control_delay);
            reload_after_write(i,1,rewrite_delay);
            if(control_delay!=rewrite_delay) $fatal(1,"reload moved at offset %d",i);
        end
        fresh;put(16,8'h0f);put(18,0);put(19,0);put(21,16);
        while(!returned) tick;
        if(dut.dm.active!==0 || dut.dm.full!==1) $fatal(1,"terminal restart setup");
        put(21,16);
        if(dut.dm.active!==1 || dma.load_delay!==0) $fatal(1,"restart with buffered byte");
        $display("PASS 5 redundant $4015 write offsets across full/empty and both parities; buffered restart");
        $finish;
    end
    initial #2000000 $fatal(1,"timeout");
endmodule
