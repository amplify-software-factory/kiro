---
inclusion: manual
---
backend §3 §9.2 §9.5 (index: backend-coding-standards.md)

## 3. Data layer (`amplify/data/`)
Query-first: list the product's queries, then shape keys/GSIs. Unplanned query = new GSI (capped, duplicates writes) or a scan; avoid scans. One table per model: denormalize/snapshot (§3.5), no single-table tricks. Full-text/fuzzy → OpenSearch (§11.1), never a scan.
### 3.1 Enums and custom types
- Enums in `enums.ts`, custom types in `custom-types.ts`, spread into the schema (`...enums, ...customTypes`). Never inline `a.enum(...)` or `a.customType(...)` in a model.
- Enums own domain vocabulary for clients (universal §3.5); comment a value only when its name can't carry its meaning.
- Enum when the value space is closed and ops/legal-bound; string when unbounded or changing often (each value = deploy + coordinated client update).

### 3.2 Models
```typescript
Order: a
  .model({
    id: a.id(),
    ownerUserId: a.id(),            // FK a.id(), never a.string()
    // ─── Domain fields ───
    status: a.ref('OrderStatus'),
    createdAt: a.datetime(),
    updatedAt: a.datetime(),
    owner: a.belongsTo('User', 'ownerUserId'),   // relationships last
  })
  .secondaryIndexes((index) => [/* §3.3 */])
  .authorization((allow) => [/* §3.4 */])
```
- FK `a.id()` · dates `a.datetime()` · money `a.integer()` (§3.8).
- WARNING: a DynamoDB TTL attribute is `a.timestamp()` (epoch seconds), never `a.datetime()` (ISO string silently ignored, nothing expires, no tool catches it). Every `expiresAt` is a TTL candidate; type it at declaration. Renaming a TTL attribute = two-step deploy (disable TTL, re-enable on the new name).
- Group fields with `// ─── Section ───`; relationships last.
- Model JSDoc holds only what fields can't say: retention (§7.5) and the read each GSI serves (§3.11), a line each.

### 3.3 GSIs
Chain `.sortKeys([...])` → `.name('PascalCaseIndex')` → `.queryField('camelCaseQuery')`. Sort keys nearly always include `createdAt`. Name the read each GSI serves in the model JSDoc (§3.2). Naming: §3.10 last row.

### 3.4 Authorization
- User-owned default: `allow.authenticated().to(['read'])` + `allow.owner().to(['create','read','update'])`. Public records add `allow.guest().to(['read'])`.
- WARNING: `disableOperations(['queries'])` keeps `.queryField` index queries; they run under model rules. Lambda-gated model (e.g. `Order`, `OrderItem`) = no guest/authenticated/custom read rule, model or field; owner + staff + IAM only. Proof: `pnpm smoke access`.
- Never grant `delete` at the app layer; deletes via an admin Lambda, the console, or an S3/TTL lifecycle. Overriding needs approval (backend §12).
- A Cognito group in only ONE `allow.groups` rule per `.authorization` block; union verbs per group (`['support'] → read` + `['admin','moderator'] → read, update, delete`). Duplicates fail the whole schema: `@auth <Model>:userPools:staticGroup:<group>:cognito:groups already exists`. `tsc`/Biome/`schema:check` miss it; guards: `amplify/data/__tests__/group-authorization-rules.test.ts` (in `pnpm test`) + `pnpm synth:check` (§9.3).
- Field-level trap: transformer refuses with `Found model "X" with required fields ["…"] missing field-level authorization rules` only when all three hold: a non-null field · a role reading the model can't read that field · subscriptions on. NOT every required field needs a rule.
  - `disableOperations(['create','update','delete'])` turns subscriptions off and exempts the model.
  - Fixes: give the non-null field a rule granting read to the model's roles; or, for `id`, stop declaring it (implicit PK = identical deployed shape). `Thread` omits `id` for this (freezer-only `frozenAt`/`frozenByUserId`); keep the reason beside the gap.
- A generated mutation kept only for its subscription is IAM-only (no `allow` rule), so it can't bypass the Lambda's checks (`MessageDelivery` ✅; `Message` with an `allow` rule on its generated mutation ❌). Lambda-only-write models disable every generated mutation a subscription doesn't need.

### 3.5 Snapshots
Point-in-time data (line items, rates, prices at order time) = immutable custom-type snapshot on the parent, never a live `belongsTo`.

### 3.6 Status history
**Default: `AuditLog`.** Rule (`AuditLog` JSDoc): a record keeps only the current value; every change, status included, is an `AuditLog` entry (`User`, `Order` follow it). The array below only for a record outside that rule, with the why beside it.

Exception shape — tracked `status` → sibling `statusHistory: a.ref('[Model]StatusHistory').array()`:
```typescript
[Model]StatusHistory: a.customType({
  status: a.ref('[Model]Status'), createdAt: a.datetime(),
  changedByRole: a.string(),   // USER, ADMIN or SYSTEM
  changedBy: a.string(),   // id, or "SYSTEM"
  reason: a.string(),
}),
```
Append-only (read, push, write; never mutate/remove). ≲50 entries; beyond, a dedicated audit model with a GSI on the parent id.

### 3.7 Reference numbers
Only for records a human quotes: `referenceNumber: a.string()` + `ReferenceNumberIndex`; `id` stays PK. Format `<PREFIX>-<YYYYMMDD>-<NNNN>` (`INV-20260613-0042`), 3–4 uppercase prefix, shared generator; regenerate on collision.

### 3.8 Money
`a.integer()` in the currency's smallest unit (USD cents `599_999`; JPY units `100`). Never floats. Convert at the client boundary. Cross-currency rollups: `*Base` integer in one canonical currency (incremented at write, never re-converted) + `*ByCurrency` `a.json()` map keyed by currency code. Per-record amounts stay native.

### 3.9 Idempotency
Money/irreversible writes only. Client generates a UUID `idempotencyKey` once per logical action (before retries). Lambda runs `TransactWriteItems`: put the `IdempotencyKey` row (`ConditionExpression: attribute_not_exists`) + target record; on conflict recover via `IdempotencyKeyIndex`. TTL expires keys after a day. Protected models call `.disableOperations(['create','update','delete'])` so the Lambda mutation is the only write path.

### 3.10 Naming
Renaming after deploy is breaking (§9.5); clients derive (universal §3.4, §3.5).
```
Rule                                                      ✅                                              ❌
model file [domain]-models.ts → [domain]Models            content-models.ts → contentModels               Bookings.ts, models.ts
model/enum PascalCase singular                            Booking, ReportStatus                           Bookings, BookingTable
custom type PascalCase; plural only for a set             PriceSnapshot, ContactChannels                  PriceSnapshots
enum values UPPER_SNAKE_CASE                              DELETION_REQUESTED_BY_USER                      deletionRequested
fields camelCase                                          hostUserId                                      host_user_id
FK a.id() ending Id                                       hostUserId: a.id()                              hostUser: a.string()
groups/dedupes but points at no row: *Key, a.string()     groupKey, dedupeKey, templateKey                groupId
timestamp a.datetime() ending At (TTL: a.timestamp() §3.2) checkedInAt                                    checkInTime
boolean = fact, adjectival/participial; is/has only when  verified, locationSharingEnabled; isDefault,    partnerBadge; isVerified when verified works
  bare word reads as entity or no adjectival form          User.isTestAccount
row/event count ends Count                                followerCount                                   numFollowers
counter subject plural when a participle qualifies it     blocksIssuedCount, accountsBannedCount;         accountBannedCount
                                                          followerCount, topUpCount
all-time counterpart of [subject]Count                    lifetimeOrdersCount                             —
quantity ends in its unit, never Count                    chargedMinutesAsHost, durationSeconds,          chargedMinutesAsHostCount
                                                          accuracyMeters
per-role figure [plural]As[Role] + kind suffix            noShowsAsHostCount, chargedMinutesAsHost        hostNoShows
done to this account [plural]Received                     reportsReceivedCount                            blockedByOthersCount
masked number tail LastFour                               cardNumberLastFour                              last4, cardSuffix
share of money = Commission; qualifier = who/when         platformCommissionCents,                        platformCutCents
                                                          settlementCommissionCents
spell domain words out                                    organizationCommissionBasisPoints               orgCommissionBasisPoints
lifecycle enum ends Status; audience enum Visibility      ReportStatus                                    ReportState
discriminator/classification ends Type, never Kind        MessageType, VoteType, AccountType,             MessageKind, AccountKind
                                                          ItemType
one Type on a model = bare type; qualify only to          Order.type; Vote.type + Vote.targetType;        Order.orderType
  disambiguate or add meaning                             User.accountType
colliding Types get fuller names, never Kind              VoteTargetType beside VoteType                  …Kind
declared operating state ends Mode                        ControlMode, MovementMode                       ControlType
media field is Asset; *Uri = our relative key             profileImage: a.ref('Asset')                    photoUrl
*Uri ours+relative; *Url someone else's+absolute          Asset.uri, AppUpdatePolicy.storeUrl             photoUrl for our file
point-in-time capture [Subject]Snapshot                   pricingSnapshot                                 frozenPricing
external verification [Subject]Attestation                AgeAttestation                                  AgeCheckResult
external system id [subject]Reference                     providerReference                               *Id
FK to User names the role; bare userId only when the      Order.buyerUserId, Vote.voterUserId,            Order.userId
  row belongs to one user and holds no other user key     Message.senderUserId; ThreadParticipant.userId
cap max[Plural] (+Per[Period] if it resets)               maxActiveListings, maxFirstContactsPerDay       firstContactCapPerDay
manage op selector [Subject]Action, values verbs          OrderAction: CANCEL HIDE SET_STATUS             OrderCommand, CANCELLED
manage op result Manage[Subject]Result + ActionOutcome    ManageOrderResult { action outcome orderId … }  FollowOutcome per subject
op return [Operation]Result; projection [Model]View;      CreateChatMessageResult, ChatThreadView,        SendChatMessageReceipt
  page [Subject]Page                                      ChatMessagePage
error code [SUBJECT]_[CONDITION], UPPER_SNAKE (§13.3)     ORDER_NOT_FOUND, ORDER_ALREADY_SHIPPED          NOT_FOUND, OrderNotFound
client render position sortOrder                          Asset.sortOrder                                 sequence
allocator [subject]Sequence; drawn value bare sequence    Ticket.replySequence → Reply.sequence           sequence on allocator
pure preference [Subject]Preferences/Settings; rule-like  NotificationPreferences; HostPricing            HostPricingSettings
  block keeps its domain noun
GSI PascalCase+Index; query list<Model>sBy<Key>           UsernameIndex → listUsersByUsername             byUsername
```
- Scaled integers carry the factor: `Cents` ×100, `BasisPoints` ×10000, `Hundredths` ×100 (rating, not money). Suffix = the only signal to send `487`, not `4.87`.
- Floats only where nothing sums, compares or pays out (coordinates, `Asset` focal point).
- Exception: a generic cross-model reference is `a.string()` `targetRecordId` + `targetRecordType` (points at any model).
- A status field is `status`, except `User.accountStatus` beside `User.accountType`.
- Check these exceptions before "fixing" a name.

### 3.11 Default to neither relationship nor index
Adding later = MINOR, no backfill (§9.2); removing = breaking (§9.5).
- Costs: GSI taxes every write forever; relationship adds permanent resolvers/API surface, per-field auth reasoning, N+1 risk.
- A relationship is a pair (`hasMany`/`hasOne` + `belongsTo`; many-to-many = two `hasMany` onto a join model). Two FKs to the same parent → two `hasMany`.
- Relationship test: does the caller need the other record without already holding its id? Has the id → no traversal.
- Every `hasMany` needs a GSI on the child FK (else a scan).
- GSI test: what if the search index were down, broken or slow? Sort/filter/rank/full-text → OpenSearch (§11.1). GSI only for identity resolution, a write correctness constraint, or a read whose failure costs money, consent or a legal obligation.
- Never move a cap or sweep to a search index (bypassable in the lag window).
- Prefer a deterministic PK (`${blockerUserId}#${blockedUserId}` → `get` + conditional write): `Block`, `Vote`, `ProductView`, `ThreadParticipant`, `MessageDelivery`, `IdempotencyKey`.
- Counter (stream-maintained) answers "how many"; index/search answers "which ones".
- Sparse index: low-cardinality status + a sort key null on never-queried rows; never a status as bare partition key.
- Adding either: name the read (screen + query) in JSDoc. "Might need it later" is not a read.

### 3.12 APPSYNC_JS resolvers (`amplify/data/*-resolver.js`)
Restricted runtime: no `try`/`catch`/`throw`, no `while`/`for` (use `for...of`), no `Math.min`/`Math.max`. Export `request(ctx)` / `response(ctx)`; errors via `util.error()`. Comment each restriction the code works around.

## 9. Versioning
### 9.2 SemVer
```
MAJOR  breaking schema change (removed/renamed field, type change, removed enum value)
MINOR  new field, model, enum value, Lambda
PATCH  bug fix (auth, resolver, Lambda logic)
```
Pre-1.0 (`0.y.z`) shifts one place: breaking bumps `y`, everything else `z` (a breaking change at `0.1.4` → `0.2.0`).

### 9.5 Breaking changes
Need the breaking bump (§9.2) + commit-body release note listing clients to update + coordinated merge (clients ready before prod). Amplify never back-migrates DynamoDB: never change a shape existing records depend on in one deploy.
```
new field name, old one removed           one deploy
same name, the resolver changes resource  two deploys: remove the field, deploy, re-add it
  (generated → custom, a.handler.function → invokeLambda: AppSync holds one resolver per field and
  CloudFormation creates the new resource before deleting the old → AlreadyExists)
same name, invokeLambda('a') → ('b')      one deploy: ResolverMutation<field> and FnMutation<field>1 keep
                                          their logical ids; only the function's DataSourceName changes
```
- Never pick a worse name to save a deploy (`listMyNotifications`, backend §13.1).
- `pnpm release` merges `main`'s head, so on `prod` the removal commit goes first by PR (§9.1: no direct push), its deploy succeeds, then `pnpm release`. Release note names both commits.
