# Dahaby Backend

A Node.js server. It fetches gold, silver and currency prices from the sources and sends them to the app in real time over WebSocket. It also runs the smart assistant (an agent on Claude) with the key that lives only on the server.

## Running locally

You need Node.js 20 or newer.

```bash
cd backend
npm install
npm start
```

The server runs on `http://localhost:8080`. Without `ANTHROPIC_API_KEY`, everything works except the assistant (it returns 503).

```bash
npm test
```

## Settings (environment variables)

| Variable | Default | Meaning |
|---|---|---|
| `ANTHROPIC_API_KEY` | — | The Claude API key. It belongs on the server only, never in the repo or the app |
| `CLAUDE_MODEL` | `claude-opus-5-5` | The model the assistant uses |
| `CLAUDE_EFFORT` | `medium` | `low` is cheaper and faster, `high` is more accurate and more expensive |
| `ADMIN_EMAILS` | — | Admin emails (comma-separated). These accounts can open `/admin` |
| `APP_KEY` | — | If set, assistant requests must send it in a header named `x-app-key` |
| `AI_PER_CLIENT_HOURLY` | `20` | Maximum assistant questions per user per hour |
| `AI_DAILY_LIMIT` | `300` | Maximum questions for all users together per day, so the bill does not run away |
| `TRUST_PROXY` | `1` | The number of proxies in front of the server (Hostinger has one) |
| `DATA_DIR` | `./data` | Where the price history file is kept |
| `PORT` | `8080` | Hostinger sets it on its own |
| `GLOBAL_POLL_SECONDS` | `15` | How often we ask for the global price |

## The API

| Request | What it returns |
|---|---|
| `GET /health` | Is the server up? Are there prices? Is the assistant working? |
| `GET /assets` | All assets: gold 24/21/18, the gold pound coin, silver 999/925, and 13 currencies |
| `GET /prices` | Latest prices: for each asset `buy` (what you pay if you buy), `sell` (what you get if you sell), `ref` (the global or official price) and `prev` (yesterday's close) |
| `GET /history?asset=gold21&days=30` | Daily history for one asset |
| `GET /spark?days=30` | The value of every asset day by day, for the small charts in the market list |
| `GET /history/long?asset=USD` | Official or global price every week since March 2024, from the fawazahmed0/currency-api archive, saved in `data/long-history.json` |
| `WS /ws` | Same as `/prices`, delivered as soon as a price changes |
| `POST /auth/register` | `{name, email, password, gender?}` → `{user, token}`. `gender` is `m` or `f`, and the app picks the first avatar from it |
| `POST /auth/login` | `{email, password}` → `{user, token}` |
| `POST /auth/logout` | Revokes this token |
| `GET /me` · `PATCH /me` · `DELETE /me` | The current account, changing the name, avatar or gender `{name, avatar, gender}`, and deleting it along with its portfolio |
| `PUT /me/photo` · `DELETE /me/photo` | Profile photo `{data}` in base64 (JPEG/PNG/WebP, under 300KB) |
| `POST /me/password` | `{current, next}`, and it logs out the other devices |
| `GET /portfolio` · `PUT /portfolio` | The user's portfolio on the server `{holdings}` |
| `GET /admin` | The admin panel (a web page) |
| `GET /api/admin/overview` · `/api/admin/users` | The panel numbers and the users (admin only) |
| `POST /ai/agent` | `{messages, portfolio, lang}` → `{text, actions, steps}`; `lang: "en"` makes the reply English |
| `POST /ai/summary` | `{portfolio, lang}` → a summary of the market and the portfolio |
| `POST /ai/analysis` | `{portfolio, lang}` → the break-even point for each asset and ±5% and ±10% scenarios, with no forecasts and no advice |

### The assistant (agent)

Every question runs Claude with tools:

- `get_prices`, `get_price_history` and `convert`: prices, history, and conversion between any two assets. The server does the math, so the assistant does not guess numbers.
- `get_portfolio`: the user's portfolio valued at today's prices.
- `propose_add_holding`, `propose_update_holding` and `propose_remove_holding`: the assistant proposes a change to the portfolio, and the app shows it to the user to confirm or ignore. The server never changes anything on its own.

The portfolio is stored on the phone only. The app sends it with every question, and the server does not save it.

Requests to Claude include `fallbacks: "default"`: if the model refuses a question for safety reasons, the API tries a fallback model on its own. If all of them refuse, the app shows a message instead of an answer.

## Deploying to a server

See [deploy/README.md](../deploy/README.md): a VPS with Docker and Caddy, or on your machine.

## Deploying to Hostinger

Node.js runs on the **Business** and **Cloud** plans (not Premium or Single).

1. In hPanel: Websites → Add website → Node.js app, then pick this repo and the `backend` folder, or upload a zip without `node_modules`.
2. Settings: Node 20 or newer, entry file `src/index.js`, start command `npm start`.
3. In Environment variables, add `ANTHROPIC_API_KEY` yourself from hPanel. The key must never be written in the chat or the repo.
4. Open `https://your-domain/health` and check that `hasPrices` and `assistant` are both `true`.
5. Build the app against the domain:

   ```bash
   flutter build apk --dart-define=BACKEND_URL=https://your-domain
   ```

If the WebSocket does not work behind the Hostinger proxy, the app falls back on its own to polling `GET /prices`, so prices keep arriving.

The history file (`data/history.json`) may be deleted on redeploy. If we want to keep it, the next step is to move it to a MySQL database from Hostinger.
