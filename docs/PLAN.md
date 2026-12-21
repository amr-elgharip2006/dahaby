# Dahaby Project Plan

Last updated: 21 November 2026

This file holds everything we have agreed on so far: the idea, the architecture, the APIs, the features, and the order of work. The code has not started yet.

## 1. The idea

A mobile app (Flutter) for the Mobile Development course. The user follows the price of gold, silver and the dollar in real time. They record what they own and see its value in Egyptian pounds and their profit or loss. A smart assistant explains the numbers to them.

## 2. Architecture

The app never calls an external API directly. Everything goes through our own server.

```
┌──────────────┐  WebSocket (live prices)   ┌──────────────┐      ┌─────────────────┐
│              │ ◄───────────────────────── │              │ ───► │ gold-api.com    │
│ Flutter app  │                            │   Our        │ ───► │ Daleelak        │
│              │ ──── REST (history, AI) ─► │   Backend    │ ───► │ Claude API      │
└──────────────┘                            └──────────────┘      └─────────────────┘
```

Why a server in the middle:

- **The keys never leave the server.** The Claude key is paid. If it were in the app, anyone who unpacks the APK could take it.
- **Updates arrive on their own.** The server polls the sources. When a price changes, it sends it to every open app. The user never has to refresh.
- **One request to each source, no matter how many users**, so we stay within the free API limits.
- **If a source goes down or changes**, we only fix the server. We do not need to ship a new app version.

## 3. Data sources

| Source | What it returns | Update rate | Key? |
|---|---|---|---|
| `api.gold-api.com/price/XAU` and `/XAG` | Gold and silver price per ounce in dollars (global) | Every few seconds | No |
| `getdaleelak.com/api/v1/feed.json` | Egyptian market price in pounds: gold 24/21/18, the gold pound coin, silver, dollar, buy and sell, and 30 days of history | About once an hour | No |
| `open.er-api.com/v6/latest/USD` | Official dollar rate (backup) | Once a day | No |
| Claude API | The smart assistant | — | Yes, paid, on the server only |

Daleelak limits: about 1000 requests a day from the same address. They say one request every 5 minutes is enough.

### Live price

The main price shown is the **global price**. It updates every minute or faster:

```
24K gram in pounds = (ounce price in dollars ÷ 31.1035) × dollar rate
21K = 24K × 0.875
18K = 24K × 0.75
```

The server asks gold-api.com every few seconds. If the price changed, it sends it on the WebSocket.

### Egyptian price

The jewelers' price in Egypt is higher than the global price (on 21 November: local 21K was 5450 buy / 5442 sell, and global was 5358). We fetch it from Daleelak every 5 minutes and show it next to the global price as a reference.

### History

- The last 30 days at the Egyptian market price: saved in `docs/price_history_seed.json`. They also come with every request to Daleelak.
- Older than that: gold-api.com has global history, but it needs a free key with sign-up. Not done yet.
- The server will store prices from the day it starts running, so the history will grow over time.

## 4. The Backend

A simple server. It is responsible for:

1. Pulling prices from the sources and storing the latest value.
2. Broadcasting prices to the app on a WebSocket as soon as they change.
3. `GET /prices` latest prices (for the first launch, and if the WebSocket is not working).
4. `GET /history` price history for the chart.
5. `POST /ai/summary` and `POST /ai/chat` call Claude with the key on the server.
6. A per-user request limit on the AI routes, so no one can drain the balance.

The keys are in environment variables on the server, not in the repo.

## 5. The smart assistant (Claude)

- **Market summary:** a paragraph in Arabic about recent price movement and the state of the user's portfolio.
- **Ask Dahaby:** a chat that answers from the prices and the portfolio data, and explains terms (making charge, karat, ounce).

Rules:

- The assistant only explains the numbers. It never says "buy" or "sell". This is written in its instructions, and a visible notice is shown on the screen.
- Portfolio data is sent with the question and is not stored on the server.

## 6. App features

**Core**

1. Prices screen: gold 24/21/18, silver, dollar. It updates on its own and shows both the global and the Egyptian price.
2. My portfolio: total value in pounds, and profit or loss as a number and a percentage.
3. Add, edit and delete purchases (type, quantity, purchase price, date).
4. Offline mode: the last stored prices with an "outdated" mark.
5. The smart assistant: the summary and the chat.

**Extra**

6. A chart of price movement.
7. An alert when the price reaches a set number.
8. A quick calculator (grams → price).
9. Dark mode and Arabic / English.

## 7. App technologies

- `dio` for REST and `web_socket_channel` for live prices
- `hive` for local storage (the portfolio and the latest prices)
- `flutter_bloc` (Cubit) for state management
- `fl_chart` for the chart
- `flutter_local_notifications` for alerts

```
lib/
  data/    server connection and local storage
  logic/   the Cubits and the calculations
  ui/      the screens and widgets
```

## 8. Order of work

1. The Backend: pulling prices, `GET /prices`, and the WebSocket.
2. App structure, the models, and a prices screen that updates live.
3. The portfolio, purchases, and local storage.
4. Error and offline cases.
5. The AI routes on the server and the assistant screen.
6. The extras: the chart, alerts, the calculator.
7. Polishing the look and preparing the demo.

## 9. Open decisions

- **Where to host the Backend.** Decided: Hostinger. This hosting runs Node.js, not Dart, so the backend was rewritten in Node.js (December 2026). It needs a Business or Cloud plan.
- **Claude model.** Decided: `claude-opus-5-5`, and the assistant is now an agent with tools. We can change it through `CLAUDE_MODEL` without changing code.
- **The Egyptian price:** show it next to the global price as written here, or show only the global price.
- **State management:** Cubit, unless the course uses something else.
- **Delivery date and team size.**

## 10. Notices

- Prices are for guidance only, and the app is not investment advice.
- Daleelak is a small, free service and may stop. That is why the global price is the base.
