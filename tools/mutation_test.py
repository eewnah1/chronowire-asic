#!/usr/bin/env python3
"""Small mutation-testing campaign for the RTL evidence suite.

Each mutation copies the repository, applies one semantic RTL defect, and runs
the regression most directly responsible for catching it. A mutation counts as
killed when the command fails or its expected PASS line is absent.
"""
import shutil, subprocess, sys, tempfile
from pathlib import Path

ROOT=Path(__file__).resolve().parent.parent
SRAM='sram_model/RM_IHPSG13_1P_256x16_c2_bm_bist.v sram_model/RM_IHPSG13_1P_core_behavioral_bm_bist.v'
TOP='../src/project.v ../src/chronowire_engine.v ../src/chronowire_host.v ../src/chronowire_capture.v '+SRAM
ENG='../src/chronowire_engine.v '+SRAM

def verilog_cmd(name,tb,sources,expect):
    return (f"mkdir -p output && iverilog -g2012 -DFUNCTIONAL -DSIM -o output/{name}.vvp {tb} {sources} "
            f"&& timeout 8s vvp output/{name}.vvp", expect)

MUTATIONS=[
    {
        'name':'branch-condition-inversion',
        'file':'src/chronowire_engine.v',
        'old':'4\'h9: pc_next = reg_is_zero ? imm8 : (pc + 8\'d1);',
        'new':'4\'h9: pc_next = reg_is_zero ? (pc + 8\'d1) : imm8;',
        **dict(zip(('cmd','expect'),verilog_cmd('mut_uart_rx','tb_uart_rx.v',ENG,'PASS uart rx decode'))),
        'setup':'python3 ../tools/chronowire_asm.py ../programs/uart_rx.cw -o uart_rx.hex --check >/dev/null && ',
    },
    {
        'name':'alu-subtraction-becomes-addition',
        'file':'src/chronowire_engine.v',
        'old':"4'h2: alu_result = regs[rd] - regs[rs];",
        'new':"4'h2: alu_result = regs[rd] + regs[rs];",
        **dict(zip(('cmd','expect'),verilog_cmd('mut_ps2','tb_ps2_tx.v',ENG,'PASS ps2 open-drain transmit frame'))),
        'setup':'python3 ../tools/chronowire_asm.py ../programs/ps2_tx.cw -o ps2_tx.hex --check >/dev/null && ',
    },
    {
        'name':'capture-edge-level-inversion',
        'file':'src/chronowire_capture.v',
        'old':'wire [31:0] trace_record = {timestamp, edge_pin, edge_level};',
        'new':'wire [31:0] trace_record = {timestamp, edge_pin, !edge_level};',
        **dict(zip(('cmd','expect'),verilog_cmd('mut_capture','tb_capture_host.v',TOP,'PASS capture host readout'))),
        'setup':'',
    },
    {
        'name':'fault-inversion-disabled',
        'file':'src/project.v',
        'old':'assign uio_out[p] = selected_out ^ (fault_active & fault_mask[p]);',
        'new':'assign uio_out[p] = selected_out;',
        **dict(zip(('cmd','expect'),verilog_cmd('mut_fault','tb_fault_host.v',TOP,'PASS trigger controlled fault injection'))),
        'setup':'',
    },
]

def copy_repo(dst):
    def ignore(_dir,names):
        return {n for n in names if n in {'.git','output','__pycache__','sim_build'}}
    shutil.copytree(ROOT,dst,ignore=ignore)

def run_one(mut):
    with tempfile.TemporaryDirectory(prefix='chronowire-mut-') as td:
        copy=Path(td)/'repo'
        copy_repo(copy)
        path=copy/mut['file']
        text=path.read_text()
        if mut['old'] not in text:
            raise AssertionError(f"{mut['name']}: mutation target not found")
        path.write_text(text.replace(mut['old'],mut['new'],1))
        cmd='cd test && '+mut['setup']+mut['cmd']
        cp=subprocess.run(cmd,cwd=copy,shell=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=15)
        killed=(cp.returncode!=0) or (mut['expect'] not in cp.stdout)
        detail='killed' if killed else 'SURVIVED'
        print(f"{mut['name']}: {detail}")
        if not killed:
            print(cp.stdout[-1200:])
        return killed

def main():
    if len(sys.argv)>1 and sys.argv[1]=='--list':
        for m in MUTATIONS: print(m['name'])
        return
    killed=sum(run_one(m) for m in MUTATIONS)
    print(f'PASS mutation campaign ({killed}/{len(MUTATIONS)} mutants killed)')
    if killed!=len(MUTATIONS):
        raise SystemExit('FAIL at least one mutant survived')
if __name__=='__main__': main()
