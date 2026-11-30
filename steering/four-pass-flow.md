---
inclusion: auto
name: four-pass-flow
description: "The four-pass flow for a coding task: plan, implement, refactor and quality, bug hunt, smoke. Load when the user says four-pass or asks for the four steps, and when proposing it for a backend or sensitive task (auth, authorization, data and schema, infra, secrets, money, prod)."
---
# Four-pass flow

## Start
- Runs only on an explicit go: `#four-pass: <task>` or `#four-pass on item 3`. Asking for a plan is not a go.
- Backend or sensitive task: propose the flow in one line and wait for the go. Sensitive means auth, authorization, data and schema, infra, secrets, money, prod.

## Gates
- `#four-pass` grants `#check` and `#long` for that turn only: verification runs allowed, tool-call ceiling lifted.
- Every later prompt in the flow (a "go" after the plan, a follow-up) must carry `#four-pass` again, or the gates return. If one refuses, ask the user to resend with it.

## Limits
- One session, one pass per step, no looping.
- The bug hunt is the task's first repair pass, a smoke fix the second (`agent-reply-style.md` "Hard limits"). Nothing else repairs.

## Steps
0. **Plan** (before the passes). 5 lines max: files to touch, approach, main risk, what is out of scope. Continue unless it needs a decision only the user can make. Sensitive task: stop and wait for the user's go.
1. **Implement.** Biome, `tsc` or a test may run to debug code being written, never as a gate before commit/push (`agent-reply-style.md` "Checks").
2. **Refactor and quality.** Behaviour-neutral: if a refactor needs a behaviour change, stop and say so. Scope is code written or changed in this task; renaming or deleting outside the diff needs the user's say.
   - No comments or JSDoc by default (universal §9.1): delete them. Rename, move or split until the code says it; keep only a one-line why the code cannot say.
   - Balance DRY vs decoupling; name for the long term. Priority: consistency, comprehension, readability.
3. **Bug hunt.** Take a step back and review what we did against the original request: does the final `git diff` do what was asked, and what did we miss or break? Review the diff, not the repo. Fix what is found; quote the line for every finding on auth or money. One pass, then stop.
4. **Smoke** where it applies: `pnpm smoke [suite]` against `main` (backend §13.4). Say when it does not apply. A failure gets one targeted fix; if it still fails, stop and report the last exact error.

## Finish
Commit after step 4 (universal §13.2). Report per step in one line: done, found, skipped.
