// 把 data/ 下的三份源数据打成 data/bundle.js，这样页面不用 fetch，双击打开也能跑。改完数据跑一次：node scripts/build-data.mjs
import { readFileSync, writeFileSync } from 'node:fs';
const here = new URL('../data/', import.meta.url);
const read = n => readFileSync(new URL(n, here), 'utf8');
const mats = read('mats.jsonl').split('\n').filter(l => l.trim()).map(l => JSON.parse(l));
const chords = JSON.parse(read('chords.json'));
const bottle = JSON.parse(read('bottle.json'));
const out = '/* 生成文件，别手改：node scripts/build-data.mjs */\n(function (r) { var d = ' + JSON.stringify({ mats, chords, bottle }) +
  ';\n if (typeof module === "object" && module.exports) module.exports = d; else (r.TiaoXiang = r.TiaoXiang || {}).data = d; })(typeof self !== "undefined" ? self : this);\n';
writeFileSync(new URL('bundle.js', here), out);
console.log('bundle.js', mats.length, '味', chords.CHORDS.length, '配合', chords.RULES.length, '规则');
