`timescale 1ns / 1ps
// System check: three independent channels, zero offset, and degrees mode.
module tb_top_Dec13_19;
    logic        clk  = 0;
    logic        btnC = 1, btnU = 0, btnD = 0;
    logic [15:0] sw   = '0;
    logic [15:0] led;
    int          errors = 0;

    top_Dec13_19 #(.TICK_DIV(100)) dut (.*);

    always #5 clk = ~clk;

    function automatic logic [9:0] to_gray(input logic [9:0] b);
        return b ^ (b >> 1);
    endfunction

    task automatic press_u;
        @(negedge clk) btnU = 1;
        repeat (8) @(posedge clk);
        @(negedge clk) btnU = 0;
        repeat (8) @(posedge clk);
    endtask

    task automatic press_d;
        @(negedge clk) btnD = 1;
        repeat (8) @(posedge clk);
        @(negedge clk) btnD = 0;
        repeat (8) @(posedge clk);
    endtask

    task automatic check(input string name, input int expected);
        repeat (3000) @(posedge clk);
        #1;
        if (led[9:0] !== expected[9:0]) begin
            errors++;
            $display("FAIL %s: LEDs=%0d expected %0d", name, led[9:0], expected);
        end else begin
            $display("ok   %s: %0d", name, led[9:0]);
        end
    endtask

    initial begin
        repeat (20) @(posedge clk);
        @(negedge clk) btnC = 0;
        repeat (200) @(posedge clk);

        sw[11:10] = 2'd0;  sw[12] = 1'b0;
        sw[9:0] = to_gray(10'd100);  press_u;
        check("ch0 loaded 100", 100);

        press_d;
        check("ch0 zeroed", 0);

        sw[11:10] = 2'd1;
        check("ch1 untouched", 0);

        sw[9:0] = to_gray(10'd50);  press_u;
        check("ch1 loaded 50", 50);

        sw[11:10] = 2'd0;
        check("ch0 still zero", 0);

        sw[9:0] = to_gray(10'd110);  press_u;
        check("ch0 110 relative to zero", 10);

        sw[11:10] = 2'd1;
        sw[9:0] = to_gray(10'd256);  press_u;
        sw[12] = 1'b1;
        check("ch1 256 counts = 90 degrees", 90);

        if (errors == 0) $display("PASS: all checks passed");
        else             $display("FAILED: %0d errors", errors);
        $finish;
    end
endmodule
