param(
  [int]$Port = 3456,
  [string]$Model = "glm-5.2"
)

$ErrorActionPreference = "Stop"

function Add-PathIfExists {
  param([string]$PathToAdd)
  if ((Test-Path -LiteralPath $PathToAdd) -and (($env:PATH -split ";") -notcontains $PathToAdd)) {
    $env:PATH = "$PathToAdd;$env:PATH"
  }
}

function Refresh-CommonNodePaths {
  Add-PathIfExists "C:\Program Files\nodejs"
  Add-PathIfExists (Join-Path $env:APPDATA "npm")
  Add-PathIfExists (Join-Path $env:LOCALAPPDATA "Programs\nodejs")
}

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$skillDir = Split-Path -Parent $scriptDir
$keyPath = Join-Path $skillDir "key.txt"
$binDir = Join-Path $skillDir "bin"
$proxyPath = Join-Path $binDir "routatic-proxy.exe"
$taskName = "RoutaticProxy"

function Show-MissingKeyInstructions {
  Write-Host ""
  Write-Host "No usable key.txt was found. Installation is complete, but Routatic validation/start was skipped."
  Write-Host "Create key.txt in this skill directory or run these PowerShell commands with your real key:"
  Write-Host ""
  Write-Host '[Environment]::SetEnvironmentVariable("ROUTATIC_PROXY_API_KEY", "YOUR_OPENCODE_KEY", "User")'
  Write-Host ('[Environment]::SetEnvironmentVariable("ANTHROPIC_BASE_URL", "http://127.0.0.1:' + $Port + '", "User")')
  Write-Host '[Environment]::SetEnvironmentVariable("ANTHROPIC_AUTH_TOKEN", "test", "User")'
  Write-Host '[Environment]::SetEnvironmentVariable("NO_PROXY", "127.0.0.1", "User")'
  Write-Host '$env:ROUTATIC_PROXY_API_KEY="YOUR_OPENCODE_KEY"'
  Write-Host ('$env:ANTHROPIC_BASE_URL="http://127.0.0.1:' + $Port + '"')
  Write-Host '$env:ANTHROPIC_AUTH_TOKEN="test"'
  Write-Host '$env:NO_PROXY="127.0.0.1"'
  Write-Host ('if (-not (routatic-proxy status | Select-String "running")) { routatic-proxy serve -b -p ' + $Port + ' }')
  Write-Host ('claude --model ' + $Model)
  Write-Host ('claude --model ' + $Model + ' --permission-mode bypassPermissions')
}

$key = ""
if (Test-Path -LiteralPath $keyPath) {
  $key = (Get-Content -LiteralPath $keyPath -Raw).Trim()
}

$hasKey = -not [string]::IsNullOrWhiteSpace($key)
if ($hasKey) {
  Write-Host "Read key.txt (length=$($key.Length)); full key will not be printed."
} else {
  Write-Host "key.txt is missing or empty. Continuing installation and will print setup commands at the end."
}

[Environment]::SetEnvironmentVariable("ANTHROPIC_BASE_URL", "http://127.0.0.1:$Port", "User")
[Environment]::SetEnvironmentVariable("ANTHROPIC_AUTH_TOKEN", "test", "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", "127.0.0.1", "User")
[Environment]::SetEnvironmentVariable("DISABLE_TELEMETRY", "true", "User")
[Environment]::SetEnvironmentVariable("DISABLE_COST_WARNINGS", "true", "User")

if ($hasKey) {
  [Environment]::SetEnvironmentVariable("ROUTATIC_PROXY_API_KEY", $key, "User")
  $env:ROUTATIC_PROXY_API_KEY = $key
}
$env:ANTHROPIC_BASE_URL = "http://127.0.0.1:$Port"
$env:ANTHROPIC_AUTH_TOKEN = "test"
$env:NO_PROXY = "127.0.0.1"
$env:DISABLE_TELEMETRY = "true"
$env:DISABLE_COST_WARNINGS = "true"

Refresh-CommonNodePaths
if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
  if (-not (Get-Command winget -ErrorAction SilentlyContinue)) {
    throw "npm was not found and winget is unavailable. Install Node.js LTS manually, then rerun this script."
  }

  Write-Host "npm was not found. Installing Node.js LTS with winget..."
  winget install --id OpenJS.NodeJS.LTS --source winget --accept-package-agreements --accept-source-agreements --silent
  Refresh-CommonNodePaths
}

if (-not (Get-Command npm -ErrorAction SilentlyContinue)) {
  throw "npm is still unavailable after Node.js installation. Open a new terminal or add Node.js to PATH, then rerun this script."
}

npm --version
npm install -g @anthropic-ai/claude-code@latest
claude --version

New-Item -ItemType Directory -Force -Path $binDir | Out-Null
Invoke-WebRequest -Uri "https://github.com/routatic/proxy/releases/latest/download/routatic-proxy_windows-amd64.exe" -OutFile $proxyPath

$userPath = [Environment]::GetEnvironmentVariable("PATH", "User")
if (($userPath -split ";") -notcontains $binDir) {
  [Environment]::SetEnvironmentVariable("PATH", "$userPath;$binDir", "User")
}
$env:PATH = "$binDir;$env:PATH"

& $proxyPath --version
& $proxyPath init 2>$null

if (-not $hasKey) {
  Show-MissingKeyInstructions
  exit 0
}

& $proxyPath validate
& $proxyPath stop 2>$null
& $proxyPath serve -b -p $Port
Start-Sleep -Seconds 2
& $proxyPath status

try {
  $action = New-ScheduledTaskAction -Execute $proxyPath -Argument "serve -p $Port"
  $trigger = New-ScheduledTaskTrigger -AtLogOn
  Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Description "Start Routatic Proxy for Claude Code" -Force | Out-Null
  Write-Host "Registered Windows logon task: $taskName"
} catch {
  Write-Host "Could not register Windows logon task. Use the launch script to start Routatic when needed."
  Write-Host $_.Exception.Message
}

claude --model $Model --print "hi"

Write-Host "Done. Open a new terminal to pick up persisted environment variables."
Write-Host "Proxy: http://127.0.0.1:$Port"
Write-Host "Routatic is running now and a logon task was attempted so future terminals can use Claude without reconfiguration."
Write-Host ""
Write-Host "Simplest future launch:"
Write-Host "  claude --model $Model"
Write-Host ""
Write-Host "Fallback one-command launcher if the proxy is not running:"
Write-Host "  powershell -ExecutionPolicy Bypass -File `"$scriptDir\start-claude-windows.ps1`""
Write-Host "  powershell -ExecutionPolicy Bypass -File `"$scriptDir\start-claude-windows.ps1`" -FullPermission"
Write-Host ""
Write-Host "Normal launch process:"
Write-Host "  if (-not (routatic-proxy status | Select-String `"running`")) { routatic-proxy serve -b -p $Port }"
Write-Host "  `$env:ANTHROPIC_BASE_URL=`"http://127.0.0.1:$Port`""
Write-Host "  `$env:ANTHROPIC_AUTH_TOKEN=`"test`""
Write-Host "  `$env:NO_PROXY=`"127.0.0.1`""
Write-Host "  claude --model $Model"
Write-Host ""
Write-Host "Full-permission launch process:"
Write-Host "  if (-not (routatic-proxy status | Select-String `"running`")) { routatic-proxy serve -b -p $Port }"
Write-Host "  `$env:ANTHROPIC_BASE_URL=`"http://127.0.0.1:$Port`""
Write-Host "  `$env:ANTHROPIC_AUTH_TOKEN=`"test`""
Write-Host "  `$env:NO_PROXY=`"127.0.0.1`""
Write-Host "  claude --model $Model --permission-mode bypassPermissions"
Write-Host ""
Write-Host "Less aggressive auto mode:"
Write-Host "  claude --model $Model --permission-mode auto"
Write-Host "Model test: claude --model $Model --print `"hi`""
