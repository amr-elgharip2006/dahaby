import assert from 'node:assert/strict';
import http from 'node:http';
import { after, before, test } from 'node:test';

import { AccountStore } from '../src/accounts.js';
import { buildApp } from '../src/app.js';
import { HistoryStore } from '../src/history.js';
import { PushCenter } from '../src/push.js';
import { fakePrices } from './helpers.js';

/** Records what would be sent; tokens starting with "dead" are gone for good. */
function fakeSender() {
  const sent = [];
  return {
    sent,
    configured: ['fcm'],
    async sendMany(devices, message) {
      sent.push({ devices, message });
      return devices.map((d) => ({
        ok: !d.token.startsWith('dead'),
        provider: d.provider,
        token: d.token,
        invalidToken: d.token.startsWith('dead'),
      }));
    },
  };
}

let server;
let base;
let accounts;
let push;
let sender;

before(async () => {
  accounts = new AccountStore({ adminEmails: ['admin@dahaby.app'] });
  sender = fakeSender();
  push = new PushCenter({ db: accounts.db, sender });
  const app = buildApp({
    prices: fakePrices(),
    history: new HistoryStore(),
    accounts,
    push,
  });
  server = http.createServer(app);
  await new Promise((r) => server.listen(0, r));
  base = `http://127.0.0.1:${server.address().port}`;
});
after(() => {
  server.closeAllConnections();
  server.close();
});

const call = async (method, path, { token, body, device } = {}) => {
  const res = await fetch(base + path, {
    method,
    headers: {
      'content-type': 'application/json',
      ...(token ? { authorization: `Bearer ${token}` } : {}),
      ...(device ? { 'x-device': device } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
  });
  const text = await res.text();
  return { status: res.status, body: text ? JSON.parse(text) : null };
};

const signUp = async (email) =>
  (await call('POST', '/auth/register', { body: { email, password: 'password123', name: 'Test' } }))
    .body;

test('a device and alerts need a signed-in user', async () => {
  assert.equal((await call('PUT', '/me/devices', { body: { provider: 'fcm', token: 'x'.repeat(20) } })).status, 401);
  assert.equal((await call('GET', '/alerts')).status, 401);
});

test('alerts fire once when the price crosses them, in the device language', async () => {
  const { token, user } = await signUp('sara@dahaby.app');
  const reg = await call('PUT', '/me/devices', {
    token,
    body: { provider: 'fcm', token: 'phone-token-1', lang: 'en' },
  });
  assert.equal(reg.status, 200);
  assert.equal(reg.body.push, true);

  assert.equal((await call('POST', '/alerts', { token, body: { asset: 'nope', op: 'above', price: 1 } })).status, 400);
  assert.equal((await call('POST', '/alerts', { token, body: { asset: 'gold21', op: 'up', price: 1 } })).status, 400);
  assert.equal((await call('POST', '/alerts', { token, body: { asset: 'gold21', op: 'above', price: -5 } })).status, 400);

  const up = await call('POST', '/alerts', { token, body: { asset: 'gold21', op: 'above', price: 5200 } });
  assert.equal(up.status, 201);
  await call('POST', '/alerts', { token, body: { asset: 'USD', op: 'below', price: 49 } });
  assert.equal((await call('GET', '/alerts', { token })).body.alerts.length, 2);

  sender.sent.length = 0;
  // gold21 buy is 5100: nothing yet.
  assert.equal(await push.checkPrices(fakePrices().snapshot), 0);
  assert.equal(sender.sent.length, 0);

  const higher = fakePrices({ gold21: { buy: 5250, sell: 5150, ref: 4400 } }).snapshot;
  assert.equal(await push.checkPrices(higher), 1);
  assert.equal(sender.sent.length, 1);
  assert.deepEqual(sender.sent[0].devices, [{ provider: 'fcm', token: 'phone-token-1' }]);
  assert.match(sender.sent[0].message.title, /Gold 21K went above 5,200 EGP/);
  assert.equal(sender.sent[0].message.data.asset, 'gold21');

  // Already fired: not again.
  assert.equal(await push.checkPrices(higher), 0);
  const alerts = (await call('GET', '/alerts', { token })).body.alerts;
  assert.ok(alerts.find((a) => a.asset === 'gold21').firedAt);
  assert.equal(alerts.find((a) => a.asset === 'USD').firedAt, null);

  // Deleting an alert, and someone else's alert is not found.
  const other = await signUp('omar@dahaby.app');
  const usd = alerts.find((a) => a.asset === 'USD');
  assert.equal((await call('DELETE', `/alerts/${usd.id}`, { token: other.token })).status, 404);
  assert.equal((await call('DELETE', `/alerts/${usd.id}`, { token })).status, 204);

  // Signing out on the phone forgets it.
  assert.equal((await call('DELETE', '/me/devices', { token, body: { token: 'phone-token-1' } })).status, 204);
  assert.equal(push.devicesOf(user.id).length, 0);
});

test('admins broadcast to every device, and dead tokens are deleted', async () => {
  const admin = await signUp('admin@dahaby.app');
  const nour = await signUp('nour@dahaby.app');
  await call('PUT', '/me/devices', { token: nour.token, body: { provider: 'fcm', token: 'phone-token-2' } });
  await call('PUT', '/me/devices', { token: nour.token, body: { provider: 'hms', token: 'dead-token-3' } });

  assert.equal((await call('POST', '/api/admin/push', { token: nour.token, body: { title: 'a', body: 'b' } })).status, 403);
  assert.equal((await call('POST', '/api/admin/push', { token: admin.token, body: { title: '' } })).status, 400);

  sender.sent.length = 0;
  const r = await call('POST', '/api/admin/push', {
    token: admin.token,
    body: { title: 'أسعار جديدة', body: 'الدهب اتحرك النهارده' },
  });
  assert.equal(r.status, 200);
  assert.deepEqual(r.body, { devices: 2, sent: 1, failed: 1 });
  assert.equal(push.devicesOf(nour.user.id).length, 1);

  // One user, and the log of what the admin sent.
  const one = await call('POST', `/api/admin/users/${nour.user.id}/push`, {
    token: admin.token,
    body: { title: 'أهلا', body: 'رسالة ليكي' },
  });
  assert.deepEqual(one.body, { devices: 1, sent: 1, failed: 0 });
  assert.equal((await call('POST', '/api/admin/users/nobody/push', { token: admin.token, body: { title: 'a', body: 'b' } })).status, 404);
  const log = (await call('GET', '/api/admin/push/log', { token: admin.token })).body.log;
  assert.equal(log.length, 2);
  assert.equal(log[0].to, 'nour@dahaby.app');
  assert.equal(log[1].to, 'all');
  assert.equal((await call('GET', '/api/admin/push/log', { token: nour.token })).status, 403);

  // The admin's view of one user: no push tokens in it.
  const details = await call('GET', `/api/admin/users/${nour.user.id}`, { token: admin.token });
  assert.equal(details.status, 200);
  assert.equal(details.body.user.email, 'nour@dahaby.app');
  assert.deepEqual(details.body.devices.map((d) => d.provider), ['fcm']);
  assert.ok(!JSON.stringify(details.body).includes('phone-token-2'));
  assert.equal(details.body.portfolio.totalValueEgp, 0);
  assert.equal((await call('GET', '/api/admin/users/nobody', { token: admin.token })).status, 404);
  assert.equal((await call('GET', `/api/admin/users/${nour.user.id}`, { token: nour.token })).status, 403);

  const overview = await call('GET', '/api/admin/overview', { token: admin.token });
  assert.equal(overview.body.services.push.enabled, true);
  assert.equal(overview.body.services.push.devices, 1);
});

test('a token moves to whoever signs in on that phone, and deleting a user drops it', async () => {
  const a = await signUp('a@dahaby.app');
  const b = await signUp('b@dahaby.app');
  await call('PUT', '/me/devices', { token: a.token, body: { provider: 'fcm', token: 'shared-phone' } });
  await call('PUT', '/me/devices', { token: b.token, body: { provider: 'fcm', token: 'shared-phone' } });
  assert.equal(push.devicesOf(a.user.id).length, 0);
  assert.equal(push.devicesOf(b.user.id).length, 1);
  accounts.deleteUser(b.user.id);
  assert.equal(push.devicesOf(b.user.id).length, 0);
});

test('the admin sees which phones an account is signed in on', async () => {
  const admin = (await call('POST', '/auth/login', { body: { email: 'admin@dahaby.app', password: 'password123' } })).body;
  const u = (
    await call('POST', '/auth/register', {
      body: { email: 'phone@dahaby.app', password: 'password123', name: 'Phone' },
      device: 'Xiaomi Redmi Note 9 Pro · Android 12',
    })
  ).body;
  const web = (
    await call('POST', '/auth/login', {
      body: { email: 'phone@dahaby.app', password: 'password123' },
      device: 'Chrome <b>on</b> macOS\n',
    })
  ).body;
  // A later request from the phone can update the name; old app builds send none.
  await call('GET', '/me', { token: u.token, device: 'Xiaomi Redmi Note 9 Pro · Android 13' });
  await call('GET', '/me', { token: web.token });
  await call('PUT', '/me/devices', {
    token: u.token,
    body: { provider: 'fcm', token: 'redmi-token-123' },
    device: 'Xiaomi Redmi Note 9 Pro · Android 13',
  });

  const details = (await call('GET', `/api/admin/users/${u.user.id}`, { token: admin.token })).body;
  assert.deepEqual(
    details.user.signIns.map((s) => s.device).sort(),
    ['Chrome b on /b macOS', 'Xiaomi Redmi Note 9 Pro · Android 13'],
  );
  assert.equal(details.user.sessions, 2);
  assert.equal(details.devices[0].model, 'Xiaomi Redmi Note 9 Pro · Android 13');
  const list = (await call('GET', '/api/admin/users?q=phone@', { token: admin.token })).body.users;
  assert.ok(list[0].device);
});

test('without credentials devices are still saved, and broadcast says push is off', async () => {
  const store = new AccountStore();
  const off = new PushCenter({ db: store.db });
  const { user } = await store.register({ email: 'x@dahaby.app', password: 'password123', name: 'X' });
  off.saveDevice(user.id, { provider: 'apns', token: 'apns-token-1', env: 'sandbox' });
  assert.deepEqual(off.devicesOf(user.id), [{ provider: 'apns', token: 'apns-token-1', env: 'sandbox', lang: 'ar' }]);
  await assert.rejects(off.broadcast({ title: 't', body: 'b' }), /not configured/);
  assert.equal(off.stats().enabled, false);
});
