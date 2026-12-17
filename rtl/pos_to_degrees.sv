`timescale 1ns / 1ps
// Counts -> degrees using single-precision floating point (Xilinx Floating-Point IP).
//   fixed-to-float -> multiply by 360/1024 = 0.3515625 (0x3EB40000) -> float-to-fixed
// Create three IP instances in Vivado named fp_fix2float, fp_mul, fp_float2fix
// (see the setup notes). Latency is a few dozen clocks; fine for a position display.
module pos_to_degrees (
    input  logic        clk,
    input  logic [9:0]  pos,
    output logic [31:0] deg_float,   // IEEE-754 single, e.g. 90.0 = 0x42B40000
    output logic [15:0] deg_fixed    // whole degrees (truncated)
);
    logic [31:0] pos_f;

    fp_fix2float u_fix2float (
        .aclk(clk),
        .s_axis_a_tvalid(1'b1),
        .s_axis_a_tdata({6'b000000, pos}),
        .m_axis_result_tvalid(),
        .m_axis_result_tdata(pos_f)
    );

    fp_mul u_mul (
        .aclk(clk),
        .s_axis_a_tvalid(1'b1),
        .s_axis_a_tdata(pos_f),
        .s_axis_b_tvalid(1'b1),
        .s_axis_b_tdata(32'h3EB40000),
        .m_axis_result_tvalid(),
        .m_axis_result_tdata(deg_float)
    );

    fp_float2fix u_float2fix (
        .aclk(clk),
        .s_axis_a_tvalid(1'b1),
        .s_axis_a_tdata(deg_float),
        .m_axis_result_tvalid(),
        .m_axis_result_tdata(deg_fixed)
    );
endmodule
