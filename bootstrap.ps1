[CmdletBinding()]
param(
    [switch]$DryRun,
    [string[]]$Only,
    [switch]$SkipCcSwitch,
    [switch]$SkipApps,
    [switch]$SkipSkills,
    [string[]]$SkillProfile,
    [string[]]$SkillName,
    [string[]]$McpName,
    [string[]]$CliName,
    [switch]$AllSkills,
    [switch]$AllSuites,
    [switch]$NoReplaceOrphan,
    [switch]$ReplaceForeign,
    [switch]$RenameForeign,
    [switch]$SkipSkillsManagerLaunch,
    [ValidateSet('prompt', 'default', 'custom', 'skip')]
    [string]$SkillsManagerScenarioMode = 'prompt',
    [string]$SkillsManagerScenarioName,
    [switch]$Tui,
    [switch]$Gui,
    [switch]$GuiCheck,
    [switch]$PauseOnExit,
    [switch]$KeepShellOpen,
    [string]$UserHomeOverride,
    [string]$CcSwitchProviderName,
    [string]$CcSwitchBaseUrl,
    [string]$CcSwitchModel,
    [string]$CcSwitchApiKey,
    [string]$BootstrapSourceRoot,
    [string]$BootstrapAssetsRepo = 'indieark/vibe-coding-setup',
    [string]$BootstrapAssetsTag = 'bootstrap-assets',
    [ValidateSet('auto', 'direct', 'mirror')]
    [string]$NetworkMode = 'auto',
    [string]$Proxy,
    [switch]$RefreshBootstrapDependencies,
    [switch]$BootstrapTuiResolved
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$script:BootstrapAdminHandoffStarted = $false
$script:BootstrapUserCancelled = $false
$script:BootstrapProgressLastLineLength = 0

function ConvertFrom-BootstrapUtf8Base64String {
    param(
        [Parameter(Mandatory)]
        [string]$Value
    )

    return [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Value))
}

function ConvertTo-DisplaySource {
    param(
        [string]$Source
    )

    switch -Regex ($Source) {
        '^filesystem$' { return (ConvertFrom-BootstrapUtf8Base64String -Value '5paH5Lu257O757uf') }
        '^precheck-skip$' { return (ConvertFrom-BootstrapUtf8Base64String -Value '6aKE5qOA5p+l6Lez6L+H') }
        '^winget$' { return 'winget' }
        '^cn-mirror$' { return (ConvertFrom-BootstrapUtf8Base64String -Value '5Zu95YaF6ZWc5YOP') }
        '^winget-fallback$' { return (ConvertFrom-BootstrapUtf8Base64String -Value 'd2luZ2V0IOWbnumAgA==') }
        '^release-fallback$' { return (ConvertFrom-BootstrapUtf8Base64String -Value 'UmVsZWFzZSDlm57pgIA=') }
        '^uri-fallback$' { return (ConvertFrom-BootstrapUtf8Base64String -Value 'VVJJIOWbnumAgA==') }
        '^release-asset$' { return (ConvertFrom-BootstrapUtf8Base64String -Value 'UmVsZWFzZSDotYTkuqc=') }
        '^github-latest-tag$' { return (ConvertFrom-BootstrapUtf8Base64String -Value 'R2l0SHViIGxhdGVzdCB0YWc=') }
        '^github-release$' { return (ConvertFrom-BootstrapUtf8Base64String -Value 'R2l0SHViIFJlbGVhc2U=') }
        '^direct-url$' { return (ConvertFrom-BootstrapUtf8Base64String -Value '55u06ZO+5LiL6L29') }
        '^local-zip$' { return (ConvertFrom-BootstrapUtf8Base64String -Value '5pys5ZywIHppcA==') }
        '^ccswitch-deeplink$' { return (ConvertFrom-BootstrapUtf8Base64String -Value 'Q0MgU3dpdGNoIOWvvOWFpQ==') }
        'postcheck$' { return (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF5ZCO5aSN5p+l') }
        default {
            if ([string]::IsNullOrWhiteSpace($Source)) {
                return (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq55+l5p2l5rqQ')
            }
            return $Source
        }
    }
}

function ConvertTo-BootstrapDisplayStatus {
    param(
        [string]$Status
    )

    if ($Status -eq 'failed') {
        return (ConvertFrom-BootstrapUtf8Base64String -Value '5aSx6LSl')
    }

    return (ConvertFrom-BootstrapUtf8Base64String -Value '5oiQ5Yqf')
}

function Write-BootstrapProgress {
    param(
        [Parameter(Mandatory)]
        [int]$CompletedSteps,
        [Parameter(Mandatory)]
        [int]$TotalSteps,
        [Parameter(Mandatory)]
        [string]$Status,
        [switch]$Completed
    )

    if ($TotalSteps -le 0) {
        return
    }

    $safeCompleted = if ($Completed) { $TotalSteps } else { [Math]::Min($TotalSteps, [Math]::Max(0, $CompletedSteps + 1)) }

    Write-Host ('[{0}/{1}] {2}' -f $safeCompleted, $TotalSteps, $Status) -ForegroundColor Cyan
}

function Write-BootstrapMessage {
    param(
        [Parameter(Mandatory)]
        [string]$Message
    )

    Write-Host ('[bootstrap] {0}' -f $Message)
}

function Write-BootstrapSection {
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [string]$Detail
    )

    $sectionRenderedVariable = Get-Variable -Name 'BootstrapSectionRendered' -Scope Script -ErrorAction SilentlyContinue
    if ($null -ne $sectionRenderedVariable -and [bool]$sectionRenderedVariable.Value) {
        Write-Host ''
        Write-Host ''
    }
    else {
        Write-Host ''
        $script:BootstrapSectionRendered = $true
    }
    Write-Host ('== {0} ==' -f $Title) -ForegroundColor Cyan
    Write-Host ('-' * 64) -ForegroundColor DarkGray
    if (-not [string]::IsNullOrWhiteSpace($Detail)) {
        Write-Host ('  {0}' -f $Detail) -ForegroundColor DarkGray
    }
}

function Test-BootstrapProgressRendering {
    try {
        return ([Environment]::UserInteractive -and -not [Console]::IsOutputRedirected)
    }
    catch {
        return $false
    }
}

function Write-BootstrapProgressLine {
    param(
        [Parameter(Mandatory)]
        [string]$Line,
        [switch]$Completed,
        [System.ConsoleColor]$ForegroundColor = [System.ConsoleColor]::Cyan
    )

    $canRenderInPlace = Test-BootstrapProgressRendering
    if (-not $canRenderInPlace) {
        if ($Completed) {
            Write-Host $Line -ForegroundColor $ForegroundColor
        }
        return
    }

    $clearLength = [Math]::Max(0, $script:BootstrapProgressLastLineLength - $Line.Length)
    $script:BootstrapProgressLastLineLength = $Line.Length
    $displayLine = if ($clearLength -gt 0) { $Line + (' ' * $clearLength) } else { $Line }

    if ($Completed) {
        Write-Host ("`r{0}" -f $displayLine) -ForegroundColor $ForegroundColor
        $script:BootstrapProgressLastLineLength = 0
    }
    else {
        Write-Host ("`r{0}" -f $displayLine) -ForegroundColor $ForegroundColor -NoNewline
    }
}

function Get-CurrentPowerShellExecutable {
    try {
        $currentProcess = Get-Process -Id $PID -ErrorAction Stop
        if (-not [string]::IsNullOrWhiteSpace($currentProcess.Path)) {
            return $currentProcess.Path
        }
    }
    catch {
    }

    return 'powershell.exe'
}

function Get-WindowsTerminalExecutable {
    $wtCommand = Get-Command 'wt.exe' -ErrorAction SilentlyContinue
    if ($wtCommand -and -not [string]::IsNullOrWhiteSpace($wtCommand.Source)) {
        return $wtCommand.Source
    }

    if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
        $windowsAppsPath = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\wt.exe'
        if (Test-Path -LiteralPath $windowsAppsPath) {
            return $windowsAppsPath
        }
    }

    return $null
}

function Set-BootstrapEnglishInputLayout {
    try {
        if (-not ('BootstrapKeyboardLayout' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class BootstrapKeyboardLayout
{
    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern IntPtr LoadKeyboardLayout(string pwszKLID, uint Flags);

    [DllImport("user32.dll")]
    public static extern IntPtr ActivateKeyboardLayout(IntPtr hkl, uint Flags);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool PostMessage(IntPtr hWnd, uint Msg, UIntPtr wParam, IntPtr lParam);
}
'@
        }

        $klfActivate = 0x00000001
        $klfSubstituteOk = 0x00000002
        $klfReorder = 0x00000008
        $klfSetForProcess = 0x00000100
        $wmInputLangChangeRequest = 0x0050
        $inputLangChangeSysCharset = [UIntPtr]::new(0x0001)

        $englishLayout = [BootstrapKeyboardLayout]::LoadKeyboardLayout('00000409', ($klfActivate -bor $klfSubstituteOk -bor $klfReorder -bor $klfSetForProcess))
        if ($englishLayout -ne [IntPtr]::Zero) {
            [void][BootstrapKeyboardLayout]::ActivateKeyboardLayout($englishLayout, ($klfReorder -bor $klfSetForProcess))

            $foregroundWindow = [BootstrapKeyboardLayout]::GetForegroundWindow()
            if ($foregroundWindow -ne [IntPtr]::Zero) {
                [void][BootstrapKeyboardLayout]::PostMessage($foregroundWindow, $wmInputLangChangeRequest, $inputLangChangeSysCharset, $englishLayout)
            }
        }
    }
    catch {
    }
}

function Start-BootstrapElevatedShell {
    param(
        [Parameter(Mandatory)]
        [string[]]$PowerShellArguments
    )

    $terminalExe = Get-WindowsTerminalExecutable
    if ($terminalExe) {
        $terminalArguments = New-Object System.Collections.Generic.List[string]
        $terminalArguments.Add('-d')
        $terminalArguments.Add(('"{0}"' -f (Get-Location).Path))
        $terminalArguments.Add('powershell.exe')
        foreach ($argument in $PowerShellArguments) {
            $terminalArguments.Add($argument)
        }

        try {
            Start-Process -FilePath $terminalExe -Verb RunAs -ArgumentList $terminalArguments.ToArray() | Out-Null
            return
        }
        catch {
            Write-BootstrapMessage ((ConvertFrom-BootstrapUtf8Base64String -Value 'V2luZG93cyBUZXJtaW5hbCDmj5DmnYPlkK/liqjlpLHotKXvvIzlm57pgIDliLDnu4/lhbggUG93ZXJTaGVsbO+8m3swfQ==') -f $_.Exception.Message)
        }
    }

    Start-Process -FilePath (Get-CurrentPowerShellExecutable) -Verb RunAs -ArgumentList $PowerShellArguments | Out-Null
}

function Get-OriginalUserHomeDirectory {
    if (-not [string]::IsNullOrWhiteSpace($UserHomeOverride)) {
        return $UserHomeOverride
    }

    if (-not [string]::IsNullOrWhiteSpace($env:USERPROFILE)) {
        return $env:USERPROFILE
    }

    if (-not [string]::IsNullOrWhiteSpace($env:HOME)) {
        return $env:HOME
    }

    return $HOME
}

function Invoke-BootstrapExit {
    param(
        [Parameter(Mandatory)]
        [int]$Code
    )

    if ($script:BootstrapUserCancelled) {
        exit $Code
    }

    if ($KeepShellOpen) {
        Write-Host ''
        if ($script:BootstrapAdminHandoffStarted) {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5omT5byA566h55CG5ZGY56qX5Y+j57un57ut5a6J6KOF44CC6L+Z5Liq56qX5Y+j5Y+v5Lul5YWz6Zet77yb6K+35Zyo566h55CG5ZGY56qX5Y+j5Lit5p+l55yL5ZCO57ut6L+b5bqm44CC')
        }
        elseif ($script:BootstrapUserCancelled) {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5Y+W5raI44CC56qX5Y+j5bCG5L+d5oyB5omT5byA77yM5Y+v5omL5Yqo5YWz6Zet44CC')
        }
        elseif ($Code -eq 0) {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF5bey5a6M5oiQ44CC566h55CG5ZGY56qX5Y+j5Lya5L+d5oyB5omT5byA77yM56Gu6K6k6L6T5Ye65ZCO5Y+v5omL5Yqo5YWz6Zet44CC')
        }
        else {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF57uT5p2f5L2G5a2Y5Zyo6ZSZ6K+v44CC566h55CG5ZGY56qX5Y+j5Lya5L+d5oyB5omT5byA77yM6K+35qOA5p+l6L6T5Ye65ZCO5omL5Yqo5YWz6Zet44CC')
        }

        $global:LASTEXITCODE = $Code
        return
    }

    if ($PauseOnExit) {
        Write-Host ''
        if ($script:BootstrapAdminHandoffStarted) {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5omT5byA566h55CG5ZGY56qX5Y+j57un57ut5a6J6KOF44CC5b2T5YmN56qX5Y+j5bCG5ZyoIDMg56eS5ZCO6Ieq5Yqo5YWz6ZetLi4u')
            Start-Sleep -Seconds 3
            exit $Code
        }
        elseif ($script:BootstrapUserCancelled) {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5Y+W5raI44CC5oyJ5Lu75oSP6ZSu5YWz6Zet56qX5Y+jLi4u')
        }
        else {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF5bey5a6M5oiQ44CC5oyJ5Lu75oSP6ZSu5YWz6Zet56qX5Y+jLi4u')
        }
        try {
            [void][System.Console]::ReadKey($true)
        }
        catch {
            try {
                & cmd.exe /d /c 'pause >nul'
            }
            catch {
                [void](Read-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJIEVudGVyIOWFs+mXreeql+WPow=='))
            }
        }
    }

    exit $Code
}

function Test-HttpSourceRoot {
    param(
        [Parameter(Mandatory)]
        [string]$SourceRoot
    )

    return $SourceRoot -match '^https?://'
}

function Ensure-BootstrapDirectory {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        New-Item -ItemType Directory -Path $Path -Force | Out-Null
    }
}

function Join-BootstrapSourcePath {
    param(
        [Parameter(Mandatory)]
        [string]$SourceRoot,
        [Parameter(Mandatory)]
        [string]$RelativePath
    )

    if (Test-HttpSourceRoot -SourceRoot $SourceRoot) {
        $trimmedRoot = $SourceRoot.TrimEnd('/')
        $normalizedRelative = $RelativePath.Replace('\', '/')
        return '{0}/{1}' -f $trimmedRoot, $normalizedRelative
    }

    return Join-Path $SourceRoot $RelativePath
}

function Get-BootstrapReleaseAssetUrl {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$AssetName
    )

    return 'https://github.com/{0}/releases/download/{1}/{2}' -f $Repo, $Tag, $AssetName
}

function Write-BootstrapDownloadProgress {
    param(
        [Parameter(Mandatory)]
        [string]$Label,
        [Parameter(Mandatory)]
        [int]$Percent,
        [Parameter(Mandatory)]
        [string]$Detail,
        [switch]$Completed,
        [string]$Prefix = '[bootstrap]'
    )

    $safePercent = [Math]::Min(100, [Math]::Max(0, $Percent))
    $width = 20
    $filled = [int][Math]::Round(($safePercent / 100) * $width)
    $empty = $width - $filled
    $filledChar = [char]0x2588
    $emptyChar = [char]0x2591
    $bar = (([string]$filledChar) * $filled) + (([string]$emptyChar) * $empty)
    $line = if ($Prefix -eq '[bootstrap]') {
        ('[bootstrap] {0} [{1}] {2,3}% {3}' -f $Label, $bar, $safePercent, $Detail)
    }
    else {
        ('{0} {1} {2} {3,3}%  {4}' -f $Prefix, $Label, $bar, $safePercent, $Detail)
    }
    Write-BootstrapProgressLine -Line $line -Completed:$Completed
}

function Get-BootstrapProxyUrl {
    param(
        [AllowEmptyString()]
        [string]$ExplicitProxy = ''
    )

    $normalize = {
        param([string]$Raw)
        if ([string]::IsNullOrWhiteSpace($Raw)) { return '' }
        $t = $Raw.Trim().Trim('"').Trim("'")
        if ($t -match '^(?i)(none|direct|off)$') { return 'none' }
        if ($t -notmatch '^[A-Za-z][A-Za-z0-9+\-.]*://') { $t = 'http://' + $t }
        $u = $null
        if ([uri]::TryCreate($t, [System.UriKind]::Absolute, [ref]$u) -and $u.Scheme -in @('http', 'https') -and $u.Port -gt 0) {
            return ('{0}://{1}:{2}' -f $u.Scheme.ToLowerInvariant(), $u.Host, $u.Port)
        }
        return ''
    }

    $testAlive = {
        param([string]$ProxyUrl)
        $u = $null
        if (-not [uri]::TryCreate($ProxyUrl, [System.UriKind]::Absolute, [ref]$u)) { return $false }
        $c = $null
        try {
            $c = New-Object System.Net.Sockets.TcpClient
            $ar = $c.BeginConnect($u.Host, $u.Port, $null, $null)
            if (-not $ar.AsyncWaitHandle.WaitOne(800, $false)) { return $false }
            $c.EndConnect($ar)
            return $true
        }
        catch { return $false }
        finally { if ($c) { try { $c.Close() } catch { } } }
    }

    $exp = & $normalize $ExplicitProxy
    if ($exp -eq 'none') { return 'none' }
    if (-not [string]::IsNullOrWhiteSpace($exp)) { return $exp }

    foreach ($envName in @('VIBE_CODING_PROXY', 'HTTPS_PROXY', 'https_proxy', 'HTTP_PROXY', 'http_proxy')) {
        $v = & $normalize ([Environment]::GetEnvironmentVariable($envName))
        if ($v -eq 'none') { return 'none' }
        if (-not [string]::IsNullOrWhiteSpace($v) -and (& $testAlive $v)) { return $v }
    }

    try {
        $regPath = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings'
        if (Test-Path -LiteralPath $regPath) {
            $inet = Get-ItemProperty -LiteralPath $regPath -ErrorAction SilentlyContinue
            if ($null -ne $inet -and $inet.PSObject.Properties['ProxyEnable'] -and [int]$inet.ProxyEnable -eq 1 -and $inet.PSObject.Properties['ProxyServer']) {
                $rawSys = [string]$inet.ProxyServer
                $chosen = ''
                if ($rawSys -match '=') {
                    foreach ($scheme in @('https', 'http')) {
                        if ($rawSys -match ('(?:^|;)\s*{0}=([^;]+)' -f $scheme)) {
                            $chosen = & $normalize $Matches[1]
                            if (-not [string]::IsNullOrWhiteSpace($chosen) -and $chosen -ne 'none') { break }
                        }
                    }
                }
                else {
                    $chosen = & $normalize $rawSys
                }
                if (-not [string]::IsNullOrWhiteSpace($chosen) -and $chosen -ne 'none' -and (& $testAlive $chosen)) {
                    return $chosen
                }
            }
        }
    }
    catch { }

    return ''
}

function Invoke-BootstrapDownloadFile {
    param(
        [Parameter(Mandatory)]
        [string]$Uri,
        [Parameter(Mandatory)]
        [string]$OutFile,
        [int]$ConnectTimeoutMs = 15000,
        [int]$ReadWriteTimeoutMs = 30000,
        [int]$MinSpeedBytesPerSec = 51200,
        [int]$LowSpeedSeconds = 30,
        [switch]$NoMirrorFallback
    )

    Ensure-BootstrapDirectory -Path (Split-Path -Parent $OutFile)
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    }
    catch {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    }

    $parsedUri = $null
    $isLoopback = ([uri]::TryCreate($Uri, [System.UriKind]::Absolute, [ref]$parsedUri) -and ($parsedUri.Host -in @('127.0.0.1', 'localhost', '::1')))
    $proxyVar = Get-Variable -Name 'Proxy' -ErrorAction SilentlyContinue
    $explicitProxy = if ($null -ne $proxyVar) { [string]$proxyVar.Value } else { '' }
    $netModeVar = Get-Variable -Name 'NetworkMode' -ErrorAction SilentlyContinue
    $effectiveNetMode = if ($null -ne $netModeVar -and -not [string]::IsNullOrWhiteSpace([string]$netModeVar.Value)) { ([string]$netModeVar.Value).ToLowerInvariant() } else { 'auto' }
    $resolvedProxy = if ($isLoopback) { '' } else { Get-BootstrapProxyUrl -ExplicitProxy $explicitProxy }

    $candidates = @($Uri)
    if (-not $isLoopback -and -not $NoMirrorFallback.IsPresent -and $Uri -match '^https://(github\.com|raw\.githubusercontent\.com)/') {
        $mirrorUrls = @(
            'https://gh-proxy.com/' + $Uri,
            'https://ghfast.top/' + $Uri,
            'https://hk.gh-proxy.com/' + $Uri
        )
        if ($effectiveNetMode -eq 'mirror') {
            $candidates = @($mirrorUrls + @($Uri))
        }
        else {
            $candidates = @(@($Uri) + $mirrorUrls)
        }
    }

    $detail = Split-Path -Leaf $OutFile
    $downloadLabel = ConvertFrom-BootstrapUtf8Base64String -Value '5LiL6L29'
    $lastError = $null

    for ($idx = 0; $idx -lt $candidates.Count; $idx++) {
        $candidateUri = [string]$candidates[$idx]
        $isMirror = ($candidateUri -ne $Uri)
        $response = $null
        $inputStream = $null
        $outputStream = $null
        $pendingPath = '{0}.{1}.download' -f $OutFile, [guid]::NewGuid().ToString('N')
        try {
            $request = [System.Net.HttpWebRequest]::Create($candidateUri)
            $request.AllowAutoRedirect = $true
            $request.UserAgent = 'VibeCodingSetup/1.0'
            $request.Timeout = $ConnectTimeoutMs
            $request.ReadWriteTimeout = $ReadWriteTimeoutMs
            if ($isLoopback -or $isMirror -or $resolvedProxy -eq 'none') {
                $request.Proxy = [System.Net.GlobalProxySelection]::GetEmptyWebProxy()
            }
            elseif (-not [string]::IsNullOrWhiteSpace($resolvedProxy)) {
                $request.Proxy = New-Object System.Net.WebProxy($resolvedProxy)
            }
            $response = $request.GetResponse()
            $totalBytes = [int64]$response.ContentLength
            $inputStream = $response.GetResponseStream()
            if ($inputStream.CanTimeout) {
                $inputStream.ReadTimeout = $ReadWriteTimeoutMs
            }
            $outputStream = [System.IO.File]::Open($pendingPath, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
            $buffer = New-Object byte[] 65536
            $downloadedBytes = [int64]0
            $lastProgressPercent = -1
            $lastProgressAt = [DateTime]::UtcNow
            $windowStartAt = [DateTime]::UtcNow
            $windowStartBytes = [int64]0
            $lowSpeedSince = $null

            do {
                $readBytes = $inputStream.Read($buffer, 0, $buffer.Length)
                $now = [DateTime]::UtcNow
                if ($readBytes -gt 0) {
                    $outputStream.Write($buffer, 0, $readBytes)
                    $downloadedBytes += $readBytes
                }

                $windowElapsed = ($now - $windowStartAt).TotalSeconds
                $speedLabel = ''
                if ($windowElapsed -ge 1.0) {
                    $speedBps = ($downloadedBytes - $windowStartBytes) / $windowElapsed
                    if ($speedBps -ge 1MB) { $speedLabel = '{0:N2} MB/s' -f ($speedBps / 1MB) }
                    elseif ($speedBps -ge 1KB) { $speedLabel = '{0:N1} KB/s' -f ($speedBps / 1KB) }
                    elseif ($speedBps -gt 0) { $speedLabel = '{0:N0} B/s' -f $speedBps }

                    $stillReading = ($readBytes -gt 0) -and ($totalBytes -lt 0 -or $downloadedBytes -lt $totalBytes)
                    if ($stillReading -and $MinSpeedBytesPerSec -gt 0 -and $LowSpeedSeconds -gt 0) {
                        if ($speedBps -lt $MinSpeedBytesPerSec) {
                            if ($null -eq $lowSpeedSince) {
                                $lowSpeedSince = $windowStartAt
                            }
                            elseif (($now - $lowSpeedSince).TotalSeconds -ge $LowSpeedSeconds) {
                                throw ('Download too slow ({0} < {1} B/s for {2}s): {3}' -f $speedLabel, $MinSpeedBytesPerSec, $LowSpeedSeconds, $candidateUri)
                            }
                        }
                        else {
                            $lowSpeedSince = $null
                        }
                    }

                    $windowStartAt = $now
                    $windowStartBytes = $downloadedBytes
                }

                if ($readBytes -gt 0 -and $totalBytes -gt 0) {
                    $progressPercent = [int](($downloadedBytes * 100) / $totalBytes)
                    if ($progressPercent -lt 100 -and ($progressPercent -ge ($lastProgressPercent + 5) -or (($now - $lastProgressAt).TotalSeconds -ge 1.0 -and -not [string]::IsNullOrWhiteSpace($speedLabel)))) {
                        $lineDetail = if (-not [string]::IsNullOrWhiteSpace($speedLabel)) { '{0} ({1})' -f $detail, $speedLabel } else { $detail }
                        Write-BootstrapDownloadProgress -Label $downloadLabel -Percent $progressPercent -Detail $lineDetail
                        $lastProgressPercent = $progressPercent
                        $lastProgressAt = $now
                    }
                }
            } while ($readBytes -gt 0)

            if ($totalBytes -ge 0 -and $downloadedBytes -ne $totalBytes) {
                throw ('Incomplete download: {0}; expected {1} bytes, received {2}.' -f $candidateUri, $totalBytes, $downloadedBytes)
            }
            $outputStream.Dispose()
            $outputStream = $null
            Move-Item -LiteralPath $pendingPath -Destination $OutFile -Force
            Write-BootstrapDownloadProgress -Label $downloadLabel -Percent 100 -Detail $detail -Completed
            return
        }
        catch {
            $lastError = $_
        }
        finally {
            if ($outputStream) { $outputStream.Dispose() }
            if ($inputStream) { $inputStream.Dispose() }
            if ($response) { $response.Dispose() }
            if (Test-Path -LiteralPath $pendingPath) { Remove-Item -LiteralPath $pendingPath -Force }
        }
    }

    if ($null -ne $lastError) {
        throw $lastError.Exception
    }
    throw ('Download failed: {0}' -f $Uri)
}

function Copy-BootstrapDependency {
    param(
        [Parameter(Mandatory)]
        [string]$SourceRoot,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [string]$RelativePath,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    $destinationPath = Join-Path $DestinationRoot $RelativePath
    $destinationDir = Split-Path -Parent $destinationPath
    Ensure-BootstrapDirectory -Path $destinationDir

    if ((-not $Refresh) -and (Test-Path -LiteralPath $destinationPath)) {
        return
    }

    $sourcePath = Join-BootstrapSourcePath -SourceRoot $SourceRoot -RelativePath $RelativePath
    Write-BootstrapMessage ((ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6I635Y+W6Ieq5Li+5L6d6LWW77yaezB9') -f $RelativePath)

    if (Test-HttpSourceRoot -SourceRoot $SourceRoot) {
        Invoke-BootstrapDownloadFile -Uri $sourcePath -OutFile $destinationPath
        return
    }

    if (-not (Test-Path -LiteralPath $sourcePath)) {
        throw ((ConvertFrom-BootstrapUtf8Base64String -Value '5om+5LiN5Yiw6Ieq5Li+5L6d6LWW5rqQ5paH5Lu277yaezB9') -f $sourcePath)
    }

    $resolvedSourcePath = (Resolve-Path -LiteralPath $sourcePath).Path
    $resolvedDestinationPath = if (Test-Path -LiteralPath $destinationPath) {
        (Resolve-Path -LiteralPath $destinationPath).Path
    }
    else {
        [IO.Path]::GetFullPath($destinationPath)
    }

    if ($resolvedSourcePath -eq $resolvedDestinationPath) {
        Write-BootstrapMessage ((ConvertFrom-BootstrapUtf8Base64String -Value '6Ieq5Li+5L6d6LWW5bey5bCx57uq77yaezB9') -f $RelativePath)
        return
    }

    Copy-Item -LiteralPath $sourcePath -Destination $destinationPath -Force
}

function Copy-BootstrapReleaseAsset {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [string]$RelativePath,
        [Parameter(Mandatory)]
        [string]$AssetName,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    $destinationPath = Join-Path $DestinationRoot $RelativePath
    $destinationDir = Split-Path -Parent $destinationPath
    Ensure-BootstrapDirectory -Path $destinationDir

    if ((-not $Refresh) -and (Test-Path -LiteralPath $destinationPath)) {
        Write-BootstrapMessage ((ConvertFrom-BootstrapUtf8Base64String -Value '5L2/55So5bey57yT5a2Y55qEIFJlbGVhc2Ug6LWE5Lqn77yaezB9') -f $RelativePath)
        return
    }

    $url = Get-BootstrapReleaseAssetUrl -Repo $Repo -Tag $Tag -AssetName $AssetName
    Write-BootstrapMessage ((ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6I635Y+WIFJlbGVhc2Ug6LWE5Lqn77yaezB9') -f $RelativePath)
    Invoke-BootstrapDownloadFile -Uri $url -OutFile $destinationPath
}

function Sync-BootstrapSkillBundleAsset {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    Copy-BootstrapReleaseAsset `
        -Repo $Repo `
        -Tag $Tag `
        -DestinationRoot $DestinationRoot `
        -RelativePath 'downloads/skills.zip' `
        -AssetName 'skills.zip' `
        -Refresh:$Refresh
}

function Sync-BootstrapDependencies {
    param(
        [Parameter(Mandatory)]
        [string]$SourceRoot,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [string[]]$Dependencies,
        [switch]$Refresh
    )

    $shouldRefresh = $Refresh.IsPresent
    $dependencyCount = @($Dependencies).Count
    $completedCount = 0
    foreach ($relativePath in $Dependencies) {
        Copy-BootstrapDependency `
            -SourceRoot $SourceRoot `
            -DestinationRoot $DestinationRoot `
            -RelativePath $relativePath `
            -Refresh:$shouldRefresh
        $completedCount++
        $progressPercent = if ($dependencyCount -gt 0) { [int](($completedCount * 100) / $dependencyCount) } else { 100 }
        $progressDetail = (ConvertFrom-BootstrapUtf8Base64String -Value 'ezB9L3sxfSDkuKrkvp3otZblt7LlrozmiJA=') -f $completedCount, $dependencyCount
        Write-BootstrapDownloadProgress -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5ZCM5q2l') -Percent $progressPercent -Detail $progressDetail -Completed:($completedCount -ge $dependencyCount)
    }
}

function Test-BootstrapCommonModuleTuiProgressSupport {
    param(
        [Parameter(Mandatory)]
        [string]$Path
    )

    if (-not (Test-Path -LiteralPath $Path)) {
        return $false
    }

    try {
        $content = Get-Content -Raw -Encoding UTF8 -LiteralPath $Path
    }
    catch {
        return $false
    }

    $hasTuiProgressSupport = ($content -match 'McpProgressDelayMilliseconds' -and $content -match '\[string\]\$Prefix')
    $hasDefaultPromptStatusSupport = (
        $content -match 'Get-SkillProfilePromptStatusText' -and
        $content -match 'Get-SkillBundleComponentStatus -ZipPath \$ZipPath' -and
        $content -match 'requestedProfileCount'
    )
    $hasMcpPresenceOnlyStatusSupport = ($content -match 'UpdateTargets\s*=\s*@\(\)')
    return ($hasTuiProgressSupport -and $hasDefaultPromptStatusSupport -and $hasMcpPresenceOnlyStatusSupport)
}

$script:TuiFrameInitialized = $false
$script:TuiFrameLastLineCount = 0

function Start-TuiFrame {
    if (-not [Console]::IsOutputRedirected) {
        try {
            [Console]::Clear()
            [Console]::SetCursorPosition(0, 0)
            return
        }
        catch {
        }
    }

    Clear-Host
}

function Complete-TuiFrame {
}

function Write-TuiHeader {
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [switch]$ShowIntro
    )

    Start-TuiFrame
    Write-Host ('+ {0}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'VmliZSBDb2RpbmcgU2V0dXA=')) -ForegroundColor Cyan
    Write-Host ('  {0}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '546w5Luj5YyW5o6n5Yi25Y+w5a6J6KOF5ZCR5a+8')) -ForegroundColor DarkGray
    if ($ShowIntro) {
        Write-Host ('  {0}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5qC45b+D5Yqf6IO977ya5LiA6ZSu5a6J6KOF57u05oqkIFZpYmUgQ29kaW5nIOeOr+Wigw==')) -ForegroundColor DarkGray
        Write-Host ('  {0}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5YW35L2T6IO95Yqb77ya5qOA5p+l5a6J6KOF5LiO5pu05paw5bqU55So44CB5a+85YWlIENDIFN3aXRjaOOAgemFjee9riBTa2lsbCDlpZfku7bjgIFNQ1Ag5LiOIENMSeOAgg==')) -ForegroundColor DarkGray
        Write-Host ('  {0}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5LuT5bqT5Zyw5Z2A77yaaHR0cHM6Ly9naXRodWIuY29tL2luZGllYXJrL3ZpYmUtY29kaW5nLXNldHVw')) -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host $Title -ForegroundColor Yellow
    Write-Host ('-' * 64) -ForegroundColor DarkGray
}

function Write-TuiSection {
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [string]$Detail
    )

    Write-Host ''
    Write-Host ('[{0}]' -f $Title) -ForegroundColor Cyan
    Write-Host ('-' * 64) -ForegroundColor DarkGray
    if (-not [string]::IsNullOrWhiteSpace($Detail)) {
        Write-Host $Detail -ForegroundColor DarkGray
        Write-Host ''
    }
}

function Write-TuiLoading {
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [Parameter(Mandatory)]
        [string]$Message,
        [string]$Detail
    )

    Write-TuiHeader -Title $Title
    Write-Host $Message -ForegroundColor Cyan
    if (-not [string]::IsNullOrWhiteSpace($Detail)) {
        Write-Host $Detail -ForegroundColor DarkGray
    }
}

function Show-TuiError {
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [Parameter(Mandatory)]
        [string]$Message,
        [string]$Detail
    )

    Write-TuiHeader -Title $Title
    Write-Host $Message -ForegroundColor Yellow
    if (-not [string]::IsNullOrWhiteSpace($Detail)) {
        Write-Host $Detail -ForegroundColor DarkGray
    }
    Write-Host ''
    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJ5Lu75oSP6ZSu6L+U5Zue5bel5L2c5Y+wLi4u') -ForegroundColor DarkGray
    [void][Console]::ReadKey($true)
}

function New-TuiOption {
    param(
        [Parameter(Mandatory)]
        [string]$Key,
        [Parameter(Mandatory)]
        [string]$Label,
        [Parameter(Mandatory)]
        [string]$SwitchName,
        [bool]$Enabled = $false
    )

    return [pscustomobject]@{
        Key        = $Key
        Label      = $Label
        SwitchName = $SwitchName
        Enabled    = $Enabled
    }
}

function New-TuiOptionForSwitch {
    param(
        [Parameter(Mandatory)]
        [string]$SwitchName
    )

    switch ($SwitchName) {
        'DryRun' { return (New-TuiOption -Key 'dryrun' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5ryU57uD5qih5byP77yI5LiN55yf5q2j5a6J6KOF77yJ') -SwitchName 'DryRun' -Enabled $true) }
        'SkipCcSwitch' { return (New-TuiOption -Key 'skipcc' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIENDIFN3aXRjaCBQcm92aWRlciDlr7zlhaU=') -SwitchName 'SkipCcSwitch' -Enabled $true) }
        'NoReplaceOrphan' { return (New-TuiOption -Key 'noorphan' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5penIFNraWxsIOebruW9leS4jeabv+aNou+8jOWPqui3s+i/hw==') -SwitchName 'NoReplaceOrphan' -Enabled $true) }
        'ReplaceForeign' { return (New-TuiOption -Key 'replaceforeign' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '56ys5LiJ5pa55ZCM5ZCNIFNraWxsIOWFgeiuuOWkh+S7veabv+aNog==') -SwitchName 'ReplaceForeign' -Enabled $true) }
        'RenameForeign' { return (New-TuiOption -Key 'renameforeign' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '56ys5LiJ5pa55ZCM5ZCNIFNraWxsIOaUueWQjeS4uiAtaW5kaWVhcmsg5a+85YWl') -SwitchName 'RenameForeign' -Enabled $true) }
        'SkipSkillsManagerLaunch' { return (New-TuiOption -Key 'skipmanager' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5a+85YWlIFNraWxsIOWQjuS4jeiHquWKqOWQr+WKqCBTa2lsbHMgTWFuYWdlcg==') -SwitchName 'SkipSkillsManagerLaunch' -Enabled $true) }
        'RefreshBootstrapDependencies' { return (New-TuiOption -Key 'refresh' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5Yi35paw6Ieq5Li+5L6d6LWW5ZKM6LWE5Lqn') -SwitchName 'RefreshBootstrapDependencies' -Enabled $true) }
        default { return (New-TuiOption -Key $SwitchName.ToLowerInvariant() -Label $SwitchName -SwitchName $SwitchName -Enabled $true) }
    }
}

function New-TuiModeOption {
    param(
        [Parameter(Mandatory)]
        [string]$Mode,
        [Parameter(Mandatory)]
        [string]$Label,
        [Parameter(Mandatory)]
        [string]$Detail
    )

    return [pscustomobject]@{
        Mode   = $Mode
        Label  = $Label
        Detail = $Detail
    }
}

function Show-TuiModeSelection {
    $modes = @(
        New-TuiModeOption `
            -Mode 'original' `
            -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6buY6K6k5a6J6KOF') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF5bi455So5bqU55So5bm26YWN572uIENDIFN3aXRjaO+8m1NraWxs44CBTUNQ44CBQ0xJIOWcqOiHquWumuS5ieaooeW8j+aMiemcgOmAieaLqeOAgg==')
        New-TuiModeOption `
            -Mode 'workbench' `
            -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Ieq5a6a5LmJ5qih5byP') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '6L+b5YWl6Ieq5a6a5LmJ5bel5L2c5Y+w77ya5qOA5p+l54q25oCB44CB5a6J6KOF5oiW5pu05paw6L2v5Lu244CB6YCJ5oupIFNraWxsIC8gTUNQIC8gQ0xJ44CC')
        New-TuiModeOption `
            -Mode 'dryrun' `
            -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J5YWo5ryU57uD') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '6aKE6KeI6buY6K6k5bqU55So5a6J6KOF77yb5LiN5a+85YWlIENDIFN3aXRjaOOAgeS4jeS4i+i9vSBTa2lsbCDljIXjgIHkuI3lkK/liqjlpJbpg6jnlYzpnaLjgII=')
    )

    $index = 0
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6YCJ5oup6L+Q6KGM5qih5byP') -ShowIntro
        for ($i = 0; $i -lt $modes.Count; $i++) {
            $mode = $modes[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $color = if ($i -eq $index) { 'Cyan' } else { 'Gray' }
            Write-Host ('{0} {1}' -f $cursor, $mode.Label) -ForegroundColor $color
            Write-Host ('  {0}' -f $mode.Detail) -ForegroundColor DarkGray
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIEVudGVyIOmAieaLqSAgUSDpgIDlh7o=') -ForegroundColor DarkGray

        Complete-TuiFrame

        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($modes.Count - 1)) { $index++ } }
            'Enter' { return $modes[$index].Mode }
            'Q' { return $null }
        }
    }
}

function New-TuiWorkbenchAction {
    param(
        [Parameter(Mandatory)]
        [string]$Action,
        [Parameter(Mandatory)]
        [string]$Label,
        [Parameter(Mandatory)]
        [string]$Detail
    )

    return [pscustomobject]@{
        Action = $Action
        Label  = $Label
        Detail = $Detail
    }
}

function Get-TuiAppDecisionText {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$Decision
    )

    return Get-BootstrapAppDecisionModeText -Decision $Decision
}

function Get-BootstrapAppDecisionModeText {
    param(
        [AllowNull()]
        [pscustomobject]$Decision,
        [switch]$Failed
    )

    if ($Failed) {
        return ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5aSx6LSl'
    }

    if ($null -eq $Decision) {
        return ConvertFrom-BootstrapUtf8Base64String -Value '6ZyA6KaB56Gu6K6k'
    }

    if ($Decision.Action -eq 'skip') {
        return ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+H'
    }

    if ($Decision.Reason -eq 'outdated') {
        return ConvertFrom-BootstrapUtf8Base64String -Value '5pu05paw'
    }

    if ($Decision.Action -eq 'install') {
        return ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF'
    }

    return ConvertFrom-BootstrapUtf8Base64String -Value '6ZyA6KaB56Gu6K6k'
}

function Write-BootstrapAppPlan {
    param(
        [Parameter(Mandatory)]
        [object[]]$Apps,
        [Parameter(Mandatory)]
        [hashtable]$PrecheckByKey
    )

    $installCount = 0
    $updateCount = 0
    $skipCount = 0
    $failedCount = 0
    $appsToDisplay = New-Object System.Collections.Generic.List[object]

    foreach ($app in ($Apps | Sort-Object order)) {
        $precheck = $PrecheckByKey[[string]$app.key]
        $failed = ($null -ne $precheck -and $precheck.Status -eq 'failed')
        $decision = if ($null -ne $precheck) { $precheck.Decision } else { $null }
        $mode = Get-BootstrapAppDecisionModeText -Decision $decision -Failed:$failed

        if ($failed) {
            $failedCount++
        }
        elseif ($null -ne $decision -and $decision.Action -eq 'skip') {
            $skipCount++
        }
        elseif ($null -ne $decision -and $decision.Reason -eq 'outdated') {
            $updateCount++
            [void]$appsToDisplay.Add([pscustomobject]@{
                    App  = $app
                    Mode = $mode
                })
        }
        else {
            $installCount++
            [void]$appsToDisplay.Add([pscustomobject]@{
                    App  = $app
                    Mode = $mode
                })
        }
    }

    if ($appsToDisplay.Count -gt 0) {
        Write-Log -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5YeG5aSH5a6J6KOF5oiW5pu05paw55qE5bqU55So5riF5Y2V77ya')
        foreach ($item in $appsToDisplay) {
            Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value 'ICAtIHswfSAoezF9Ke+8mnsyfQ==') -f $item.App.name, $item.App.key, $item.Mode)
        }
    }

    Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value '5bqU55So5omn6KGM6K6h5YiS77ya5a6J6KOFIHswfe+8jOabtOaWsCB7MX3vvIzot7Pov4cgezJ977yM5qOA5p+l5aSx6LSlIHszfQ==') -f $installCount, $updateCount, $skipCount, $failedCount)
}

function New-BootstrapAppPrecheckResult {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$App,
        [Parameter(Mandatory)]
        [pscustomobject]$Precheck
    )

    if ($Precheck.Status -eq 'failed') {
        return [pscustomobject]@{
            Name   = $App.name
            Key    = $App.key
            Status = 'failed'
            Source = $App.strategy
            Detail = ((ConvertFrom-BootstrapUtf8Base64String -Value '6aKE5qOA5p+l5byC5bi477yaezB9') -f $Precheck.Error)
        }
    }

    $decision = $Precheck.Decision
    if ($null -eq $decision -or $decision.Action -ne 'skip') {
        return $null
    }

    $skipDetail = if ($decision.Reason -eq 'present') {
        if ([string]::IsNullOrWhiteSpace([string]$decision.InstalledVersion)) {
            ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5rWL5Yiw5bey5a6J6KOF77yb5bey5ZCv55SoIGluc3RhbGxJZk1pc3NpbmdPbmx5'
        }
        else {
            (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5rWL5Yiw5bey5a6J6KOF77yIezB977yJ77yb5bey5ZCv55SoIGluc3RhbGxJZk1pc3NpbmdPbmx5') -f $decision.InstalledVersion
        }
    }
    else {
        '{0} >= {1}' -f $decision.InstalledVersion, $decision.DesiredVersion
    }

    return [pscustomobject]@{
        Name   = $App.name
        Key    = $App.key
        Status = 'ok'
        Source = 'precheck-skip'
        Detail = $skipDetail
    }
}

function Get-TuiAppStatusRows {
    param(
        [Parameter(Mandatory)]
        [object[]]$Apps
    )

    $rows = New-Object System.Collections.Generic.List[object]
    $decisionsByKey = @{}
    foreach ($precheck in @(Get-AppInstallDecisionBatch -Definitions $Apps)) {
        $decisionsByKey[[string]$precheck.Key] = $precheck
    }

    foreach ($app in ($Apps | Sort-Object order)) {
        try {
            $precheck = $decisionsByKey[[string]$app.key]
            if ($null -eq $precheck -or $precheck.Status -ne 'ok') {
                $errorDetail = if ($precheck -and -not [string]::IsNullOrWhiteSpace([string]$precheck.Error)) { [string]$precheck.Error } else { ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5aSx6LSl' }
                throw $errorDetail
            }

            $decision = $precheck.Decision
            $rows.Add([pscustomobject]@{
                    Key              = $app.key
                    Name             = $app.name
                    Decision         = $decision
                    Action           = $decision.Action
                    InstalledVersion = if ([string]::IsNullOrWhiteSpace([string]$decision.InstalledVersion)) { '-' } else { [string]$decision.InstalledVersion }
                    DesiredVersion   = if ([string]::IsNullOrWhiteSpace([string]$decision.DesiredVersion)) { '-' } else { [string]$decision.DesiredVersion }
                    ActionText       = Get-TuiAppDecisionText -Decision $decision
                    Error            = $null
                })
        }
        catch {
            $rows.Add([pscustomobject]@{
                    Key              = $app.key
                    Name             = $app.name
                    Decision         = $null
                    Action           = 'unknown'
                    InstalledVersion = '-'
                    DesiredVersion   = '-'
                    ActionText       = ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5aSx6LSl'
                    Error            = $_.Exception.Message
                })
        }
    }

    return $rows.ToArray()
}

function Show-TuiAppStatus {
    param(
        [Parameter(Mandatory)]
        [object[]]$Apps
    )

    $rows = @(Get-TuiAppStatusRows -Apps $Apps)
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6L2v5Lu254q25oCB')
        Write-Host ('{0,-24} {1,-20} {2,-14} {3}' -f `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5bqU55So'), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5b2T5YmN54mI5pys'), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '55uu5qCH54mI5pys'), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5bu66K6u5Yqo5L2c')) -ForegroundColor DarkGray
        foreach ($row in $rows) {
            $color = if ($row.Action -eq 'skip') { 'DarkGray' } elseif ($row.Action -eq 'unknown') { 'Yellow' } else { 'Cyan' }
            Write-Host ('{0,-24} {1,-20} {2,-14} {3}' -f $row.Name, $row.InstalledVersion, $row.DesiredVersion, $row.ActionText) -ForegroundColor $color
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value 'RW50ZXIg5oiWIEIg6L+U5ZueICBRIOmAgOWHug==') -ForegroundColor DarkGray
        Complete-TuiFrame
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'Enter' { return 'back' }
            'B' { return 'back' }
            'Q' { return 'quit' }
        }
    }
}

function Show-TuiSoftwareActionSelection {
    param(
        [Parameter(Mandatory)]
        [object[]]$Apps
    )

    Write-TuiLoading `
        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6L2v5Lu254q25oCB5LiO5a6J6KOFIC8g5pu05paw') `
        -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo5qOA5p+l6L2v5Lu254q25oCB77yM6K+356iN5YCZLi4u')
    $rows = @(Get-TuiAppStatusRows -Apps $Apps)
    $suggestedRows = @($rows | Where-Object { $_.Action -eq 'install' })
    $suggestedKeys = @($suggestedRows | ForEach-Object { $_.Key })
    $selected = @{}
    foreach ($row in $rows) {
        $selected[$row.Key] = ($suggestedKeys -contains $row.Key)
    }

    $index = 0
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6L2v5Lu254q25oCB5LiO5a6J6KOFIC8g5pu05paw')
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '6buY6K6k5bey6YCJ5Lit6ZyA6KaB5a6J6KOF5oiW5pu05paw55qE6aG555uu77yM5Y+v55So56m65qC85Y676Zmk5LiN5oOz5aSE55CG55qE6aG555uu44CC') -ForegroundColor DarkGray
        Write-Host ''
        Write-Host ('{0,-4} {1,-24} {2,-20} {3,-14} {4}' -f `
                '', `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5bqU55So'), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5b2T5YmN54mI5pys'), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '55uu5qCH54mI5pys'), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5bu66K6u5Yqo5L2c')) -ForegroundColor DarkGray
        for ($i = 0; $i -lt $rows.Count; $i++) {
            $row = $rows[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $canSelect = ($row.Action -eq 'install')
            $mark = if ($canSelect -and $selected[$row.Key]) { 'x' } elseif ($canSelect) { ' ' } else { '-' }
            $color = if ($i -eq $index) { 'Cyan' } elseif (-not $canSelect) { 'DarkGray' } else { 'Gray' }
            Write-Host ('{0} [{1}] {2,-24} {3,-20} {4,-14} {5}' -f $cursor, $mark, $row.Name, $row.InstalledVersion, $row.DesiredVersion, $row.ActionText) -ForegroundColor $color
        }

        Write-Host ''
        $count = @($suggestedKeys | Where-Object { $selected[$_] }).Count
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YCJ5oupIHswfS97MX0g5Liq5bu66K6u6aG5') -f $count, $suggestedKeys.Count) -ForegroundColor DarkGray
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIOepuuagvCDljrvpmaQgIEEg5YWo6YCJICBOIOa4heepuiAgRW50ZXIg5LiL5LiA5q2lICBCIOi/lOWbniAgUSDpgIDlh7o=') -ForegroundColor DarkGray
        Complete-TuiFrame
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($rows.Count - 1)) { $index++ } }
            'Spacebar' {
                if ($rows[$index].Action -eq 'install') {
                    $selected[$rows[$index].Key] = -not $selected[$rows[$index].Key]
                }
            }
            'A' {
                foreach ($keyName in $suggestedKeys) {
                    $selected[$keyName] = $true
                }
            }
            'N' {
                foreach ($keyName in $suggestedKeys) {
                    $selected[$keyName] = $false
                }
            }
            'B' { return $null }
            'Q' { return 'quit' }
            'Enter' {
                $selectedKeys = @($suggestedKeys | Where-Object { $selected[$_] })
                if ($selectedKeys.Count -eq 0) {
                    Write-Host ''
                    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5pys5qyh5pON5L2c5LiN5Lya5a6J6KOF5oiW5pu05paw6L2v5Lu244CC') -ForegroundColor Yellow
                    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJ5Lu75oSP6ZSu6L+U5ZueLi4u') -ForegroundColor DarkGray
                    [void][Console]::ReadKey($true)
                    return $null
                }

                return [pscustomobject]@{
                    AppKeys = $selectedKeys
                    Label   = (ConvertFrom-BootstrapUtf8Base64String -Value '5bu66K6u5aSE55CGIHswfSDkuKrlupTnlKg=') -f $selectedKeys.Count
                }
            }
        }
    }
}

function Show-TuiAppSelection {
    param(
        [Parameter(Mandatory)]
        [object[]]$Apps
    )

    $selected = @{}
    foreach ($app in $Apps) {
        $selected[$app.key] = $true
    }

    $index = 0
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6YCJ5oup6KaB5a6J6KOF5oiW5qOA5p+l55qE5bqU55So')
        for ($i = 0; $i -lt $Apps.Count; $i++) {
            $app = $Apps[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $mark = if ($selected[$app.key]) { 'x' } else { ' ' }
            $color = if ($i -eq $index) { 'Cyan' } else { 'Gray' }
            Write-Host ('{0} [{1}] {2,-24} {3}' -f $cursor, $mark, $app.name, $app.key) -ForegroundColor $color
        }

        Write-Host ''
        $count = @($selected.Keys | Where-Object { $selected[$_] }).Count
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YCJ5oupIHswfS97MX0g5Liq5bqU55So') -f $count, $Apps.Count) -ForegroundColor DarkGray
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIOepuuagvCDpgInmi6kgIEEg5YWo6YCJICBOIOa4heepuiAgRW50ZXIg5LiL5LiA5q2lICBRIOmAgOWHug==') -ForegroundColor DarkGray

        Complete-TuiFrame

        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($Apps.Count - 1)) { $index++ } }
            'Spacebar' { $selected[$Apps[$index].key] = -not $selected[$Apps[$index].key] }
            'A' { foreach ($app in $Apps) { $selected[$app.key] = $true } }
            'N' { foreach ($app in $Apps) { $selected[$app.key] = $false } }
            'Enter' {
                $keys = @($Apps | Where-Object { $selected[$_.key] } | ForEach-Object { $_.key })
                if ($keys.Count -gt 0) {
                    return $keys
                }
            }
            'Q' { return $null }
        }
    }
}

function Show-TuiOptionSelection {
    $options = @(
        New-TuiOption -Key 'dryrun' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5ryU57uD5qih5byP77yI5LiN55yf5q2j5a6J6KOF77yJ') -SwitchName 'DryRun' -Enabled $true
        New-TuiOption -Key 'skipcc' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIENDIFN3aXRjaCBQcm92aWRlciDlr7zlhaU=') -SwitchName 'SkipCcSwitch' -Enabled $true
        New-TuiOption -Key 'skipskills' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxsIOWvvOWFpQ==') -SwitchName 'SkipSkills'
        New-TuiOption -Key 'noorphan' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5penIFNraWxsIOebruW9leS4jeabv+aNou+8jOWPqui3s+i/hw==') -SwitchName 'NoReplaceOrphan' -Enabled $true
        New-TuiOption -Key 'replaceforeign' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '56ys5LiJ5pa55ZCM5ZCNIFNraWxsIOWFgeiuuOWkh+S7veabv+aNog==') -SwitchName 'ReplaceForeign'
        New-TuiOption -Key 'renameforeign' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '56ys5LiJ5pa55ZCM5ZCNIFNraWxsIOaUueWQjeS4uiAtaW5kaWVhcmsg5a+85YWl') -SwitchName 'RenameForeign'
        New-TuiOption -Key 'skipmanager' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5a+85YWlIFNraWxsIOWQjuS4jeiHquWKqOWQr+WKqCBTa2lsbHMgTWFuYWdlcg==') -SwitchName 'SkipSkillsManagerLaunch' -Enabled $true
    )

    $index = 0
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF5aSN6YCJ6aG5')
        for ($i = 0; $i -lt $options.Count; $i++) {
            $option = $options[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $mark = if ($option.Enabled) { 'x' } else { ' ' }
            $color = if ($i -eq $index) { 'Cyan' } else { 'Gray' }
            Write-Host ('{0} [{1}] {2}' -f $cursor, $mark, $option.Label) -ForegroundColor $color
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIOepuuagvCDlpI3pgIkv5Y+W5raIICBFbnRlciDkuIvkuIDmraUgIEIg6L+U5ZueICBRIOmAgOWHug==') -ForegroundColor DarkGray

        Complete-TuiFrame

        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($options.Count - 1)) { $index++ } }
            'Spacebar' {
                $options[$index].Enabled = -not $options[$index].Enabled
                if ($options[$index].Key -eq 'replaceforeign' -and $options[$index].Enabled) {
                    ($options | Where-Object { $_.Key -eq 'renameforeign' }).Enabled = $false
                }
                if ($options[$index].Key -eq 'renameforeign' -and $options[$index].Enabled) {
                    ($options | Where-Object { $_.Key -eq 'replaceforeign' }).Enabled = $false
                }
            }
            'Enter' { return $options }
            'B' { return $null }
            'Q' { return 'quit' }
        }
    }
}

function Show-TuiSkillProfileSelection {
    param(
        [object[]]$Profiles = @(),
        [int]$BundleSkillCount = 0,
        [int]$RegistrySkillCount = 0,
        [int]$InstalledSkillCount = 0,
        [int]$NewSkillCount = 0,
        [int]$McpCount = 0,
        [int]$ConfiguredMcpCount = 0,
        [int]$PrereqCount = 0,
        [int]$InstalledPrereqCount = 0,
        [object[]]$SkillStatus = @(),
        [object[]]$McpStatus = @(),
        [object[]]$PrereqStatus = @()
    )

    function Format-TuiListPreview {
        param(
            [string[]]$Values = @(),
            [int]$MaxItems = 6
        )

        $items = @($Values | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
        if ($items.Count -eq 0) {
            return (ConvertFrom-BootstrapUtf8Base64String -Value '5peg')
        }

        $visible = @($items | Select-Object -First $MaxItems)
        $text = $visible -join ', '
        if ($items.Count -gt $MaxItems) {
            $text = '{0} ... {1}' -f $text, ((ConvertFrom-BootstrapUtf8Base64String -Value '562JIHswfSDkuKo=') -f $items.Count)
        }
        return $text
    }

    function Format-TuiSkillProfileSelectionPreview {
        param(
            [object[]]$Options = @(),
            [int]$MaxItems = 4
        )

        $selected = @(
            $Options |
            Where-Object { $_.Enabled } |
            Select-Object -First $MaxItems |
            ForEach-Object {
                if ($_.IsAllSkills) {
                    ConvertFrom-BootstrapUtf8Base64String -Value '5YWo6YOoIFNraWxs'
                }
                elseif ($_.IsAllSuites) {
                    ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu2'
                }
                else {
                    [string]$_.ProfileName
                }
            }
        )
        if ($selected.Count -eq 0) {
            return ConvertFrom-BootstrapUtf8Base64String -Value '5peg'
        }

        $text = $selected -join ', '
        $selectedCount = @($Options | Where-Object { $_.Enabled }).Count
        if ($selectedCount -gt $MaxItems) {
            $text = '{0} ... {1}' -f $text, ((ConvertFrom-BootstrapUtf8Base64String -Value '562JIHswfSDkuKo=') -f $selectedCount)
        }
        return $text
    }

    function Get-TuiDisplayWidth {
        param([AllowNull()][string]$Text)

        if ([string]::IsNullOrEmpty($Text)) {
            return 0
        }

        $width = 0
        foreach ($char in $Text.ToCharArray()) {
            $code = [int][char]$char
            if ($code -eq 9) {
                $width += 4
            }
            elseif (($code -ge 0x1100 -and $code -le 0x115F) -or
                ($code -eq 0x2329) -or ($code -eq 0x232A) -or
                ($code -ge 0x2E80 -and $code -le 0xA4CF) -or
                ($code -ge 0xAC00 -and $code -le 0xD7A3) -or
                ($code -ge 0xF900 -and $code -le 0xFAFF) -or
                ($code -ge 0xFE10 -and $code -le 0xFE19) -or
                ($code -ge 0xFE30 -and $code -le 0xFE6F) -or
                ($code -ge 0xFF00 -and $code -le 0xFF60) -or
                ($code -ge 0xFFE0 -and $code -le 0xFFE6)) {
                $width += 2
            }
            else {
                $width++
            }
        }

        return $width
    }

    function Format-TuiColumnText {
        param(
            [AllowNull()][string]$Text,
            [int]$Width = 34
        )

        $value = if ($null -eq $Text) { '' } else { [string]$Text }
        $padding = [Math]::Max(0, $Width - (Get-TuiDisplayWidth -Text $value))
        return ($value + (' ' * $padding))
    }

    function Get-TuiComponentStateNames {
        param(
            [string[]]$Names = @(),
            [hashtable]$StatusByName = @{},
            [Parameter(Mandatory)]
            [string]$ReadyProperty,
            [ValidateSet('Missing', 'Update')]
            [string]$State = 'Missing'
        )

        $result = New-Object System.Collections.Generic.List[string]
        foreach ($name in @($Names | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)) {
            $key = $name.ToLowerInvariant()
            $status = if ($StatusByName.ContainsKey($key)) { $StatusByName[$key] } else { $null }
            $isReady = Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName $ReadyProperty
            if ($State -eq 'Missing') {
                if (-not $isReady) {
                    $result.Add($name)
                }
            }
            elseif ($isReady -and (Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName 'UpdateAvailable')) {
                $result.Add($name)
            }
        }

        return $result.ToArray()
    }

    function Test-TuiSkillProfileObjectFlag {
        param(
            [AllowNull()]
            [object]$Entry,
            [Parameter(Mandatory)]
            [string]$PropertyName
        )

        if ($null -eq $Entry -or -not $Entry.PSObject.Properties[$PropertyName]) {
            return $false
        }

        return [bool]$Entry.$PropertyName
    }

    function Format-TuiComponentStatePreview {
        param(
            [string[]]$Skills = @(),
            [string[]]$Mcp = @(),
            [string[]]$Prereqs = @()
        )

        $parts = New-Object System.Collections.Generic.List[string]
        if (@($Skills).Count -gt 0) {
            $parts.Add(('Skill: {0}' -f (Format-TuiListPreview -Values $Skills -MaxItems 4)))
        }
        if (@($Mcp).Count -gt 0) {
            $parts.Add(('MCP: {0}' -f (Format-TuiListPreview -Values $Mcp -MaxItems 4)))
        }
        if (@($Prereqs).Count -gt 0) {
            $parts.Add(('CLI: {0}' -f (Format-TuiListPreview -Values $Prereqs -MaxItems 4)))
        }

        if ($parts.Count -eq 0) {
            return (ConvertFrom-BootstrapUtf8Base64String -Value '5peg')
        }

        return ($parts.ToArray() -join '; ')
    }

    function Write-TuiSkillProfileDetail {
        param(
            [Parameter(Mandatory)]
            [object]$Option
        )

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5b2T5YmN6aG56K+m5oOF') -ForegroundColor DarkCyan

        $summary = if ([int]$Option.SuiteCount -gt 0) {
            (ConvertFrom-BootstrapUtf8Base64String -Value '5aWX5Lu2IHswfSDkuKrvvJtTa2lsbCB7MX3vvJtNQ1AgezJ977ybQ0xJIHszfQ==') -f $Option.SuiteCount, $Option.SkillCount, $Option.McpCount, $Option.CliCount
        }
        else {
            (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGwgezB977ybTUNQIHsxfe+8m0NMSSB7Mn0=') -f $Option.SkillCount, $Option.McpCount, $Option.CliCount
        }
        Write-Host ('  {0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5pWw6YeP'), $summary) -ForegroundColor Gray
        if (-not [string]::IsNullOrWhiteSpace([string]$Option.Status)) {
            Write-Host ('  {0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '54q25oCB'), $Option.Status) -ForegroundColor Gray
        }
        $missingText = Format-TuiComponentStatePreview -Skills @($Option.MissingSkills) -Mcp @($Option.MissingMcp) -Prereqs @($Option.MissingPrereqs)
        if ($missingText -ne (ConvertFrom-BootstrapUtf8Base64String -Value '5peg')) {
            Write-Host ('  {0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5a6J6KOF'), $missingText) -ForegroundColor Yellow
        }
        $updateText = Format-TuiComponentStatePreview -Skills @($Option.UpdateSkills) -Mcp @($Option.UpdateMcp) -Prereqs @($Option.UpdatePrereqs)
        if ($updateText -ne (ConvertFrom-BootstrapUtf8Base64String -Value '5peg')) {
            Write-Host ('  {0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '6ZyA5pu05paw'), $updateText) -ForegroundColor Yellow
        }
        Write-Host ('  {0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'TUNQ'), (Format-TuiListPreview -Values @($Option.Mcp))) -ForegroundColor Gray
        Write-Host ('  {0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'Q0xJIOS+nei1lg=='), (Format-TuiListPreview -Values @($Option.Prereqs))) -ForegroundColor Gray
        if (-not [string]::IsNullOrWhiteSpace([string]$Option.Description)) {
            Write-Host ('  {0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '6K+05piO'), $Option.Description) -ForegroundColor DarkGray
        }
    }

    function Get-TuiProfileSkillNames {
        param([Parameter(Mandatory)][object]$ProfileEntry)

        $expandedProperty = $ProfileEntry.PSObject.Properties['ExpandedSkills']
        if ($expandedProperty) {
            return @($expandedProperty.Value | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        }

        return @($ProfileEntry.Skills | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    }

    function New-TuiInstalledNameSet {
        param(
            [object[]]$Items = @(),
            [Parameter(Mandatory)]
            [string]$StateProperty
        )

        $set = @{}
        foreach ($item in @($Items)) {
            if ($null -eq $item) {
                continue
            }

            $nameProperty = $item.PSObject.Properties['Name']
            $statePropertyValue = $item.PSObject.Properties[$StateProperty]
            if (-not $nameProperty -or -not $statePropertyValue -or -not [bool]$statePropertyValue.Value) {
                continue
            }

            $name = [string]$nameProperty.Value
            if (-not [string]::IsNullOrWhiteSpace($name)) {
                $set[$name.ToLowerInvariant()] = $true
            }
        }

        return $set
    }

    function New-TuiStatusByName {
        param(
            [object[]]$Items = @()
        )

        $map = @{}
        foreach ($item in @($Items)) {
            if ($null -eq $item -or -not $item.PSObject.Properties['Name']) {
                continue
            }

            $name = [string]$item.Name
            if (-not [string]::IsNullOrWhiteSpace($name)) {
                $map[$name.ToLowerInvariant()] = $item
            }
        }

        return $map
    }

    function Get-TuiSuiteInstallStatus {
        param(
            [string[]]$Skills = @(),
            [string[]]$Mcp = @(),
            [string[]]$Prereqs = @()
        )

        $total = 0
        $ready = 0
        $update = 0
        $unknown = 0
        foreach ($name in @($Skills | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)) {
            $total++
            $key = $name.ToLowerInvariant()
            if ($installedSkillSet.ContainsKey($key)) {
                $ready++
                $status = if ($skillStatusByName.ContainsKey($key)) { $skillStatusByName[$key] } else { $null }
                if (Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName 'UpdateAvailable') {
                    $update++
                }
                elseif ($status -and $status.PSObject.Properties['UpdateKnown'] -and -not (Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName 'UpdateKnown')) {
                    $unknown++
                }
            }
        }
        foreach ($name in @($Mcp | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)) {
            $total++
            $key = $name.ToLowerInvariant()
            if ($configuredMcpSet.ContainsKey($key)) {
                $ready++
                $status = if ($mcpStatusByName.ContainsKey($key)) { $mcpStatusByName[$key] } else { $null }
                if (Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName 'UpdateAvailable') {
                    $update++
                }
                elseif ($status -and $status.PSObject.Properties['UpdateKnown'] -and -not (Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName 'UpdateKnown')) {
                    $unknown++
                }
            }
        }
        foreach ($name in @($Prereqs | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)) {
            $total++
            $key = $name.ToLowerInvariant()
            if ($installedPrereqSet.ContainsKey($key)) {
                $ready++
                $status = if ($prereqStatusByName.ContainsKey($key)) { $prereqStatusByName[$key] } else { $null }
                if (Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName 'UpdateAvailable') {
                    $update++
                }
                elseif ($status -and $status.PSObject.Properties['UpdateKnown'] -and -not (Test-TuiSkillProfileObjectFlag -Entry $status -PropertyName 'UpdateKnown')) {
                    $unknown++
                }
            }
        }

        if ($total -eq 0) {
            return ''
        }

        $statusText = if ($ready -eq 0) {
            ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5a6J6KOF'
        }
        elseif ($ready -lt $total -and $update -gt 0) {
            ConvertFrom-BootstrapUtf8Base64String -Value '6YOo5YiG5a6J6KOF77yb6ZyA5pu05paw'
        }
        elseif ($ready -lt $total) {
            ConvertFrom-BootstrapUtf8Base64String -Value '6YOo5YiG5a6J6KOF'
        }
        elseif ($update -gt 0) {
            ConvertFrom-BootstrapUtf8Base64String -Value '6ZyA5pu05paw'
        }
        elseif ($unknown -gt 0) {
            ConvertFrom-BootstrapUtf8Base64String -Value '5pu05paw5pyq55+l'
        }
        else {
            ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6J6KOF'
        }

        return ('{0} ({1}/{2})' -f $statusText, $ready, $total)
    }

    $allSuiteSkills = @($Profiles | ForEach-Object { Get-TuiProfileSkillNames -ProfileEntry $_ } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    $allSuiteMcp = @($Profiles | ForEach-Object { $_.Mcp } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    $allSuitePrereqs = @($Profiles | ForEach-Object { $_.Prereqs } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    $allSkillStatusNames = @($SkillStatus | ForEach-Object { $_.Name } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique)
    $installedSkillSet = New-TuiInstalledNameSet -Items $SkillStatus -StateProperty 'Installed'
    $configuredMcpSet = New-TuiInstalledNameSet -Items $McpStatus -StateProperty 'Configured'
    $installedPrereqSet = New-TuiInstalledNameSet -Items $PrereqStatus -StateProperty 'Installed'
    $skillStatusByName = New-TuiStatusByName -Items $SkillStatus
    $mcpStatusByName = New-TuiStatusByName -Items $McpStatus
    $prereqStatusByName = New-TuiStatusByName -Items $PrereqStatus
    $allSkillCount = if ($RegistrySkillCount -gt 0) { $RegistrySkillCount } else { $BundleSkillCount }
    $allSkillsLabel = ConvertFrom-BootstrapUtf8Base64String -Value '5YWo6YOoIFNraWxs'
    $allSuitesLabel = ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu2'
    $options = New-Object System.Collections.Generic.List[object]
    $options.Add([pscustomobject]@{
            Key            = 'all'
            Label          = $allSkillsLabel
            ProfileName    = $null
            Enabled        = $true
            IsAllSkills    = $true
            IsAllSuites    = $false
            SuiteCount     = 0
            SkillCount     = $allSkillCount
            McpCount       = 0
            CliCount       = 0
            Mcp            = @()
            Prereqs        = @()
            Status         = Get-TuiSuiteInstallStatus -Skills $allSkillStatusNames
            MissingSkills  = @(Get-TuiComponentStateNames -Names $allSkillStatusNames -StatusByName $skillStatusByName -ReadyProperty 'Installed' -State 'Missing')
            MissingMcp     = @()
            MissingPrereqs = @()
            UpdateSkills   = @(Get-TuiComponentStateNames -Names $allSkillStatusNames -StatusByName $skillStatusByName -ReadyProperty 'Installed' -State 'Update')
            UpdateMcp      = @()
            UpdatePrereqs  = @()
            Description    = ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOFIHJlZ2lzdHJ5IOWFqOmDqCBTa2lsbO+8jOS4jeWuieijhSBNQ1AgLyBDTEnjgII='
        })
    $options.Add([pscustomobject]@{
            Key            = 'suites'
            Label          = $allSuitesLabel
            ProfileName    = $null
            Enabled        = $false
            IsAllSkills    = $false
            IsAllSuites    = $true
            SuiteCount     = $Profiles.Count
            SkillCount     = $allSuiteSkills.Count
            McpCount       = $allSuiteMcp.Count
            CliCount       = $allSuitePrereqs.Count
            Mcp            = @($allSuiteMcp)
            Prereqs        = @($allSuitePrereqs)
            Status         = Get-TuiSuiteInstallStatus -Skills $allSuiteSkills -Mcp $allSuiteMcp -Prereqs $allSuitePrereqs
            MissingSkills  = @(Get-TuiComponentStateNames -Names $allSuiteSkills -StatusByName $skillStatusByName -ReadyProperty 'Installed' -State 'Missing')
            MissingMcp     = @(Get-TuiComponentStateNames -Names $allSuiteMcp -StatusByName $mcpStatusByName -ReadyProperty 'Configured' -State 'Missing')
            MissingPrereqs = @(Get-TuiComponentStateNames -Names $allSuitePrereqs -StatusByName $prereqStatusByName -ReadyProperty 'Installed' -State 'Missing')
            UpdateSkills   = @(Get-TuiComponentStateNames -Names $allSuiteSkills -StatusByName $skillStatusByName -ReadyProperty 'Installed' -State 'Update')
            UpdateMcp      = @(Get-TuiComponentStateNames -Names $allSuiteMcp -StatusByName $mcpStatusByName -ReadyProperty 'Configured' -State 'Update')
            UpdatePrereqs  = @(Get-TuiComponentStateNames -Names $allSuitePrereqs -StatusByName $prereqStatusByName -ReadyProperty 'Installed' -State 'Update')
            Description    = ConvertFrom-BootstrapUtf8Base64String -Value 'UHJvZmlsZSDlubbpm4bvvJrlronoo4XmiYDmnInlpZfku7blvJXnlKjnmoQgU2tpbGzjgIFNQ1Ag5ZKMIENMSSDliY3nva7kvp3otZY='
        })
    foreach ($profileEntry in @($Profiles)) {
        $profileSkills = @(Get-TuiProfileSkillNames -ProfileEntry $profileEntry)
        $profileMcp = @($profileEntry.Mcp | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $profilePrereqs = @($profileEntry.Prereqs | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
        $options.Add([pscustomobject]@{
                Key            = $profileEntry.Name
                Label          = $profileEntry.Name
                ProfileName    = $profileEntry.Name
                Enabled        = $false
                IsAllSkills    = $false
                IsAllSuites    = $false
                SuiteCount     = 0
                SkillCount     = $profileSkills.Count
                McpCount       = $profileMcp.Count
                CliCount       = $profilePrereqs.Count
                Mcp            = @($profileMcp)
                Prereqs        = @($profilePrereqs)
                Status         = Get-TuiSuiteInstallStatus -Skills $profileSkills -Mcp $profileMcp -Prereqs $profilePrereqs
                MissingSkills  = @(Get-TuiComponentStateNames -Names $profileSkills -StatusByName $skillStatusByName -ReadyProperty 'Installed' -State 'Missing')
                MissingMcp     = @(Get-TuiComponentStateNames -Names $profileMcp -StatusByName $mcpStatusByName -ReadyProperty 'Configured' -State 'Missing')
                MissingPrereqs = @(Get-TuiComponentStateNames -Names $profilePrereqs -StatusByName $prereqStatusByName -ReadyProperty 'Installed' -State 'Missing')
                UpdateSkills   = @(Get-TuiComponentStateNames -Names $profileSkills -StatusByName $skillStatusByName -ReadyProperty 'Installed' -State 'Update')
                UpdateMcp      = @(Get-TuiComponentStateNames -Names $profileMcp -StatusByName $mcpStatusByName -ReadyProperty 'Configured' -State 'Update')
                UpdatePrereqs  = @(Get-TuiComponentStateNames -Names $profilePrereqs -StatusByName $prereqStatusByName -ReadyProperty 'Installed' -State 'Update')
                Description    = $profileEntry.Description
            })
    }

    $index = 0
    $pageSize = 12
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5aWX5Lu25aSN6YCJ6aG5')
        if (-not $Profiles -or $Profiles.Count -eq 0) {
            Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6K+75Y+W5YiwIFByb2ZpbGXvvIzpu5jorqTlr7zlhaXlhajpg6ggU2tpbGzjgII=') -ForegroundColor DarkGray
            Write-Host ''
        }

        Write-Host ('{0}: {1}; {2}: {3}; {4}: {5}; {6}: {7}' -f `
            (ConvertFrom-BootstrapUtf8Base64String -Value 'QnVuZGxlIFNraWxs'), $BundleSkillCount, `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+v6YCJIFNraWxs'), $RegistrySkillCount, `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5pys5py65bey5a6J6KOF'), $InstalledSkillCount, `
            (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+v6IO95paw5aKe'), $NewSkillCount) -ForegroundColor DarkGray
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5oC76KeIOiBTa2lsbCB7MH0vezF9IOW3suWuieijhTsgTUNQIHsyfS97M30g5bey6YWN572uOyBDTEkgezR9L3s1fSDlt7Llronoo4U=') -f $InstalledSkillCount, $allSkillCount, $ConfiguredMcpCount, $McpCount, $InstalledPrereqCount, $PrereqCount) -ForegroundColor DarkGray
        $selectedCount = @($options | Where-Object { $_.Enabled }).Count
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YCJIHswfSDkuKrvvJvlvZPliY0gezF9L3syfQ==') -f $selectedCount, ($index + 1), $options.Count) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YCJ'), (Format-TuiSkillProfileSelectionPreview -Options $options)) -ForegroundColor DarkGray
        Write-Host ''

        $halfPage = [Math]::Floor($pageSize / 2)
        $start = [Math]::Max(0, $index - $halfPage)
        $end = [Math]::Min($options.Count - 1, $start + $pageSize - 1)
        if (($end - $start + 1) -lt $pageSize) {
            $start = [Math]::Max(0, $end - $pageSize + 1)
        }
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5pi+56S6IHswfS17MX0gLyB7Mn0=') -f ($start + 1), ($end + 1), $options.Count) -ForegroundColor DarkGray

        $hasStatus = @($options | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.Status) }).Count -gt 0
        if ($hasStatus) {
            Write-Host ('      {0} {1}' -f (Format-TuiColumnText -Text (ConvertFrom-BootstrapUtf8Base64String -Value '5ZCN56ew') -Width 34), (ConvertFrom-BootstrapUtf8Base64String -Value '54q25oCB')) -ForegroundColor DarkGray
        }
        for ($i = $start; $i -le $end; $i++) {
            $option = $options[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $mark = if ($option.Enabled) { 'x' } else { ' ' }
            $color = if ($i -eq $index) { 'Cyan' } else { 'Gray' }
            if ($hasStatus) {
                Write-Host ('{0} [{1}] {2} {3}' -f $cursor, $mark, (Format-TuiColumnText -Text $option.Label -Width 34), $option.Status) -ForegroundColor $color
            }
            else {
                Write-Host ('{0} [{1}] {2}' -f $cursor, $mark, $option.Label) -ForegroundColor $color
            }
        }

        Write-TuiSkillProfileDetail -Option $options[$index]

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIOepuuagvCDlpI3pgIkv5Y+W5raIICBBIOWFqOmAiSAgTiDmuIXnqbogIEVudGVyIOS4i+S4gOatpSAgQiDov5Tlm54gIFEg6YCA5Ye6') -ForegroundColor DarkGray

        Complete-TuiFrame

        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($options.Count - 1)) { $index++ } }
            'Spacebar' {
                $options[$index].Enabled = -not $options[$index].Enabled
                if ($options[$index].IsAllSkills -and $options[$index].Enabled) {
                    foreach ($option in $options | Where-Object { -not $_.IsAllSkills }) {
                        $option.Enabled = $false
                    }
                }
                elseif ($options[$index].IsAllSuites -and $options[$index].Enabled) {
                    foreach ($option in $options | Where-Object { -not $_.IsAllSuites }) {
                        $option.Enabled = $false
                    }
                }
                elseif ((-not $options[$index].IsAllSkills) -and (-not $options[$index].IsAllSuites) -and $options[$index].Enabled) {
                    ($options | Where-Object { $_.IsAllSkills } | Select-Object -First 1).Enabled = $false
                    ($options | Where-Object { $_.IsAllSuites } | Select-Object -First 1).Enabled = $false
                }
            }
            'A' {
                ($options | Where-Object { $_.IsAllSkills } | Select-Object -First 1).Enabled = $false
                ($options | Where-Object { $_.IsAllSuites } | Select-Object -First 1).Enabled = $false
                foreach ($option in $options | Where-Object { -not $_.IsAllSkills }) {
                    if (-not $option.IsAllSuites) {
                        $option.Enabled = $true
                    }
                }
            }
            'N' {
                foreach ($option in $options) {
                    $option.Enabled = $false
                }
            }
            'Enter' {
                $allOption = $options | Where-Object { $_.IsAllSkills } | Select-Object -First 1
                $allSuitesOption = $options | Where-Object { $_.IsAllSuites } | Select-Object -First 1
                $selectedProfiles = @($options | Where-Object { $_.Enabled -and -not $_.IsAllSkills -and -not $_.IsAllSuites } | ForEach-Object { $_.ProfileName })
                if ($allSuitesOption.Enabled) {
                    return [pscustomobject]@{
                        SkipSkills    = $false
                        AllSkills     = $false
                        AllSuites     = $true
                        SkillProfiles = @()
                    }
                }
                if ($allOption.Enabled -or $selectedProfiles.Count -eq 0) {
                    if (-not $allOption.Enabled -and $selectedProfiles.Count -eq 0) {
                        Write-Host ''
                        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup5Lu75L2VIFByb2ZpbGXjgILor7fpgInkuK3lhajpg6ggU2tpbGzjgIHoh7PlsJHkuIDkuKogUHJvZmlsZeOAgg==') -ForegroundColor Yellow
                        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJ5Lu75oSP6ZSu6L+U5ZueLi4u') -ForegroundColor DarkGray
                        [void][Console]::ReadKey($true)
                        continue
                    }
                    return [pscustomobject]@{
                        SkipSkills    = $false
                        AllSkills     = $true
                        AllSuites     = $false
                        SkillProfiles = @()
                    }
                }

                return [pscustomobject]@{
                    SkipSkills    = $false
                    AllSkills     = $false
                    AllSuites     = $false
                    SkillProfiles = $selectedProfiles
                }
            }
            'B' { return $null }
            'Q' { return 'quit' }
        }
    }
}

function Show-TuiComponentSelection {
    param(
        [Parameter(Mandatory)]
        [string]$Title,
        [Parameter(Mandatory)]
        [string]$TypeName,
        [object[]]$Entries = @(),
        [string[]]$SummaryLines = @()
    )

    function Format-TuiComponentPreview {
        param(
            [object[]]$Options = @(),
            [int]$MaxItems = 4
        )

        $selected = @($Options | Where-Object { $_.Enabled } | Select-Object -First $MaxItems | ForEach-Object { $_.Name })
        if ($selected.Count -eq 0) {
            return ConvertFrom-BootstrapUtf8Base64String -Value '5peg'
        }

        $text = $selected -join ', '
        $selectedCount = @($Options | Where-Object { $_.Enabled }).Count
        if ($selectedCount -gt $MaxItems) {
            $text = '{0} ... {1}' -f $text, ((ConvertFrom-BootstrapUtf8Base64String -Value '562JIHswfSDkuKo=') -f $selectedCount)
        }
        return $text
    }

    $options = New-Object System.Collections.Generic.List[object]
    foreach ($entry in @($Entries | Sort-Object Name)) {
        $detail = ''
        $status = ''
        if ($entry.PSObject.Properties['Status']) {
            $status = [string]$entry.Status
        }
        if ($entry.PSObject.Properties['Description']) {
            $detail = [string]$entry.Description
        }
        elseif ($entry.PSObject.Properties['Kind']) {
            $detail = [string]$entry.Kind
        }
        $options.Add([pscustomobject]@{
                Name    = [string]$entry.Name
                Status  = $status
                Detail  = $detail
                Enabled = $false
            })
    }

    if ($options.Count -eq 0) {
        Write-TuiHeader -Title $Title
        foreach ($line in @($SummaryLines)) {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                Write-Host $line -ForegroundColor DarkGray
            }
        }
        if (@($SummaryLines).Count -gt 0) {
            Write-Host ''
        }
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5rKh5pyJ5Y+v6YCJ5oup55qEIHswfeOAgg==') -f $TypeName) -ForegroundColor Yellow
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5b2T5YmN5rKh5pyJ5Y+v6YCJ6aG577yM6K+35qOA5p+lIHNraWxscy56aXAg5piv5ZCm5bey5Yi35paw44CC') -ForegroundColor DarkGray
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJ5Lu75oSP6ZSu6L+U5ZueLi4u') -ForegroundColor DarkGray
        [void][Console]::ReadKey($true)
        return $null
    }

    $index = 0
    $pageSize = 12
    while ($true) {
        Write-TuiHeader -Title $Title
        foreach ($line in @($SummaryLines)) {
            if (-not [string]::IsNullOrWhiteSpace($line)) {
                Write-Host $line -ForegroundColor DarkGray
            }
        }
        if (@($SummaryLines).Count -gt 0) {
            Write-Host ''
        }
        $selectedCount = @($options | Where-Object { $_.Enabled }).Count
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YCJIHswfSDkuKrvvJvlvZPliY0gezF9L3syfQ==') -f $selectedCount, ($index + 1), $options.Count) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YCJ'), (Format-TuiComponentPreview -Options $options)) -ForegroundColor DarkGray
        Write-Host ''

        $halfPage = [Math]::Floor($pageSize / 2)
        $start = [Math]::Max(0, $index - $halfPage)
        $end = [Math]::Min($options.Count - 1, $start + $pageSize - 1)
        if (($end - $start + 1) -lt $pageSize) {
            $start = [Math]::Max(0, $end - $pageSize + 1)
        }
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5pi+56S6IHswfS17MX0gLyB7Mn0=') -f ($start + 1), ($end + 1), $options.Count) -ForegroundColor DarkGray

        $hasStatus = @($options | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_.Status) }).Count -gt 0
        if ($hasStatus) {
            Write-Host ('  {0,-34} {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5ZCN56ew'), (ConvertFrom-BootstrapUtf8Base64String -Value '54q25oCB')) -ForegroundColor DarkGray
        }
        for ($i = $start; $i -le $end; $i++) {
            $option = $options[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $mark = if ($option.Enabled) { 'x' } else { ' ' }
            $color = if ($i -eq $index) { 'Cyan' } else { 'Gray' }
            if ($hasStatus) {
                Write-Host ('{0} [{1}] {2,-34} {3}' -f $cursor, $mark, $option.Name, $option.Status) -ForegroundColor $color
            }
            else {
                Write-Host ('{0} [{1}] {2}' -f $cursor, $mark, $option.Name) -ForegroundColor $color
            }
        }

        Write-Host ''
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5b2T5YmN6aG577yaezB9') -f $options[$index].Name) -ForegroundColor DarkCyan
        if (-not [string]::IsNullOrWhiteSpace($options[$index].Detail)) {
            Write-Host ('  {0}' -f $options[$index].Detail) -ForegroundColor DarkGray
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIOepuuagvCDlpI3pgIkv5Y+W5raIICBBIOWFqOmAiSAgTiDmuIXnqbogIEVudGVyIOS4i+S4gOatpSAgQiDov5Tlm54gIFEg6YCA5Ye6') -ForegroundColor DarkGray
        Complete-TuiFrame
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($options.Count - 1)) { $index++ } }
            'Spacebar' { $options[$index].Enabled = -not $options[$index].Enabled }
            'A' {
                foreach ($option in $options) {
                    $option.Enabled = $true
                }
            }
            'N' {
                foreach ($option in $options) {
                    $option.Enabled = $false
                }
            }
            'Enter' {
                $selected = @($options | Where-Object { $_.Enabled } | ForEach-Object { $_.Name })
                if ($selected.Count -eq 0) {
                    Write-Host ''
                    Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup5Lu75L2VIHswfeOAgg==') -f $TypeName) -ForegroundColor Yellow
                    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJ5Lu75oSP6ZSu6L+U5ZueLi4u') -ForegroundColor DarkGray
                    [void][Console]::ReadKey($true)
                    continue
                }
                return $selected
            }
            'B' { return $null }
            'Q' { return 'quit' }
        }
    }
}

function Show-TuiSkillsManagerScenarioSelection {
    param(
        [string]$InitialMode = 'skip',
        [string]$InitialName
    )

    $options = @(
        [pscustomobject]@{
            Mode   = 'default'
            Label  = (ConvertFrom-BootstrapUtf8Base64String -Value '6buY6K6k5Zy65pmv77yI5b2T5YmN5ZCv55So77yJ')
            Detail = (ConvertFrom-BootstrapUtf8Base64String -Value '5YaZ5YWl6buY6K6k5Zy65pmv')
        }
        [pscustomobject]@{
            Mode   = 'custom'
            Label  = (ConvertFrom-BootstrapUtf8Base64String -Value '6Ieq5a6a5LmJ5Zy65pmv')
            Detail = (ConvertFrom-BootstrapUtf8Base64String -Value '5YaZ5YWl6Ieq5a6a5LmJ5Zy65pmv77yaezB9') -f ($(if ([string]::IsNullOrWhiteSpace($InitialName)) { ConvertFrom-BootstrapUtf8Base64String -Value 'SW5kaWVBcmsgU2tpbGxz' } else { $InitialName }))
        }
        [pscustomobject]@{
            Mode   = 'skip'
            Label  = (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+H5Zy65pmv5rOo5YaM77yI5Y+q5aSN5Yi2IFNraWxsIOaWh+S7tu+8iQ==')
            Detail = (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxscyBNYW5hZ2VyIOWcuuaZr+azqOWGjA==')
        }
    )

    $index = 0
    for ($i = 0; $i -lt $options.Count; $i++) {
        if ($options[$i].Mode -eq $InitialMode) {
            $index = $i
            break
        }
    }

    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGxzIE1hbmFnZXIg5Zy65pmv')
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '6K+36YCJ5oup5a+85YWlIFNraWxsIOWQjuWmguS9leWGmeWFpSBTa2lsbHMgTWFuYWdlciDlnLrmma/vvJo=') -ForegroundColor DarkGray
        Write-Host ''
        for ($i = 0; $i -lt $options.Count; $i++) {
            $option = $options[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $color = if ($i -eq $index) { 'Cyan' } else { 'Gray' }
            Write-Host ('{0} {1}' -f $cursor, $option.Label) -ForegroundColor $color
            Write-Host ('  {0}' -f $option.Detail) -ForegroundColor DarkGray
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIEVudGVyIOmAieaLqSAgQiDov5Tlm54gIFEg6YCA5Ye6') -ForegroundColor DarkGray
        Complete-TuiFrame
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($options.Count - 1)) { $index++ } }
            'B' { return $null }
            'Q' { return 'quit' }
            'Enter' {
                $mode = $options[$index].Mode
                $name = $InitialName
                if ($mode -eq 'custom') {
                    if ([string]::IsNullOrWhiteSpace($name)) {
                        $name = ConvertFrom-BootstrapUtf8Base64String -Value 'SW5kaWVBcmsgU2tpbGxz'
                    }
                    Write-Host ''
                    $answer = Read-Host ('{0} [{1}]' -f (ConvertFrom-BootstrapUtf8Base64String -Value '6Ieq5a6a5LmJ5Zy65pmv5ZCN56ew'), $name)
                    if (-not [string]::IsNullOrWhiteSpace($answer)) {
                        $name = $answer.Trim()
                    }
                }

                return [pscustomobject]@{
                    Mode = $mode
                    Name = $name
                }
            }
        }
    }
}

function ConvertTo-TuiArgumentText {
    param(
        [Parameter(Mandatory)]
        [string[]]$Tokens
    )

    return ($Tokens | ForEach-Object {
            if ($_ -match '[\s"]') {
                '"{0}"' -f ($_ -replace '"', '\"')
            }
            else {
                $_
            }
        }) -join ' '
}

function Get-TuiBootstrapArgumentTokens {
    param(
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [string[]]$SelectedAppKeys,
        [Parameter(Mandatory)]
        [AllowEmptyCollection()]
        [object[]]$Options,
        [string[]]$SkillProfiles = @(),
        [string[]]$SkillNames = @(),
        [string[]]$McpNames = @(),
        [string[]]$CliNames = @(),
        [string]$SkillsManagerScenarioMode,
        [string]$SkillsManagerScenarioName,
        [switch]$ShowDefaultCommand,
        [switch]$IncludeOnly
    )

    $tokens = New-Object System.Collections.Generic.List[string]
    if ($ShowDefaultCommand) {
        return $tokens.ToArray()
    }

    $skipAppsOption = $Options | Where-Object { $_.SwitchName -eq 'SkipApps' -and $_.Enabled } | Select-Object -First 1
    if ($IncludeOnly -and -not $skipAppsOption -and $SelectedAppKeys.Count -gt 0) {
        $tokens.Add('-Only')
        $tokens.Add(($SelectedAppKeys -join ','))
    }
    foreach ($option in $Options | Where-Object { $_.Enabled }) {
        $tokens.Add(('-{0}' -f $option.SwitchName))
    }
    if ($SkillProfiles -and $SkillProfiles.Count -gt 0) {
        $tokens.Add('-SkillProfile')
        foreach ($profileEntry in $SkillProfiles) {
            $tokens.Add($profileEntry)
        }
    }
    if ($SkillNames -and @($SkillNames).Count -gt 0) {
        $tokens.Add('-SkillName')
        foreach ($name in $SkillNames) {
            $tokens.Add($name)
        }
    }
    if ($McpNames -and @($McpNames).Count -gt 0) {
        $tokens.Add('-McpName')
        foreach ($name in $McpNames) {
            $tokens.Add($name)
        }
    }
    if ($CliNames -and @($CliNames).Count -gt 0) {
        $tokens.Add('-CliName')
        foreach ($name in $CliNames) {
            $tokens.Add($name)
        }
    }
    if (-not [string]::IsNullOrWhiteSpace($SkillsManagerScenarioMode) -and $SkillsManagerScenarioMode -ne 'prompt') {
        $tokens.Add('-SkillsManagerScenarioMode')
        $tokens.Add($SkillsManagerScenarioMode)
    }
    if (-not [string]::IsNullOrWhiteSpace($SkillsManagerScenarioName)) {
        $tokens.Add('-SkillsManagerScenarioName')
        $tokens.Add($SkillsManagerScenarioName)
    }

    return $tokens.ToArray()
}

function Show-TuiReview {
    param(
        [AllowEmptyCollection()]
        [string[]]$SelectedAppKeys,
        [AllowEmptyCollection()]
        [object[]]$Options = @(),
        [string[]]$SkillProfiles = @(),
        [string[]]$SkillNames = @(),
        [string[]]$McpNames = @(),
        [string[]]$CliNames = @(),
        [string]$SkillsManagerScenarioMode,
        [string]$SkillsManagerScenarioName,
        [string]$ModeName,
        [switch]$UseDefaultInstall,
        [switch]$IncludeOnly
    )

    $tokens = Get-TuiBootstrapArgumentTokens -SelectedAppKeys $SelectedAppKeys -Options $Options -SkillProfiles $SkillProfiles -SkillNames $SkillNames -McpNames $McpNames -CliNames $CliNames -SkillsManagerScenarioMode $SkillsManagerScenarioMode -SkillsManagerScenarioName $SkillsManagerScenarioName -ShowDefaultCommand:$UseDefaultInstall -IncludeOnly:$IncludeOnly
    $commandText = '.\bootstrap.cmd'
    if ($tokens.Count -gt 0) {
        $commandText = '{0} {1}' -f $commandText, (ConvertTo-TuiArgumentText -Tokens $tokens)
    }

    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5omn6KGM56Gu6K6k')
        $dryRunOption = $Options | Where-Object { $_.SwitchName -eq 'DryRun' } | Select-Object -First 1
        $isDryRun = $false
        if ($dryRunOption) {
            $isDryRun = [bool]$dryRunOption.Enabled
        }
        $mode = if (-not [string]::IsNullOrWhiteSpace($ModeName)) { $ModeName } elseif ($isDryRun) { ConvertFrom-BootstrapUtf8Base64String -Value '5ryU57uD' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5byP5a6J6KOF' }
        $enabledOptions = @($Options | Where-Object { $_.Enabled -and $_.SwitchName -ne 'DryRun' } | ForEach-Object { $_.Label })
        $optionText = if ($enabledOptions.Count -gt 0) { $enabledOptions -join ', ' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5peg' }
        $skipSkillsOption = $Options | Where-Object { $_.SwitchName -eq 'SkipSkills' -and $_.Enabled } | Select-Object -First 1
        $skipAppsOption = $Options | Where-Object { $_.SwitchName -eq 'SkipApps' -and $_.Enabled } | Select-Object -First 1
        $allSkillsOption = $Options | Where-Object { $_.SwitchName -eq 'AllSkills' -and $_.Enabled } | Select-Object -First 1
        $allSuitesOption = $Options | Where-Object { $_.SwitchName -eq 'AllSuites' -and $_.Enabled } | Select-Object -First 1
        $appText = if ($skipAppsOption) {
            ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+H6L2v5Lu25a6J6KOF'
        }
        elseif ($SelectedAppKeys -and $SelectedAppKeys.Count -gt 0) {
            $SelectedAppKeys -join ', '
        }
        else {
            ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup'
        }
        $skillText = if ($skipSkillsOption) {
            ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxsIOWvvOWFpQ=='
        }
        elseif ($allSkillsOption) {
            ConvertFrom-BootstrapUtf8Base64String -Value '5YWo6YOoIFNraWxs'
        }
        elseif ($allSuitesOption) {
            ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu2'
        }
        elseif ($SkillProfiles -and $SkillProfiles.Count -gt 0) {
            $SkillProfiles -join ', '
        }
        elseif ((@($SkillNames).Count + @($McpNames).Count + @($CliNames).Count) -gt 0) {
            (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGwgezB9IOS4qu+8m01DUCB7MX0g5Liq77ybQ0xJIHsyfSDkuKo=') -f @($SkillNames).Count, @($McpNames).Count, @($CliNames).Count
        }
        else {
            ConvertFrom-BootstrapUtf8Base64String -Value '5ZG95Luk5qih5byP6buY6K6k'
        }
        $scenarioText = switch ($SkillsManagerScenarioMode) {
            'default' { ConvertFrom-BootstrapUtf8Base64String -Value '5YaZ5YWl6buY6K6k5Zy65pmv' }
            'custom' { (ConvertFrom-BootstrapUtf8Base64String -Value '5YaZ5YWl6Ieq5a6a5LmJ5Zy65pmv77yaezB9') -f $SkillsManagerScenarioName }
            'skip' { ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxscyBNYW5hZ2VyIOWcuuaZr+azqOWGjA==' }
            default { ConvertFrom-BootstrapUtf8Base64String -Value '5ZG95Luk5qih5byP6buY6K6k' }
        }

        Write-TuiSection `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6YCJ5oup5pGY6KaB') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '6L+Z6YeM5rGH5oC75pys5qyh5bCG5omn6KGM55qE6L2v5Lu244CBU2tpbGzjgIHlnLrmma/lkozpmYTliqDlj4LmlbDjgII=')
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5omn6KGM5qih5byP'), $mode) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '6YCJ5Lit5bqU55So'), $appText) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGwg6YCJ5oup'), $skillText) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGxzIE1hbmFnZXIg5Zy65pmv'), $scenarioText) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '6ZmE5Yqg5Y+C5pWw'), $optionText) -ForegroundColor Gray

        Write-TuiSection `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5omn6KGM5ZG95Luk') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '56Gu6K6k5ZCO5bCG5omn6KGM5LiL6Z2i55qE5ZG95Luk77yb5Y+v5YWI5aSN5Yi25YaN6L+Q6KGM44CC')
        Write-Host $commandText -ForegroundColor Cyan
        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value 'RW50ZXIg5byA5aeL5omn6KGMICBDIOWkjeWItuWRveS7pCAgQiDov5Tlm54gIFEg6YCA5Ye6') -ForegroundColor DarkGray

        Complete-TuiFrame

        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'Enter' {
                return [pscustomobject]@{
                    Tokens  = $tokens
                    Options = $Options
                }
            }
            'C' {
                try {
                    Set-Clipboard -Value $commandText
                    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5ZG95Luk5bey5aSN5Yi25Yiw5Ymq6LS05p2/') -ForegroundColor Green
                }
                catch {
                    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5Ymq6LS05p2/5LiN5Y+v55So77yM5ZG95Luk5aaC5LiL77ya') -ForegroundColor Yellow
                    Write-Host $commandText
                }
                [void][Console]::ReadKey($true)
            }
            'B' { return $null }
            'Q' { return 'quit' }
        }
    }
}

function New-TuiBootstrapResult {
    param(
        [AllowNull()]
        [string[]]$Only,
        [AllowEmptyCollection()]
        [object[]]$Options = @(),
        [string[]]$SkillProfiles = @(),
        [string[]]$SkillNames = @(),
        [string[]]$McpNames = @(),
        [string[]]$CliNames = @(),
        [string]$SkillsManagerScenarioMode,
        [string]$SkillsManagerScenarioName,
        [switch]$UseDefaultInstall
    )

    $switches = @{}
    foreach ($option in $Options) {
        $switches[$option.SwitchName] = [bool]$option.Enabled
    }

    return [pscustomobject]@{
        Only                         = $Only
        UseDefaultInstall            = [bool]$UseDefaultInstall
        SkillProfile                 = @($SkillProfiles)
        SkillName                    = @($SkillNames)
        McpName                      = @($McpNames)
        CliName                      = @($CliNames)
        SkillsManagerScenarioMode    = $SkillsManagerScenarioMode
        SkillsManagerScenarioName    = $SkillsManagerScenarioName
        DryRun                       = [bool]$switches['DryRun']
        SkipCcSwitch                 = [bool]$switches['SkipCcSwitch']
        SkipApps                     = [bool]$switches['SkipApps']
        SkipSkills                   = [bool]$switches['SkipSkills']
        AllSkills                    = [bool]$switches['AllSkills']
        AllSuites                    = [bool]$switches['AllSuites']
        NoReplaceOrphan              = [bool]$switches['NoReplaceOrphan']
        ReplaceForeign               = [bool]$switches['ReplaceForeign']
        RenameForeign                = [bool]$switches['RenameForeign']
        SkipSkillsManagerLaunch      = [bool]$switches['SkipSkillsManagerLaunch']
        RefreshBootstrapDependencies = [bool]$switches['RefreshBootstrapDependencies']
    }
}

function Get-BootstrapTuiSkillProfiles {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    $skillBundlePath = Join-Path $DestinationRoot 'downloads\skills.zip'
    Sync-BootstrapSkillBundleAsset `
        -Repo $Repo `
        -Tag $Tag `
        -DestinationRoot $DestinationRoot `
        -Refresh:$Refresh

    try {
        return @(Get-SkillBundleProfiles -ZipPath $skillBundlePath)
    }
    catch {
        Write-BootstrapMessage $_.Exception.Message
        return @()
    }
}

function Write-BootstrapTuiSkillProgressPreview {
    param(
        [Parameter(Mandatory)]
        [string]$ZipPath,
        [int]$DelayMilliseconds = 0
    )

    if ($DelayMilliseconds -le 0) {
        return
    }

    try {
        $inventory = Get-SkillBundleInventory -ZipPath $ZipPath
        $skillNames = @(
            @($inventory.BundleSkills) + @($inventory.RegistrySkills | ForEach-Object { $_.Name }) |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            Sort-Object -Unique
        )
    }
    catch {
        return
    }

    Write-BootstrapDownloadProgress -Label 'Skill' -Percent 0 -Detail ((ConvertFrom-BootstrapUtf8Base64String -Value 'MC97MH0g5LiqIFNraWxsIOW8gOWni+ajgOafpQ==') -f $skillNames.Count) -Prefix (ConvertFrom-BootstrapUtf8Base64String -Value 'W+ajgOafpV0=')
    Start-Sleep -Milliseconds $DelayMilliseconds
    for ($i = 0; $i -lt $skillNames.Count; $i++) {
        $progressPercent = if ($skillNames.Count -gt 0) { [int]((($i + 1) * 100) / $skillNames.Count) } else { 100 }
        $progressDetail = (ConvertFrom-BootstrapUtf8Base64String -Value 'ezB9L3sxfSDkuKogU2tpbGwg5bey5a6M5oiQ') -f ($i + 1), $skillNames.Count
        Write-BootstrapDownloadProgress -Label 'Skill' -Percent $progressPercent -Detail $progressDetail -Completed:(($i + 1) -ge $skillNames.Count) -Prefix (ConvertFrom-BootstrapUtf8Base64String -Value 'W+ajgOafpV0=')
        Start-Sleep -Milliseconds $DelayMilliseconds
    }
}

function Write-BootstrapTuiMcpProgressPreview {
    param(
        [Parameter(Mandatory)]
        [string]$ZipPath,
        [int]$DelayMilliseconds = 0
    )

    if ($DelayMilliseconds -le 0) {
        return
    }

    try {
        $inventory = Get-SkillBundleInventory -ZipPath $ZipPath
        $mcpEntries = @($inventory.Mcp)
    }
    catch {
        return
    }

    Write-BootstrapDownloadProgress -Label 'MCP' -Percent 0 -Detail ((ConvertFrom-BootstrapUtf8Base64String -Value 'MC97MH0g5LiqIE1DUCDlvIDlp4vmo4Dmn6U=') -f $mcpEntries.Count) -Prefix (ConvertFrom-BootstrapUtf8Base64String -Value 'W+ajgOafpV0=')
    Start-Sleep -Milliseconds $DelayMilliseconds
    for ($i = 0; $i -lt $mcpEntries.Count; $i++) {
        $progressPercent = if ($mcpEntries.Count -gt 0) { [int]((($i + 1) * 100) / $mcpEntries.Count) } else { 100 }
        $progressDetail = (ConvertFrom-BootstrapUtf8Base64String -Value 'ezB9L3sxfSDkuKogTUNQIOW3suWujOaIkA==') -f ($i + 1), $mcpEntries.Count
        Write-BootstrapDownloadProgress -Label 'MCP' -Percent $progressPercent -Detail $progressDetail -Completed:(($i + 1) -ge $mcpEntries.Count) -Prefix (ConvertFrom-BootstrapUtf8Base64String -Value 'W+ajgOafpV0=')
        if (($i + 1) -lt $mcpEntries.Count) {
            Start-Sleep -Milliseconds $DelayMilliseconds
        }
    }
}

function Write-BootstrapTuiCliProgressPreview {
    param(
        [Parameter(Mandatory)]
        [string]$ZipPath,
        [int]$DelayMilliseconds = 0
    )

    if ($DelayMilliseconds -le 0) {
        return
    }

    try {
        $inventory = Get-SkillBundleInventory -ZipPath $ZipPath
        $prereqEntries = @($inventory.Prereqs)
    }
    catch {
        return
    }

    Write-BootstrapDownloadProgress -Label 'CLI' -Percent 0 -Detail ((ConvertFrom-BootstrapUtf8Base64String -Value 'MC97MH0g5LiqIENMSSDlvIDlp4vmo4Dmn6U=') -f $prereqEntries.Count) -Prefix (ConvertFrom-BootstrapUtf8Base64String -Value 'W+ajgOafpV0=')
    Start-Sleep -Milliseconds $DelayMilliseconds
    for ($i = 0; $i -lt $prereqEntries.Count; $i++) {
        $progressPercent = if ($prereqEntries.Count -gt 0) { [int]((($i + 1) * 100) / $prereqEntries.Count) } else { 100 }
        $progressDetail = (ConvertFrom-BootstrapUtf8Base64String -Value 'ezB9L3sxfSDkuKogQ0xJIOW3suWujOaIkA==') -f ($i + 1), $prereqEntries.Count
        Write-BootstrapDownloadProgress -Label 'CLI' -Percent $progressPercent -Detail $progressDetail -Completed:(($i + 1) -ge $prereqEntries.Count) -Prefix (ConvertFrom-BootstrapUtf8Base64String -Value 'W+ajgOafpV0=')
        if (($i + 1) -lt $prereqEntries.Count) {
            Start-Sleep -Milliseconds $DelayMilliseconds
        }
    }
}

function Get-BootstrapTuiComponentStatus {
    param(
        [Parameter(Mandatory)]
        [string]$ZipPath,
        [switch]$IncludeSkills,
        [switch]$IncludeMcp,
        [switch]$IncludePrereqs,
        [int]$SkillProgressDelayMilliseconds = 0,
        [int]$McpProgressDelayMilliseconds = 0,
        [int]$CliProgressDelayMilliseconds = 0
    )

    $arguments = @{
        ZipPath = $ZipPath
    }
    if ($IncludeSkills) { $arguments.IncludeSkills = $true }
    if ($IncludeMcp) { $arguments.IncludeMcp = $true }
    if ($IncludePrereqs) { $arguments.IncludePrereqs = $true }

    $statusCommand = Get-Command Get-SkillBundleComponentStatus -ErrorAction Stop
    $scanAll = -not ($IncludeSkills -or $IncludeMcp -or $IncludePrereqs)
    $scanSkills = $scanAll -or $IncludeSkills
    $scanMcp = $scanAll -or $IncludeMcp
    $scanPrereqs = $scanAll -or $IncludePrereqs
    $legacyStatusProgress = -not $statusCommand.Parameters.ContainsKey('McpProgressDelayMilliseconds')
    $suppressStatusProgress = $false
    if ($statusCommand.Parameters.ContainsKey('SkillProgressDelayMilliseconds')) {
        $arguments.SkillProgressDelayMilliseconds = $SkillProgressDelayMilliseconds
    }
    elseif ($SkillProgressDelayMilliseconds -gt 0 -and $scanSkills) {
        Write-BootstrapTuiSkillProgressPreview -ZipPath $ZipPath -DelayMilliseconds $SkillProgressDelayMilliseconds
        $suppressStatusProgress = $true
    }
    if ($statusCommand.Parameters.ContainsKey('McpProgressDelayMilliseconds')) {
        $arguments.McpProgressDelayMilliseconds = $McpProgressDelayMilliseconds
    }
    elseif ($McpProgressDelayMilliseconds -gt 0 -and $scanMcp) {
        Write-BootstrapTuiMcpProgressPreview -ZipPath $ZipPath -DelayMilliseconds $McpProgressDelayMilliseconds
        $suppressStatusProgress = $true
    }
    if (($suppressStatusProgress -or $legacyStatusProgress) -and $CliProgressDelayMilliseconds -gt 0 -and $scanPrereqs) {
        Write-BootstrapTuiCliProgressPreview -ZipPath $ZipPath -DelayMilliseconds $CliProgressDelayMilliseconds
        $suppressStatusProgress = $true
    }

    if ($suppressStatusProgress) {
        return Get-SkillBundleComponentStatus @arguments 6>$null
    }

    return Get-SkillBundleComponentStatus @arguments
}

function Get-BootstrapTuiSkillBundleSummary {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    $skillBundlePath = Join-Path $DestinationRoot 'downloads\skills.zip'
    Sync-BootstrapSkillBundleAsset `
        -Repo $Repo `
        -Tag $Tag `
        -DestinationRoot $DestinationRoot `
        -Refresh:$Refresh

    $componentStatus = Get-BootstrapTuiComponentStatus -ZipPath $skillBundlePath -SkillProgressDelayMilliseconds 20 -McpProgressDelayMilliseconds 30 -CliProgressDelayMilliseconds 30
    $profiles = @($componentStatus.Profiles)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $archive = [System.IO.Compression.ZipFile]::OpenRead((Resolve-Path -LiteralPath $skillBundlePath).ProviderPath)
    try {
        $bundleSkills = @(
            $archive.Entries |
            Where-Object { $_.FullName -match '(^|/)SKILL\.md$' } |
            ForEach-Object {
                $parent = Split-Path -Parent ($_.FullName.Replace('/', [IO.Path]::DirectorySeparatorChar))
                if (-not [string]::IsNullOrWhiteSpace($parent)) {
                    Split-Path -Leaf $parent
                }
            } |
            Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
            Sort-Object -Unique
        )
    }
    finally {
        $archive.Dispose()
    }

    $homeDir = Get-OriginalUserHomeDirectory
    $localSkillRoot = Join-Path $homeDir '.skills-manager\skills'
    $installedSkills = @()
    if (Test-Path -LiteralPath $localSkillRoot) {
        $installedSkills = @(
            Get-ChildItem -LiteralPath $localSkillRoot -Directory -ErrorAction SilentlyContinue |
            Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'SKILL.md') } |
            ForEach-Object { $_.Name } |
            Sort-Object -Unique
        )
    }

    $installedSet = @{}
    foreach ($skillName in $installedSkills) {
        $installedSet[[string]$skillName.ToLowerInvariant()] = $true
    }
    $newSkills = @($bundleSkills | Where-Object { -not $installedSet.ContainsKey([string]$_.ToLowerInvariant()) })

    return [pscustomobject]@{
        Profiles        = $profiles
        BundleSkills    = $bundleSkills
        InstalledSkills = $installedSkills
        NewSkills       = $newSkills
        RegistrySkills  = @($componentStatus.RegistrySkills)
        SkillStatus     = @($componentStatus.Skills)
        McpStatus       = @($componentStatus.Mcp)
        PrereqStatus    = @($componentStatus.Prereqs)
        ZipPath         = $skillBundlePath
        LocalSkillRoot  = $localSkillRoot
    }
}

function Get-BootstrapTuiSkillOnlySummary {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    $skillBundlePath = Join-Path $DestinationRoot 'downloads\skills.zip'
    Sync-BootstrapSkillBundleAsset `
        -Repo $Repo `
        -Tag $Tag `
        -DestinationRoot $DestinationRoot `
        -Refresh:$Refresh

    $componentStatus = Get-BootstrapTuiComponentStatus -ZipPath $skillBundlePath -IncludeSkills -SkillProgressDelayMilliseconds 20
    $homeDir = Get-OriginalUserHomeDirectory
    $localSkillRoot = Join-Path $homeDir '.skills-manager\skills'
    $skillStatus = @($componentStatus.Skills)
    $installedSkills = @($skillStatus | Where-Object { $_.Installed } | ForEach-Object { $_.Name } | Sort-Object -Unique)
    $newSkills = @($skillStatus | Where-Object { -not $_.Installed } | ForEach-Object { $_.Name } | Sort-Object -Unique)

    return [pscustomobject]@{
        Profiles        = @($componentStatus.Profiles)
        BundleSkills    = @($componentStatus.BundleSkills)
        InstalledSkills = $installedSkills
        NewSkills       = $newSkills
        RegistrySkills  = @($componentStatus.RegistrySkills)
        SkillStatus     = $skillStatus
        McpStatus       = @()
        PrereqStatus    = @()
        ZipPath         = $skillBundlePath
        LocalSkillRoot  = $localSkillRoot
    }
}

function Get-BootstrapTuiMcpOnlySummary {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    $skillBundlePath = Join-Path $DestinationRoot 'downloads\skills.zip'
    Sync-BootstrapSkillBundleAsset `
        -Repo $Repo `
        -Tag $Tag `
        -DestinationRoot $DestinationRoot `
        -Refresh:$Refresh

    $componentStatus = Get-BootstrapTuiComponentStatus -ZipPath $skillBundlePath -IncludeMcp -McpProgressDelayMilliseconds 30
    return [pscustomobject]@{
        Profiles        = @($componentStatus.Profiles)
        BundleSkills    = @($componentStatus.BundleSkills)
        InstalledSkills = @()
        NewSkills       = @()
        RegistrySkills  = @($componentStatus.RegistrySkills)
        SkillStatus     = @()
        McpStatus       = @($componentStatus.Mcp)
        PrereqStatus    = @()
        ZipPath         = $skillBundlePath
        LocalSkillRoot  = ''
    }
}

function Get-BootstrapTuiCliOnlySummary {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    $skillBundlePath = Join-Path $DestinationRoot 'downloads\skills.zip'
    Sync-BootstrapSkillBundleAsset `
        -Repo $Repo `
        -Tag $Tag `
        -DestinationRoot $DestinationRoot `
        -Refresh:$Refresh

    $componentStatus = Get-BootstrapTuiComponentStatus -ZipPath $skillBundlePath -IncludePrereqs -CliProgressDelayMilliseconds 30
    return [pscustomobject]@{
        Profiles        = @($componentStatus.Profiles)
        BundleSkills    = @($componentStatus.BundleSkills)
        InstalledSkills = @()
        NewSkills       = @()
        RegistrySkills  = @($componentStatus.RegistrySkills)
        SkillStatus     = @()
        McpStatus       = @()
        PrereqStatus    = @($componentStatus.Prereqs)
        ZipPath         = $skillBundlePath
        LocalSkillRoot  = ''
    }
}

function Test-TuiStatusObjectFlag {
    param(
        [AllowNull()]
        [object]$Entry,
        [Parameter(Mandatory)]
        [string]$PropertyName
    )

    if ($null -eq $Entry -or -not $Entry.PSObject.Properties[$PropertyName]) {
        return $false
    }

    return [bool]$Entry.$PropertyName
}

function Show-TuiSkillStatus {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    Write-TuiLoading `
        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+lIFNraWxsIOeKtuaAgQ==') `
        -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6K+75Y+WIFNraWxsIGJ1bmRsZSDlkozmnKzmnLogU2tpbGwg54q25oCB77yM6K+356iN5YCZLi4u') `
        -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+q6Kej5p6QIFNraWxsIOa4heWNleS4juacrOacuuWuieijheeKtuaAge+8jOS4jeajgOa1i+Wll+S7tuOAgU1DUCDmiJYgQ0xJ44CC')
    $summary = Get-BootstrapTuiSkillOnlySummary -Repo $Repo -Tag $Tag -DestinationRoot $DestinationRoot -Refresh $Refresh
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGwg54q25oCB')
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'QnVuZGxlIFNraWxs'), $summary.BundleSkills.Count) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5pys5py65bey5a6J6KOF'), $summary.InstalledSkills.Count) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+v6IO95paw5aKe'), $summary.NewSkills.Count) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+v5pu05paw5YaF5a65'), (ConvertFrom-BootstrapUtf8Base64String -Value '5a+85YWl5pe255Sx5LiJ5oCB5ZCM5q2l57un57ut5Yik5pat44CC')) -ForegroundColor DarkGray
        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGwg5riF5Y2V') -ForegroundColor Yellow
        Write-Host ('{0,-36} {1,-12} {2}' -f `
            (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGw='), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '57G75Z6L'), `
            (ConvertFrom-BootstrapUtf8Base64String -Value '54q25oCB')) -ForegroundColor DarkGray
        foreach ($skill in $summary.SkillStatus | Sort-Object Name | Select-Object -First 24) {
            $statusText = if (Test-TuiStatusObjectFlag -Entry $skill -PropertyName 'Installed') { ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6J6KOF' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5a6J6KOF' }
            $color = if (Test-TuiStatusObjectFlag -Entry $skill -PropertyName 'Installed') { 'Gray' } else { 'Cyan' }
            Write-Host ('  {0,-34} {1,-12} {2}' -f $skill.Name, $skill.Kind, $statusText) -ForegroundColor $color
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value 'RW50ZXIg5oiWIEIg6L+U5ZueICBRIOmAgOWHug==') -ForegroundColor DarkGray
        Complete-TuiFrame
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'Enter' { return $summary }
            'B' { return $summary }
            'Q' { return 'quit' }
        }
    }
}

function Show-TuiSuiteStatus {
    param(
        [Parameter(Mandatory)]
        [string]$Repo,
        [Parameter(Mandatory)]
        [string]$Tag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$Refresh
    )

    Write-TuiLoading `
        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu254q25oCB') `
        -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6K+75Y+W5aWX5Lu244CBTUNQIOWSjCBDTEkg54q25oCB77yM6K+356iN5YCZLi4u') `
        -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '6K+75Y+W54q25oCB5Y+v6IO96ZyA6KaB5LiL6L295bm26Kej5p6QIHNraWxscy56aXDvvIzor7fnqI3lgJnjgII=')
    $summary = Get-BootstrapTuiSkillBundleSummary -Repo $Repo -Tag $Tag -DestinationRoot $DestinationRoot -Refresh $Refresh
    while ($true) {
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu254q25oCB')
        $installedSkillCount = @($summary.SkillStatus | Where-Object { Test-TuiStatusObjectFlag -Entry $_ -PropertyName 'Installed' }).Count
        $configuredMcpCount = @($summary.McpStatus | Where-Object { Test-TuiStatusObjectFlag -Entry $_ -PropertyName 'Configured' }).Count
        $installedCliCount = @($summary.PrereqStatus | Where-Object { Test-TuiStatusObjectFlag -Entry $_ -PropertyName 'Installed' }).Count
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'UHJvZmlsZSDmlbDph48='), $summary.Profiles.Count) -ForegroundColor Gray
        Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'QnVuZGxlIFNraWxs'), $summary.BundleSkills.Count) -ForegroundColor Gray
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5oC76KeIOiBTa2lsbCB7MH0vezF9IOW3suWuieijhTsgTUNQIHsyfS97M30g5bey6YWN572uOyBDTEkgezR9L3s1fSDlt7Llronoo4U=') -f $installedSkillCount, $summary.SkillStatus.Count, $configuredMcpCount, $summary.McpStatus.Count, $installedCliCount, $summary.PrereqStatus.Count) -ForegroundColor Gray
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value 'TUNQ77yaezB977yb5bey6YWN572u77yaezF9') -f $summary.McpStatus.Count, $configuredMcpCount) -ForegroundColor Gray
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value 'Q0xJ77yaezB977yb5bey5a6J6KOF77yaezF9') -f $summary.PrereqStatus.Count, $installedCliCount) -ForegroundColor Gray
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '6L+Z6YeM5bGV56S655qE5piv5aWX5Lu2IFByb2ZpbGXjgIFNQ1Ag6YWN572u5ZKMIENMSSDmo4DmtYvnirbmgIHjgII=') -ForegroundColor DarkGray
        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5aWX5Lu25riF5Y2V') -ForegroundColor Yellow
        if ($summary.Profiles.Count -eq 0) {
            Write-Host ('  {0}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5Y+R546wIFByb2ZpbGXvvIzku43lj6/lronoo4Xlhajpg6ggU2tpbGzjgII=')) -ForegroundColor DarkGray
        }
        else {
            foreach ($profileEntry in $summary.Profiles | Select-Object -First 12) {
                Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value 'ICAtIHswfe+8iFNraWxsIHsxfe+8m01DUCB7Mn3vvJtDTEkgezN977yJ') -f $profileEntry.Name, @($profileEntry.Skills).Count, @($profileEntry.Mcp).Count, @($profileEntry.Prereqs).Count) -ForegroundColor Gray
            }
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value 'TUNQIOeKtuaAge+8iOWJjSAxMiDkuKrvvIk=') -ForegroundColor Yellow
        foreach ($mcp in $summary.McpStatus | Select-Object -First 12) {
            $targetText = if (@($mcp.Targets).Count -gt 0) { @($mcp.Targets) -join ', ' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YWN572u' }
            Write-Host ('  - {0}: {1}' -f $mcp.Name, $targetText) -ForegroundColor Gray
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value 'Q0xJIOeKtuaAge+8iOWJjSAxMiDkuKrvvIk=') -ForegroundColor Yellow
        foreach ($cli in $summary.PrereqStatus | Select-Object -First 12) {
            $statusText = if (Test-TuiStatusObjectFlag -Entry $cli -PropertyName 'Installed') { ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6J6KOF' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5qOA5rWL5Yiw' }
            Write-Host ('  - {0}: {1}' -f $cli.Name, $statusText) -ForegroundColor Gray
        }

        Write-Host ''
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value 'RW50ZXIg5oiWIEIg6L+U5ZueICBRIOmAgOWHug==') -ForegroundColor DarkGray
        Complete-TuiFrame
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'Enter' { return $summary }
            'B' { return $summary }
            'Q' { return 'quit' }
        }
    }
}

function Get-TuiWorkbenchOptions {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$State
    )

    $options = New-Object System.Collections.Generic.List[object]
    foreach ($option in @($State.BaseOptions)) {
        $options.Add($option)
    }
    if ($State.SkipApps) {
        $options.Add((New-TuiOption -Key 'skipapps' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+H6L2v5Lu25a6J6KOF') -SwitchName 'SkipApps' -Enabled $true))
    }
    if ($State.SkipSkills) {
        $options.Add((New-TuiOption -Key 'skipskills' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxsIOWvvOWFpQ==') -SwitchName 'SkipSkills' -Enabled $true))
    }
    elseif ($State.AllSkills) {
        $options.Add((New-TuiOption -Key 'allskills' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5YWo6YOoIFNraWxs') -SwitchName 'AllSkills' -Enabled $true))
    }
    elseif ($State.AllSuites) {
        $options.Add((New-TuiOption -Key 'allsuites' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu2') -SwitchName 'AllSuites' -Enabled $true))
    }

    return $options.ToArray()
}

function Get-TuiWorkbenchSummaryText {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$State
    )

    $softwareText = if ($State.SkipApps) {
        ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup6L2v5Lu2'
    }
    else {
        $State.AppLabel
    }
    $skillText = if ($State.SkipSkills) {
        ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oupIFNraWxs'
    }
    elseif ($State.AllSkills) {
        ConvertFrom-BootstrapUtf8Base64String -Value '5YWo6YOoIFNraWxs'
    }
    elseif ($State.AllSuites) {
        ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu2'
    }
    elseif (@($State.SkillProfiles).Count -gt 0) {
        (ConvertFrom-BootstrapUtf8Base64String -Value 'UHJvZmlsZTogezB9') -f ($State.SkillProfiles -join ', ')
    }
    elseif ((@($State.SkillNames).Count + @($State.McpNames).Count + @($State.CliNames).Count) -gt 0) {
        (ConvertFrom-BootstrapUtf8Base64String -Value '5Y2V6aG577yaU2tpbGwgezB977ybTUNQIHsxfe+8m0NMSSB7Mn0=') -f @($State.SkillNames).Count, @($State.McpNames).Count, @($State.CliNames).Count
    }
    else {
        ConvertFrom-BootstrapUtf8Base64String -Value '5peg'
    }
    $scenarioText = if ($State.SkipSkills) {
        ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oupIFNraWxs'
    }
    else {
        switch ($State.SkillsManagerScenarioMode) {
            'default' { ConvertFrom-BootstrapUtf8Base64String -Value '5YaZ5YWl6buY6K6k5Zy65pmv' }
            'custom' { (ConvertFrom-BootstrapUtf8Base64String -Value '5YaZ5YWl6Ieq5a6a5LmJ5Zy65pmv77yaezB9') -f $State.SkillsManagerScenarioName }
            'skip' { ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxscyBNYW5hZ2VyIOWcuuaZr+azqOWGjA==' }
            default { ConvertFrom-BootstrapUtf8Base64String -Value '5ZG95Luk5qih5byP6buY6K6k' }
        }
    }

    return [pscustomobject]@{
        Software = $softwareText
        Skill    = $skillText
        Scenario = $scenarioText
    }
}

function Show-TuiWorkbenchMenu {
    param(
        [Parameter(Mandatory)]
        [pscustomobject]$State
    )

    $hasRunnableSelection = -not ($State.SkipApps -and $State.SkipSkills)
    $actions = @()
    if ($hasRunnableSelection) {
        $actions += New-TuiWorkbenchAction -Action 'review' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5byA5aeL5omn6KGM') -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJ5b2T5YmN6YCJ5oup55u05o6l5byA5aeL5omn6KGM77yb5aaC6ZyA6LCD5pW06K+36L+U5Zue5a+55bqU6aG16Z2i44CC')
    }
    $actions += @(
        New-TuiWorkbenchAction -Action 'software' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsOi9r+S7tg==') -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5YWI5qOA5p+l5pys5py654q25oCB77yM5YaN6YCJ5oup5pys5qyh6KaB5a6J6KOF5oiW5pu05paw55qE6L2v5Lu277yb6buY6K6k5YWo6YCJ5bu66K6u6aG577yM5Y+v55So56m65qC85Y676Zmk44CC')
        New-TuiWorkbenchAction -Action 'skill-install' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsOWll+S7tg==') -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5YWI6K+75Y+W5aWX5Lu254q25oCB77yM5YaN6YCJ5oup5pys5qyh6KaB5a6J6KOF5oiW5pu05paw55qE5aWX5Lu277yb5pSv5oyB5YWo6YOoIFNraWxs44CB5omA5pyJ5aWX5Lu25oiW5aSa5LiqIFByb2ZpbGXjgII=')
        New-TuiWorkbenchAction -Action 'skill-component-install' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsCBTa2lsbA==') -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5YWI6K+75Y+WIFNraWxsIOeKtuaAge+8jOWGjemAieaLqeacrOasoeimgeWuieijheaIluabtOaWsOeahCBTa2lsbO+8m+aUr+aMgSBidW5kbGVkIC8gZXh0ZXJuYWwgU2tpbGzjgII=')
        New-TuiWorkbenchAction -Action 'mcp-component-install' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsCBNQ1A=') -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5YWI6K+75Y+WIE1DUCDnirbmgIHvvIzlho3pgInmi6nmnKzmrKHopoHlronoo4XmiJbmm7TmlrDnmoQgTUNQ77yb5Lya6Ieq5Yqo5aSE55CG5YW2IENMSSDliY3nva7kvp3otZbjgII=')
        New-TuiWorkbenchAction -Action 'cli-component-install' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsCBDTEk=') -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5YWI6K+75Y+WIENMSSDnirbmgIHvvIzlho3pgInmi6nmnKzmrKHopoHlronoo4XmiJbmm7TmlrDnmoQgQ0xJIC8gcnVudGltZSDliY3nva7kvp3otZbjgII=')
        New-TuiWorkbenchAction -Action 'back' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6L+U5Zue') -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5Zue5Yiw6L+Q6KGM5qih5byP6YCJ5oup44CC')
    )

    $index = 0
    while ($true) {
        $summary = Get-TuiWorkbenchSummaryText -State $State
        Write-TuiHeader -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6Ieq5a6a5LmJ5bel5L2c5Y+w')

        Write-TuiSection `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+v5omn6KGM5Yqo5L2c') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '6YCJ5oup5LiL5LiA5q2l6KaB5qOA5p+l44CB6YCJ5oup5oiW5omn6KGM55qE5pON5L2c44CC')
        for ($i = 0; $i -lt $actions.Count; $i++) {
            $action = $actions[$i]
            $cursor = if ($i -eq $index) { '>' } else { ' ' }
            $color = if ($i -eq $index) { 'Cyan' } else { 'Gray' }
            Write-Host ('{0} {1}' -f $cursor, $action.Label) -ForegroundColor $color
        }

        if ($hasRunnableSelection) {
            Write-TuiSection `
                -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5b2T5YmN6YCJ5oup') `
                -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '6L+Z6YeM5pi+56S65bey6YCJ5oup55qE6L2v5Lu244CBU2tpbGwg5ZKM5Zy65pmv44CC')
            Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '6L2v5Lu2'), $summary.Software) -ForegroundColor DarkGray
            Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGw='), $summary.Skill) -ForegroundColor DarkGray
            Write-Host ('{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5Zy65pmv5rOo5YaM'), $summary.Scenario) -ForegroundColor DarkGray
        }

        Write-Host ''
        Write-Host ((ConvertFrom-BootstrapUtf8Base64String -Value '5b2T5YmN6aG577yaezB9') -f $actions[$index].Label) -ForegroundColor DarkCyan
        Write-Host ('  {0}' -f $actions[$index].Detail) -ForegroundColor DarkGray

        Write-TuiSection `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5pON5L2c5o+Q56S6') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5L2/55So5pa55ZCR6ZSu56e75Yqo77yMRW50ZXIg56Gu6K6k44CC')
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '4oaRL+KGkyDnp7vliqggIEVudGVyIOmAieaLqSAgQiDov5Tlm54gIFEg6YCA5Ye6') -ForegroundColor DarkGray
        Complete-TuiFrame
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'UpArrow' { if ($index -gt 0) { $index-- } }
            'DownArrow' { if ($index -lt ($actions.Count - 1)) { $index++ } }
            'Enter' { return $actions[$index].Action }
            'B' { return 'back' }
            'Q' { return 'quit' }
        }
    }
}

function Invoke-BootstrapTuiWorkbench {
    param(
        [Parameter(Mandatory)]
        [object[]]$Apps,
        [object[]]$SkillProfiles = @(),
        [object[]]$InitialOptions = @(),
        [Parameter(Mandatory)]
        [string]$BootstrapAssetsRepo,
        [Parameter(Mandatory)]
        [string]$BootstrapAssetsTag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$RefreshSkillBundle,
        [string]$InitialSkillsManagerScenarioMode = 'skip',
        [string]$InitialSkillsManagerScenarioName
    )

    $availableSkillProfiles = @($SkillProfiles)
    $baseOptions = @($InitialOptions | Where-Object { $_.SwitchName -notin @('SkipApps', 'SkipSkills', 'AllSkills', 'AllSuites') })
    $state = [pscustomobject]@{
        AppKeys                   = @()
        AppLabel                  = ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup'
        SkipApps                  = $true
        SkipSkills                = $true
        AllSkills                 = $false
        AllSuites                 = $false
        SkillProfiles             = @()
        SkillNames                = @()
        McpNames                  = @()
        CliNames                  = @()
        BundleSkillCount          = 0
        RegistrySkillEntries      = @()
        SkillStatus               = @()
        RegistryMcpEntries        = @()
        RegistryPrereqEntries     = @()
        AvailableSkillProfiles    = @($availableSkillProfiles)
        SkillRegistryLoaded       = $false
        McpRegistryLoaded         = $false
        PrereqRegistryLoaded      = $false
        ComponentRegistryLoaded   = $false
        SkillsManagerScenarioMode = if ([string]::IsNullOrWhiteSpace($InitialSkillsManagerScenarioMode) -or $InitialSkillsManagerScenarioMode -eq 'prompt') { 'skip' } else { $InitialSkillsManagerScenarioMode }
        SkillsManagerScenarioName = $InitialSkillsManagerScenarioName
        BaseOptions               = $baseOptions
    }

    function Update-TuiSkillStateFromSummary {
        param(
            [Parameter(Mandatory)]
            [object]$Summary,
            [switch]$UpdateSkills,
            [switch]$UpdateMcp,
            [switch]$UpdatePrereqs,
            [switch]$ComponentStatus
        )

        $state.AvailableSkillProfiles = @($Summary.Profiles)
        $state.BundleSkillCount = @($Summary.BundleSkills).Count
        if ($UpdateSkills -or $ComponentStatus) {
            $state.SkillStatus = @($Summary.SkillStatus)
            if ($state.SkillStatus.Count -gt 0) {
                $state.RegistrySkillEntries = @($state.SkillStatus | ForEach-Object { [pscustomobject]@{ Name = $_.Name; Section = $_.Kind } })
            }
            else {
                $state.RegistrySkillEntries = @($Summary.RegistrySkills)
            }
            $state.SkillRegistryLoaded = $true
        }
        elseif (@($state.RegistrySkillEntries).Count -eq 0) {
            $state.RegistrySkillEntries = @($Summary.RegistrySkills)
        }
        if ($UpdateMcp -or $ComponentStatus) {
            $state.RegistryMcpEntries = @($Summary.McpStatus)
            $state.McpRegistryLoaded = $true
        }
        if ($UpdatePrereqs -or $ComponentStatus) {
            $state.RegistryPrereqEntries = @($Summary.PrereqStatus)
            $state.PrereqRegistryLoaded = $true
        }
        if ($ComponentStatus) {
            $state.ComponentRegistryLoaded = $true
        }
    }

    function Test-TuiStatusCacheReady {
        param(
            [object[]]$Entries = @(),
            [Parameter(Mandatory)]
            [string]$StateProperty
        )

        $items = @($Entries)
        if ($items.Count -eq 0) {
            return $true
        }

        return @($items | Where-Object { $null -ne $_ -and $_.PSObject.Properties[$StateProperty] }).Count -eq $items.Count
    }

    function Ensure-TuiSkillRegistry {
        param([switch]$Force)

        $hasSkillStatus = @($state.SkillStatus).Count -gt 0 -and (Test-TuiStatusCacheReady -Entries @($state.SkillStatus) -StateProperty 'Installed')
        if ((-not $Force) -and $state.SkillRegistryLoaded -and $hasSkillStatus) {
            return
        }

        Write-TuiLoading `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGwgQnVuZGxlIOWHhuWkhw==') `
            -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6K+75Y+WIFNraWxsIGJ1bmRsZSDlkozmnKzmnLogU2tpbGwg54q25oCB77yM6K+356iN5YCZLi4u') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+q6Kej5p6QIFNraWxsIOa4heWNleS4juacrOacuuWuieijheeKtuaAge+8jOS4jeajgOa1i+Wll+S7tuOAgU1DUCDmiJYgQ0xJ44CC')
        $skillSummary = Get-BootstrapTuiSkillOnlySummary -Repo $BootstrapAssetsRepo -Tag $BootstrapAssetsTag -DestinationRoot $DestinationRoot -Refresh $RefreshSkillBundle
        Update-TuiSkillStateFromSummary -Summary $skillSummary -UpdateSkills
    }

    function Ensure-TuiSuiteRegistry {
        param([switch]$Force)

        $hasSkillStatus = @($state.SkillStatus).Count -gt 0 -and (Test-TuiStatusCacheReady -Entries @($state.SkillStatus) -StateProperty 'Installed')
        $hasMcpStatus = Test-TuiStatusCacheReady -Entries @($state.RegistryMcpEntries) -StateProperty 'Configured'
        $hasPrereqStatus = Test-TuiStatusCacheReady -Entries @($state.RegistryPrereqEntries) -StateProperty 'Installed'
        if ((-not $Force) -and $state.ComponentRegistryLoaded -and $hasSkillStatus -and $hasMcpStatus -and $hasPrereqStatus) {
            return
        }

        Write-TuiLoading `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5aWX5Lu244CBTUNQIC8gQ0xJIOeKtuaAgQ==') `
            -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6K+75Y+W5aWX5Lu244CBTUNQIOWSjCBDTEkg54q25oCB77yM6K+356iN5YCZLi4u') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '6K+75Y+W54q25oCB5Y+v6IO96ZyA6KaB5LiL6L295bm26Kej5p6QIHNraWxscy56aXDvvJvmnKzova7oh6rlrprkuYnmqKHlvI/kvJrlpI3nlKjor6Xnu5PmnpzjgII=')
        $skillSummary = Get-BootstrapTuiSkillBundleSummary -Repo $BootstrapAssetsRepo -Tag $BootstrapAssetsTag -DestinationRoot $DestinationRoot -Refresh $RefreshSkillBundle
        Update-TuiSkillStateFromSummary -Summary $skillSummary -ComponentStatus
    }

    function Ensure-TuiMcpRegistry {
        param([switch]$Force)

        $hasMcpStatus = Test-TuiStatusCacheReady -Entries @($state.RegistryMcpEntries) -StateProperty 'Configured'
        if ((-not $Force) -and $state.McpRegistryLoaded -and $hasMcpStatus) {
            return
        }

        Write-TuiLoading `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value 'TUNQIOeKtuaAgQ==') `
            -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6K+75Y+WIE1DUCDnirbmgIHvvIzor7fnqI3lgJnjgII=') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+q5qOA5p+lIE1DUCDphY3nva7nirbmgIHvvIzkuI3mo4DmtYsgU2tpbGwg5oiWIENMSeOAgg==')
        $mcpSummary = Get-BootstrapTuiMcpOnlySummary -Repo $BootstrapAssetsRepo -Tag $BootstrapAssetsTag -DestinationRoot $DestinationRoot -Refresh $RefreshSkillBundle
        Update-TuiSkillStateFromSummary -Summary $mcpSummary -UpdateMcp
    }

    function Ensure-TuiPrereqRegistry {
        param([switch]$Force)

        $hasPrereqStatus = Test-TuiStatusCacheReady -Entries @($state.RegistryPrereqEntries) -StateProperty 'Installed'
        if ((-not $Force) -and $state.PrereqRegistryLoaded -and $hasPrereqStatus) {
            return
        }

        Write-TuiLoading `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value 'Q0xJIOeKtuaAgQ==') `
            -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5q2j5Zyo6K+75Y+WIENMSSDnirbmgIHvvIzor7fnqI3lgJnjgII=') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5Y+q5qOA5p+lIENMSSDliY3nva7kvp3otZbnirbmgIHvvIzkuI3mo4DmtYsgU2tpbGwg5oiWIE1DUOOAgg==')
        $cliSummary = Get-BootstrapTuiCliOnlySummary -Repo $BootstrapAssetsRepo -Tag $BootstrapAssetsTag -DestinationRoot $DestinationRoot -Refresh $RefreshSkillBundle
        Update-TuiSkillStateFromSummary -Summary $cliSummary -UpdatePrereqs
    }

    function Get-TuiInstallUpdateStatusText {
        param(
            [Parameter(Mandatory)]
            [object]$Entry,
            [Parameter(Mandatory)]
            [string]$StateProperty,
            [Parameter(Mandatory)]
            [string]$MissingText,
            [Parameter(Mandatory)]
            [string]$UnknownText
        )

        $isReady = Test-TuiObjectFlag -Entry $Entry -PropertyName $StateProperty
        if (-not $isReady) {
            return $MissingText
        }
        if (Test-TuiObjectFlag -Entry $Entry -PropertyName 'UpdateAvailable') {
            return ConvertFrom-BootstrapUtf8Base64String -Value '6ZyA5pu05paw'
        }
        if ($Entry.PSObject.Properties['UpdateKnown'] -and -not (Test-TuiObjectFlag -Entry $Entry -PropertyName 'UpdateKnown')) {
            return $UnknownText
        }
        return ConvertFrom-BootstrapUtf8Base64String -Value '5bey5piv5pyA5paw'
    }

    function Test-TuiObjectFlag {
        param(
            [AllowNull()]
            [object]$Entry,
            [Parameter(Mandatory)]
            [string]$PropertyName
        )

        if ($null -eq $Entry -or -not $Entry.PSObject.Properties[$PropertyName]) {
            return $false
        }

        return [bool]$Entry.$PropertyName
    }

    while ($true) {
        $action = Show-TuiWorkbenchMenu -State $state
        switch ($action) {
            'software' {
                $selection = Show-TuiSoftwareActionSelection -Apps $Apps
                if ($selection -eq 'quit') { return $null }
                if ($null -ne $selection) {
                    $state.AppKeys = @($selection.AppKeys)
                    $state.AppLabel = $selection.Label
                    $state.SkipApps = $false
                }
            }
            'skill-install' {
                try {
                    Ensure-TuiSuiteRegistry -Force
                    $skillSelection = Show-TuiSkillProfileSelection -Profiles @($state.AvailableSkillProfiles) -BundleSkillCount $state.BundleSkillCount -RegistrySkillCount (@($state.RegistrySkillEntries).Count) -InstalledSkillCount (@($state.SkillStatus | Where-Object { Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed' }).Count) -NewSkillCount (@($state.SkillStatus | Where-Object { -not (Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed') }).Count) -McpCount (@($state.RegistryMcpEntries).Count) -ConfiguredMcpCount (@($state.RegistryMcpEntries | Where-Object { Test-TuiObjectFlag -Entry $_ -PropertyName 'Configured' }).Count) -PrereqCount (@($state.RegistryPrereqEntries).Count) -InstalledPrereqCount (@($state.RegistryPrereqEntries | Where-Object { Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed' }).Count) -SkillStatus @($state.SkillStatus) -McpStatus @($state.RegistryMcpEntries) -PrereqStatus @($state.RegistryPrereqEntries)
                }
                catch {
                    Show-TuiError `
                        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6ZSZ6K+v') `
                        -Message (ConvertFrom-BootstrapUtf8Base64String -Value '6K+75Y+W5aWX5Lu254q25oCB5aSx6LSl') `
                        -Detail $_.Exception.Message
                    continue
                }
                if ($skillSelection -eq 'quit') { return $null }
                if ($null -ne $skillSelection) {
                    if ($skillSelection.SkipSkills) {
                        $state.SkipSkills = $true
                        $state.AllSkills = $false
                        $state.AllSuites = $false
                        $state.SkillProfiles = @()
                        $state.SkillNames = @()
                        $state.McpNames = @()
                        $state.CliNames = @()
                        continue
                    }

                    $scenarioSelection = Show-TuiSkillsManagerScenarioSelection -InitialMode $state.SkillsManagerScenarioMode -InitialName $state.SkillsManagerScenarioName
                    if ($scenarioSelection -eq 'quit') { return $null }
                    if ($null -eq $scenarioSelection) { continue }

                    $state.SkipSkills = $false
                    $state.AllSkills = [bool]$skillSelection.AllSkills
                    $state.AllSuites = [bool]$skillSelection.AllSuites
                    $state.SkillProfiles = @($skillSelection.SkillProfiles)
                    $state.SkillNames = @()
                    $state.McpNames = @()
                    $state.CliNames = @()
                    $state.SkillsManagerScenarioMode = $scenarioSelection.Mode
                    $state.SkillsManagerScenarioName = $scenarioSelection.Name
                }
            }
            'skill-component-install' {
                try {
                    Ensure-TuiSkillRegistry -Force
                    $installedSkillCount = @($state.SkillStatus | Where-Object { Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed' }).Count
                    $missingSkillCount = @($state.SkillStatus | Where-Object { -not (Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed') }).Count
                    $updateSkillCount = @($state.SkillStatus | Where-Object { (Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed') -and (Test-TuiObjectFlag -Entry $_ -PropertyName 'UpdateAvailable') }).Count
                    $unknownSkillUpdateCount = @($state.SkillStatus | Where-Object { (Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed') -and $_.PSObject.Properties['UpdateKnown'] -and -not (Test-TuiObjectFlag -Entry $_ -PropertyName 'UpdateKnown') }).Count
                    $bundleSkillCount = @($state.SkillStatus | Where-Object { $_.Kind -eq 'bundle' }).Count
                    $externalSkillCount = @($state.SkillStatus | Where-Object { $_.Kind -eq 'external' }).Count
                    $skillSummaryLines = @(
                        '{0}: {1} {2}; {3} {4}; {5} {6}; {7} {8}; {9} {10}; bundle {11}; external {12}' -f `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pys5py654q25oCB5oC76KeI'), `
                        (ConvertFrom-BootstrapUtf8Base64String -Value 'U2tpbGwg5oC75pWw'), @($state.SkillStatus).Count, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6J6KOF'), $installedSkillCount, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5a6J6KOF'), $missingSkillCount, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '6ZyA5pu05paw'), $updateSkillCount, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pu05paw5pyq55+l'), $unknownSkillUpdateCount, `
                            $bundleSkillCount, $externalSkillCount
                    )
                    $skillEntries = @($state.SkillStatus | ForEach-Object {
                            $entry = $_
                            $statusText = Get-TuiInstallUpdateStatusText -Entry $entry -StateProperty 'Installed' -MissingText (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5a6J6KOF') -UnknownText (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6J6KOF77yb5pu05paw5pyq55+l')
                            [pscustomobject]@{ Name = $entry.Name; Status = $statusText; Description = [string]$entry.Kind }
                        })
                    $selection = Show-TuiComponentSelection -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsCBTa2lsbA==') -TypeName 'Skill' -Entries $skillEntries -SummaryLines $skillSummaryLines
                }
                catch {
                    Show-TuiError `
                        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6ZSZ6K+v') `
                        -Message (ConvertFrom-BootstrapUtf8Base64String -Value '6K+75Y+WIFNraWxsIOeKtuaAgeWksei0pQ==') `
                        -Detail $_.Exception.Message
                    continue
                }
                if ($selection -eq 'quit') { return $null }
                if ($null -ne $selection) {
                    $scenarioSelection = Show-TuiSkillsManagerScenarioSelection -InitialMode $state.SkillsManagerScenarioMode -InitialName $state.SkillsManagerScenarioName
                    if ($scenarioSelection -eq 'quit') { return $null }
                    if ($null -eq $scenarioSelection) { continue }
                    $state.AppKeys = @()
                    $state.AppLabel = ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup'
                    $state.SkipApps = $true
                    $state.SkipSkills = $false
                    $state.AllSkills = $false
                    $state.AllSuites = $false
                    $state.SkillProfiles = @()
                    $state.SkillNames = @($selection)
                    $state.McpNames = @()
                    $state.CliNames = @()
                    $state.SkillsManagerScenarioMode = $scenarioSelection.Mode
                    $state.SkillsManagerScenarioName = $scenarioSelection.Name
                }
            }
            'mcp-component-install' {
                try {
                    Ensure-TuiMcpRegistry -Force
                    $configuredMcpCount = @($state.RegistryMcpEntries | Where-Object { Test-TuiObjectFlag -Entry $_ -PropertyName 'Configured' }).Count
                    $missingMcpCount = @($state.RegistryMcpEntries | Where-Object { -not (Test-TuiObjectFlag -Entry $_ -PropertyName 'Configured') }).Count
                    $mcpSummaryLines = @(
                        '{0}: {1} {2}; {3} {4}; {5} {6}' -f `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pys5py654q25oCB5oC76KeI'), `
                        (ConvertFrom-BootstrapUtf8Base64String -Value 'TUNQIOaAu+aVsA=='), @($state.RegistryMcpEntries).Count, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YWN572u'), $configuredMcpCount, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YWN572u'), $missingMcpCount
                    )
                    $mcpEntries = @($state.RegistryMcpEntries | ForEach-Object {
                            $entry = $_
                            $statusText = if (Test-TuiObjectFlag -Entry $entry -PropertyName 'Configured') {
                                $targetsText = if (@($entry.Targets).Count -gt 0) { @($entry.Targets) -join ', ' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YWN572u' }
                                '{0}: {1}' -f (ConvertFrom-BootstrapUtf8Base64String -Value '5bey6YWN572u'), $targetsText
                            }
                            else {
                                ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YWN572u'
                            }
                            [pscustomobject]@{ Name = $entry.Name; Status = $statusText; Description = $statusText }
                        })
                    $selection = Show-TuiComponentSelection -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsCBNQ1A=') -TypeName 'MCP' -Entries $mcpEntries -SummaryLines $mcpSummaryLines
                    if ($selection -eq 'quit') { return $null }
                    if ($null -ne $selection) {
                        $state.AppKeys = @()
                        $state.AppLabel = ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup'
                        $state.SkipApps = $true
                        $state.SkipSkills = $false
                        $state.AllSkills = $false
                        $state.AllSuites = $false
                        $state.SkillProfiles = @()
                        $state.SkillNames = @()
                        $state.McpNames = @($selection)
                        $state.CliNames = @()
                        $state.SkillsManagerScenarioMode = 'skip'
                        $state.SkillsManagerScenarioName = ''
                    }
                }
                catch {
                    Show-TuiError `
                        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6ZSZ6K+v') `
                        -Message (ConvertFrom-BootstrapUtf8Base64String -Value '6K+75Y+WIE1DUCDnirbmgIHlpLHotKU=') `
                        -Detail $_.Exception.Message
                    continue
                }
            }
            'cli-component-install' {
                try {
                    Ensure-TuiPrereqRegistry -Force
                    $installedCliCount = @($state.RegistryPrereqEntries | Where-Object { Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed' }).Count
                    $missingCliCount = @($state.RegistryPrereqEntries | Where-Object { -not (Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed') }).Count
                    $unknownCliUpdateCount = @($state.RegistryPrereqEntries | Where-Object { (Test-TuiObjectFlag -Entry $_ -PropertyName 'Installed') -and $_.PSObject.Properties['UpdateKnown'] -and -not (Test-TuiObjectFlag -Entry $_ -PropertyName 'UpdateKnown') }).Count
                    $cliSummaryLines = @(
                        '{0}: {1} {2}; {3} {4}; {5} {6}; {7} {8}' -f `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pys5py654q25oCB5oC76KeI'), `
                        (ConvertFrom-BootstrapUtf8Base64String -Value 'Q0xJIOaAu+aVsA=='), @($state.RegistryPrereqEntries).Count, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5qOA5rWL5Yiw'), $installedCliCount, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5qOA5rWL5Yiw'), $missingCliCount, `
                        (ConvertFrom-BootstrapUtf8Base64String -Value '5pu05paw5pyq55+l'), $unknownCliUpdateCount
                    )
                    $cliEntries = @($state.RegistryPrereqEntries | ForEach-Object {
                            $entry = $_
                            $statusText = Get-TuiInstallUpdateStatusText -Entry $entry -StateProperty 'Installed' -MissingText (ConvertFrom-BootstrapUtf8Base64String -Value '5pyq5qOA5rWL5Yiw') -UnknownText (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6J6KOF77yb5pu05paw5pyq55+l')
                            [pscustomobject]@{ Name = $entry.Name; Status = $statusText; Description = ('{0}; {1}' -f $entry.Kind, $statusText) }
                        })
                    $selection = Show-TuiComponentSelection -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFL+abtOaWsCBDTEk=') -TypeName 'CLI' -Entries $cliEntries -SummaryLines $cliSummaryLines
                }
                catch {
                    Show-TuiError `
                        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '6ZSZ6K+v') `
                        -Message (ConvertFrom-BootstrapUtf8Base64String -Value '6K+75Y+WIENMSSDnirbmgIHlpLHotKU=') `
                        -Detail $_.Exception.Message
                    continue
                }
                if ($selection -eq 'quit') { return $null }
                if ($null -ne $selection) {
                    $state.AppKeys = @()
                    $state.AppLabel = ConvertFrom-BootstrapUtf8Base64String -Value '5pyq6YCJ5oup'
                    $state.SkipApps = $true
                    $state.SkipSkills = $false
                    $state.AllSkills = $false
                    $state.AllSuites = $false
                    $state.SkillProfiles = @()
                    $state.SkillNames = @()
                    $state.McpNames = @()
                    $state.CliNames = @($selection)
                    $state.SkillsManagerScenarioMode = 'skip'
                    $state.SkillsManagerScenarioName = ''
                }
            }
            'review' {
                if ($state.SkipApps -and $state.SkipSkills) {
                    Write-Host ''
                    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5bCa5pyq6YCJ5oup5Lu75L2V5omn6KGM5Yqo5L2c44CC6K+35YWI6YCJ5oup6L2v5Lu25a6J6KOF5oiWIFNraWxsIOWuieijheOAgg==') -ForegroundColor Yellow
                    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5oyJ5Lu75oSP6ZSu6L+U5ZueLi4u') -ForegroundColor DarkGray
                    [void][Console]::ReadKey($true)
                    continue
                }

                $selectedAppKeys = if ($state.SkipApps) { @() } else { @($state.AppKeys) }
                $options = @(Get-TuiWorkbenchOptions -State $state)
                return New-TuiBootstrapResult -Only $selectedAppKeys -Options $options -SkillProfiles @($state.SkillProfiles) -SkillNames @($state.SkillNames) -McpNames @($state.McpNames) -CliNames @($state.CliNames) -SkillsManagerScenarioMode $state.SkillsManagerScenarioMode -SkillsManagerScenarioName $state.SkillsManagerScenarioName
            }
            'back' {
                return 'back'
            }
            'quit' {
                return $null
            }
        }
    }
}

function Invoke-BootstrapTui {
    param(
        [Parameter(Mandatory)]
        [object[]]$Apps,
        [object[]]$SkillProfiles = @(),
        [object[]]$InitialOptions = @(),
        [string[]]$InitialSkillProfiles = @(),
        [string[]]$InitialSkillNames = @(),
        [string[]]$InitialMcpNames = @(),
        [string[]]$InitialCliNames = @(),
        [string]$InitialSkillsManagerScenarioMode = 'prompt',
        [string]$InitialSkillsManagerScenarioName,
        [Parameter(Mandatory)]
        [string]$BootstrapAssetsRepo,
        [Parameter(Mandatory)]
        [string]$BootstrapAssetsTag,
        [Parameter(Mandatory)]
        [string]$DestinationRoot,
        [Parameter(Mandatory)]
        [bool]$RefreshSkillBundle
    )

    $defaultAppKeys = @(Get-SelectedApps -Apps $Apps | ForEach-Object { $_.key })
    $availableSkillProfiles = @($SkillProfiles)

    while ($true) {
        $selectedMode = Show-TuiModeSelection
        if ($null -eq $selectedMode) {
            return $null
        }

        if ($selectedMode -eq 'original') {
            $initialSkipSkills = @($InitialOptions | Where-Object { $_.SwitchName -eq 'SkipSkills' -and $_.Enabled }).Count -gt 0
            $scenarioSelection = $null
            if (-not $initialSkipSkills) {
                $scenarioSelection = Show-TuiSkillsManagerScenarioSelection -InitialMode $InitialSkillsManagerScenarioMode -InitialName $InitialSkillsManagerScenarioName
                if ($scenarioSelection -eq 'quit') {
                    return $null
                }
                if ($null -eq $scenarioSelection) {
                    continue
                }
            }

            $scenarioMode = if ($null -ne $scenarioSelection) { $scenarioSelection.Mode } else { $InitialSkillsManagerScenarioMode }
            $scenarioName = if ($null -ne $scenarioSelection) { $scenarioSelection.Name } else { $InitialSkillsManagerScenarioName }
            return New-TuiBootstrapResult -Only $null -Options $InitialOptions -SkillProfiles $InitialSkillProfiles -SkillNames $InitialSkillNames -McpNames $InitialMcpNames -CliNames $InitialCliNames -SkillsManagerScenarioMode $scenarioMode -SkillsManagerScenarioName $scenarioName -UseDefaultInstall
        }

        if ($selectedMode -eq 'dryrun') {
            $options = @(
                New-TuiOption -Key 'dryrun' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5ryU57uD5qih5byP77yI5LiN55yf5q2j5a6J6KOF77yJ') -SwitchName 'DryRun' -Enabled $true
                New-TuiOption -Key 'skipcc' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIENDIFN3aXRjaCBQcm92aWRlciDlr7zlhaU=') -SwitchName 'SkipCcSwitch' -Enabled $true
                New-TuiOption -Key 'skipskills' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxsIOWvvOWFpQ==') -SwitchName 'SkipSkills' -Enabled $true
                New-TuiOption -Key 'noorphan' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5penIFNraWxsIOebruW9leS4jeabv+aNou+8jOWPqui3s+i/hw==') -SwitchName 'NoReplaceOrphan' -Enabled $true
                New-TuiOption -Key 'skipmanager' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5a+85YWlIFNraWxsIOWQjuS4jeiHquWKqOWQr+WKqCBTa2lsbHMgTWFuYWdlcg==') -SwitchName 'SkipSkillsManagerLaunch' -Enabled $true
            )
            $review = Show-TuiReview `
                -SelectedAppKeys $defaultAppKeys `
                -Options $options `
                -SkillsManagerScenarioMode 'skip' `
                -ModeName (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J5YWo5ryU57uD') `
                -IncludeOnly
            if ($review -eq 'quit') {
                return $null
            }
            if ($null -eq $review) {
                continue
            }

            return New-TuiBootstrapResult -Only $defaultAppKeys -Options $options -SkillsManagerScenarioMode 'skip'
        }

        if ($selectedMode -ne 'workbench') {
            continue
        }

        $workbenchResult = Invoke-BootstrapTuiWorkbench `
            -Apps $Apps `
            -SkillProfiles $availableSkillProfiles `
            -InitialOptions $InitialOptions `
            -BootstrapAssetsRepo $BootstrapAssetsRepo `
            -BootstrapAssetsTag $BootstrapAssetsTag `
            -DestinationRoot $DestinationRoot `
            -RefreshSkillBundle $RefreshSkillBundle `
            -InitialSkillsManagerScenarioMode $InitialSkillsManagerScenarioMode `
            -InitialSkillsManagerScenarioName $InitialSkillsManagerScenarioName
        if ($workbenchResult -eq 'back') {
            continue
        }

        return $workbenchResult
    }
}

function Set-BootstrapBoundSwitchParameter {
    param(
        [Parameter(Mandatory)]
        [hashtable]$BoundParameters,
        [Parameter(Mandatory)]
        [string]$Name,
        [Parameter(Mandatory)]
        [bool]$Present
    )

    if ($Present) {
        $BoundParameters[$Name] = [System.Management.Automation.SwitchParameter]$true
    }
    else {
        [void]$BoundParameters.Remove($Name)
    }
}

function ConvertTo-BootstrapNonEmptyStringArray {
    param(
        [AllowNull()]
        [object]$Value
    )

    return @(
        $Value |
        ForEach-Object {
            if ($null -ne $_) {
                [string]$_
            }
        } |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    )
}

function Start-BootstrapDesktop {
    param([string]$Root, [string]$SourceRoot, [string]$UserHome, [switch]$CheckOnly, [switch]$DryRunOnly, [string]$EntryPath, [string]$NetworkMode = 'auto', [string]$Proxy = '')

    # Older frozen launchers save this script as vibe-bootstrap.ps1.
    # The desktop host consumes a complete source directory with a canonical entry name.
    $canonicalEntry = Join-Path $Root 'bootstrap.ps1'
    if (-not [string]::IsNullOrWhiteSpace($EntryPath) -and [IO.Path]::GetFullPath($EntryPath) -ne [IO.Path]::GetFullPath($canonicalEntry)) {
        Copy-Item -LiteralPath $EntryPath -Destination $canonicalEntry -Force
    }

    Copy-BootstrapDependency -SourceRoot $SourceRoot -DestinationRoot $Root -RelativePath 'scripts/DesktopWorker.ps1' -Refresh:(Test-HttpSourceRoot -SourceRoot $SourceRoot)
    $releaseAsset = 'IndieArkSetup-0.2.4.exe'
    $executable = Join-Path $Root ('desktop\bin\' + $releaseAsset)
    if ((Test-HttpSourceRoot -SourceRoot $SourceRoot) -or -not (Test-Path -LiteralPath $executable)) {
        Copy-BootstrapReleaseAsset -Repo $BootstrapAssetsRepo -Tag $BootstrapAssetsTag -DestinationRoot $Root -RelativePath ('desktop/bin/' + $releaseAsset) -AssetName $releaseAsset -Refresh $true
    }
    $stream = [IO.File]::OpenRead($executable)
    try { if ($stream.ReadByte() -ne 77 -or $stream.ReadByte() -ne 90) { throw 'Invalid desktop executable. Download or rebuild IndieArkSetup.exe.' } }
    finally { $stream.Dispose() }
    if ($CheckOnly) { return ([pscustomobject]@{ Mode='gui'; Executable=$executable; UserHome=$UserHome; RequiresElevation=(-not $DryRunOnly -and -not (Test-IsAdministrator)); DryRunOnly=[bool]$DryRunOnly } | ConvertTo-Json -Compress) }
    $arguments = @('--user-home', ('"{0}"' -f $UserHome), '--source-root', ('"{0}"' -f $Root))
    if (-not [string]::IsNullOrWhiteSpace($NetworkMode) -and $NetworkMode -ne 'auto') { $arguments += @('--network-mode', ('"{0}"' -f $NetworkMode)) }
    $effectiveDesktopProxy = if (-not [string]::IsNullOrWhiteSpace($Proxy)) { $Proxy } else { Get-BootstrapProxyUrl }
    if (-not [string]::IsNullOrWhiteSpace($effectiveDesktopProxy) -and $effectiveDesktopProxy -ne 'none') { $arguments += @('--proxy', ('"{0}"' -f $effectiveDesktopProxy)) }
    if ($DryRunOnly) { $arguments += '--dry-run-only' }
    if ($DryRunOnly -or (Test-IsAdministrator)) { Start-Process -FilePath $executable -ArgumentList $arguments -WindowStyle Normal | Out-Null }
    else { Start-Process -FilePath $executable -ArgumentList $arguments -Verb RunAs -WindowStyle Normal | Out-Null }
}

function Test-BootstrapShouldUseTui {
    param(
        [Parameter(Mandatory)]
        [hashtable]$BoundParameters,
        [switch]$TuiSwitch
    )

    if ($BoundParameters.ContainsKey('BootstrapTuiResolved')) {
        return $false
    }

    if ($TuiSwitch.IsPresent) {
        return $true
    }

    $ignoredParameters = @(
        'PauseOnExit',
        'KeepShellOpen',
        'UserHomeOverride',
        'BootstrapSourceRoot',
        'BootstrapAssetsRepo',
        'BootstrapAssetsTag',
        'NetworkMode',
        'Proxy',
        'RefreshBootstrapDependencies'
    )

    foreach ($name in $BoundParameters.Keys) {
        if ($name -eq 'Tui' -or ($ignoredParameters -contains $name)) {
            continue
        }

        return $false
    }

    return $true
}

$root = Split-Path -Parent $MyInvocation.MyCommand.Path

if ([string]::IsNullOrWhiteSpace($BootstrapSourceRoot)) {
    $localCommonModulePath = Join-Path $root 'modules\common.psm1'
    $localDependenciesReady = (Test-Path -LiteralPath $localCommonModulePath) -and (Test-Path -LiteralPath (Join-Path $root 'manifest\apps.json'))
    $localCommonModuleReady = Test-BootstrapCommonModuleTuiProgressSupport -Path $localCommonModulePath
    if ($localDependenciesReady -and $localCommonModuleReady) {
        $BootstrapSourceRoot = $root
    }
    else {
        $BootstrapSourceRoot = 'https://raw.githubusercontent.com/indieark/vibe-coding-setup/main'
    }
}

$bootstrapDependencies = @(
    'modules/common.psm1',
    'manifest/apps.json'
)

$bootstrapDependenciesRefresh = $RefreshBootstrapDependencies.IsPresent -or (Test-HttpSourceRoot -SourceRoot $BootstrapSourceRoot)
$bootstrapCommonModulePath = Join-Path $root 'modules\common.psm1'
if ((-not $bootstrapDependenciesRefresh) -and (-not (Test-BootstrapCommonModuleTuiProgressSupport -Path $bootstrapCommonModulePath))) {
    $bootstrapDependenciesRefresh = $true
}

$shouldUseTui = Test-BootstrapShouldUseTui -BoundParameters $PSBoundParameters -TuiSwitch:$Tui
$bootstrapDependencyTitle = if ($shouldUseTui) {
    ConvertFrom-BootstrapUtf8Base64String -Value '6I635Y+W5L6d6LWW'
}
else {
    ConvertFrom-BootstrapUtf8Base64String -Value '5q2l6aqk5LiA77ya6I635Y+W5L6d6LWW'
}

Write-BootstrapSection `
    -Title $bootstrapDependencyTitle `
    -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5ZCM5q2l5ZCv5Yqo6ISa5pys44CB5qih5Z2X44CB5bqU55So5riF5Y2V5ZKM5pys5Zyw6LWE5Lqn44CC')
Sync-BootstrapDependencies `
    -SourceRoot $BootstrapSourceRoot `
    -DestinationRoot $root `
    -Dependencies $bootstrapDependencies `
    -Refresh:$bootstrapDependenciesRefresh

Import-Module (Join-Path $root 'modules\common.psm1') -Force

$effectiveUserHome = Get-OriginalUserHomeDirectory
if (-not [string]::IsNullOrWhiteSpace($effectiveUserHome)) {
    $env:VIBE_CODING_USER_HOME = $effectiveUserHome
}

$manifestPath = Join-Path $root 'manifest\apps.json'
$manifest = Get-AppManifest -ManifestPath $manifestPath
$skillBundlePath = Join-Path $root 'downloads\skills.zip'

if ($Gui -and $Tui) { throw 'Choose either -Gui or -Tui.' }
if ($Gui -or $GuiCheck -or ($shouldUseTui -and -not $Tui)) {
    $desktopParams = @{
        Root       = $root
        SourceRoot = $BootstrapSourceRoot
        UserHome   = $effectiveUserHome
        CheckOnly  = $GuiCheck
        DryRunOnly = $DryRun
        EntryPath  = $PSCommandPath
    }
    $desktopCmd = Get-Command -Name 'Start-BootstrapDesktop' -ErrorAction SilentlyContinue
    if ($null -ne $desktopCmd -and $desktopCmd.Parameters.ContainsKey('NetworkMode')) {
        $desktopParams.NetworkMode = $NetworkMode
        $desktopParams.Proxy = $Proxy
    }
    Start-BootstrapDesktop @desktopParams
    return
}

# Components are opt-in for both command mode and the TUI default path.
$componentSelections = @(ConvertTo-BootstrapNonEmptyStringArray -Value @($SkillProfile; $SkillName; $McpName; $CliName))
if (-not $AllSkills -and -not $AllSuites -and $componentSelections.Count -eq 0) {
    $SkipSkills = [System.Management.Automation.SwitchParameter]$true
}

if ($shouldUseTui) {
    Set-BootstrapEnglishInputLayout
    $tuiInitialOptions = @(
        if ($DryRun) { New-TuiOptionForSwitch -SwitchName 'DryRun' }
        if ($SkipCcSwitch) { New-TuiOptionForSwitch -SwitchName 'SkipCcSwitch' }
        if ($SkipApps) { New-TuiOption -Key 'skipapps' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+H6L2v5Lu25a6J6KOF') -SwitchName 'SkipApps' -Enabled $true }
        if ($SkipSkills) { New-TuiOption -Key 'skipskills' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '6Lez6L+HIFNraWxsIOWvvOWFpQ==') -SwitchName 'SkipSkills' -Enabled $true }
        if ($AllSkills) { New-TuiOption -Key 'allskills' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5YWo6YOoIFNraWxs') -SwitchName 'AllSkills' -Enabled $true }
        if ($AllSuites) { New-TuiOption -Key 'allsuites' -Label (ConvertFrom-BootstrapUtf8Base64String -Value '5omA5pyJ5aWX5Lu2') -SwitchName 'AllSuites' -Enabled $true }
        if ($NoReplaceOrphan) { New-TuiOptionForSwitch -SwitchName 'NoReplaceOrphan' }
        if ($ReplaceForeign) { New-TuiOptionForSwitch -SwitchName 'ReplaceForeign' }
        if ($RenameForeign) { New-TuiOptionForSwitch -SwitchName 'RenameForeign' }
        if ($SkipSkillsManagerLaunch) { New-TuiOptionForSwitch -SwitchName 'SkipSkillsManagerLaunch' }
        if ($RefreshBootstrapDependencies) { New-TuiOptionForSwitch -SwitchName 'RefreshBootstrapDependencies' }
    )
    $initialSkillProfiles = @(ConvertTo-BootstrapNonEmptyStringArray -Value $SkillProfile)
    $shouldRefreshSkillBundle = $RefreshBootstrapDependencies.IsPresent -or (Test-HttpSourceRoot -SourceRoot $BootstrapSourceRoot)
    $tuiResult = Invoke-BootstrapTui `
        -Apps $manifest.apps `
        -InitialOptions $tuiInitialOptions `
        -InitialSkillProfiles $initialSkillProfiles `
        -InitialSkillNames @(ConvertTo-BootstrapNonEmptyStringArray -Value $SkillName) `
        -InitialMcpNames @(ConvertTo-BootstrapNonEmptyStringArray -Value $McpName) `
        -InitialCliNames @(ConvertTo-BootstrapNonEmptyStringArray -Value $CliName) `
        -InitialSkillsManagerScenarioMode $SkillsManagerScenarioMode `
        -InitialSkillsManagerScenarioName $SkillsManagerScenarioName `
        -BootstrapAssetsRepo $BootstrapAssetsRepo `
        -BootstrapAssetsTag $BootstrapAssetsTag `
        -DestinationRoot $root `
        -RefreshSkillBundle $shouldRefreshSkillBundle
    if ($null -eq $tuiResult) {
        Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5bey5Y+W5raI44CC')
        $script:BootstrapUserCancelled = $true
        Invoke-BootstrapExit -Code 0
    }

    if ($tuiResult.UseDefaultInstall) {
        Write-BootstrapSection `
            -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5q2l6aqk5LiA77ya6I635Y+W5L6d6LWW') `
            -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5ZCM5q2l5ZCv5Yqo6ISa5pys44CB5qih5Z2X44CB5bqU55So5riF5Y2V5ZKM5pys5Zyw6LWE5Lqn44CC')
        Sync-BootstrapDependencies `
            -SourceRoot $BootstrapSourceRoot `
            -DestinationRoot $root `
            -Dependencies $bootstrapDependencies `
            -Refresh:$false
    }

    $Only = $tuiResult.Only
    $SkillProfile = @(ConvertTo-BootstrapNonEmptyStringArray -Value $tuiResult.SkillProfile)
    $SkillName = @(ConvertTo-BootstrapNonEmptyStringArray -Value $tuiResult.SkillName)
    $McpName = @(ConvertTo-BootstrapNonEmptyStringArray -Value $tuiResult.McpName)
    $CliName = @(ConvertTo-BootstrapNonEmptyStringArray -Value $tuiResult.CliName)
    $SkillsManagerScenarioMode = if ([string]::IsNullOrWhiteSpace([string]$tuiResult.SkillsManagerScenarioMode)) { 'prompt' } else { [string]$tuiResult.SkillsManagerScenarioMode }
    $SkillsManagerScenarioName = [string]$tuiResult.SkillsManagerScenarioName
    $DryRun = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.DryRun)
    $SkipCcSwitch = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.SkipCcSwitch)
    $SkipApps = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.SkipApps)
    $SkipSkills = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.SkipSkills)
    $AllSkills = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.AllSkills)
    $AllSuites = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.AllSuites)
    $NoReplaceOrphan = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.NoReplaceOrphan)
    $ReplaceForeign = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.ReplaceForeign)
    $RenameForeign = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.RenameForeign)
    $SkipSkillsManagerLaunch = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.SkipSkillsManagerLaunch)
    $RefreshBootstrapDependencies = [System.Management.Automation.SwitchParameter]([bool]$tuiResult.RefreshBootstrapDependencies)
    $Tui = [System.Management.Automation.SwitchParameter]$false

    [void]$PSBoundParameters.Remove('Tui')
    $PSBoundParameters['BootstrapTuiResolved'] = [System.Management.Automation.SwitchParameter]$true
    if ($null -eq $Only -or $Only.Count -eq 0) {
        [void]$PSBoundParameters.Remove('Only')
    }
    else {
        $PSBoundParameters['Only'] = $Only
    }
    if ($SkillProfile.Count -eq 0) {
        [void]$PSBoundParameters.Remove('SkillProfile')
    }
    else {
        $PSBoundParameters['SkillProfile'] = $SkillProfile
    }
    if ($SkillName.Count -eq 0) {
        [void]$PSBoundParameters.Remove('SkillName')
    }
    else {
        $PSBoundParameters['SkillName'] = $SkillName
    }
    if ($McpName.Count -eq 0) {
        [void]$PSBoundParameters.Remove('McpName')
    }
    else {
        $PSBoundParameters['McpName'] = $McpName
    }
    if ($CliName.Count -eq 0) {
        [void]$PSBoundParameters.Remove('CliName')
    }
    else {
        $PSBoundParameters['CliName'] = $CliName
    }
    if ([string]::IsNullOrWhiteSpace($SkillsManagerScenarioMode) -or $SkillsManagerScenarioMode -eq 'prompt') {
        [void]$PSBoundParameters.Remove('SkillsManagerScenarioMode')
    }
    else {
        $PSBoundParameters['SkillsManagerScenarioMode'] = $SkillsManagerScenarioMode
    }
    if ([string]::IsNullOrWhiteSpace($SkillsManagerScenarioName)) {
        [void]$PSBoundParameters.Remove('SkillsManagerScenarioName')
    }
    else {
        $PSBoundParameters['SkillsManagerScenarioName'] = $SkillsManagerScenarioName
    }
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'DryRun' -Present ([bool]$DryRun)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'SkipCcSwitch' -Present ([bool]$SkipCcSwitch)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'SkipApps' -Present ([bool]$SkipApps)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'SkipSkills' -Present ([bool]$SkipSkills)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'AllSkills' -Present ([bool]$AllSkills)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'AllSuites' -Present ([bool]$AllSuites)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'NoReplaceOrphan' -Present ([bool]$NoReplaceOrphan)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'ReplaceForeign' -Present ([bool]$ReplaceForeign)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'RenameForeign' -Present ([bool]$RenameForeign)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'SkipSkillsManagerLaunch' -Present ([bool]$SkipSkillsManagerLaunch)
    Set-BootstrapBoundSwitchParameter -BoundParameters $PSBoundParameters -Name 'RefreshBootstrapDependencies' -Present ([bool]$RefreshBootstrapDependencies)
}

if (-not $DryRun -and -not (Test-IsAdministrator)) {
    if (-not $PSBoundParameters.ContainsKey('UserHomeOverride') -and -not [string]::IsNullOrWhiteSpace($effectiveUserHome)) {
        $PSBoundParameters['UserHomeOverride'] = $effectiveUserHome
    }
    if (-not $PSBoundParameters.ContainsKey('Proxy') -and $null -ne (Get-Command -Name 'Get-DetectedProxyConfiguration' -ErrorAction SilentlyContinue)) {
        $detectedBeforeUac = Get-DetectedProxyConfiguration
        if ($null -ne $detectedBeforeUac -and -not [string]::IsNullOrWhiteSpace($detectedBeforeUac.ProxyUrl)) {
            $PSBoundParameters['Proxy'] = $detectedBeforeUac.ProxyUrl
        }
    }

    $relaunchArgs = @(ConvertTo-ArgumentTokens -BoundParameters $PSBoundParameters)
    $argumentList = New-Object System.Collections.Generic.List[string]
    if ($PauseOnExit) {
        $argumentList.Add('-NoExit')
        if (-not $PSBoundParameters.ContainsKey('KeepShellOpen')) {
            $relaunchArgs += '-KeepShellOpen'
        }
    }

    foreach ($token in @(
            '-NoProfile',
            '-ExecutionPolicy', 'Bypass',
            '-File', ('"{0}"' -f $PSCommandPath)
        )) {
        $argumentList.Add([string]$token)
    }

    foreach ($token in $relaunchArgs) {
        $argumentList.Add([string]$token)
    }

    Write-Host ''
    Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '6ZyA6KaB566h55CG5ZGY5p2D6ZmQ77yM5q2j5Zyo6K+35rGCIFVBQyDmj5DmnYMuLi4=')
    Start-BootstrapElevatedShell -PowerShellArguments $argumentList.ToArray()
    $script:BootstrapAdminHandoffStarted = $true
    Invoke-BootstrapExit -Code 0
}

$selectedApps = @()
if ($null -ne (Get-Command -Name 'Initialize-InstallerNetwork' -ErrorAction SilentlyContinue)) {
    [void](Initialize-InstallerNetwork -Mode $NetworkMode -Proxy $Proxy -SkipProbe:$DryRun)
}
if (-not $SkipApps) {
    Write-BootstrapSection `
        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5q2l6aqk5LqM77ya5bqU55So5a6J6KOF') `
        -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5qOA5p+l5bm25a6J6KOFIC8g5pu05paw5pys5py65bqU55So44CC')
    $selectedApps = @(Get-SelectedApps -Apps $manifest.apps -Only $Only)
}

$appPrecheckByKey = @{}
if (-not $SkipApps -and $selectedApps.Count -gt 0) {
    foreach ($precheck in @(Get-AppInstallDecisionBatch -Definitions $selectedApps)) {
        $appPrecheckByKey[[string]$precheck.Key] = $precheck
    }
    Write-BootstrapAppPlan -Apps $selectedApps -PrecheckByKey $appPrecheckByKey
}

Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value '5bel5L2c5Yy677yaezB9') -f $root)
Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value '5qih5byP77yaezB9') -f ($(if ($DryRun) { ConvertFrom-BootstrapUtf8Base64String -Value '5ryU57uD' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF' })))
if ($SkipApps) {
    Write-Log -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF6K6h5YiS')
    Write-Log -Message (ConvertFrom-BootstrapUtf8Base64String -Value 'ICAtIOi3s+i/h+i9r+S7tuWuieijhQ==')
}

$shouldRunCcSwitchConfig = (-not $SkipCcSwitch -and ($selectedApps | Where-Object { $_.key -eq 'cc-switch' }))
$results = New-Object System.Collections.Generic.List[object]

$appsToRun = New-Object System.Collections.Generic.List[object]
foreach ($app in ($selectedApps | Sort-Object order)) {
    $appPrecheck = $appPrecheckByKey[[string]$app.key]
    if ($null -ne $appPrecheck) {
        $precheckResult = New-BootstrapAppPrecheckResult -App $app -Precheck $appPrecheck
        if ($null -ne $precheckResult) {
            $results.Add($precheckResult)
            continue
        }
    }

    $appsToRun.Add($app)
}

if (-not $SkipApps -and $appsToRun.Count -eq 0) {
    Write-Log -Message (ConvertFrom-BootstrapUtf8Base64String -Value '5rKh5pyJ6ZyA6KaB5a6J6KOF5oiW5pu05paw55qE5bqU55So44CC')
}

$progressTotalSteps = $appsToRun.Count
if (-not $SkipSkills) {
    $progressTotalSteps++
}
if ($shouldRunCcSwitchConfig) {
    $progressTotalSteps++
}
$progressCompletedSteps = 0

$appInstallIndex = 0
foreach ($app in $appsToRun) {
    $appInstallIndex++
    try {
        $appPrecheck = $appPrecheckByKey[[string]$app.key]
        $installDecision = if ($null -ne $appPrecheck) { $appPrecheck.Decision } else { $null }
        $appProgressStatus = if ($null -ne $installDecision -and $installDecision.Reason -eq 'outdated') {
            (ConvertFrom-BootstrapUtf8Base64String -Value '5YeG5aSH5pu05paw5bqU55So77yaezB9ICh7MX0vezJ9KQ==') -f $app.name, $appInstallIndex, $appsToRun.Count
        }
        elseif ($null -ne $installDecision -and $installDecision.Action -ne 'install') {
            (ConvertFrom-BootstrapUtf8Base64String -Value '5YeG5aSH5aSE55CG5bqU55So77yaezB9ICh7MX0vezJ9KQ==') -f $app.name, $appInstallIndex, $appsToRun.Count
        }
        else {
            (ConvertFrom-BootstrapUtf8Base64String -Value '5YeG5aSH5a6J6KOF5bqU55So77yaezB9ICh7MX0vezJ9KQ==') -f $app.name, $appInstallIndex, $appsToRun.Count
        }
        Write-BootstrapProgress -CompletedSteps $progressCompletedSteps -TotalSteps $progressTotalSteps -Status $appProgressStatus
        $result = Install-AppFromDefinition -Definition $app -WorkspaceRoot $root -InstallDecision $installDecision -DryRun:$DryRun
        $results.Add($result)
        $progressCompletedSteps++
        Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6M5oiQ5bqU55So77yaezB977yb54q25oCBPXsxfQ==') -f $app.name, (ConvertTo-BootstrapDisplayStatus -Status $result.Status))
    }
    catch {
        $results.Add([pscustomobject]@{
                Name   = $app.name
                Key    = $app.key
                Status = 'failed'
                Source = $app.strategy
                Detail = $_.Exception.Message
            })
        Write-Log -Level 'ERROR' -Message ((ConvertFrom-BootstrapUtf8Base64String -Value 'ezB9IOWuieijheWksei0pe+8mnsxfQ==') -f $app.name, $_.Exception.Message)
        $progressCompletedSteps++
        Write-Log -Level 'ERROR' -Message ((ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF5bqU55So5aSx6LSl77yaezB977yb54q25oCBPeWksei0pQ==') -f $app.name)
    }
}

if ($shouldRunCcSwitchConfig) {
    Write-BootstrapSection `
        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5q2l6aqk5LiJ77ya6YWN572u5a+85YWl') `
        -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5a+85YWlIENDIFN3aXRjaCBQcm92aWRlciDnrYnpu5jorqTphY3nva7jgII=')
    try {
        $providerNameToCheck = $CcSwitchProviderName
        if ([string]::IsNullOrWhiteSpace($providerNameToCheck)) {
            $providerNameToCheck = $env:VIBE_CODING_PROVIDER_NAME
        }
        if ([string]::IsNullOrWhiteSpace($providerNameToCheck)) {
            $providerNameToCheck = 'IndieArk API'
        }

        $existingProvider = $null
        try {
            $existingProvider = Get-CcSwitchProviderByName -ProviderName $providerNameToCheck
        }
        catch {
            Write-Log -Level 'WARN' -Message ((ConvertFrom-BootstrapUtf8Base64String -Value 'Q0MgU3dpdGNoIHByb3ZpZGVyIOmihOajgOafpeWksei0pe+8jOaUueS4uuS6pOS6kuW8j+i+k+WFpe+8mnswfQ==') -f $_.Exception.Message)
        }

        $hasProviderOverrides = (
            -not [string]::IsNullOrWhiteSpace($CcSwitchBaseUrl) -or
            -not [string]::IsNullOrWhiteSpace($CcSwitchModel) -or
            -not [string]::IsNullOrWhiteSpace($CcSwitchApiKey)
        )
        if ($existingProvider -and -not $hasProviderOverrides) {
            Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value 'Q0MgU3dpdGNoIOW3suWtmOWcqCBjb2RleCBwcm92aWRlciDigJx7MH3igJ3vvIzot7Pov4cgcHJvdmlkZXIg6L6T5YWl5ZKM5a+85YWl') -f $providerNameToCheck)
            $results.Add([pscustomobject]@{
                    Name   = (ConvertFrom-BootstrapUtf8Base64String -Value '6YWN572u5a+85YWl')
                    Key    = 'cc-switch-provider'
                    Status = 'ok'
                    Source = 'precheck-skip'
                    Detail = ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey5om+5Yiw546w5pyJIHByb3ZpZGVy77yaezB9') -f $providerNameToCheck)
                })
        }
        else {
            $providerInfo = Read-CodexProviderInput `
                -PresetName $CcSwitchProviderName `
                -PresetBaseUrl $CcSwitchBaseUrl `
                -PresetModel $CcSwitchModel `
                -PresetApiKey $CcSwitchApiKey
            $ccSwitchInstallResult = @($results | Where-Object { $_.Key -eq 'cc-switch' } | Select-Object -Last 1)
            $ccSwitchInstalledThisRun = $false
            if ($ccSwitchInstallResult.Count -gt 0) {
                $ccSwitchInstalledThisRun = ($ccSwitchInstallResult[0].Status -eq 'ok' -and $ccSwitchInstallResult[0].Source -ne 'precheck-skip')
            }

            $ccResult = Import-CcSwitchCodexProvider `
                -ProviderInfo $providerInfo `
                -ForceWarmup:$ccSwitchInstalledThisRun `
                -DryRun:$DryRun
            $results.Add($ccResult)
            Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6M5oiQIENDIFN3aXRjaCBQcm92aWRlciDlr7zlhaXvvJvnirbmgIE9ezB9') -f (ConvertTo-BootstrapDisplayStatus -Status $ccResult.Status))
        }
        $progressCompletedSteps++
    }
    catch {
        $results.Add([pscustomobject]@{
                Name   = (ConvertFrom-BootstrapUtf8Base64String -Value 'Q0MgU3dpdGNoIFByb3ZpZGVyIOWvvOWFpQ==')
                Key    = 'cc-switch-provider'
                Status = 'failed'
                Source = 'ccswitch-deeplink'
                Detail = $_.Exception.Message
            })
        Write-Log -Level 'ERROR' -Message ((ConvertFrom-BootstrapUtf8Base64String -Value 'Q0MgU3dpdGNoIFByb3ZpZGVyIOWvvOWFpeWksei0pe+8mnswfQ==') -f $_.Exception.Message)
        $progressCompletedSteps++
        Write-Log -Level 'ERROR' -Message (ConvertFrom-BootstrapUtf8Base64String -Value 'Q0MgU3dpdGNoIFByb3ZpZGVyIOWvvOWFpeWksei0pe+8m+eKtuaAgT3lpLHotKU=')
    }
}

if (-not $SkipSkills) {
    Write-BootstrapSection `
        -Title (ConvertFrom-BootstrapUtf8Base64String -Value '5q2l6aqk5Zub77ya5o+S5Lu25a6J6KOF') `
        -Detail (ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOFIFNraWxs44CB5aWX5Lu244CBTUNQIOWSjCBDTEkg5YmN572u5L6d6LWW44CC')
    try {
        $shouldRefreshSkillBundle = $RefreshBootstrapDependencies.IsPresent -or (Test-HttpSourceRoot -SourceRoot $BootstrapSourceRoot)
        Sync-BootstrapSkillBundleAsset `
            -Repo $BootstrapAssetsRepo `
            -Tag $BootstrapAssetsTag `
            -DestinationRoot $root `
            -Refresh:$shouldRefreshSkillBundle
        $skillResult = Install-SkillBundle `
            -ZipPath $skillBundlePath `
            -SkillProfiles $SkillProfile `
            -SkillNames $SkillName `
            -McpNames $McpName `
            -PrereqNames $CliName `
            -AllSkills:$AllSkills `
            -AllSuites:$AllSuites `
            -NoReplaceOrphan:$NoReplaceOrphan `
            -ReplaceForeign:$ReplaceForeign `
            -RenameForeign:$RenameForeign `
            -SkipSkillsManagerLaunch:$SkipSkillsManagerLaunch `
            -SkillsManagerScenarioMode $SkillsManagerScenarioMode `
            -SkillsManagerScenarioName $SkillsManagerScenarioName `
            -DryRun:$DryRun
        $results.Add($skillResult)
        $progressCompletedSteps++
        Write-Log -Message ((ConvertFrom-BootstrapUtf8Base64String -Value '5bey5a6M5oiQIFNraWxsIOWvvOWFpe+8m+eKtuaAgT17MH0=') -f (ConvertTo-BootstrapDisplayStatus -Status $skillResult.Status))
    }
    catch {
        $results.Add([pscustomobject]@{
                Name   = 'skills.zip'
                Key    = 'skills-bundle'
                Status = 'failed'
                Source = 'local-zip'
                Detail = $_.Exception.Message
            })
        Write-Log -Level 'ERROR' -Message ((ConvertFrom-BootstrapUtf8Base64String -Value 'c2tpbGxzLnppcCDlr7zlhaXlpLHotKXvvJp7MH0=') -f $_.Exception.Message)
        $progressCompletedSteps++
    }
}

$failed = @($results | Where-Object { $_.Status -eq 'failed' })
$completionTitle = if ($failed.Count -gt 0) { ConvertFrom-BootstrapUtf8Base64String -Value '5a6J6KOF5rWB56iL57uT5p2f77ya5a2Y5Zyo5aSx6LSl6aG5' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5oGt5Zac77ya5a6J6KOF5rWB56iL5a6M5oiQ' }
Write-BootstrapSection -Title $completionTitle

Write-Host ''
Write-Host (ConvertFrom-BootstrapUtf8Base64String -Value '5omn6KGM5pGY6KaB')
$results |
Select-Object `
@{ Name = (ConvertFrom-BootstrapUtf8Base64String -Value '5ZCN56ew'); Expression = { $_.Name } },
@{ Name = (ConvertFrom-BootstrapUtf8Base64String -Value '54q25oCB'); Expression = { if ($_.Status -eq 'failed') { ConvertFrom-BootstrapUtf8Base64String -Value '5aSx6LSl' } else { ConvertFrom-BootstrapUtf8Base64String -Value '5oiQ5Yqf' } } },
@{ Name = (ConvertFrom-BootstrapUtf8Base64String -Value '5omn6KGM6Lev5b6E'); Expression = { ConvertTo-DisplaySource -Source $_.Source } },
@{ Name = (ConvertFrom-BootstrapUtf8Base64String -Value '6K+m5oOF'); Expression = { $_.Detail } } |
Format-Table -AutoSize

$exitCode = if ($failed.Count -gt 0) { 1 } else { 0 }
Invoke-BootstrapExit -Code $exitCode
