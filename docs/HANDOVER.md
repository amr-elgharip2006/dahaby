# Dahaby: The Whole Project Explained for Handover

This file explains the project from start to finish: what was built, how each part works, and how you move between the pages. It also links each part to what the course sections taught (the [flutter-course-section-9](https://github.com/Atef-Mousa/flutter-course-section-9) repo and the ones before it). So if you are asked, you can say "this is like what we did in section X".

---

## 1. The idea in two lines

A Flutter app that shows live prices of gold, silver and currencies in Egypt. The user creates an account, records what they own in a **portfolio**, and sees its value and their profit or loss. It has a smart assistant called **Layla** who explains the numbers. It also has price alerts that arrive as notifications on the phone.

---

## 2. The big picture

```
                         ┌──────────────── Server (VPS) ─────────────────┐
┌──────────────┐  REST  │  Caddy (HTTPS)                                 │      ┌─────────────────┐
│ Flutter app  │ ─────► │    ├─ api.todix.cloud  ─► Backend (Node.js)    │ ───► │ gold-api.com    │
│(Android/Web) │ ◄───── │    │                      ├─ Prices            │ ───► │ Daleelak (Egypt)│
└──────────────┘   WS   │    │                      ├─ Accounts (SQLite) │ ───► │ open.er-api     │
        ▲               │    │                      ├─ Layla             │ ───► │ Claude API      │
        │ Notification  │    │                      └─ Notifications     │ ───► │ Firebase (FCM)  │
        └───────────────│────┼───────────────────────── Wasla ◄─────────┘      └─────────────────┘
                        │    └─ app.todix.cloud  ─► Admin panel          │
                        └────────────────────────────────────────────────┘
```

The most important decision in the project: **the app never talks to any external API directly**. Everything goes through our own server, because:

- **The keys never leave the server.** The Claude key is paid. If it were put in the app, anyone who unpacks the APK could take it. (This is the same idea as section 9, where it said "Never write an API key inside your Dart code". We go one step further: the key is not in the app at all, not even at build time.)
- **One request to each source, no matter how many users there are.** So we do not go over the limits of the free APIs.
- **If a source goes down or changes**, we only change the server. We do not need to release a new version of the app.

---

## 3. The folders

```
dahaby/
├── app/                 The Flutter app
│   ├── lib/
│   │   ├── main.dart    Starting point: sets everything up and runs the app
│   │   ├── config.dart  The server address
│   │   ├── data/        Everything that talks to the server or to storage (Dio, WebSocket, SQLite, shared_preferences)
│   │   ├── logic/       The Cubits: the state of each part
│   │   └── ui/          The screens and widgets
│   └── test/            App tests
├── backend/             The server (Node.js + Express)
│   ├── src/             The code
│   ├── admin/           The admin panel (a single HTML page)
│   ├── docs/            The API documentation page
│   └── test/            Server tests
├── deploy/              Docker Compose and Caddy for deploying to the server
└── docs/                The plan, deployment, the logo, and this file
```

It is exactly the same structure as the section 9 repo, with slightly different names:

| Section 9 | Dahaby | Role |
|---|---|---|
| `data/openrouter_repo.dart` | `data/*_repository.dart` | All talking to the API (Dio) |
| `models/` | `data/price_snapshot.dart`, `portfolio.dart`, ... | The data: `fromJson` and `toJson` |
| `providers/providers.dart` | `logic/*_cubit.dart` | The state |
| `pages/` | `ui/` | The screens |
| `router.dart` | `router.dart` (go_router) + `ui/home_shell.dart` | Navigation |

The rule is the same: **screens never touch Dio**. The screen talks to the Cubit. The Cubit talks to the Repository. The Repository talks to the server.

```
UI (ui/)  ──context.watch/read──▶  Cubit (logic/)  ──calls──▶  Repository (data/)  ──Dio──▶  Server
    ▲                                  │
    └──────────── rebuild ─────────────┘
```

---

## 4. The app

### 4.1 State management: Bloc/Cubit (not Riverpod)

The course taught **Riverpod** in sections 8 and 9. We used **flutter_bloc** (a type called Cubit). The idea is the same: the state is stored outside the screen, and the screen rebuilds when it changes. This table translates between the two, in case you are asked:

| Riverpod (the course) | Cubit (Dahaby) | Our example |
|---|---|---|
| `ProviderScope` in `main.dart` | `MultiBlocProvider` in `main.dart` | `main.dart` |
| `Provider` (something fixed, like Dio) | `RepositoryProvider` | `PriceRepository`, `AssistantRepository`, `PushRepository` |
| `Notifier` (simple state that changes) | `Cubit<State>` | `SettingsCubit` (theme), `LocaleCubit` (language) |
| `AsyncNotifier` (async state that changes) | `Cubit` with `loading` and `error` in the state | `AssistantCubit` (the chat with Layla), `AuthCubit` |
| `state = AsyncData(...)` | `emit(state.copyWith(...))` | In all the Cubits |
| `ref.watch(provider)` in `build` | `context.watch<XCubit>()` or `BlocBuilder` | The screens |
| `ref.read(provider.notifier).method()` in `onPressed` | `context.read<XCubit>().method()` | The buttons |
| `ref.watch` inside another provider's `build()` | A Cubit listens to another Cubit's stream | `PortfolioCubit` loads the portfolio of the logged-in account |

Why Cubit? Because it keeps the state in its own class (`PricesState`, `ChatEntry`, ...), and it is easy to test without a screen. The tests in `app/test/` test the Cubits directly.

**Our Cubits** (`app/lib/logic/`):

| The Cubit | What it holds |
|---|---|
| `PricesCubit` | The latest prices. It opens a WebSocket with the server. If the connection drops, it retries by itself (from 2 to 30 seconds). It shows the last saved prices if there is no internet. |
| `SparkCubit` | The small lines next to each row in the Market (last 30 days). |
| `HistoryCubit` | The chart: one asset and one period (week, month, year, all). |
| `PortfolioCubit` | The portfolio. Any change is saved on the phone right away and sent to the server. |
| `AuthCubit` | Who is logged in. When the app opens, it checks if there is a saved token. |
| `AssistantCubit` | The chat with Layla: the messages, the loading state, the error, and the suggestions. |
| `SettingsCubit` and `LocaleCubit` | The theme (light/dark) and the language (Arabic/English). |

### 4.2 Pages and navigation

**When the app opens** (`main.dart`):

1. It opens `SharedPreferences` (token, theme and language) and reads the device name.
2. It opens SQLite (a copy of the data on the phone).
3. It creates the Repositories and the Cubits and runs `DahabyApp`.
4. It creates the router (`buildRouter` in `router.dart`). The app starts at `/splash`. The guard decides: if an account is logged in → `/` (`HomeShell`). If not → `/login` (`AuthScreen`).

**`HomeShell`** is the main screen: 5 tabs at the bottom in a glass bar (Apple's Liquid Glass look):

| Tab | Screen | What it has |
|---|---|---|
| Market | `market_screen.dart` | Two big cards for 21K gold and the dollar, the global ounce price, and a table of all assets with a filter (gold/silver/currencies) and a small line for each asset. At the top: a moving price ticker. |
| Chart | `asset_screen.dart` (`ChartScreen`) | A chart (fl_chart) for any asset and any period, and the pound's history since 2016. |
| Converter | `converter_screen.dart` | Converts from any currency or metal to any other one. |
| Portfolio | `portfolio_screen.dart` | What you own, its value today, your profit or loss, and an "Analyze my portfolio" button with Layla. |
| Calculator | `calculator_screen.dart` | "I have an amount" (gives its value) or "I have money" (gives how many grams you can buy), with the making charge per gram, and how much you get if you sell. |

The tabs are built with `IndexedStack`: the five screens stay alive together, and only the visible tab changes. So if you type something in the Converter, go to the Market and come back, you will find it as it was.

**Navigation with go_router** (`lib/router.dart`). Each page has an address:

| Address | Page |
|---|---|
| `/splash` | We wait while we check the saved token |
| `/login` | Login and new account |
| `/` | `HomeShell` (the five tabs) |
| `/asset/:id` | A single asset page, for example `/asset/gold21` |
| `/settings` | Settings |

- **Passing data:** a tap on an asset in the Market → `context.push('/asset/gold21')`. The route reads the id with `state.pathParameters['id']`, creates a `HistoryCubit` for that asset, and opens `AssetScreen(assetId: id)`.
- **The route guard:** the `guard()` function, used by `redirect`:
  - Still checking the token → `/splash`.
  - Not logged in → `/login`, whatever page was requested.
  - Logged in and on `/login` → `/`.
  - `refreshListenable` listens to `AuthCubit`, so the guard runs again by itself as soon as someone logs in or out.
  - If you open a link (`/asset/gold21`) while the app is still checking the token, it is saved in `?from=` and opened after the check.
- **`push` and `go`:** `context.push` puts the page on top of the previous one (you can go back). `context.go` goes to an address and rebuilds the stack. On logout we do `context.go('/')`.
- Things that slide up from the bottom (`showModalBottomSheet`): adding to the portfolio, choosing a currency, alerts, and the Layla chat.
- A tap on a notification → `router.push('/asset/…')` from `PushOpener` in `main.dart`.
- `appNavigatorKey` is the router's `navigatorKey`, so the Layla chat can open on top of any page.

**Layla** is a floating button with her picture above the tabs. It opens the chat from any tab (`assistant_panel.dart`).

**Arabic and English:** every text is written twice: `context.t('<Arabic text>', 'Market')` (in `ui/l10n.dart`). The direction (right-to-left or left-to-right) flips by itself with the language.

### 4.3 Talking to the server: Dio and WebSocket

The same as in sections 6, 7 and 9:

- **`data/api.dart`**: creates one `Dio` with `BaseOptions` (the address and the timeout). It has an **Interceptor** that adds `Authorization: Bearer <token>` and the device name (`X-Device`) to every request. This is like `headers` in `BaseOptions` in section 9. But the token changes after login, so we add it at request time.
- **`price_repository.dart`**: GET for prices and history, and a **WebSocket** (`/ws`) so the price arrives by itself as soon as it changes, with no refresh.
- **`auth_repository.dart`**: POST for sign-up and login, PATCH for the profile, PUT for the picture.
- **`assistant_repository.dart`**: POST to `/ai/agent`. The timeout is long (150 seconds) because Layla runs tools before she replies. Same idea as the long `receiveTimeout` in section 9.
- **Errors:** a `DioException` is turned into a clear Arabic message (like the 401/402/429 table in section 9). For example, 401 = "Log in again", 429 = "Wait a little".

All requests are documented at https://api.todix.cloud (with ready Dart examples).

### 4.4 Storage on the phone

| What | Where | Why |
|---|---|---|
| Token, theme, language | **shared_preferences** (`PrefsTokenStore` in `data/api.dart`, `PrefsSettingsStore` in `logic/settings_cubit.dart`) | Small things (key/value), like section 6. They stay after you close and reopen the app. |
| Portfolio, profile, latest prices, price archive | **SQLite** (`sqflite`) in `data/local_db.dart`, file `dahaby.db` | A copy of the server data. The app opens and works even without internet, and syncs when the internet comes back. |

`SyncedPortfolioStore` saves the portfolio on the phone first, then sends it to the server. If there is no internet, it waits until it comes back.

### 4.5 Layla (the smart assistant)

1. The user writes a question → `AssistantCubit` sends **the whole conversation** to the server. Same idea as section 9: "the AI has no memory".
2. The server runs Claude with **tools**: prices, history (up to 10 years), the portfolio, the break-even point, conversion, and web search for news.
3. Claude picks the tools it needs. The server runs them and returns the result, until Claude writes the reply.
4. The reply comes back with:
   - `text`: the reply.
   - `steps`: the tools she used. They show above the reply ("Checked the prices", "Searched the news"...).
   - `suggestions`: Layla's own suggestions ("Shall I calculate the break-even point for you?").
   - `actions`: changes to the portfolio. **They do not run by themselves.** They show as a button, and the user is the one who confirms.
5. Layla only explains the numbers. She never says "buy" or "sell".

### 4.6 Notifications

With the **Wasla** library (`wasla`), which is yours (TodiDigitalServices/wasla):

1. The app asks for notification permission and gets a token from Firebase.
2. It sends it to the server: `PUT /me/devices`.
3. The server sends a notification when:
   - A price alert is triggered (the user set an alert like "if gold goes above 6000"). The server checks with every price update.
   - The admin sends a notification to a specific person or to everyone.
4. If the app is closed, Android shows it by itself. If it is open, the app shows it as a card at the top of the screen (`_PushBanner` in `main.dart`).
5. A tap on the notification opens the asset page.

---

## 5. The server (Backend)

Node.js + Express. Each file has one job (`backend/src/`):

| File | What it does |
|---|---|
| `index.js` | Starts everything and reads the settings from environment variables. |
| `app.js` | All the endpoints (REST) and the WebSocket. |
| `prices.js` | Gets the prices: global ones from gold-api every few seconds, Egyptian ones from Daleelak every 5 minutes, and official currency rates every day. When a price changes, it sends it to every open app. |
| `history.js` | Daily price history (collected every day). |
| `long-history.js` | Weekly official/global history since March 2024. |
| `accounts.js` | Accounts (SQLite): sign-up, login, sessions, profile, portfolio, and the devices each account is logged in from. The password is stored as a hash (scrypt), and only the token's fingerprint is stored. |
| `agent.js` | Layla: the system prompt, the tools, and running Claude. |
| `push.js` | Notifications and price alerts (through Wasla). |
| `portfolio.js` | Validates the portfolio and calculates its value. |
| `rate-limiter.js` | Blocks too many requests: 20 login attempts every 15 minutes, and 20 questions to Layla per hour. |

**A note about currency prices:** for currencies we take the **banks' reference price** (benchmark), not the "best price". The reason: the best buy price and the best sell price can come from two different banks, so they look reversed.

**Security:**
- The keys (Claude and Firebase) are in a `.env` file on the server only, not in the repo.
- The admin panel only works for the emails in `ADMIN_EMAILS`.
- Errors coming from Claude are not sent to the app as they are.

### The admin panel (https://app.todix.cloud)

A single HTML page (`backend/admin/index.html`) that talks to the same API. It has:
- The number of users and the status of the services (prices, Layla, notifications).
- Each user: their portfolio, their alerts, and the phones they are logged in from.
- Suspending or deleting an account.
- Sending a notification to one person or to everyone, with a log of the notifications that were sent.

---

## 6. Deploying to the server

- The server: a VPS on Hostinger (`201.58.240.191`), and the code is in `/opt/dahaby`.
- **Docker Compose** (`deploy/docker-compose.yml`) runs two things:
  - `backend`: our server.
  - `caddy`: sets up HTTPS by itself, and routes traffic: `api.todix.cloud` for the API and the docs, and `app.todix.cloud` for the admin panel.
- The data (accounts and history) is in a volume called `/data`, so it is not lost when we rebuild.

We deploy a new version like this:

```bash
ssh root@201.58.240.191 'cd /opt/dahaby && git pull && cd deploy && docker compose up -d --build backend'
```

The details are in `docs/DEPLOY.md`.

---

## 7. Running it on your machine

```bash
# The server
cd backend && npm install && npm start          # on localhost:8080

# The app against the real server
cd app && flutter run --dart-define=BACKEND_URL=https://api.todix.cloud

# APK
cd app && flutter build apk --release --dart-define=BACKEND_URL=https://api.todix.cloud
```

`BACKEND_URL` is read at build time with `String.fromEnvironment`, like `OPENROUTER_API_KEY` in section 9.

## 8. Tests

```bash
cd backend && npm test       # 35 tests: prices, accounts, Layla, notifications...
cd app && flutter test       # 53 tests: the Cubits, the portfolio, storage...
```

---

## 9. Expected questions

**Why don't you call Claude from the app directly?**
Because of the key. Anything inside the APK can be unpacked. The key is only on the server, and the app talks to the server with the user's token.

**How do prices update without a refresh?**
WebSocket. The app opens one connection to `/ws`, and the server sends the prices as soon as they change. If the connection drops, `PricesCubit` retries by itself. Meanwhile, it shows the last saved prices with a "No internet" sign at the top.

**What if there is no internet?**
The latest prices, the portfolio and the profile are saved in SQLite on the phone, so the app opens and shows them. Changes wait until the internet comes back.

**Cubit or Riverpod?**
Both solve the same problem (see the table in 4.1). `Cubit` ≈ `Notifier`, `emit` ≈ `state =`, and `context.watch` ≈ `ref.watch`.

**Can Layla change the portfolio by herself?**
No. Any change comes back as a "suggestion", and the user taps "Confirm" for it to run.

**How does a notification arrive when the app is closed?**
Firebase Cloud Messaging through Wasla. The server sends to the phone's token, and Android shows it even if the app is closed.
