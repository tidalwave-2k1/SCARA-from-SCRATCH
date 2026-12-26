`timescale 1ns / 1ps
// Core test: i2c_master talks to one simulated MCP23016 at address 0x20.
// 1) full read of GP0 and GP1   2) wrong address gets a NACK and the bus is released
// 3) pins change, read again    (shows the model samples the pins at read time)
module tb_i2c_master;
    logic       clk = 0, rst = 1;
    logic       cmd_valid = 0;
    logic [2:0] cmd = 0;
    logic [7:0] wdata = 0;
    logic       ack_in = 0;
    logic       ready, done, ack_out;
    logic [7:0] rdata;
    logic       m_sda_oe, m_scl_oe, s_sda_oe;
    logic [7:0] gp0 = 8'hA5, gp1 = 8'h02;
    logic [7:0] r0, r1;
    logic       nk;
    int         errors = 0;

    tri1 sda, scl;
    assign sda = m_sda_oe ? 1'b0 : 1'bz;
    assign sda = s_sda_oe ? 1'b0 : 1'bz;
    assign scl = m_scl_oe ? 1'b0 : 1'bz;

    i2c_master #(.QDIV(4)) dut (
        .clk(clk), .rst(rst),
        .cmd_valid(cmd_valid), .cmd(cmd), .wdata(wdata), .ack_in(ack_in),
        .ready(ready), .done(done), .rdata(rdata), .ack_out(ack_out),
        .sda_i(sda), .sda_oe(m_sda_oe), .scl_oe(m_scl_oe)
    );

    mcp23016_model #(.ADDR(7'h20)) chip (
        .scl(scl), .sda_i(sda), .sda_oe(s_sda_oe), .gp0_in(gp0), .gp1_in(gp1)
    );

    always #5 clk = ~clk;

    task automatic xfer(input logic [2:0] c, input logic [7:0] d, input logic a);
        begin
            @(posedge clk);
            while (!ready) @(posedge clk);
            cmd <= c; wdata <= d; ack_in <= a; cmd_valid <= 1'b1;
            @(posedge clk);
            cmd_valid <= 1'b0;
            @(posedge clk);
            while (!done) @(posedge clk);
        end
    endtask

    task automatic read_chip(input logic [6:0] a);
        begin
            nk = 1'b0;
            xfer(3'd1, 8'h00, 1'b0);                       // START
            xfer(3'd2, {a, 1'b0}, 1'b0);  nk = nk | ack_out;  // address + write
            xfer(3'd2, 8'h00, 1'b0);      nk = nk | ack_out;  // command: start at GP0
            xfer(3'd1, 8'h00, 1'b0);                       // repeated START
            xfer(3'd2, {a, 1'b1}, 1'b0);  nk = nk | ack_out;  // address + read
            xfer(3'd3, 8'h00, 1'b0);      r0 = rdata;      // GP0, send ACK
            xfer(3'd3, 8'h00, 1'b1);      r1 = rdata;      // GP1, send NACK
            xfer(3'd4, 8'h00, 1'b0);                       // STOP
        end
    endtask

    task automatic check8(input string name, input logic [7:0] got, input logic [7:0] exp);
        begin
            if (got !== exp) begin
                errors++;
                $display("FAIL %s: got %02h expected %02h", name, got, exp);
            end else begin
                $display("ok   %s: %02h", name, got);
            end
        end
    endtask

    task automatic check_bus_idle(input string name);
        begin
            if (sda !== 1'b1 || scl !== 1'b1) begin
                errors++;
                $display("FAIL %s: bus not released (sda=%b scl=%b)", name, sda, scl);
            end else begin
                $display("ok   %s: bus released", name);
            end
        end
    endtask

    initial begin
        repeat (10) @(posedge clk);
        rst <= 1'b0;
        repeat (10) @(posedge clk);

        read_chip(7'h20);
        check8("GP0 read", r0, 8'hA5);
        check8("GP1 read", r1, 8'h02);
        check8("all ACKed (0 = yes)", {7'b0, nk}, 8'h00);
        check_bus_idle("after read");

        xfer(3'd1, 8'h00, 1'b0);
        xfer(3'd2, {7'h25, 1'b0}, 1'b0);
        check8("wrong address NACKed (1 = NACK)", {7'b0, ack_out}, 8'h01);
        xfer(3'd4, 8'h00, 1'b0);
        check_bus_idle("after NACK + stop");

        gp0 = 8'h3C; gp1 = 8'h01;
        read_chip(7'h20);
        check8("GP0 after pins change", r0, 8'h3C);
        check8("GP1 after pins change", r1, 8'h01);

        if (errors == 0) $display("PASS: all checks passed");
        else             $display("FAILED: %0d errors", errors);
        $finish;
    end

    initial begin
        #5_000_000;
        $display("FAILED: timeout");
        $finish;
    end
endmodule
