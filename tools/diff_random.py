#!/usr/bin/env python3
"""Randomized RTL-versus-reference-model differential regression."""
import argparse, random, subprocess, sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from chronowire_model import EngineModel

ROOT = Path(__file__).resolve().parent.parent
TEST = ROOT / 'test'

def rand_word(r):
    op = r.choices([0,1,2,3,4,5,6,7,8,9,10,11,12,13,14], weights=[3,8,12,8,6,5,5,2,5,8,8,3,2,4,4])[0]
    rd = r.randrange(8); rs = r.randrange(8)
    if op == 0: return (r.randrange(0,12) & 0xfff)
    if op == 1: return 0x1000 | (rd<<8) | r.randrange(256)
    if op == 2: return 0x2000 | (rd<<8) | (rs<<4) | r.randrange(9)
    if op == 3: return 0x3000 | r.randrange(256)
    if op == 4: return 0x4000 | r.randrange(256)
    if op == 5: return 0x5000 | (rs<<4)
    if op == 6: return 0x6000 | (rs<<4)
    if op == 7: return 0x7000 | (r.randrange(8)<<8) | r.randrange(2)
    if op == 8: return 0x8000 | r.randrange(64)
    if op == 9: return 0x9000 | (rd<<8) | r.randrange(64)
    if op == 10: return 0xa000 | (rd<<8) | r.randrange(64)
    if op == 11: return 0xb000 | (rs<<4)
    if op == 12: return 0xc000 | (rd<<8)
    if op == 13: return 0xd000 | (rd<<8)
    return 0xe000 | (r.randrange(2)<<8) | r.randrange(256)

def compile_tb():
    out=TEST/'output'/'tb_diff.vvp'
    cmd=['iverilog','-g2012','-DFUNCTIONAL','-DSIM','-o',str(out),'tb_diff.v',
         '../src/chronowire_engine.v','sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v',
         'sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v']
    subprocess.run(cmd,cwd=TEST,check=True,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True)
    return out

def run_seed(seed,words_n,cycles,vvp):
    r=random.Random(seed)
    words=[rand_word(r) for _ in range(words_n)] + [0xf000]*(256-words_n)
    rx_count=r.randrange(0,9)
    rx_init=[rx_count]+[r.randrange(256) for _ in range(16)]
    (TEST/'diff.hex').write_text('\n'.join(f'{w:04x}' for w in words)+'\n')
    (TEST/'diff_rx.hex').write_text('\n'.join(f'{w:02x}' for w in rx_init)+'\n')
    model=EngineModel(words[:],rx_fifo=rx_init[1:1+rx_count],max_cycles=cycles)
    expected=[]
    for c in range(cycles):
        model.step(c,0xff)
        expected.append((model.pc,model.pins_out,model.pins_oe,int(model.zero),model.event,int(model.active),len(model.rx_fifo),len(model.tx_fifo),model.rx_fifo[0] if model.rx_fifo else 0xff,model.tx_fifo[0] if len(model.tx_fifo)>0 else 0,model.tx_fifo[1] if len(model.tx_fifo)>1 else 0))
    cp=subprocess.run(['vvp',str(vvp),f'+CYCLES={cycles}'],cwd=TEST,check=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=20)
    got=[]
    for line in cp.stdout.splitlines():
        if not line.startswith('DIFF ') or line.startswith('DIFF DONE'): continue
        parts=line.split()
        vals={k:v for k,v in (p.split('=') for p in parts[2:])}
        got.append((int(vals['pc'],16),int(vals['out'],16),int(vals['oe'],16),int(vals['zero']),int(vals['event'],16),int(vals['active']),int(vals['rxc']),int(vals['txc']),int(vals['rxh'],16),int(vals['tx0'],16),int(vals['tx1'],16)))
    if len(got)!=cycles:
        raise AssertionError(f'seed {seed}: got {len(got)} cycles, expected {cycles}\n{cp.stdout[-1000:]}')
    def norm(x):
        x=list(x)
        if x[6]==0: x[8]=0  # RX head is don't-care when empty
        return tuple(x)
    for i,(a,b) in enumerate(zip(got,expected)):
        a,b=norm(a),norm(b)
        if a!=b:
            raise AssertionError(f'seed {seed} mismatch cycle {i}: rtl={a} model={b}\nwords='+','.join(f'{x:04x}' for x in words[:16]))
    return words

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--seeds',type=int,default=20)
    ap.add_argument('--words',type=int,default=64)
    ap.add_argument('--cycles',type=int,default=180)
    a=ap.parse_args()
    vvp=compile_tb()
    for seed in range(1,a.seeds+1):
        run_seed(seed,a.words,a.cycles,vvp)
    print(f'PASS differential random ({a.seeds} seeds x {a.cycles} cycles)')
if __name__=='__main__': main()
