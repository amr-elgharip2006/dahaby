import assert from 'node:assert/strict';
import { after, before, test } from 'node:test';
import http from 'node:http';

import { attachPriceSocket, buildApp } from '../src/app.js';
import { AgentError } from '../src/agent.js';
import { HistoryStore } from '../src/history.js';
import { RateLimiter } from '../src/rate-limiter.js';
import { fakePrices } from './helpers.js';

let server;
let base;
const prices = fakePrices();
const calls = [];
const agent = {
  async run({ messages, portfolio }) {
    calls.push({ messages, portfolio });
    if (messages[0].content === 'boom') throw new AgentError(503, 'busy');
    return { text: 'ok', actions: [] };
  },
  summary: async () => ({ text: 'summary', actions: [] }),
};

before(async () => {
  const history = new HistoryStore();
  history.addPoints('USD', [{ date: '2026-12-18', buy: 51, sell: 50, ref: 50.5 }]);
  const app = buildApp({
    prices,
    history,
    agent,
    appKey: 'secret',
    perClient: new RateLimiter({ limit: 4, windowMs: 60_000 }),
  });
  server = http.createServer(app);
  attachPriceSocket(server, prices);
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.closeAllConnections();
  server.close();
});

const post = (path, body, key = 'secret') =>
  fetch(base + path, {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-app-key': key },
    body: typeof body === 'string' ? body : JSON.stringify(body),
  });

test('serves prices, assets and history', async () => {
  assert.equal((await (await fetch(`${base}/prices`)).json()).usdEgp, 50);
  const assets = (await (await fetch(`${base}/assets`)).json()).assets;
  assert.ok(assets.some((a) => a.id === 'KWD' && a.kind === 'currency'));
  const h = await (await fetch(`${base}/history?asset=USD`)).json();
  assert.equal(h.points.length, 1);
  assert.equal((await fetch(`${base}/history?asset=BTC`)).status, 400);
  const spark = await (await fetch(`${base}/spark?days=7`)).json();
  assert.deepEqual(spark.assets.USD, [50]);
  assert.deepEqual(spark.assets.EUR, []);
  assert.equal((await fetch(`${base}/nope`)).status, 404);
});

test('assistant routes check the key, the body and the limits', async () => {
  const msgs = [{ role: 'user', content: 'hi' }];
  assert.equal((await post('/ai/agent', { messages: msgs }, 'wrong')).status, 401);
  assert.equal((await post('/ai/agent', '{not json')).status, 400);
  assert.equal((await post('/ai/agent', { messages: msgs, portfolio: 'x' })).status, 400);

  const ok = await post('/ai/agent', {
    messages: msgs,
    portfolio: [{ id: 'a', assetId: 'USD', quantity: 5 }],
  });
  assert.deepEqual(await ok.json(), { text: 'ok', actions: [] });
  assert.equal(calls.at(-1).portfolio[0].quantity, 5);

  assert.equal((await post('/ai/agent', { messages: [{ role: 'user', content: 'boom' }] })).status, 503);
  // The limit is 4 per caller; every call above that reached the limiter counts.
  assert.equal((await post('/ai/summary', {})).status, 200);
  assert.equal((await post('/ai/summary', {})).status, 429);
});

test('the socket pushes the snapshot on connect and on change', async () => {
  const ws = new WebSocket(`${base.replace('http', 'ws')}/ws`);
  const received = [];
  await new Promise((resolve) => {
    ws.onmessage = (e) => {
      received.push(JSON.parse(e.data));
      if (received.length === 1) prices.emit('change', { ...prices.snapshot, usdEgp: 51 });
      if (received.length === 2) resolve();
    };
  });
  ws.close();
  assert.deepEqual(received.map((s) => s.usdEgp), [50, 51]);
});
