---
inclusion: auto
name: skills
description: Agent skills (modern-web-guidance, impeccable, find-skills) and how to load them from this root. Load before writing web HTML, CSS or client-side JS (dialogs, forms, tables, dates, accessibility, performance), when the user names a skill, or before installing one.
---
# Skills

A skill is a folder with a `SKILL.md` and its references, installed with `pnpm dlx skills`. Each
skill sits in the repo that uses it, so it is versioned with that code.

## Loading a skill from this root

The IDE discovers skills only in the opened folder's `.kiro/skills/`, and this workspace opens the
parent. **Read `<repo>/.kiro/skills/<name>/SKILL.md` yourself** when its trigger below matches,
then follow it, **before proposing or editing**, not after. Run the skill's commands with cwd at that repo (e.g. `web/`), not the root.
Finish the skill's own steps too: the reply that delivers the change ends with its disclosure
section (`### Modern Web Guidance` for `modern-web-guidance`), even when a hook asks for brevity.

## Which skill, when

| Skill | Where | Use for | Not for |
|---|---|---|---|
| `impeccable` | `web/.kiro/skills/impeccable/` | **Only when the user names it** (`impeccable`, `/impeccable`). Never load it on your own, even for design work | Everything else |
| `modern-web-guidance` | `web/.kiro/skills/modern-web-guidance/` | Before writing HTML, CSS or client-side JS: dialogs, popovers, forms, validation, tables, dark mode, view transitions, accessibility, Core Web Vitals, images, sanitization | Backend, CI, tooling config, tests, renames |
| `find-skills` | `~/.kiro/skills/find-skills/` (global, every workspace) | The user asks whether a skill exists for X. Run its `skills find` search before answering from memory | Using an installed skill |

When the user calls `impeccable`, `modern-web-guidance` still picks the platform API that
implements its design. Coding standards win over either skill where they conflict.

`app/` has no skills yet. `impeccable` covers native screens too; install it there when the repo
exists.

## Install or update

1. In the target repo: `pnpm dlx skills add <owner>/<repo>`, scope **Project**.
2. The installer puts files in `.agents/skills/<name>/` (gitignored) and symlinks
   `.kiro/skills/<name>` to them. A symlink to an ignored folder is dead in every other clone, so
   **replace it with a real copy and delete `.agents/`**:
   `rm .kiro/skills/<name> && cp -R .agents/skills/<name> .kiro/skills/<name> && rm -rf .agents`
3. Commit `.kiro/skills/<name>/` and `skills-lock.json`.

An update re-creates the symlink; repeat step 2 after every update.

`impeccable` has its own installer: `pnpm dlx impeccable install`, scope **Project**. It writes a
real folder, so step 2 does not apply. Its engine binary is cached per user at
`~/.impeccable/bin/<version>/impeccable`, outside the repo. If the download fails, fetch the
release asset by hand, check its sha256 against `scripts/engine-checksums.txt` and copy it there.
A stale `~/.impeccable/bin/impeccable` takes precedence over the pinned engine; delete it.
