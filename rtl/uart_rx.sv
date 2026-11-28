module uart_rx #(
  parameter CLKS_PER_BIT = 434,
  parameter DATA_BITS    = 8,
  parameter PARITY_EN    = 0,
  parameter PARITY_ODD   = 0
)(
  input  logic clk,
  input  logic  rst_n,
  input  logic   rx,
  output logic [DATA_BITS-1:0] data,
  output logic valid,      
  output logic   parity_err, 
  output logic  frame_err   
);
  typedef enum logic [2:0] {IDLE, START, DATA, PARITY, STOP} state_t;
  state_t state;
  logic rx_meta, rx_sync;         
  logic [15:0] clk_cnt;
  logic [3:0]   bit_idx;
  logic [DATA_BITS-1:0] shreg;
  logic   par_bad;
  wire last_clk = (clk_cnt == CLKS_PER_BIT-1);
  wire expected_par = PARITY_ODD ? ~(^shreg) : (^shreg);

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin rx_meta <= 1'b1; rx_sync <= 1'b1; end
    else begin rx_meta <= rx; rx_sync <= rx_meta; end
  end

  always_ff @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
      state <= IDLE; clk_cnt <= '0; bit_idx <= '0; shreg <= '0;
      data <= '0; valid <= 1'b0; parity_err <= 1'b0; frame_err <= 1'b0;
      par_bad <= 1'b0;
    end else begin
      valid <= 1'b0;
      case (state)
        IDLE: begin
          clk_cnt <= '0; bit_idx <= '0; par_bad <= 1'b0;
          if (!rx_sync) state <= START;    
        end
        START: begin                         // go to middle of start bit
          if (clk_cnt == (CLKS_PER_BIT-1)/2) begin
            clk_cnt <= '0;
            state   <= rx_sync ? IDLE : DATA; // glitch if line went back high
          end else clk_cnt <= clk_cnt + 1'b1;
        end
        DATA: begin                        
          if (last_clk) 
            begin
            clk_cnt <= '0;
            shreg   <= {rx_sync, shreg[DATA_BITS-1:1]};
            if (bit_idx == DATA_BITS-1) begin
              bit_idx <= '0;
              state   <= PARITY_EN ? PARITY : STOP;
            end 
              else bit_idx <= bit_idx + 1'b1;
          end 
          else clk_cnt <= clk_cnt + 1'b1;
        end
        PARITY: begin
          if (last_clk) 
            begin
            clk_cnt <= '0;
            par_bad <= (rx_sync != expected_par);
            state   <= STOP;
          end 
          else clk_cnt <= clk_cnt + 1'b1;
        end
        STOP: begin
          if (last_clk) begin
            clk_cnt    <= '0;
            data       <= shreg;
            frame_err  <= ~rx_sync;      // stop bit must be 1
            parity_err <= par_bad;
            valid      <= 1'b1;
            state      <= IDLE;
          end 
          else clk_cnt <= clk_cnt + 1'b1;
        end
        default: state <= IDLE;
      endcase
    end
  end
endmodule