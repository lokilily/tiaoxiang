// 接入你自己的后端：存档存在服务器上，模型 Key 也留在服务器上，不进浏览器。
//   ANTHROPIC_API_KEY=… node examples/node-server.mjs
//   然后打开 http://localhost:8787/web/shelf.html?api=/api/tiaoxiang/
// 这只是个示例：只有一份存档、没有登录。真上线要按用户分存档，并在路由前面做鉴权。
import http from 'node:http';
import { readFile, writeFile, rename } from 'node:fs/promises';
import { existsSync, readFileSync } from 'node:fs';
import { extname, join, normalize, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { createBench } = require('../src/core.js');
const { createWriter } = require('../src/writer.js');
const data = require('../data/bundle.js');

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');
const SAVE = process.env.SAVE_FILE || join(ROOT, 'save.json');
const PORT = +(process.env.PORT || 8787);

// 一次只写一份：连着存几回时（比如第一次摆示范瓶）不会互相抢同一个临时文件
let saving = Promise.resolve();
const storage = {
  load: () => (existsSync(SAVE) ? readFileSync(SAVE, 'utf8') : null),
  save(text) {
    saving = saving.catch(() => {}).then(async () => { await writeFile(SAVE + '.tmp', text); await rename(SAVE + '.tmp', SAVE); });
    return saving;
  },
};

// 想换别家就改这里，或者换成你自己的函数：async ({ system, user, signal }) => string
const writer = process.env.ANTHROPIC_API_KEY
  ? createWriter({ provider: 'anthropic', apiKey: process.env.ANTHROPIC_API_KEY })
  : null;

const bench = createBench({
  data, storage, writer, seed: 'demo',
  onEvent: e => console.log('[事件]', e.type),
});
await bench.ready;

const TYPES = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.json': 'application/json', '.woff2': 'font/woff2', '.svg': 'image/svg+xml', '.png': 'image/png' };
const thumbs = new Map();
const LIMIT = 4 * 1024 * 1024; // 导入存档和缩略图会大一点

http.createServer(async (req, res) => {
  const url = new URL(req.url, 'http://x');
  const send = (status, body, type = 'application/json') => {
    res.writeHead(status, { 'content-type': type });
    res.end(typeof body === 'string' || Buffer.isBuffer(body) ? body : JSON.stringify(body));
  };
  try {
    if (url.pathname.startsWith('/api/tiaoxiang/thumb/')) { // 库房的缩略图，页面传 PNG 上来；丢了会重画，放内存就行
      const id = url.pathname.split('/').pop();
      if (req.method === 'GET') return thumbs.has(id) ? send(200, thumbs.get(id), 'image/png') : send(404, { error: '没有' });
      const chunks = []; for await (const c of req) chunks.push(c);
      thumbs.set(id, Buffer.concat(chunks).subarray(0, LIMIT));
      return send(200, { ok: 1 });
    }
    if (url.pathname.startsWith('/api/tiaoxiang/')) {
      const chunks = []; let size = 0;
      for await (const c of req) { size += c.length; if (size > LIMIT) return send(413, { error: '太大了' }); chunks.push(c); }
      let body = {};
      if (chunks.length) { try { body = JSON.parse(Buffer.concat(chunks).toString()); } catch (e) { return send(400, { error: '不是 JSON' }); } }
      const r = await bench.handle(url.pathname.slice('/api/tiaoxiang/'.length), req.method, body);
      return send(r.status, r.body);
    }
    const rel = normalize(decodeURIComponent(url.pathname)).replace(/^(\.\.[/\\])+/, '');
    const file = join(ROOT, rel === '/' ? 'index.html' : rel);
    if (!file.startsWith(ROOT + '/') || /\/(save\.json|\.git)/.test(file)) return send(403, { error: '不给看' });
    send(200, await readFile(file), TYPES[extname(file)] || 'application/octet-stream');
  } catch (e) {
    if (e.code === 'ENOENT' || e.code === 'EISDIR') return send(404, { error: '没有' });
    console.error(e); send(500, { error: '出错了' });
  }
}).listen(PORT, () => console.log(`调香台 http://localhost:${PORT}/web/shelf.html?api=/api/tiaoxiang/`));
