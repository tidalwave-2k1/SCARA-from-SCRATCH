`timescale 1ns / 1ps
// SIMULATION ONLY: behavioral model of one MCP23016 I/O expander (the slave side of I2C).
// Add this file as a simulation source, never as a design source.
// Modeled: address match, ACK, command byte (pointer), and sequential reads that alternate
// GP0, GP1, GP0, ... Writes to anything else are ACKed and ignored. GP pins are inputs.
module mcp23016_model #(
    parameter logic [6:0] ADDR = 7'h20
) (
    input  logic       scl,
    input  logic       sda_i,
    output logic       sda_oe,      // 1 = this chip pulls SDA low
    input  logic [7:0] gp0_in,
    input  logic [7:0] gp1_in
);
    localparam int M_ADDR = 0, M_CMD = 1, M_WDATA = 2, M_TX = 3;

    logic       active;       // between START and STOP, and addressed to us (or still checking)
    int         bitcnt;       // rising SCL edges seen in the current byte (0..9)
    int         mode;
    logic [7:0] shreg, txbyte, ptr;
    logic       rw, master_nack;

    initial begin
        active = 1'b0; bitcnt = 0; mode = M_ADDR; shreg = 8'h00; txbyte = 8'h00;
        ptr = 8'h00; rw = 1'b0; master_nack = 1'b0; sda_oe = 1'b0;
    end

    task load_tx;                       // load the next byte to send and drive its first bit
        begin
            txbyte  = ptr[0] ? gp1_in : gp0_in;
            ptr[0]  = ~ptr[0];
            sda_oe  = ~txbyte[7];
        end
    endtask

    always @(negedge sda_i) if (scl === 1'b1) begin     // START or repeated START
        active = 1'b1; bitcnt = 0; mode = M_ADDR; master_nack = 1'b0; sda_oe = 1'b0;
    end

    always @(posedge sda_i) if (scl === 1'b1) begin     // STOP
        active = 1'b0; sda_oe = 1'b0;
    end

    always @(posedge scl) if (active) begin             // a bit is valid on SDA
        if (bitcnt < 8) begin
            if (mode != M_TX) shreg = {shreg[6:0], sda_i};
            bitcnt = bitcnt + 1;
        end else begin                                   // ninth clock = ACK bit
            if (mode == M_TX) master_nack = (sda_i === 1'b1);
            bitcnt = bitcnt + 1;
        end
    end

    always @(negedge scl) if (active) begin             // time to change what we drive
        if (bitcnt == 8) begin
            if (mode == M_TX) begin
                sda_oe = 1'b0;                           // release SDA for the master's ACK/NACK
            end else begin
                case (mode)
                    M_ADDR: begin
                        if (shreg[7:1] == ADDR) begin rw = shreg[0]; sda_oe = 1'b1; end
                        else active = 1'b0;              // not for us: stay silent
                    end
                    M_CMD:   begin ptr = shreg; sda_oe = 1'b1; end
                    default: sda_oe = 1'b1;              // other write data: ACK and ignore
                endcase
            end
        end else if (bitcnt == 9) begin
            bitcnt = 0;
            sda_oe = 1'b0;
            case (mode)
                M_ADDR:  if (rw) begin mode = M_TX; load_tx; end else mode = M_CMD;
                M_CMD:   mode = M_WDATA;
                M_TX:    if (master_nack) active = 1'b0; else load_tx;
                default: ;
            endcase
        end else if (bitcnt >= 1 && mode == M_TX) begin
            sda_oe = ~txbyte[7 - bitcnt];                // next data bit
        end
    end
endmodule
