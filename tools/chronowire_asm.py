#!/usr/bin/env python3
"""Chronowire assembler and static timing checker."""
import argparse, re, sys
from dataclasses import dataclass

OPS = {"delay","ldi","alu","out","oe","outr","oer","wait","jmp","jz","jnz","push","pop","in","event","halt","nop"}
REG_RE = re.compile(r"^r([0-7])$", re.I)

def reg(s):
    m = REG_RE.match(s.strip())
    if not m: raise ValueError(f"bad register {s}")
    return int(m.group(1))

def num(s):
    s=s.strip().lower().replace('_','')
    return int(s,16) if s.startswith('0x') else int(s,10)

@dataclass
class Line:
    op: str
    args: list
    label: str|None
    srcline: int

def parse(text):
    lines=[]; labels={}
    pc=0
    for n,raw in enumerate(text.splitlines(),1):
        raw=raw.split(';')[0].split('#')[0].strip()
        if not raw: continue
        label=None
        if ':' in raw:
            label,raw=[x.strip() for x in raw.split(':',1)]
            if label: labels[label]=pc
        if raw:
            parts=re.split(r'[\s,]+',raw)
            lines.append(Line(parts[0].lower(),parts[1:],label,n)); pc+=1
    return lines,labels

def encode_one(op,args,pc,labels):
    def target(v):
        return labels.get(v, num(v) if not v in labels else 0)
    if op=='nop': return 0x0000
    if op=='delay': return 0x0000 | (num(args[0]) & 0xfff)
    if op=='ldi': return 0x1000 | (reg(args[0])<<8) | (num(args[1]) & 0xff)
    if op=='alu':
        fns={'mov':0,'add':1,'sub':2,'and':3,'or':4,'xor':5,'shl':6,'shr':7,'not':8}
        return 0x2000 | (reg(args[0])<<8) | (reg(args[1])<<4) | fns[args[2].lower()]
    if op=='out': return 0x3000 | (num(args[0]) & 0xff)
    if op=='oe': return 0x4000 | (num(args[0]) & 0xff)
    if op=='outr': return 0x5000 | (reg(args[0])<<4)
    if op=='oer': return 0x6000 | (reg(args[0])<<4)
    if op=='wait': return 0x7000 | ((num(args[0])&7)<<8) | (num(args[1])&1)
    if op=='jmp': return 0x8000 | (target(args[0]) & 0xff)
    if op=='jz': return 0x9000 | (reg(args[0])<<8) | (target(args[1]) & 0xff)
    if op=='jnz': return 0xa000 | (reg(args[0])<<8) | (target(args[1]) & 0xff)
    if op=='push': return 0xb000 | (reg(args[0])<<4)
    if op=='pop': return 0xc000 | (reg(args[0])<<8)
    if op=='in': return 0xd000 | (reg(args[0])<<8)
    if op=='event': return 0xe000 | ((num(args[1])&1)<<8) | (num(args[0])&0xff)
    if op=='halt': return 0xf000
    raise ValueError(f"unknown op {op}")

def assemble(text):
    lines,labels=parse(text)
    words=[]
    for pc,l in enumerate(lines):
        try: words.append(encode_one(l.op,l.args,pc,labels))
        except Exception as e: raise ValueError(f"line {l.srcline}: {e}")
    return words,labels,lines

def static_cycles(words):
    """Best-effort linear-cycle table. Waits/pops are data-dependent and marked None."""
    out=[]
    for pc,w in enumerate(words):
        op=w>>12
        if op==0: cycles=(w&0xfff)+1
        elif op in (7,11,12): cycles=None
        else: cycles=1
        out.append((pc,op,cycles))
    return out


def instruction_cost(w):
    op=w>>12
    if op==0: return (w&0xfff)+1
    if op in (7,11,12): return None
    return 1

def successors(pc,w):
    op=w>>12
    target=w&0xff
    if op==8: return [target]
    if op in (9,10): return [pc+1,target]
    return [pc+1]

def analyze_counted_loops(words, max_paths=256, max_len=160):
    """Enumerate acyclic body costs for backward conditional branches.

    Unconditional backward jumps are service loops rather than counted timing
    loops, so they are intentionally not reported as timing-check failures.
    Returns (loops, unknowns). Each loop entry is (header, branch_pc, costs).
    """
    loops=[]; unknown=[]
    n=len(words)
    for pc,w in enumerate(words):
        op=w>>12
        target=w&0xff
        if op not in (9,10) or target>pc or target>=n:
            continue
        costs=[]
        # state: (pc, cost, depth). The final branch cost is included exactly once.
        stack=[(target,0,0)]
        complete=True
        while stack:
            cur,cost,depth=stack.pop()
            if cur>=n or depth>max_len or len(costs)>max_paths:
                complete=False; break
            c=instruction_cost(words[cur])
            if c is None:
                complete=False; break
            cost+=c
            if cur==pc:
                costs.append(cost)
                continue
            # Nested backward control flow makes exact static enumeration unreliable.
            if cur<target:
                complete=False; break
            for succ in successors(cur,words[cur]):
                stack.append((succ,cost,depth+1))
        if not complete or not costs:
            unknown.append((target,pc))
        else:
            loops.append((target,pc,sorted(set(costs))))
    return loops,unknown

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('source')
    ap.add_argument('-o','--output')
    ap.add_argument('--check',action='store_true')
    ap.add_argument('--memh',action='store_true')
    ap.add_argument('--strict-timing',action='store_true')
    a=ap.parse_args()
    text=open(a.source).read()
    words,labels,lines=assemble(text)
    if a.check:
        bad=[]
        for pc,op,cyc in static_cycles(words):
            if cyc is None: bad.append((pc,op))
        print(f"{len(words)} words; {len(labels)} labels; data-dependent ops: {len(bad)}")
        loops,unknown=analyze_counted_loops(words)
        uneven=[]
        for header,branch,costs in loops:
            print(f"timing loop {header}->{branch}: cycle costs {','.join(map(str,costs))}")
            if len(costs)!=1: uneven.append((header,branch,costs))
        leaf_unknown=[]
        for header,branch in unknown:
            nested=False
            for inner_pc in range(header, branch):
                iw=words[inner_pc]
                if iw>>12 in (9,10) and (iw&0xff) <= inner_pc:
                    nested=True
                    break
            if nested:
                print(f"container loop {header}->{branch}: contains a checked inner loop")
            else:
                print(f"timing loop {header}->{branch}: unproven")
                leaf_unknown.append((header,branch))
        if a.strict_timing and (uneven or leaf_unknown):
            for header,branch,costs in uneven:
                print(f"FAIL uneven counted-loop paths {header}->{branch}: {costs}",file=sys.stderr)
            for header,branch in leaf_unknown:
                print(f"FAIL unproven counted loop {header}->{branch}",file=sys.stderr)
            raise SystemExit(1)
    data='\n'.join(f'{w:04x}' for w in words)+'\n'
    if a.output: open(a.output,'w').write(data)
    else: print(data,end='')
if __name__=='__main__': main()
