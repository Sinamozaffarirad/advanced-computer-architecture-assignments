// Simulation harness: npm i iverilog-wasm, then `node run.cjs`
const { Icarus } = require('iverilog-wasm');
const fs = require('fs'), path = require('path');
const root = path.join(__dirname, '..');
const files = {};
for (const f of ['mips_pipeline/forwarding_unit.v','mips_pipeline/hazard_detection_unit.v',
  'mips_pipeline/pipeline_frontend.v','mips_pipeline/pipeline_backend.v',
  'mips_pipeline/mips_pipeline.v','shared/ELMNTS1.v','shared/cntrlr.v'])
  files[f] = fs.readFileSync(path.join(root, f), 'utf8');
files['instructionmemory.txt'] = fs.readFileSync(path.join(__dirname,'instructionmemory.txt'),'utf8');
files['datamemory.txt'] = fs.readFileSync(path.join(__dirname,'datamemory.txt'),'utf8');
files['tb.v'] = fs.readFileSync(path.join(__dirname,'tb.v'),'utf8');
(async () => {
  const icarus = await Icarus.load();
  const r = await icarus.run({ files, top: 'tb', flags: ['-g2012'], timeoutMs: 60000 });
  console.log(r.output || r);
  icarus.terminate();
})().catch(e => { console.error('FAIL', e.message); process.exit(1); });
