import {
  createHash,
  randomBytes,
  randomUUID,
  scrypt as scryptCallback,
  timingSafeEqual,
} from 'node:crypto';
import { mkdirSync } from 'node:fs';
import path from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { promisify } from 'node:util';

const scrypt = promisify(scryptCallback);

/** How long a sign-in lasts before the user has to sign in again. */
export const SESSION_DAYS = 90;
export const MIN_PASSWORD = 8;

/** Faces the app ships: c0 .. c19. */
export const AVATAR_COUNT = 20;

/** Man or woman, so a new account gets a face that fits. Optional. */
export const GENDERS = new Set(['m', 'f']);

function checkGender(gender) {
  if (gender == null) return null;
  if (!GENDERS.has(gender)) throw new AuthError(400, 'bad_gender', 'gender is m or f');
  return gender;
}
const MAX_PHOTO_BYTES = 300 * 1024;

/** A refused sign-up or sign-in. [code] is what the app shows a message for. */
export class AuthError extends Error {
  constructor(status, code, message) {
    super(message);
    this.status = status;
    this.code = code;
  }
}

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

/**
 * Users, their sign-in sessions and their portfolios, in one SQLite file.
 *
 * Passwords are stored as scrypt hashes with a random salt. Session tokens are
 * random and only their SHA-256 hash is stored, so a copy of the database
 * cannot be used to sign in.
 */
export class AccountStore {
  constructor({ file = ':memory:', now = () => new Date(), adminEmails = [] } = {}) {
    if (file !== ':memory:') mkdirSync(path.dirname(file), { recursive: true });
    this.db = new DatabaseSync(file);
    this.now = now;
    /** Accounts with these emails are admins (set with ADMIN_EMAILS). */
    this.adminEmails = new Set(adminEmails.map(normalizeEmail).filter(Boolean));
    this.db.exec(`
      PRAGMA journal_mode = WAL;
      PRAGMA foreign_keys = ON;
      CREATE TABLE IF NOT EXISTS users (
        id TEXT PRIMARY KEY,
        email TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        password TEXT NOT NULL,
        created_at TEXT NOT NULL,
        last_seen_at TEXT,
        disabled INTEGER NOT NULL DEFAULT 0
      );
      CREATE TABLE IF NOT EXISTS sessions (
        token_hash TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        created_at TEXT NOT NULL,
        expires_at TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS portfolios (
        user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        holdings TEXT NOT NULL,
        updated_at TEXT NOT NULL
      );
      CREATE TABLE IF NOT EXISTS usage (
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        day TEXT NOT NULL,
        assistant INTEGER NOT NULL DEFAULT 0,
        PRIMARY KEY (user_id, day)
      );
    `);
    // Columns added after the first release.
    const columns = new Set(
      this.db.prepare('PRAGMA table_info(users)').all().map((c) => c.name),
    );
    if (!columns.has('avatar')) this.db.exec('ALTER TABLE users ADD COLUMN avatar TEXT');
    if (!columns.has('photo')) this.db.exec('ALTER TABLE users ADD COLUMN photo TEXT');
    if (!columns.has('gender')) this.db.exec('ALTER TABLE users ADD COLUMN gender TEXT');
    const sessionColumns = new Set(
      this.db.prepare('PRAGMA table_info(sessions)').all().map((c) => c.name),
    );
    if (!sessionColumns.has('device')) this.db.exec('ALTER TABLE sessions ADD COLUMN device TEXT');
    if (!sessionColumns.has('last_used_at')) {
      this.db.exec('ALTER TABLE sessions ADD COLUMN last_used_at TEXT');
    }
  }

  close() {
    this.db.close();
  }

  /** Creates an account and signs it in. */
  async register({ email, password, name, gender, device }) {
    const cleanEmail = normalizeEmail(email);
    if (!EMAIL.test(cleanEmail) || cleanEmail.length > 200) {
      throw new AuthError(400, 'bad_email', 'email is not valid');
    }
    if (typeof password !== 'string' || password.length < MIN_PASSWORD || password.length > 200) {
      throw new AuthError(400, 'weak_password', `password needs at least ${MIN_PASSWORD} characters`);
    }
    const cleanName = typeof name === 'string' ? name.trim().slice(0, 60) : '';
    if (!cleanName) throw new AuthError(400, 'bad_name', 'name is required');
    const cleanGender = checkGender(gender);

    const hash = await hashPassword(password);
    const user = { id: randomUUID(), email: cleanEmail, name: cleanName };
    try {
      this.db
        .prepare(
          'INSERT INTO users (id, email, name, password, gender, created_at) VALUES (?, ?, ?, ?, ?, ?)',
        )
        .run(user.id, user.email, user.name, hash, cleanGender, this.now().toISOString());
    } catch (e) {
      if (String(e.message).includes('UNIQUE')) {
        throw new AuthError(409, 'email_taken', 'an account with this email already exists');
      }
      throw e;
    }
    return { user: this.profile(user.id), token: this.startSession(user.id, device) };
  }

  /** Checks the password and starts a new session. */
  async login({ email, password, device }) {
    const row = this.db
      .prepare('SELECT id, email, name, password, disabled FROM users WHERE email = ?')
      .get(normalizeEmail(email));
    // Hash even when there is no such user, so timing does not reveal emails.
    const ok = await verifyPassword(String(password ?? ''), row?.password ?? DUMMY_HASH);
    if (!row || !ok) {
      throw new AuthError(401, 'bad_credentials', 'wrong email or password');
    }
    if (row.disabled) throw new AuthError(403, 'disabled', 'this account is disabled');
    return { user: this.profile(row.id), token: this.startSession(row.id, device) };
  }

  /**
   * The signed-in user for a token, or null when it is unknown or expired.
   * [device] is what the app says it runs on ("Xiaomi Redmi Note 9 Pro ·
   * Android 12"); the session keeps the latest one.
   */
  userForToken(token, device) {
    if (typeof token !== 'string' || token.length < 20) return null;
    const tokenHash = hashToken(token);
    const row = this.db
      .prepare(
        `SELECT u.id, u.email, u.name, u.disabled, u.last_seen_at, s.expires_at,
           s.device, s.last_used_at
         FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token_hash = ?`,
      )
      .get(tokenHash);
    if (!row) return null;
    const now = this.now().toISOString();
    if (row.disabled || row.expires_at <= now) {
      this.logout(token);
      return null;
    }
    // Remember when the user was last active, at most once an hour.
    if (!row.last_seen_at || row.last_seen_at.slice(0, 13) !== now.slice(0, 13)) {
      this.db.prepare('UPDATE users SET last_seen_at = ? WHERE id = ?').run(now, row.id);
    }
    const cleanDevice = cleanDeviceName(device);
    const deviceChanged = cleanDevice && cleanDevice !== row.device;
    if (deviceChanged || !row.last_used_at || row.last_used_at.slice(0, 13) !== now.slice(0, 13)) {
      this.db
        .prepare('UPDATE sessions SET last_used_at = ?, device = COALESCE(?, device) WHERE token_hash = ?')
        .run(now, cleanDevice, tokenHash);
    }
    return this.withRole(publicUser(row));
  }

  logout(token) {
    this.db.prepare('DELETE FROM sessions WHERE token_hash = ?').run(hashToken(String(token)));
  }

  /** Everything the app shows about the signed-in user, photo included. */
  profile(userId) {
    const row = this.db
      .prepare('SELECT id, email, name, avatar, photo, gender FROM users WHERE id = ?')
      .get(userId);
    if (!row) return null;
    return { ...this.withRole(publicUser(row)), avatar: row.avatar ?? null, photo: row.photo ?? null, gender: row.gender ?? null };
  }

  /** Changes the name, the 3D face and/or the gender. */
  updateProfile(userId, { name, avatar, gender } = {}) {
    if (gender !== undefined) {
      this.db.prepare('UPDATE users SET gender = ? WHERE id = ?').run(checkGender(gender), userId);
    }
    if (name !== undefined) {
      const clean = typeof name === 'string' ? name.trim().slice(0, 60) : '';
      if (!clean) throw new AuthError(400, 'bad_name', 'name is required');
      this.db.prepare('UPDATE users SET name = ? WHERE id = ?').run(clean, userId);
    }
    if (avatar !== undefined) {
      const ok = avatar === null || (typeof avatar === 'string' && /^c\d{1,2}$/.test(avatar)
        && Number(avatar.slice(1)) < AVATAR_COUNT);
      if (!ok) throw new AuthError(400, 'bad_avatar', 'unknown avatar');
      this.db.prepare('UPDATE users SET avatar = ? WHERE id = ?').run(avatar, userId);
    }
    return this.profile(userId);
  }

  /**
   * Sets the profile photo from base64 JPEG, PNG or WebP bytes (the app
   * sends a small square), or removes it with null.
   */
  setPhoto(userId, base64) {
    if (base64 === null) {
      this.db.prepare('UPDATE users SET photo = NULL WHERE id = ?').run(userId);
      return this.profile(userId);
    }
    const bytes = typeof base64 === 'string' ? Buffer.from(base64, 'base64') : Buffer.alloc(0);
    if (bytes.length === 0 || bytes.length > MAX_PHOTO_BYTES || !isImage(bytes)) {
      throw new AuthError(400, 'bad_photo', 'the photo must be a JPEG, PNG or WebP under 300 KB');
    }
    this.db.prepare('UPDATE users SET photo = ? WHERE id = ?').run(bytes.toString('base64'), userId);
    return this.profile(userId);
  }

  /**
   * Changes the password after checking the current one, and signs out
   * every other session. [keepToken] stays signed in.
   */
  async changePassword(userId, { current, next }, keepToken) {
    const row = this.db.prepare('SELECT password FROM users WHERE id = ?').get(userId);
    if (!row || !(await verifyPassword(String(current ?? ''), row.password))) {
      throw new AuthError(401, 'wrong_password', 'the current password is wrong');
    }
    if (typeof next !== 'string' || next.length < MIN_PASSWORD || next.length > 200) {
      throw new AuthError(400, 'weak_password', `password needs at least ${MIN_PASSWORD} characters`);
    }
    this.db.prepare('UPDATE users SET password = ? WHERE id = ?').run(await hashPassword(next), userId);
    this.db
      .prepare('DELETE FROM sessions WHERE user_id = ? AND token_hash != ?')
      .run(userId, hashToken(String(keepToken ?? '')));
  }

  /** Deletes the account, its sessions and its portfolio. */
  deleteUser(userId) {
    this.db.prepare('DELETE FROM users WHERE id = ?').run(userId);
  }

  getPortfolio(userId) {
    const row = this.db
      .prepare('SELECT holdings, updated_at FROM portfolios WHERE user_id = ?')
      .get(userId);
    return row
      ? { holdings: JSON.parse(row.holdings), updatedAt: row.updated_at }
      : { holdings: [], updatedAt: null };
  }

  /** Replaces the user's portfolio. [holdings] must already be validated. */
  savePortfolio(userId, holdings) {
    const updatedAt = this.now().toISOString();
    this.db
      .prepare(
        `INSERT INTO portfolios (user_id, holdings, updated_at) VALUES (?, ?, ?)
         ON CONFLICT(user_id) DO UPDATE SET holdings = excluded.holdings,
           updated_at = excluded.updated_at`,
      )
      .run(userId, JSON.stringify(holdings), updatedAt);
    return { holdings, updatedAt };
  }

  /** Counts one assistant question for today. */
  countAssistant(userId) {
    this.db
      .prepare(
        `INSERT INTO usage (user_id, day, assistant) VALUES (?, ?, 1)
         ON CONFLICT(user_id, day) DO UPDATE SET assistant = assistant + 1`,
      )
      .run(userId, this.now().toISOString().slice(0, 10));
  }

  // ---- Admin ----

  /** Numbers for the admin dashboard. */
  stats() {
    const now = this.now();
    const today = now.toISOString().slice(0, 10);
    const daysAgo = (n) => new Date(now.getTime() - n * 24 * 60 * 60_000).toISOString();
    const one = (sql, ...args) => Object.values(this.db.prepare(sql).get(...args))[0] ?? 0;
    const signups = this.db
      .prepare(
        `SELECT substr(created_at, 1, 10) AS day, COUNT(*) AS count FROM users
         WHERE created_at >= ? GROUP BY day ORDER BY day`,
      )
      .all(daysAgo(13).slice(0, 10));
    const questions = this.db
      .prepare(
        `SELECT day, SUM(assistant) AS count FROM usage
         WHERE day >= ? GROUP BY day ORDER BY day`,
      )
      .all(daysAgo(13).slice(0, 10));
    return {
      users: one('SELECT COUNT(*) FROM users'),
      disabled: one('SELECT COUNT(*) FROM users WHERE disabled = 1'),
      activeToday: one('SELECT COUNT(*) FROM users WHERE last_seen_at >= ?', today),
      activeWeek: one('SELECT COUNT(*) FROM users WHERE last_seen_at >= ?', daysAgo(7)),
      newWeek: one('SELECT COUNT(*) FROM users WHERE created_at >= ?', daysAgo(7)),
      withPortfolio: one(
        "SELECT COUNT(*) FROM portfolios WHERE holdings != '[]'",
      ),
      assistantToday: one('SELECT COALESCE(SUM(assistant), 0) FROM usage WHERE day = ?', today),
      signups: signups.map((r) => ({ ...r })),
      questions: questions.map((r) => ({ ...r })),
    };
  }

  /** Users for the admin table, newest first, optionally filtered by [q]. */
  listUsers({ q = '', limit = 50, offset = 0 } = {}) {
    const like = `%${String(q).trim().toLowerCase()}%`;
    const rows = this.db
      .prepare(
        `SELECT u.id, u.email, u.name, u.created_at, u.last_seen_at, u.disabled, u.avatar,
           (SELECT device FROM sessions WHERE user_id = u.id AND device IS NOT NULL
              ORDER BY COALESCE(last_used_at, created_at) DESC LIMIT 1) AS device,
           COALESCE(json_array_length(p.holdings), 0) AS holdings,
           COALESCE((SELECT SUM(assistant) FROM usage WHERE user_id = u.id), 0) AS questions
         FROM users u LEFT JOIN portfolios p ON p.user_id = u.id
         WHERE lower(u.email) LIKE ? OR lower(u.name) LIKE ?
         ORDER BY u.created_at DESC LIMIT ? OFFSET ?`,
      )
      .all(like, like, Math.min(Math.max(limit, 1), 200), Math.max(offset, 0));
    return rows.map((r) => ({
      id: r.id,
      email: r.email,
      name: r.name,
      createdAt: r.created_at,
      lastSeenAt: r.last_seen_at,
      disabled: r.disabled === 1,
      isAdmin: this.adminEmails.has(r.email),
      avatar: r.avatar ?? null,
      device: r.device ?? null,
      holdings: r.holdings,
      questions: r.questions,
    }));
  }

  /** Everything the admin sees about one user, or null. */
  userDetails(userId) {
    const row = this.db
      .prepare(
        `SELECT id, email, name, avatar, photo, gender, created_at, last_seen_at, disabled
         FROM users WHERE id = ?`,
      )
      .get(userId);
    if (!row) return null;
    const usage = this.db
      .prepare('SELECT day, assistant FROM usage WHERE user_id = ? ORDER BY day DESC LIMIT 14')
      .all(userId)
      .map((r) => ({ day: r.day, count: r.assistant }));
    // Where the account is signed in now, most recently used first.
    const signIns = this.db
      .prepare(
        `SELECT device, created_at, COALESCE(last_used_at, created_at) AS used
         FROM sessions WHERE user_id = ? AND expires_at > ? ORDER BY used DESC`,
      )
      .all(userId, this.now().toISOString())
      .map((r) => ({ device: r.device ?? null, signedInAt: r.created_at, lastUsedAt: r.used }));
    return {
      ...this.withRole(publicUser(row)),
      avatar: row.avatar ?? null,
      photo: row.photo ?? null,
      gender: row.gender ?? null,
      createdAt: row.created_at,
      lastSeenAt: row.last_seen_at,
      disabled: row.disabled === 1,
      sessions: signIns.length,
      signIns,
      questions: usage.reduce((s, u) => s + u.count, 0),
      usage,
    };
  }

  /** Blocks or unblocks an account. Blocking also signs it out everywhere. */
  setDisabled(userId, disabled) {
    const r = this.db
      .prepare('UPDATE users SET disabled = ? WHERE id = ?')
      .run(disabled ? 1 : 0, userId);
    if (disabled) this.db.prepare('DELETE FROM sessions WHERE user_id = ?').run(userId);
    return r.changes > 0;
  }

  withRole(user) {
    return { ...user, isAdmin: this.adminEmails.has(user.email) };
  }

  startSession(userId, device) {
    const token = randomBytes(32).toString('base64url');
    const now = this.now();
    const expires = new Date(now.getTime() + SESSION_DAYS * 24 * 60 * 60_000);
    this.db
      .prepare(
        `INSERT INTO sessions (token_hash, user_id, created_at, expires_at, device, last_used_at)
         VALUES (?, ?, ?, ?, ?, ?)`,
      )
      .run(
        hashToken(token),
        userId,
        now.toISOString(),
        expires.toISOString(),
        cleanDeviceName(device),
        now.toISOString(),
      );
    // Old sessions of everyone are cleaned up as new ones start.
    this.db.prepare('DELETE FROM sessions WHERE expires_at <= ?').run(now.toISOString());
    return token;
  }
}

/** The device name the app sent, as plain text of at most 80 characters, or null. */
export const cleanDeviceName = (device) => {
  if (typeof device !== 'string') return null;
  const clean = device.replace(/[\u0000-\u001f\u007f<>]/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 80);
  return clean || null;
};
const normalizeEmail = (email) => String(email ?? '').trim().toLowerCase();
const hashToken = (token) => createHash('sha256').update(token).digest('hex');
const publicUser = ({ id, email, name }) => ({ id, email, name });

const KEY_LENGTH = 64;

async function hashPassword(password) {
  const salt = randomBytes(16);
  const key = await scrypt(password, salt, KEY_LENGTH);
  return `scrypt$${salt.toString('hex')}$${key.toString('hex')}`;
}

async function verifyPassword(password, stored) {
  const [scheme, saltHex, keyHex] = stored.split('$');
  if (scheme !== 'scrypt' || !saltHex || !keyHex) return false;
  const expected = Buffer.from(keyHex, 'hex');
  const actual = await scrypt(password, Buffer.from(saltHex, 'hex'), expected.length);
  return timingSafeEqual(actual, expected);
}

function isImage(b) {
  const jpeg = b[0] === 0xff && b[1] === 0xd8 && b[2] === 0xff;
  const png = b.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]));
  const webp = b.subarray(0, 4).toString('latin1') === 'RIFF' && b.subarray(8, 12).toString('latin1') === 'WEBP';
  return jpeg || png || webp;
}

const DUMMY_HASH = `scrypt$${'0'.repeat(32)}$${'0'.repeat(KEY_LENGTH * 2)}`;
