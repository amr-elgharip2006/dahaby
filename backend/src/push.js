import { randomUUID } from 'node:crypto';

import { cleanDeviceName } from './accounts.js';
import { ASSET_BY_ID } from './assets.js';

const PROVIDERS = new Set(['fcm', 'hms', 'apns']);
const MAX_ALERTS = 20;

export class PushError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

/**
 * Push notifications through Wasla: the devices each user signed in on, price
 * alerts, and messages from the admin.
 *
 * [sender] is a Wasla instance (anything with sendMany(devices, message)), or
 * null when no push credentials are set. Devices and alerts are still saved
 * then, so nothing is lost once the credentials are added.
 */
export class PushCenter {
  constructor({ db, sender = null, now = () => new Date(), log = () => {} }) {
    this.db = db;
    this.sender = sender;
    this.now = now;
    this.log = log;
    db.exec(`
      CREATE TABLE IF NOT EXISTS devices (
        token TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        provider TEXT NOT NULL,
        env TEXT,
        lang TEXT NOT NULL DEFAULT 'ar',
        updated_at TEXT NOT NULL
      );
      CREATE INDEX IF NOT EXISTS devices_user ON devices(user_id);
      CREATE TABLE IF NOT EXISTS alerts (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        asset_id TEXT NOT NULL,
        op TEXT NOT NULL CHECK (op IN ('above', 'below')),
        price REAL NOT NULL CHECK (price > 0),
        created_at TEXT NOT NULL,
        fired_at TEXT
      );
      CREATE INDEX IF NOT EXISTS alerts_user ON alerts(user_id);
      CREATE TABLE IF NOT EXISTS push_log (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        at TEXT NOT NULL,
        target TEXT NOT NULL,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        devices INTEGER NOT NULL,
        sent INTEGER NOT NULL
      );
    `);
    const deviceColumns = new Set(this.db.prepare('PRAGMA table_info(devices)').all().map((c) => c.name));
    if (!deviceColumns.has('model')) this.db.exec('ALTER TABLE devices ADD COLUMN model TEXT');
  }

  get enabled() {
    return this.sender != null;
  }

  // ---- Devices ----

  /** Saves what Wasla.init() returned in the app: { provider, token, env? }. */
  saveDevice(userId, { provider, token, env } = {}, lang = 'ar', model = null) {
    if (!PROVIDERS.has(provider)) throw new PushError(400, 'provider is fcm, hms or apns');
    if (typeof token !== 'string' || token.length < 8 || token.length > 4096) {
      throw new PushError(400, 'token is not valid');
    }
    const cleanEnv = env === 'sandbox' || env === 'production' ? env : null;
    // A token belongs to one phone: if someone else signs in on it, it moves to them.
    this.db
      .prepare(
        `INSERT INTO devices (token, user_id, provider, env, lang, model, updated_at)
         VALUES (?, ?, ?, ?, ?, ?, ?)
         ON CONFLICT(token) DO UPDATE SET user_id = excluded.user_id,
           provider = excluded.provider, env = excluded.env, lang = excluded.lang,
           model = COALESCE(excluded.model, devices.model), updated_at = excluded.updated_at`,
      )
      .run(
        token,
        userId,
        provider,
        cleanEnv,
        lang === 'en' ? 'en' : 'ar',
        cleanDeviceName(model),
        this.now().toISOString(),
      );
  }

  /** Forgets a device, e.g. when the user signs out on it. */
  removeDevice(userId, token) {
    this.db.prepare('DELETE FROM devices WHERE user_id = ? AND token = ?').run(userId, String(token));
  }

  devicesOf(userId) {
    return this.db
      .prepare('SELECT provider, token, env, lang FROM devices WHERE user_id = ?')
      .all(userId)
      .map((r) => ({ ...r }));
  }

  /** The user's phones for the admin: no tokens, just what and when. */
  devicesFor(userId) {
    return this.db
      .prepare(
        'SELECT provider, env, lang, model, updated_at FROM devices WHERE user_id = ? ORDER BY updated_at DESC',
      )
      .all(userId)
      .map((r) => ({
        provider: r.provider,
        env: r.env ?? null,
        lang: r.lang,
        model: r.model ?? null,
        updatedAt: r.updated_at,
      }));
  }

  // ---- Price alerts ----

  listAlerts(userId) {
    return this.db
      .prepare(
        `SELECT id, asset_id, op, price, created_at, fired_at FROM alerts
         WHERE user_id = ? ORDER BY created_at DESC`,
      )
      .all(userId)
      .map(toAlert);
  }

  addAlert(userId, { asset, op, price } = {}) {
    if (!ASSET_BY_ID.has(asset)) throw new PushError(400, 'unknown asset, see /assets');
    if (op !== 'above' && op !== 'below') throw new PushError(400, 'op is above or below');
    const value = Number(price);
    if (!Number.isFinite(value) || value <= 0 || value > 1e9) {
      throw new PushError(400, 'price must be a positive number');
    }
    const count = this.db
      .prepare('SELECT COUNT(*) AS n FROM alerts WHERE user_id = ? AND fired_at IS NULL')
      .get(userId).n;
    if (count >= MAX_ALERTS) throw new PushError(400, `at most ${MAX_ALERTS} active alerts`);
    const alert = {
      id: randomUUID(),
      asset_id: asset,
      op,
      price: value,
      created_at: this.now().toISOString(),
      fired_at: null,
    };
    this.db
      .prepare(
        'INSERT INTO alerts (id, user_id, asset_id, op, price, created_at) VALUES (?, ?, ?, ?, ?, ?)',
      )
      .run(alert.id, userId, asset, op, value, alert.created_at);
    return toAlert(alert);
  }

  deleteAlert(userId, id) {
    return this.db.prepare('DELETE FROM alerts WHERE user_id = ? AND id = ?').run(userId, id).changes > 0;
  }

  /**
   * Fires every waiting alert the new prices crossed. Each alert fires once;
   * it is marked before sending, so a slow send never fires it twice.
   */
  async checkPrices(snapshot) {
    const assets = snapshot?.assets ?? {};
    const waiting = this.db
      .prepare('SELECT id, user_id, asset_id, op, price FROM alerts WHERE fired_at IS NULL')
      .all();
    const due = waiting.filter((a) => {
      const now = priceOf(assets[a.asset_id]);
      if (now == null) return false;
      return a.op === 'above' ? now >= a.price : now <= a.price;
    });
    if (due.length === 0) return 0;
    const mark = this.db.prepare('UPDATE alerts SET fired_at = ? WHERE id = ?');
    const at = this.now().toISOString();
    for (const a of due) mark.run(at, a.id);

    for (const a of due) {
      const now = priceOf(assets[a.asset_id]);
      const byLang = { ar: [], en: [] };
      for (const d of this.devicesOf(a.user_id)) byLang[d.lang === 'en' ? 'en' : 'ar'].push(d);
      for (const lang of ['ar', 'en']) {
        if (byLang[lang].length === 0) continue;
        await this.send(byLang[lang], {
          ...alertText(a, now, lang),
          data: { type: 'alert', asset: a.asset_id, alert: a.id },
          collapseKey: `alert-${a.id}`,
        });
      }
    }
    return due.length;
  }

  // ---- Admin ----

  /** Sends one message to every device. */
  async broadcast(message) {
    const devices = this.db
      .prepare('SELECT provider, token, env FROM devices')
      .all()
      .map((r) => ({ ...r }));
    return this.#adminSend('all', devices, message);
  }

  /** Sends one message to one user's devices. */
  async sendToUser(userId, message) {
    return this.#adminSend(userId, this.devicesOf(userId), message);
  }

  /** The admin's latest messages, newest first. */
  sentLog(limit = 30) {
    return this.db
      .prepare(
        `SELECT l.id, l.at, l.target, l.title, l.body, l.devices, l.sent, u.email
         FROM push_log l LEFT JOIN users u ON u.id = l.target
         ORDER BY l.id DESC LIMIT ?`,
      )
      .all(Math.min(Math.max(limit, 1), 200))
      .map((r) => ({
        id: r.id,
        at: r.at,
        to: r.target === 'all' ? 'all' : r.email ?? 'deleted user',
        title: r.title,
        body: r.body,
        devices: r.devices,
        sent: r.sent,
      }));
  }

  async #adminSend(target, devices, { title, body } = {}) {
    const t = typeof title === 'string' ? title.trim().slice(0, 120) : '';
    const b = typeof body === 'string' ? body.trim().slice(0, 500) : '';
    if (!t || !b) throw new PushError(400, 'title and body are required');
    if (!this.sender) throw new PushError(503, 'push is not configured on the server');
    const results = await this.send(devices, { title: t, body: b, data: { type: 'news' } });
    const sent = results.filter((r) => r.ok).length;
    this.db
      .prepare(
        'INSERT INTO push_log (at, target, title, body, devices, sent) VALUES (?, ?, ?, ?, ?, ?)',
      )
      .run(this.now().toISOString(), target, t, b, devices.length, sent);
    return { devices: devices.length, sent, failed: results.length - sent };
  }

  stats() {
    const one = (sql) => Object.values(this.db.prepare(sql).get())[0] ?? 0;
    return {
      enabled: this.enabled,
      devices: one('SELECT COUNT(*) FROM devices'),
      usersWithDevices: one('SELECT COUNT(DISTINCT user_id) FROM devices'),
      activeAlerts: one('SELECT COUNT(*) FROM alerts WHERE fired_at IS NULL'),
    };
  }

  /** Sends, then deletes the tokens the providers say are gone for good. */
  async send(devices, message) {
    if (!this.sender || devices.length === 0) return [];
    const list = devices.map(({ provider, token, env }) => (env ? { provider, token, env } : { provider, token }));
    let results;
    try {
      results = await this.sender.sendMany(list, message);
    } catch (e) {
      this.log(`push failed: ${e.message}`);
      return [];
    }
    const drop = this.db.prepare('DELETE FROM devices WHERE token = ?');
    for (const r of results) if (r.invalidToken) drop.run(r.token);
    const failed = results.filter((r) => !r.ok && !r.invalidToken);
    if (failed.length) this.log(`push: ${failed.length} not sent (${failed[0].error ?? 'error'})`);
    return results;
  }
}

/** The price an alert watches: the buy price, or the reference when there is none. */
function priceOf(quote) {
  if (!quote) return null;
  return quote.buy ?? quote.ref ?? null;
}

function toAlert(r) {
  return {
    id: r.id,
    asset: r.asset_id,
    op: r.op,
    price: r.price,
    createdAt: r.created_at,
    firedAt: r.fired_at ?? null,
  };
}

const fmt = (n) => Number(n).toLocaleString('en-US', { maximumFractionDigits: 2 });

function alertText(a, now, lang) {
  const asset = ASSET_BY_ID.get(a.asset_id);
  if (lang === 'en') {
    return {
      title: `${asset.nameEn} ${a.op === 'above' ? 'went above' : 'went below'} ${fmt(a.price)} EGP`,
      body: `It is ${fmt(now)} EGP now.`,
    };
  }
  return {
    title: `${asset.nameAr} ${a.op === 'above' ? 'عدّى' : 'نزل تحت'} ${fmt(a.price)} جنيه`,
    body: `السعر دلوقتي ${fmt(now)} جنيه.`,
  };
}
