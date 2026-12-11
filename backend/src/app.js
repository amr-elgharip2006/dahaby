import path from 'node:path';
import { fileURLToPath } from 'node:url';

import express from 'express';
import { WebSocketServer } from 'ws';

import { AuthError } from './accounts.js';
import { AgentError, parseMessages } from './agent.js';
import { ASSETS, ASSET_BY_ID } from './assets.js';
import { PortfolioError, parsePortfolio, valuePortfolio } from './portfolio.js';
import { PushError } from './push.js';
import { RateLimiter } from './rate-limiter.js';

/**
 * HTTP routes. [agent] is null when no API key is configured; the assistant
 * routes then answer 503.
 */
export function buildApp({
  prices,
  history,
  longHistory = null,
  accounts = null,
  agent = null,
  /** A PushCenter, or null when there are no accounts. */
  push = null,
  appKey = null,
  trustProxy = 1,
  /** Shown on the admin dashboard; never the keys themselves. */
  status = {},
  perClient = new RateLimiter({ limit: 20, windowMs: 60 * 60_000 }),
  daily = new RateLimiter({ limit: 300, windowMs: 24 * 60 * 60_000 }),
  authLimit = new RateLimiter({ limit: 20, windowMs: 15 * 60_000 }),
}) {
  const app = express();
  // Hostinger and most hosts sit behind a proxy; this makes req.ip the
  // caller's address (from X-Forwarded-For) instead of the proxy's.
  app.set('trust proxy', trustProxy);
  app.disable('x-powered-by');
  // Profile photos are the one bigger body; everything else stays small.
  const smallJson = express.json({ limit: '64kb' });
  const photoJson = express.json({ limit: '450kb' });
  app.use((req, res, next) =>
    (req.path === '/me/photo' ? photoJson : smallJson)(req, res, next),
  );
  app.use((req, res, next) => {
    res.set({
      'access-control-allow-origin': '*',
      'access-control-allow-methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
      'access-control-allow-headers': 'content-type, x-app-key, authorization, x-device',
    });
    if (req.method === 'OPTIONS') return res.sendStatus(204);
    next();
  });

  const fail = (res, status, message, code) =>
    res.status(status).json(code ? { error: message, code } : { error: message });

  /** The signed-in user from "Authorization: Bearer <token>", or null. */
  const userOf = (req) => {
    const header = req.get('authorization') ?? '';
    const token = header.startsWith('Bearer ') ? header.slice(7).trim() : null;
    return token && accounts
      ? { user: accounts.userForToken(token, req.get('x-device')), token }
      : null;
  };

  /** Routes that need a signed-in user put it on req.user. */
  const signedIn = (req, res, next) => {
    if (!accounts) return fail(res, 404, 'accounts are not enabled');
    const found = userOf(req);
    if (!found?.user) return fail(res, 401, 'sign in first', 'signed_out');
    req.user = found.user;
    req.token = found.token;
    next();
  };

  const langOf = (b) => (b.lang === 'en' ? 'en' : 'ar');
  const body = (req) => (req.body && typeof req.body === 'object' ? req.body : {});
  const authRoute = (handler) => async (req, res) => {
    if (!accounts) return fail(res, 404, 'accounts are not enabled');
    if (!authLimit.allow(req.ip ?? 'unknown')) {
      return fail(res, 429, 'too many attempts, try again later', 'too_many');
    }
    try {
      await handler(req, res);
    } catch (e) {
      if (e instanceof AuthError) return fail(res, e.status, e.message, e.code);
      throw e;
    }
  };

  app.post(
    '/auth/register',
    authRoute(async (req, res) => {
      const { email, password, name, gender } = body(req);
      res
        .status(201)
        .json(await accounts.register({ email, password, name, gender, device: req.get('x-device') }));
    }),
  );
  app.post(
    '/auth/login',
    authRoute(async (req, res) => {
      const { email, password } = body(req);
      res.json(await accounts.login({ email, password, device: req.get('x-device') }));
    }),
  );
  app.post('/auth/logout', signedIn, (req, res) => {
    accounts.logout(req.token);
    res.sendStatus(204);
  });
  app.get('/me', signedIn, (req, res) => res.json({ user: accounts.profile(req.user.id) }));
  const guard = (handler) => async (req, res) => {
    try {
      await handler(req, res);
    } catch (e) {
      if (e instanceof AuthError) return fail(res, e.status, e.message, e.code);
      throw e;
    }
  };
  app.patch(
    '/me',
    signedIn,
    guard((req, res) => {
      const { name, avatar, gender } = body(req);
      res.json({ user: accounts.updateProfile(req.user.id, { name, avatar, gender }) });
    }),
  );
  app.put(
    '/me/photo',
    signedIn,
    guard((req, res) => res.json({ user: accounts.setPhoto(req.user.id, body(req).data ?? '') })),
  );
  app.delete('/me/photo', signedIn, (req, res) =>
    res.json({ user: accounts.setPhoto(req.user.id, null) }),
  );
  app.post(
    '/me/password',
    signedIn,
    guard(async (req, res) => {
      if (!authLimit.allow(`pw:${req.user.id}`)) {
        return fail(res, 429, 'too many attempts, try again later', 'too_many');
      }
      await accounts.changePassword(req.user.id, body(req), req.token);
      res.sendStatus(204);
    }),
  );
  app.delete('/me', signedIn, (req, res) => {
    accounts.deleteUser(req.user.id);
    res.sendStatus(204);
  });

  // ---- Admin: the dashboard page and its API ----
  const adminOnly = (req, res, next) =>
    req.user?.isAdmin ? next() : fail(res, 403, 'admins only', 'not_admin');

  app.use(
    '/admin',
    express.static(path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'admin')),
  );
  app.get('/api/admin/overview', signedIn, adminOnly, (_req, res) => {
    const snap = prices.snapshot;
    res.json({
      stats: accounts.stats(),
      services: {
        prices: snap ? 'ok' : 'waiting',
        pricesUpdatedAt: snap?.updatedAt ?? null,
        marketReadAt: snap?.localAsOf ?? null,
        worldAsOf: snap?.world?.asOf ?? null,
        assistant: agent ? 'ok' : 'off',
        model: agent?.model ?? null,
        anthropicKey: Boolean(status.anthropicKey),
        push: push ? push.stats() : null,
        appKey: Boolean(appKey),
        uptimeSeconds: Math.round(process.uptime()),
        node: process.version,
      },
    });
  });
  app.get('/api/admin/users', signedIn, adminOnly, (req, res) => {
    res.json({
      users: accounts.listUsers({
        q: req.query.q ?? '',
        limit: parseInt(req.query.limit, 10) || 50,
        offset: parseInt(req.query.offset, 10) || 0,
      }),
    });
  });
  app.get('/api/admin/users/:id', signedIn, adminOnly, (req, res) => {
    const user = accounts.userDetails(req.params.id);
    if (!user) return fail(res, 404, 'no such user');
    const { holdings, updatedAt } = accounts.getPortfolio(user.id);
    res.json({
      user,
      portfolio: { updatedAt, ...valuePortfolio(holdings, (id) => prices.quote(id)) },
      alerts: push ? push.listAlerts(user.id) : [],
      devices: push ? push.devicesFor(user.id) : [],
    });
  });
  app.post('/api/admin/users/:id/disable', signedIn, adminOnly, (req, res) => {
    if (req.params.id === req.user.id) return fail(res, 400, 'you cannot block yourself');
    const disabled = body(req).disabled !== false;
    if (!accounts.setDisabled(req.params.id, disabled)) return fail(res, 404, 'no such user');
    res.json({ ok: true, disabled });
  });
  app.delete('/api/admin/users/:id', signedIn, adminOnly, (req, res) => {
    if (req.params.id === req.user.id) return fail(res, 400, 'you cannot delete yourself');
    accounts.deleteUser(req.params.id);
    res.sendStatus(204);
  });

  // ---- Push notifications (Wasla) ----
  const pushRoute = (handler) => async (req, res) => {
    if (!push) return fail(res, 404, 'push is not enabled');
    try {
      await handler(req, res);
    } catch (e) {
      if (e instanceof PushError) return fail(res, e.status, e.message);
      throw e;
    }
  };
  app.put(
    '/me/devices',
    signedIn,
    pushRoute((req, res) => {
      const b = body(req);
      push.saveDevice(req.user.id, b, langOf(b), req.get('x-device'));
      res.json({ ok: true, push: push.enabled });
    }),
  );
  app.delete(
    '/me/devices',
    signedIn,
    pushRoute((req, res) => {
      push.removeDevice(req.user.id, body(req).token ?? '');
      res.sendStatus(204);
    }),
  );
  app.get('/alerts', signedIn, pushRoute((req, res) => res.json({ alerts: push.listAlerts(req.user.id) })));
  app.post(
    '/alerts',
    signedIn,
    pushRoute((req, res) => res.status(201).json({ alert: push.addAlert(req.user.id, body(req)) })),
  );
  app.delete(
    '/alerts/:id',
    signedIn,
    pushRoute((req, res) =>
      push.deleteAlert(req.user.id, req.params.id) ? res.sendStatus(204) : fail(res, 404, 'no such alert'),
    ),
  );
  app.post(
    '/api/admin/push',
    signedIn,
    adminOnly,
    pushRoute(async (req, res) => res.json(await push.broadcast(body(req)))),
  );
  app.post(
    '/api/admin/users/:id/push',
    signedIn,
    adminOnly,
    pushRoute(async (req, res) => {
      if (!accounts.profile(req.params.id)) return fail(res, 404, 'no such user');
      res.json(await push.sendToUser(req.params.id, body(req)));
    }),
  );
  app.get('/api/admin/push/log', signedIn, adminOnly, pushRoute((req, res) => res.json({ log: push.sentLog() })));

  app.get('/portfolio', signedIn, (req, res) => res.json(accounts.getPortfolio(req.user.id)));
  app.put('/portfolio', signedIn, (req, res) => {
    try {
      const holdings = parsePortfolio(body(req).holdings ?? []);
      res.json(accounts.savePortfolio(req.user.id, holdings));
    } catch (e) {
      if (e instanceof PortfolioError) return fail(res, 400, e.message);
      throw e;
    }
  });

  // The API documentation page.
  const docs = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'docs', 'index.html');
  app.get(['/', '/docs'], (_req, res) => res.sendFile(docs));

  app.get('/health', (_req, res) =>
    res.json({ ok: true, hasPrices: prices.snapshot != null, assistant: agent != null }),
  );

  app.get('/assets', (_req, res) =>
    res.json({
      assets: ASSETS.map(({ id, kind, nameAr, nameEn, unit }) => ({ id, kind, nameAr, nameEn, unit })),
    }),
  );

  app.get('/prices', (_req, res) => {
    if (!prices.snapshot) return fail(res, 503, 'prices are not ready yet');
    res.json(prices.snapshot);
  });

  app.get('/history', (req, res) => {
    const asset = String(req.query.asset ?? 'gold21');
    if (!ASSET_BY_ID.has(asset)) return fail(res, 400, 'unknown asset, see /assets');
    const days = Math.min(Math.max(parseInt(req.query.days, 10) || 30, 2), 3650);
    res.json({ asset, points: history.points(asset, days) });
  });

  // Small daily series for every asset, for the sparklines in the market list.
  app.get('/spark', (req, res) => {
    const days = Math.min(Math.max(parseInt(req.query.days, 10) || 30, 2), 365);
    res.json({ days, assets: history.spark(ASSETS.map((a) => a.id), days) });
  });

  // Weekly official/world prices since March 2024, for the market history page.
  app.get('/history/long', async (req, res) => {
    const id = String(req.query.asset ?? '');
    if (!ASSETS.some((a) => a.id === id)) return fail(res, 400, 'unknown asset');
    if (!longHistory) return res.json({ asset: id, points: [] });
    await longHistory.load();
    if (longHistory.series(id).length === 0) await longHistory.refresh();
    res.json({ asset: id, basis: 'official or world price', points: longHistory.series(id) });
  });

  // With accounts on, only signed-in users can use the assistant, and the
  // limit counts per user. Their saved portfolio is used unless the app sends
  // a newer one with the question.
  const assistant = (handler) => async (req, res) => {
    if (!agent) return fail(res, 503, 'the assistant is not configured');
    if (appKey && req.get('x-app-key') !== appKey) return fail(res, 401, 'unknown app');
    const user = accounts ? userOf(req)?.user : null;
    if (accounts && !user) return fail(res, 401, 'sign in first', 'signed_out');
    if (!perClient.allow(user?.id ?? req.ip ?? 'unknown')) {
      return fail(res, 429, 'too many assistant requests, try again later');
    }
    if (!daily.allow('all')) return fail(res, 429, 'the assistant is resting today, try tomorrow');
    if (user) accounts.countAssistant(user.id);
    try {
      const b = body(req);
      const portfolio =
        b.portfolio == null && user
          ? accounts.getPortfolio(user.id).holdings
          : parsePortfolio(b.portfolio);
      // Who Layla is talking to: first name and gender, so she can greet them
      // and use the right Arabic forms.
      const me = user ? accounts.profile(user.id) : null;
      const who = me ? { name: me.name, gender: me.gender } : null;
      res.json(await handler(b, portfolio, who));
    } catch (e) {
      if (e instanceof PortfolioError) return fail(res, 400, e.message);
      if (e instanceof AgentError) return fail(res, e.status, e.message);
      throw e;
    }
  };

  app.post(
    '/ai/agent',
    assistant((body, portfolio, who) =>
      agent.run({ messages: parseMessages(body.messages), portfolio, lang: langOf(body), who }),
    ),
  );
  app.post(
    '/ai/summary',
    assistant((body, portfolio, who) => agent.summary({ portfolio, lang: langOf(body), who })),
  );
  app.post(
    '/ai/analysis',
    assistant((body, portfolio, who) => agent.analysis({ portfolio, lang: langOf(body), who })),
  );

  app.use((_req, res) => fail(res, 404, 'not found'));
  // Express needs all four arguments to treat this as the error handler.
  // eslint-disable-next-line no-unused-vars
  app.use((err, _req, res, _next) => {
    if (err.type === 'entity.parse.failed') return fail(res, 400, 'body must be JSON');
    if (err.type === 'entity.too.large') return fail(res, 413, 'body is too large');
    console.error(err);
    fail(res, 500, 'server error');
  });
  return app;
}

/** Pushes a snapshot on connect and again every time a price moves. */
export function attachPriceSocket(server, prices) {
  const wss = new WebSocketServer({ server, path: '/ws' });
  wss.on('connection', (socket) => {
    socket.isAlive = true;
    socket.on('pong', () => (socket.isAlive = true));
    if (prices.snapshot) socket.send(JSON.stringify(prices.snapshot));
  });
  const onChange = (snap) => {
    const text = JSON.stringify(snap);
    for (const client of wss.clients) if (client.readyState === 1) client.send(text);
  };
  prices.on('change', onChange);
  const ping = setInterval(() => {
    for (const client of wss.clients) {
      if (!client.isAlive) client.terminate();
      else {
        client.isAlive = false;
        client.ping();
      }
    }
  }, 25_000);
  ping.unref?.();
  server.on('close', () => wss.close());
  wss.on('close', () => {
    clearInterval(ping);
    prices.off('change', onChange);
  });
  return wss;
}
