# skills

Reusable skills for AI coding agents.

This repository stores self-contained `SKILL.md` workflows plus optional helper scripts, metadata, and references. The goal is to make repeatable setup and automation tasks easy for another model or agent to run again without reconstructing the process from chat history.

## What Is A Skill?

A skill is a folder that teaches an AI agent how to perform a specific task reliably. Each skill should be portable, concise, and safe to reuse.

Typical structure:

```text
skills/<skill-name>/
  SKILL.md
  agents/
  scripts/
  references/
  assets/
```

Only `SKILL.md` is required. Other folders are included when the workflow benefits from scripts, UI metadata, detailed references, or reusable assets.

## Skill Index

| Skill | Function | Platforms | Path |
|---|---|---|---|
| `routatic-claude-code` | Installs and configures Claude Code with Routatic Proxy for OpenCode Go/Zen models. Handles machines without Node/npm, installs Claude Code from npm, installs Routatic Proxy, reads `key.txt`, persists environment variables, configures proxy startup, and prints normal/full-permission Claude launch commands. | Windows, Ubuntu | [`skills/routatic-claude-code`](skills/routatic-claude-code/) |

## Current Skills

### `routatic-claude-code`

Use this skill when you want Claude Code to call OpenCode models through Routatic Proxy.

It supports:

- Native Windows setup.
- Native Ubuntu setup.
- Installing Node.js/npm when missing.
- Installing Claude Code with `npm install -g @anthropic-ai/claude-code@latest`.
- Installing Routatic Proxy.
- Reading an OpenCode API key from a local `key.txt`.
- Persisting environment variables.
- Starting or autostarting Routatic Proxy.
- Verifying with `claude --model glm-5.2 --print "hi"`.
- Providing normal and full-permission launch commands.

The key file is intentionally not committed. To use the skill, create:

```text
skills/routatic-claude-code/key.txt
```

and put the raw OpenCode key inside.

## Usage

Clone or download this repository, then open the relevant skill folder and follow its `SKILL.md`.

For example:

```powershell
cd skills\routatic-claude-code
powershell -ExecutionPolicy Bypass -File .\scripts\bootstrap-windows.ps1
```

or on Ubuntu:

```bash
cd skills/routatic-claude-code
bash ./scripts/bootstrap-ubuntu.sh
```

## Repository Rules

- Keep each skill self-contained.
- Keep `SKILL.md` concise and action-oriented.
- Put deterministic helper logic in `scripts/`.
- Put longer details in `references/`.
- Do not commit local secrets, keys, generated binaries, or machine-specific caches.

## Security

The repository intentionally ignores common secret and generated files, including `key.txt`, `.env*`, private keys, `bin/`, and `node_modules/`.

Before publishing a new skill, scan for tokens and credentials. A skill should include reusable process, not private state.
