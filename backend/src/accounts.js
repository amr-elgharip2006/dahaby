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
  }

  close() {
    this.db.close();
  }

  /** Creates an account and signs it in. */
  async register({ email, password, name }) {
    const cleanEmail = normalizeEmail(email);
    if (!EMAIL.test(cleanEmail) || cleanEmail.length > 200) {
      throw new AuthError(400, 'bad_email', 'email is not valid');
    }
    if (typeof password !== 'string' || password.length < MIN_PASSWORD || password.length > 200) {
      throw new AuthError(400, 'weak_password', `password needs at least ${MIN_PASSWORD} characters`);
    }
    const cleanName = typeof name === 'string' ? name.trim().slice(0, 60) : '';
    if (!cleanName) throw new AuthError(400, 'bad_name', 'name is required');

    const hash = await hashPassword(password);
    const user = { id: randomUUID(), email: cleanEmail, name: cleanName };
    try {
      this.db
        .prepare('INSERT INTO users (id, email, name, password, created_at) VALUES (?, ?, ?, ?, ?)')
        .run(user.id, user.email, user.name, hash, this.now().toISOString());
    } catch (e) {
      if (String(e.message).includes('UNIQUE')) {
        throw new AuthError(409, 'email_taken', 'an account with this email already exists');
      }
      throw e;
    }
    return { user: this.withRole(user), token: this.startSession(user.id) };
  }

  /** Checks the password and starts a new session. */
  async login({ email, password }) {
    const row = this.db
      .prepare('SELECT id, email, name, password, disabled FROM users WHERE email = ?')
      .get(normalizeEmail(email));
    // Hash even when there is no such user, so timing does not reveal emails.
    const ok = await verifyPassword(String(password ?? ''), row?.password ?? DUMMY_HASH);
    if (!row || !ok) {
      throw new AuthError(401, 'bad_credentials', 'wrong email or password');
    }
    if (row.disabled) throw new AuthError(403, 'disabled', 'this account is disabled');
    return { user: this.withRole(publicUser(row)), token: this.startSession(row.id) };
  }

  /** The signed-in user for a token, or null when it is unknown or expired. */
  userForToken(token) {
    if (typeof token !== 'string' || token.length < 20) return null;
    const row = this.db
      .prepare(
        `SELECT u.id, u.email, u.name, u.disabled, u.last_seen_at, s.expires_at
         FROM sessions s JOIN users u ON u.id = s.user_id WHERE s.token_hash = ?`,
      )
      .get(hashToken(token));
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
    return this.withRole(publicUser(row));
  }

  logout(token) {
    this.db.prepare('DELETE FROM sessions WHERE token_hash = ?').run(hashToken(String(token)));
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
        `SELECT u.id, u.email, u.name, u.created_at, u.last_seen_at, u.disabled,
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
      holdings: r.holdings,
      questions: r.questions,
    }));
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

  startSession(userId) {
    const token = randomBytes(32).toString('base64url');
    const now = this.now();
    const expires = new Date(now.getTime() + SESSION_DAYS * 24 * 60 * 60_000);
    this.db
      .prepare('INSERT INTO sessions (token_hash, user_id, created_at, expires_at) VALUES (?, ?, ?, ?)')
      .run(hashToken(token), userId, now.toISOString(), expires.toISOString());
    // Old sessions of everyone are cleaned up as new ones start.
    this.db.prepare('DELETE FROM sessions WHERE expires_at <= ?').run(now.toISOString());
    return token;
  }
}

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

const DUMMY_HASH = `scrypt$${'0'.repeat(32)}$${'0'.repeat(KEY_LENGTH * 2)}`;
