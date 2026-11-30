---
inclusion: manual
---
backend §9.3 §9.4 (index: backend-coding-standards.md)

## 9. CI
### 9.3 Quality gates
Before `pipeline-deploy`, fastest first, any failure aborts: `install --frozen-lockfile` → `lint` → `betterleaks` (full history) → `typecheck` → `test` → `schema:check`. CI is authoritative (universal §13.6).
- `pnpm synth:check`: runs `amplify/backend.ts` with `ampx`'s CDK context so the GraphQL transformer validates relationships and `@auth` (no AWS account, ~40 s). Lefthook pre-push only, not `amplify.yml` (`pipeline-deploy` synths first anyway).
- It writes templates and runs `scripts/synth/find-stack-cycles.mjs`: `Ref`/`Fn::GetAtt`/`Fn::Sub`/`DependsOn` cycles between resources of each template, nested and intra-stack, CloudFormation logical ids.
```
lint · typecheck · test · schema:check  types, style, logic, client type bundle        blind: transformer decisions
synth:check                             relationships, @auth, directives, indexes,    blind: live-service rejections
                                        stack cycles (between and inside templates)
sandbox deploy                          service rejections, stack cycles              blind: existing-environment history
```
- Existing-env history (Cognito append-only pool schema) fails only against that env; deploy to it. No layer replaces the next.

### 9.4 Config publishing
After deploy, CI publishes `amplify_outputs.json` + client-safe schema type bundle to `platform-config`. Never hand-edit; CI overwrites.
