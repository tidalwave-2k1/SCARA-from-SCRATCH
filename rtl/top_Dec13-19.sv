`timescale 1ns / 1ps
// Floating-point math demo: three decoders, zero offset, and a floating-point degrees readout.
//   SW[9:0]   fake Gray-coded encoder value
//   SW[11:10] channel select 0..2 (picks which channel BTNU loads, BTND zeros, and LEDs show)
//   SW[12]    0 = LEDs show counts, 1 = LEDs show whole degrees (float pipeline)
//   BTNU      load SW[9:0] into the selected channel's fake encoder
//   BTND      zero the selected channel (home)
//   BTNC      reset everything
//   LED[9:0]  position (counts or degrees), LED[12:10] selected channel one-hot,
//   LED[14]   valid, LED[15]  fault
// NOTE: encoder_decode ports assumed: clk, rst, en, gray_in, pos, valid, fault.
module top_Dec13_19 #(
    parameter int TICK_DIV = 100_000   // 1 kHz sample strobe; testbench shrinks it
) (
    input  logic        clk,
    input  logic        btnC,
    input  logic        btnU,
    input  logic        btnD,
    input  logic [15:0] sw,
    output logic [15:0] led
);
    logic [1:0] rst_sync = 2'b11;
    always_ff @(posedge clk) rst_sync <= {rst_sync[0], btnC};
    logic rst;
    assign rst = rst_sync[1];

    logic load, zero;
    btn_pulse u_load (.clk(clk), .btn(btnU), .pulse(load));
    btn_pulse u_zero (.clk(clk), .btn(btnD), .pulse(zero));

    logic [1:0] sel;
    assign sel = sw[11:10];

    logic [31:0] tick_cnt = '0;
    logic        tick     = 1'b0;
    always_ff @(posedge clk) begin
        if (tick_cnt == TICK_DIV - 1) begin
            tick_cnt <= '0;
            tick     <= 1'b1;
        end else begin
            tick_cnt <= tick_cnt + 1'b1;
            tick     <= 1'b0;
        end
    end

    logic [9:0] gray_reg [3];
    logic [9:0] pos      [3];
    logic [9:0] pos_rel  [3];
    logic       valid    [3];
    logic       fault    [3];

    genvar i;
    generate
        for (i = 0; i < 3; i++) begin : g_ch
            always_ff @(posedge clk) begin
                if (rst)                        gray_reg[i] <= '0;
                else if (load && sel == i)      gray_reg[i] <= sw[9:0];
            end

            encoder_decode #(.W(10), .MAX_JUMP(2), .RELOCK(4)) u_dec (
                .clk(clk), .rst(rst), .en(tick),
                .gray_in(gray_reg[i]),
                .pos(pos[i]), .valid(valid[i]), .fault(fault[i])
            );

            zero_offset #(.W(10)) u_off (
                .clk(clk), .rst(rst),
                .set_zero(zero && sel == i),
                .valid(valid[i]),
                .pos_in(pos[i]), .pos_out(pos_rel[i])
            );
        end
    endgenerate

    logic [9:0] pos_sel;
    logic       valid_sel, fault_sel;
    always_comb begin
        case (sel)
            2'd0:    begin pos_sel = pos_rel[0]; valid_sel = valid[0]; fault_sel = fault[0]; end
            2'd1:    begin pos_sel = pos_rel[1]; valid_sel = valid[1]; fault_sel = fault[1]; end
            2'd2:    begin pos_sel = pos_rel[2]; valid_sel = valid[2]; fault_sel = fault[2]; end
            default: begin pos_sel = '0;         valid_sel = 1'b0;     fault_sel = 1'b0;     end
        endcase
    end

    logic [31:0] deg_float;
    logic [15:0] deg_fixed;
    pos_to_degrees u_deg (.clk(clk), .pos(pos_sel), .deg_float(deg_float), .deg_fixed(deg_fixed));

    assign led[9:0]  = sw[12] ? {1'b0, deg_fixed[8:0]} : pos_sel;
    assign led[10]   = (sel == 2'd0);
    assign led[11]   = (sel == 2'd1);
    assign led[12]   = (sel == 2'd2);
    assign led[13]   = 1'b0;
    assign led[14]   = valid_sel;
    assign led[15]   = fault_sel;
endmodule
