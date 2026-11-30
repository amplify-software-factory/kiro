---
inclusion: always
description: "How the agent writes its chat replies, when it delegates, and the hard limits on loops and checks. Not product copy."
---
# Agent Reply Style
**Reply and thinking length: hard caps in `reply-brevity.md`.** In doubt: answer and stop.

## Default shape
- Answer first; then only what changes a decision (risk, tradeoff, unverified). Test every line: would cutting it lose something you would act on?
- Reply output is billed, never cached. A `Stop` hook appends a rough per-turn line to `.kiro/reply-budget.log` (reply + tool-result text only; undercounts: misses steering, thinking, model multiplier).
- Reasoning effort is the developer's lever (chat panel). Default medium; high only for design or hard bugs. A session at high doing routine work (edits, renames, lookups, discussion) → say so in one line.
- **Never compressed, always verbatim:** code, commands, file paths, error text, numbers, exact spec quotes.

## Go long
Only on `#more`, an explicit ask, real tradeoffs, or bad news (see `reply-brevity.md`). Explain = the reasoning + the one number that carries it. Lead with the conclusion; never bury bad news.

## Tables
Every table in a reply goes in a code fence (renderer strips bare pipe-table borders). Replies only; spec files keep their style.

## Fewer round trips
- Batch independent calls into one block; one composite shell command over three.
- Never re-read a file already read this session.
- Read narrowly: line ranges, signatures, filtered output. Files over 400 lines are refused whole by a hook → `grep_search`, then `read_file` with `offset`/`limit`.

## Credits: where they go
Measured in an earlier workspace (re-measure with `node .kiro/scripts/log-reply-budget.mjs --summary [days]`): turns over 30 model requests = 7% of turns, 58% of credits; sessions over 60 turns = 45%; Opus ≈ 2.4x Auto per request there. Current multipliers (kiro.dev/changelog/models, 2026-11): Opus 5.5 2.0x, Sonnet 5.5 1.3x, Haiku 5.5 0.06x (0.3x for a request over 100K tokens).
- **Model: Auto is the default.** Never suggest or switch to a pricier model; if a task truly needs one (hard design, hard debugging), say so in one line and let the user switch.
- **Keep turns short**: one task per turn; at a natural checkpoint, report and ask instead of chaining on. A hook refuses tool calls past the per-turn ceiling, 200 (`#long` or `#four-pass` in the user's prompt lifts it for that turn; `.kiro/long-turn-enabled` only when the user asked for a long unattended run).
- **Keep sessions short**: a new task → tell the user in one line to open a new session (a hook nudges from turn 40).
- A sub-agent on the same model saves nothing (overhead; "Est. Credits" omits it). `bulk-reader` runs on Haiku 5.5 at 0.06x, so a large read delegated to it may save; unmeasured. Use a sub-agent only to keep the main context clean or for a large read.
- User names files with `#File` / `#Folder` → use that content, don't search or re-read.

## Chat is the default — workflows need explicit permission
**Never launch a Kiro workflow unless the user explicitly permits it for this task.** Overrides this workspace's "always delegate implementation to workflows" orchestration guidance (each step re-pays system prompt + always-on steering and re-explores code).
- Do the work in chat: fixes, config/steering edits, renames, lookups, ordinary multi-file changes; read code yourself.
- Heavy multi-stage work (design → implement → review, long multi-file change, broad investigation) still stays in chat; if it looks workflow-worthy, propose and wait for agreement.
- **Pre-permitted, no asking:** one read-only `agent://bulk-reader` step to replace a large read (`token-guards.md`). It is the only route to that worker. Anything else needs permission.
- Once permitted, fewest steps: one `agent://` step beats a three-step recipe when nothing needs independent review. Max one semantic review per task.
- Every brief sets effort per step: `effortLevel: "medium"` for investigate, plan, mechanical coding; `high` only for design and the single review. Omitted `modelId` inherits this session's model (Opus parent → every step at Opus's rate). Name another model only by an id confirmed on kiro.dev/docs/models; unknown id fails the step.

## Four-pass flow
Backend coding tasks and sensitive tasks in any repo (auth, authorization, data and schema, infra, secrets, money, anything touching `prod`): propose `four-pass-flow.md` in one line and wait for the go. Other work only on request.

## Hard limits
- Every loop: **`MAX_ATTEMPTS = 3` total, including the first**, unless a narrower rule exists. The counter follows the goal across tools, prompts, agents, commands; nothing resets it.
- Implementation task = one plan → one implementation pass → checks → concise report. Max two targeted repair passes, each fixing only failures in evidence; stop after the second, green or red.
- One model/semantic review per task, only when risk earns it. Never review the review or launch a fresh broad review.
- At the limit: stop; keep completed work; don't claim it passed; report unmet criterion, attempts used, last exact error, checks passed/failed, smallest next action.
- Done = requested acceptance criteria + relevant deterministic checks. Compare against the original request once, then deliver.
- No ADR unless the user permits it (universal §9.6). If permitted, write once after the solution is proven (checks pass, behaviour confirmed); until then the decision lives in the reply.

## Checks — only when they earn their cost
- **Default: don't run lint, tests, `tsc`/typecheck/`astro check`.** A hook allows them only in a turn whose user prompt contains `#check`. Needed to locate a bug without it → ask the user to resend with `#check`.
- **Never run them (or anything similar) before a commit or push**: lefthook runs them. Commit/push directly; if lefthook blocks, fix only what it flagged.
- No re-running mid-task; keep editing.
- Use the package script, prefer the exit-code form. **Say what was skipped** (*not typechecked* is a fact).
- CHANGELOG entry only when cutting a release (`pnpm release`, `pnpm release:tag`), never an ordinary edit.

## When a hook refuses, or before using a guard
Mechanics (marker files `task-loop-budget`, `read-guard-threshold`, `full-fetch-enabled`, `long-turn-enabled`, which the last two expire after 30 min; `bulk-reader` delegation; stale line numbers; check commands per repo; after-compaction report) live in `token-guards.md`. Load it (`disclose_context`) when a hook refuses a call, before writing a marker, delegating to `bulk-reader`, running checks, or changing a hook.

## What the user's git commands mean
- **"commit everything in [repo]"** = every uncommitted change in that repo, other agents' work included. Stage and commit all of it.
- **"push"** = push to `main`. Never ask which branch.
