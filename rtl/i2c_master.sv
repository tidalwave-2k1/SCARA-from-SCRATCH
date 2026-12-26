`timescale 1ns / 1ps
// I2C master, byte level. The poller gives it one command at a time:
//   cmd 1 = START (also used as a repeated START)    cmd 3 = READ one byte
//   cmd 2 = WRITE one byte                           cmd 4 = STOP
// The pins are split into "read the line" (sda_i) and "pull the line low" (sda_oe, scl_oe),
// so the top level or testbench builds the open-drain tri-state:
//   assign sda = sda_oe ? 1'b0 : 1'bz;     (plus a pull-up on the line)
// No clock stretching (plain MCP23016 port reads do not need it).
//
// Every bit lasts four "quarters" of QDIV clocks:
//   quarter 0: SCL low,  put the bit on SDA            (setup)
//   quarter 1: SCL rises
//   quarter 2: SCL high, sample SDA (read bits and the ACK bit)
//   quarter 3: SCL falls                               (hold)
module i2c_master #(
    parameter int QDIV = 250    // clocks per quarter bit: 100 MHz / (4 * 100 kHz) = 250
) (
    input  logic       clk,
    input  logic       rst,
    // command interface
    input  logic       cmd_valid,   // one-clock pulse, only while ready = 1
    input  logic [2:0] cmd,
    input  logic [7:0] wdata,       // byte to send (WRITE)
    input  logic       ack_in,      // READ: 0 = send ACK (want more), 1 = send NACK (last byte)
    output logic       ready,       // idle, can accept a command
    output logic       done,        // one-clock pulse when a command finishes
    output logic [7:0] rdata,       // byte received (READ)
    output logic       ack_out,     // chip's answer after WRITE: 0 = ACK, 1 = NACK
    // bus pins
    input  logic       sda_i,
    output logic       sda_oe,
    output logic       scl_oe
);
    localparam logic [2:0] C_START = 3'd1, C_WRITE = 3'd2, C_READ = 3'd3, C_STOP = 3'd4;

    typedef enum logic [2:0] {S_IDLE, S_START, S_WRITE, S_READ, S_STOP} state_t;
    state_t       state;
    logic [1:0]   ph;       // quarter within the current bit
    logic [3:0]   bitn;     // 0..7 data bits, 8 = ACK bit
    logic [7:0]   shreg;
    logic         ackbit;
    logic         sda_r, scl_r;     // 1 = line released (high), 0 = pulled low
    logic [15:0]  qcnt;
    logic         qtick;

    assign ready  = (state == S_IDLE);
    assign sda_oe = ~sda_r;
    assign scl_oe = ~scl_r;
    assign qtick  = (state != S_IDLE) && (qcnt == 16'(QDIV - 1));

    always_ff @(posedge clk) begin
        done <= 1'b0;
        if (rst) begin
            state   <= S_IDLE;
            ph      <= 2'd0;
            bitn    <= 4'd0;
            shreg   <= 8'h00;
            ackbit  <= 1'b0;
            sda_r   <= 1'b1;
            scl_r   <= 1'b1;
            qcnt    <= 16'd0;
            rdata   <= 8'h00;
            ack_out <= 1'b1;
        end else if (state == S_IDLE) begin
            qcnt <= 16'(QDIV - 1);      // so the first quarter fires on the next clock
            ph   <= 2'd0;
            bitn <= 4'd0;
            if (cmd_valid) begin
                case (cmd)
                    C_START: state <= S_START;
                    C_WRITE: begin state <= S_WRITE; shreg <= wdata; end
                    C_READ:  begin state <= S_READ;  shreg <= 8'h00; ackbit <= ack_in; end
                    C_STOP:  state <= S_STOP;
                    default: ;
                endcase
            end
        end else if (!qtick) begin
            qcnt <= qcnt + 16'd1;
        end else begin
            qcnt <= 16'd0;
            ph   <= ph + 2'd1;
            case (state)
                S_START: begin
                    case (ph)
                        2'd0:    sda_r <= 1'b1;
                        2'd1:    scl_r <= 1'b1;
                        2'd2:    sda_r <= 1'b0;      // SDA falls while SCL is high = START
                        default: begin scl_r <= 1'b0; state <= S_IDLE; done <= 1'b1; end
                    endcase
                end
                S_WRITE: begin
                    if (bitn < 4'd8) begin
                        case (ph)
                            2'd0:    sda_r <= shreg[7];
                            2'd1:    scl_r <= 1'b1;
                            2'd2:    ;
                            default: begin
                                scl_r <= 1'b0;
                                shreg <= {shreg[6:0], 1'b0};
                                bitn  <= bitn + 4'd1;
                            end
                        endcase
                    end else begin                   // ACK bit: the chip drives SDA
                        case (ph)
                            2'd0:    sda_r <= 1'b1;
                            2'd1:    scl_r <= 1'b1;
                            2'd2:    ack_out <= sda_i;
                            default: begin scl_r <= 1'b0; state <= S_IDLE; done <= 1'b1; end
                        endcase
                    end
                end
                S_READ: begin
                    if (bitn < 4'd8) begin
                        case (ph)
                            2'd0:    sda_r <= 1'b1;               // let the chip drive
                            2'd1:    scl_r <= 1'b1;
                            2'd2:    shreg <= {shreg[6:0], sda_i};
                            default: begin scl_r <= 1'b0; bitn <= bitn + 4'd1; end
                        endcase
                    end else begin                   // ACK/NACK bit: the master drives SDA
                        case (ph)
                            2'd0:    sda_r <= ackbit;
                            2'd1:    scl_r <= 1'b1;
                            2'd2:    ;
                            default: begin
                                scl_r <= 1'b0;
                                rdata <= shreg;
                                state <= S_IDLE;
                                done  <= 1'b1;
                            end
                        endcase
                    end
                end
                S_STOP: begin
                    case (ph)
                        2'd0:    sda_r <= 1'b0;
                        2'd1:    scl_r <= 1'b1;
                        2'd2:    sda_r <= 1'b1;      // SDA rises while SCL is high = STOP
                        default: begin state <= S_IDLE; done <= 1'b1; end
                    endcase
                end
                default: state <= S_IDLE;
            endcase
        end
    end
endmodule
