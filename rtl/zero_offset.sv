`timescale 1ns / 1ps
// Homing: remember the position at the moment set_zero fires, then report
// position relative to it (modulo 2^W, so it wraps correctly around the circle).
module zero_offset #(
    parameter int W = 10
) (
    input  logic         clk,
    input  logic         rst,
    input  logic         set_zero,
    input  logic         valid,     // only latch a decoded, valid position
    input  logic [W-1:0] pos_in,
    output logic [W-1:0] pos_out
);
    logic [W-1:0] offset;

    always_ff @(posedge clk) begin
        if (rst)                     offset <= '0;
        else if (set_zero && valid)  offset <= pos_in;
    end

    assign pos_out = pos_in - offset;
endmodule
