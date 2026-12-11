import { existsSync } from 'node:fs';
import http from 'node:http';
import path from 'node:path';

import { AccountStore } from './accounts.js';
import { DahabyAgent } from './agent.js';
import { attachPriceSocket, buildApp } from './app.js';
import { HistoryStore } from './history.js';
import { LongHistory } from './long-history.js';
import { PriceService } from './prices.js';
import { PushCenter } from './push.js';
import { RateLimiter } from './rate-limiter.js';

// Configuration comes from environment variables:
//   PORT                  port to listen on (default 8080)
//   ANTHROPIC_API_KEY     Claude API key. Without it the assistant answers 503.
//   CLAUDE_MODEL          model id (default claude-opus-5-5)
//   CLAUDE_EFFORT         low | medium | high (default medium)
//   ADMIN_EMAILS          comma-separated emails whose accounts can open /admin
//   APP_KEY               optional; when set, assistant calls must send it in x-app-key
//   AI_PER_CLIENT_HOURLY  assistant requests per caller per hour (default 20)
//   AI_DAILY_LIMIT        assistant requests per day for everyone together (default 300)
//   TRUST_PROXY           proxy hops in front of the app (default 1)
//   DATA_DIR              where the database and price history are saved (default ./data)
//   GLOBAL_POLL_SECONDS   how often to poll the world price (default 15)
// Push notifications (Wasla). Set the ones you use; with none, push is off:
//   FCM_SERVICE_ACCOUNT   path to the Firebase service account JSON
//   HMS_APP_ID, HMS_APP_SECRET                 Huawei Push Kit
//   APNS_KEY_FILE, APNS_KEY_ID, APNS_TEAM_ID, APNS_BUNDLE_ID   Apple
const env = process.env;
const int = (v, fallback) => (Number.isFinite(parseInt(v, 10)) ? parseInt(v, 10) : fallback);
const log = (message) => console.log(`${new Date().toISOString()} ${message}`);

const dataDir = path.resolve(env.DATA_DIR ?? 'data');
const accounts = new AccountStore({
  file: path.join(dataDir, 'dahaby.db'),
  adminEmails: (env.ADMIN_EMAILS ?? '').split(','),
});

const push = new PushCenter({ db: accounts.db, sender: await pushSender(), log });

const history = new HistoryStore({
  file: path.join(dataDir, 'history.json'),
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
prices.on('change', (snap) => push.checkPrices(snap).catch((e) => log(`alerts: ${e.message}`)));

const longHistory = new LongHistory({
  file: path.join(dataDir, 'long-history.json'),
  log: (m) => console.warn(m),
});
// Fill it in the background, then once a day.
longHistory.refresh().catch(() => {});
const longTimer = setInterval(() => longHistory.refresh().catch(() => {}), 24 * 60 * 60_000);
longTimer.unref();

const agent = env.ANTHROPIC_API_KEY
  ? new DahabyAgent({
      prices,
      history,
      longHistory,
      apiKey: env.ANTHROPIC_API_KEY,
      model: env.CLAUDE_MODEL || 'claude-opus-5-5',
      effort: env.CLAUDE_EFFORT || 'medium',
      log,
    })
  : null;

const app = buildApp({
  prices,
  history,
  longHistory,
  accounts,
  agent,
  push,
  status: { anthropicKey: Boolean(env.ANTHROPIC_API_KEY) },
  appKey: env.APP_KEY || null,
  trustProxy: int(env.TRUST_PROXY, 1),
  perClient: new RateLimiter({ limit: int(env.AI_PER_CLIENT_HOURLY, 20), windowMs: 60 * 60_000 }),
  daily: new RateLimiter({ limit: int(env.AI_DAILY_LIMIT, 300), windowMs: 24 * 60 * 60_000 }),
});

const server = http.createServer(app);
attachPriceSocket(server, prices);
const port = int(env.PORT, 8080);
server.listen(port, () =>
  log(
    `Dahaby backend on port ${port} (assistant: ${agent ? agent.model : 'off, no API key'}, ` +
      `push: ${push.enabled ? push.sender.configured.join('+') : 'off'})`,
  ),
);

const shutdown = async () => {
  prices.stop();
  await history.stop();
  await push.sender?.close();
  accounts.close();
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 3000).unref();
};
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

/** A Wasla sender for the providers that have credentials, or null. */
async function pushSender() {
  const options = {};
  if (env.FCM_SERVICE_ACCOUNT) {
    if (existsSync(env.FCM_SERVICE_ACCOUNT)) options.fcm = { serviceAccount: env.FCM_SERVICE_ACCOUNT };
    else log(`push: ${env.FCM_SERVICE_ACCOUNT} not found, Firebase is off`);
  }
  if (env.HMS_APP_ID && env.HMS_APP_SECRET) {
    options.hms = { appId: env.HMS_APP_ID, appSecret: env.HMS_APP_SECRET };
  }
  if (env.APNS_KEY_FILE && env.APNS_KEY_ID && env.APNS_TEAM_ID && env.APNS_BUNDLE_ID) {
    options.apns = {
      key: env.APNS_KEY_FILE,
      keyId: env.APNS_KEY_ID,
      teamId: env.APNS_TEAM_ID,
      bundleId: env.APNS_BUNDLE_ID,
    };
  }
  if (Object.keys(options).length === 0) return null;
  try {
    const { Wasla } = await import('@todiai/wasla');
    return new Wasla(options);
  } catch (e) {
    log(`push: could not start Wasla (${e.message})`);
    return null;
  }
}
