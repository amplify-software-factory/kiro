---
inclusion: manual
---
IDs: universal §1–9 §12 §13.1–13.4 §13.7 §14 §15 here · §10 §11 §13.5 §13.6 → universal-tooling-standards.md

## 1. Foundations
### 1.1 Principles
Fallback when no rule fits, roughly in priority order:
- DRY: one canonical home per piece of knowledge; extract on the third real repetition (rule of three).
- Decoupling: depend on boundaries, not internals. DRY vs decoupling clash → decoupling wins (AHA: dedupe knowledge, tolerate look-alike code).
- Single responsibility: can't name it without "and" → split.
- Composition over inheritance; function-first.
- Clarity over brevity: `OrderTracker` not `OT`.
- YAGNI: no speculative abstraction/config; shared extractions are context-agnostic and earned.
- Readability; explicitness over magic/hidden side effects.
- Shape over meaning for primitives: `ChevronIcon`.
- Code identity over UI labels: `SettingsScreen`, not "My Account".
- Lean: shortest clear form.
- Consistency over preference: match the codebase.
- Fail loud in dev, graceful in prod; never swallow an error to hide a symptom.

### 1.2 Reliability rules
Tooling enforces 4, 6, 7, 10 (Biome, `tsc`, CI); review enforces the rest.
1. Simple control flow: guard clauses/early returns (§4.2). Recurse only when depth is provably bounded.
2. Every loop has a provable upper bound. No `while (true)` without a guaranteed exit; pagination/polling/retry loops carry an explicit cap.
3. Bound memory and payloads: paginate or stream, cap batches/caches, reject oversized input at the edge.
4. Functions ≤ ~60 lines, one job.
5. Validate at every trust boundary with Zod (env §12.2, request bodies, third-party responses); assert invariants.
6. Smallest scope: `const` default, `let` only on reassignment, never `var`; declare at use; no shared mutable state/globals.
7. Never ignore a return or promise: handle `Result`s (§5); no floating promises.
8. Metaprogramming sparingly (monkey-patching, reflection, dynamic property access, type gymnastics). Codegen OK with a single source (§3.4).
9. Shallow indirection: shallow call chains, no dynamic dispatch a static analyzer can't follow.
10. Zero warnings: `strict` on (§3.1), no disabled Biome rules, CI fails on any warning; fix the cause.

## 2. Naming
### 2.1 Files and components
```
Noun-first (default)          [Subject][Action?][Type]  UserCard InvoiceDrawer SignUpForm SearchField
Verb-first (actions, screens) [Verb][Subject][Type]     EditProfileScreen CreateInvoiceScreen CreateAccountFlow
```
✅ `SignUpForm.tsx` `UserCard.tsx` `CheckCircleIcon.tsx` `EditProfileScreen.tsx` · ❌ `FormSignUp.tsx` `CardUser.tsx` `CCI.tsx` `ProfileEditScreen.tsx`
- No abbreviations except `Id` `Url` `Api` `Db` `Sku`. Acronyms PascalCase (`Url`, not `URL`).
- Utility files camelCase (`calculateTotal.ts`); all of `utils/`, data modules too: `order-status-options.ts` ❌ → `orderStatusOptions.ts`. `src/const/` kebab. `amplify/` kebab (backend §4.5).
- One exported function per file, named for it (`getCallNowEndsAt.ts` → `getCallNowEndsAt`), over a family file (`bookingTabs.ts`).
- Dev-only sample data = `Preview` fixture, never `Mock`: file `[subject]PreviewFixtures.ts`, type `[Subject]Preview`, readers `find[Subject]Preview`, `get[Subject]Previews`.
- Local component shadows a library primitive → alias the original `Base`: `import { Button as ButtonBase } from '<ui-lib>/button'`.

### 2.2 Functions — `[Verb][Subject]`
```
Fetch        fetch[Subject] / get[Subject]          fetchInvoiceList getUser
Mutate       update / create / delete[Subject]      updateUserStatus createInvoice
Pure logic   get / calculate / build[Subject]       getRemainingDays calculateTotal buildQuery
Predicate    is / has / can[Subject]                isExpired hasPendingItems canEdit (exception to §2.6)
Handler      handle[Action]                         handleSubmit handleSave
Prop cb      on[Action]                             onToggleFavorite onPress
```

### 2.3 Folders and non-code files
- Folders kebab-case: ✅ `src/features/order-tracking/` ❌ `src/features/OrderTracking/`, `src/Components/UI/`.
- Markdown/YAML/JSON/shell kebab-case. Exceptions: `README.md` `CHANGELOG.md` `LICENSE`, dotfiles (`.env`, `.gitignore`), `Dockerfile` `Makefile`. Tool accepts several forms → the kebab one.

### 2.4 Types
No `I` prefix. `[Component]Props` · `[Model]Data` (hand-authored) · `[Form]FormData` · `[Function]Result` · `[Value]Store`/`[Value]Atom`. Generated-source types are derived (§3.4).

### 2.5 Zod
Schema camelCase + `Schema` (`editProfileSchema`); type `type EditProfileFormData = z.infer<typeof editProfileSchema>`.

### 2.6 Booleans
No `is`/`has`/`should` on project-authored variables: ✅ `verified` `error` `active` `loading` ❌ `isVerified` `hasError` `shouldBeActive`. Keep the prefix for: predicate functions (§2.2); library-native names (`isLoading`, `isDirty`); a bare word that reads as verb/entity (`isOpen`, `isAdmin`, `hasAccess`).

### 2.7 A–Z sorting
A–Z: object keys, interface members, named imports, internal helpers, config maps (linter orders imports). Each §4.1 slot A–Z, exceptions:
```
Types (3)      none
Constants (5)  a constant computed from another follows its inputs; SDK client / side-effecting singleton last
Helpers (6,7)  none
Exports (8)    the export the file is named for goes last (encode-dial-number.ts → encodeDialNumber), as does an entry point (handler, screen default)
```
A–Z wins over "reads top-down".

### 2.8 One name per stage
✅ `const validatedData = validateSchema(normalizedData)` ❌ `data = validateSchema(data)` — never reassign through a pipeline.

## 3. TypeScript
### 3.1
Strict always; never disable a strict flag to silence an error.
### 3.2
`unknown` + narrowing over `any`; comment every `any`; type guards over `as`.
### 3.3
Exported functions declare return types; internal helpers may infer.
### 3.4
A type with a generating source (backend schema, OpenAPI, Zod) is derived, never redeclared; producer owns it.
### 3.5
Backend schema owns shared domain enums. ✅ `type OrderStatus = Schema['Order']['type']['status']` ❌ `type OrderStatus = 'PENDING' | 'CONFIRMED'`. Every consumer handles unknown values (`default` branch, UI fallback).

## 4. Ordering
### 4.1 File
```
 1 directives ('use client', shebang)   6 pure helpers
 2 imports (linter-sorted)              7 internal helper components
 3 module types                         8 main export
 4 Zod schemas + inferred types         9 `export type { … }`
 5 constants (UPPER_SNAKE / [subject]Config)  10 layer tail (StyleSheet.create on mobile)
```
Helpers above the main export. Inline a trivial once-used helper; hoist when reused or grown. A constant used by one function stays inside it.

### 4.2 Function body
Guards → setup → core → side effects + return.
```typescript
if (!userId) throw new Error('userId is required')    // guards
const normalizedEmail = email.trim().toLowerCase()     // setup
const updated = await userRepository.update(userId, { email: normalizedEmail }) // core
return updated
```
- No `else` after a guard that returns/throws.
- A second core block = split the function.
- Side effects near the return.

## 5. Errors
### 5.1
Pure utilities that fail expectedly return `Result`:
```typescript
export type Result<T> = { success: true; data: T } | { success: false; error: string }
```
I/O boundary (data/api layer) may throw. Never both styles in one module.
### 5.2
Never swallow: empty `catch` = bug. Handle (log at the boundary + notify) or propagate.

## 6. Logging
- No naked `console.*` in production paths; use the layer's logger.
- Log at the boundary where it's actionable.
- Structured context: `logger.info('synced', { count, skipped })`, not concatenation.
- Never log secrets or PII (§12): ids, not credentials/tokens/emails/full payloads.

## 7. Repo structure
Folders kebab (§2.3) · one responsibility per file · feature cohesion (`src/features/[domain]/`, `amplify/functions/[name]/`) · tests in sibling `__tests__/` · promote to shared on the second use.

## 8. Imports
### 8.1
No barrel files (`index.ts` re-exports). ✅ `from 'components/user/UserCard'` ❌ `from 'components'`.
### 8.2
Path aliases over `../../../`. Configure in `tsconfig.json` + bundler together; never ad hoc.
### 8.3
Deep subpath imports for libraries (`'<ui-lib>/button'`). Exception: `date-fns`, `lodash-es` may import root.

## 9. Docs and annotations
### 9.1 Code explains itself; a comment is the last resort
- Default: no comment, no JSDoc. First try a rename (function, variable, type, file), a move (a folder naming the context) or a split (a function per step); if one makes the comment unnecessary, do that.
- Earned only for what code can't say: why (tradeoff, platform limit, workaround: §9.2 tags), a rule a reader must not break, a contract read without the code (`.env.example`, published API docs).
- Earned: one line if it fits. Never restate name, type, signature or steps.
✅ `const STALE_AFTER_MS = 30 * 60_000 // longer than any live run` ❌ `/** Returns the caller's id. */ function readCallerId()`
- Existing comments: delete or shorten when touching the file (§14.1), never in a dedicated sweep.
### 9.2
Tags (exactly five; `XXX`, `REFACTOR` etc. collapse into these):
```
TODO deferred · FIXME known bug · HACK workaround/platform limit · NOTE context, not a task · WARNING don't change without understanding why
```
Shape `// TAG[(owner-or-ticket)]: reason`. Always a reason; link, don't re-describe. Review quarterly or in the §14 pass: ship, promote to an issue, or delete.
### 9.3
Never restate volatile facts (versions, ports, dependency lists, env values); point to `package.json`, `.nvmrc`, `.env.example`, lockfile, config. Name library + role, not version ("the Node version in `.nvmrc`").
### 9.4
Write lean (comments, steering, ADRs, READMEs): say it once with its why; don't negate the obvious; link instead of restating; line > table > paragraph; one ✅/❌ example; no filler. Cite durable sources only (ADR, standards section, runbook); never `FEAT-NNN`, review-finding codes, `.agents/`, "Unit B", "the next agent".
### 9.5
Agent-conflict notes: two agents contend over the same lines → one block above the code, a row per agent:
```typescript
/* NOTE(agent-conflict): two agents on this handler — delete once resolved, or at the
 * next hygiene pass (universal §14.2).
 * | Agent | Intent | Stance |
 * |---|---|---|
 * | opus-5 | debounce submit; a double-tap fires twice | claiming |
 * | sonnet-4-6 | needs the same guard, this one covers it | accepts |
 * | @reviewer | kept the debounce, no second guard | resolved |
 */
```
- One block per contested unit; add a row, never edit another agent's row.
- `Stance` ∈ `claiming` · `accepts` · `resolved`. `Agent` = model, session or handle.
- Last row = resolution (human, orchestrator or agents), naming what was kept.
- Find: `rg 'NOTE\(agent-conflict\)'`; `.kiro/hooks/report-conflict-notes.json` runs it at session start.
### 9.6 ADRs only when permitted
- Default: no ADR. Only with the user's permission, for a decision that is expensive to reverse, chose between real alternatives, and leaves the rejected ones invisible in code (DynamoDB vectors over OpenSearch, the operation protocol, the auth model). Context, decision, rejected options, consequences; short.
- Everything else where it is read: the code, a one-line why (§9.1), the commit body.
- No new links from code to an ADR; existing ones go when their file is touched (§9.1).

## 12. Env and secrets
- Secret = leaking it costs money, damages trust, or requires rotation → `.env` locally, managed secret store in prod. Configuration (`ENVIRONMENT`, flags, public URLs) → `.env`, source, CI env.
### 12.1
Commit `.env.example`: placeholders + one comment per var (purpose, how to get it). `.env` gitignored.
### 12.2
One Zod-validated `env.ts` per entry point, imported once at boot; import `{ env }`, never `process.env.*`:
```typescript
const envSchema = z.object({ API_URL: z.string().url(), MAX_RETRIES: z.coerce.number().int().positive().default(3) })
const parsed = envSchema.safeParse(process.env)
if (!parsed.success) {
  console.error('Invalid environment configuration', parsed.error.flatten())
  throw new Error('Invalid environment configuration')
}
export const env = parsed.data
```
### 12.3
Never: secrets in source (incl. "just to test"; §13.5 scans), credentials/PII in logs (§6), secrets inlined in config.
### 12.4
Suspected exposure → revoke first, investigate second. Rotation steps go in a runbook when the first credential lands.

## 13. Git
### 13.1
`main` = default trunk (branch off, PR into). `prod` = release-only. Both auto-deploy. Never push `prod` directly; merge via PR or `pnpm release`. Branch = environment (`deployment` steering).
### 13.2
Default: one plain capitalized sentence saying what the commit does (`Add invoice export`, `Refuse a dirty tree in release.sh`); detail in the body. Type prefix (`feat(api)!: …`) only with a reason stated in the body. No ticket prefix unless repo policy requires.
### 13.3
The type goes in the branch name: `feat/` `fix/` `hotfix/` `docs/` `refactor/` `chore/` + kebab subject (`feat/checkout-retry`), off `main`.
### 13.4
Never commit: secrets/real `.env` values, generated/pulled artefacts (config + schema types from `platform-config`), `node_modules/`, build output, lockfile conflict markers.
- `--no-verify`, secret in history: §13.5.
### 13.7
Never discard work you didn't do (`git restore`, `git checkout --`, `git stash`, `git clean` on others' changes is unrecoverable). Discard only paths you changed this session, named one by one; never `.`, the whole tree, or a directory.

## 14. Refactoring
### 14.1
Boy Scout (primary): leave each touched file cleaner. Refactor on green, small steps, separate from behaviour changes.
### 14.2
~1,000 lines changed → hygiene pass over touched files + neighbours: 1 naming (§2) · 2 folder fit (§7) · 3 imports/cycles (§8) · 4 one responsibility per file · 5 duplication (§1.1) · 6 lean/dead code · 7 stray `any`, missing return types · 8 comments a rename or move would replace (§9.1), resolved conflict notes (§9.5) deleted.
### 14.3
~5,000 lines → mandatory architectural pass: coupling · cross-feature duplication · wrong abstractions full of flags (inline, re-split) · structure fit · dead weight (unused exports, flags, stale TODOs).
### 14.4
Friction (slow simple changes, scary releases) triggers a pass before the threshold. Any pass outputs a short summary: reviewed, changed (renames, moves, extractions, deletions), deferred + why.

## 15. Agent directives
- File renames need approval; renaming a function inside a file is fine.
- Read before writing: open the file and a sibling; verify claims by search/read.
- Assume another agent is in the tree: `git status` + `git diff` before editing; uncommitted work you didn't do is someone else's (§13.7). `.kiro/hooks/guard-stale-write.json` asks before writing a file changed since this session read it.
- Take what already works: a competing edit meeting your requirement stays; say so. Only when certain two agents write the same lines → conflict note (§9.5), never overwrite.
- Use the project's patterns, never a parallel approach.
- Never lower linter/type-checker strictness to hide a problem.
