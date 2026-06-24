---
name: routatic-claude-code
description: Deploy or repair Claude Code with Routatic Proxy on a native Windows or native Ubuntu environment, including machines that do not have Node.js/npm yet. Use when Codex needs to install Node/npm, install Claude Code from npm, install routatic-proxy, read an OpenCode key from key.txt in this skill directory, persist the key as a system/user environment variable, start Routatic Proxy, and verify Claude Code can use OpenCode models such as glm-5.2.
---

# Routatic Claude Code

Install Claude Code and Routatic Proxy so Claude Code can call OpenCode Go/Zen models through a local Anthropic-compatible proxy.

## Inputs

- `key.txt` must exist in this skill directory, next to `SKILL.md`.
- `key.txt` contains the OpenCode key as raw text. Trim whitespace and never print the full key.
- If `key.txt` is missing or empty, still install Node/npm, Claude Code, and Routatic Proxy when possible. Then output platform-specific commands for setting `ROUTATIC_PROXY_API_KEY`, Claude proxy variables, starting Routatic, and launching Claude.
- After successful configuration, output that the normal goal is: open a new terminal and run `claude --model glm-5.2`. Also output the fallback launch scripts in case proxy autostart or shell environment loading fails.
- Use native Windows or native Ubuntu. Do not assume WSL.
- The target may not have Node.js or npm. Install them first, then install Claude Code with npm.

## Choose Platform

- On Windows, run `scripts/bootstrap-windows.ps1`.
- On Ubuntu, run `scripts/bootstrap-ubuntu.sh`.
- Both scripts use only relative paths from their own script location to find `../key.txt`.

## Windows Bootstrap

From PowerShell:

```powershell
cd <skill-directory>
powershell -ExecutionPolicy Bypass -File .\scripts\bootstrap-windows.ps1
```

The Windows script:

- Reads `.\key.txt`.
- Installs Node.js LTS via `winget` when `npm` is missing.
- Installs Claude Code using `npm install -g @anthropic-ai/claude-code@latest`.
- Downloads `routatic-proxy_windows-amd64.exe` into `.\bin\routatic-proxy.exe`.
- If `key.txt` is present, persists `ROUTATIC_PROXY_API_KEY` as a Windows user environment variable.
- If no key is available, prints the exact PowerShell commands needed to set the key and start Claude.
- Runs `routatic-proxy init`, `validate`, `serve -b`.
- Attempts to register a Windows logon scheduled task named `RoutaticProxy`.
- Persists Claude Code proxy variables as Windows user environment variables:
  - `ANTHROPIC_BASE_URL=http://127.0.0.1:3456`
  - `ANTHROPIC_AUTH_TOKEN=test`
  - `NO_PROXY=127.0.0.1`
- Verifies with `claude --model glm-5.2 --print "hi"`.
- Prints simple future launch commands and fallback launch script commands.

## Ubuntu Bootstrap

From a shell:

```bash
cd <skill-directory>
bash ./scripts/bootstrap-ubuntu.sh
```

The Ubuntu script:

- Reads `./key.txt`.
- Installs `curl`/`ca-certificates` via `apt-get` if needed.
- Installs Node/npm via `nvm` if native Linux Node/npm is missing.
- Installs Claude Code using `npm install -g @anthropic-ai/claude-code@latest`.
- Downloads `routatic-proxy_linux-amd64` into `~/.local/bin/routatic-proxy`.
- If `key.txt` is present, persists `ROUTATIC_PROXY_API_KEY` in `~/.config/routatic-proxy/env` with mode `600`.
- If no key is available, prints the exact shell commands needed to set the key and start Claude.
- Runs `routatic-proxy init`, `validate`, `serve -b`.
- Attempts to install a systemd user service named `routatic-proxy.service`.
- Persists Claude Code proxy variables in `~/.config/routatic-proxy/env`.
- Verifies with `claude --model glm-5.2 --print "hi"`.
- Prints simple future launch commands and fallback launch script commands.

## Manual Verification

Windows:

```powershell
routatic-proxy status
$env:ANTHROPIC_BASE_URL="http://127.0.0.1:3456"
$env:ANTHROPIC_AUTH_TOKEN="test"
claude --model glm-5.2 --print "hi"
```

Ubuntu:

```bash
. ~/.config/routatic-proxy/env
export ANTHROPIC_BASE_URL="http://127.0.0.1:3456"
export ANTHROPIC_AUTH_TOKEN="test"
routatic-proxy status
claude --model glm-5.2 --print "hi"
```

## Launch Process To Report

After success, tell the user the intended day-to-day flow is just:

```bash
claude --model glm-5.2
```

That works when the proxy autostart is active and the shell has loaded the persisted proxy environment variables.

If that does not work, use the fallback launchers. They start/check Routatic Proxy first, set Claude proxy environment variables, then start Claude.

Windows normal fallback:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\start-claude-windows.ps1
```

Windows full-permission fallback:

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\start-claude-windows.ps1 -FullPermission
```

Ubuntu normal fallback:

```bash
bash ./scripts/start-claude-ubuntu.sh
```

Ubuntu full-permission fallback:

```bash
bash ./scripts/start-claude-ubuntu.sh full
```

For manual startup, use these full commands.

Windows normal launch:

```powershell
if (-not (routatic-proxy status | Select-String "running")) { routatic-proxy serve -b -p 3456 }
$env:ANTHROPIC_BASE_URL="http://127.0.0.1:3456"
$env:ANTHROPIC_AUTH_TOKEN="test"
$env:NO_PROXY="127.0.0.1"
claude --model glm-5.2
```

Windows full-permission launch:

```powershell
if (-not (routatic-proxy status | Select-String "running")) { routatic-proxy serve -b -p 3456 }
$env:ANTHROPIC_BASE_URL="http://127.0.0.1:3456"
$env:ANTHROPIC_AUTH_TOKEN="test"
$env:NO_PROXY="127.0.0.1"
claude --model glm-5.2 --permission-mode bypassPermissions
```

Ubuntu normal launch:

```bash
. ~/.config/routatic-proxy/env
routatic-proxy status | grep -q "running" || routatic-proxy serve -b -p 3456
export ANTHROPIC_BASE_URL="http://127.0.0.1:3456"
export ANTHROPIC_AUTH_TOKEN="test"
export NO_PROXY="127.0.0.1"
claude --model glm-5.2
```

Ubuntu full-permission launch:

```bash
. ~/.config/routatic-proxy/env
routatic-proxy status | grep -q "running" || routatic-proxy serve -b -p 3456
export ANTHROPIC_BASE_URL="http://127.0.0.1:3456"
export ANTHROPIC_AUTH_TOKEN="test"
export NO_PROXY="127.0.0.1"
claude --model glm-5.2 --permission-mode bypassPermissions
```

## Operational Notes

- Routatic listens on `127.0.0.1:3456` by default.
- `claude` alone works only after proxy autostart and persisted environment loading are working. Otherwise use the fallback launch scripts.
- If port `3456` conflicts, rerun the scripts with a different port:
  - Windows: `.\scripts\bootstrap-windows.ps1 -Port 3457`
  - Ubuntu: `PORT=3457 bash ./scripts/bootstrap-ubuntu.sh`
- Prefer Routatic Proxy for OpenCode Go/Zen because it handles Claude Code's Anthropic-style request conversion.
- Do not place the full key in logs or final responses. Reporting key length is acceptable.
- When no key is available, finish by telling the user the install completed but proxy validation/start was skipped, then provide the generated commands.
- Warn that `bypassPermissions` skips permission checks and should only be used in trusted local workspaces.
