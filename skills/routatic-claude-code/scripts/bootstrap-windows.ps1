param(
  [int]$Port = 3456,
  [string]$Model = "glm-5.2",
  [switch]$Force
)

$ErrorActionPreference = "Stop"

$NpmRegistries = @(
  "https://registry.npmjs.org/",
  "https://registry.npmmirror.com/",
  "https://npmreg.proxy.ustclug.org/"
)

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

function Get-ExistingProxy {
  foreach ($name in @("HTTPS_PROXY", "HTTP_PROXY", "ALL_PROXY")) {
    $value = [Environment]::GetEnvironmentVariable($name, "Process")
    if (-not $value) { $value = [Environment]::GetEnvironmentVariable($name, "User") }
    if (-not $value) { $value = [Environment]::GetEnvironmentVariable($name, "Machine") }
    if ($value) { return $value }
  }
  return $null
}

function Clear-NpmProxy {
  npm config delete proxy 2>$null | Out-Null
  npm config delete https-proxy 2>$null | Out-Null
}

function Invoke-WithoutProxy {
  param(
    [string]$FilePath,
    [string[]]$Arguments
  )

  $saved = @{}
  foreach ($name in @("HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "http_proxy", "https_proxy", "all_proxy")) {
    $saved[$name] = [Environment]::GetEnvironmentVariable($name, "Process")
    [Environment]::SetEnvironmentVariable($name, $null, "Process")
  }
  try {
    & $FilePath @Arguments
    return $LASTEXITCODE
  } finally {
    foreach ($name in $saved.Keys) {
      [Environment]::SetEnvironmentVariable($name, $saved[$name], "Process")
    }
  }
}

function Install-NpmPackageWithFallback {
  param([string]$Package)

  Clear-NpmProxy
  foreach ($registry in $NpmRegistries) {
    Write-Host "Trying npm registry without proxy: $registry"
    $exitCode = Invoke-WithoutProxy -FilePath "npm" -Arguments @("install", "-g", $Package, "--registry", $registry)
    if ($exitCode -eq 0) { return }
  }

  $proxy = Get-ExistingProxy
  if ($proxy) {
    Write-Host "npm registries failed; retrying with existing proxy environment."
    npm config set proxy $proxy | Out-Null
    npm config set https-proxy $proxy | Out-Null
    foreach ($registry in $NpmRegistries) {
      npm install -g $Package --registry $registry
      if ($LASTEXITCODE -eq 0) { return }
    }
  }

  throw "npm install failed. Set HTTP_PROXY/HTTPS_PROXY and rerun."
}

function Invoke-DownloadWithFallback {
  param(
    [string]$OutFile,
    [string[]]$Urls
  )

  foreach ($url in $Urls) {
    Write-Host "Trying download without proxy: $url"
    try {
      $saved = @{}
      foreach ($name in @("HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "http_proxy", "https_proxy", "all_proxy")) {
        $saved[$name] = [Environment]::GetEnvironmentVariable($name, "Process")
        [Environment]::SetEnvironmentVariable($name, $null, "Process")
      }
      try {
        Invoke-WebRequest -Uri $url -OutFile $OutFile -UseBasicParsing
      } finally {
        foreach ($name in $saved.Keys) {
          [Environment]::SetEnvironmentVariable($name, $saved[$name], "Process")
        }
      }
      return
    } catch {
      Write-Host $_.Exception.Message
    }
  }

  $proxy = Get-ExistingProxy
  if ($proxy) {
    Write-Host "Downloads failed; retrying with existing proxy: $proxy"
    foreach ($url in $Urls) {
      try {
        Invoke-WebRequest -Uri $url -OutFile $OutFile -UseBasicParsing -Proxy $proxy
        return
      } catch {
        Write-Host $_.Exception.Message
      }
    }
  }

  throw "Download failed. Set HTTP_PROXY/HTTPS_PROXY and rerun."
}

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

function Stop-RoutaticProcesses {
  param([string]$Proxy)
  & $Proxy stop 2>$null | Out-Null
  Get-CimInstance Win32_Process | Where-Object {
    $_.Name -match "routatic-proxy" -or $_.CommandLine -match "routatic-proxy.*serve"
  } | ForEach-Object {
    Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
  }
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
  Write-Host '[Environment]::SetEnvironmentVariable("ANTHROPIC_AUTH_TOKEN", "unused", "User")'
  Write-Host '[Environment]::SetEnvironmentVariable("NO_PROXY", "127.0.0.1", "User")'
  Write-Host '$env:ROUTATIC_PROXY_API_KEY="YOUR_OPENCODE_KEY"'
  Write-Host ('$env:ANTHROPIC_BASE_URL="http://127.0.0.1:' + $Port + '"')
  Write-Host '$env:ANTHROPIC_AUTH_TOKEN="unused"'
  Write-Host '$env:NO_PROXY="127.0.0.1"'
  Write-Host ('routatic-proxy serve -p ' + $Port)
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
[Environment]::SetEnvironmentVariable("ANTHROPIC_AUTH_TOKEN", "unused", "User")
[Environment]::SetEnvironmentVariable("NO_PROXY", "127.0.0.1", "User")
[Environment]::SetEnvironmentVariable("DISABLE_TELEMETRY", "true", "User")
[Environment]::SetEnvironmentVariable("DISABLE_COST_WARNINGS", "true", "User")

if ($hasKey) {
  [Environment]::SetEnvironmentVariable("ROUTATIC_PROXY_API_KEY", $key, "User")
  $env:ROUTATIC_PROXY_API_KEY = $key
}
$env:ANTHROPIC_BASE_URL = "http://127.0.0.1:$Port"
$env:ANTHROPIC_AUTH_TOKEN = "unused"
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
if ($Force -or -not (Get-Command claude -ErrorAction SilentlyContinue)) {
  Install-NpmPackageWithFallback "@anthropic-ai/claude-code@latest"
} else {
  Write-Host "Claude Code already installed: $(claude --version)"
}
claude --version

New-Item -ItemType Directory -Force -Path $binDir | Out-Null
if ($Force -or -not (Test-Path -LiteralPath $proxyPath)) {
  Invoke-DownloadWithFallback -OutFile $proxyPath -Urls @(
    "https://github.com/routatic/proxy/releases/latest/download/routatic-proxy_windows-amd64.exe"
  )
} else {
  Write-Host "routatic-proxy already exists: $proxyPath"
}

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
Stop-RoutaticProcesses -Proxy $proxyPath

try {
  Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue | Out-Null
  $action = New-ScheduledTaskAction -Execute $proxyPath -Argument "serve -p $Port"
  $trigger = New-ScheduledTaskTrigger -AtLogOn
  Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Description "Start Routatic Proxy for Claude Code" -Force | Out-Null
  Write-Host "Registered Windows logon task: $taskName"
} catch {
  Write-Host "Could not register Windows logon task. Use the launch script to start Routatic when needed."
  Write-Host $_.Exception.Message
}

Start-Process -FilePath $proxyPath -ArgumentList @("serve", "-p", "$Port") -WindowStyle Hidden
Start-Sleep -Seconds 2
if (-not (Test-PortOpen -PortToTest $Port)) {
  throw "routatic-proxy did not listen on 127.0.0.1:$Port"
}

claude --model $Model --print "hi"

Write-Host "Done. Open a new terminal to pick up persisted environment variables."
Write-Host "Proxy: http://127.0.0.1:$Port"
Write-Host "Simplest future launch:"
Write-Host "  claude --model $Model"
Write-Host "Fallback one-command launcher if the proxy is not running:"
Write-Host "  powershell -ExecutionPolicy Bypass -File `"$scriptDir\start-claude-windows.ps1`""
Write-Host "  powershell -ExecutionPolicy Bypass -File `"$scriptDir\start-claude-windows.ps1`" -FullPermission"
