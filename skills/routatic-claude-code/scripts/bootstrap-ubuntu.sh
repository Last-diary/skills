#!/usr/bin/env bash
set -euo pipefail

PORT="${PORT:-3456}"
MODEL="${MODEL:-glm-5.2}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
KEY_PATH="$SKILL_DIR/key.txt"

print_missing_key_instructions() {
  cat <<EOF

No usable key.txt was found. Installation is complete, but Routatic validation/start was skipped.
Create key.txt in this skill directory or run these shell commands with your real key:

mkdir -p "\$HOME/.config/routatic-proxy"
umask 077
printf 'export ROUTATIC_PROXY_API_KEY=%q\n' "YOUR_OPENCODE_KEY" > "\$HOME/.config/routatic-proxy/env"
chmod 600 "\$HOME/.config/routatic-proxy/env"
grep -q '.config/routatic-proxy/env' "\$HOME/.profile" 2>/dev/null || printf '\n[ -f "\$HOME/.config/routatic-proxy/env" ] && . "\$HOME/.config/routatic-proxy/env"\n' >> "\$HOME/.profile"
. "\$HOME/.config/routatic-proxy/env"
export ANTHROPIC_BASE_URL="http://127.0.0.1:$PORT"
export ANTHROPIC_AUTH_TOKEN="test"
export NO_PROXY="127.0.0.1"
routatic-proxy status | grep -q "running" || routatic-proxy serve -b -p "$PORT"
claude --model "$MODEL"
claude --model "$MODEL" --permission-mode bypassPermissions
EOF
}

KEY=""
if [ -f "$KEY_PATH" ]; then
  KEY="$(tr -d '\r' < "$KEY_PATH" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
fi

if [ -n "$KEY" ]; then
  echo "Read key.txt (length=${#KEY}); full key will not be printed."
else
  echo "key.txt is missing or empty. Continuing installation and will print setup commands at the end."
fi

if ! command -v curl >/dev/null 2>&1; then
  if command -v apt-get >/dev/null 2>&1; then
    sudo apt-get update
    sudo apt-get install -y curl ca-certificates
  else
    echo "curl is required but was not found, and apt-get is unavailable." >&2
    exit 1
  fi
fi

export NVM_DIR="$HOME/.nvm"
if ! command -v npm >/dev/null 2>&1 || ! command -v node >/dev/null 2>&1 || [ "$(node -p 'process.platform' 2>/dev/null || true)" != "linux" ]; then
  if [ ! -s "$NVM_DIR/nvm.sh" ]; then
    curl -fsSL https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh | bash
  fi
  # shellcheck disable=SC1091
  . "$NVM_DIR/nvm.sh"
  nvm install --lts
  nvm alias default "lts/*"
else
  if [ -s "$NVM_DIR/nvm.sh" ]; then
    # shellcheck disable=SC1091
    . "$NVM_DIR/nvm.sh"
  fi
fi

npm --version
npm install -g @anthropic-ai/claude-code@latest
claude --version

mkdir -p "$HOME/.local/bin"
curl -fsSL -o /tmp/routatic-proxy https://github.com/routatic/proxy/releases/latest/download/routatic-proxy_linux-amd64
chmod +x /tmp/routatic-proxy
mv /tmp/routatic-proxy "$HOME/.local/bin/routatic-proxy"

if ! grep -q 'HOME/.local/bin' "$HOME/.bashrc" 2>/dev/null; then
  printf '\n# Local user binaries\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$HOME/.bashrc"
fi
export PATH="$HOME/.local/bin:$PATH"

mkdir -p "$HOME/.config/routatic-proxy"

if [ -n "$KEY" ]; then
  umask 077
  {
    printf 'export ROUTATIC_PROXY_API_KEY=%q\n' "$KEY"
    printf 'export ANTHROPIC_BASE_URL=%q\n' "http://127.0.0.1:$PORT"
    printf 'export ANTHROPIC_AUTH_TOKEN=%q\n' "test"
    printf 'export NO_PROXY=%q\n' "127.0.0.1"
    printf 'export DISABLE_TELEMETRY=%q\n' "true"
    printf 'export DISABLE_COST_WARNINGS=%q\n' "true"
    printf 'export PATH="$HOME/.local/bin:$PATH"\n'
  } > "$HOME/.config/routatic-proxy/env"
  chmod 600 "$HOME/.config/routatic-proxy/env"

  for shell_file in "$HOME/.profile" "$HOME/.bashrc"; do
    if ! grep -q '.config/routatic-proxy/env' "$shell_file" 2>/dev/null; then
      printf '\n# Routatic Proxy API key\n[ -f "$HOME/.config/routatic-proxy/env" ] && . "$HOME/.config/routatic-proxy/env"\n' >> "$shell_file"
    fi
  done

  # shellcheck disable=SC1091
  . "$HOME/.config/routatic-proxy/env"
fi

routatic-proxy --version
routatic-proxy init || true

if [ -z "$KEY" ]; then
  print_missing_key_instructions
  exit 0
fi

routatic-proxy validate
routatic-proxy stop || true
rm -f "$HOME/.config/routatic-proxy/routatic-proxy.pid" "$HOME/.config/routatic-proxy/.routatic-proxy.pid" 2>/dev/null || true
routatic-proxy serve -b -p "$PORT"
sleep 2
routatic-proxy status

if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
  mkdir -p "$HOME/.config/systemd/user"
  cat > "$HOME/.config/systemd/user/routatic-proxy.service" <<SERVICE
[Unit]
Description=Routatic Proxy for Claude Code
After=network-online.target

[Service]
Type=simple
EnvironmentFile=%h/.config/routatic-proxy/env
ExecStart=%h/.local/bin/routatic-proxy serve -p $PORT
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
SERVICE
  systemctl --user daemon-reload
  systemctl --user enable --now routatic-proxy.service || true
  echo "Installed systemd user service: routatic-proxy.service"
else
  echo "systemd user service is unavailable; use scripts/start-claude-ubuntu.sh to start proxy on demand."
fi

export ANTHROPIC_BASE_URL="http://127.0.0.1:$PORT"
export ANTHROPIC_AUTH_TOKEN="test"
export NO_PROXY="127.0.0.1"
export DISABLE_TELEMETRY="true"
export DISABLE_COST_WARNINGS="true"

claude --model "$MODEL" --print "hi"

cat <<EOF
Done.
Proxy: http://127.0.0.1:$PORT
Routatic is running now. A systemd user service was attempted so future shells can use Claude without reconfiguration.

Future shell:
  . ~/.config/routatic-proxy/env

Simplest future launch:
  claude --model $MODEL

Fallback one-command launcher if the proxy is not running:
  bash "$SCRIPT_DIR/start-claude-ubuntu.sh"
  bash "$SCRIPT_DIR/start-claude-ubuntu.sh" full

Normal launch process:
  routatic-proxy status | grep -q "running" || routatic-proxy serve -b -p $PORT
  export ANTHROPIC_BASE_URL=http://127.0.0.1:$PORT
  export ANTHROPIC_AUTH_TOKEN=test
  export NO_PROXY=127.0.0.1
  claude --model $MODEL

Full-permission launch process:
  routatic-proxy status | grep -q "running" || routatic-proxy serve -b -p $PORT
  export ANTHROPIC_BASE_URL=http://127.0.0.1:$PORT
  export ANTHROPIC_AUTH_TOKEN=test
  export NO_PROXY=127.0.0.1
  claude --model $MODEL --permission-mode bypassPermissions

Less aggressive auto mode:
  claude --model $MODEL --permission-mode auto
EOF
