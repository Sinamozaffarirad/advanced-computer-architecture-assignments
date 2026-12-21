// Assemble MIPS source with the standard mips-assembler, then remap the
// opcodes to the CA1 controller's custom map (lw/sw/beq/bne/slti differ).
const MIPSAssem = require('./node_modules/mips-assembler/dist/umd/mipsassem.umd.js');
const fs=require('fs');
const src=fs.readFileSync(process.argv[2],'utf8');
const u8=new Uint8Array(MIPSAssem.assemble(src));
const REMAP={0x23:0x0a, 0x2b:0x0b, 0x04:0x0c, 0x05:0x0d, 0x0a:0x09}; // std -> CA1
const words=[];
for(let i=0;i<u8.length;i+=4){
  let w=((u8[i]<<24)|(u8[i+1]<<16)|(u8[i+2]<<8)|u8[i+3])>>>0;
  const op=(w>>>26)&63;
  if(REMAP[op]!==undefined) w=((REMAP[op]<<26)|(w&0x03ffffff))>>>0;
  words.push(w);
}
fs.writeFileSync(process.argv[3], words.map(w=>w.toString(16).padStart(8,'0')).join('\n')+'\n');
console.log(words.length, words.map(w=>w.toString(16).padStart(8,'0')).join(' '));
