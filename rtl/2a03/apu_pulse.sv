// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
module apu_pulse #(parameter FIRST=0)(input wire clk,reset,phi,lock_channels,put,quarter,half,live,wr,
        input wire [1:0] addr,input wire [7:0] data,output wire halt,output wire [3:0] level);
    reg [7:0] control,sweep;
    reg [10:0] period,timer;
    reg [2:0] step,divider;
    reg reload;
    wire [10:0] change = period >> sweep[2:0];
    wire [11:0] positive = {1'b0,period}+{1'b0,change};
    wire [10:0] target = sweep[3] ? period-change-(FIRST ? 11'd1 : 11'd0) : positive[10:0];
    wire muted = period<8 || (!sweep[3] && positive[11]);
    wire [7:0] pattern = control[7:6]==0 ? 8'h02 : control[7:6]==1 ? 8'h06 : control[7:6]==2 ? 8'h1e : 8'hf9;
    wire [3:0] volume;
    assign halt=control[5];
    assign level=lock_channels || (live && !muted && pattern[step]) ? volume : 4'b0;
    apu_env env(clk,reset,phi,quarter,wr && addr==3,control[5:0],volume);
    always @(posedge clk) begin
        if (reset) begin control<=0; sweep<=0; period<=0; timer<=0; step<=0; divider<=0; reload<=0; end
        else if (phi) begin
            if (put) begin
                if (timer==0) begin timer<=period; step<=step+1'b1; end
                else timer<=timer-1'b1;
            end
            if (half) begin
                if (divider==0 && sweep[7] && |sweep[2:0] && !muted) period<=target;
                if (divider==0 || reload) divider<=sweep[6:4]; else divider<=divider-1'b1;
                reload<=0;
            end
            if (wr) case (addr)
                0: control<=data;
                1: begin sweep<=data; reload<=1; end
                2: period[7:0]<=data;
                3: begin period[10:8]<=data[2:0]; step<=0; end
            endcase
        end
    end
endmodule
