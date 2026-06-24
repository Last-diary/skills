---
name: routatic-claude-code
description: Deploy or repair Claude Code with Routatic Proxy on native Windows or native Ubuntu, including machines without Node.js/npm. Use when Codex needs to install Node/npm, install Claude Code from npm, install routatic-proxy, read an OpenCode key from key.txt in this skill directory, persist the key and Claude proxy variables, configure proxy autostart, and verify Claude Code can use OpenCode models such as glm-5.2.
---

# Routatic Claude Code

Install Claude Code and Routatic Proxy so Claude Code can call OpenCode Go/Zen models through a local Anthropic-compatible proxy.

## Inputs

- Expect `key.txt` in this skill directory, next to `SKILL.md`.
- Treat `key.txt` as raw OpenCode key text. Trim whitespace and never print the full key.
- If `key.txt` is missing or empty, still install Node/npm, Claude Code, and Routatic Proxy when possible. Then output commands for setting the key, writing environment variables, starting Routatic, and launching Claude.
- Use native Windows or native Ubuntu. Do not assume WSL.
- Use `glm-5.2` unless the user asks for another model.

## Run Bootstrap

Windows:

```powershell
cd <skill-directory>
powershell -ExecutionPolicy Bypass -File .\scripts\bootstrap-windows.ps1
```

Ubuntu:

```bash
cd <skill-directory>
bash ./scripts/bootstrap-ubuntu.sh
```

Both scripts derive the skill directory from their own location and read `../key.txt`, so the skill can be moved as a folder.

Use force mode only when the user explicitly wants to reinstall/update installed components:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\bootstrap-windows.ps1 -Force
```

```bash
FORCE=1 bash ./scripts/bootstrap-ubuntu.sh
```

## What The Scripts Do

- Install Node.js/npm when missing.
- Install Claude Code with `npm install -g @anthropic-ai/claude-code@latest` only when `claude` is missing, unless force mode is used.
- Install Routatic Proxy only when missing, unless force mode is used.
- Try npm in this order: official npm registry, mirror registries, then the existing `HTTP_PROXY`/`HTTPS_PROXY`/`ALL_PROXY` environment if present.
- Try downloads in this order: official endpoint, mirror endpoint when available, then the existing proxy environment if present.
- If all network paths fail, stop and tell the user to set `HTTP_PROXY`/`HTTPS_PROXY` or provide a reachable network.
- Set Claude proxy variables to:
  - `ANTHROPIC_BASE_URL=http://127.0.0.1:3456`
  - `ANTHROPIC_AUTH_TOKEN=unused`
  - `NO_PROXY=127.0.0.1`
- Avoid `routatic-proxy serve -b`; use `routatic-proxy serve -p <port>` because daemon mode may report running without listening.

## Windows Behavior

- Install Node.js LTS with `winget` when `npm` is missing.
- Download `routatic-proxy_windows-amd64.exe` to `.\bin\routatic-proxy.exe`.
- Persist `ROUTATIC_PROXY_API_KEY`, Claude proxy variables, and telemetry/cost-warning variables as Windows user environment variables when a key is available.
- Add `.\bin` to the user `PATH`.
- Stop existing Routatic processes before starting a new one.
- Register or replace a Windows logon scheduled task named `RoutaticProxy` using `serve -p 3456`.
- Start Routatic with `Start-Process ... serve -p 3456`, verify the port is listening, then run `claude --model glm-5.2 --print "hi"`.

## Ubuntu Behavior

- Install `curl` and `ca-certificates` with `apt-get` when needed.
- Install Node.js/npm with `nvm` when native Linux `node`/`npm` is missing.
- Download `routatic-proxy_linux-amd64` to `~/.local/bin/routatic-proxy`.
- Write two env files when a key is available:
  - `~/.config/routatic-proxy/env` for shells, with `export KEY=VALUE`.
  - `~/.config/routatic-proxy/systemd.env` for systemd, with plain `KEY=VALUE`.
- Add shell loading lines to `~/.profile` and `~/.bashrc`.
- Stop existing Routatic processes before configuring startup.
- Prefer a systemd user service named `routatic-proxy.service` using `EnvironmentFile=%h/.config/routatic-proxy/systemd.env` and `serve -p 3456`.
- If systemd user services are unavailable, start a `nohup routatic-proxy serve -p 3456` fallback.
- Verify the port is listening, then run `claude --model glm-5.2 --print "hi"`.

## Missing Key Output

If no key is found, report that installation completed but Routatic validation/start was skipped. Include platform-specific commands to:

- Set `ROUTATIC_PROXY_API_KEY`.
- Set `ANTHROPIC_BASE_URL`, `ANTHROPIC_AUTH_TOKEN=unused`, and `NO_PROXY`.
- Start Routatic with `routatic-proxy serve -p 3456`.
- Launch Claude with normal and full-permission commands.

## Launch Process To Report

After a successful install, tell the user to open a new terminal and use:

```bash
claude --model glm-5.2
```

Full-permission launch:

```bash
claude --model glm-5.2 --permission-mode bypassPermissions
```

Also report the fallback launchers. They check/start Routatic first, set Claude proxy variables for the current process, then start Claude.

Windows:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\start-claude-windows.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\start-claude-windows.ps1 -FullPermission
powershell -ExecutionPolicy Bypass -File .\scripts\start-claude-windows.ps1 -AutoMode
```

Ubuntu:

```bash
bash ./scripts/start-claude-ubuntu.sh
bash ./scripts/start-claude-ubuntu.sh full
bash ./scripts/start-claude-ubuntu.sh auto
```

## Manual Verification

Windows:

```powershell
$env:ANTHROPIC_BASE_URL="http://127.0.0.1:3456"
$env:ANTHROPIC_AUTH_TOKEN="unused"
$env:NO_PROXY="127.0.0.1"
routatic-proxy serve -p 3456
claude --model glm-5.2 --print "hi"
```

Ubuntu:

```bash
. ~/.config/routatic-proxy/env
routatic-proxy serve -p 3456
claude --model glm-5.2 --print "hi"
```

## Operational Notes

- Routatic listens on `127.0.0.1:3456` by default.
- Change the port with `-Port 3457` on Windows or `PORT=3457` on Ubuntu.
- Use the fallback launchers if a new terminal cannot find the persisted environment variables or if proxy autostart is unavailable.
- Warn that `--permission-mode bypassPermissions` skips permission prompts and should only be used in trusted local workspaces.
- Do not place the full key in logs or final responses. Reporting key length is acceptable.
