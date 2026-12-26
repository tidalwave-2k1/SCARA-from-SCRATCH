`timescale 1ns / 1ps
// Round-robin poller: reads both GPIO ports of three MCP23016 chips (addresses
// BASE_ADDR, BASE_ADDR+1, BASE_ADDR+2) through i2c_master, one chip after another.
//
// Pseudocode for one chip (this is the 13-step sequence from the walkthrough):
//   step 0  START
//   step 1  WRITE {addr, W}      -> chip must ACK
//   step 2  WRITE 0x00           -> select GP0, chip must ACK
//   step 3  START (repeated)
//   step 4  WRITE {addr, R}      -> chip must ACK
//   step 5  READ, send ACK       -> GP0 byte
//   step 6  READ, send NACK      -> GP1 byte (last byte)
//   step 7  STOP                 -> publish the 10-bit value, move to the next chip
// If a chip does not ACK, the pass jumps to STOP, flags err[ch], and keeps the old value.
//
// Pin mapping assumed: encoder bits [7:0] = GP0[7:0], encoder bits [9:8] = GP1[1:0].
module i2c_poller #(
    parameter logic [6:0] BASE_ADDR = 7'h20
) (
    input  logic       clk,
    input  logic       rst,
    input  logic       run,          // 1 = keep polling, 0 = finish the current chip and idle
    // to i2c_master (command codes must match i2c_master)
    output logic       cmd_valid,
    output logic [2:0] cmd,
    output logic [7:0] wdata,
    output logic       ack_in,
    input  logic       ready,
    input  logic       done,
    input  logic [7:0] rdata,
    input  logic       ack_out,
    // results
    output logic [9:0] gray0,
    output logic [9:0] gray1,
    output logic [9:0] gray2,
    output logic [2:0] updated,      // one-clock pulse per channel when grayN has new data
    output logic [2:0] err           // 1 = the latest pass on that chip got a NACK
);
    localparam logic [2:0] C_START = 3'd1, C_WRITE = 3'd2, C_READ = 3'd3, C_STOP = 3'd4;

    typedef enum logic {P_ISSUE, P_WAIT} pstate_t;
    pstate_t     pstate;
    logic [2:0]  step;
    logic [1:0]  ch;
    logic [7:0]  b0, b1;
    logic        pass_err;
    logic [6:0]  addr;

    assign addr = BASE_ADDR + 7'(ch);

    always_ff @(posedge clk) begin
        cmd_valid <= 1'b0;
        updated   <= 3'b000;
        if (rst) begin
            pstate   <= P_ISSUE;
            step     <= 3'd0;
            ch       <= 2'd0;
            b0       <= 8'h00;
            b1       <= 8'h00;
            pass_err <= 1'b0;
            cmd      <= 3'd0;
            wdata    <= 8'h00;
            ack_in   <= 1'b0;
            gray0    <= 10'd0;
            gray1    <= 10'd0;
            gray2    <= 10'd0;
            err      <= 3'b000;
        end else begin
            case (pstate)
                P_ISSUE: begin
                    if (ready && (run || step != 3'd0)) begin
                        cmd_valid <= 1'b1;
                        ack_in    <= 1'b0;
                        case (step)
                            3'd0:    begin cmd <= C_START; pass_err <= 1'b0; end
                            3'd1:    begin cmd <= C_WRITE; wdata <= {addr, 1'b0}; end
                            3'd2:    begin cmd <= C_WRITE; wdata <= 8'h00; end
                            3'd3:    cmd <= C_START;
                            3'd4:    begin cmd <= C_WRITE; wdata <= {addr, 1'b1}; end
                            3'd5:    begin cmd <= C_READ; ack_in <= 1'b0; end
                            3'd6:    begin cmd <= C_READ; ack_in <= 1'b1; end
                            default: cmd <= C_STOP;
                        endcase
                        pstate <= P_WAIT;
                    end
                end
                P_WAIT: begin
                    if (done) begin
                        pstate <= P_ISSUE;
                        case (step)
                            3'd1, 3'd2, 3'd4: begin
                                if (ack_out) begin        // NACK: give up on this chip, go to STOP
                                    pass_err <= 1'b1;
                                    step     <= 3'd7;
                                end else begin
                                    step <= step + 3'd1;
                                end
                            end
                            3'd5: begin b0 <= rdata; step <= step + 3'd1; end
                            3'd6: begin b1 <= rdata; step <= step + 3'd1; end
                            3'd7: begin
                                step   <= 3'd0;
                                ch     <= (ch == 2'd2) ? 2'd0 : ch + 2'd1;
                                err[ch] <= pass_err;
                                if (!pass_err) begin
                                    case (ch)
                                        2'd0:    gray0 <= {b1[1:0], b0};
                                        2'd1:    gray1 <= {b1[1:0], b0};
                                        default: gray2 <= {b1[1:0], b0};
                                    endcase
                                    updated[ch] <= 1'b1;
                                end
                            end
                            default: step <= step + 3'd1;   // steps 0 and 3
                        endcase
                    end
                end
                default: pstate <= P_ISSUE;
            endcase
        end
    end
endmodule
