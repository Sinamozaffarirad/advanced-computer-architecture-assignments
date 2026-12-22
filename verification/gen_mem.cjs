// node gen_mem.cjs  ->  builds instructionmemory.txt (256 hex words) from prog.asm
const assemble = require('./asm.cjs');
const fs = require('fs');
const words = assemble(fs.readFileSync('prog.asm', 'utf8'));
const lines = Array.from({length: 256}, (_, i) => words[i] || '00000000');
fs.writeFileSync('instructionmemory.txt', lines.join('\n') + '\n');
console.log('wrote instructionmemory.txt:', words.length, 'instructions');
