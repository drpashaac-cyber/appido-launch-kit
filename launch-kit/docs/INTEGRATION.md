# APPIDO — frontend ↔ backend integration status

One data center (one Postgres + RLS) serving one business through three frontends:
landing (public · SEO/sales), dashboard (tenant · their own insights), owner console (platform owner).

## What changed in this batch — DASHBOARD, step 1 of the per-view rollout

**Backend (new):** tenant-scoped insights, RLS-scoped to the caller's tenant (never cross-tenant) —
distinct from the owner's platform analytics.
- `GET /v1/insights/summary` — revenue (90d + Δ), customers, qualified leads, conversion %, active subscribers. (churn = null; needs historical states.)
- `GET /v1/insights/revenue` — weekly OK-revenue series (USD).
- `GET /v1/insights/funnel` — reached → engaged (AI-managed) → qualified (intent≥60 or warm/hot/vip) → paid.
  Funnel/qualified definitions are documented proxies built from real columns (intent, ai_managed, tag, ok transactions).

**Dashboard (frontend):**
- `src/lib/api.ts` — full typed HTTP client (cookie session + `X-CSRF-Token`), maps ONLY to real routes.
- `src/lib/dataset.tsx` — DataProvider: serves live data when `APPIDO_API_BASE` is set, else seed (demo). Views call `useDataset()`.
- **Overview** (`OverviewView`) — KPIS / REVENUE / FUNNEL now come from `/v1/insights/*` (live), with seed fallback.
- **AI advisor** (`SalesAdvisor`) — now routes through the backend `/v1/ai/advisor`; the direct Anthropic call is removed.
- `public/config.js` — runtime API base.

## Per-frontend status

| Frontend | Status |
|---|---|
| Landing | ✅ wired — `/api/track` → backend (env `APPIDO_API_BASE`); CTAs → `NEXT_PUBLIC_APP_URL`. |
| Dashboard | 🟡 Overview live; AI advisor live; client + config ready. Other views still on seed (next). |
| Owner console | 🟡 Analytics live; rest seed. |

## Dashboard — remaining per-view rollout (next batches)
Each view swaps its seed import for the client, same pattern as Overview:
- CRM → `GET /v1/customers` (+ `/customers/:id`)
- Transactions → `GET /v1/transactions`
- Products → `GET /v1/products`
- Inbox (CONVOS) → `GET /v1/inbox`
- Campaigns / Segments → `/v1/growth/*`
- Payment gateways → `/v1/payments/credentials`
- **Real auth**: `AuthScreen` → `/auth/csrf` + `/auth/login/*`; session via `/me` (currently demo auth even in live mode)
- Per-KPI deltas/sparks for non-revenue tiles (small backend additions) — currently flat/0.

## Honest limits
Backend code is authored + syntax-verified offline (151 files, 0 syntax errors); not yet built/migrated/tested
here — your CI is the real gate. New insights SQL uses Postgres `FILTER` + `date_trunc` and must be exercised
against the test DB. Frontend changes transpile clean; full typecheck runs in your `npm run typecheck`.

---

## Batch 2 — hybrid AI + CRM/Transactions/Products live

**Backend — hybrid AI routing (token-burn control), same philosophy as the owner console:**
- New `reply` task on the cheap/local **fast** tier; `replyRoute({intent,isVip})` escalates only high-intent / VIP customers to the tenant's **smart** cloud model. The reply worker now routes per-customer and records the real tier/task (was hardcoded "smart").
- `GET /v1/usage` now returns `byTier` (fast/local vs smart/cloud calls, tokens, cost) so the split is visible.
- `transactions` enriched with customer name; `products` enriched with sales count — so the dashboard lists show real, display-ready data.

**Dashboard — live data via the DataProvider pattern:**
- CRM (`CONVOS` ← `/v1/customers`), Transactions (`TXNS` ← `/v1/transactions`), Products (`PRODUCTS` ← `/v1/products`) now consume `useDataset()`.
- AgentView shows a multilingual **AI cost-efficiency** panel (fast/local % vs cloud %, tokens, est. cost) from `/v1/usage` — visible only with live data (hidden in demo, no fabricated numbers).
- In LIVE mode the dashboard shows the tenant's real data as-is (even when empty) — never seed.

**Honest gaps (next):** CRM last-message/unread (needs a messages join), per-KPI deltas/sparks for non-revenue tiles, product conversion %, and real auth (`/auth/login/*`). The hybrid escalation rule is a defensible heuristic (intent≥60 or VIP) — tune against real data.

---

## Batch 3 — real authentication (the foundation that makes live data work)

Without a real session the live data calls (cookie-based) return 401, so auth is the principled next step.

- **Sign-in (password)** → `AuthScreen` now calls `GET /auth/csrf` → `POST /auth/login/password` → `GET /me`, then hands the mapped account to the app. Button disables while in flight; wrong credentials show a localized error (`errLogin`, added to all 5 locales).
- **Session restore** → on load (live mode) the app calls `/me`; an existing session logs the user straight in.
- **Logout** → calls `POST /auth/logout` (live) before clearing local state.
- Fixed a client bug: `password/rotate` now sends `{ newPassword }` to match the backend.
- Demo mode unchanged: with no `APPIDO_API_BASE`, sign-in/restore use the local demo path.

**Honest limits:** the backend exposes no public **sign-up / password-reset / post-password 2FA** endpoints, so those AuthScreen flows remain demo-only until those endpoints exist (tenants are currently provisioned by the owner/seed). The **channel list / channel-card stats** are still seed after login — wiring `/channels` is the next step; in-channel view data is already live via the DataProvider.

## Updated dashboard status
🟢 Overview · CRM · Transactions · Products · AI advisor · AI cost-efficiency panel · **auth (password)** — live.
🟡 Next: `/channels`, Inbox, Campaigns/Segments, Payment gateways; sign-up/reset/2FA pending backend endpoints.

---

## Batch 4 — channels live + a security fix

- **`GET /channels`** now returns a **safe projection** (id, name, username, members, botUsername, connectedAt, aiModel, aiEnabled, createdAt) **plus per-channel GMV** (`revCents`). It no longer leaks the encrypted bot token. The same bot-token leak in `/v1/dashboard/summary`'s channel list was fixed too.
- **Dashboard** now loads the tenant's real channels after login (and on session restore): the channel switcher, BusinessHub and channel cards show real name / @username / members / revenue. Billing on each card (plan, paid, days-left) comes from the tenant's one Appido subscription. In live mode the synthetic demo channel is no longer created.
- Demo mode unchanged (seed channels + synthetic returning flow).

**Honest gaps:** per-channel `growth` and the per-channel `payments` history aren't in the backend yet (defaults: 0 / empty) — billing is genuinely tenant-level, so it's shown per card. `members` is whatever is stored on the channel (refreshed when Telegram sync writes it).

## Updated dashboard status
🟢 Overview · CRM · Transactions · Products · AI advisor · AI cost-efficiency · auth (password) · **channels** — live.
🟡 Next: Inbox → Campaigns/Segments → Payment gateways. Pending backend endpoints: sign-up/reset/2FA, per-channel growth/payments.

---

## Batch 5 — inbox live (conversation list + real chat thread)

Built to the product vision (AI runs every conversation) and the hybrid token policy already in the worker.

**Backend:**
- **`GET /v1/inbox`** is now a **conversation list** — one row per customer (latest message + name/handle/tag/intent/segment/aiManaged/isVip + direction), most-recent first (`DISTINCT ON (customer)`). This also fills the CRM last-message gap.
- **`GET /v1/customers/:id/messages`** (new) — the full chat thread for a customer (oldest→newest), powering the conversation pane.

**Dashboard:**
- `CONVOS` now comes from the conversation-grouped inbox, so the CRM list, "Needs you", the top-bar picker and the inbox left pane all show real name / last message / time / tag / intent / who's-handling. `unread` is a "customer's last message is unanswered" flag (no read model yet).
- **InboxView** renders the **real chat thread** for the selected customer (live), with AI/human/customer bubbles; falls back to the seed thread in demo. `NeedsYou` and `Topbar` migrated to `useDataset` too.
- Outgoing-human messages got a neutral bubble style (palette-pure `--muted`).

**Honest gaps:** sending a manual reply from the dashboard is still a toast — there's no operator-send endpoint yet (by design the AI handles replies); `unread` is a waiting-flag, not a precise count; AI reply confidence isn't persisted, so live threads don't show a `conf%` badge.

## Updated dashboard status
🟢 Overview · CRM · **Inbox (list + thread)** · Transactions · Products · AI advisor · AI cost-efficiency · auth · channels — live.
🟡 Next: Campaigns/Segments → Payment gateways. Pending backend: operator-send, sign-up/reset/2FA, per-channel growth/payments.

---

## Batch 6 — campaigns + segments live (marketing / targeting)

The "turn existing leads into revenue" core. AI work here is already hybrid in the backend (campaign copy = smart tier; segment/lead/retarget = cheap/local fast tier).

**Backend (enriched):**
- **`GET /v1/growth/segments`** now returns each segment's **live size** — a real count of customers matching its criteria (same audience rules as the send worker: intent range, LTV range, VIP, tag).
- **`GET /v1/growth/campaigns`** now returns **real performance** per campaign — `sent` and `converted` aggregated from `campaign_sends` in one query.

**Dashboard:** `CAMPAIGNS` (CampaignsView) and `SEGMENTS` (Overview + CRM) are live. Segment cards show real size + a tone/hint derived from the criteria; campaign rows show real status, sent count and conversion %.

**Honest gaps:** campaign **reply rate** isn't tracked per send yet (shows 0); campaign `kind` maps from the stored `goal`; segment hint/tone are derived client-side (not stored).

## Updated dashboard status
🟢 Overview · CRM · Inbox · Transactions · Products · **Campaigns · Segments** · AI advisor · AI cost-efficiency · auth · channels — live.
🟡 Next: **Payment gateways** (`/v1/payments/credentials`). Pending backend: operator-send, reply tracking, sign-up/reset/2FA, per-channel growth.

---

## Batch 7 — payment gateways live + registry-driven infrastructure

Goal: adding a new gateway is just **one registry entry** — even gateways that don't exist yet.

**Backend — gateway registry (`packages/payments/src/registry.ts`):**
- A single `GATEWAYS` array is now the source of truth. Each gateway = one object: `{ method, label, kind, group, fields, available, create? }`.
  - Built gateway → `available: true` + a `create` factory.
  - **Not-yet-built gateway → `available: false`, omit `create`.** It shows in the UI as "coming soon"; zero implementation needed.
- `resolveProvider` / `isCryptoMethod` / `isManualMethod` now read the registry; `factory.ts` re-exports it (all existing callers unchanged).
- `payment_credentials.method` changed from a Postgres enum to **text** (migration `0012`), so a brand-new gateway id needs **no migration**. The registry validates methods.
- New **`GET /v1/payments/methods`** returns the catalog (incl. coming-soon + each gateway's required `fields`). Creating a credential for a coming-soon method is rejected.
- Security: the catalog and credentials list never include secrets.

**Dashboard — `PaymentGateways`:**
- Renders the gateway grid **from the catalog** (live) — add a backend registry entry and it appears here automatically, no frontend change. Coming-soon gateways render disabled with a "coming soon" badge (5-locale).
- The credential form is **generated from each gateway's `fields`** (text / password / boolean). Connect/enable/disable/disconnect call the real `/v1/payments/credentials` endpoints. Demo mode keeps local-state behavior.

**To add a gateway later:** add one entry to `GATEWAYS`. For a real one, also drop in its provider file + `create`. That's it — UI, validation and the catalog all pick it up.

## Updated dashboard status
🟢 Overview · CRM · Inbox · Transactions · Products · Campaigns · Segments · **Payment gateways** · AI advisor · AI cost-efficiency · auth · channels — live.
🟡 Remaining: operator-send, campaign reply tracking, sign-up/reset/2FA, per-channel growth/payments. Backend authored + syntax-clean offline; your CI (incl. migration 0012) is the real gate.

---

## Batch 8 — closing inbox gaps (operator send + precise unread)

**Backend:**
- **`POST /v1/customers/:id/reply`** — operator manual reply: sends via the channel's Telegram bot and records it as a `human` outbound message (+ a customer event). The inbox composer is now genuinely two-way.
- **`POST /v1/customers/:id/read`** + new `messages.read_at` column (migration `0013`, partial index for unread) — marks a customer's inbound messages read.
- `GET /v1/inbox` now returns a **precise `unread` count** (inbound messages with `read_at IS NULL`) instead of a waiting flag.

**Dashboard:**
- The inbox composer sends real replies (optimistic append; on failure it restores the draft — never a false "sent"). Human replies render as their own bubble.
- Opening a conversation marks it read (badge clears immediately, persisted server-side). CONVOS unread is the real count everywhere (CRM, Needs-you, top-bar).

**Honestly deferred (need data the system doesn't capture yet, not faked):**
- **AI reply confidence** — the model doesn't emit a calibrated score, so no `conf%` badge on live AI messages.
- **Campaign reply rate** — needs reply attribution per send.
- **Non-revenue KPI deltas/sparks** — need a metrics-snapshot history.
- **Per-channel growth** — needs historical member snapshots.

## Status
🟢 All core dashboard data views live; inbox is two-way with read state.
🟡 Next: **real sign-up** (needs a backend registration endpoint — none exists yet).

---

## Batch 9 — real self-serve sign-up

**Backend — `POST /auth/register`** (throttled): given `{ email, password, name?, brand? }` it
1. rejects a duplicate email (`409 email_taken`) and enforces password length,
2. creates a **tenant** (the business) + its first **`tenant_admin`** user (argon2 password hash) via the identity connection,
3. starts a session — sets the same `appido_session` + `appido_csrf` cookies as login.

No email-verification step: the account and session are created immediately (self-serve onboarding). Existing login/2FA/passwordless paths are unchanged.

**Dashboard — sign-up form (`AuthScreen`):**
- Live mode: `ensureCsrf → register → me → onAuthed` (same path as sign-in), skipping the demo email-code step. A taken email shows a localized "already registered" message (5 locales); other failures show the generic login error.
- The sign-up button is disabled while submitting (no double-create). Demo mode keeps the email-code verification flow.
- New tenants start with no channels/data — the dashboard shows real empty state (honest), not seeded demo numbers.

## Status
🟢 Live: sign-in **and sign-up**, channels, Overview, CRM, Inbox (two-way + read state), Transactions, Products, Campaigns, Segments, Payment gateways (registry-driven), AI advisor, AI cost-efficiency.
🟡 Still demo-only: password reset + 2FA enrolment (no backend endpoints yet).
🔴 Your CI is the real gate — exercise migrations `0012`/`0013` and the new `/auth/register`, `/v1/customers/:id/reply`, `/v1/customers/:id/read`, `/v1/payments/methods` against a real DB (+ connected Telegram bot for replies).

---

## Batch 10 — owner console: live financial/operational core

The owner console was a rich **mock** (≈35 data dimensions, many panels hard-coded). The backend only computes the platform's financial/operational core, so this batch wires that core to real data and leaves the rest honestly empty in live mode — never fabricated.

**Backend — `GET /v1/owner/tenants`** (platform-scoped, `platform:overview`): real per-tenant list — name, handle (first channel), plan + MRR (active subscription), GMV (sum of `ok` transactions), customers, members (Σ channel members), createdAt, lastActivity.

**Owner console — `src/http.ts` (`HttpApi`):**
- `apiEnabled()` mirrors the dashboard (`window.APPIDO_API_BASE`). `main.tsx` picks `HttpApi` when set, else `MockApi` (demo). `config.js` added + wired into `index.html`.
- `data()` fetches owner overview + tenants + analytics mrr/gmv/funnel and maps them to:
  - **Home KPIs** (now bound to `dat.platform`, no longer hard-coded): MRR, ARR (=MRR×12), tenants, members, customers, GMV, conversion — all real.
  - **Tenants table**: real list. (`status`/`health` are transparent composites of real signals — subscription + activity recency — documented, not random.)
  - **Plan distribution** from MRR-by-plan; **GMV chart** from the real daily series; **regions** derived from tenant countries; **funnel** from real rates.
  - Fabricated figures removed in the process: per-KPI deltas and the "margin" KPI (no source data).
- Every market-research panel without a backend pipeline (demographics, geo, heatmaps, intent, opportunities, AI-service breakdown, bot health, audit, incidents, users, sessions, gateways…) returns **empty in live** — rich only in demo.

**Honest limitations (live owner console):**
- No historical **MRR series** exists → the MRR sparkline is flat at the current value (not a fake trend).
- Owner console **auth isn't wired** — live mode needs an authenticated owner session (e.g. an `owner`-role user via `/auth/login/password`) on the same origin; otherwise `/v1/owner/*` returns 401.
- Most panels need dedicated analytics pipelines before they're meaningful in live; they intentionally show empty for now.

## Status
🟢 Tenant dashboard: full live (sign-in/up, channels, overview, CRM, inbox 2-way, transactions, products, campaigns, segments, gateways, AI).
🟢 Owner console: financial/operational core live (KPIs, tenants, MRR/GMV/funnel/plans); rest demo-only/empty-in-live.
🔴 Your CI is the gate — exercise `/v1/owner/tenants` (LATERAL + per-tenant subqueries) against a real DB, and wire owner-session auth for the console.

---

## Batch 11 — authentication completed (owner console + tenant dashboard)

**Owner console — real auth (was none; the gate just flipped a flag):**
- `LoginGate` now authenticates against the backend in live mode: email → password **or** email-code, including the **2FA** challenge. Demo mode keeps the mock flow.
- On load it verifies the session (`/me`) and **gates by role** — only platform accounts (not `tenant_*`) may enter; a tenant login is rejected (and signed out). Shows a "checking" state, then console or login.
- Data only loads once authenticated; **sign-out** calls the backend and returns to the gate. CSRF handled (double-submit) for all auth POSTs.

**Tenant dashboard — 2FA + password reset wired (were demo):**
- Sign-in now honours the backend **2FA challenge**: a password that returns `next: "twofa"` switches to the code screen, and the code is verified via `/auth/login/code` (which establishes the session). Recovery-code UI is hidden in live (no backend support yet).
- **Forgot / reset password** now real: `POST /auth/password/forgot` (always returns ok — no account enumeration) + `POST /auth/password/reset` (verifies the emailed code, sets the new password, and **revokes all sessions**).

**Backend security fix (important):** `loginWithCode` previously accepted *any* unconsumed code; it now restricts to `login`/`twofa` purposes, so password-**reset** codes can never be used to log in. `login_codes.purpose` is text → no migration.

## Status
🟢 Tenant dashboard auth: password sign-in, sign-up, **2FA**, **password reset**, session restore, logout — all live.
🟢 Owner console auth: password + email-code + 2FA sign-in, role-gated session, logout — all live (demo mode unchanged).
🔴 Your CI is the gate — exercise `/auth/password/forgot`+`/reset`, the 2FA path, and owner-console login against a real DB; ensure an `owner`-role user exists to access the console.

---

## Batch 12 — go-live enablers (owner bootstrap · email · readiness)

Worked through the remaining items in priority order.

1. **Owner bootstrap CLI** — `npm run create-owner` (`packages/db/src/create-owner.ts`): creates/promotes a platform `owner` with an argon2 password (idempotent, resets password on conflict). Unblocks owner-console login without depending on email. Added `@node-rs/argon2` to `@appido/db` + a root script.
2. **Email delivery** — the transport was already built (Resend when `RESEND_API_KEY` is set, else a dev console logger, selected in `auth.module`). Completed it for the new flow: `sendLoginCode` now supports the **`reset`** purpose with its own copy, so password-reset codes actually send.
3. **Production readiness** — reviewed: CORS (`CORS_ORIGINS` + credentials), helmet, and cookie flags (httpOnly/secure/sameSite/domain, all config-driven) are correct in code. The real work is deployment config — captured in **`GO-LIVE.md`** (DB + migrations, owner bootstrap, email keys, the cross-origin `SameSite=None; Secure` cookie footgun, per-frontend `config.js`, secrets/workers/payments, a security checklist, and a live smoke-test script).
4. Re-zipped all four deliverables (backend, dashboard, owner console, landing).

## Final state
🟢 Backend (153 files, 0 syntax errors) — auth (password/code/2FA/reset), tenants, channels, inbox (2-way + read), payments registry, analytics, owner endpoints, AI hybrid, workers.
🟢 Tenant dashboard — full live (auth incl. 2FA + reset, all core views).
🟢 Owner console — role-gated live auth + financial/operational core; market-research panels empty-in-live by design.
🟢 Landing — live lead-capture + CTAs.
🔴 Your CI/CD is the gate (offline here): install → typecheck → build → migrate (0000–0013) → `create-owner` → seed (optional) → test → smoke per `GO-LIVE.md`.

---

## Batch 13 — cross-frontend shared resources: Appido plan catalog (owner → landing + dashboard)

The founder's example, engineered end-to-end so the owner console is the single source of truth for
subscription pricing and the landing + dashboard update automatically.

**Backend**
- `appido_plans` catalog table (migration `0014`, seeds start/pro with bilingual features). `subscriptions.plan` widened enum→text so owner-defined plans are subscribable; re-grant for `appido_app`.
- `PlansService` + public `GET /v1/plans` (no auth) + owner `GET/POST/PATCH/DELETE /v1/owner/plans` (`platform:overview`). Delete = soft (active=false).
- `billing.service`: `subscription` returns the live catalog; `checkout` validates the plan against the catalog and uses the **DB** price (hard-coded `APPIDO_PLANS` demoted to a fallback). `createSubscriptionCheckout`/`activateSubscription` accept a pricing override + any plan key. `CheckoutDto` loosened to a validated string.

**Owner console** — Settings "Plans" tab wired live: loads `GET /v1/owner/plans`; create/edit/activate call the API and refresh. (`http.ts` gained `send()` for PATCH/DELETE + an `ownerPlans` client.)

**Landing** — `lib/plans.ts` server-fetches `GET /v1/plans` with ISR (`revalidate: 300`); `app/[lang]/page.tsx` passes plans to `Pricing`, which builds the Start/Pro tiers from the live catalog (prices always live; fa/en features live, other locales fall back; marketing-only "Scale" tier stays in the dict). Prices are in the SSR HTML for SEO/AEO and refresh automatically.

**Dashboard** — `api.plans()` added; `ChannelBilling` renders the live catalog and, in live mode, calls real `billing.checkout(planKey)` (gateway redirect); demo keeps the local sim.

**Also** — converted 76 pre-existing Persian digits in the landing `fa` dictionary to English (digit invariant).

**Verified** — backend 157 files 0 syntax errors; owner-console 17, dashboard 120, landing 25 — all 0 syntax errors; non-English digits across all frontends = 0. Re-zipped all four.

**Audit** — `CROSS-FRONTEND-FLOWS.md` catalogs every other cross-frontend shared flow (gateway policy, trial length, onboarding script, governance, leads, subscription-status display), each with its current state and the exact backend connection to build, in priority order.

---

## Batch 14 — gateway policy · Telegram command room · AI coordination · landing support widget

### 1. Platform gateway policy (owner → all tenants)  ✅
- `appido_gateway_policy` table (migration `0015`). `PaymentsService` gains `gatewayPolicyMap`/`catalogWithPolicy`/`listGatewayPolicy`/`setGatewayPolicy`; tenant `GET /v1/payments/methods` now returns `platformEnabled`, and credential creation is rejected for a platform-disabled method.
- Owner `GET /v1/owner/gateway-policy` + `PUT /v1/owner/gateway-policy/:method` (`platform:overview`).
- Owner console "Gateways" tab wired live (loads policy, toggle confirms then calls the API, add-gateway hidden in live). Dashboard `PaymentGateways` hides platform-disabled gateways.

### 2. Telegram bot — full connect + command room  ✅ (backend already built; dashboard wired)
- Backend was complete (verify-token / connect+setWebhook / status / disconnect / `/tg/:channelId` webhook → BullMQ ingest).
- Dashboard `ChannelWizard` now does the REAL flow in live: step 3 calls `verify-token` (getMe, shows @username), step 5 calls `connect` (stores the token, registers the webhook). `connectChannel` reloads channels from the backend instead of appending a fake one.
- New `BotStatus` card (replaces the hard-coded Telegram card) — live webhook health, pending-update backlog, last error, and disconnect — wired to `GET /v1/telegram/status` + `disconnect`. The dashboard is now the bot's command + monitoring room. i18n keys added across all 5 locales.

### 3. AI coordination (tenant dashboard ↔ owner console)  ✅
- The channel's AI config is the single backend truth: new `PATCH /v1/channels/:id/ai` (aiModel/aiEnabled/aiBudgetCents, tenant-RLS, `tenant_admin`). `GET /channels` also returns `aiBudgetCents`.
- Dashboard `AgentView` loads the active channel's model and persists model changes via the PATCH (optimistic, reverts on failure).
- `GET /v1/owner/tenants` now returns each tenant's `aiModel`/`aiEnabled`; the owner console `TenantControls` shows the tenant's real active model + enabled state (even when the richer per-service list is empty in live). Per-service AI model config remains a documented future layer (needs a per-service backend model).

### 4. Landing support widget  ✅
- Backend public advisor: `ai.service.advisorPublic()` + `POST /v1/ai/advisor-public` (no auth, no tenant, `@Throttle` 20/min) with a marketing system prompt in the visitor's chosen language.
- Landing `SupportWidget` (ports the dashboard advisor): auto-opens after 10 seconds; the FIRST message is a language picker chosen by clicking inside the chat; after the pick the conversation continues in that language via `/api/advisor` → the public endpoint. Mounted in `app/[lang]/layout.tsx`; styled in the 5-color palette; RTL for fa/ar.

**Verified** — backend 159 files 0 syntax errors; owner-console 17, dashboard 121, landing 27 — all 0 syntax errors; non-English digits = 0 across backend migrations + all edited frontend files. All four re-zipped.

---

## Batch 15 — by priority: free-trial length · subscription-status display · leads list

### 3. Free-trial length (owner → landing + dashboard)  ✅
- Reusable `appido_settings` key-value table (migration `0016`, seeds `trial_days=14`). `SettingsService` + public `GET /v1/settings` (`{ trialDays }`) + owner `GET/PUT /v1/owner/settings` (`platform:overview`).
- Owner console Settings trial stepper loads + persists live. Dashboard `ChannelWizard` uses live `trialDays` for the free-trial duration. Landing fetches `/v1/settings` (ISR) and interpolates the live number into the hero CTA + pricing sub (render-time, no dict edits).

### 4. Subscription-status display (dashboard)  ✅
- `SettingsView` loads `GET /v1/billing/subscription` (the live DB-backed subscription) and shows the real plan name, price, and days-left, overriding the seeded channel plan; falls back to the channel/demo values when there is no live subscription.

### 5. Leads list (owner, read-only)  ✅
- `GET /v1/owner/leads` returns recent landing analytics events (`analytics_events`), flagging likely leads (a contact in props, or an intent-style event name).
- Owner console "Market Intel" view gains a live "Recent landing leads" card (shown only in live; honest empty state when none).

**Verified** — backend 163 files 0 syntax errors; owner-console 17, dashboard 121, landing 28 — all 0 syntax errors; non-English digits = 0. All four re-zipped.

**Remaining (per CROSS-FRONTEND-FLOWS.md):** onboarding AI script (#7) and governance (#8) — larger, need AI-pipeline / enforcement design; and the owner's richer per-service AI model layer (needs a per-service backend model). These are documented, not built.

---

## Batch 16 — Onboarding script + Governance (rollout steps 1–3 of 7)

Approved defaults (board): platform-global script + channel opt-out · prompt-section playbook ·
`pii_redaction=mask_before_llm` default · consent flags default OFF · retention default 0 (no auto-delete) ·
`residency=global` + seam (infra-gated) · DSAR=JSON + cascade delete.

### Step 1 — Onboarding script  ✅
- `appido_script` table (platform, NO RLS) + `customers.profile jsonb` (lead answers) + `channels.onboarding_enabled` opt-out. Migration `0017` (seeds a 3-question default playbook, bilingual).
- `ScriptService` + owner CRUD `GET/POST/PATCH/DELETE /v1/owner/script` + tenant read `GET /v1/ai/script` + opt-out via `PATCH /channels/:id/ai {onboardingEnabled}`.
- Owner console "Script" tab wired live (load / add / edit / pause-toggle persist to backend).

### Step 2 — AI playbook enforcement  ✅
- `buildSystemPrompt` gains an optional `onboarding` section (questions + instruction to ask naturally, one at a time, in the customer's language, and call a tool per answer) — additive, never overrides `BASE_GUARDRAILS`.
- New agent tool `record_lead_answer({key, answer})` persists onto `customers.profile`.
- `ai-reply.ts` worker loads the active script (60s cache), passes only the **unanswered** questions when the channel hasn't opted out.

### Step 3 — Governance policy  ✅
- Policy stored in `appido_settings` KV: `require_optin`, `ai_requires_consent`, `pii_redaction`, `data_retention_days`, `residency` (typed defaults + validation in `SettingsService`).
- Owner `GET/PUT /v1/owner/governance` (every change → `auditLog`) + tenant read `GET /v1/governance`.
- Owner console "Governance" tab wired live (opt-in → `require_optin`; PII toggle → `mask_before_llm`/`off`; residency toggle → `eu`/`global`).

**Verified** — backend 169 files 0 syntax errors; owner-console 17 files 0 syntax errors; non-English digits = 0. Backend + owner-console re-zipped.

### Remaining (steps 4–7)
4. `customer_consent` table + consent capture + **marketing** consent gate (`growth.ts`).
5. `redactPII` util + **LLM-path** redaction (`ai-reply.ts` + `ai.service`) — highest-risk gap.
6. Retention purge worker + DSAR export + cascade delete endpoint.
7. Residency routing (**infra decision required** — app-layer seam only).

Dashboard polish (optional): surface `GET /v1/ai/script` (what the AI asks) + `GET /v1/governance` + a per-channel onboarding toggle.

---

## Batch 17 — Governance rollout steps 4–7 (complete)

### Step 4 — Consent + marketing gate  ✅
- `customer_consent` table (tenant-scoped, **RLS**) — migration `0018`. Per-customer, per-purpose (marketing | ai | analytics), unique on (tenant, customer, purpose).
- Tenant endpoints `GET/POST /v1/customers/:id/consent` (operator/bot records consent; customer-ownership checked under RLS).
- **Enforcement:** `growth.ts` campaign worker loads `require_optin` (cached) and, when ON, only sends to customers with granted `marketing` consent — others recorded as `skipped_no_consent` and counted in campaign stats.

### Step 5 — PII redaction  ✅
- `packages/ai/src/privacy.ts → redactPII()` / `redactForLlm()` — masks emails, card-like, phone-like, and long id numbers; keeps short business numbers (verified: prices/quantities preserved).
- **mask_before_llm** (default): `ai-reply.ts` redacts the conversation history before it reaches the LLM.
- **mask_at_rest**: `tg-ingest.ts` redacts the inbound body before storing (operator inbox then sees masked too).
- Both gated on the cached `pii_redaction` policy; `off` is pass-through.

### Step 6 — DSAR export + erasure + retention  ✅
- `GET /v1/customers/:id/export` — machine-readable JSON (customer + messages + events + consent + transactions). `DELETE /v1/customers/:id` — right-to-erasure via FK cascade; audited (`customer.delete`).
- Nightly `maintenance` worker (`retention.ts`) purges messages/events older than `data_retention_days` across all tenants (platform context). `0` = keep forever (default) → no-op.

### Step 7 — Residency routing seam  ✅ (infra-gated)
- `models.ts → routeModel(model, region)` + `REGION_MODELS` map (empty by default). `ai-reply.ts` loads the cached `residency` region and routes the LLM model through `routeModel`. Pass-through until infra registers region models. **True residency still requires infra** (regional LiteLLM + regional DB/queues) — honestly NOT claimed from app code.

### Dashboard wiring
- `api.ts`: `setChannelAi` gains `onboardingEnabled`; `data.listConsent/setConsent/exportCustomer/deleteCustomer`; top-level `governance()` + `aiScript()` reads. `ApiChannel` gains `onboardingEnabled`.
- `InboxView`: per-customer **marketing-consent** chip in the chat header (live only) — load + toggle, drives the campaign opt-in gate. New i18n keys `inbox.consent/consentOn/consentOff` across all five locales.

### Tests
- `ai.spec.ts` updated: tool list now asserts the 8th tool `record_lead_answer`; added tests for the onboarding playbook section, `redactPII`/`redactForLlm`, and `routeModel` (pass-through + override).

**Verified** — backend 171 files, dashboard 121 files, owner-console 17 files — all 0 syntax errors; non-English digits = 0. Backend + dashboard re-zipped; owner-console unchanged since Batch 16.

### Remaining (minor, optional)
- Dashboard read-only displays for `aiScript()` (what the AI asks) + `governance()` (policy the tenant operates under), and a per-channel onboarding opt-out toggle in AgentView (backend + api ready).
- An optional `set_consent` agent tool so the AI can capture explicit consent in-conversation (today consent is operator-recorded).
- CI remains the real gate: install → typecheck → build → migrate (0000–0018) → create-owner → test → smoke.

---

## Batch 18 — AI-consent capture + dashboard completion (optional items closed)

### set_consent agent tool + AI-consent gate  ✅
- New agent tool `set_consent({purpose, granted})` — records the customer's **explicit** consent in-conversation (source "ai"); spec warns the agent to call it only on a clear yes/no, never inferred.
- `buildSystemPrompt` gains `requireAiConsent` → emits a **consent gate** instruction (disclose AI, ask, record via set_consent, or escalate on decline). Additive — still under `BASE_GUARDRAILS`.
- `ai-reply.ts` loads `ai_requires_consent` (cached) + the customer's current `ai` consent; sets `requireAiConsent` only when the policy is on and consent is not yet granted. This closes the loop: consent can now be captured by the AI, not only the operator.

### Dashboard — AgentView
- New **Onboarding** card: a per-channel opt-out toggle (`onboardingEnabled` via `setChannelAi`) + a read-only list of the live onboarding questions (`api.aiScript()`, shown in the user's language). `lang` is now passed to `AgentView`.
- i18n keys `ag.onboarding/onboardingNote/onboardingOptOut` added across all five locales.

### Tests
- `ai.spec.ts`: tool list now asserts 9 tools (adds `set_consent`); added a test that the consent-gate text appears only when `requireAiConsent` is set.

**Verified** — backend 171 files, dashboard 121 files — 0 syntax errors; non-English digits = 0. Backend + dashboard re-zipped.

### Single remaining optional item
- A read-only **governance policy** card in the tenant dashboard (the policy the tenant operates under). `api.governance()` is wired and ready; only the informational UI + its labels remain. Deferred as low-value (the owner manages governance; tenants experience it through behaviour). Everything functional across flows #7 and #8 is complete and enforced.
