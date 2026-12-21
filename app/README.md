# Dahaby App

A Flutter app. It talks only to the backend.

## Running

Start the backend first (see `../backend/README.md`), then:

```bash
cd app
flutter pub get
flutter run --dart-define=BACKEND_URL=http://10.0.2.2:8080
```

- On the Android emulator, use `http://10.0.2.2:8080`.
- On a real phone, use the IP of the machine running the server, for example `http://192.168.1.10:8080`.
- Without `BACKEND_URL`, the app uses `http://localhost:8080`.
- If the server has `APP_KEY`, add `--dart-define=APP_KEY=...`.

## Tests

```bash
flutter analyze
flutter test
```

## Code structure

```
lib/
  config.dart   the server address
  data/         assets, prices, the portfolio, and the assistant
  logic/        the Cubits: prices, portfolio, chat
  ui/           the screens: Market, Chart, Portfolio, Calculator, and the assistant floating over every page
```

The portfolio is stored on the phone in Hive. It is sent only with assistant questions.
