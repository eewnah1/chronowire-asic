## How it works

Chronowire is a programmable protocol-emulation ASIC. Four deterministic pin-timing engines execute firmware loaded through an SPI host interface. The eight bidirectional pins are protocol pins; ownership logic selects which engine may drive each pin. Alongside the engines, timestamped edge capture, programmable triggering and controlled fault injection support hardware-debugging and reverse-engineering workflows.

UART, SPI, I²C and other protocols are intended to be programs rather than fixed-function silicon.

## How to test

Load a program through the host SPI command interface, write control register zero to enable the desired engines, and observe the bidirectional protocol pins. The repository includes an assembler, example programs and simulation testbenches.

## External hardware

No external hardware is required for the digital simulation smoke tests. Real protocol use may require pull-ups, level shifters or transceivers appropriate to the target bus.
