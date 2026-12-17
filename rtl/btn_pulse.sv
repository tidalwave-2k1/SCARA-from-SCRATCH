`timescale 1ns / 1ps
// Synchronizes a push button and makes a one-cycle pulse on each press.
// Bounce is harmless here: every extra pulse just repeats the same action.
module btn_pulse (
    input  logic clk,
    input  logic btn,
    output logic pulse
);
    logic [2:0] s = 3'b000;
    always_ff @(posedge clk) begin
        s     <= {s[1:0], btn};
        pulse <= s[1] & ~s[2];
    end
endmodule
