`timescale 1ns / 1ps
// OPTIONAL end-to-end test: simulated chips -> I2C master -> poller -> encoder_decode x3
// -> pos_to_degrees (the Dec 13-19 modules, unchanged). Needs the three floating-point IPs.
// Add as a simulation source only if you want this demo.
module tb_i2c_end_to_end;
    logic       clk = 0, rst = 1, run = 0;
    logic       cmd_valid, ready, done, ack_in, ack_out;
    logic [2:0] cmd;
    logic [7:0] wdata, rdata;
    logic       m_sda_oe, m_scl_oe;
    logic [2:0] s_oe;
    logic [9:0] gray0, gray1, gray2;
    logic [2:0] updated, err;
    logic [2:0] upd_d1, upd_d2;
    logic [9:0] p0 = 10'd256, p1 = 10'd100, p2 = 10'd900;     // positions in counts
    logic [9:0] pins0, pins1, pins2;                          // what the chips see (Gray code)
    logic [9:0] pos0, pos1, pos2;
    logic       valid0, valid1, valid2, fault0, fault1, fault2;
    logic [31:0] deg_float;
    logic [15:0] deg_fixed;
    int         c0 = 0, errors = 0;

    function automatic logic [9:0] to_gray(input logic [9:0] b);
        return b ^ (b >> 1);
    endfunction

    assign pins0 = to_gray(p0);
    assign pins1 = to_gray(p1);
    assign pins2 = to_gray(p2);

    tri1 sda, scl;
    assign sda = m_sda_oe ? 1'b0 : 1'bz;
    assign sda = s_oe[0]  ? 1'b0 : 1'bz;
    assign sda = s_oe[1]  ? 1'b0 : 1'bz;
    assign sda = s_oe[2]  ? 1'b0 : 1'bz;
    assign scl = m_scl_oe ? 1'b0 : 1'bz;

    i2c_master #(.QDIV(4)) master (
        .clk(clk), .rst(rst),
        .cmd_valid(cmd_valid), .cmd(cmd), .wdata(wdata), .ack_in(ack_in),
        .ready(ready), .done(done), .rdata(rdata), .ack_out(ack_out),
        .sda_i(sda), .sda_oe(m_sda_oe), .scl_oe(m_scl_oe)
    );

    i2c_poller #(.BASE_ADDR(7'h20)) poller (
        .clk(clk), .rst(rst), .run(run),
        .cmd_valid(cmd_valid), .cmd(cmd), .wdata(wdata), .ack_in(ack_in),
        .ready(ready), .done(done), .rdata(rdata), .ack_out(ack_out),
        .gray0(gray0), .gray1(gray1), .gray2(gray2), .updated(updated), .err(err)
    );

    mcp23016_model #(.ADDR(7'h20)) chip0 (
        .scl(scl), .sda_i(sda), .sda_oe(s_oe[0]), .gp0_in(pins0[7:0]), .gp1_in({6'b0, pins0[9:8]}));
    mcp23016_model #(.ADDR(7'h21)) chip1 (
        .scl(scl), .sda_i(sda), .sda_oe(s_oe[1]), .gp0_in(pins1[7:0]), .gp1_in({6'b0, pins1[9:8]}));
    mcp23016_model #(.ADDR(7'h22)) chip2 (
        .scl(scl), .sda_i(sda), .sda_oe(s_oe[2]), .gp0_in(pins2[7:0]), .gp1_in({6'b0, pins2[9:8]}));

    // encoder_decode has a 2-flop synchronizer on gray_in, so its sample strobe must
    // arrive two clocks after the new Gray value appears.
    always_ff @(posedge clk) begin
        upd_d1 <= updated;
        upd_d2 <= upd_d1;
    end

    encoder_decode #(.W(10), .MAX_JUMP(2), .RELOCK(4)) dec0 (
        .clk(clk), .rst(rst), .en(upd_d2[0]), .gray_in(gray0), .pos(pos0), .valid(valid0), .fault(fault0));
    encoder_decode #(.W(10), .MAX_JUMP(2), .RELOCK(4)) dec1 (
        .clk(clk), .rst(rst), .en(upd_d2[1]), .gray_in(gray1), .pos(pos1), .valid(valid1), .fault(fault1));
    encoder_decode #(.W(10), .MAX_JUMP(2), .RELOCK(4)) dec2 (
        .clk(clk), .rst(rst), .en(upd_d2[2]), .gray_in(gray2), .pos(pos2), .valid(valid2), .fault(fault2));

    pos_to_degrees deg (.clk(clk), .pos(pos0), .deg_float(deg_float), .deg_fixed(deg_fixed));

    always #5 clk = ~clk;
    always @(posedge clk) if (updated[0]) c0++;

    task automatic wait_passes(input int n);
        int start;
        begin
            start = c0;
            while (c0 < start + n) @(posedge clk);
            repeat (400) @(posedge clk);        // let the float pipeline settle
        end
    endtask

    task automatic check(input string name, input int got, input int exp);
        begin
            if (got !== exp) begin
                errors++;
                $display("FAIL %s: got %0d expected %0d", name, got, exp);
            end else begin
                $display("ok   %s: %0d", name, got);
            end
        end
    endtask

    initial begin
        repeat (10) @(posedge clk);
        rst <= 1'b0;
        run <= 1'b1;

        wait_passes(6);
        check("channel 0 position", pos0, 256);
        check("channel 1 position", pos1, 100);
        check("channel 2 position", pos2, 900);
        check("channel 0 degrees", deg_fixed, 90);
        if (deg_float !== 32'h42B40000) begin errors++; $display("FAIL float for 90 degrees: %h", deg_float); end
        else $display("ok   float for 90 degrees: %h", deg_float);

        p0 = 10'd512;                           // big jump: decoder rejects, then re-locks
        wait_passes(14);
        check("channel 0 after jump", pos0, 512);
        check("channel 0 degrees after jump", deg_fixed, 180);
        if (deg_float !== 32'h43340000) begin errors++; $display("FAIL float for 180 degrees: %h", deg_float); end
        else $display("ok   float for 180 degrees: %h", deg_float);
        check("no decoder fault", fault0, 0);

        if (errors == 0) $display("PASS: all checks passed");
        else             $display("FAILED: %0d errors", errors);
        $finish;
    end

    initial begin
        #20_000_000;
        $display("FAILED: timeout");
        $finish;
    end
endmodule
