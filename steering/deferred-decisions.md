---
inclusion: manual
description: "Decisions we've made but deliberately deferred, each with an adopt-when trigger. Manual-inclusion — pull in when planning."
---
# Deferred Decisions
Evaluated and decided, deferred until they earn their place; each names the trigger that activates it. Pull in (`#deferred-decisions.md`) when planning. Not ADRs (in force), not a roadmap (features).

Entry format (a pointer, not a plan):
```
**[Title]**
- **Adopt when:** [concrete trigger]
- **Why deferred:** [one line]
- **Why we'll adopt:** [one line: cost of not having it once the trigger fires]
```
Graduating, when a trigger fires: (1) implement, (2) move the rule into the relevant standards file (+ ADR if significant), (3) delete the entry, (4) announce. Only *open* deferrals here.

---
**Backend observability**
- **Adopt when:** the first feature a person must hear about failing reaches `prod`.
- **Why deferred:** which alarms should reach a person, and through what subscription, is undecided; alarms are billed, so `setupAlarms` is not called (`amplify/config/alarms-config.ts`).
- **Why we'll adopt:** until then an alarm pages nobody.

**Asset URL signing**
- **Adopt when:** a file served through the assets CDN must be visible to some users only.
- **Why deferred:** public cached URLs or short-TTL signed URLs is a product decision; every cache behaviour in `amplify/config/assets-cdn-config.ts` follows from it.
- **Why we'll adopt:** until then anyone holding a URL gets the file.
