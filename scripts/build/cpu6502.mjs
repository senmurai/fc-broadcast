// 작은 6502 (공식 명령만, 10진 모드 없음) — 곡 길이를 재려고 FamiStudio 엔진을 돌리는 데만 씀(music.mjs)
export class CPU {
  constructor(mem, onRead) {
    this.m = mem; this.onRead = onRead || null;
    this.a = 0; this.x = 0; this.y = 0; this.s = 0xFD; this.pc = 0;
    this.c = 0; this.z = 0; this.i = 1; this.d = 0; this.v = 0; this.n = 0;
  }
  rd(a) { a &= 0xFFFF; if (this.onRead) this.onRead(a); return this.m[a]; }
  wr(a, v) { this.m[a & 0xFFFF] = v & 0xFF; }
  push(v) { this.m[0x100 | this.s] = v & 0xFF; this.s = (this.s - 1) & 0xFF; }
  pop() { this.s = (this.s + 1) & 0xFF; return this.m[0x100 | this.s]; }
  nz(v) { v &= 0xFF; this.z = v === 0 ? 1 : 0; this.n = v >> 7; return v; }
  get p() { return this.c | this.z << 1 | this.i << 2 | this.d << 3 | 0x30 | this.v << 6 | this.n << 7; }
  set p(v) { this.c = v & 1; this.z = v >> 1 & 1; this.i = v >> 2 & 1; this.d = v >> 3 & 1; this.v = v >> 6 & 1; this.n = v >> 7 & 1; }
  fetch() { const v = this.rd(this.pc); this.pc = (this.pc + 1) & 0xFFFF; return v; }
  w16() { const lo = this.fetch(); return lo | this.fetch() << 8; }
  // 주소 방식 → 주소
  ea(mode) {
    switch (mode) {
      case 'imm': { const a = this.pc; this.pc = (this.pc + 1) & 0xFFFF; return a; }
      case 'zp': return this.fetch();
      case 'zpx': return (this.fetch() + this.x) & 0xFF;
      case 'zpy': return (this.fetch() + this.y) & 0xFF;
      case 'abs': return this.w16();
      case 'abx': return (this.w16() + this.x) & 0xFFFF;
      case 'aby': return (this.w16() + this.y) & 0xFFFF;
      case 'izx': { const z = (this.fetch() + this.x) & 0xFF; return this.m[z] | this.m[(z + 1) & 0xFF] << 8; }
      case 'izy': { const z = this.fetch(); return ((this.m[z] | this.m[(z + 1) & 0xFF] << 8) + this.y) & 0xFFFF; }
      case 'ind': { const a = this.w16(); return this.m[a] | this.m[(a & 0xFF00) | ((a + 1) & 0xFF)] << 8; }
    }
    throw new Error('mode ' + mode);
  }
  adc(v) {
    const r = this.a + v + this.c;
    this.v = (~(this.a ^ v) & (this.a ^ r) & 0x80) ? 1 : 0;
    this.c = r > 0xFF ? 1 : 0; this.a = this.nz(r);
  }
  cmp(r, v) { const t = r - v; this.c = t >= 0 ? 1 : 0; this.nz(t); }
  br(f) { const o = this.fetch(); if (f) this.pc = (this.pc + (o < 128 ? o : o - 256)) & 0xFFFF; }
  step() {
    const op = this.fetch(), e = OPS[op];
    if (!e) throw new Error(`알 수 없는 명령 $${op.toString(16)} @ $${((this.pc - 1) & 0xFFFF).toString(16)}`);
    const [name, mode] = e;
    let a = 0;
    const R = () => this.rd(a);
    if (mode && mode !== 'acc' && mode !== 'rel') a = this.ea(mode);
    switch (name) {
      case 'LDA': this.a = this.nz(R()); break;
      case 'LDX': this.x = this.nz(R()); break;
      case 'LDY': this.y = this.nz(R()); break;
      case 'STA': this.wr(a, this.a); break;
      case 'STX': this.wr(a, this.x); break;
      case 'STY': this.wr(a, this.y); break;
      case 'TAX': this.x = this.nz(this.a); break;
      case 'TAY': this.y = this.nz(this.a); break;
      case 'TXA': this.a = this.nz(this.x); break;
      case 'TYA': this.a = this.nz(this.y); break;
      case 'TSX': this.x = this.nz(this.s); break;
      case 'TXS': this.s = this.x; break;
      case 'PHA': this.push(this.a); break;
      case 'PLA': this.a = this.nz(this.pop()); break;
      case 'PHP': this.push(this.p | 0x10); break;
      case 'PLP': this.p = this.pop(); break;
      case 'AND': this.a = this.nz(this.a & R()); break;
      case 'ORA': this.a = this.nz(this.a | R()); break;
      case 'EOR': this.a = this.nz(this.a ^ R()); break;
      case 'ADC': this.adc(R()); break;
      case 'SBC': this.adc(R() ^ 0xFF); break;
      case 'CMP': this.cmp(this.a, R()); break;
      case 'CPX': this.cmp(this.x, R()); break;
      case 'CPY': this.cmp(this.y, R()); break;
      case 'BIT': { const v = R(); this.z = (this.a & v) ? 0 : 1; this.n = v >> 7; this.v = v >> 6 & 1; break; }
      case 'INC': this.wr(a, this.nz(R() + 1)); break;
      case 'DEC': this.wr(a, this.nz(R() - 1)); break;
      case 'INX': this.x = this.nz(this.x + 1); break;
      case 'INY': this.y = this.nz(this.y + 1); break;
      case 'DEX': this.x = this.nz(this.x - 1); break;
      case 'DEY': this.y = this.nz(this.y - 1); break;
      case 'ASL': case 'LSR': case 'ROL': case 'ROR': {
        let v = mode === 'acc' ? this.a : R(), c;
        if (name === 'ASL') { c = v >> 7; v = v << 1; }
        else if (name === 'LSR') { c = v & 1; v = v >> 1; }
        else if (name === 'ROL') { c = v >> 7; v = v << 1 | this.c; }
        else { c = v & 1; v = v >> 1 | this.c << 7; }
        this.c = c; v = this.nz(v);
        if (mode === 'acc') this.a = v; else this.wr(a, v);
        break;
      }
      case 'JMP': this.pc = a; break;
      case 'JSR': { const r = (this.pc - 1) & 0xFFFF; this.push(r >> 8); this.push(r); this.pc = a; break; }
      case 'RTS': { const lo = this.pop(); this.pc = ((this.pop() << 8 | lo) + 1) & 0xFFFF; break; }
      case 'RTI': { this.p = this.pop(); const lo = this.pop(); this.pc = this.pop() << 8 | lo; break; }
      case 'BCC': this.br(!this.c); break;
      case 'BCS': this.br(this.c); break;
      case 'BEQ': this.br(this.z); break;
      case 'BNE': this.br(!this.z); break;
      case 'BMI': this.br(this.n); break;
      case 'BPL': this.br(!this.n); break;
      case 'BVC': this.br(!this.v); break;
      case 'BVS': this.br(this.v); break;
      case 'CLC': this.c = 0; break;
      case 'SEC': this.c = 1; break;
      case 'CLI': this.i = 0; break;
      case 'SEI': this.i = 1; break;
      case 'CLV': this.v = 0; break;
      case 'CLD': this.d = 0; break;
      case 'SED': this.d = 1; break;
      case 'NOP': break;
      case 'BRK': throw new Error('BRK');
    }
  }
  // 서브루틴 하나를 끝까지(돌아오면 멈춤)
  call(addr, a = 0, x = 0, y = 0, limit = 2e6) {
    this.a = a; this.x = x; this.y = y;
    const ret = 0xFFF0;                          // 돌아올 곳(표시)
    const r = (ret - 1) & 0xFFFF; this.push(r >> 8); this.push(r);
    this.pc = addr;
    for (let n = 0; this.pc !== ret; n++) { if (n > limit) throw new Error('엔진이 돌아오지 않음'); this.step(); }
  }
}

const OPS = [];
const def = (name, list) => { for (const [op, mode] of list) OPS[op] = [name, mode]; };
const ALU = { imm: 0x09, zp: 0x05, zpx: 0x15, abs: 0x0D, abx: 0x1D, aby: 0x19, izx: 0x01, izy: 0x11 };
for (const [name, base] of [['ORA', 0x00], ['AND', 0x20], ['EOR', 0x40], ['ADC', 0x60], ['STA', 0x80], ['LDA', 0xA0], ['CMP', 0xC0], ['SBC', 0xE0]])
  def(name, Object.entries(ALU).filter(([m]) => !(name === 'STA' && m === 'imm')).map(([m, o]) => [base + o, m]));
for (const [name, base] of [['ASL', 0x00], ['ROL', 0x20], ['LSR', 0x40], ['ROR', 0x60]])
  def(name, [[base + 0x0A, 'acc'], [base + 0x06, 'zp'], [base + 0x16, 'zpx'], [base + 0x0E, 'abs'], [base + 0x1E, 'abx']]);
def('INC', [[0xE6, 'zp'], [0xF6, 'zpx'], [0xEE, 'abs'], [0xFE, 'abx']]);
def('DEC', [[0xC6, 'zp'], [0xD6, 'zpx'], [0xCE, 'abs'], [0xDE, 'abx']]);
def('LDX', [[0xA2, 'imm'], [0xA6, 'zp'], [0xB6, 'zpy'], [0xAE, 'abs'], [0xBE, 'aby']]);
def('LDY', [[0xA0, 'imm'], [0xA4, 'zp'], [0xB4, 'zpx'], [0xAC, 'abs'], [0xBC, 'abx']]);
def('STX', [[0x86, 'zp'], [0x96, 'zpy'], [0x8E, 'abs']]);
def('STY', [[0x84, 'zp'], [0x94, 'zpx'], [0x8C, 'abs']]);
def('CPX', [[0xE0, 'imm'], [0xE4, 'zp'], [0xEC, 'abs']]);
def('CPY', [[0xC0, 'imm'], [0xC4, 'zp'], [0xCC, 'abs']]);
def('BIT', [[0x24, 'zp'], [0x2C, 'abs']]);
def('JMP', [[0x4C, 'abs'], [0x6C, 'ind']]);
def('JSR', [[0x20, 'abs']]);
for (const [n, o] of [['BPL', 0x10], ['BMI', 0x30], ['BVC', 0x50], ['BVS', 0x70], ['BCC', 0x90], ['BCS', 0xB0], ['BNE', 0xD0], ['BEQ', 0xF0]]) OPS[o] = [n, 'rel'];
for (const [n, o] of [['BRK', 0x00], ['RTI', 0x40], ['RTS', 0x60], ['PHP', 0x08], ['PLP', 0x28], ['PHA', 0x48], ['PLA', 0x68], ['DEY', 0x88], ['TAY', 0xA8],
  ['INY', 0xC8], ['INX', 0xE8], ['CLC', 0x18], ['SEC', 0x38], ['CLI', 0x58], ['SEI', 0x78], ['TYA', 0x98], ['CLV', 0xB8], ['CLD', 0xD8], ['SED', 0xF8],
  ['TXA', 0x8A], ['TXS', 0x9A], ['TAX', 0xAA], ['TSX', 0xBA], ['DEX', 0xCA], ['NOP', 0xEA]]) OPS[o] = [n, null];
