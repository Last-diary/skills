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
$env:ANTHROPIC_AUTH_TOKEN = "unused"
$env:NO_PROXY = "127.0.0.1"
$env:DISABLE_TELEMETRY = "true"
$env:DISABLE_COST_WARNINGS = "true"

function Test-PortOpen {
  param([int]$PortToTest)
  try {
    $client = [Net.Sockets.TcpClient]::new()
    $async = $client.BeginConnect("127.0.0.1", $PortToTest, $null, $null)
    $ok = $async.AsyncWaitHandle.WaitOne(1000)
    if ($ok) { $client.EndConnect($async) }
    $client.Close()
    return $ok
  } catch {
    return $false
  }
}

if (-not (Test-PortOpen -PortToTest $Port)) {
  Start-Process -FilePath $proxyPath -ArgumentList @("serve", "-p", "$Port") -WindowStyle Hidden
  Start-Sleep -Seconds 2
}

$args = @("--model", $Model)
if ($FullPermission) {
  $args += @("--permission-mode", "bypassPermissions")
} elseif ($AutoMode) {
  $args += @("--permission-mode", "auto")
}

& claude @args
