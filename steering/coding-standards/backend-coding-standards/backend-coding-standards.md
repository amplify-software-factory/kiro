---
inclusion: manual
---
IDs: backend §1 §2.3 §5 §7 §9.1 §10 §12 §13 here · §2.1 §2.2 §2.4 §6 → backend-infra-standards.md · §3 §9.2 §9.5 → backend-data-standards.md · §4 §8 §11 → backend-functions-standards.md · §9.3 §9.4 → backend-ci-standards.md

Every backend coding task runs `four-pass-flow.md`, asked for or not.

## 1. Stack
Amplify Gen 2 (CDK, TS) · Cognito (identity + groups) · AppSync (GraphQL) · DynamoDB (Streams on) · S3 (entity-scoped zones) · Lambda Node · TS strict. OpenSearch / Bedrock only when the product needs them (§11).
- Repo root is CommonJS; `amplify/package.json` sets `"type": "module"` (ES imports). Never mix.
- `pnpm sandbox` = personal sandbox on real AWS. `pnpm release` = `main` → `prod` merge + push.

## 2. Architecture
### 2.3 Layout
```
amplify/
├── auth/resource.ts        defineAuth()
├── data/resource.ts        defineData() + schema
├── data/enums.ts           centralized enums
├── data/custom-types.ts    shared custom types
├── data/*-resolver.{js,ts} custom resolvers (§3.12)
├── functions/[name]/       one folder per Lambda (§4)
├── storage/resource.ts     defineStorage()
├── config/*-config.ts      infra config modules (§2.2)
├── backend.ts              thin orchestrator (§2.1)
└── package.json            { "type": "module" }
```
- Imports inside `amplify/` are relative, no path alias (exception to universal §8.2): no pre-deploy gate checks the function bundler's alias resolution; it fails at `pipeline-deploy`.
- `$amplify/*` in `tsconfig.json` is Amplify's generated-module path; never extend it.

## 5. Auth (Cognito)
### 5.1
Cognito holds only login identifiers + attributes driving group assignment. Profile fields/preferences live on the DynamoDB `User` model. Never a Cognito custom attribute for a profile field (immutable, capped, inflates every JWT).
### 5.2
Groups lowercase (e.g. `admin` `moderator` `support`), inline in `auth/resource.ts` (`auth/` must not import `data/`; any `data/` copy synced by review). Adding/removing a group = breaking change, approval (§12), coordinated client update.
```
Role       who is this actor?   account-type enum, Cognito groups
Audience   who may see this?    *Visibility enum
Lifecycle  what state is it in? *Status enum
```
Never conflate them. Resolve audiences at read time through one shared helper (`isStaff(event)`), never inline group-string checks.

## 7. Privacy
Schema-level redlines. Jurisdiction specifics need approval (§12).
### 7.1
Store the minimum: precise `latitude`/`longitude` → derive coarse `ipCountry`/`ipRegion` server-side, discard source · raw `ipAddress` → retention-bounded logs only · no device/browser fingerprints · ID-document numbers never in DynamoDB (image in a private staff-read S3 zone) · throttle `lastSeenAt` (e.g. once/day); per-event analytics → a retention-bounded tool.
### 7.2
Consent/legal-acceptance records append-only: never updated/deleted; withdrawal = new record; current = latest by timestamp; model omits `update`/`delete` from authorization.
### 7.3
PII fields excluded server-side via field-level auth even when the model is readable by any authenticated user · search index exposes fields by allowlist (§11.1) · sensitive S3 docs owner + staff only, never `guest`/`authenticated`.
### 7.4
Logs, traces, error trackers carry the id only (universal §6): never email, phone, name, IP, location, token values. An AI handler never logs full user prompts at info.
### 7.5
Retention in the model JSDoc: forever (audit, consent, financial) · TTL'd (idempotency keys, OTPs, data-subject requests) · anonymized after N years. New PII model without a retention answer needs approval (§12).

## 9. Deployment
### 9.1 Branches and environment
- Branch = environment: `main`, `prod` (release-only); both auto-deploy (universal §13.1). Never push `prod` directly.
- `amplify/config/deploy-env.ts` derives `ENVIRONMENT` + `IS_PRODUCTION` from `$AWS_BRANCH`, throws for any other branch.
- After a push, read the build result; it is part of pushing.

## 10. Docs
```
docs/decisions/        the few big decisions, only when permitted (universal §9.6)
docs/postmortems/      blameless, YYYY-MM-DD-slug.md
docs/troubleshooting/  one runbook per issue: symptoms → cause → fix → prevention
docs/do-not-do.md        lessons never to repeat
```
- `defineAuth`/`defineData`/`defineStorage`/`defineFunction` get a comment only for an operational gotcha (`WARNING`, universal §9.1).

## 12. Needs human approval
- Deleting/renaming a model or GSI.
- Changing authorization on an existing model.
- Adding, removing or renaming a Cognito group.
- Granting `delete` at the app layer; a new PII model, or jurisdiction-specific privacy handling.
- Deleting an S3 zone or widening its access.
- A MAJOR Amplify dependency bump.
- Pushing `prod` directly, or `ampx sandbox delete` on someone's environment.
- Anything in `docs/do-not-do.md`.
- Any schema, auth, group or money change: confirm before acting.

## 13. API protocol
Every caller (web, mobile, API client) predicts the same three things: operation shape, success shape, error shape.

### 13.1 Operation shapes
```
create[Subject](…)                         a new record; dryRun: true previews, writes none     createOrder
update[Subject](id?, …optional fields)     edit fields: omitted = unchanged, null = clear       updateProfile
manage[Subject](id, action, …action args)  every other act on an existing record                manageOrder(orderId, action: CANCEL)
record[Fact](…)                            append-only fact                                     recordPayment
request[Subject](…)                        a grant used later (an upload URL)                   requestAssetUpload
get/read/list/search[Subject](…)           reads                                                readOrder, listOrders
```
- `action: [Subject]Action` enum, values are verbs (`ARCHIVE`, `FOLLOW`); on/off pair = two verbs (`HIDE`/`SHOW`); setting a value = `SET_[FIELD]` + an arg named for the field.
- Action args flat and optional (GraphQL has no input unions). Each action lists the args it `accepts`; another action's arg → `ACTION_ARGUMENT_NOT_ACCEPTED`, a missing one → `ARGUMENT_REQUIRED`.
- Name the subject, never the caller: `list/get/manage[Subject](accountId?)`, omitted = the caller's, an id it may not see = `[MODEL]_NOT_FOUND`; guest-readable read with hidden/missing parent = `null` or empty page, never an error (`readOrder`, `listOrderItems`). No `My`/`Own`/`Self` in an operation or action name (`listMyNotifications` breaks once an admin reads another account's inbox). Exceptions: `manageAccount` (caller's account, no id) · `manageRelationship(targetUserId)` (caller's edge).
- Bootstrap exceptions (no normal actor yet): `ensureUserRecord`.
- Before adding a field, check it is not an action of an existing `manage[Subject]`. Fold a variant in only if `/api.md` stays clear.

### 13.2 Success shape
`manage[Subject]` returns `Manage[Subject]Result`: `action` (echo) · `outcome: ActionOutcome` (`APPLIED` | `UNCHANGED`) · `[subject]Id` · the state fields the actions change (null where an action does not touch them). No-op = `UNCHANGED`, never an error.

### 13.3 Error shape
```
errorType   the code: UPPER_SNAKE [SUBJECT]_[CONDITION], specific, stable once shipped
message     one fixed sentence from the catalog; never user content
errorInfo   category · retryable · retryAfterSeconds · hint (the exact next call) · fieldErrors · details · docsUrl · requestId
```
- Codes in one catalog, `functions/shared/api-error-catalog.ts`, published per environment to `platform-config/backend-config/{env}/api-errors.json` (`scripts/ci/export-api-error-catalog.mts`), rendered at `/api/errors`. Categories: `INVALID_ARGUMENT` `UNAUTHENTICATED` `PERMISSION_DENIED` `NOT_FOUND` `CONFLICT` `RATE_LIMITED` `UNAVAILABLE` `INTERNAL`.
- Throw `apiError(code, { details, fieldErrors })`; anything else → `INTERNAL` (logged in full, never echoed). Lambda timeout/crash arrives as `UNAVAILABLE`.
- A record the caller may not see = the same `[MODEL]_NOT_FOUND` as a missing one (never confirm a hidden record exists).
- Never in an error: user-supplied text, PII, secret values, a hint that a hidden record exists.
- `details`: our values only (ids, limits, allowed values, current state).
- Tests assert code and category, never message text.

### 13.4 Smoke proof
`pnpm smoke [suite …]` runs `scripts/smoke/suites/[subject].mts` against `main` (`--target sandbox`; prod only with `--confirm-prod` after a person said yes); `--keep` leaves the writes, `--list` names the suites (`scripts/smoke/README.md`).
- New/changed operation adds its smoke cases in the same commit: success shape, `UNCHANGED` no-op, each refusal with its category.
- A deploy changing an operation is done when its suite is green on `main`.
- `suites/access.mts`: every generated query + custom reads/writes, as guest, stranger, another account, vs seeded private/deleted content; fails on any seeded id or email. Run after any auth, model or new-read change.
- `amplify/__tests__/architecture.test.ts` (in `pnpm test`) fails an operation no suite calls, a Lambda key without its folder or config, a store importing a store.
- Suites run A–Z, never depend on another's writes. Every write registers its undo in the `ledger` (API first, else a keyed delete, never a scan).
- A suite passes twice in a row: standing accounts (`backend/.env` `SMOKE_*`) carry state, so a first-time transition or once-per-pair write uses a freshly created account.

### 13.5 Where an operation lives
```
field     data/operations/[domain]-operations.ts         grep '  manageOrder: a$'
Lambda    the handler's key, kebab-cased                  invokeLambda('manageOrder') → functions/manage-order/
code      handler.ts route table → actions/[verb-subject].ts (§4.7)
I/O       [table]-store.ts in the same folder (§4.6)
infra     config/[lambda]-config.ts                      config/manage-order-config.ts
tests     __tests__/ mirrors the source (§8)            actions/cancel-order.ts → __tests__/actions/cancel-order.test.ts
smoke     scripts/smoke/suites/[subject].mts             suites/order.mts
```
