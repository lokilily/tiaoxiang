// 判定不能跑偏：test/golden.json 是一份固定的标准答案（配方 → 触发了什么、三段、评语）。node --test test/
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { createEngine, BenchError } = require('../src/engine.js');
const data = require('../data/bundle.js');
const M = Object.fromEntries(data.mats.map(m => [m.名, m]));
const e = createEngine({ chords: data.chords, mats: () => M });
const file = process.env.GOLDEN || new URL('golden.json', import.meta.url);
const golden = JSON.parse(readFileSync(file, 'utf8'));

test(`标准答案 ${golden.length} 个配方全部一致`, () => {
  for (const g of golden) {
    const r = e.normRec(g.rec), a = e.analyse(r), st = e.stagesOf(a);
    const got = { rkey: e.rkeyOf(r), fired: a.fired.map(f => f.key), over: a.over, boost: a.boost, v: e.verdict(a), stages: st, lasts: e.lastsText(st), lines: e.linesPlain(a) };
    const want = { rkey: g.rkey, fired: g.fired, over: g.over, boost: g.boost, v: g.v, stages: g.stages, lasts: g.lasts, lines: g.lines };
    assert.deepEqual(got, want, JSON.stringify(g.rec));
  }
});

test('同样的料和比例算同一个', () => {
  const k = r => e.rkeyOf(e.normRec(r));
  assert.equal(k({ 佛手柑: 6, 岩蔷薇: 2 }), k({ 岩蔷薇: 1, 佛手柑: 3 }));
  assert.notEqual(k({ 佛手柑: 3, 岩蔷薇: 1 }), k({ 佛手柑: 3, 岩蔷薇: 2 }));
});

test('配方上限', () => {
  assert.throws(() => e.normRec({}), BenchError);
  assert.throws(() => e.normRec({ 没有这味: 1 }), BenchError);
  assert.throws(() => e.normRec({ 佛手柑: 100 }), BenchError);
  const many = Object.fromEntries(data.mats.slice(0, 31).map(m => [m.名, 1]));
  assert.throws(() => e.normRec(many), BenchError);
});
