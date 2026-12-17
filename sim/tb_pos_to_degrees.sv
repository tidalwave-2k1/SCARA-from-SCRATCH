`timescale 1ns / 1ps
// Checks the floating-point pipeline: 0, 256 and 512 counts -> 0, 90 and 180 degrees.
module tb_pos_to_degrees;
    logic        clk = 0;
    logic [9:0]  pos = '0;
    logic [31:0] deg_float;
    logic [15:0] deg_fixed;
    int          errors = 0;

    pos_to_degrees dut (.*);

    always #5 clk = ~clk;

    task automatic check(input logic [9:0] p, input logic [31:0] exp_f, input logic [15:0] exp_i);
        @(negedge clk) pos = p;
        repeat (150) @(posedge clk);
        #1;
        if (deg_float !== exp_f || deg_fixed !== exp_i) begin
            errors++;
            $display("FAIL pos=%0d: float=%h (exp %h) fixed=%0d (exp %0d)", p, deg_float, exp_f, deg_fixed, exp_i);
        end else begin
            $display("ok   pos=%0d -> float=%h, %0d degrees", p, deg_float, deg_fixed);
        end
    endtask

    initial begin
        check(10'd0,   32'h00000000, 16'd0);
        check(10'd256, 32'h42B40000, 16'd90);    // 90.0
        check(10'd512, 32'h43340000, 16'd180);   // 180.0
        if (errors == 0) $display("PASS: all checks passed");
        else             $display("FAILED: %0d errors", errors);
        $finish;
    end
endmodule
