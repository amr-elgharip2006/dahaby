# Dahaby — دهبي

<p align="center">
  <img src="app/assets/icon/icon.png" width="96" alt="Dahaby icon">
</p>

**دهبي بورصة الدهب والعملات في جيبك.** تطبيق Flutter بيعرض أسعار الدهب والفضة والعملات في مصر لحظة بلحظة. فيه محفظة بتحسب قيمة اللي عندك بالجنيه، وتنبيهات لما السعر يوصل رقم معين، ومساعدة ذكية اسمها **ليلى** بتشرح الأرقام.

**Dahaby is the gold and currency market in your pocket.** A Flutter app with live Egyptian gold, silver and currency prices. It has a portfolio that values what you own in EGP, price alerts, and an AI assistant, Layla, that explains the numbers.

- **APK:** [Releases](https://github.com/amr-elgharip2006/dahaby/releases/latest)
- **الـ API:** https://api.todix.cloud (التوثيق على نفس الرابط)
- **شرح المشروع كله للتسليم:** [docs/HANDOVER.md](docs/HANDOVER.md)

## Screenshots

| الدخول | السوق | صفحة الأصل | الرسم |
|---|---|---|---|
| <img src="docs/screenshots/login.png" width="200"> | <img src="docs/screenshots/market.png" width="200"> | <img src="docs/screenshots/asset.png" width="200"> | <img src="docs/screenshots/chart.png" width="200"> |

| التحويل | محفظتي | الحاسبة | الإعدادات |
|---|---|---|---|
| <img src="docs/screenshots/converter.png" width="200"> | <img src="docs/screenshots/portfolio.png" width="200"> | <img src="docs/screenshots/calculator.png" width="200"> | <img src="docs/screenshots/settings.png" width="200"> |

## Features

- **السوق:** دهب 24 / 21 / 18، الجنيه الدهب، فضة 999 / 925، و13 عملة، بسعر الشراء والبيع. الأسعار بتتحدث لوحدها على WebSocket.
- **صفحة الأصل:** السعر ورسم بياني لأسبوع، أو شهر، أو 3 شهور، أو سنة، أو كل البيانات. وفيها أعلى وأقل سعر والمتوسط.
- **التحويل:** بين الجنيه وأي عملة، بسعر البنك أو السعر الرسمي.
- **محفظتي:** تضيف دهب أو فضة أو عملات، والتطبيق يحسب القيمة دلوقتي والمكسب أو الخسارة. المحفظة محفوظة على الحساب، ونسخة منها على الموبايل عشان تفتح من غير نت.
- **الحاسبة:** معاك كمية، تعرف قيمتها. معاك فلوس، تعرف تجيب بيها كام جرام، مع المصنعية.
- **التنبيهات:** إشعار لما سعر يعدّي رقم إنت حدّدته.
- **ليلى (AI):** بتجيب الأسعار والتاريخ بنفسها وتحسب. لو حاجة مش موجودة عندنا بتدوّر عليها على النت. ولو اقترحت تعديل على المحفظة، إنت اللي بتأكده.
- عربي وإنجليزي، وضع فاتح وداكن.

## Course requirements → where they are

| المطلوب | فين في الكود |
|---|---|
| 3–4 شاشات أو أكتر | الدخول، الخمس تابات، صفحة الأصل، الإعدادات |
| **go_router** | [`app/lib/router.dart`](app/lib/router.dart): `/login`، `/`، `/asset/:id`، `/settings` |
| تمرير داتا بين الشاشات | من السوق لصفحة الأصل: الـ id في العنوان (`/asset/gold21`) وبيتقري بـ `state.pathParameters['id']` |
| Route guard بالـ `redirect` | `guard()` في `router.dart`: مفيش دخول لأي صفحة من غير تسجيل دخول، وبيرجع يتشغّل كل ما حالة الدخول تتغير (`refreshListenable`) |
| Row / Column / Stack / ListView.builder / GridView | `ListView.builder` في شات ليلى (`assistant_panel.dart`) وشريط الأسعار (`ticker_tape.dart`)، و`GridView` لأرقام صفحة الأصل (`asset_screen.dart`)، و`Stack` للزرار العايم فوق الصفحات |
| Form + TextFormField + `GlobalKey<FormState>` | `auth_screen.dart` (الدخول وحساب جديد)، و`portfolio_screen.dart` (إضافة أصل)، ورسايل غلط واضحة |
| **dio** مع API حقيقي | `app/lib/data/api.dart` و`*_repository.dart`، والـ API هو سيرفرنا |
| Models فيها `fromJson` | `price_snapshot.dart`، `history_point.dart`، `portfolio.dart`، `auth_repository.dart`… |
| الـ API في service منفصل | الـ repositories في `lib/data/`، والشاشات بتاخد الداتا من الـ Cubits بس |
| loading / error / empty | السوق، والرسم، والمحفظة الفاضية، وليلى |
| `DioException` برسايل حسب نوع الغلط | `_messageFor` في `auth_repository.dart` و`assistant_repository.dart`: "مفيش نت" غير "غلط في السيرفر" |
| زرار Retry | "حاول تاني" في السوق وصفحة الأصل |
| **shared_preferences** | `PrefsTokenStore` (التوكن)، و`PrefsSettingsStore` (الثيم واللغة)، وكاش الويب. الداتا دي بتفضل موجودة بعد ما تقفل التطبيق وتفتحه |
| ThemeData | `app/lib/ui/theme.dart`: الألوان والخطوط للوضع الفاتح والداكن |
| `Image.asset` | صور الحسابات (`assets/avatars/`) وصورة ليلى (`assets/assistant/`)، ومتسجلين في `pubspec.yaml` |

## State management: why Cubit (flutter_bloc)

اخترنا **Cubit** من `flutter_bloc` بدل Riverpod. السببين:

1. **التطبيق لايف.** الأسعار جاية من WebSocket كل شوية، والـ Cubit في الأصل `Stream` من الـ states. كل `emit()` بتعمل state جديدة، والشاشات اللي بتسمعها بتترسم من جديد.
2. **الداتا ماشية في اتجاه واحد، وسهل تختبرها.** الشاشة ما بتعرفش Dio ولا SQLite. بتنادي method في الـ Cubit، والـ Cubit يكلّم الـ Repository ويعمل `emit`. وبـ `bloc_test` بنختبر الـ states بالترتيب من غير ما نشغّل أي شاشة.

```
Server ⇄ Repository (dio / WebSocket / SQLite / shared_preferences)
              ↓
           Cubit  ── emit(state) ──▶  BlocBuilder / context.watch  ──▶  UI
              ▲                                                        │
              └──────────── context.read<XCubit>().action() ◀─────────┘
```

| Riverpod | Cubit (عندنا) |
|---|---|
| `Provider` لـ service | `RepositoryProvider` |
| `NotifierProvider` + `Notifier` | `BlocProvider` + `Cubit` |
| `state = …` | `emit(…)` |
| `ConsumerWidget` + `ref.watch` | `BlocBuilder` / `context.watch` |
| `ref.read(…).method()` | `context.read<XCubit>().method()` |
| `ref.listen` | `BlocListener` |

الـ Cubits: `PricesCubit` (الأسعار اللايف)، `SparkCubit` (الرسوم الصغيرة)، `HistoryCubit` (التاريخ)، `PortfolioCubit`، `AssistantCubit` (ليلى)، `AuthCubit`، `SettingsCubit` (الثيم)، `LocaleCubit` (اللغة).

`StatelessWidget` و`StatefulWidget` لسه ليهم مكان. أي حاجة تخص الشاشة بس، زي `TextEditingController` في الفورم أو أنيميشن أو التاب المفتوح، بتفضل في `State` الشاشة نفسها، لأنها مش state بتاعة التطبيق كله.

## Folder structure

```
app/lib/
  main.dart          # بيفتح التخزين وبيبني الـ providers والراوتر
  router.dart        # go_router: الصفحات والـ guard
  config.dart        # عنوان السيرفر (--dart-define)
  data/              # models + services: dio, WebSocket, SQLite, shared_preferences
  logic/             # Cubits (state management)
  ui/                # الشاشات والـ widgets والثيم
backend/             # سيرفر Node.js: الأسعار، الحسابات، ليلى (Claude)، الإشعارات
deploy/              # Docker + Caddy للسيرفر
docs/                # الشرح والصور
```

## Packages

| Package | ليه |
|---|---|
| `go_router` | التنقل والـ route guard |
| `dio` | الاتصال بالـ API |
| `shared_preferences` | التوكن والثيم واللغة |
| `sqflite` | نسخة من المحفظة والأسعار على الموبايل عشان تفتح من غير نت |
| `flutter_bloc`, `equatable` | الـ state management |
| `web_socket_channel` | الأسعار اللايف |
| `fl_chart` | الرسم البياني |
| `intl`, `flutter_localizations` | الأرقام والتواريخ، وعربي وإنجليزي |
| `wasla` | الإشعارات (Firebase) |
| `image_picker` | صورة الحساب |
| `lucide_icons_flutter`, `country_flags` | الأيقونات والأعلام |
| `device_info_plus` | اسم الموبايل في لوحة الأدمن |
| `url_launcher` | فتح اللينكات |
| `bloc_test`, `mocktail`, `sqflite_common_ffi` | الاختبارات |

## Run it

```bash
cd app
flutter pub get
flutter run --dart-define=BACKEND_URL=https://api.todix.cloud
```

بناء الـ APK:

```bash
flutter build apk --release --dart-define=BACKEND_URL=https://api.todix.cloud
```

الاختبارات: `flutter test` في `app/`، و`npm test` في `backend/`.

السيرفر: [backend/README.md](backend/README.md). الرفع على الـ VPS: [docs/HANDOVER.md](docs/HANDOVER.md).

## Architecture

التطبيق بيكلم سيرفرنا بس، والسيرفر هو اللي بيكلم مصادر الأسعار وClaude. كده مفتاح Claude عمره ما بيطلع بره السيرفر.

```
Flutter app  ⇄  Backend (Node.js, api.todix.cloud)  →  gold-api.com / Daleelak / open.er-api / Claude API
```

**ملحوظة:** الأسعار استرشادية، والتطبيق مش نصيحة استثمارية.

## License

[MIT](LICENSE)
