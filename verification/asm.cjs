const MIPSAssem = require('mips-assembler/dist/umd/mipsassem.umd.js');
const fs = require('fs');

function assemble(src) {
  const code = Buffer.from(MIPSAssem.assemble(src));
  const words = [];
  for (let i = 0; i < code.length; i += 4) {
    let word = code.readUInt32BE(i);
    const op = word >>> 26;
    if (op === 2 || op === 3) {
      // CA1 encodes j and jal as signed word offsets from PC + 4.
      const offset = (word & 0x03ffffff) - (i / 4 + 1);
      word = (op << 26) | (offset & 0x03ffffff);
    }
    words.push(word.toString(16).padStart(8, '0'));
  }
  return words;
}

module.exports = assemble;

if (require.main === module) {
  const words = assemble(fs.readFileSync(process.argv[2], 'utf8'));
  fs.writeFileSync(process.argv[3], words.join('\n') + '\n');
  console.log(words.length, words.join(' '));
}
