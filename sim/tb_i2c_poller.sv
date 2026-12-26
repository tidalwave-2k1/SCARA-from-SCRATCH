`timescale 1ns / 1ps
// Poller test: i2c_poller + i2c_master + three simulated chips at 0x20, 0x21, 0x22.
// Checks that each channel gets its own chip's pins, that new pin values show up,
// and that run = 0 stops the polling.
module tb_i2c_poller;
    logic       clk = 0, rst = 1, run = 0;
    logic       cmd_valid, ready, done, ack_in, ack_out;
    logic [2:0] cmd;
    logic [7:0] wdata, rdata;
    logic       m_sda_oe, m_scl_oe;
    logic [2:0] s_oe;
    logic [9:0] gray0, gray1, gray2;
    logic [2:0] updated, err;
    logic [9:0] pins0 = 10'h2A5, pins1 = 10'h155, pins2 = 10'h3C3;
    int         c0 = 0, c1 = 0, c2 = 0;
    int         s0, s1, s2;
    int         errors = 0;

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

    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (updated[0]) c0++;
        if (updated[1]) c1++;
        if (updated[2]) c2++;
    end

    // Wait until every channel has updated twice, so a read that started before
    // the pins changed cannot be mistaken for a fresh one.
    task automatic wait_fresh;
        begin
            s0 = c0; s1 = c1; s2 = c2;
            while (!(c0 >= s0 + 2 && c1 >= s1 + 2 && c2 >= s2 + 2)) @(posedge clk);
        end
    endtask

    task automatic check10(input string name, input logic [9:0] got, input logic [9:0] exp);
        begin
            if (got !== exp) begin
                errors++;
                $display("FAIL %s: got %03h expected %03h", name, got, exp);
            end else begin
                $display("ok   %s: %03h", name, got);
            end
        end
    endtask

    initial begin
        repeat (10) @(posedge clk);
        rst <= 1'b0;
        run <= 1'b1;

        wait_fresh;
        check10("channel 0 (chip 0x20)", gray0, pins0);
        check10("channel 1 (chip 0x21)", gray1, pins1);
        check10("channel 2 (chip 0x22)", gray2, pins2);
        check10("no NACK errors", {7'b0, err}, 10'h000);

        pins0 = 10'h001; pins1 = 10'h3FF; pins2 = 10'h200;
        wait_fresh;
        check10("channel 0 after change", gray0, pins0);
        check10("channel 1 after change", gray1, pins1);
        check10("channel 2 after change", gray2, pins2);

        run <= 1'b0;
        repeat (3000) @(posedge clk);
        s0 = c0; s1 = c1; s2 = c2;
        repeat (6000) @(posedge clk);
        if (c0 != s0 || c1 != s1 || c2 != s2) begin
            errors++;
            $display("FAIL run = 0 did not stop the polling");
        end else begin
            $display("ok   run = 0 stops the polling");
        end

        if (errors == 0) $display("PASS: all checks passed");
        else             $display("FAILED: %0d errors", errors);
        $finish;
    end

    initial begin
        #10_000_000;
        $display("FAILED: timeout");
        $finish;
    end
endmodule
