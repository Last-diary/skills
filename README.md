# skills

Reusable skills for AI coding agents.

This repository stores self-contained `SKILL.md` workflows plus optional helper scripts, metadata, references, and assets. Detailed usage lives inside each skill folder.

## Skill Index

| Skill | Function | Platforms | Path |
|---|---|---|---|
| `routatic-claude-code` | Deploys or repairs Claude Code with Routatic Proxy for OpenCode models, including Node/npm bootstrap, key loading, persisted environment variables, proxy autostart, and launch helpers. | Windows, Ubuntu | [`skills/routatic-claude-code`](skills/routatic-claude-code/) |

## Repository Rules

- Keep each skill self-contained.
- Keep detailed setup instructions inside the skill's `SKILL.md`.
- Do not commit local secrets, keys, generated binaries, or machine-specific caches.
