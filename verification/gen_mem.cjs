// node gen_mem.cjs  ->  builds instructionmemory.txt (256 hex words) from prog.asm
const MIPSAssem = require('./node_modules/mips-assembler/dist/umd/mipsassem.umd.js');
const fs = require('fs');
const src = fs.readFileSync('prog.asm', 'utf8');
const u8 = new Uint8Array(MIPSAssem.assemble(src));
const REMAP = {0x23:0x0a, 0x2b:0x0b, 0x04:0x0c, 0x05:0x0d, 0x0a:0x09}; // standard MIPS -> CA1 map
const words = [];
for (let i = 0; i < u8.length; i += 4) {
  let w = ((u8[i]<<24)|(u8[i+1]<<16)|(u8[i+2]<<8)|u8[i+3]) >>> 0;
  const op = (w >>> 26) & 63;
  if (REMAP[op] !== undefined) w = ((REMAP[op]<<26)|(w & 0x03ffffff)) >>> 0;
  words.push(w);
}
const lines = Array.from({length:256}, (_,i) => words[i] !== undefined ? words[i].toString(16).padStart(8,'0') : '00000000');
fs.writeFileSync('instructionmemory.txt', lines.join('\n') + '\n');
console.log('wrote instructionmemory.txt:', words.length, 'instructions');
