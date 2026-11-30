# kiro

The `.kiro` folder of Amplify Software Factory, a starter workspace for a product built on AWS Amplify Gen 2. It sits
at the workspace root as `.kiro/`, next to `backend/`, `web/` and `platform-config/`, and its repo is named `kiro`.
Kiro reads it as the workspace's steering, hooks and agents.

It holds the specification (`steering/product.md` and `steering/product-specs/`), the coding standards
(`steering/coding-standards/`), the repo map (`steering/tech.md`), and the hooks and guard scripts that keep agent
sessions short. The sample product is called Sampleco; its GitHub organization is written once, in `tech.md`.

The standards assume one stack: Amplify Gen 2 backend, Astro + React web, React Native mobile, pnpm, and a
`platform-config` repo that CI writes the backend outputs and schema types into.

## Start a new project from this repo

`npx create-amplify-software-factory <folder>` does steps 1 and 3 for this repo and the other template layers
(backend, web, platform-config) at once, and commits the result. The steps below are the same work by hand.

1. Clone it as the workspace's `.kiro/` and keep its history, so template updates merge cleanly later:
   `git clone git@github.com:amplify-software-factory/kiro.git .kiro`, then `git remote rename origin template`.
2. Write your product: `steering/product.md`, and a shard in `steering/product-specs/` per area (`product.md` says
   how). The two core shards describe what the template backend does; extend them as your features add roles,
   approvals and notification kinds.
3. Set your GitHub organization in the one line in `steering/tech.md`.
4. `steering/deferred-decisions.md` holds the deferrals the backend cites; add yours in its entry format. Add MCP
   servers to `settings/mcp.json` if the project has any.
5. Create a repo named `kiro` in your organization, `git remote add origin <its URL>`, and push `main`.

Everything else (coding standards, hooks, scripts, `agents/`, `token-guards.md`, `agent-reply-style.md`,
`four-pass-flow.md`) is project-agnostic: change it in the template first, then merge it into projects.

## Pull template updates

```
git fetch template
git merge template/main
```

A conflict in `product.md`, a core shard or the `tech.md` organization line keeps your text. Your product shards
never go back to the template.

## Credits

Weekly, see where credits went (by day, by model, long turns, long sessions, top 5 turns):

```bash
node .kiro/scripts/log-reply-budget.mjs --summary 7
```

Per-turn lines land in `.kiro/reply-budget.log` (Stop hook, local only).

- Model: Auto. Reasoning effort: medium for routine work (edits, renames, lookups); high only for design or hard bugs. Set both in the chat panel.
- Prompt keywords: `#check` allows lint/typecheck/tests for that turn; `#long` lifts the 200-tool-call ceiling for that turn; `#four-pass` grants both and starts the flow in `four-pass-flow.md`.
- One task per session; the agent nudges a new session from turn 40.
- Worker model: `claude-haiku-5.5` (0.06x). It bills 5x once a request passes 100K tokens, so `bulk-reader` caps its own reading at ~80K tokens.
- `report-after-compaction.sh` (PostCompact) restates live guard markers after Kiro compacts a conversation. Not a token saving; it keeps the guards from being forgotten.

## License

[MIT](LICENSE)
