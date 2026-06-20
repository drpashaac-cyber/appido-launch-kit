# APPIDO — Go-Live Runbook

Ordered, checkable steps from "code-ready" to "accepting tenants" and on to a hard CTO sign-off.
Each item has a **Done when** so it is objectively verifiable. Items marked [INFRA] / [STAGING] cannot
be satisfied from the repo — they need real infrastructure or a staging run.

Companion docs: `LAUNCH.md` (deploy-as-is), `SMOKE.md` (e2e tiers), `HARDENING.md` (what's done vs ops).

---

## Phase 0 — Pre-flight (blockers)
- [ ] CI is green on the release commit. **Done when:** lint + typecheck + build + migrate + seed + test +
      e2e smoke (Tier A+B) all pass in `.github/workflows/ci.yml`.
- [ ] Production secrets generated. **Done when:** `SECRETS_MASTER_KEY` (32+ bytes), `LITELLM_MASTER_KEY`,
      and provider keys (`ANTHROPIC_API_KEY` at minimum) exist in the secret store.
- [ ] DNS planned under one parent domain. **Done when:** `api` / `www` / `app` / `console` records exist
      with TLS, and the four hostnames are written into the backend `CORS_ORIGINS`.

## Phase 1 — Provision infra [INFRA]
- [ ] Managed Postgres 16 with **PITR/backups on**. **Done when:** a test restore to a scratch instance
      succeeds and RPO/RTO are written down.
- [ ] Redis provisioned (used by throttler + BullMQ + LiteLLM cache). **Done when:** reachable over TLS
      from the API/worker network.
- [ ] LiteLLM deployed with provider keys. **Done when:** `GET /v1/models` on the gateway lists `claude`,
      `fast`, `gpt`, `gemini`, `text-embedding-3-small`.
- [ ] `SECRETS_MASTER_KEY` stored in a managed KMS/secret store (not a plain env file). **Done when:**
      the app reads it from the store and a rotation procedure is documented.

## Phase 2 — Deploy backend
- [ ] `.env` filled from `.env.production.example`; `CORS_ORIGINS` exactly matches the frontends.
- [ ] Migrations applied. **Done when:** `npm run migrate` reports `migrations complete` (0000–0018) and the
      `appido_app` RLS role exists.
- [ ] Owner bootstrapped. **Done when:** `create-owner` prints Created/Updated for your `OWNER_EMAIL`.
- [ ] `core-api` + `workers` running. **Done when:** `GET /health` = ok and `GET /health/ready` shows
      `db:true, redis:true`; `/docs` loads.

## Phase 3 — Deploy the three frontends
- [ ] Landing built with `APPIDO_API_BASE` + `NEXT_PUBLIC_APP_URL` set. **Done when:** the live pricing +
      trial values render from the API (not placeholders).
- [ ] Dashboard built; `public/config.js` → the API origin. **Done when:** opening it shows the login/
      register screen in **live** mode (no demo banner) and register creates a real session.
- [ ] Owner console built; `public/config.js` → the API origin. **Done when:** owner login loads real
      platform KPIs (near-zero on a fresh platform is correct).

## Phase 4 — Verify end-to-end [STAGING]
- [ ] Tier C smoke against staging. **Done when:** `SMOKE_BOT_CHANNEL_ID` + `SMOKE_BOT_SECRET` set and
      `scripts/smoke.mjs` passes A+B+C (see SMOKE.md).
- [ ] Manual golden path. **Done when:** register a tenant on the dashboard → connect a real test bot →
      message the bot → receive the AI reply → the new tenant appears in the owner console.
- [ ] Prompt-cache confirmed. **Done when:** a second turn in the same conversation shows cache-read tokens
      in AI usage (Anthropic models).
- [ ] Payment path. **Done when:** a tenant saves a gateway credential and a test transaction reaches
      `ok` and updates GMV (use a sandbox gateway).

## Phase 5 — Observability + alerting [INFRA]
- [ ] `OTEL_EXPORTER_OTLP_ENDPOINT` wired to your APM. **Done when:** traces + logs are searchable.
- [ ] Alerts live. **Done when:** thresholds fire for error rate, p95 latency, queue depth (BullMQ),
      AI month-to-date spend, DB connection saturation; on-call + runbook exist.

## Phase 6 — Security + scale [INFRA/STAGING]
- [ ] Third-party pentest of auth/session/CSRF/RLS. **Done when:** report received and highs/criticals fixed.
- [ ] Cross-subdomain cookie check in real browsers (Safari/Chrome/Firefox). **Done when:** session spans
      www/app/console without re-login.
- [ ] CSP tightened once asset origins are fixed (currently relaxed). **Done when:** a strict policy ships
      with no console violations.
- [ ] Load + soak test (k6/Gatling). **Done when:** target concurrent traffic holds p95 within SLO; from
      the result you set `DB_POOL_MAX`, replica count, and LiteLLM limits.

## Phase 7 — Go-live
- [ ] Rollback plan written. **Done when:** you can redeploy the previous build and (if needed) restore the
      DB to a pre-deploy point; migrations 0000–0018 are forward-only, so the rollback is build + data, not schema-down.
- [ ] Flip DNS / open registration. **Done when:** an external user can self-register and reach a working dashboard.
- [ ] First-tenant watch. **Done when:** the first real tenant onboards a bot and you see live activity in
      the owner console with no errors in the APM.

---

### Reading the result honestly
Phases 0–4 confirm the system **works and is correctly wired**. Phases 5–6 are what turn "works" into
"a hard CTO panel signs off" — they are infrastructure + process validated on real systems, not further
edits to this repo. When every box above is checked, you are at that bar.
