# Running Dahaby on a server (VPS) or on your machine

The backend holds all the keys (the Claude key and others). The app has no keys. It only talks to the backend.

The backend saves everything in one SQLite file (`dahaby.db`) inside the data folder: accounts, portfolios, and old prices.

---

## Option 1: A simple VPS (recommended)

Any VPS with Ubuntu 22.04 or 24.04 and at least 1 CPU and 1GB RAM is more than enough.

### 1. The domain

In your domain panel, create an **A record**:

| Type | Name | Value |
|------|------|--------|
| A | `api` | The server IP |
| A | `app` | The server IP (if you want the web version) |

So you will have, for example, `api.dahaby.com` and `app.dahaby.com`.

### 2. Log in to the server and install Docker

```bash
ssh root@SERVER-IP
```

```bash
curl -fsSL https://get.docker.com | sh
```

### 3. Get the project

```bash
git clone https://github.com/amr-elgharip2006/dahaby.git && cd dahaby/deploy
```

### 4. Write the settings

```bash
cp .env.example .env && nano .env
```

Change these:

- `DOMAIN`: the API domain, for example `api.dahaby.com`.
- `APP_DOMAIN`: the web version domain (optional).
- `ANTHROPIC_API_KEY`: the Claude key from console.anthropic.com. **It belongs here only, on the server.**
- `ADMIN_EMAILS`: your email. Any account with this email becomes an admin.

The `.env` file is listed in `.gitignore`, so it will never be pushed to GitHub.

### 5. Start it

```bash
docker compose up -d --build
```

Done. Caddy gets an HTTPS certificate on its own in the first minute.

Test it:

```bash
curl https://api.dahaby.com/health
```

### 6. The admin panel

1. Register an account from the app with the email you put in `ADMIN_EMAILS`.
2. Open `https://api.dahaby.com/admin` and log in with the same account.

It shows:

- The number of users.
- Active users today and this week.
- Sign-ups and assistant questions in the last 14 days.
- The status of prices, the assistant, and the Claude key. The panel tells you whether the key is set or not, but **it never shows it**.
- A users table. From it you can suspend or delete an account.

### 7. Build the app against your server

On your machine:

```bash
cd app && flutter build apk --dart-define=BACKEND_URL=https://api.dahaby.com
```

And for the web version:

```bash
cd app && flutter build web --dart-define=BACKEND_URL=https://api.dahaby.com
```

After you build the web version, upload the `app/build/web` folder to the server in the same place (`dahaby/app/build/web`). Caddy serves it on `APP_DOMAIN`.

### Updating

```bash
cd dahaby && git pull && cd deploy && docker compose up -d --build
```

The data is kept in a volume named `dahaby-data`, and updating does not delete it.

### Backup

```bash
docker compose exec backend sh -c 'cp /data/dahaby.db /data/backup.db' && docker compose cp backend:/data/backup.db ./dahaby-backup.db
```

### Logs

```bash
docker compose logs -f backend
```

---

## Option 2: On your machine

### With Node (easiest)

You need Node 22.13 or newer.

```bash
cd backend && npm install
```

```bash
ANTHROPIC_API_KEY=sk-ant-... ADMIN_EMAILS=you@example.com npm start
```

The backend runs on `http://localhost:8080`, and the admin panel on `http://localhost:8080/admin`.

Then run the app:

```bash
cd app && flutter run --dart-define=BACKEND_URL=http://localhost:8080
```

If you are testing on a real phone, use your machine's IP on the network instead of `localhost`, for example `http://192.168.1.5:8080`.

### With Docker

The same steps as the VPS, but in `.env` set `DOMAIN=localhost`.

---

## Security in short

- Passwords are stored as a **scrypt hash** with a random salt, not as plain text.
- For login tokens, only a **hash** is stored. So if someone steals the database file, they cannot log in with them.
- Login and registration are limited: 20 attempts every 15 minutes per IP.
- The assistant works only for logged-in users. It has a per-user hourly limit and a total daily limit.
- The Claude key lives only in `.env` on the server.
