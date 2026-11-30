---
inclusion: manual
---
universal §10 §11 §13.5 §13.6 (index: universal-coding-standards.md)

## 10. Tooling
pnpm everywhere, pinned via `packageManager`; settings in `pnpm-workspace.yaml` (tech.md).
- Never mix package managers: a stray `package-lock.json`/`yarn.lock` beside `pnpm-lock.yaml` is a bug.
- `.npmrc`: auth/registry values only.
- Dependency build scripts blocked unless allowlisted in `pnpm-workspace.yaml`; `minimumReleaseAge` strict only when set explicitly.
- `nodeLinker: hoisted` only in the React Native repo; elsewhere strict `isolated`.
- Node pinned per repo in `package.json` `engines` and/or `.nvmrc`; never restate it.
- Biome = linter + formatter everywhere.
- Latest/available version comes from the registry, never web-search snippets or memory: `npm view <pkg> version` (or `dist-tags` / `versions`). Pin exact versions (tech.md §9.3); a native package (e.g. `sharp`) must match the version of any Lambda layer or prebuilt binary carrying it.

## 11. Scripts
### 11.1
Colons add a mode/scope to a base action: `lint` `lint:fix` `clean:ios`.
### 11.2
Path = name: `domain:verb` → `scripts/[domain]/[domain]-[verb].{sh,mjs,mts}` (`schema:check` → `scripts/schema/schema-check.sh`); bare `verb` → `scripts/[verb]/[verb].*`. A mode is a flag on the same file (`demo:teardown` = `demo-seed.mjs --teardown`). A helper is named for what it does, beside the one script it serves (`synth/find-stack-cycles.mjs`); shared by two folders → `scripts/lib/`; CI-only → `scripts/ci/`. Composed in `package.json` (`check`) → no file. Files kebab; colons scripts-only.
### 11.3
Grouped scripts `domain:verb` (`schema:generate`, `secrets:set-pepper`, `release:tags`); bare verb only for a repo's main acts (`check` `lint` `test` `smoke` `release`). Verb names the act (`set-pepper` not `pepper`; `last-tag` not `latest`). The one target is positional (`smoke post`, `release <commit>`); options are flags.
### 11.4
Max three colon segments: `lint:fix` ✅ `release:tag:dev:rc` ❌.
### 11.5
Don't shadow lifecycle names (`install` `publish` `version` `start` `test`, `pre*`/`post*`) unless you want the behaviour; `prepare` (e.g. `lefthook install`) and `start` OK.
### 11.6
pnpm ignores user `pre*`/`post*` (`enablePrePostScripts` off); compose explicitly: `"build": "pnpm typecheck && tsc -b"`. `prepare` runs after install.
### 11.7
`release` creates the artefact (version, tag, merge, push); `deploy` pushes to servers. CI deploys on push → no `pnpm deploy` wrapping `git push`.
### 11.8
Never stub scripts (`"test": "echo 'no tests yet'"`); leave the slot empty.
### 11.9
Same action, same name in every repo (`lint`, `typecheck`, `release`).
### 11.10
Shell vs Node, both in `scripts/`:
```
runs tools, moves files, branches on exit code          shell
parses JSON/YAML/CSS/source, or compares numbers        Node (.mjs)
```
Shell until it needs a value out of a file (no `grep`/`sed`/`awk`/`bc` parsing for decisions; use a library's own parser/API).
Shell: `#!/bin/bash` + `set -e` always · `UPPER_SNAKE_CASE` globals, `lower_snake_case` locals and `lower_snake_case()` functions · header comment = usage (file name = purpose, universal §9.1) · exit prefixes ✅ ❌ ⚠️ 🔀 · shared logic in `scripts/lib/[name].sh`, `source`d, failing via `return`.

## 13. Hooks and secret scanning
### 13.5
betterleaks in Lefthook pre-commit on staged content; a hit blocks the commit. Setup: `brew install betterleaks`, then `pnpm exec lefthook install`.
- False positive → `.betterleaksignore` as `commit:path:rule-id:line`.
- Never a custom top-level `prefilter`: with `[extend] useDefault` the default silently replaces it.
- `--no-verify` used → flag it in the PR.
- Secret in history → revoke first, then decide on a coordinated purge (force-push breaks clones).
### 13.6
Lefthook (not Husky):
```
pre-commit   betterleaks on staged content + Biome on staged files
pre-push     full tsc --noEmit + repo-wide consistency checks
```
Scope picks the hook, not speed: per-file → pre-commit; editing one file can make another wrong → pre-push. CI is the authoritative gate.
