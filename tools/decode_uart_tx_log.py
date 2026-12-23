#!/usr/bin/env python3
"""Independent UART 8N1 decoder for tb_uart_tx EDGE log lines.

The decoder uses only output-pin transition timestamps. It synchronizes to a
falling edge after idle, samples each data-bit centre, checks the stop level,
then scans for the next start bit. It is deliberately independent of the RTL
program counter and FIFO state.
"""
import re
import sys

BIT = 32
EXPECTED = [0x55, 0xA5, 0x00, 0xFF]

def level_at(events, t):
    level = 1  # UART idle high before the first edge
    for edge_t, edge_level in events:
        if edge_t > t:
            break
        level = edge_level
    return level

def decode(text):
    events=[]
    for line in text.splitlines():
        m=re.search(r"EDGE \d+ cycle=(\d+) level=([01])", line)
        if m:
            events.append((int(m.group(1)), int(m.group(2))))
    if not events:
        raise SystemExit("FAIL no UART edge events")
    pos=0
    while pos < len(events) and events[pos][1] != 0:
        pos += 1
    if pos == len(events):
        raise SystemExit("FAIL no start edge")
    out=[]
    while len(out) < len(EXPECTED):
        start=events[pos][0]
        if level_at(events, start + BIT//2) != 0:
            raise SystemExit(f"FAIL bad start bit at cycle {start}")
        value=0
        for bit in range(8):
            sample=start + BIT*(bit+1) + BIT//2
            if level_at(events, sample):
                value |= 1 << bit
        stop_sample=start + BIT*9 + BIT//2
        if level_at(events, stop_sample) != 1:
            raise SystemExit(f"FAIL bad stop bit for byte {len(out)} at cycle {stop_sample}")
        out.append(value)
        if len(out) == len(EXPECTED):
            break
        scan_from=start + BIT*9 + BIT//2 + 1
        candidates=[i for i in range(pos+1,len(events)) if events[i][0] >= scan_from and events[i][1] == 0]
        if not candidates:
            raise SystemExit(f"FAIL missing frame {len(out)}")
        pos=candidates[0]
    return out

def main():
    text=open(sys.argv[1]).read() if len(sys.argv)>1 else sys.stdin.read()
    got=decode(text)
    print("UART decoded bytes:", " ".join(f"{x:02x}" for x in got))
    if got != EXPECTED:
        raise SystemExit(f"FAIL UART decode expected {' '.join(f'{x:02x}' for x in EXPECTED)}")
    print("PASS uart tx external decode")

if __name__ == '__main__':
    main()
