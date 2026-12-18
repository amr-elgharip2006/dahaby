import assert from 'node:assert/strict';
import http from 'node:http';
import { after, before, test } from 'node:test';

import { AccountStore } from '../src/accounts.js';
import { buildApp } from '../src/app.js';
import { HistoryStore } from '../src/history.js';
import { fakePrices } from './helpers.js';

let server;
let base;
const seen = [];
const agent = {
  model: 'claude-test',
  async run({ portfolio }) {
    seen.push(portfolio);
    return { text: 'ok', actions: [] };
  },
};

before(async () => {
  const app = buildApp({
    prices: fakePrices(),
    history: new HistoryStore(),
    accounts: new AccountStore({ adminEmails: ['admin@dahaby.app'] }),
    agent,
    status: { anthropicKey: true },
  });
  server = http.createServer(app);
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.closeAllConnections();
  server.close();
});

const call = async (method, path, { token, body } = {}) => {
  const res = await fetch(base + path, {
    method,
    headers: {
      'content-type': 'application/json',
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  return { status: res.status, json: text ? JSON.parse(text) : null };
};

const signUp = async (email, name = 'User') =>
  (await call('POST', '/auth/register', { body: { email, password: 'gold-2026', name } })).json;

test('sign up, keep a portfolio on the server, sign out', async () => {
  const r = await call('POST', '/auth/register', {
    body: { email: 'amr@example.com', password: 'gold-2026', name: 'عمرو', gender: 'm' },
  });
  assert.equal(r.status, 201);
  const { token, user } = r.json;
  assert.equal(user.name, 'عمرو');
  assert.equal(user.gender, 'm');
  assert.equal((await call('POST', '/auth/register', {
    body: { email: 'x@example.com', password: 'gold-2026', name: 'x', gender: 'other' },
  })).json.code, 'bad_gender');

  assert.equal((await call('POST', '/auth/register', {
    body: { email: 'amr@example.com', password: 'gold-2026', name: 'x' },
  })).json.code, 'email_taken');
  assert.equal((await call('POST', '/auth/login', {
    body: { email: 'amr@example.com', password: 'nope-nope' },
  })).json.code, 'bad_credentials');

  assert.equal((await call('GET', '/me', { token })).json.user.email, 'amr@example.com');
  assert.equal((await call('GET', '/me')).status, 401);

  const holdings = [{ id: 'g', assetId: 'gold21', quantity: 10, buyPriceEgp: 4500 }];
  assert.equal((await call('PUT', '/portfolio', { token, body: { holdings } })).status, 200);
  assert.equal((await call('PUT', '/portfolio', { token, body: { holdings: 'x' } })).status, 400);
  const saved = (await call('GET', '/portfolio', { token })).json;
  assert.equal(saved.holdings[0].quantity, 10);

  // The assistant needs a sign-in and reads the saved portfolio.
  assert.equal((await call('POST', '/ai/agent', {
    body: { messages: [{ role: 'user', content: 'hi' }] },
  })).status, 401);
  const ask = await call('POST', '/ai/agent', {
    token,
    body: { messages: [{ role: 'user', content: 'hi' }] },
  });
  assert.equal(ask.status, 200);
  assert.equal(seen.at(-1)[0].assetId, 'gold21');

  // A cartoon avatar and a photo.
  assert.equal((await call('PATCH', '/me', { token, body: { avatar: 'c3' } })).json.user.avatar, 'c3');
  assert.equal((await call('PATCH', '/me', { token, body: { avatar: 'c99' } })).json.code, 'bad_avatar');
  assert.equal((await call('PATCH', '/me', { token, body: { avatar: 'c17' } })).json.user.avatar, 'c17');
  // Gender: man or woman, so new faces fit; anything else is refused.
  assert.equal((await call('PATCH', '/me', { token, body: { gender: 'f' } })).json.user.gender, 'f');
  assert.equal((await call('PATCH', '/me', { token, body: { gender: 'x' } })).json.code, 'bad_gender');
  assert.equal((await call('PATCH', '/me', { token, body: { gender: null } })).json.user.gender, null);
  const png = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 1, 2, 3]).toString('base64');
  const withPhoto = await call('PUT', '/me/photo', { token, body: { data: png } });
  assert.equal(withPhoto.json.user.photo, png);
  assert.equal((await call('PUT', '/me/photo', { token, body: { data: 'aGVsbG8=' } })).json.code, 'bad_photo');
  const big = Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.alloc(320 * 1024)]).toString('base64');
  assert.equal((await call('PUT', '/me/photo', { token, body: { data: big } })).json.code, 'bad_photo');
  assert.equal((await call('GET', '/me', { token })).json.user.photo, png);
  assert.equal((await call('DELETE', '/me/photo', { token })).json.user.photo, null);

  // Rename, and change the password: other sessions are signed out.
  const renamed = await call('PATCH', '/me', { token, body: { name: '  عمرو أحمد ' } });
  assert.equal(renamed.json.user.name, 'عمرو أحمد');
  assert.equal((await call('PATCH', '/me', { token, body: { name: ' ' } })).json.code, 'bad_name');
  const other = (await call('POST', '/auth/login', {
    body: { email: 'amr@example.com', password: 'gold-2026' },
  })).json.token;
  assert.equal((await call('POST', '/me/password', {
    token,
    body: { current: 'nope-nope', next: 'silver-2026' },
  })).json.code, 'wrong_password');
  assert.equal((await call('POST', '/me/password', {
    token,
    body: { current: 'gold-2026', next: 'silver-2026' },
  })).status, 204);
  assert.equal((await call('GET', '/me', { token: other })).status, 401);
  assert.equal((await call('GET', '/me', { token })).status, 200);
  assert.equal((await call('POST', '/auth/login', {
    body: { email: 'amr@example.com', password: 'silver-2026' },
  })).status, 200);

  assert.equal((await call('POST', '/auth/logout', { token })).status, 204);
  assert.equal((await call('GET', '/portfolio', { token })).status, 401);
});

test('only admins see the dashboard API, and can block users', async () => {
  const admin = await signUp('admin@dahaby.app', 'Admin');
  const user = await signUp('user@example.com');
  assert.equal(admin.user.isAdmin, true);

  assert.equal((await call('GET', '/api/admin/overview', { token: user.token })).status, 403);
  const overview = (await call('GET', '/api/admin/overview', { token: admin.token })).json;
  assert.equal(overview.services.assistant, 'ok');
  assert.equal(overview.services.anthropicKey, true);
  assert.ok(!JSON.stringify(overview).includes('sk-'));
  assert.ok(overview.stats.users >= 2);

  const list = (await call('GET', '/api/admin/users?q=user@', { token: admin.token })).json.users;
  assert.equal(list.length, 1);
  const id = list[0].id;
  assert.equal((await call('POST', `/api/admin/users/${id}/disable`, { token: admin.token, body: {} })).status, 200);
  assert.equal((await call('GET', '/me', { token: user.token })).status, 401);
  assert.equal((await call('POST', `/api/admin/users/${admin.user.id}/disable`, {
    token: admin.token,
    body: {},
  })).status, 400);
  assert.equal((await call('DELETE', `/api/admin/users/${id}`, { token: admin.token })).status, 204);

  const page = await fetch(`${base}/admin/`);
  assert.equal(page.status, 200);
  assert.match(await page.text(), /دهبي/);
});
