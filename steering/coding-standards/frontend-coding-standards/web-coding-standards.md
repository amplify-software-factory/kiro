---
inclusion: manual
---
## 1. Stack
Astro (static output, islands) · React (hydrated islands only) · Tailwind CSS · shadcn/ui (copied in, owned, §9.1) · Astro Content Collections · nanostores (cross-island state). Shared React stack: frontend §1, inside islands.
Agent skill for platform HTML, CSS and client-side JS: `modern-web-guidance`. Search it before hand-writing a UI pattern or adding a dependency for one (`skills` steering).

## 2. Islands
### 2.1
Zero client JS by default; `.astro` unless genuinely interactive.
### 2.2
`.astro`: static markup, layout, content, server-fetched data. React island: state, effects, handlers, forms, live widgets. Never static layout in React or interactivity in `.astro`.
### 2.3
Default: `client:only="react"`. Nothing renders at build time; the island mounts in the browser. Its `fallback` slot holds a skeleton sized like the final UI, marked `aria-hidden`. Any other directive needs a reason written at the island.
### 2.4
Cross-island state only via a nanostore, props from the parent `.astro`, or the URL. Islands self-contained.
### 2.5
`<ClientRouter />` is in the shared layout; `prefetch` (`prefetchAll`, `hover`) on.
- WARNING: a link to a non-page response (`.md`, `.json`, `.txt`, `.xml`, downloads) needs `data-astro-reload` AND `data-astro-prefetch="false"`; page links need neither.
```astro
<a href="/feed.json" data-astro-reload data-astro-prefetch="false">/feed.json</a>   <!-- ✅ -->
<a href="/feed.json">/feed.json</a>                                                <!-- ❌ -->
```
- Enforced by `src/layouts/__tests__/nonPageLinkOptOuts.test.ts`.
- Don't reimplement reduced-motion handling or `fallback="animate"` (router provides both).
- GET/POST forms route through it; JS-handled submits unaffected (`preventDefault` runs first).
- Scripts don't re-run on swap: per-navigation scripts listen for `astro:page-load`, not `DOMContentLoaded`.
- Links a custom script warms on intent (hover, focus, touch; the click reuses the fetch) and keep `data-astro-prefetch="false"`: Astro prefetch plus the router's `fetch()` downloads the page twice. Speculation Rules never help: the router navigates with `fetch()`.

## 3. Rendering
```
Static (SSG) default                infrequently changing content    fastest
SSR  export const prerender = false personalized/session/live data   per-request
Hybrid                              per-route opt-in                 mixed
```
- Amplify static hosting: prerendered pages are emitted as `about.html` (`build.format: 'file'`), because the host does not map `/about` to `about/index.html`. Verify each route on the deployed branch.
- Route that must stay on demand (reads the request or live backend data): requires an SSR output mode. Static output (the default) has no such route; private data is read client-side in an island behind a skeleton.
- A `prerender = true` opt-in is verified before merge: serve `dist/`, curl each path for `200`; set its `Cache-Control` in `customHttp.yml`.
- Custom `404`/`500` pages return the correct status, never `200`.

## 4. Content collections
Structured content in a collection with a Zod schema (source of truth, inferred types); query via the collection API, never hand-parse files or hand-type frontmatter.

## 5. Data and mutations
- Server reads in `.astro` frontmatter by default.
- Client reads only inside islands via TanStack Query (frontend §6).
- Mutations/forms via Astro Actions (Zod-validated, `ActionError`s), not hand-rolled `fetch` + API routes.
- Never pass a secret/token into an island prop (universal §12).
- Never read `process.env`; read `env` from `config/env` (validated by `env.schema` in `astro.config.mjs`, the single import site).

## 6. Security
- Never pass untrusted content to `set:html`; sanitize first.
- SSR endpoints and Actions are public: Zod-validate every input (universal §1.2 rule 5), authorize before work.
- Strict nonce/hash CSP.
- Mutating forms: CSRF + bot protection (same-site checks, captcha on public forms).
- Keep Astro and adapters patched.

## 7. SEO
Shared SEO component fed by page props: unique `<title>` + `<meta name="description">` per page · canonical everywhere; `noindex` thank-you/preview/admin/error/duplicate pages · Open Graph + Twitter card · JSON-LD where it earns rich results · `@astrojs/sitemap` + `robots.txt` · `hreflang` for localized routes (frontend §11).

- Page `title` and `description` in an `.astro` page are English literals: a static page cannot read the visitor's language, so one language serves all. Every visible UI string still goes through i18n (frontend §11).

## 8. Images
`astro:assets` over bare `<img>` · always dimensions or aspect ratio · eager LCP image, lazy the rest.

## 9. Styling
- Tokens only (frontend §9). Global CSS only for resets and token definitions; utilities co-located.
- Scroll indicators (frontend §3.5): `scrollbar-hide` utility (plugin, or global class with `scrollbar-width: none` + `::-webkit-scrollbar { display: none }`).

### 9.1 shadcn/ui
- Add via `pnpm dlx shadcn@latest add <component>`. `components.json` aliases use bare-specifier paths (universal §8.2), never `@/`.
- `src/components/ui/` is owned: linted/type-checked like `src/`, styled with Tailwind tokens.
- Base pattern (every owned primitive, not only shadcn): customize the primitive in place, one file per component, no `XField` siblings (`forms/[Name]Field.tsx` ❌). Cross-control layout (`FormField`) stays in `components/forms/`.
  - Raw primitive kept close to CLI shape, named `[Name]Base`, exported for raw use.
  - Enhanced version under the bare name (`Input`, `Textarea`, `Button`), composing `[Name]Base`.
  - Every enhanced primitive exports its `[Name]Base`, `Button` included (`ButtonBase`).
```tsx
function InputBase(props: ComponentProps<'input'>) { /* raw shadcn */ }
function Input<T extends FieldValues>(props: InputProps<T>) { /* form-bound, composes InputBase */ }
export { Input, InputBase }
```
- Every `ui/` file ends with its export list; no inline `export function`.
- Tests: `components/ui/__tests__/[name].test.tsx`.

### 9.2 Arbitrary values
`DESIGN.md` documents the tokens.
```
always a token     colour, type size/tracking, spacing, radius, shadow, z-index
may be arbitrary   layout geometry: grid tracks, %, ch, viewport units, calc()/env()
```
✅ `h-[calc(100dvh-8rem)] grid-cols-[1fr_auto]` ❌ `bg-[#e11d48] text-[15px] rounded-[6px]`
- State variants = `@theme inline` tokens derived with `color-mix()` in `global.css` (`bg-primary-hover`); never `color-mix`/opacity at the call site.
- z-index via `--z-*`: `z-(--z-sticky)` ✅ `z-50` ❌.
- No `style=` attribute (CSP drops it, §6).
- Enforced by `src/styles/__tests__/designTokens.test.ts`; allow-list: `global.css`, `pages/500.astro`, brand icon fills, each with a reason.

## 10. Accessibility
Semantic HTML first (`<button>`, `<nav>`, `<main>`, `<a>`); ARIA only for gaps; visible focus; never replace semantic elements with `<div>` islands.

## 11. Structure
```
src/
├── pages/       file-based routes
├── layouts/     .astro shells
├── components/  shared .astro + React in one level of subject folders (e.g. site/ feedback/ [domain]/),
│                plus ui/ (§9.1) · forms/ (FormField) · icons/ (§12) · demo/; never type folders (cards/, sheets/)
├── features/    React feature code for complex islands (frontend §8)
├── hooks/ utils/ api/
├── i18n/        locale files (`i18n/locales/<locale>/<feature>.json`), read through providers/i18n-config.ts (frontend §11)
├── providers/   Providers.tsx + clients it owns (Amplify, query client, i18n-config.ts)
├── actions/     Astro Actions (§5)
├── assets/      logo + raw icon sources
├── config/ const/ services/   per frontend §8
├── content/     collections + schema
└── styles/      Tailwind entry + global.css (token source)
```
Components only for `/ui-demo` live in `components/demo/`; no production page imports `demo/`.

## 12. Icons
- lucide-react first; custom only when the design diverges.
- Per-icon imports: `import { Box } from 'lucide-react'` ✅ `import * as Icons` ❌.
- Static icons in `.astro` (zero JS). Dev-server slowdown → pre-bundle via `optimizeDeps`, not deep imports.
- Custom icons = inline-SVG components `[Name]Icon.tsx` in `src/components/icons/` (library-like API: `className` + size). Raw `.svg` in `src/assets/icons/` (kebab) only if regenerated from it.
- `currentColor`, never baked-in fills.
- SVGO before commit: drop `width`/`height`, keep `viewBox`, strip non-rendering content.
- Never `<img>` for glyphs (`<img>`/`astro:assets` for real graphics).
- `astro-icon` OK on `.astro`-only surfaces; prefer components when the icon is also in a React island.
