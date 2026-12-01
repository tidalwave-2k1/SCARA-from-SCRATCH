`timescale 1ns / 1ps
module tb_encoder_decode;
    localparam int W = 10;
    logic         clk = 0, rst = 1, en = 0;
    logic [W-1:0] gray_in = '0;
    logic [W-1:0] pos;
    logic         valid, fault;
    int           errors = 0;
    int           cnt    = 0;

    encoder_decode #(.W(W), .MAX_JUMP(2), .RELOCK(4)) dut (.*);

    always #5 clk = ~clk;
    always_ff @(posedge clk) begin   // sample strobe every 4 clocks
        cnt <= cnt + 1;
        en  <= (cnt % 4 == 3);
    end

    function automatic logic [W-1:0] to_gray(input logic [W-1:0] b);
        return b ^ (b >> 1);
    endfunction

    task automatic apply(input logic [W-1:0] b);
        @(negedge clk);
        gray_in = to_gray(b);
    endtask

    task automatic check(input string name, input logic [W-1:0] exp_pos, input logic exp_fault);
        if (pos !== exp_pos || fault !== exp_fault) begin
            errors++;
            $display("FAIL %s: pos=%0d (exp %0d) fault=%0b (exp %0b) t=%0t",
                     name, pos, exp_pos, fault, exp_fault, $time);
        end
    endtask

    logic [W-1:0] v, target;

    initial begin
        gray_in = to_gray(10'd5);
        repeat (6) @(posedge clk);
        @(negedge clk) rst = 0;
        repeat (12) @(posedge clk); #1;
        check("first sample", 10'd5, 1'b0);
        if (valid !== 1'b1) begin errors++; $display("FAIL valid not set"); end

        // Walk one count at a time through a full wrap-around
        for (int k = 1; k <= 1030; k++) begin
            v = (5 + k) % 1024;
            apply(v);
            repeat (12) @(posedge clk); #1;
            check("sweep", v, 1'b0);
        end

        // A big jump should be rejected, then accepted after RELOCK samples
        v      = pos;
        target = v + 10'd200;
        apply(target);
        repeat (10) @(posedge clk); #1;
        check("jump held", v, 1'b1);
        repeat (30) @(posedge clk); #1;
        check("relocked", target, 1'b0);

        if (errors == 0) $display("PASS: all checks passed");
        else             $display("FAILED: %0d errors", errors);
        $finish;
    end
endmodule
