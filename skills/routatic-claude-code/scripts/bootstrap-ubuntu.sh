#!/usr/bin/env bash
set -euo pipefail

PORT="${PORT:-3456}"
MODEL="${MODEL:-glm-5.2}"
FORCE="${FORCE:-0}"

NPM_REGISTRIES=(
  "https://registry.npmjs.org/"
  "https://registry.npmmirror.com/"
  "https://npmreg.proxy.ustclug.org/"
)
NODE_MIRRORS=(
  "https://nodejs.org/dist"
  "https://npmmirror.com/mirrors/node"
  "https://cdn.npmmirror.com/binaries/node"
)

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
SKILL_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
KEY_PATH="$SKILL_DIR/key.txt"
CONFIG_DIR="$HOME/.config/routatic-proxy"
SHELL_ENV="$CONFIG_DIR/env"
SYSTEMD_ENV="$CONFIG_DIR/systemd.env"

have_proxy() {
  [ -n "${HTTP_PROXY:-}${HTTPS_PROXY:-}${ALL_PROXY:-}${http_proxy:-}${https_proxy:-}${all_proxy:-}" ]
}

without_proxy_env() {
  env -u HTTP_PROXY -u HTTPS_PROXY -u ALL_PROXY -u http_proxy -u https_proxy -u all_proxy "$@"
}

clear_npm_proxy() {
  npm config delete proxy >/dev/null 2>&1 || true
  npm config delete https-proxy >/dev/null 2>&1 || true
}

apply_existing_proxy_to_npm() {
  local proxy="${HTTPS_PROXY:-${https_proxy:-${HTTP_PROXY:-${http_proxy:-${ALL_PROXY:-${all_proxy:-}}}}}}"
  [ -n "$proxy" ] || return 1
  npm config set proxy "$proxy" >/dev/null 2>&1 || true
  npm config set https-proxy "$proxy" >/dev/null 2>&1 || true
  return 0
}

try_npm_install() {
  local package="$1"
  local registry

  clear_npm_proxy
  for registry in "${NPM_REGISTRIES[@]}"; do
    echo "Trying npm registry without proxy: $registry"
    if without_proxy_env npm install -g "$package" --registry "$registry"; then
      return 0
    fi
  done

  if have_proxy; then
    echo "npm registries failed; retrying with existing proxy environment."
    apply_existing_proxy_to_npm || true
    for registry in "${NPM_REGISTRIES[@]}"; do
      if npm install -g "$package" --registry "$registry"; then
        return 0
      fi
    done
  fi

  cat >&2 <<EOF
npm install failed through official and mirror registries.
If your network requires a proxy, set it and rerun:
  export HTTPS_PROXY=http://host:port
  export HTTP_PROXY=http://host:port
  npm config set proxy "\$HTTP_PROXY"
  npm config set https-proxy "\$HTTPS_PROXY"
EOF
  return 1
}

curl_download() {
  local output="$1"
  shift
  local url

  for url in "$@"; do
    echo "Trying download without proxy: $url"
    if without_proxy_env curl -fsSL -o "$output" "$url"; then
      return 0
    fi
  done

  if have_proxy; then
    echo "Downloads failed; retrying with existing proxy environment."
    for url in "$@"; do
      if curl -fsSL -o "$output" "$url"; then
        return 0
      fi
    done
  fi

  cat >&2 <<EOF
Download failed through official and mirror endpoints.
If your network requires a proxy, set it and rerun:
  export HTTPS_PROXY=http://host:port
  export HTTP_PROXY=http://host:port
EOF
  return 1
}

wait_for_port() {
  local port="$1"
  local i
  for i in $(seq 1 20); do
    if (echo >"/dev/tcp/127.0.0.1/$port") >/dev/null 2>&1; then
      return 0
    fi
    sleep 0.5
  done
  return 1
}

stop_existing_proxy() {
  routatic-proxy stop >/dev/null 2>&1 || true
  pkill -f "routatic-proxy serve" >/dev/null 2>&1 || true
  rm -f "$CONFIG_DIR/routatic-proxy.pid" "$CONFIG_DIR/.routatic-proxy.pid" 2>/dev/null || true
}

print_missing_key_instructions() {
  cat <<EOF

No usable key.txt was found. Installation is complete, but Routatic validation/start was skipped.
Create key.txt in this skill directory or run these shell commands with your real key:

mkdir -p "\$HOME/.config/routatic-proxy"
umask 077
cat > "\$HOME/.config/routatic-proxy/env" <<'ENV'
export ROUTATIC_PROXY_API_KEY=YOUR_OPENCODE_KEY
export ANTHROPIC_BASE_URL=http://127.0.0.1:$PORT
export ANTHROPIC_AUTH_TOKEN=unused
export NO_PROXY=127.0.0.1
export DISABLE_TELEMETRY=true
export DISABLE_COST_WARNINGS=true
export PATH="\$HOME/.local/bin:\$PATH"
ENV
cat > "\$HOME/.config/routatic-proxy/systemd.env" <<'ENV'
ROUTATIC_PROXY_API_KEY=YOUR_OPENCODE_KEY
ANTHROPIC_BASE_URL=http://127.0.0.1:$PORT
ANTHROPIC_AUTH_TOKEN=unused
NO_PROXY=127.0.0.1
DISABLE_TELEMETRY=true
DISABLE_COST_WARNINGS=true
ENV
chmod 600 "\$HOME/.config/routatic-proxy/env" "\$HOME/.config/routatic-proxy/systemd.env"
. "\$HOME/.config/routatic-proxy/env"
routatic-proxy serve -p "$PORT"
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
    curl_download /tmp/nvm-install.sh \
      "https://raw.githubusercontent.com/nvm-sh/nvm/v0.40.3/install.sh" \
      "https://cdn.jsdelivr.net/gh/nvm-sh/nvm@v0.40.3/install.sh"
    bash /tmp/nvm-install.sh
  fi
  # shellcheck disable=SC1091
  . "$NVM_DIR/nvm.sh"
  installed_node=0
  for mirror in "${NODE_MIRRORS[@]}"; do
    echo "Trying Node mirror without proxy: $mirror"
    if (
      unset HTTP_PROXY HTTPS_PROXY ALL_PROXY http_proxy https_proxy all_proxy
      NVM_NODEJS_ORG_MIRROR="$mirror" nvm install --lts
    ); then
      installed_node=1
      break
    fi
  done
  if [ "$installed_node" -ne 1 ] && have_proxy; then
    echo "Node mirror attempts failed; retrying with existing proxy environment."
    for mirror in "${NODE_MIRRORS[@]}"; do
      echo "Trying Node mirror with existing proxy: $mirror"
      if NVM_NODEJS_ORG_MIRROR="$mirror" nvm install --lts; then
        installed_node=1
        break
      fi
    done
  fi
  if [ "$installed_node" -ne 1 ]; then
    echo "Node installation failed. If needed, set HTTPS_PROXY/HTTP_PROXY and rerun." >&2
    exit 1
  fi
  nvm alias default "lts/*"
else
  if [ -s "$NVM_DIR/nvm.sh" ]; then
    # shellcheck disable=SC1091
    . "$NVM_DIR/nvm.sh"
  fi
fi

npm --version
if [ "$FORCE" = "1" ] || ! command -v claude >/dev/null 2>&1; then
  try_npm_install "@anthropic-ai/claude-code@latest"
else
  echo "Claude Code already installed: $(claude --version)"
fi
claude --version

mkdir -p "$HOME/.local/bin"
if [ "$FORCE" = "1" ] || ! command -v routatic-proxy >/dev/null 2>&1; then
  curl_download /tmp/routatic-proxy \
    "https://github.com/routatic/proxy/releases/latest/download/routatic-proxy_linux-amd64"
  chmod +x /tmp/routatic-proxy
  mv /tmp/routatic-proxy "$HOME/.local/bin/routatic-proxy"
else
  echo "routatic-proxy already installed: $(routatic-proxy --version)"
fi

if ! grep -q 'HOME/.local/bin' "$HOME/.bashrc" 2>/dev/null; then
  printf '\n# Local user binaries\nexport PATH="$HOME/.local/bin:$PATH"\n' >> "$HOME/.bashrc"
fi
export PATH="$HOME/.local/bin:$PATH"

mkdir -p "$CONFIG_DIR"

if [ -n "$KEY" ]; then
  umask 077
  {
    printf 'export ROUTATIC_PROXY_API_KEY=%q\n' "$KEY"
    printf 'export ANTHROPIC_BASE_URL=%q\n' "http://127.0.0.1:$PORT"
    printf 'export ANTHROPIC_AUTH_TOKEN=%q\n' "unused"
    printf 'export NO_PROXY=%q\n' "127.0.0.1"
    printf 'export DISABLE_TELEMETRY=%q\n' "true"
    printf 'export DISABLE_COST_WARNINGS=%q\n' "true"
    printf 'export PATH="$HOME/.local/bin:$PATH"\n'
  } > "$SHELL_ENV"
  {
    printf 'ROUTATIC_PROXY_API_KEY=%s\n' "$KEY"
    printf 'ANTHROPIC_BASE_URL=http://127.0.0.1:%s\n' "$PORT"
    printf 'ANTHROPIC_AUTH_TOKEN=unused\n'
    printf 'NO_PROXY=127.0.0.1\n'
    printf 'DISABLE_TELEMETRY=true\n'
    printf 'DISABLE_COST_WARNINGS=true\n'
  } > "$SYSTEMD_ENV"
  chmod 600 "$SHELL_ENV" "$SYSTEMD_ENV"

  for shell_file in "$HOME/.profile" "$HOME/.bashrc"; do
    if ! grep -q '.config/routatic-proxy/env' "$shell_file" 2>/dev/null; then
      printf '\n# Routatic Proxy environment\n[ -f "$HOME/.config/routatic-proxy/env" ] && . "$HOME/.config/routatic-proxy/env"\n' >> "$shell_file"
    fi
  done

  # shellcheck disable=SC1091
  . "$SHELL_ENV"
fi

routatic-proxy --version
routatic-proxy init || true

if [ -z "$KEY" ]; then
  print_missing_key_instructions
  exit 0
fi

routatic-proxy validate
stop_existing_proxy

if command -v systemctl >/dev/null 2>&1 && systemctl --user status >/dev/null 2>&1; then
  mkdir -p "$HOME/.config/systemd/user"
  cat > "$HOME/.config/systemd/user/routatic-proxy.service" <<SERVICE
[Unit]
Description=Routatic Proxy for Claude Code
After=network-online.target

[Service]
Type=simple
EnvironmentFile=%h/.config/routatic-proxy/systemd.env
ExecStart=%h/.local/bin/routatic-proxy serve -p $PORT
Restart=on-failure
RestartSec=3

[Install]
WantedBy=default.target
SERVICE
  systemctl --user daemon-reload
  systemctl --user enable --now routatic-proxy.service
  echo "Installed systemd user service: routatic-proxy.service"
else
  echo "systemd user service is unavailable; starting foreground-managed fallback."
  nohup routatic-proxy serve -p "$PORT" >"$CONFIG_DIR/routatic-proxy.log" 2>&1 &
fi

if ! wait_for_port "$PORT"; then
  echo "routatic-proxy did not listen on 127.0.0.1:$PORT" >&2
  exit 1
fi
routatic-proxy status || true

export ANTHROPIC_BASE_URL="http://127.0.0.1:$PORT"
export ANTHROPIC_AUTH_TOKEN="unused"
export NO_PROXY="127.0.0.1"
export DISABLE_TELEMETRY="true"
export DISABLE_COST_WARNINGS="true"

claude --model "$MODEL" --print "hi"

cat <<EOF
Done.
Proxy: http://127.0.0.1:$PORT
Routatic is running and autostart was configured when supported.

Simplest future launch:
  claude --model $MODEL

Fallback one-command launcher if the proxy is not running:
  bash "$SCRIPT_DIR/start-claude-ubuntu.sh"
  bash "$SCRIPT_DIR/start-claude-ubuntu.sh" full

Full-permission launch:
  claude --model $MODEL --permission-mode bypassPermissions
EOF
