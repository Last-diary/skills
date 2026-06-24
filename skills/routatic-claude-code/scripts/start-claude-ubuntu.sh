#!/usr/bin/env bash
set -euo pipefail

PORT="${PORT:-3456}"
MODEL="${MODEL:-glm-5.2}"
MODE="${1:-normal}"

if [ -f "$HOME/.config/routatic-proxy/env" ]; then
  # shellcheck disable=SC1091
  . "$HOME/.config/routatic-proxy/env"
fi

export NVM_DIR="$HOME/.nvm"
if [ -s "$NVM_DIR/nvm.sh" ]; then
  # shellcheck disable=SC1091
  . "$NVM_DIR/nvm.sh"
fi

export ANTHROPIC_BASE_URL="${ANTHROPIC_BASE_URL:-http://127.0.0.1:$PORT}"
export ANTHROPIC_AUTH_TOKEN="${ANTHROPIC_AUTH_TOKEN:-unused}"
export NO_PROXY="${NO_PROXY:-127.0.0.1}"
export DISABLE_TELEMETRY="${DISABLE_TELEMETRY:-true}"
export DISABLE_COST_WARNINGS="${DISABLE_COST_WARNINGS:-true}"
export PATH="$HOME/.local/bin:$PATH"

if ! (echo >"/dev/tcp/127.0.0.1/$PORT") >/dev/null 2>&1; then
  if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
    systemctl --user start routatic-proxy.service || true
    sleep 1
  fi
fi

if ! (echo >"/dev/tcp/127.0.0.1/$PORT") >/dev/null 2>&1; then
  routatic-proxy stop >/dev/null 2>&1 || true
  pkill -f "routatic-proxy serve" >/dev/null 2>&1 || true
  nohup routatic-proxy serve -p "$PORT" >"$HOME/.config/routatic-proxy/routatic-proxy.log" 2>&1 &
  sleep 2
fi

case "$MODE" in
  full|bypass|bypassPermissions)
    exec claude --model "$MODEL" --permission-mode bypassPermissions
    ;;
  auto)
    exec claude --model "$MODEL" --permission-mode auto
    ;;
  normal|"")
    exec claude --model "$MODEL"
    ;;
  *)
    echo "Usage: $0 [normal|auto|full]" >&2
    exit 2
    ;;
esac
