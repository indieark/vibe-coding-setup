@echo off
setlocal

set "BOOTSTRAP_ROOT=https://raw.githubusercontent.com/indieark/vibe-coding-setup/main"
set "BOOTSTRAP_ASSETS_REPO=indieark/vibe-coding-setup"
set "BOOTSTRAP_ASSETS_TAG=bootstrap-assets"
set "PS_EXE=powershell.exe"

if exist "%~dp0desktop\bin\IndieArkSetup-0.2.0.exe" if exist "%~dp0bootstrap.ps1" (
  "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0bootstrap.ps1" -PauseOnExit %*
  exit /b
)

if exist "%~dp0desktop\bin\IndieArkSetup.exe" if exist "%~dp0bootstrap.ps1" (
  "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0bootstrap.ps1" -PauseOnExit %*
  exit /b
)

"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference='Stop'; [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $root='%BOOTSTRAP_ROOT%'; $assetsRepo='%BOOTSTRAP_ASSETS_REPO%'; $assetsTag='%BOOTSTRAP_ASSETS_TAG%'; $runRoot=Join-Path $env:TEMP 'vibe-coding-setup'; New-Item -ItemType Directory -Path $runRoot -Force | Out-Null; $entry=Join-Path $runRoot 'bootstrap.ps1'; $pending=$entry+'.'+[guid]::NewGuid().ToString('N')+'.download'; $urls=@($root + '/bootstrap.ps1'); if ($root -match '^https://raw\.githubusercontent\.com/') { $urls += @('https://gh-proxy.com/' + $root + '/bootstrap.ps1', 'https://ghfast.top/' + $root + '/bootstrap.ps1') }; try { $ok=$false; $lastErr=$null; foreach ($u in $urls) { try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 25 $u -OutFile $pending; $ok=$true; break } catch { $lastErr=$_ } }; if (-not $ok) { throw $lastErr }; Move-Item -LiteralPath $pending -Destination $entry -Force; & $entry -PauseOnExit -BootstrapSourceRoot $root -BootstrapAssetsRepo $assetsRepo -BootstrapAssetsTag $assetsTag %* } finally { if (Test-Path -LiteralPath $pending) { Remove-Item -LiteralPath $pending -Force } }"
