# Dahaby

<p align="center">
  <img src="app/assets/icon/icon_round.png" width="96" alt="Dahaby icon">
</p>

**Dahaby is the gold and currency market in your pocket.** A Flutter app with live Egyptian gold, silver and currency prices. It has a portfolio that values what you own in EGP, price alerts, and an AI assistant, Layla, who explains the numbers.

- **APK:** [Releases](https://github.com/amr-elgharip2006/dahaby/releases/latest)
- **API:** https://api.todix.cloud (the docs are at the same address)

## Screenshots

| Sign in | Market | Asset page | Chart |
|---|---|---|---|
| <img src="screenshots/login.png" width="200"> | <img src="screenshots/market.png" width="200"> | <img src="screenshots/asset.png" width="200"> | <img src="screenshots/chart.png" width="200"> |

| Converter | Portfolio | Calculator | Settings |
|---|---|---|---|
| <img src="screenshots/converter.png" width="200"> | <img src="screenshots/portfolio.png" width="200"> | <img src="screenshots/calculator.png" width="200"> | <img src="screenshots/settings.png" width="200"> |

## Features

- **Market:** gold 24 / 21 / 18, the gold pound, silver 999 / 925 and 13 currencies, with buy and sell prices. Prices update by themselves over a WebSocket.
- **Asset page:** the price and a chart for a week, a month, 3 months, a year or all data, with the high, low and average.
- **Converter:** between the pound and any currency, at the bank rate or the official rate.
- **Portfolio:** add gold, silver or currencies; the app shows what they are worth now and the profit or loss. The portfolio is saved to the account, with a copy on the phone so it opens offline.
- **Calculator:** have an amount, see its value; have money, see how many grams it buys, with the making charge.
- **Alerts:** a notification when a price crosses a number you set.
- **Layla (AI):** fetches prices and history herself and does the math. What the app doesn't have, she searches the web for. Any change she suggests to the portfolio waits for your confirmation.
- Arabic and English, light and dark mode.

## Course requirements: where they are

| Requirement | Where in the code |
|---|---|
| 3–4+ screens | Sign in, the five tabs, the asset page, settings |
| **go_router** | [`app/lib/router.dart`](app/lib/router.dart): `/login`, `/`, `/asset/:id`, `/settings` |
| Passing data between screens | Market → asset page: the id is in the address (`/asset/gold21`) and read with `state.pathParameters['id']` |
| Route guard with `redirect` | `guard()` in `router.dart`: no page opens before signing in; it runs again whenever the sign-in state changes (`refreshListenable`) |
| Row / Column / Stack / ListView.builder / GridView | `ListView.builder` in Layla's chat (`assistant_panel.dart`) and the price ticker (`ticker_tape.dart`), `GridView` for the asset page figures (`asset_screen.dart`), `Stack` for the floating button over the pages |
| Form + TextFormField + `GlobalKey<FormState>` | `auth_screen.dart` (sign in and sign up) and `portfolio_screen.dart` (add a holding), with clear error messages |
| **dio** with a real API | `app/lib/data/api.dart` and the `*_repository.dart` files; the API is our own server |
| Models with `fromJson` | `price_snapshot.dart`, `history_point.dart`, `portfolio.dart`, `auth_repository.dart`… |
| API calls in a separate service | The repositories in `lib/data/`; screens only get data through the Cubits |
| loading / error / empty | Market, chart, empty portfolio, Layla |
| `DioException` with a message per error type | `_messageFor` in `auth_repository.dart` and `assistant_repository.dart`: "no internet" is different from "server error" |
| Retry button | "Try again" on the market and the asset page |
| **shared_preferences** | `PrefsTokenStore` (the token), `PrefsSettingsStore` (theme and language) and the web build's cache; still there after the app is closed and reopened |
| ThemeData | `app/lib/ui/theme.dart`: colors and text styles for light and dark |
| `Image.asset` | Account pictures (`assets/avatars/`) and Layla's picture (`assets/assistant/`), registered in `pubspec.yaml` |

## State management: why Cubit (flutter_bloc)

We chose **Cubit** from `flutter_bloc` instead of Riverpod, for two reasons:

1. **The app is live.** Prices arrive over a WebSocket all the time, and a Cubit is a `Stream` of states: every `emit()` makes a new state, and the screens listening to it rebuild.
2. **Data flows one way and is easy to test.** A screen knows nothing about Dio or SQLite. It calls a method on the Cubit; the Cubit talks to the Repository and calls `emit`. With `bloc_test` we check the states in order without running any screen.

```
Server ⇄ Repository (dio / WebSocket / SQLite / shared_preferences)
              ↓
           Cubit  ── emit(state) ──▶  BlocBuilder / context.watch  ──▶  UI
              ▲                                                        │
              └──────────── context.read<XCubit>().action() ◀─────────┘
```

| Riverpod | Cubit (ours) |
|---|---|
| `Provider` for a service | `RepositoryProvider` |
| `NotifierProvider` + `Notifier` | `BlocProvider` + `Cubit` |
| `state = …` | `emit(…)` |
| `ConsumerWidget` + `ref.watch` | `BlocBuilder` / `context.watch` |
| `ref.read(…).method()` | `context.read<XCubit>().method()` |
| `ref.listen` | `BlocListener` |

The Cubits: `PricesCubit` (live prices), `SparkCubit` (small charts), `HistoryCubit` (history), `PortfolioCubit`, `AssistantCubit` (Layla), `AuthCubit`, `SettingsCubit` (theme), `LocaleCubit` (language).

`StatelessWidget` and `StatefulWidget` still have their place: anything that belongs to one screen only, like a form's `TextEditingController`, an animation or the open tab, stays in that screen's `State`, because it is not app state.

## Folder structure

```
app/lib/
  main.dart          # opens storage, builds the providers and the router
  router.dart        # go_router: the pages and the guard
  config.dart        # the server address (--dart-define)
  data/              # models + services: dio, WebSocket, SQLite, shared_preferences
  logic/             # Cubits (state management)
  ui/                # screens, widgets and the theme
backend/             # Node.js server: prices, accounts, Layla (Claude), notifications
deploy/              # Docker + Caddy for the server
screenshots/         # screenshots for this README
```

## Packages

### Wasla (notifications)

[**Wasla**](https://github.com/TodiDigitalServices/wasla) sends the push notifications: price alerts and messages from the admin, through Firebase (and Huawei push). It has two parts:

- In the app: [`wasla`](https://pub.dev/packages/wasla) registers the phone and opens the right page when a notification is tapped.
- On the server: [`@todiai/wasla`](https://www.npmjs.com/package/@todiai/wasla) sends the notifications.

### The app (Flutter)

| Package | Why |
|---|---|
| [`go_router`](https://pub.dev/packages/go_router) | Navigation and the route guard |
| [`dio`](https://pub.dev/packages/dio) | Talking to the API |
| [`shared_preferences`](https://pub.dev/packages/shared_preferences) | Token, theme and language |
| [`sqflite`](https://pub.dev/packages/sqflite), [`path`](https://pub.dev/packages/path) | A copy of the portfolio and prices on the phone, so it opens offline |
| [`flutter_bloc`](https://pub.dev/packages/flutter_bloc), [`equatable`](https://pub.dev/packages/equatable) | State management |
| [`web_socket_channel`](https://pub.dev/packages/web_socket_channel) | Live prices |
| [`fl_chart`](https://pub.dev/packages/fl_chart) | Charts |
| [`intl`](https://pub.dev/packages/intl), `flutter_localizations` | Numbers and dates, Arabic and English |
| [`wasla`](https://pub.dev/packages/wasla) | Notifications |
| [`image_picker`](https://pub.dev/packages/image_picker) | Account picture |
| [`lucide_icons_flutter`](https://pub.dev/packages/lucide_icons_flutter), [`country_flags`](https://pub.dev/packages/country_flags) | Icons and flags |
| [`device_info_plus`](https://pub.dev/packages/device_info_plus) | The phone's name in the admin dashboard |
| [`package_info_plus`](https://pub.dev/packages/package_info_plus) | The app version in settings |
| [`url_launcher`](https://pub.dev/packages/url_launcher) | Opening links |
| [`bloc_test`](https://pub.dev/packages/bloc_test), [`mocktail`](https://pub.dev/packages/mocktail), [`sqflite_common_ffi`](https://pub.dev/packages/sqflite_common_ffi) | Tests |
| [`flutter_launcher_icons`](https://pub.dev/packages/flutter_launcher_icons) | The app icon |

### The server (Node.js)

| Package | Why |
|---|---|
| [`@anthropic-ai/sdk`](https://www.npmjs.com/package/@anthropic-ai/sdk) | Layla: talking to Claude |
| [`@todiai/wasla`](https://www.npmjs.com/package/@todiai/wasla) | Sending notifications |
| [`express`](https://www.npmjs.com/package/express) | The API |
| [`ws`](https://www.npmjs.com/package/ws) | Live prices over WebSocket |
| [`zod`](https://www.npmjs.com/package/zod) | Checking the data each request sends |

### Data sources

| Source | What |
|---|---|
| [gold-api.com](https://gold-api.com) | World gold and silver prices |
| [open.er-api.com](https://www.exchangerate-api.com/docs/free) | Exchange rates |
| Daleelak | Egyptian market gold prices |
| [Claude API](https://docs.claude.com) | Layla |

## Run it

```bash
cd app
flutter pub get
flutter run --dart-define=BACKEND_URL=https://api.todix.cloud
```

Build the APK:

```bash
flutter build apk --release --split-per-abi --dart-define=BACKEND_URL=https://api.todix.cloud
```

Tests: `flutter test` in `app/`, and `npm test` in `backend/`.

The server: [backend/README.md](backend/README.md). Deploying to the VPS: [deploy/README.md](deploy/README.md).

## Architecture

The app talks only to our server, and the server talks to the price sources and to Claude. That way the Claude key never leaves the server.

```
Flutter app  ⇄  Backend (Node.js, api.todix.cloud)  →  gold-api.com / Daleelak / open.er-api / Claude API
```

**Note:** prices are for guidance only, and the app is not investment advice.

## License

[MIT](LICENSE)
