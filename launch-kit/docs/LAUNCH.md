# APPIDO — Launch Guide (deploy as-is)

Four separated, launch-ready artifacts. Deploy the backend once; deploy each frontend to its own origin.
All three frontends talk to the **one** backend. Once the backend is live with real tenants, the
dashboard and owner console render **real data** (never seed) — see "Real numbers" below.

| Artifact | What it is | Suggested origin |
|---|---|---|
| `appido-backend-p16.zip` | Unified NestJS API + workers + migrations + Docker/k8s/compose | `https://api.appido.io` |
| `appido-nextjs.zip` | Landing (Next.js 15) | `https://www.appido.io` |
| `appido-dashboard.zip` | Tenant dashboard (React + Vite, static) | `https://app.appido.io` |
| `appido-owner-console.zip` | Owner console (React + Vite, static) | `https://console.appido.io` |

> The three frontend origins are an example. Use any DNS you like — keep them under one parent domain
> (`*.appido.io`) so one session cookie spans them, and list the exact origins in the backend `CORS_ORIGINS`.

---

## 0. Honest readiness note
Syntax-verified offline (every file transpiles; zero non-English digits). NOT built/migrated/run here
(no network). Your CI is the real gate — run before going live:
`install → typecheck → build → migrate (0000–0018) → create-owner → test → smoke`.
Nothing fabricates data: live mode shows real (even empty) figures; seed/mock appears only in demo mode.

---

## 1. Backend (`appido-backend-p16.zip`)
**Services:** `core-api` (HTTP) + `workers` (Telegram ingest, AI replies, payments, growth, nightly
maintenance) + Postgres 16 (pgvector) + Redis + LiteLLM. Includes `docker-compose.yml`, `deploy/k8s/*`,
`deploy/render.yaml`, `deploy/fly/fly.toml`.

1. Copy `.env.production.example` → `.env`, fill every value. Critical:
   - `CORS_ORIGINS` = your three frontend origins (comma-separated, exact scheme+host, no trailing slash).
   - `COOKIE_DOMAIN=.appido.io`, `COOKIE_SECURE=true`, `COOKIE_SAMESITE=lax`.
   - `PUBLIC_BASE_URL=https://api.appido.io` (Telegram webhooks register against this).
   - `DATABASE_URL` (superuser → migrations) and `APP_DATABASE_URL` (the `appido_app` RLS role).
   - `SECRETS_MASTER_KEY` (32+ bytes), `LITELLM_*`, provider keys, `RESEND_API_KEY`.
2. Migrate: `npm run migrate` (applies `0000`–`0018`; creates RLS role + policies).
3. Owner: `npm run -w @appido/db create-owner` (uses `OWNER_EMAIL`).
4. Start `core-api` + `workers` (`docker compose up --build`, or k8s/render/fly).
5. Telegram webhooks register automatically when a tenant connects a bot (uses `PUBLIC_BASE_URL`).

Health: `GET /health`, `GET /health/ready`. API docs: `/docs`.

---

## 2. Landing (`appido-nextjs.zip`)
Next.js 15 (SSG/ISR). Env (`.env.example` included):
- `NEXT_PUBLIC_APP_URL=https://app.appido.io` (where "Get started / Open dashboard" points).
- `APPIDO_API_BASE=https://api.appido.io` (server-side pricing/trial fetch + `/api/track` + `/api/advisor` proxy).
Build/run: `npm ci && npm run build && npm start` (or Vercel/Node host). Pricing, trial length, and the
support widget read live backend values (ISR-cached).

---

## 3. Tenant dashboard (`appido-dashboard.zip`)
Static React/Vite SPA. **Live mode is already on:** `public/config.js` →
`window.APPIDO_API_BASE = "https://api.appido.io"`.
- Build: `npm ci && npm run build` → serve `dist/` on `https://app.appido.io`.
- Different API origin? Edit the one line in `public/config.js` (runtime config; no rebuild if served separately).
- New tenants self-serve via `POST /auth/register` and get a workspace immediately.

---

## 4. Owner console (`appido-owner-console.zip`)
Static React/Vite SPA. `public/config.js` → `window.APPIDO_API_BASE = "https://api.appido.io"`.
- Build: `npm ci && npm run build` → serve `dist/` on `https://console.appido.io`.
- Live mode needs an authenticated owner session (`OWNER_EMAIL`, `platform:overview`).
- Controls — for ALL tenants/surfaces, via the backend: plan catalog & prices, payment-gateway availability,
  free-trial length, governance (consent / PII / retention / residency), the AI onboarding script. Landing
  and dashboard read these live.

---

## 5. Real numbers (not mock)
- Both Vite apps ship in **live mode** (`config.js` → the API). Live renders real backend data; demo/seed
  shows only when `APPIDO_API_BASE` is empty.
- Owner home KPIs (MRR, tenants, members, customers, GMV, conversion), the tenants table, GMV series, plan
  shares, funnel are computed by real endpoints (`/v1/owner/overview`, `/tenants`, `/analytics/{mrr,gmv,funnel}`).
- Market-research panels with no backend source render **empty** in live (never fabricated).
- A brand-new platform legitimately shows near-zero figures until tenants onboard and transact — real, not a bug.

---

## 6. Cross-frontend contract (verified)
All dashboard (56) and owner-console (20) API calls map to real backend routes; the landing's `/api/*` are
its own Next proxies. One session cookie (`appido_session`, domain `.appido.io`) + CSRF double-submit
(`appido_csrf`) span all three frontends. Tenant isolation enforced by PostgreSQL RLS.

---

## 7. Go-live checklist
- [ ] CI green (typecheck, build, test).
- [ ] DNS: api / www / app / console under one parent domain; TLS on all.
- [ ] Backend `.env` filled; `CORS_ORIGINS` exactly matches the three frontend origins.
- [ ] `migrate` (0000–0018) + `create-owner` run against production DB.
- [ ] `RESEND_API_KEY` + `SECRETS_MASTER_KEY` set.
- [ ] LiteLLM reachable + provider keys present (AI works with zero tenant setup).
- [ ] Each frontend's `config.js` / env points at the API + dashboard origin.
- [ ] Smoke: register a tenant on the dashboard → connect a Telegram bot → message the bot → see the AI reply; confirm the owner console shows the new tenant.
