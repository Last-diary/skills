# last_diary

`last_diary` is a public repository for reusable Codex/Claude-style skills: small, self-contained workflows that help an AI agent repeat practical setup, automation, and tooling tasks reliably.

The repository is organized around `skills/`. Each skill lives in its own folder and includes a required `SKILL.md`, plus optional scripts and metadata.

## Skill Index

| Skill | Purpose | Location |
|---|---|---|
| `routatic-claude-code` | Installs and configures Claude Code with Routatic Proxy on native Windows or Ubuntu. It can install Node/npm when missing, install Claude Code from npm, install Routatic Proxy, read an OpenCode key from `key.txt`, persist environment variables, configure proxy startup, and provide normal/full-permission launch commands. | [`skills/routatic-claude-code`](skills/routatic-claude-code/) |

## Repository Layout

```text
skills/
  routatic-claude-code/
    SKILL.md
    agents/
    scripts/
```

## Usage

Copy or reference a skill folder, then follow its `SKILL.md`. Some skills may expect local secret files such as `key.txt`; those files are intentionally ignored and should not be committed.

## Security

Do not commit API keys, tokens, generated binaries, local caches, or machine-specific secrets. This repository is intended to hold reusable instructions and scripts only.
