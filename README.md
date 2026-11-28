# UART Controller in SystemVerilog

This is my UART project (transmitter and receiver) written in SystemVerilog. I built it to understand how serial communication works at the hardware level. The design sends and receives bytes one bit at a time, supports an optional parity bit, and flags parity and framing errors. I tested it in simulation with a loopback testbench (TX connected to RX) using EDA Playground and Icarus Verilog.

## What is UART?

UART is a serial protocol. Two devices talk using one wire in each direction and there is no shared clock, so both sides agree on a speed (the baud rate) beforehand. Because there is no clock wire, the receiver has to find the start of each bit using timing alone.

## Frame format

One byte is sent as a frame:

```
Idle (1) | Start (0) | D0 D1 D2 D3 D4 D5 D6 D7 | Parity (optional) | Stop (1) | Idle (1)
```

- The line stays high when idle.
- The start bit is 0. The falling edge tells the receiver that a frame is starting.
- The 8 data bits are sent LSB first.
- The parity bit is optional. I used even parity by default (odd parity can be selected with a parameter).
- The stop bit is 1. If the receiver sees 0 there, it is a framing error.

Example, 0x55 (`0101 0101`) sent LSB first with no parity:

| Bit | Start | D0 | D1 | D2 | D3 | D4 | D5 | D6 | D7 | Stop |
|---|---|---|---|---|---|---|---|---|---|---|
| Line | 0 | 1 | 0 | 1 | 0 | 1 | 0 | 1 | 0 | 1 |

## Design

### Parameters

| Parameter | Default | Meaning |
|---|---|---|
| `CLKS_PER_BIT` | 434 | Clock cycles for one bit. This is `CLK_FREQ / BAUD` (50 MHz / 115200 is about 434) |
| `DATA_BITS` | 8 | Number of data bits |
| `PARITY_EN` | 0 | 1 = parity bit is added to the frame |
| `PARITY_ODD` | 0 | 1 = odd parity, 0 = even parity |

### Transmitter (`uart_tx`)

The transmitter is a state machine with five states: IDLE, START, DATA, PARITY and STOP. PARITY is skipped when `PARITY_EN = 0`.

- A counter (`clk_cnt`) counts from 0 to `CLKS_PER_BIT - 1`. Each time it reaches the end, one bit time has passed and the FSM can move on. This is how the baud rate is created.
- When `start` goes high in IDLE, the data byte is copied into a shift register.
- In the DATA state the line shows `shreg[0]` (the LSB). After each bit time the register shifts right, so the next bit comes to position 0. This is why the data goes out LSB first.
- A bit counter (`bit_idx`) counts the 8 data bits.
- The parity bit is the XOR of the data bits for even parity, and the inverse for odd parity.
- `busy` stays high during a frame and `done` pulses for one clock at the end.

### Receiver (`uart_rx`)

The receiver has the same five states, plus a synchronizer on the input.

1. The `rx` input is passed through two flip-flops. The input is asynchronous to my clock, so this reduces the metastability problem.
2. In IDLE, the receiver waits for the line to go low (start bit).
3. It then waits about half a bit time and checks that the line is still low. This rejects short glitches and puts the receiver in the middle of the start bit.
4. After that, it waits one full bit time between samples, so each sample lands in the middle of a bit, where the signal is most stable.
5. Each sampled bit is shifted into the register from the left, so after 8 bits the byte is in the correct order.
6. If parity is enabled, the received parity bit is compared with the parity calculated from the data. A mismatch sets `parity_err`.
7. The stop bit is checked. If it is not 1, `frame_err` is set.
8. At the end, `valid` pulses for one clock and `data`, `parity_err` and `frame_err` are available.

## Files

```
rtl/uart_tx.sv            UART transmitter
rtl/uart_rx.sv            UART receiver
tb/tb_uart_loopback.sv    self-checking loopback testbench
docs/                     waveform and console screenshots
```

## Testing

### Loopback testbench

The TX output is connected directly to the RX input. The testbench sends bytes and checks the received value automatically.

- 4 fixed bytes: `0x00`, `0xFF`, `0x55`, `0xA5`
- 100 random bytes
- For each byte, the testbench waits for `rx_valid` (with a timeout) and checks that `rx_data` equals the byte sent and that `parity_err` and `frame_err` are 0.
- The test prints PASS or FAIL counts at the end.

I ran it twice, once with parity on and once with parity off:

| Run | Result |
|---|---|
| `PE = 1` (parity on) | 104 passed, 0 failed |
| `PE = 0` (parity off) | 104 passed, 0 failed |

The simulation times were 185,160,000 ps with parity and 168,520,000 ps without. The difference is 16,640,000 ps. Divided by 104 frames, that is 160 ns per frame, which is exactly one bit time (16 clocks of 10 ns). This matches the extra parity bit in each frame, so it is a good sanity check that parity is really being transmitted.

Console output: `docs/console_pe1.png` and `docs/console_pe0.png`

![Console output with parity on](docs/console_pe1.png)


![Console output with parity off](docs/console_pe0.png)

### Waveforms

TX frame for 0x55 with parity off. The line shows the start bit, then 1,0,1,0,1,0,1,0 (LSB first), then the stop bit. `state` goes 1 (START), 2 (DATA), 4 (STOP). At the end of the frame `rx_valid` pulses for one clock and `rx_data` changes to 55, which matches `tx_data`.

![TX frame, parity off](docs/tx_no_parity.png)

TX frame for 0x55 with even parity. The PARITY state (3) now appears between DATA and STOP and the frame is 11 bits long. The parity bit is 0 because 0x55 has four 1s.

![TX frame, parity on](docs/tx_parity.png)

The receiver output for a second byte (0xFF): `rx_valid` pulses for one clock in the stop bit and `rx_data` matches `tx_data`.

![RX result](docs/rx_result.png)

## How to run

Online: copy `rtl/uart_tx.sv` and `rtl/uart_rx.sv` into the design box of EDA Playground and the testbench into the testbench box. Choose Icarus Verilog and add `-g2012` in the compile options.

Locally with Icarus Verilog:

```
iverilog -g2012 -o sim rtl/*.sv tb/tb_uart_loopback.sv
vvp sim
```

To change between parity on and off, change `PE` in the testbench (`localparam PE = 1;`).

## Notes and limitations

- I simulated with `CLKS_PER_BIT = 16` to keep the simulation short. The logic is the same for any value, but I did not run the testbench with the real value of 434.
- The loopback test only checks good frames. The parity and framing error flags are checked to stay 0 in these tests, but I have not yet tested them by sending frames with a wrong parity bit or a wrong stop bit.
- I only tested `DATA_BITS = 8` and one stop bit.
- The receiver samples once per bit (no 16x oversampling). After a framing error, the line can still be low when the receiver returns to IDLE, so it may treat that as a new start bit.
- I have not synthesized the design or tested it on an FPGA.

## Future work

- Add tests that send frames with a wrong parity bit and a wrong stop bit, and a test for short glitches on the line.
- Run the tests with `CLKS_PER_BIT = 434`.
- Synthesize with Yosys and look at the cell count.
- Add TX and RX FIFOs, a register interface and interrupt generation.
- Try 16x oversampling in the receiver.

## What I learned

- How the baud rate turns into a clock counter (`CLKS_PER_BIT = CLK_FREQ / BAUD`).
- How a shift register sends bits one at a time, and why UART data goes out LSB first.
- Why the receiver samples in the middle of a bit and why the input needs a two-flop synchronizer.
- How parity works with XOR, and what it can and cannot detect (it catches a single flipped bit but not two).
- How to write a self-checking testbench that prints PASS or FAIL instead of only looking at waveforms.

## Author

Gudupuru Siva Sri Harsha Vardhan,
ECE, 3rd year,
Aditya University.
