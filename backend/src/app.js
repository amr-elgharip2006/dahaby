import express from 'express';
import { WebSocketServer } from 'ws';

import { AgentError, parseMessages } from './agent.js';
import { ASSETS, ASSET_BY_ID } from './assets.js';
import { PortfolioError, parsePortfolio } from './portfolio.js';
import { RateLimiter } from './rate-limiter.js';

/**
 * HTTP routes. [agent] is null when no API key is configured; the assistant
 * routes then answer 503.
 */
export function buildApp({
  prices,
  history,
  agent = null,
  appKey = null,
  trustProxy = 1,
  perClient = new RateLimiter({ limit: 20, windowMs: 60 * 60_000 }),
  daily = new RateLimiter({ limit: 300, windowMs: 24 * 60 * 60_000 }),
}) {
  const app = express();
  // Hostinger and most hosts sit behind a proxy; this makes req.ip the
  // caller's address (from X-Forwarded-For) instead of the proxy's.
  app.set('trust proxy', trustProxy);
  app.disable('x-powered-by');
  app.use(express.json({ limit: '64kb' }));
  app.use((req, res, next) => {
    res.set({
      'access-control-allow-origin': '*',
      'access-control-allow-methods': 'GET, POST, OPTIONS',
      'access-control-allow-headers': 'content-type, x-app-key',
    });
    if (req.method === 'OPTIONS') return res.sendStatus(204);
    next();
  });

  const fail = (res, status, message) => res.status(status).json({ error: message });

  app.get('/', (_req, res) => res.type('text').send('Dahaby backend is running.'));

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

  const assistant = (handler) => async (req, res) => {
    if (!agent) return fail(res, 503, 'the assistant is not configured');
    if (appKey && req.get('x-app-key') !== appKey) return fail(res, 401, 'unknown app');
    if (!perClient.allow(req.ip ?? 'unknown')) {
      return fail(res, 429, 'too many assistant requests, try again later');
    }
    if (!daily.allow('all')) return fail(res, 429, 'the assistant is resting today, try tomorrow');
    try {
      const body = req.body && typeof req.body === 'object' ? req.body : {};
      const portfolio = parsePortfolio(body.portfolio);
      res.json(await handler(body, portfolio));
    } catch (e) {
      if (e instanceof PortfolioError) return fail(res, 400, e.message);
      if (e instanceof AgentError) return fail(res, e.status, e.message);
      throw e;
    }
  };

  app.post(
    '/ai/agent',
    assistant((body, portfolio) => agent.run({ messages: parseMessages(body.messages), portfolio })),
  );
  app.post('/ai/summary', assistant((_body, portfolio) => agent.summary({ portfolio })));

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
