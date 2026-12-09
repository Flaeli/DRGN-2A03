// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Flaeli (Dragon Silicon)
//
// Optional console output response for the Dragon 2A03 at 48 kHz.
// mode 0 RAW      pass-through (queued one clock if a filtered result is due)
// mode 1 NES      first-order high-pass 90 Hz, high-pass 440 Hz, low-pass 14 kHz
// mode 2 FAMICOM  first-order high-pass 37 Hz
// Corners follow the NESdev "APU Mixer" page. Bilinear one-pole sections with
// prewarped coefficients, sequenced through one 18x18 multiply (two 9-bit
// multiplier elements on Cyclone 10 LP) and no block RAM. Feed it the raw mix
// (rp2a03 `unfiltered`) at 48 kHz, e.g. from apu_resample48; space sample_ce
// at least 16 rising edges apart.
// Select mode with sample_ce. A new mode starts with zero history, and an
// in-flight sample completes in the mode in which it was accepted.
module apu_output_filter (
    input wire clk, reset, sample_ce,
    input wire [1:0] mode,
    input wire signed [15:0] sample,
    output wire signed [15:0] pcm,
    output wire pcm_valid
);
    localparam [1:0] RAW = 0, FAMICOM = 2;
    typedef enum logic [2:0] {IDLE, DIFFERENCE, MULTIPLY_HI, MULTIPLY_LO, CORRECT, COMMIT} state_t;
    state_t state;
    reg [1:0] stage, active_mode;
    // Bilinear one-pole sections at 48 kHz. State has 11 fractional bits;
    // coefficients are prewarped tan(pi*f/48000)/(1+tan(pi*f/48000)).
    // The high-passes use Q18 and the low-pass uses Q17.
    reg signed [28:0] x, z0, z1, z2;
    wire signed [28:0] z = stage == 0 ? z0 : stage == 1 ? z1 : z2;
    wire signed [17:0] gain = stage == 2 ? 18'sd74164 : stage == 1 ? 18'sd7340 :
                             active_mode == FAMICOM ? 18'sd633 : 18'sd1535;
    reg signed [29:0] difference;
    wire signed [17:0] factor = state == MULTIPLY_HI ? difference[29:12] :
                                                       {6'b0, difference[11:0]};
    wire signed [35:0] product = factor * gain;
    reg signed [35:0] product_hi, product_lo;
    wire signed [35:0] rounding = stage == 2 ? 36'sd65536 : 36'sd131072;
    wire signed [35:0] combined = product_hi + ((product_lo + rounding) >>> 12);
    reg signed [28:0] correction;
    wire signed [28:0] low = z + correction;
    wire signed [28:0] high = x - low;
    wire signed [28:0] next_z = low + correction;
    wire signed [28:0] final_sample = stage == 2 ? low : high;
    wire signed [17:0] integer_sample = final_sample[28:11];
    reg signed [15:0] filtered;
    reg filtered_valid;

    wire raw_input = state == IDLE && mode == RAW && sample_ce;
    assign pcm = mode == RAW && !filtered_valid ? sample : filtered;
    assign pcm_valid = !reset && (filtered_valid || raw_input);
    always @(posedge clk) begin
        filtered_valid <= 0;
        if (reset) begin
            active_mode <= RAW;
            state <= IDLE;
            stage <= 0;
            x <= 0;
            z0 <= 0;
            z1 <= 0;
            z2 <= 0;
            filtered <= 0;
        end else case (state)
            IDLE: if (sample_ce) begin
                if (active_mode != mode) begin
                    active_mode <= mode;
                    z0 <= 0;
                    z1 <= 0;
                    z2 <= 0;
                end
                if (mode != RAW) begin
                    x <= {{2{sample[15]}}, sample, 11'b0};
                    stage <= 0;
                    state <= DIFFERENCE;
                end else if (filtered_valid) begin
                    // The consumer takes the previous frame on this edge.
                    // Save this RAW frame for the next edge instead of masking it.
                    filtered <= sample;
                    filtered_valid <= 1;
                end
            end
            DIFFERENCE: begin
                difference <= {x[28], x} - {z[28], z};
                state <= MULTIPLY_HI;
            end
            MULTIPLY_HI: begin
                product_hi <= product;
                state <= MULTIPLY_LO;
            end
            MULTIPLY_LO: begin
                product_lo <= product;
                state <= CORRECT;
            end
            CORRECT: begin
                correction <= stage == 2 ? 29'(combined >>> 5) : 29'(combined >>> 6);
                state <= COMMIT;
            end
            COMMIT: begin
                case (stage)
                    0: z0 <= next_z;
                    1: z1 <= next_z;
                    default: z2 <= next_z;
                endcase
                if (stage == 2 || active_mode == FAMICOM) begin
                    filtered <= integer_sample > 18'sd32767 ? 16'sh7fff :
                                integer_sample < -18'sd32768 ? 16'sh8000 : integer_sample[15:0];
                    filtered_valid <= 1;
                    state <= IDLE;
                end else begin
                    x <= high;
                    stage <= stage + 1'b1;
                    state <= DIFFERENCE;
                end
            end
            default: state <= IDLE;
        endcase
    end
endmodule
