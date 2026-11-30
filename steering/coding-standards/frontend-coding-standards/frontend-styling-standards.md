---
inclusion: manual
---
frontend §9.1 §9.2 §9.7 (index: frontend-coding-standards.md)

## 9. Tokens
### 9.1
Token values live in CSS (Tailwind CSS-first, shared by mobile and web), never TypeScript.
```
@layer theme + theme variant  library's raw variables, re-valued     reaches library + derived vars, className, colour hooks
@theme                        our tokens needing a utility class    reaches className, colour hooks
@theme static                 anything JS must resolve              reaches raw-token hook only
```
Use `@theme static` for JS: plain `@theme` reaches JS only once a `className` references it; `static` always emits (and still generates utilities).
### 9.2
Retheme raw `--x`, never `--color-x` (library derives hover/soft/secondary via `color-mix()` over `--x`). Re-value a primitive (`--eclipse`) over restating dependants.
### 9.7
Declare surface/foreground pairs where a script reads them; gate their contrast (frontend §10).
