`timescale 1ns/1ps
module tb_uart_loopback;
  localparam CLKS = 16;           
  localparam PE   = 0;            
  logic clk = 0, rst_n = 0;
  always #5 clk = ~clk;

  logic       start = 0;
  logic [7:0] tx_data = 0;
  logic       tx_line, busy, done;
  logic [7:0] rx_data;
  logic       rx_valid, perr, ferr;
  int pass_cnt = 0, fail_cnt = 0;

  uart_tx #(.CLKS_PER_BIT(CLKS), .PARITY_EN(PE)) u_tx (
    .clk, .rst_n, .start, .data(tx_data), .tx(tx_line), .busy, .done);
  uart_rx #(.CLKS_PER_BIT(CLKS), .PARITY_EN(PE)) u_rx (
    .clk, .rst_n, .rx(tx_line), .data(rx_data), .valid(rx_valid),
    .parity_err(perr), .frame_err(ferr));

  task automatic send_check(input logic [7:0] b);
    int timeout;
    timeout = 0;
    while (busy) @(negedge clk);
    @(negedge clk); tx_data = b; start = 1;
    @(negedge clk); start = 0;
    while (!rx_valid && timeout < CLKS*20) 
      begin 
        @(negedge clk); timeout++; 
      end
    if (!rx_valid)
      begin
        $display("FAIL: timeout for 0x%02h", b); fail_cnt++; 
      end
    else if (rx_data !== b || perr || ferr)
      begin 
        $display("FAIL: sent 0x%02h got 0x%02h perr=%b ferr=%b", b, rx_data, perr, ferr); fail_cnt++; 
      end
    else 
      pass_cnt++;
  endtask

  initial begin
    $dumpfile("dump.vcd"); $dumpvars(0, tb_uart_loopback);
    repeat (4) @(negedge clk); rst_n = 1;
    repeat (4) @(negedge clk);
    send_check(8'h00); send_check(8'hFF); send_check(8'h55); send_check(8'hA5);
    for (int i = 0; i < 100; i++) 
      send_check($urandom_range(0, 255));
    $display("RESULT: %0d passed, %0d failed", pass_cnt, fail_cnt);
    
    if (fail_cnt == 0) $display("ALL TESTS PASSED");
    $finish;
  end
endmodule