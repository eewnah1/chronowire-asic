#!/usr/bin/env python3
"""Cycle-accurate Python reference model for the Chronowire core ISA."""
from dataclasses import dataclass, field

@dataclass
class EngineModel:
    words: list[int]
    rx_fifo: list[int] = field(default_factory=list)
    max_cycles: int = 10000
    regs: list[int] = field(default_factory=lambda: [0]*8)
    pc: int = 0
    pins_out: int = 0
    pins_oe: int = 0
    zero: bool = False
    active: bool = True
    event: int = 0
    delay: int = 0
    tx_fifo: list[int] = field(default_factory=list)
    trace: list[tuple[int,int,int]] = field(default_factory=list)  # cycle,out,oe

    def step(self, cycle:int, pins_in:int=0):
        if not self.active:
            return
        if len(self.tx_fifo) >= 16 and ((self.words[self.pc] >> 12) == 0xb):
            self.trace.append((cycle,self.pins_out,self.pins_oe)); return
        if self.delay:
            self.delay -= 1
        else:
            w = self.words[self.pc] if self.pc < len(self.words) else 0xf000
            op=w>>12; rd=(w>>8)&7; rs=(w>>4)&7; imm8=w&0xff; imm12=w&0xfff; fn=w&0xf
            advance=True
            if op==0x0:
                self.delay=imm12
            elif op==0x1:
                self.regs[rd]=imm8; self.zero=(imm8==0)
            elif op==0x2:
                a=self.regs[rd]; b=self.regs[rs]
                if fn==0: v=b
                elif fn==1: v=(a+b)&0xffff
                elif fn==2: v=(a-b)&0xffff
                elif fn==3: v=a&b
                elif fn==4: v=a|b
                elif fn==5: v=a^b
                elif fn==6: v=(a<<1)&0xffff
                elif fn==7: v=a>>1
                elif fn==8: v=(~a)&0xffff
                else: v=a
                self.regs[rd]=v; self.zero=(v==0)
            elif op==0x3: self.pins_out=imm8
            elif op==0x4: self.pins_oe=imm8
            elif op==0x5: self.pins_out=self.regs[rs]&0xff
            elif op==0x6: self.pins_oe=self.regs[rs]&0xff
            elif op==0x7:
                if ((pins_in>>rd)&1)==(w&1): pass
                else: advance=False
            elif op==0x8: self.pc=imm8; advance=False
            elif op==0x9:
                cond=self.zero if rd==7 else self.regs[rd]==0
                self.pc=imm8 if cond else (self.pc+1)&0xff; advance=False
            elif op==0xa:
                cond=self.zero if rd==7 else self.regs[rd]==0
                self.pc=(self.pc+1)&0xff if cond else imm8; advance=False
            elif op==0xb:
                if len(self.tx_fifo)<16:
                    self.tx_fifo.append(self.regs[rs]&0xff)
                else: advance=False
            elif op==0xc:
                if self.rx_fifo:
                    v=self.rx_fifo.pop(0); self.regs[rd]=v; self.zero=(v==0)
                else: advance=False
            elif op==0xd:
                self.regs[rd]=pins_in; self.zero=(pins_in==0)
            elif op==0xe:
                if (w >> 8) & 1:
                    self.event |= imm8
                else:
                    self.event &= (~imm8) & 0xffff
            elif op==0xf:
                if fn==0: self.active=False
            if advance: self.pc=(self.pc+1)&0xff
        self.trace.append((cycle,self.pins_out,self.pins_oe))

    def run(self, pins_in=0):
        for c in range(self.max_cycles):
            if not self.active: break
            self.step(c,pins_in)
        return self.trace

def load_memh(path):
    return [int(x,16) for x in open(path) if x.strip()]
