---
inclusion: manual
---
backend §2.1 §2.2 §2.4 §6 (index: backend-coding-standards.md)

## 2. Architecture
### 2.1 `backend.ts` stays thin
`defineBackend({ ... })` → destructure → one `setup*` call per concern from `amplify/config/`. All IAM, CDK overrides, event sources live in `config/*-config.ts`.
```typescript
setPasswordPolicy(backend.auth.resources.cfnResources.cfnUserPool)   // ✅
backend.someFn.resources.lambda.addToRolePolicy(new PolicyStatement({ /* … */ }))  // ❌ in backend.ts
```

### 2.2 Config modules
- `[concern]-config.ts` exports `setup[Concern]` / `set[Concern][Property]`.
- One exported `setup*` per module, called once from `backend.ts`; rest private. Repeated calls on one construct in `backend.ts` → loop goes in the module.
- One construct → positional (`setPasswordPolicy(cfnUserPool)`); two+ values → typed props object.
- Wires one Lambda → `[lambda-name]-config.ts` → `setup[LambdaName]` (`setupManageChatMessage`). No single owning function → `[concern]-config.ts` (`alarms-config.ts`, `graphql-api-config.ts`).
- Name at the granularity that stays unique; filename predicts the export: `assets-bucket-config.ts` → `setupAssetsBucket`, `assets-cdn-config.ts` → `setupAssetsCdn`; `s3-config.ts` ❌.
- `env.ts` reserved for a Lambda's Zod runtime env (§4.2); synth-time config uses another name (`deploy-env.ts`).
- Props interface at top; module comment only for cost/scaling notes the code cannot show.
- L2 first; L1 (`addPropertyOverride`, `Cfn*`) only when L2 lacks it, with a why comment.
- Removal policies, stateful resources: `DESTROY` non-prod, `RETAIN` prod.
- Inline-comment the why (cost, tradeoff, AWS quirk).

### 2.4 CDK escape hatch
Amplify owns the common path; else `backend.createStack()`, `cfnResources`, L1 overrides inside a `config/*-config.ts`. Constantly fighting Amplify (multi-tenant isolation, exotic networking) → stop and ask.

## 6. Storage (S3)
Rules here; zones in `amplify/storage/resource.ts`.

### 6.1 Zones
- Paths `[zone]/{entity_id}/*` (`{entity_id}` = caller's identity-pool id). Platform-written zones non-scoped (`public/*`).
- Zone names lowercase, plural, named for the model holding their keys (`orders/`, not `content/`).
- JSDoc line per zone: access rules + reason.
- `allow.guest` only for public content; never grant `delete` (lifecycle rule or admin Lambda).
- Zone first, entity second (prefix-keyed rules/lifecycle/CDN).
- One nesting level: new document kind = new top-level zone, never a subpath.
- WARNING: `{entity_id}` authorizes only with `allow.entity('identity')`; else every authenticated user reads the zone. Not load-spreading (S3 repartitions; hot objects are the CDN's job).

### 6.2 Keys, not URLs
- Media fields store a relative storage key; URL built at render.
- Public zones → stable unsigned CDN URL; private → short-TTL signed URL.
- Immutable keys: replacing a file writes a new key.
- WARNING: a key is a log line (§7.4): it reaches S3 access logs, CloudTrail, CDN logs and outlives the object. Filename = opaque token (UUID or content hash + extension), never the uploaded name or a row value. Nothing sensitive in a bucket name.

### 6.3 Access-rule traps (invisible to type checks)
```
read = get + list               cross-user read lets anyone enumerate the prefix    cross-user grant is get; read only owner-own-prefix + staff
{entity_id} → * in group rules  allow.groups([…]).to(['write']) grants every prefix  staff only; never a grouped account's own prefix
grouped user gets group role    allow.entity/allow.authenticated stop applying; 403 prefer a server-composed presigned PUT
zone more open than its model   field-level rule looks protective; zone leaks it     zone rules mirror field rules of the model storing its keys
```

### 6.4 Reads via the CDN
- No client signs an S3 URL for another user's object. Public content via a distribution with Origin Access Control; S3 read grants only owner-own-prefix + staff over private zones; public zones need no access rule.
- WARNING: OAC grants `s3:GetObject` on the whole bucket. Boundary = bucket-policy `Deny` scoped to the CloudFront service principal, `NotResource` over the public prefixes (new zone refused by default). Behaviours tune caching; not the boundary.

### 6.5 Bucket names
`[project]-[what it holds]`, kebab-case, no dots (Transfer Acceleration, virtual-hosted TLS). Second bucket plausible → each named for what it holds (`[subject]-bucket-config.ts`, §2.2).
WARNING: `defineStorage` `name` = physical bucket name; changing it replaces the bucket. Fix it before the first kept object.

### 6.6 `defineStorage` vs config module
`defineStorage` = prefix access + `keepOnDelete` (removal policy + `autoDeleteObjects`), `versioned`, `triggers`; sets `enforceSSL`. Other bucket properties → config module via L1 `cfnBucket` (bucket typed `IBucket`). Assigning `lifecycleConfiguration`/`corsConfiguration` replaces Amplify's value; carry forward what still applies.
