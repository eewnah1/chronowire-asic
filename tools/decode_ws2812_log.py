#!/usr/bin/env python3
"""Independent WS2812 edge-log decoder."""
import re,sys

def decode(text):
    ev=[]
    for line in text.splitlines():
        m=re.search(r"WEDGE cycle=(\d+) level=([01]) width_cycles=(\d+)",line)
        if m: ev.append(tuple(map(int,m.groups())))
    if len(ev)<47: raise SystemExit(f'FAIL too few WS2812 edges: {len(ev)}')
    bits=[]; errors=[]
    # Odd falling-edge records carry each bit's high width. The following
    # rising edge, when present, carries the low width; the final bit has no
    # subsequent rising edge because the line remains low for the reset latch.
    high_edges=[e for e in ev if e[1]==0]
    for bit_index,e in enumerate(high_edges[:24]):
        hi=e[2]
        if 32<=hi<=48: bits.append(1); expect_lo=(13,30)
        elif 13<=hi<=27: bits.append(0); expect_lo=(30,48)
        else:
            errors.append(f'bit {bit_index} high width {hi}')
            bits.append(0); expect_lo=(0,999)
        pos=ev.index(e)
        if bit_index<23:
            if pos+1>=len(ev) or ev[pos+1][1]!=1:
                errors.append(f'bit {bit_index} missing next rising edge')
            else:
                lo=ev[pos+1][2]
                if not (expect_lo[0]<=lo<=expect_lo[1]):
                    errors.append(f'bit {bit_index} hi={hi} lo={lo}')
    if len(bits)<24: raise SystemExit('FAIL incomplete 24-bit GRB frame')
    value=0
    for b in bits[:24]: value=(value<<1)|b
    return value,errors

def main():
    value,errors=decode(open(sys.argv[1]).read())
    print(f'WS2812 decoded GRB: {value:06x}; errors={len(errors)}')
    if errors: raise SystemExit('FAIL WS2812 timing decode: '+ '; '.join(errors[:4]))
    if value!=0x804020: raise SystemExit(f'FAIL WS2812 expected 804020, got {value:06x}')
    print('PASS ws2812 external decode')
if __name__=='__main__': main()
