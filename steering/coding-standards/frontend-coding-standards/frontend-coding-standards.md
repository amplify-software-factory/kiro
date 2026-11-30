---
inclusion: manual
---
IDs: frontend IDs here except §9.1 §9.2 §9.7 → frontend-styling-standards.md · old §9.3 §9.4 → mobile §2.6 §2.7

## 1. Stack
React (function components) · Zod · react-hook-form (`@hookform/resolvers`) · TanStack Query · AWS Amplify (Data, Auth, Storage) · i18next + react-i18next. Platform choices in the layer file. Tier rationale: workspace ADR-0007.
Agent skill for UI design, critique and polish: `impeccable`, used only when the user asks for it (`skills` steering). Where it conflicts with this file or the layer file, the standards win.

## 2. Components
### 2.1
Named function declarations; no default export except framework route files. ✅ `export function UserCard()` ❌ `export default function UserCard()`.
### 2.2
`interface [Component]Props`, destructured in the signature with defaults: `function UserCard({ user, onPress, variant = 'default' }: UserCardProps)`. Never `props.x`.
### 2.3
Anatomy order, blank line between groups, never interleaved:
```
1 useRef  2 useState  3 useContext  4 library hooks (useForm, useQuery, useMutation, useTranslation, router)
5 custom hooks  6 derived consts  7 useMemo/useCallback  8 useEffect  9 handle[Action] A–Z  10 return JSX
```
Derived ≠ memoized: `const name = user?.name ?? 'Guest'` is group 6; memoize only for real cost or referential equality. Handlers: universal §4.2.
### 2.4
One-parent helper component in the same file, above the parent; extract when reused or >~50 lines.
### 2.5
`children`/composition over boolean flags (`isCard`, `hasBorder`, `showHeader`).
### 2.6
Named React imports (`import { useState } from 'react'`); never `import * as React`; `import React` only for namespace types.

## 3. Rendering
### 3.1
Never `&&` with a number/length: ✅ `{items.length > 0 ? <List items={items} /> : null}` ❌ `{items.length && <List />}`.
### 3.2
Compute above `return`: `const canSubmit = !loading && termsAccepted`; no logic in JSX.
### 3.3
Keys = stable record id, never index for dynamic lists.
### 3.4
Error boundary at each feature/route root with a recoverable fallback. Route query errors to it with TanStack `throwOnError` when wanted.
### 3.5
Scroll indicators hidden by default on every scrollable container; shown only where the indicator is the affordance (e.g. long settings list). Mechanism: mobile §5, web §9.

## 4. Hooks
### 4.1
Top level only; never conditional/loop/after early return. Never suppress the lint.
### 4.2
Multiple values → object (`{ user, loading, error, refetch }`); one value → direct. No tuples.
### 4.3
Render is pure. `useEffect` only syncs with outside React (subscription, timer, non-React widget, DOM, analytics). Never for: deriving values (compute in render), display transforms, fetching (TanStack Query), responding to user actions (do it in the handler). Honest dependency arrays.
- Server-rendered island (web): read `localStorage`/`sessionStorage` after mount (`useEffect`), never during render: the server HTML has no stored value, so a render-time read mismatches on hydration (`useNavIdentity`, `PublicProfilePage`'s preview).
### 4.4
`use[Subject]`, one concern; extract when shared or the body outgrows §2.3.

### 4.5
A multi-step flow (a sign-in challenge, a confirmation code, a reset) models each step as a discriminated union named for the service's own step names. Handle every member, and make the unknown-step branch throw. An unknown step is never success.
```ts
switch (step) {
  case 'DONE': return 'done'
  case 'CONFIRM_CODE': return 'await-code'
  default: throw new FlowError('UNSUPPORTED_STEP') // ✅ fails loudly; ❌ `default: return 'done'`
}
```

## 5. Forms
- One schema per form, in its own file, with `[Form]FormData` as its inferred type. Field schemas that several forms share (an email, a password, a code) live in one module.
- A schema message is an i18n key, translated where the error renders (§11).
```tsx
const editProfileSchema = z.object({ displayName: z.string().min(1, 'Required'), email: z.string().email() })
type EditProfileFormData = z.infer<typeof editProfileSchema>
const { control, handleSubmit, reset } = useForm<EditProfileFormData>({
  resolver: zodResolver(editProfileSchema), defaultValues: { displayName: '', email: '' },
})
// submit: handleSubmit(handleSave)
```
- Project form-field wrappers (label, error, validation), never raw inputs.
- Server data → `reset(record)` once the query resolves; never `defaultValues` from unloaded data.
- Submit handler = the domain verb (`handleSave`), typed, via `handleSubmit(handleSave)`.
- Autosave forms: one hook owns debounce, optimistic write, rollback and the error surface. Steps report changes to it and never save on their own. ✅ `schedule('COMPANY', values, delay)` from one saver. ❌ each step with its own `setTimeout` and write call.
- No local mirror of server state: a `localStorage` draft is only for data the server has no home for yet, and is deleted when that data gets one. ❌ a stored draft of a record the backend already holds.

## 6. Data
### 6.1
- Errors carry a stable code. The api throws a typed error with a `code` from a union, and the screen maps that code to an i18n key. Never compare or display a raw service message, and keep user-facing text out of `src/api/`.
```ts
if (error.code === 'EMAIL_TAKEN') setErrorKey('errors.emailTaken') // ✅
if (error.message === 'Already registered.') setErrorKey('errors.emailTaken') // ❌ breaks on copy edits and translation
```
`src/api/`: one file per backend domain (`user-api.ts`), typed, no UI; throws on error (universal §5.1).
- Helper names its subject, never the caller: `listOrdersByBuyer(buyerUserId)`, `listSavedProducts` ✅ `listMyOrders` ❌ (backend §13.1). A UI label may still say "My orders".
### 6.2
One Amplify client per module at module scope, never in a component body:
```typescript
const client = generateClient<Schema>()   // Schema from 'schema-types/client-schema'
const { data, errors } = await client.models.User.create(input)
throwError(errors)
return data
```
### 6.3
Query keys = tuples from a constant (`[QUERY_KEY.USER, id]`), serializable, stable. `enabled: !!id` for nullable deps. After a mutation `invalidateQueries` in `onSuccess`; `setQueryData` only for optimistic updates/known values. Log errors + show a user message. Defaults (stale/gc, retry) in one query-client config.
### 6.4
Every data view handles loading (skeleton), empty (CTA), error (retry via `isError`).
### 6.5
`amplify_outputs.json` and `src/schema-types/` are gitignored, pulled from `platform-config`, never hand-edited (universal §3.4, §13.4).
### 6.6
"Is somebody signed in?" = `getCurrentUser` (stored tokens, no network; throw = signed out). WARNING: ❌ `fetchAuthSession()` for yes/no: adds an identity-pool exchange, even for signed-out callers.
```typescript
try { await getCurrentUser(); setSignedIn(true) } catch { setSignedIn(false) }
```
- `fetchAuthSession` only when using more than tokens: auth mode per caller (`session.tokens?.idToken ? 'userPool' : 'identityPool'`, for a read open to guests and members alike), `credentials`/`identityId`, or a manual `Authorization` header.
- Never serial with the data read: start both; the gate only redirects.
- Show the UI, gate on submit: the draft must survive the sign-in redirect.
- Not the security boundary: backend authorizes every mutation (backend §3.4).
- Evidence: `hard-lessons-learned/making-route-changes-feel-instant.md`.

- Route guards: one hook per direction (require signed in; redirect when signed in). The redirect target and `next` handling live in one navigation module, so every guard sends people to the same place.

## 7. State
Server state → TanStack Query (never copied into `useState`) · local UI → `useState`/`useReducer` in the owner · shared low-frequency (theme, user) → Context; a store only when prop-drilling hurts.

## 8. Structure
```
src/
├── features/[domain]/  self-contained (§8.1)
├── screens/            ownerless screens (§8.4), mobile only
├── components/         UI shared across features
├── api/                backend wrappers, one per domain
├── providers/          React runtime composition + clients it owns (Providers.tsx, query-client-config.ts)
├── services/           device/OS runtime services, not backend calls (navigation-ref.ts, push-registration.ts)
├── hooks/  utils/      shared hooks; pure functions by domain
├── config/             app-wide objects with helpers; kebab file + `Config` export (env.ts, nav-config.ts)
└── const/              flat keys/enums/magic strings, no logic; kebab file + UPPER_SNAKE export
```
- providers vs config: React composition vs plain values. On Astro the wrapper composes per island (web §2.4); new cross-island providers join it.
- api vs services: our backend (AppSync/Cognito/S3), throws (§6.1) vs device/OS, runs at boot. Only `api/` files carry a suffix.
- Promote to shared on the second consumer.
### 8.1
Feature = only `screens/` (`[Name]Screen.tsx`, mobile only; web routes are `src/pages/`, web §11), `components/`, `hooks/`, `utils/`. A folder exists only when it holds a file.
### 8.2
Never in a feature:
```
api/              → src/api/ (§6.1; one Amplify client §6.2)
types/            → owning file (props §2.2, z.infer §5, derived models universal §3.4)
stores/           → none (§7)
assets/           → src/assets/
const/, config/   → the using file, then src/ on second consumer
navigators        → src/navigation/
index.ts          → never (universal §8.1)
```
Tests: `features/auth/screens/__tests__/SignInScreen.test.tsx`.
### 8.3
Promote to `src/components|hooks|utils/` on the second consuming feature (`CancelBookingSheet` stays in Bookings). Shared components sit in one level of subject folders (`components/post/`), never type folders (`components/sheets/`). A feature never imports another feature:
```
components · hooks · utils · api  →  features/*  →  navigation/  →  App
```
Mobile: navigate by route name (`navigate('Legal', …)`). Web: `web/biome.json` has one override per feature: `includes: ["src/features/<f>/**"]`, `style.noRestrictedImports` (`error`), pattern group `["features/**", "!features/<f>/**"]`; a new feature adds its own. Plain folder names; no slice public API (barrels banned).
### 8.4
`src/screens/` (flat, `screens/*` alias) for screens no domain owns (`StartupScreen.tsx`, `LegalScreen.tsx`). Test = ownership, not navigator registration (`ChatThreadScreen`, `ReportScreen` are feature-owned on the root stack). Siblings coming (form, list, hooks) → feature; never a one-file feature folder.
### 8.5
Multi-step flows: step components, schemas, i18n keys and tests take the step enum's name; one `[Flow]` owns the step state; `goTo[Destination]` enters a step or flow and `leave[Flow]` exits it. ✅ `DataAssetsStep` for `DATA_ASSETS`. ❌ `AssetsStep` for `DATA_ASSETS`.
Static presentation data lives in `utils/` or `const/`, named for the data it holds. ✅ `marketCatalogue.ts`. ❌ `data/marketCatalogue.sample.ts`: a sample name is a stand-in, so replace the data when the backend supplies it and rename the file then.


## 9. Styling discipline
- Never hardcode colours, spacing, radii, shadows; tokens.
- Scale keys (`xs` `sm` `md` `lg` `xl`): `shadows.md` ✅ `shadows.card` ❌.
- Sole exception: role colours `host`, `viewer`, `platform`. Never alias one onto a status colour (e.g. `success`).
- Token sites, theming, pairs: frontend-styling-standards.md (§9.1, §9.2, §9.7).
### 9.5
Gradient = stops + positions + direction: stop colours are tokens, composition is code, direction at the call site.
### 9.6
Map onto the generated Tailwind spacing/radius scale; no parallel named scale. A name only for a layout constant.

## 10. Accessibility
Every interactive element labelled and focus-reachable · targets ~44–48 px · never colour alone · respect reduced motion and OS font scaling · decorative media hidden from assistive tech.

## 11. i18n
- Strings in locale files, never inline. Keys feature dot-notation (`profile.edit.saveButton`, `errors.network`).
- Key labelling a backend field takes its name: `profile.stats.answersAccepted` ↔ `User.answersAcceptedCount`.
- `useTranslation()`; never import locale files. Prototypes may hardcode English; translate before ship.
- A value inside a sentence is an interpolation: `"Resend in {{seconds}}s"`. Never split one sentence into prefix and suffix keys around a number, because translators cannot reorder the fragments.
