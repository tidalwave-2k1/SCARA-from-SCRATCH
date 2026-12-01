`timescale 1ns / 1ps
// Gray-code decoder with synchronizer and jump filter for one absolute encoder.
// Pseudocode:
//   every enabled sample:
//     binary = gray_to_binary(synchronized gray_in)
//     first sample after reset -> accept
//     if |binary - last_pos| <= MAX_JUMP (mod 2^W) -> accept
//     else hold last_pos and flag fault; after RELOCK bad samples in a row, accept anyway
module encoder_decode #(
    parameter int W        = 10,  // encoder bits
    parameter int MAX_JUMP = 2,   // largest believable change per sample
    parameter int RELOCK   = 4    // consecutive rejects before re-accepting
) (
    input  logic         clk,
    input  logic         rst,      // synchronous, active high
    input  logic         en,       // one-cycle sample strobe
    input  logic [W-1:0] gray_in,  // raw bits from the expander (or switches)
    output logic [W-1:0] pos,      // decoded binary position
    output logic         valid,    // at least one sample accepted
    output logic         fault     // last sample was rejected
);
    logic [W-1:0] g_s1, g_s2;      // 2-flop synchronizer (inputs are asynchronous)
    logic [W-1:0] bin, diff, mag;
    logic         jump_ok;
    logic [$clog2(RELOCK+1)-1:0] bad_cnt;

    always_ff @(posedge clk) begin
        g_s1 <= gray_in;
        g_s2 <= g_s1;
    end

    always_comb begin
        bin[W-1] = g_s2[W-1];
        for (int i = W-2; i >= 0; i--) bin[i] = bin[i+1] ^ g_s2[i];
    end

    assign diff    = bin - pos;                          // wraps modulo 2^W
    assign mag     = diff[W-1] ? (~diff + 1'b1) : diff;  // absolute value
    assign jump_ok = (mag <= MAX_JUMP);

    always_ff @(posedge clk) begin
        if (rst) begin
            pos     <= '0;
            valid   <= 1'b0;
            fault   <= 1'b0;
            bad_cnt <= '0;
        end else if (en) begin
            if (!valid || jump_ok || bad_cnt == RELOCK-1) begin
                pos     <= bin;
                valid   <= 1'b1;
                fault   <= 1'b0;
                bad_cnt <= '0;
            end else begin
                fault   <= 1'b1;
                bad_cnt <= bad_cnt + 1'b1;
            end
        end
    end
endmodule
