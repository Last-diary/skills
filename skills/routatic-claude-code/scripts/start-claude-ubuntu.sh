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
export ANTHROPIC_AUTH_TOKEN="${ANTHROPIC_AUTH_TOKEN:-test}"
export NO_PROXY="${NO_PROXY:-127.0.0.1}"
export DISABLE_TELEMETRY="${DISABLE_TELEMETRY:-true}"
export DISABLE_COST_WARNINGS="${DISABLE_COST_WARNINGS:-true}"
export PATH="$HOME/.local/bin:$PATH"

if ! routatic-proxy status 2>/dev/null | grep -q "running"; then
  routatic-proxy serve -b -p "$PORT"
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
