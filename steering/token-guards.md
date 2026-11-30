---
inclusion: auto
name: token-guards
description: >
  Operating manual for this workspace's token-saving hooks and limits — the large-read guard
  (read-guard-threshold), the web_fetch full-mode guard, the checks gate (#check keyword),
  the loop budget (task-loop-budget marker, invoke_sub_agent ceilings), the per-turn tool ceiling
  (long-turn-enabled marker) and session-length nudge, measuring credits (reply-budget.log,
  --summary), delegating to bulk-reader, stale line numbers, and when a CHANGELOG entry is written. Load when a hook refuses a tool call,
  before raising a guard threshold or writing a marker file, before delegating to bulk-reader or a
  sub-agent, before running lint/typecheck/tests, or when changing any hook or loop-budget script.
---
# Token guards — the operating manual
Rules: `agent-reply-style.md`. This file = how the enforcing hooks work. A refusal message names its own escape; this covers the rest.

Harness baseline (verified 2026-10-04): every tool result capped at ≈30,000 chars (rest saved to a file), so no single output exceeds ≈8k tokens. Guards protect the mid-size band.

## The large-read guard
`.kiro/hooks/shunt-large-read.json` refuses whole-file `read_file` over 400 lines, and `cat`/`less`/`more` on the same (a file in context is re-sent every later turn as a cache read, ~1/10 fresh input). Fails open.
```
Edit a known part        read_file with offset/limit, after grep_search locates the lines
Understand a file        read_code (signatures >10k chars, or a selector for one symbol) — chat only
Question spanning files  grep_search + targeted reads; bulk-reader only per the rule below
```
Inside a workflow step `read_code` and `invoke_sub_agent` don't exist: `grep_search` + `read_file` `offset`/`limit`.

`bulk-reader` (`.kiro/agents/bulk-reader.md`): Claude Haiku 5.5 (0.06x per request up to 100K tokens, **0.3x for the whole request above it**; Auto = 1.0x), own context, returns `path:line` bullets, caps its own reading at ~80K tokens (its prompt is the only guard; hooks don't fire in sub-agents). Pin verified 2026-11-09: the step's `session.json` recorded `modelId: claude-haiku-5.5` though the launch said "auto". **Retrieval only, never judgement.**
- Reach it with `invoke_sub_agent` when exposed, else `run_workflow` `agent://bulk-reader` (one read-only step; pre-approved in `agent-reply-style.md`). It has no write tool, so no `report_path`.
- The reply can come back truncated. No closing `Complete:` / `Pilot:` line → ask for it before trusting the list.
- Whether it saves credits is unmeasured. The old "no saving" figure (1.67 → 2.57 credits) was a same-model sub-agent; at 0.06x the break-even moves.

### Never delegate a question a tool decides exactly
A model infers; `grep`, `tsc`, Biome decide.
```
string/pattern occurs, and where       grep_search
does this type-check                    the repo's typecheck script
breaks a rule we already encode         the repo's lint script
what the code does / how files relate   bulk-reader
```
A survey that could be a lint rule should not be sent. A finding is a candidate, never a conclusion: check its quoted evidence; shaky predicate → ask for three examples before the full sweep.

### A line number is true only when read
An edit above a line shifts every line below; pre-edit surveys go stale.
- Writes can't land wrong: `str_replace` matches text (`not found` / `found multiple times`, loud). The quoted line, not the number, is the address.
- Reads can, silently: stale `offset` returns the wrong range, no error. Confirm the quoted line is in what came back; absent → survey is stale, re-survey.
- Apply edits highest line number first.
A targeted read needs no delegation.

### Cost ranking: don't load it · load a slice · delegate
Slice = one narrow call. Delegation = always-on steering + agent prompt (≈7–8k tokens) + latency, billed at Haiku's rate. Delegate when the whole large thing is needed for a small answer; for a read a slice answers, don't.

### Raising the guard for a refactor
```bash
echo 2000 > .kiro/read-guard-threshold   # takes effect on the next read
rm .kiro/read-guard-threshold            # when the task is done
```
A file because hooks have no `env` block (`SHUNT_MIN_LINES` needs a restart); read fresh every call, outranks the variable, gitignored. **Say when raising it**; restore before the task closes. Survey first; raise only for the editing half, once targets and line numbers are known.

## The web_fetch guard
`.kiro/hooks/guard-web-fetch-mode.json` refuses `web_fetch` `mode: "full"` unless a reason is in `.kiro/full-fetch-enabled` (task-marker rules: reason required, 30 min). Bounded modes pass: `truncated` caps at 8,192 chars (escalatable), `selective` + `searchPhrase` returns matching sections. Largely superseded by the 30k-char cap. Since IDE 1.4.121 fetches ask sites for Markdown, so pages may be smaller; unmeasured.

## The turn and session budget
`.kiro/scripts/guard-turn-budget.sh`, two hooks, state in `~/.cache/kiro-hooks/<workspace>-<hash>/.turn-budget/` keyed by session:
- `count-session-turns.json` (UserPromptSubmit): resets the turn's tool count; from turn 40, every 10 turns, prints a one-line new-session nudge.
- `guard-turn-tool-budget.json` (PreToolUse, all tools): refuses tool calls past `TURN_TOOL_CEILING` (200 in the script) in one turn. Stop, report done/next/blocked, ask. A user prompt containing `#long` lifts it for that turn; `#four-pass` lifts it and the checks gate together (for the flow in `four-pass-flow.md`). Otherwise lift only when the user asked for a long unattended run: `echo "<reason>" > .kiro/long-turn-enabled` (task-marker rules: reason required, 30 min).
- Thresholds: `TURN_TOOL_CEILING`, `SESSION_NUDGE_TURN`, `SESSION_NUDGE_EVERY` at the top of the script. After changing it, run `./.kiro/scripts/check-turn-budget-guard.sh`.

## After compaction
`.kiro/hooks/report-after-compaction.json` (PostCompact, command, no credits) prints the live markers (`task-loop-budget`, `read-guard-threshold`, and `long-turn-enabled` / `full-fetch-enabled` only while fresh) so the summary can't lose them. Silent when none. Tested by running the script; whether Kiro fires `PostCompact` is unverified. Don't rename or delete a marker because the summary forgot it.

## Settings that cost context (IDE, not files)
- **Kiro Agent: Memory**: `read_write` loads memories into every session, workers included. Off or "Use only" unless wanted.
- **Use workflows**: keep "When asked".
- MCP servers and Powers add tool definitions before the first prompt; disable what the task doesn't use.

## Measuring credits
`.kiro/hooks/log-reply-budget.json` (Stop) appends billed credits per turn to `.kiro/reply-budget.log` from Kiro's own records (`~/.kiro/sessions/**/messages.jsonl` `usage_summary`): credits, model requests, tools, tool-output estimate, peak context %, model. Report: `node .kiro/scripts/log-reply-budget.mjs --summary [days]` (by day, by model, long turns, long sessions, top 5 turns).

## The loop budget
### Task marker and mechanical gate
Before a multi-step task delegates work, write `.kiro/task-loop-budget`:
```text
task=<stable-kebab-case-id>
attempt=1
```
- `task` = the user's current goal, unchanged across follow-ups/tools/agents. `attempt`: `1` planned pass, `2`/`3` the two repair passes.
- Increment **before** a repair pass; never decrement, reuse an old id, or rename to reset. Remove the marker when the task closes. New id only for a new user goal or an explicit instruction after a limit report.

`.kiro/hooks/guard-agent-loop-budget.json` gates `invoke_sub_agent`: per session+task, **three sub-agent invocations and one semantic/model review**.
- A refused/failed/cancelled invocation still consumes its attempt; changing the agent name resets nothing.
- State in `~/.cache/kiro-hooks/<workspace>-<hash>/.loop-budget/` (outside workspace, disposable after the task, atomic-locked). Never delete marker, state or lock to recover budget mid-task. Empty lock >30s = crashed hook, auto-recovered.
- No valid marker → session-scoped attempt 1 (review ceiling still holds). Refuses an attempt lower than the highest seen for that task.
- `run_workflow` is not gated: set the workflow's `repeat` `maxIterations` / `onMaxIterations`; steering limits still apply.
- Whenever this section, the hook, or either loop-budget script changes, run `./.kiro/scripts/check-agent-loop-budget-guard.sh` (guard fails open; this test is the only regression signal).
- The hook counts tool boundaries only; it can't see that edits began a repair pass or that reasoning was a review. Steering owns those boundaries; the mechanical limit is a backstop, never permission to spend all three slots.

## The checks gate
`.kiro/hooks/guard-verification-commands.json` refuses `lint`, `typecheck`, `test`, `synth:check`, `astro check`, bare `tsc --noEmit`, `biome check`, `vitest` (incl. piped/chained forms) unless the user's prompt for this turn contains `#check` or `#four-pass` (flag written by `guard-turn-budget.sh prompt`, `lib/turn-state.sh`). No marker, no agent override: a check needed to locate a bug → stop and ask the user to resend with `#check`. `check-read-guards.sh` exempt (reads shell, <1s).

Always the package script, never the underlying tool (`app`'s `typecheck` generates Uniwind type artefacts before `tsc`; bare `tsc --noEmit` can pass on a stale `uniwind-types.d.ts`).
```
backend   typecheck: pnpm run typecheck               lint: pnpm run lint · lint:fix   tests: pnpm run test (vitest)
web       typecheck: pnpm run typecheck (astro check) lint: pnpm run lint · lint:fix   tests: pnpm run test (vitest)
app       typecheck: pnpm run typecheck               lint: pnpm run lint · lint:fix   tests: pnpm run test, if present
```
`astro check` ≠ `tsc`: it also checks templates, frontmatter, islands; `.astro` template errors surface nowhere else.

### Run a check for its exit code, not its transcript
```bash
pnpm run lint > /tmp/lint.log 2>&1 && echo "lint OK" || { echo "lint FAILED"; tail -30 /tmp/lint.log; }
```
- Never delegate a check to `bulk-reader` (quiet on pass; cheap model judging errors = silent-failure risk).
- Never delegate a git command (not recoverable; commit contents are judgement).
- A worker earns its place only on a *failing* run with genuinely large output, captured to a file.
- Outside the gate: `.kiro/scripts/check-read-guards.sh`; run whenever the read guards change (they fail open; this test is the only signal).

## The CHANGELOG
Written only by the release scripts: `pnpm release` (merge `main` into `prod`), then `pnpm release:tag`. Assembled from the commit log since the previous tag; author = whoever cuts the release. Only `backend/CHANGELOG.md` exists; it owns its format. Pre-release records → commit body, troubleshooting runbook, or a comment beside the code.
