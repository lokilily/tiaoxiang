import test from 'node:test';
import assert from 'node:assert/strict';
import { createRequire } from 'node:module';
const require = createRequire(import.meta.url);
const { createBench } = require('../src/core.js');
const data = require('../data/bundle.js');

const mem = () => { let t = null; return { load: () => t, save: x => { t = x; }, peek: () => t }; };
const SPEC = { shape: 'round', capKind: 'ball', cap: 'gold', accent: 'gold', labK: 'oval', paper: 'white', deco: 'ribbon' };
const REC = { 佛手柑: 3, 岩蔷薇: 1 };
const THREE = { 佛手柑: 2, 小花茉莉: 2, 岩蔷薇: 1 };
const make = (o = {}) => { let t = 1e9; const b = createBench({ data, storage: mem(), now: () => t, ...o }); b.jump = m => { t += m * 60; }; return b; };

test('示范瓶能摆上，配方都在料库里', async () => {
  const b = make({ seed: 'demo' });
  const s = await b.shelf();
  assert.equal(s.bottles.length, 9);
  assert.ok(s.bottles.every(x => x.demo));
  assert.equal(s.faces.length, 6);
});

test('示范瓶不算玩家做的事：不发事件、不解锁配合、不挡配方、模型照样写', async () => {
  const ev = [];
  let calls = 0;
  const b = make({ seed: 'demo', onEvent: e => ev.push(e.type), writer: async () => { calls++; return JSON.stringify({ 前: '模型写的', 中: null, 尾: null, pairs: [] }); } });
  const s = await b.shelf();
  assert.deepEqual(ev, []);
  assert.equal(calls, 0);
  assert.deepEqual(await b.book(), []);
  assert.equal((await b.state()).me, null);
  const rec = s.bottles[0].recipe;
  assert.equal((await b.smell(rec)).lines[0], '模型写的');
  const own = await b.seal(rec, '同配方', SPEC);
  assert.ok(own.id);
  assert.equal((await b.clearDemos()).bottles, 1);
});

test('封瓶、查重、配饰、比例相同算同一瓶', async () => {
  const b = make();
  const r = await b.seal(REC, '一号', SPEC);
  assert.equal(r.face, 1);
  assert.equal(r.bottle.spec.deco, 'ribbon');
  await assert.rejects(() => b.seal({ 佛手柑: 6, 岩蔷薇: 2 }, '二号', SPEC), /已经做过了/);
  await assert.rejects(() => b.seal({ 佛手柑: 1 }, '二号', { ...SPEC, deco: '翅膀' }), /配饰/);
  await assert.rejects(() => b.seal({ 佛手柑: 1 }, '', SPEC), /名字/);
  assert.equal((await b.smell({ 岩蔷薇: 2, 佛手柑: 6 })).dup.name, '一号');
});

test('喷一百下：液面、记录、用完自己去「用完了的」、不能再喷', async () => {
  const b = make(), { id } = await b.seal(REC, '一号', SPEC);
  let r;
  for (let i = 0; i < 100; i++) r = await b.spray(id, i === 0 ? { note: '第一下' } : {});
  assert.equal(r.uses, 0);
  assert.equal(r.face, 5);
  assert.equal(r.bottle.log.length, 100);
  assert.equal(r.bottle.log[0].t, '第一下');
  await assert.rejects(() => b.spray(id), /用完了/);
  await assert.rejects(() => b.seal(REC, '再来', SPEC), /已经做过了/);
});

test('自己写一句、写香评', async () => {
  const b = make(), { id } = await b.seal(REC, '一号', SPEC);
  const s = await b.spray(id);
  const n = await b.note(id, s.log, '开会之前');
  assert.equal(n.bottle.log[0].t, '开会之前');
  assert.equal((await b.review(id, '像雨前')).bottle.rv, '像雨前');
});

test('前中尾按真实时间走，变了说一声，散了就没了', async () => {
  const ev = [], b = make({ onEvent: e => ev.push(e) }), { id, bottle } = await b.seal(THREE, '一号', SPEC);
  assert.ok(bottle.stages[0] < bottle.stages[1] && bottle.stages[1] < bottle.stages[2]);
  await b.spray(id);
  assert.ok((await b.state()).me);
  b.jump(bottle.stages[0] + 1);
  const a = await b.state();
  assert.equal(a.me.stage, '中调');
  assert.match(a.notes[0], /到中调了/);
  b.jump(bottle.stages[2] + 1);
  const c = await b.state();
  assert.equal(c.me, null);
  assert.match(c.notes[0], /散了/);
  assert.ok(ev.some(e => e.type === 'sealed') && ev.some(e => e.type === 'sprayed') && ev.some(e => e.type === 'stage'));
});

test('架子位子：换下来进库房、用完的只能放最后一面、满了进库房', async () => {
  const b = make();
  const one = await b.seal({ 佛手柑: 1 }, '一', SPEC), two = await b.seal({ 岩蔷薇: 1 }, '二', SPEC);
  const m = await b.move(two.id, one.face, one.slot);
  assert.equal(m.bumped, one.id);
  await assert.rejects(() => b.move(two.id, 5, 0), /用完了的才放/);
  const names = data.mats.map(x => x.名);
  let last;
  for (let i = 0; i < 30; i++) last = await b.seal({ [names[i + 40]]: 1, [names[i + 80]]: 1 }, '瓶' + i, SPEC);
  assert.equal(last.face, -1);
});

// 找一对规则和手写配合都没覆盖的料，只有这种才轮到模型判
async function pickUnjudged() {
  const names = data.mats.map(m => m.名), probe = make();
  for (let i = 0; i < names.length; i++) {
    for (let j = i + 1; j < names.length; j++) {
      const rec = { [names[i]]: 1, [names[j]]: 1 };
      if (!(await probe.smell(rec)).fired.some(f => f.names.includes(names[i]) && f.names.includes(names[j]))) return rec;
    }
  }
  throw new Error('没找到');
}

test('模型写的文字：同一配方只写一次；判出的新配合算进去；坏了退回料自己的句子', async () => {
  let calls = 0, asked = [];
  const writer = async ({ user }) => {
    calls++;
    const m = /要判的几对：(.+)/.exec(user)[1];
    asked = m === '没有' ? [] : m.split('、').map(x => x.split(' + '));
    return JSON.stringify({ 前: '苦橙皮', 中: '湿树皮', 尾: null, pairs: asked.map(([a, b]) => ({ a, b, type: '托举', line: '抬起来了' })) });
  };
  const b = make({ writer });
  const REC2 = await pickUnjudged();
  const a = await b.smell(REC2);
  assert.equal(a.lines[0], '苦橙皮');
  assert.ok(asked.length > 0, '这个配方该有要判的一对');
  assert.ok(a.fired.some(f => f.key.startsWith('pair:')), '判出来的配合要算进这一瓶');
  const [x, y] = Object.keys(REC2);
  await b.smell({ [x]: REC2[x] * 2, [y]: REC2[y] * 2 });
  assert.equal(calls, 1);
  const c = make({ writer: async () => { throw new Error('断了'); } });
  const d = await c.smell({ 佛手柑: 1 });
  assert.equal(d.problem, '断了');
  assert.equal(d.lines[0], data.mats.find(m => m.名 === '佛手柑').闻);
  const e = make();
  assert.equal((await e.smell({ 佛手柑: 1 })).model, false);
});

test('手写的隐藏配方不走模型', async () => {
  let calls = 0;
  const p = data.chords.PRESETS[0], b = make({ writer: async () => { calls++; return '{}'; } });
  const a = await b.smell(p.rec);
  assert.equal(a.name, p.name);
  assert.deepEqual(a.lines, p.hand);
  assert.equal(calls, 0);
});

test('自己写一味、拿掉；用过的不能拿', async () => {
  const b = make();
  await b.addMaterial({ name: '公交车', smell: '塑料座椅', layer: '中', power: 3, form: ['stone', '#fff', '#eee'] });
  assert.ok((await b.materials()).some(m => m.名 === '公交车' && m.by));
  await assert.rejects(() => b.addMaterial({ name: '佛手柑' }), /已经有/);
  const r = await b.seal({ 公交车: 2 }, '车', SPEC);
  await assert.rejects(() => b.removeMaterial('公交车'), /不能拿掉/);
  assert.equal(r.bottle.n[1], '塑料座椅');
});

test('改架子名字；存档导出导入；坏存档不被盖掉', async () => {
  const st = mem(), b = make({ storage: st });
  await b.seal(REC, '一号', SPEC);
  await b.setFaces(['甲', '乙', '丙', '丁', '戊', '']);
  assert.equal((await b.shelf()).faces[5], '用完了的');
  const text = await b.exportSave();
  const c = make();
  assert.equal((await c.importSave(text)).bottles, 1);
  assert.equal((await c.shelf()).faces[0], '甲');
  await assert.rejects(() => c.importSave('{"x":1}'), /存档/);
});

for (const [what, text] of [['坏的', '不是 json'], ['版本更新的', '{"format":99,"bottles":[]}']]) {
  test(`${what}存档动了也不盖掉，导入之后才接着存`, async () => {
    let saved = 0;
    const ev = [], good = await make().exportSave();
    const d = make({ storage: { load: () => text, save() { saved++; } }, onEvent: e => ev.push(e) });
    assert.equal((await d.shelf()).bottles.length, 0);
    await d.setFaces(['甲', '乙', '丙', '丁', '戊', '己']);
    await d.seal(REC, '一号', SPEC);
    assert.equal(saved, 0);
    assert.ok(ev.some(e => e.type === 'error' && /原来的没动/.test(e.message)));
    await d.importSave(good);
    assert.ok(saved > 0);
  });
}

test('喷的时候接入方的 meta 原样存', async () => {
  const b = make(), { id } = await b.seal(REC, '一号', SPEC);
  const r = await b.handle('spray', 'POST', { id, meta: { who: '朋友' } });
  assert.deepEqual(r.body.bottle.log[0].meta, { who: '朋友' });
});

test('handle 路由和错误码', async () => {
  const b = make();
  assert.equal((await b.handle('smell', 'POST', { rec: {} })).status, 400);
  assert.equal((await b.handle('没有', 'GET')).status, 400);
  const m = await b.handle('mats');
  assert.equal(m.status, 200);
  assert.equal(m.body.mats.length, 315);
  assert.ok(!('上限' in m.body.mats[0]));
});
