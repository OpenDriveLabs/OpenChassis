// validate-mf61.js — compares mf61.js against 1,980 independent reference points. Run: bun validation/validate-mf61.js (or node >= 18).
// Data source: https://github.com/samvedh4502/mf61-tyre-model (MIT) — data/mf61_reference.csv and data/sample.tir (sample.tir: ExternData, BSD-2).
const { parseTir, mfPrepare, mf61 } = require("./mf61.js");
async function main() {
  const RAW = "https://raw.githubusercontent.com/samvedh4502/mf61-tyre-model/main/data/";
  const tir = await fetch(RAW + "sample.tir").then(r => r.text());
  const csv = await fetch(RAW + "mf61_reference.csv").then(r => r.text());
  const c = mfPrepare(parseTir(tir));
  const rows = csv.trim().split("\n").slice(1).map(l => l.split(",").map(Number));
  const cols = ["Fx0", "Fy0", "Mz0", "Fx", "Fy", "Mz"];
  for (const mode of [{ name: "tan(alpha) (MFeval/TNO)", opts: {} }, { name: "raw alpha (reference convention for Fy0)", opts: { useAlphaStar: false } }]) {
    const max = Object.fromEntries(cols.map(k => [k, 0]));
    for (const r of rows) { const o = mf61(c, { alpha: r[0], kappa: r[1], Fz: r[2], gamma: r[3], ...mode.opts }); cols.forEach((k, i) => { max[k] = Math.max(max[k], Math.abs(o[k] - r[4 + i])); }); }
    console.log(mode.name, Object.fromEntries(cols.map(k => [k, +max[k].toFixed(4)])));
  }
}
main();
