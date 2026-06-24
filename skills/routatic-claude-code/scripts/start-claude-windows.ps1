param(
  [string]$Model = "glm-5.2",
  [switch]$FullPermission,
  [switch]$AutoMode,
  [int]$Port = 3456
)

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$skillDir = Split-Path -Parent $scriptDir
$proxyPath = Join-Path $skillDir "bin\routatic-proxy.exe"

if (-not (Test-Path -LiteralPath $proxyPath)) {
  $proxyPath = "routatic-proxy"
}

$env:ANTHROPIC_BASE_URL = "http://127.0.0.1:$Port"
$env:ANTHROPIC_AUTH_TOKEN = "test"
$env:NO_PROXY = "127.0.0.1"
$env:DISABLE_TELEMETRY = "true"
$env:DISABLE_COST_WARNINGS = "true"

$status = & $proxyPath status 2>$null | Out-String
if ($status -notmatch "running") {
  & $proxyPath serve -b -p $Port
  Start-Sleep -Seconds 2
}

$args = @("--model", $Model)
if ($FullPermission) {
  $args += @("--permission-mode", "bypassPermissions")
} elseif ($AutoMode) {
  $args += @("--permission-mode", "auto")
}

& claude @args
