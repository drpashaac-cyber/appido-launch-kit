# APPIDO — START HERE

Everything to launch, in one place. Two ways to deploy — pick one.

```
APPIDO-LAUNCH-KIT/
├─ START-HERE.md            ← you are here
├─ launch.sh               ← one command (Path B)
├─ docker-compose.prod.yml ← whole product, one box
├─ Caddyfile               ← automatic HTTPS for your 4 domains
├─ .env.example            ← copy to .env and fill
├─ ops/                    ← frontend Dockerfiles + nginx (used by compose)
├─ backend/   landing/   dashboard/   console/   ← the four source trees (ready to build)
└─ docs/                   ← LAUNCH, GO-LIVE, SMOKE, HARDENING, INTEGRATION
```

The four source trees are also delivered as separate zips
(`appido-backend-p16.zip`, `appido-nextjs.zip`, `appido-dashboard.zip`, `appido-owner-console.zip`)
if you prefer to deploy them independently (Path A).

---

## Path B — One box, one command (easiest)
You need a Linux server with Docker, four DNS records pointing at it, and ports 80 + 443 open.

1. **DNS:** point `api` / `www` / `app` / `console` (under your domain) at the server's IP.
2. **Config:** `cp .env.example .env` and fill every `CHANGE_ME` (domains, DB password, `SECRETS_MASTER_KEY`,
   `LITELLM_MASTER_KEY`, at least `ANTHROPIC_API_KEY`, and `OWNER_EMAIL` + `OWNER_PASSWORD`).
3. **Launch:** `./launch.sh`

That builds everything, runs the DB migrations, creates your owner account, starts the API + workers +
all three frontends, and Caddy obtains HTTPS certificates automatically. After ~1 minute:
- Landing → `https://WWW_DOMAIN`
- Tenant dashboard (new customers self-register here) → `https://APP_DOMAIN`
- Owner console (log in with `OWNER_EMAIL` / `OWNER_PASSWORD`) → `https://CONSOLE_DOMAIN`

To accept tenants you are now done. `docs/GO-LIVE.md` is the full checklist to take it to a hard CTO bar.

---

## Path A — Managed / PaaS (the separate zips)
Deploy each package to its own host (e.g. API + workers on Render/Fly, landing on Vercel, the two SPAs on
any static host/CDN). Follow `docs/LAUNCH.md` — it has the exact env vars, build commands, and topology.

---

## Honest notes
- The code is syntax-verified and the cross-frontend wiring is checked, but this environment cannot run
  Docker or the build. The compose + Dockerfiles are standard and careful; **verify on first `up`** and
  expect a small tweak or two on the very first run (normal for any first deploy).
- A brand-new platform shows near-zero numbers until tenants onboard — that is real data (live mode), not
  a bug. Seed/demo data only ever appears if an app's API origin is left empty.
- For real durability/scale before heavy traffic, do `docs/HARDENING.md` Phase 1/5/6 items (managed
  Postgres with PITR, backups, alerting, load test, pentest) — these are infra/ops, not code.
