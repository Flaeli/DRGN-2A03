// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
`timescale 1ns/1ps
module apu_rom_tb;
    reg clk=0,reset=1;
    always #1 clk=~clk;
    wire [15:0] addr;
    wire [7:0] dout;
    reg [7:0] ext_data;
    wire we,advance;
    reg [7:0] mem[0:65535];
    wire cpu_ram=addr<16'h2000;
    wire prg_ram=addr>=16'h6000 && addr<16'h8000;
    wire ppu=addr[15:13]==3'b001;
    wire status_port=ppu && addr[2:0]==2;
    reg nmi_en=0;
    // frame is the PPU dot at the beginning of the CPU read. NMI is
    // sampled later in phi2, not at the instant the status read begins.
    wire status_read=!we && status_port;
    wire nmi_line=nmi_en && (vblank || frame==89341) &&
                  !(status_read && (frame<=1 || frame==89341));
    wire rw,noe1,noe2;
    wire [2:0] out_pins;
    wire ext_selected=cpu_ram || addr>=16'h6000 || status_port || ppudata_read ||
                     (ppu && addr[2:0]==4);
    reg [7:0] buttons=0,shift1=0,shift2=0;
    reg prev1=1,prev2=1;
    // NES-001 pads: shift once on release of each contiguous /OE group.
    always @(posedge clk) begin
        prev1<=noe1; prev2<=noe2;
        if(out_pins[0]) begin shift1<=buttons; shift2<=0; end
        else begin
            if(noe1 && !prev1) shift1<={1'b1,shift1[7:1]};
            if(noe2 && !prev2) shift2<={1'b1,shift2[7:1]};
        end
    end
    rp2a03 chip(.clk(clk),.reset(reset),.phi(1'b1),.nirq(1'b1),.nnmi(!nmi_line),
        .rdy(1'b1),.test_mode(1'b0),.addr(addr),.rw(rw),.dout(dout),.din(ext_data),
        .ext_selected(ext_selected),.joy1({4'b0,shift1[0]}),.joy2({4'b0,shift2[0]}),
        .m2(),.noe1(noe1),.noe2(noe2),.out_pins(out_pins),.sqa(),.sqb(),.triangle(),.noise(),.dmc(),.sample());
    wire sync=chip.sync;
    assign we=!rw;
    assign advance=chip.ready;
    integer frame=0,cycle=0,reset_due=-1,reset_end=8,limit,j;
    reg vblank=0,running=0;
    string filename;
    reg [39:0] console_tail=0;
    // Older branch ROMs print ASCII tiles rather than using the $6000 protocol.
    always @(posedge clk) if($test$plusargs("console") && advance && we && addr==16'h2007) begin
        console_tail<={console_tail[31:0],dout};
        if({console_tail,dout}=="PASSED" && mem[248]==1) begin
            $display("RESULT code=1 cycles=%0d text=PASSED (legacy $f8)",cycle); $finish;
        end
        if({console_tail,dout}=="FAILED") begin
            $display("RESULT code=%0d cycles=%0d text=FAILED (legacy $f8)",mem[248],cycle); $finish;
        end
    end
    initial begin
        if (!$value$plusargs("image=%s",filename) || !$value$plusargs("cycles=%d",limit)) $fatal(1,"arguments");
        $readmemh(filename,mem);
    end
    reg [13:0] vaddr;
    reg [5:0] vhigh;
    reg second=0,increment32=0;
    reg [7:0] vram[16384],vbuffer,oam[256],oaddr,previous_buffer;
    reg previous_ppudata=0;
    wire ppudata_read=ppu && addr[2:0]==7 && !we;
    // The older DMA/joy diagnostics flush a complete ASCII nametable row.
    // Capture the documented output (including CRC); reaching exit alone is not PASS.
    integer park=-1,col,button_at=-1;
    reg [7:0] next_button=1;
    // Each prompt is flushed before the ROM polls. Press, then release long
    // enough for the ROM to sample repeatedly. No PC or register injection.
    always @(posedge clk) if($test$plusargs("buttons")) begin
        if(ppu && we && addr[2:0]==7 && vaddr>=14'h2000 && vaddr<14'h23c0 && (&vaddr[4:0]) &&
           vram[{vaddr[13:5],5'd1}]==(next_button==1 ? "A" : next_button==2 ? "B" : next_button==4 ? "S" :
               next_button==8 ? "S" : next_button==16 ? "U" : next_button==32 ? "D" : next_button==64 ? "L" : "R") &&
           next_button!=0 && button_at<0) button_at<=cycle+120000;
        if(cycle==button_at) buttons<=next_button;
        if(button_at>=0 && cycle==button_at+60000) begin buttons<=0; next_button<=next_button<<1; button_at<=-1; end
    end
    initial if($value$plusargs("park=%h",park)) $display("console exit PC=%04x",park);
    always @(posedge clk) if(park>=0 && !reset) begin
        if(ppu && we && addr[2:0]==7 && vaddr>=14'h2000 && vaddr<14'h23c0 && (&vaddr[4:0])) begin
            $write("ROW "); for(col=0;col<31;col=col+1) $write("%c",vram[{vaddr[13:5],col[4:0]}]);
            $display("%c",dout);
        end
        if(advance && sync && addr==park[15:0]) begin $display("CONSOLE EXIT cycles=%0d",cycle); $finish; end
    end
    wire [7:0] value = status_port ? {vblank,7'b0} : ppudata_read ? (previous_ppudata ? previous_buffer : vbuffer) :
        ppu && addr[2:0]==4 ? oam[oaddr] :
        cpu_ram || addr>=16'h6000 ? mem[cpu_ram ? {5'b0,addr[10:0]} : addr] : 8'd0;
    always @(posedge clk) begin
        // Fixed PPU/CPU phase: adjacent PPUDATA reads advance twice but the
        // second CPU sample still sees the old buffer (double_2007_read).
        previous_ppudata<=ppudata_read;
        previous_buffer<=vbuffer;
        ext_data<=value;
        if(!reset) begin
            if(status_read) begin vblank<=0; second<=0; end
            if(ppu) case(addr[2:0])
              0: if(we) increment32<=dout[2];
              3: if(we) oaddr<=dout;
              4: if(we) begin oam[oaddr]<=dout; oaddr<=oaddr+1'b1; end
              5: if(we) second<=!second;
              6: if(we) begin
                  if(second) vaddr<={vhigh,dout}; else vhigh<=dout[5:0];
                  second<=!second;
              end
              7: begin
                  if(we) vram[vaddr]<=dout; else vbuffer<=vram[vaddr];
                  vaddr<=vaddr+(increment32 ? 14'd32 : 14'd1);
              end
              default: ;
            endcase
            if (we && ppu && addr[2:0]==0) nmi_en<=dout[7];
            if (we && (cpu_ram || prg_ram)) mem[cpu_ram ? {5'b0,addr[10:0]} : addr]<=dout;
        end
        // NTSC: 341*262 PPU dots per frame; three dots per CPU cycle.
        if(frame>=89339) begin frame<=frame+3-89342; vblank<=!(status_read && frame==89341); end
        else begin frame<=frame+3; if(frame>=6817 && frame<6820) vblank<=0; end
        cycle<=cycle+1;
        if (cycle==reset_end) reset<=0;
        if (cycle==reset_due) begin reset_due<=-1; reset<=1; reset_end<=cycle+8; end
        if (advance && !reset && we && addr==16'h6000) begin
            if (dout==8'h80) running<=1;
            if (dout==8'h81 && reset_due<0) reset_due<=cycle+200000;
            if (running && dout<128 && {mem[16'h6001],mem[16'h6002],mem[16'h6003]}==24'hdeb061) begin
                $write("RESULT code=%0d cycles=%0d text=",dout,cycle);
                for (j='h6004;j<'h8000 && mem[j]!=0;j=j+1) $write("%c",mem[j]);
                $display(""); $finish;
            end
        end
        if (cycle>=limit) $fatal(1,"ROM timeout: PC=%h $6000=%h signature=%h%h%h",addr,mem['h6000],mem['h6001],mem['h6002],mem['h6003]);
    end
endmodule
