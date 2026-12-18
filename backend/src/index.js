import http from 'node:http';
import path from 'node:path';

import { DahabyAgent } from './agent.js';
import { attachPriceSocket, buildApp } from './app.js';
import { HistoryStore } from './history.js';
import { PriceService } from './prices.js';
import { RateLimiter } from './rate-limiter.js';

// Configuration comes from environment variables:
//   PORT                  port to listen on (default 8080; Hostinger sets it)
//   ANTHROPIC_API_KEY     Claude API key. Without it the assistant answers 503.
//   CLAUDE_MODEL          model id (default claude-opus-5-5)
//   CLAUDE_EFFORT         low | medium | high (default medium)
//   APP_KEY               optional; when set, assistant calls must send it in x-app-key
//   AI_PER_CLIENT_HOURLY  assistant requests per caller per hour (default 20)
//   AI_DAILY_LIMIT        assistant requests per day for everyone together (default 300)
//   TRUST_PROXY           proxy hops in front of the app (default 1)
//   DATA_DIR              where price history is saved (default ./data)
//   GLOBAL_POLL_SECONDS   how often to poll the world price (default 15)
const env = process.env;
const int = (v, fallback) => (Number.isFinite(parseInt(v, 10)) ? parseInt(v, 10) : fallback);
const log = (message) => console.log(`${new Date().toISOString()} ${message}`);

const history = new HistoryStore({
  file: path.resolve(env.DATA_DIR ?? 'data', 'history.json'),
  log,
});
await history.load();
history.startAutoSave();

const prices = new PriceService({
  history,
  globalIntervalMs: Math.max(5, int(env.GLOBAL_POLL_SECONDS, 15)) * 1000,
  log,
});
await prices.start();

const agent = env.ANTHROPIC_API_KEY
  ? new DahabyAgent({
      prices,
      history,
      apiKey: env.ANTHROPIC_API_KEY,
      model: env.CLAUDE_MODEL || 'claude-opus-5-5',
      effort: env.CLAUDE_EFFORT || 'medium',
      log,
    })
  : null;

const app = buildApp({
  prices,
  history,
  agent,
  appKey: env.APP_KEY || null,
  trustProxy: int(env.TRUST_PROXY, 1),
  perClient: new RateLimiter({ limit: int(env.AI_PER_CLIENT_HOURLY, 20), windowMs: 60 * 60_000 }),
  daily: new RateLimiter({ limit: int(env.AI_DAILY_LIMIT, 300), windowMs: 24 * 60 * 60_000 }),
});

const server = http.createServer(app);
attachPriceSocket(server, prices);
const port = int(env.PORT, 8080);
server.listen(port, () =>
  log(`Dahaby backend on port ${port} (assistant: ${agent ? agent.model : 'off, no API key'})`),
);

const shutdown = async () => {
  prices.stop();
  await history.stop();
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 3000).unref();
};
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
