# تشغيل دهبي على سيرفر (VPS) أو على جهازك

الباك إند هو اللي ماسك كل المفاتيح (مفتاح Claude وغيره). الأبلكيشن مفيهوش أي مفتاح، هو بس بيكلم الباك إند.

الباك إند بيحفظ كل حاجة في ملف SQLite واحد (`dahaby.db`) جوه فولدر الداتا: الحسابات، المحافظ، والأسعار القديمة.

---

## الطريقة الأولى: VPS بسيط (الأحسن)

أي VPS عليه Ubuntu 22.04 أو 24.04، وأقل حاجة 1 CPU و 1GB رام، كفاية جداً.

### 1. الدومين

من لوحة الدومين بتاعك اعمل **A record**:

| النوع | الاسم | القيمة |
|------|------|--------|
| A | `api` | IP بتاع السيرفر |
| A | `app` | IP بتاع السيرفر (لو عايز نسخة الويب) |

يعني هيبقى عندك مثلاً `api.dahaby.com` و `app.dahaby.com`.

### 2. ادخل السيرفر ونزّل Docker

```bash
ssh root@IP-بتاع-السيرفر
```

```bash
curl -fsSL https://get.docker.com | sh
```

### 3. هات المشروع

```bash
git clone https://github.com/amr-elgharip2006/dahaby.git && cd dahaby/deploy
```

### 4. اكتب الإعدادات

```bash
cp .env.example .env && nano .env
```

غيّر فيه:

- `DOMAIN`: الدومين بتاع الـ API، مثلاً `api.dahaby.com`.
- `APP_DOMAIN`: دومين نسخة الويب (اختياري).
- `ANTHROPIC_API_KEY`: مفتاح Claude من console.anthropic.com. **ده مكانه هنا بس، على السيرفر.**
- `ADMIN_EMAILS`: إيميلك. أي حساب بالإيميل ده هيبقى أدمن.

الملف `.env` متضاف في `.gitignore`، يعني عمره ما هيترفع على GitHub.

### 5. شغّل

```bash
docker compose up -d --build
```

خلاص. Caddy هيجيب شهادة HTTPS لوحده في أول دقيقة.

جرّب:

```bash
curl https://api.dahaby.com/health
```

### 6. لوحة الأدمن

1. سجّل حساب من الأبلكيشن بالإيميل اللي كتبته في `ADMIN_EMAILS`.
2. افتح `https://api.dahaby.com/admin` وادخل بنفس الحساب.

هتلاقي فيها:

- عدد المستخدمين.
- النشطين النهارده وفي الأسبوع.
- التسجيلات وأسئلة المساعد في آخر 14 يوم.
- حالة الأسعار والمساعد ومفتاح Claude. اللوحة بتقولك المفتاح متظبط ولا لأ، بس **عمرها ما بتعرضه**.
- جدول المستخدمين، تقدر منه توقف حساب أو تمسحه.

### 7. ابني الأبلكيشن على السيرفر بتاعك

على جهازك:

```bash
cd app && flutter build apk --dart-define=BACKEND_URL=https://api.dahaby.com
```

ولنسخة الويب:

```bash
cd app && flutter build web --dart-define=BACKEND_URL=https://api.dahaby.com
```

بعد ما تبني نسخة الويب، ارفع فولدر `app/build/web` على السيرفر في نفس المكان (`dahaby/app/build/web`). Caddy هيعرضه على `APP_DOMAIN`.

### تحديث

```bash
cd dahaby && git pull && cd deploy && docker compose up -d --build
```

الداتا محفوظة في volume اسمه `dahaby-data`، والتحديث مش بيمسحها.

### باك أب

```bash
docker compose exec backend sh -c 'cp /data/dahaby.db /data/backup.db' && docker compose cp backend:/data/backup.db ./dahaby-backup.db
```

### اللوجز

```bash
docker compose logs -f backend
```

---

## الطريقة التانية: على جهازك

### بـ Node (أسهل حاجة)

محتاج Node 22.13 أو أحدث.

```bash
cd backend && npm install
```

```bash
ANTHROPIC_API_KEY=sk-ant-... ADMIN_EMAILS=you@example.com npm start
```

الباك إند هيشتغل على `http://localhost:8080`، ولوحة الأدمن على `http://localhost:8080/admin`.

بعدها شغّل الأبلكيشن:

```bash
cd app && flutter run --dart-define=BACKEND_URL=http://localhost:8080
```

لو بتجرب على موبايل حقيقي، حط IP جهازك على الشبكة بدل `localhost`، مثلاً `http://192.168.1.5:8080`.

### بـ Docker

نفس خطوات الـ VPS بالظبط، بس في `.env` خلي `DOMAIN=localhost`.

---

## الأمان باختصار

- الباسوردات متخزنة **scrypt hash** بملح عشوائي، مش نص عادي.
- الـ tokens بتاعة الدخول متخزن منها **hash** بس. يعني لو حد سرق ملف الداتابيز، مش هيقدر يدخل بيها.
- الدخول والتسجيل عليهم حد: 20 محاولة كل ربع ساعة لكل IP.
- المساعد شغال للي عامل دخول بس، وعليه حد لكل مستخدم في الساعة، وحد كلي في اليوم.
- مفتاح Claude موجود في `.env` على السيرفر بس.
