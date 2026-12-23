#!/usr/bin/env python3
"""Independent one-frame UART 8N1 decoder for EDGE logs."""
import argparse,re

def level_at(events,t):
    level=1
    for edge_t,edge_level in events:
        if edge_t>t: break
        level=edge_level
    return level

def decode(text,bit):
    events=[]
    for line in text.splitlines():
        m=re.search(r"EDGE \d+ cycle=(\d+) level=([01])",line)
        if m: events.append((int(m.group(1)),int(m.group(2))))
    if not events: raise SystemExit('FAIL no UART edges')
    pos=next((i for i,e in enumerate(events) if e[1]==0),None)
    if pos is None: raise SystemExit('FAIL no start edge')
    start=events[pos][0]
    value=0
    if level_at(events,start+bit//2)!=0: raise SystemExit('FAIL bad start bit')
    for n in range(8):
        if level_at(events,start+(n+1)*bit+bit//2): value|=1<<n
    if level_at(events,start+9*bit+bit//2)!=1: raise SystemExit('FAIL bad stop bit')
    return value

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('log')
    ap.add_argument('--bit',type=int,required=True)
    ap.add_argument('--expect',type=lambda x:int(x,16),required=True)
    a=ap.parse_args()
    value=decode(open(a.log).read(),a.bit)
    print(f'UART replay decoded byte: {value:02x}')
    if value!=a.expect: raise SystemExit(f'FAIL UART replay expected {a.expect:02x}')
    print('PASS uart replay external decode')
if __name__=='__main__': main()
