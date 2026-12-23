#!/usr/bin/env python3
"""Independent 1-Wire reset/presence/write-slot decoder for W1EDGE logs."""
import re,sys

def parse(text):
    ev=[]
    for line in text.splitlines():
        m=re.search(r"W1EDGE cycle=(\d+) level=([01]) width_cycles=(\d+)",line)
        if m: ev.append(tuple(map(int,m.groups())))
    return ev

def decode(ev):
    # Rising-edge records carry widths of the low pulse that just ended.
    low_pulses=[(t,w) for t,lv,w in ev if lv==1]
    resets=[x for x in low_pulses if x[1]>20000]
    if not resets: raise SystemExit('FAIL missing long 1-Wire reset pulse')
    reset_end=resets[0][0]
    after=[x for x in low_pulses if x[0]>reset_end]
    if not after or not (2000<=after[0][1]<=10000):
        raise SystemExit(f'FAIL missing plausible presence pulse: {after[:2]}')
    slots=after[1:9]
    if len(slots)<8: raise SystemExit(f'FAIL only {len(slots)} write slots')
    bits=[]
    for idx,(t,w) in enumerate(slots):
        if w<1500: bits.append(1)
        elif w>=2400: bits.append(0)
        else: raise SystemExit(f'FAIL ambiguous write slot {idx} low width {w}')
    value=sum(b<<i for i,b in enumerate(bits))
    return value,resets[0][1],after[0][1],slots

def main():
    value,reset_width,presence_width,slots=decode(parse(open(sys.argv[1]).read()))
    print(f'1WIRE reset_cycles={reset_width} presence_cycles={presence_width} byte={value:02x} slots={" ".join(str(x[1]) for x in slots)}')
    if value!=0x33: raise SystemExit(f'FAIL 1-Wire byte expected 33 got {value:02x}')
    print('PASS onewire external decode')
if __name__=='__main__': main()
