---
inclusion: manual
---
backend §4 §8 §11 (index: backend-coding-standards.md)

## 4. Lambda functions (`amplify/functions/`)
Each Lambda is permanent infra (deploy unit, log stream, IAM role, alarm surface).

### 4.1 When to add one
Only if ≥1 holds; cite which in the PR:
1. **Atomicity across tables**: two+ writes succeed/fail together (`TransactWriteItems`).
2. **Server-side authorization or state-machine guards** the schema can't express.
3. **DynamoDB Streams consumer.**
4. **Cognito / AppSync integration**: triggers, conversation handlers.
5. **External call with server-only credentials**: payment gateway, AI provider.
6. **Scheduled or long-running work**: cron, batch reconciliation.

- External calls (AI, search, gateways) through dedicated Lambdas, never the main API path.

Don't when the frontend can serialize the action, an existing stream consumer can absorb it, or the generated resolver works. Three+ hops is a smell (universal §1.2 rule 9).

### 4.2 Folder and `resource.ts`
```
functions/[kebab-name]/
├── handler.ts
├── resource.ts   defineFunction({ name, entry, timeoutSeconds, memoryMB, resourceGroupName })
├── env.ts        Zod-validated runtime env (universal §12.2)
└── __tests__/
```
- Folder + `name` kebab; exported const camelCase.
- **Group by aggregate root; merge by default.** Root = the model an operation's subject id names, plus its children (rows keyed by its id existing only under it: items and payments under `Order`, participants and messages under `Thread`). Every operation on a root (create, update, manage, record, its reads) is served by `manage-[root]`: `manage-order`, `manage-chat-thread`.
- **Out of the group only with a reason, one line beside its `defineFunction`:** guest-reachable (holds no write grant it doesn't need: `read-product`) · external or paid call (own timeout, memory, cost: `search-products`) · stream consumer, named for its effect (`index-product`) · Cognito trigger · bootstrap, no actor yet (`ensure-user-record`). Never a reason: AppSync resource counts (per field, not per Lambda, §4.7) or a long file (split the file, §4.6).
- Always set `timeoutSeconds` + `memoryMB`; one-line why only for an off-norm value.
- `resourceGroupName`: `'data'` for Streams/AppSync, `'auth'` for Cognito triggers, else omit (avoids nested-stack cycles).

### 4.3 Handler anatomy
```
1 header comment only for a why (universal §9.1)  4 module-scope SDK clients (never per call)
2 imports                                       5 pure helpers A–Z
3 env from ./env (cold start)                   6 typed handler (DynamoDBStreamHandler, AppSyncResolverHandler<A,R>, …)
```
Body: universal §4.2.

### 4.4 Errors, logging, SDK
- Errors: Streams/EventBridge → rethrow (retry); AppSync → `apiError(code)` through `serveRoute` (backend §13.3); Cognito triggers → catch + log, don't block sign-in unless authoritative.
- Logger = `console.*` with a structured object: `console.log('synced', { indexed, skipped })` (universal §6). No PII/tokens.
- Env via `env.ts` (universal §12.2).
- SDK: `@aws-sdk/client-*` + `@smithy/*`, externalized, not bundled. Deps light.
- Stream re-drive = no-op: with `reportBatchItemFailures` already-applied records return; idempotency condition failure = success.
- A `Query` that must see every row pages on `LastEvaluatedKey` under an explicit cap (`MAX_PARTICIPANT_PAGES`). Bare `Limit` only when the first page is the answer.
- Every list takes `limit` via `readPageLimit(args.limit, ORDER_DEFAULT_LIMIT)` (`shared/read-page-limit.ts`): 1–100 everywhere; absent = route default; above 100 = served as 100; below 1 or fraction = `ARGUMENT_INVALID` on `limit`. Default = a `[SUBJECT]_DEFAULT_LIMIT` const in the file serving the route, listed in `/api.md`; never a local clamp.
- A list that can outgrow a page takes `nextToken` (`page-token.ts`), returns `[Subject]Page { items, nextToken }`; a top-N list (`searchProducts`, `listTopProducts`) says so in `/api.md`. A total on a page (`totalUnreadCount`) is the account's counter, never a sum over one page.

### 4.5 Shared helpers (`functions/shared/`)
- Pure cross-Lambda logic, tested in `shared/__tests__/`; add only to replace existing duplication (rule of three, universal §1.1).
- Files under `amplify/` kebab-case; a one-function file is its name in kebab (`read-caller-id.ts` → `readCallerId`).
- May import SDK commands/types; never constructs a client or reads env (caller passes the client). Exceptions: `actor-store.ts` (the resolve-actor read), `parse-env.ts` (what every `env.ts` delegates to).
- Every ±1 on a counter of an existing row via `build-counter-update.ts` (floors at zero); never hand-write `if_not_exists(...) + :delta`. Exceptions keep their own expression: an upsert creating its row (`Tag.productCount`, `ProductView.viewCount`, `ReportDailyCounter.count`; increment only, no `attribute_exists(id)`) and a two-field move (a vote flip, same floor guard on the decremented field).
- Lost race = `isConditionFailure` (`shared/condition-failure.ts`), never `instanceof ConditionalCheckFailedException`. A loop retrying any `TransactionCanceledException` checks that name beside it and comments why.

### 4.6 Store modules: one per table
A merged Lambda stays splittable: moving a table moves files, not code.
- `[table]-store.ts`, table in kebab (`thread-participant-store.ts`): the only file naming that table's env key, keys and conditions, and the folder's only SDK importer for it. Store owns what the table can do; actions own when.
- Stores never import stores. Actions and `[subject]-access.ts` compose them (an action's store imports = its table map).
- Cross-table write: each store exports item builders (`buildPutMessageItem(…)` → `TransactWriteItem`); the action hands them to `transact.ts`, the Lambda's one `TransactWriteCommand` sender; `failedConditionIndexes` (`shared/condition-failure.ts`) names the item whose race was lost. A Lambda's stores share one `document-client.ts`. A cross-table transaction pins its tables to one Lambda.
- Split a store past ~400 lines by table, never by operation. One-route Lambda over one table may keep I/O in `handler.ts` (`aws-sdk-client-mock`).

### 4.7 Operation-serving Lambdas
Every AppSync operation is `.handler(invokeLambda('<lambdaKey>'))` (`data/invoke-lambda.ts`): one shared data source per Lambda (`config/lambda-data-sources-config.ts`), one protocol resolver (`data/invoke-lambda-resolver.js`). Never `a.handler.function`: six `FunctionDirectiveStack` resources per field (capped at 500), no `errorInfo`.
- WARNING: sole exception (Amplify-forced): an `allow.guest()` field stays on `a.handler.function` (transformer refuses identityPool auth on `a.handler.custom`). Its refusals travel as `CODE: message`; `serveRoute` serves both. Comment the field with the reason. Keep guest fields few.
```
functions/manage-order/
├── handler.ts              route table + serveRoute, nothing else
├── actions/                one file per unit of work, verb-first: cancel-order.ts → cancelOrder(actor, args)
├── [subject]-access.ts     the reads every action makes before it writes, mapped to codes (readOwnOrder → ORDER_NOT_BUYER)
├── [subject]-policy.ts     pure rules used by ≥2 actions, tested
├── [table]-store.ts        one per table, the only SDK importer for it (§4.6)
├── transact.ts             the one cross-table TransactWriteCommand sender (§4.6)
├── env.ts  resource.ts
└── __tests__/              handler.test.ts (dispatch, callers, errors) · actions/[action].test.ts · [subject]-policy.test.ts
```
```typescript
const manageOrderActions = {
  CANCEL: { callers: ['user'], run: cancelOrder },
  SET_STATUS: { accepts: ['status'], callers: ['staff'], run: setOrderStatus },
} satisfies ManageRoute['actions']
const routes = { manageOrder: { actions: manageOrderActions }, updateOrder: { callers: ['user'], run: updateOrder } } satisfies RouteTable
export const handler = (event: unknown, context: Context) => serveRoute({ context, event, lambdaName: 'manage-order', routes })
```
- `serveRoute` (`shared/serve-route.ts`) is the one pipeline: field + action → caller kind (e.g. `user` · `staff` · `guest`, guest only with `public: true`) → `resolveActor` (the caller's account and status) → `run(actor, args, identity)` → log → envelope. Actions never catch to reword, never log the served field.
- Each action copies its operation's caller posture exactly; widening = auth change (backend §12). Test each refused caller kind.
- Actions never import actions. Shared rules → `[subject]-policy.ts`; I/O → `[subject]-store.ts`; across Lambdas → `shared/` on the third repetition (§4.5). No generic factory over look-alike actions (`FOLLOW`, `BOOKMARK`, `BLOCK` stay separate).
- Action file: named for its act, no header (codes are in its tests); guards → setup → core → side effects; ≤ ~60 lines per function; one `AuditLog` entry per transition; partial update writes every given field or none.
- One-route Lambda may keep logic in `handler.ts` until a second route arrives.
- Return the state after the call, not a message: `{ outcome, postId, status }`. No-op → `UNCHANGED` with current state, never a refusal.
- Refusal order: arguments (`ARGUMENT_*`) → existence and audience (`[MODEL]_NOT_FOUND`) → authorship (`*_NOT_AUTHOR`) → state (`*_NOT_OPEN`, `*_STATUS_LOCKED`). A store maps a lost condition to the code of the race it can lose.

## 8. Testing
Vitest; `aws-sdk-client-mock` for AWS SDK; `vi.mock()` otherwise; tests in `__tests__/`. Every Lambda ≥2 tests; every pure helper a test per branch; don't chase coverage.
```
Lambda handlers                    yes: happy path + edge case
pure helpers                       yes: per branch
Zod env schemas                    yes: valid + each invalid shape
custom JS resolvers                when a harness exists
backend.ts, resource.ts, config/*  no (synth catches)
```
- One test file per source, same relative path (`actions/cancel-order.ts` → `__tests__/actions/cancel-order.test.ts`); `handler.test.ts` = dispatch, caller kinds, cross-cutting rules. Shared mocks/fixtures in one `__tests__/[subject]-harness.ts` with `useHarness()` (`manage-order/__tests__/order-harness.ts`); action tests drive the handler through it.
- Events from `routeEvent(field, args, { identity, envelope })` (`shared/__tests__/route-event.ts`, pinned to `invoke-lambda-resolver.js`); `servedBy(handler)` unwraps the envelope; refusals asserted as `expect(await refusalOf(call)).toEqual({ category, code })`. Never an inline event. Guest field: `envelope: false`, category `null`.
- Env-validated handlers: set `process.env.*` in `beforeAll`, then `await import('../handler')`.
- Live smoke: backend §13.4.
- Reset mocks in `beforeEach`; no shared state. Flaky → fix the race or delete.

## 11. Add-ons (only when needed)
### 11.1 Search (OpenSearch)
- DynamoDB Streams → sync Lambda → OpenSearch bulk API. Never dual-write from the client.
- Index names lowercase `[project]-[model]`.
- Mapping = projection allowlist: sync Lambda strips records to mapped fields; unmapped never reaches the index (PII gate §7.3, fails closed).
- APPSYNC_JS resolvers: §3.12.

### 11.2 AI (Bedrock)
- `a.conversation()` → handler on a Bedrock application inference profile ARN, not a raw model id.
- System prompt = array of short sentences ending in a guardrail line; never revealed.
- Tools scoped to minimum models; prefer read-only; writes need explicit confirmation.
- Set `maxTokens`; log token counts, never prompt text (§7.4); bound tool loops (universal §1.2 rule 2).
