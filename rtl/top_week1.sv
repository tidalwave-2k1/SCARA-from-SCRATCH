`timescale 1ns / 1ps
// Week 1 demo: SW[9:0] act as a fake Gray-coded encoder; LED[9:0] show decoded binary.
// LED[13] = valid, LED[15] = fault. BTNC = reset.
module top_week1 (
    input  logic        clk,    // 100 MHz
    input  logic        btnC,
    input  logic [15:0] sw,
    output logic [15:0] led
);
    logic [1:0] rst_sync = 2'b11;
    always_ff @(posedge clk) rst_sync <= {rst_sync[0], btnC};
    logic rst;
    assign rst = rst_sync[1];

    logic [16:0] tick_cnt = '0;   // 1 kHz sample strobe
    logic        tick     = 1'b0;
    always_ff @(posedge clk) begin
        if (tick_cnt == 17'd99_999) begin
            tick_cnt <= '0;
            tick     <= 1'b1;
        end else begin
            tick_cnt <= tick_cnt + 1'b1;
            tick     <= 1'b0;
        end
    end

    logic [9:0] pos;
    logic       valid, fault;

    encoder_decode #(.W(10), .MAX_JUMP(2), .RELOCK(4)) u_dec (
        .clk(clk), .rst(rst), .en(tick),
        .gray_in(sw[9:0]),
        .pos(pos), .valid(valid), .fault(fault)
    );

    assign led = {fault, 1'b0, valid, 3'b000, pos};
endmodule
