---
inclusion: always
description: "The repository map: what each repo is, which coding-standard layer governs it, and where the authoritative facts live. Carries no versions and no dependency lists by design — those live in each package.json."
---

# Tech

**A map, not a manifest.** No versions and no dependency lists here — they live in each repo's
`package.json`, and restating them guarantees drift (universal §9.3).

**One GitHub organization, `sampleco`.** Each repo lives in it, named after its directory. This line is the
only place this repo writes the organization name.

**`app/` and `admin-console/` are not in the template yet.** Their rows below say what each will be; each joins
the template once it exists.

**Every directory matches its repo name**, so a path in a document is a path on disk — with one
exception: the specification repo is `kiro`, and its directory is the dot-prefixed `.kiro/`,
because that path is where the IDE looks for steering.

WARNING: **the organization name is never a directory.** A find-and-replace on it breaks
repo URLs. Check which one you are changing before editing any `GITHUB_ORG`, `PLATFORM_REPO`,
`.env.example` or `git remote`.

| Directory | Repo | Role — one per repo, and they do not overlap | Standards, each extending the next |
|---|---|---|---|
| `app/` | `app` | **What a user runs.** React Native, New Architecture — the primary client | `mobile-` → `frontend-` → `universal-coding-standards.md` |
| `web/` | `web` | **The same product in a browser** — Astro + React, feature-matched to mobile, not a marketing site | `web-` → `frontend-` → `universal-` |
| `backend/` | `backend` | **The only writer of truth.** Amplify Gen 2 — auth, data, functions, and every line of infrastructure. Owns each shared enum; clients derive and never redeclare | `backend-` → `universal-` |
| `platform-config/` | `platform-config` | **The seam between backend and clients**, written by CI and read by everyone: generated `amplify_outputs.json` and schema types per environment (`backend-config/main/`, `backend-config/prod/`), design tokens, i18n, legal versions. Holds no application code and no reasoning | `universal-` |
| `admin-console/` | `admin-console` | **Staff tooling** for moderation and operations | `universal-` |
| `.kiro/` | `kiro` | **Why the code is shaped this way** — the specification, the coding standards and this map. Its own repo so that CI's config commits never bury the history of a product decision | — |

**Load `universal-coding-standards.md` before writing, reviewing, refactoring or naming anything,
and before adding a dependency.** It is not always-on because most conversations here are not about
code, but every layer file above extends it — naming, function ordering, error handling, the
reliability rules and the refactoring cadence live there and nowhere else. Layer files load
automatically when you edit a matching directory.

## Where the facts live

| Question | Authoritative source |
|---|---|
| Which library, which version, which Node | that repo's `package.json`, `engines` for Node |
| Which package manager | **pnpm** everywhere; version in `packageManager`, settings in `pnpm-workspace.yaml`. `app` alone sets `nodeLinker: hoisted`, which React Native forces |
| The backend schema | `backend/amplify/data`. Backend owns every shared enum (universal §3.5) — clients derive, never redeclare |
| Environments | `main` and `prod`; the branch is the environment (`deployment` steering) |
| Config and generated types in clients | pulled from `platform-config`, gitignored, **never hand-edited** (frontend §6.5, universal §13.4) |

## Two rules before writing code

**The client stack is fixed** — validation, forms, server state, backend client, navigation, lists,
animation, styling, secure storage. Read the layer file rather than choosing a library; a parallel
one is the failure universal §15 names.

**Native changes need approval** (mobile §9). Suggest the command for iOS and Android project files,
build config and native-module installs; never run a native rebuild.

**Agent skills live in the repo that uses them** (`web/.kiro/skills/`). Which one to use, how to
load it from this root, and how to install or update one: `skills` steering.
