# 接入调香台

## 结构

```
data/bundle.js     料、配合、瓶子选项（scripts/build-data.mjs 从 data/*.json* 打包）
src/engine.js      判定：配方 → 配合、前中尾、留香。纯函数
src/core.js        存档、封瓶、喷、架子。浏览器和 Node 都能跑，不碰页面
src/writer.js      把一段话发给模型、拿回文字
src/shim.js        把页面的 fetch('../api/tiaoxiang/…') 接到 core
web/               页面：shelf 展柜、make 制香台、settings 设置
embed.js           TiaoXiang.mount()
```

页面只通过 `api/tiaoxiang/*` 和 core 说话，所以 core 放哪都行。

## 三种接法

### 1. 同源 iframe：`TiaoXiang.mount`

页面在 iframe 里，core 跑在你的页面上，存档和模型交给你。**必须同源**，因为 iframe 要直接拿父页面的 `TiaoXiang.bench`。

```js
const { bench, frame, destroy } = await TiaoXiang.mount('#box', {
  page: 'shelf',          // 'shelf' | 'make' | 'settings'
  theme: 'auto',          // 'auto' | 'light' | 'night'
  storage,                // 见下
  writer,                 // 见下；不传就不用模型
  writerConfig,           // 或者不写函数，传 { provider, baseUrl, apiKey, model }
  seed: 'none',           // 'demo' 第一次摆 9 瓶示范
  onEvent: e => {},       // 事件，见下
  api: undefined,         // 传了就走第 2 种
});
```

`bench` 可以直接调，比如替用户喷一下、读架子。页面不会自己刷新，改完要 `frame.contentWindow.location.reload()`。

### 2. 自己的后端：`?api=`

```
/web/shelf.html?api=/api/tiaoxiang/
```

页面把请求原样发到这个地址，路径和 body 见下面的路由表。服务端用 core 接：

```js
const { createBench } = require('./src/core.js');
const { createWriter } = require('./src/writer.js');
const bench = createBench({ data: require('./data/bundle.js'), storage, writer });
const r = await bench.handle(path, method, body);   // { status, body }
```

一个 `bench` 就是一份存档。**多用户就按用户开多个 bench**，鉴权放在 `handle` 前面。

例外是缩略图：`POST thumb/:id` 的 body 是 PNG，不是 JSON；`GET thumb/:id` 要把它吐回来。不接也能跑，库房会现画。完整例子：[`examples/node-server.mjs`](../examples/node-server.mjs)。

跨域要自己配 CORS。

### 3. 不要界面

```js
const bench = createBench({ data, storage, writer });
await bench.ready;
const a = await bench.smell({ 苦橙叶: 3, 血橙: 2 });
const { id } = await bench.seal(a.rec, '名字', spec);
await bench.spray(id, { note: '出门前' });
```

## storage

```js
{
  load: () => string | null | Promise<string | null>,
  save: text => void | Promise<void>,
}
```

存档是一段 JSON 文本。`storage: null` 只放内存。不传就用 `localStorage['tiaoxiang-save']`。

- 存档坏了，或者比代码的版本新：这回从空的开始，发 `error` 事件，**之后的改动都不写进存档**，免得把原来的盖掉。导入或者清空才解开。
- `load` 抛错算没有存档，会正常往下存。网络抖一下就可能覆盖用户的存档，所以读失败的时候，你的 `save` 也别真写，或者干脆别让页面打开。

## writer

```js
writer: async ({ system, user, signal }) => string
```

要回一段 JSON：

```json
{"前":"…","中":"…","尾":null,"pairs":[{"a":"料","b":"料","type":"…","line":"…"}]}
```

`system` 和 `user` 已经写好了，直接发给模型就行。回不来就抛错：会退回料自己的句子，页面显示「模型没写成」，发一个 `error` 事件。45 秒没回算超时，可以用 `writerTimeout` 改（毫秒）。

同一配方只调用一次，结果存在存档里。隐藏配方和示范瓶不调用。

现成的：

```js
TiaoXiang.createWriter({ provider: 'anthropic', apiKey, model: 'claude-haiku-5-5' });
TiaoXiang.createWriter({ provider: 'custom', baseUrl: 'https://…/v1', apiKey, model: '…' });
```

`provider`：`anthropic` `openai` `deepseek` `siliconflow` `openrouter` `ollama` `custom`。没填全返回 `null`。

**公开部署别把 Key 放进浏览器**，用第 1 种的 `writer` 或第 2 种，把模型放在你的后端。

## 事件

`onEvent({ type, ... })`：

| type | 其它字段 | 什么时候 |
|---|---|---|
| `sealed` | `bottle` | 封好一瓶 |
| `sprayed` | `bottle`, `log` | 喷了一下 |
| `noted` | `bottle`, `log` | 给某一下写了一句 |
| `reviewed` | `bottle` | 写了香评 |
| `unlocked` | `keys` | 第一次碰上某些配合 |
| `stage` | `bottle`, `stage`, `smell` | 身上的味道走到下一段；`stage` 是 `null` 表示散了 |
| `material` | `material` | 写了一味新料 |
| `error` | `message` | 存档、模型出错 |

摆示范瓶不发事件。`stage` 在调用 core 的时候才算，页面每分钟问一次 `state`。

iframe 里的页面还会发 `ready`、`close`（点了返回）、`thumb`，mount 的 `onEvent` 收得到。接 `close` 来关掉你的弹窗。

## 路由

都在 `api/tiaoxiang/` 下面，JSON。出错是 `400 { ok: false, error: '给人看的话' }`。

| 路径 | body | 返回 |
|---|---|---|
| `GET mats` | | `{ mats, tint, book }`；料不带上限 |
| `GET options` | | 瓶身、瓶盖、标签、配饰选项 |
| `GET state` | | `{ me, notes }`：身上这瓶、攒着的提醒 |
| `GET shelf` | | `{ bottles, wear, faces }` |
| `GET bottle/:id` | | 一瓶 |
| `POST smell` | `{ rec }` | 闻：`lines`、`verdict`、`lasts`、`stages`、`fired`、`dup`、`tint`、`model`、`problem` |
| `POST seal` | `{ rec, name, spec }` | 封好的瓶 |
| `POST spray` | `{ id, note?, meta? }` | 喷一下 |
| `POST note` | `{ id, log, text }` | 给某一下写一句 |
| `POST review` | `{ id, text }` | 香评 |
| `POST move` | `{ id, face, slot }` | 挪位置；`face: -1` 进库房 |
| `POST faces` | `{ names }` | 六面的名字 |
| `POST mat` | `{ name, smell, layer, power, form }` | 写一味 |
| `DELETE mat` | `{ name }` | 拿掉；用过的不能拿 |
| `GET export` | | `{ text }` |
| `POST import` | `{ text }` | 盖掉当前存档 |
| `POST reset` | `{ demo? }` | 清空 |
| `POST clear-demos` | | 清掉示范瓶 |

`rec` 是 `{ 料名: 滴数 }`。`spec` 是 `{ shape, capKind, cap, accent, labK, paper, deco }`，取值看 `options`。

`spray` 的 `meta` 原样存在那一格里。想记「喷在谁身上、在哪、当时的上下文」，都放这里，调香台不管。

## 换料、加料

改 `data/mats.jsonl`、`data/chords.json`，然后：

```bash
npm run build:data
```

判定的回归测试在 `test/golden.json`，改了料或规则它会报不一致；确认是你要的改动，就重新生成这份答案。

## 改样子

页面是普通 HTML，直接改。Three.js 用的 r128，在 `vendor/`。字体切片在 `fonts/`，换的时候注意 OFL：思源宋体改动后不能再叫 Source。
