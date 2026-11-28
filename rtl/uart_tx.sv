`timescale 1ns/1ps
module uart_tx #(
  parameter CLKS_PER_BIT = 434,
  parameter DATA_BITS    = 8,
  parameter PARITY_EN    = 0,
  parameter PARITY_ODD   = 0
)(
  input  logic clk,
  input  logic rst_n,
  input  logic  start, 
  input  logic [DATA_BITS-1:0] data,
  output logic tx,
  output logic  busy,
  output logic  done 
);
  typedef enum logic [2:0] {IDLE, START, DATA, PARITY, STOP} state_t;
  state_t state;
  logic [15:0]          clk_cnt;
  logic [3:0]           bit_idx;
  logic [DATA_BITS-1:0] shreg;
  logic                 par;
  wire last_clk = (clk_cnt == CLKS_PER_BIT-1);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= IDLE; tx <= 1'b1; busy <= 1'b0; done <= 1'b0;
      clk_cnt <= '0; bit_idx <= '0; shreg <= '0; par <= 1'b0;
    end else begin
      done <= 1'b0;
      case (state)
        IDLE: begin
          tx <= 1'b1; clk_cnt <= '0; bit_idx <= '0;
          if (start) begin
            shreg <= data;
            par   <= PARITY_ODD ? ~(^data) : (^data);
            busy  <= 1'b1;
            state <= START;
          end
        end
        START: begin
          tx <= 1'b0;
          if (last_clk) begin clk_cnt <= '0; state <= DATA;
          end
          else clk_cnt <= clk_cnt + 1'b1;
        end
        DATA: begin
          tx <= shreg[0];
          if (last_clk) begin
            clk_cnt <= '0;
            shreg   <= {1'b0, shreg[DATA_BITS-1:1]};
            if (bit_idx == DATA_BITS-1) 
              begin
              bit_idx <= '0;
              state   <= PARITY_EN ? PARITY : STOP;
            end 
            else bit_idx <= bit_idx + 1'b1;
          end 
          else clk_cnt <= clk_cnt + 1'b1;
        end
        PARITY: begin
          tx <= par;
          if (last_clk) 
            begin 
              clk_cnt <= '0; state <= STOP; 
            end
          else 
            clk_cnt <= clk_cnt + 1'b1;
        end
        STOP: begin
          tx <= 1'b1;
          if (last_clk)
            begin
            clk_cnt <= '0; state <= IDLE; busy <= 1'b0; done <= 1'b1;
          end 
          else clk_cnt <= clk_cnt + 1'b1;
        end
        default: state <= IDLE;
      endcase
    end
  end
endmodule