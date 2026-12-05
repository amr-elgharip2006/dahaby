# Dahaby Backend

سيرفر Node.js. بيجيب أسعار الذهب والفضة والعملات من المصادر، يبعتها للتطبيق لحظياً على WebSocket، ويشغّل المساعد الذكي (agent على Claude) بالمفتاح اللي على السيرفر بس.

## التشغيل محلياً

محتاج Node.js 20 أو أحدث.

```bash
cd backend
npm install
npm start
```

السيرفر بيشتغل على `http://localhost:8080`. من غير `ANTHROPIC_API_KEY` كل حاجة بتشتغل ما عدا المساعد (بيرجع 503).

```bash
npm test
```

## الإعدادات (environment variables)

| المتغير | الافتراضي | يعني إيه |
|---|---|---|
| `ANTHROPIC_API_KEY` | — | مفتاح Claude API. مكانه السيرفر بس، أبداً مش في الريبو ولا في التطبيق |
| `CLAUDE_MODEL` | `claude-opus-5-5` | الموديل اللي المساعد بيستخدمه |
| `CLAUDE_EFFORT` | `medium` | `low` أرخص وأسرع، `high` أدق وأغلى |
| `ADMIN_EMAILS` | — | إيميلات الأدمن (بفاصلة). الحساب ده يقدر يفتح `/admin` |
| `APP_KEY` | — | لو اتحط، طلبات المساعد لازم تبعته في header اسمه `x-app-key` |
| `AI_PER_CLIENT_HOURLY` | `20` | أقصى عدد أسئلة للمساعد لكل مستخدم في الساعة |
| `AI_DAILY_LIMIT` | `300` | أقصى عدد أسئلة لكل المستخدمين مع بعض في اليوم، عشان الفاتورة ما تجريش |
| `TRUST_PROXY` | `1` | عدد الـ proxies قدام السيرفر (Hostinger عنده واحد) |
| `DATA_DIR` | `./data` | مكان ملف تاريخ الأسعار |
| `PORT` | `8080` | Hostinger بيحطه لوحده |
| `GLOBAL_POLL_SECONDS` | `15` | كل قد إيه نسأل عن السعر العالمي |

## الـ API

| الطلب | بيرجع إيه |
|---|---|
| `GET /health` | السيرفر شغال؟ فيه أسعار؟ المساعد شغال؟ |
| `GET /assets` | كل الأصول: ذهب 24/21/18، الجنيه الذهب، فضة 999/925، و13 عملة |
| `GET /prices` | آخر أسعار: لكل أصل `buy` (تدفع كام لو اشتريت) و`sell` (تاخد كام لو بعت) و`ref` (العالمي أو الرسمي) و`prev` (قفل امبارح) |
| `GET /history?asset=gold21&days=30` | تاريخ يومي لأصل |
| `GET /spark?days=30` | قيمة كل الأصول يوم بيوم، للرسومات الصغيرة في قايمة السوق |
| `GET /history/long?asset=USD` | سعر رسمي أو عالمي كل أسبوع من مارس 2024، من أرشيف fawazahmed0/currency-api ومحفوظ في `data/long-history.json` |
| `WS /ws` | نفس `/prices`، بيوصل أول ما سعر يتغير |
| `POST /auth/register` | `{name, email, password, gender?}` ← `{user, token}`. `gender` هو `m` أو `f`، والتطبيق بيختار منه الصورة الأولى |
| `POST /auth/login` | `{email, password}` ← `{user, token}` |
| `POST /auth/logout` | بيقفل الـ token ده |
| `GET /me` · `PATCH /me` · `DELETE /me` | الحساب الحالي، تغيير الاسم أو الوش أو النوع `{name, avatar, gender}`، ومسحه هو ومحفظته |
| `PUT /me/photo` · `DELETE /me/photo` | صورة البروفايل `{data}` بـ base64 (JPEG/PNG/WebP، أقل من 300KB) |
| `POST /me/password` | `{current, next}`، وبيخرّج باقي الأجهزة |
| `GET /portfolio` · `PUT /portfolio` | محفظة المستخدم على السيرفر `{holdings}` |
| `GET /admin` | لوحة الأدمن (صفحة ويب) |
| `GET /api/admin/overview` · `/api/admin/users` | أرقام اللوحة والمستخدمين (أدمن بس) |
| `POST /ai/agent` | `{messages, portfolio, lang}` ← `{text, actions, steps}`؛ `lang: "en"` يخلي الرد إنجليزي |
| `POST /ai/summary` | `{portfolio, lang}` ← ملخص للسوق والمحفظة |
| `POST /ai/analysis` | `{portfolio, lang}` ← نقطة التعادل لكل أصل وسيناريوهات ±5% و±10%، من غير توقعات ولا نصايح |

### المساعد (agent)

كل سؤال بيشغّل Claude ومعاه أدوات:

- `get_prices` و `get_price_history` و `convert`: الأسعار والتاريخ والتحويل بين أي أصلين، والسيرفر هو اللي بيحسب، عشان المساعد ما يخمّنش أرقام.
- `get_portfolio`: محفظة المستخدم متقيّمة بأسعار النهارده.
- `propose_add_holding` و `propose_update_holding` و `propose_remove_holding`: المساعد بيقترح تعديل في المحفظة، والتطبيق بيعرضه للمستخدم يأكده أو يتجاهله. السيرفر ما بيغيّرش حاجة لوحده.

المحفظة متخزنة على الموبايل بس. التطبيق بيبعتها مع كل سؤال، والسيرفر ما بيحفظهاش.

الطلبات لـ Claude فيها `fallbacks: "default"`: لو الموديل رفض سؤال لأسباب أمان، الـ API بيجرب موديل بديل لوحده. ولو الكل رفض، التطبيق بيعرض رسالة بدل الإجابة.

## الرفع على سيرفر

شوف [docs/DEPLOY.md](../docs/DEPLOY.md): VPS بـ Docker و Caddy، أو على جهازك.

## الرفع على Hostinger

Node.js بيشتغل على باقات **Business** و **Cloud** (مش Premium ولا Single).

1. من hPanel: Websites ← Add website ← Node.js app، واختار الريبو ده وفولدر `backend`، أو ارفع zip من غير `node_modules`.
2. الإعدادات: Node 20 أو أحدث، entry file `src/index.js`، start command `npm start`.
3. في Environment variables ضيف `ANTHROPIC_API_KEY` بنفسك من hPanel. المفتاح ما يتكتبش في الشات ولا في الريبو.
4. افتح `https://الدومين/health` واتأكد إن `hasPrices` و `assistant` الاتنين `true`.
5. ابني التطبيق على الدومين:

   ```bash
   flutter build apk --dart-define=BACKEND_URL=https://الدومين
   ```

لو الـ WebSocket ما اشتغلش ورا الـ proxy بتاع Hostinger، التطبيق بيرجع لوحده يسحب `GET /prices` بشكل دوري، فالأسعار بتفضل توصل.

ملف التاريخ (`data/history.json`) ممكن يتمسح مع إعادة الرفع. لو عايزين نحافظ عليه، الخطوة الجاية إننا ننقله لقاعدة MySQL من Hostinger.
