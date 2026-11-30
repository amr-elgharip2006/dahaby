import assert from 'node:assert/strict';
import { test } from 'node:test';

import { AccountStore, AuthError } from '../src/accounts.js';

const rejects = (promise, code) =>
  assert.rejects(promise, (e) => e instanceof AuthError && e.code === code);

test('registers, signs in and out, and keeps the password hashed', async () => {
  const store = new AccountStore({ adminEmails: ['Boss@Example.com'] });
  const { user, token } = await store.register({
    email: ' Amr@Example.com ',
    password: 'gold-2026',
    name: 'عمرو',
  });
  assert.equal(user.email, 'amr@example.com');
  assert.equal(user.isAdmin, false);
  assert.equal(store.userForToken(token).id, user.id);

  const stored = store.db.prepare('SELECT password FROM users').get().password;
  assert.match(stored, /^scrypt\$/);
  assert.ok(!stored.includes('gold-2026'));
  const hashes = store.db.prepare('SELECT token_hash FROM sessions').all();
  assert.ok(hashes.every((h) => h.token_hash !== token));

  await rejects(store.register({ email: 'amr@example.com', password: 'another-1', name: 'x' }), 'email_taken');
  await rejects(store.register({ email: 'nope', password: 'gold-2026', name: 'x' }), 'bad_email');
  await rejects(store.register({ email: 'a@b.co', password: 'short', name: 'x' }), 'weak_password');
  await rejects(store.login({ email: 'amr@example.com', password: 'wrong-pass' }), 'bad_credentials');
  await rejects(store.login({ email: 'ghost@example.com', password: 'gold-2026' }), 'bad_credentials');

  const second = await store.login({ email: 'AMR@example.com', password: 'gold-2026' });
  store.logout(token);
  assert.equal(store.userForToken(token), null);
  assert.equal(store.userForToken(second.token).id, user.id);

  const boss = await store.register({ email: 'boss@example.com', password: 'gold-2026', name: 'B' });
  assert.equal(boss.user.isAdmin, true);
});

test('sessions expire, and a blocked account is signed out', async () => {
  let now = new Date('2026-12-18T10:00:00Z');
  const store = new AccountStore({ now: () => now });
  const { user, token } = await store.register({ email: 'a@b.co', password: 'gold-2026', name: 'A' });
  now = new Date('2027-03-20T10:00:00Z'); // more than 90 days later
  assert.equal(store.userForToken(token), null);

  now = new Date('2027-03-20T11:00:00Z');
  const fresh = (await store.login({ email: 'a@b.co', password: 'gold-2026' })).token;
  assert.ok(store.setDisabled(user.id, true));
  assert.equal(store.userForToken(fresh), null);
  await rejects(store.login({ email: 'a@b.co', password: 'gold-2026' }), 'disabled');
  store.setDisabled(user.id, false);
  assert.ok((await store.login({ email: 'a@b.co', password: 'gold-2026' })).token);
});

test('saves one portfolio per user and counts for the dashboard', async () => {
  const store = new AccountStore({ now: () => new Date('2026-12-18T10:00:00Z') });
  const a = (await store.register({ email: 'a@b.co', password: 'gold-2026', name: 'A' })).user;
  const b = (await store.register({ email: 'b@b.co', password: 'gold-2026', name: 'B' })).user;
  store.savePortfolio(a.id, [{ id: 'h', assetId: 'USD', quantity: 5 }]);
  assert.deepEqual(store.getPortfolio(a.id).holdings, [{ id: 'h', assetId: 'USD', quantity: 5 }]);
  assert.deepEqual(store.getPortfolio(b.id), { holdings: [], updatedAt: null });

  store.countAssistant(a.id);
  store.countAssistant(a.id);
  const stats = store.stats();
  assert.equal(stats.users, 2);
  assert.equal(stats.withPortfolio, 1);
  assert.equal(stats.assistantToday, 2);
  assert.deepEqual(stats.signups, [{ day: '2026-12-18', count: 2 }]);

  const rows = store.listUsers({ q: 'a@' });
  assert.equal(rows.length, 1);
  assert.equal(rows[0].holdings, 1);
  assert.equal(rows[0].questions, 2);

  store.deleteUser(a.id);
  assert.equal(store.stats().users, 1);
  assert.equal(store.stats().withPortfolio, 0);
});
