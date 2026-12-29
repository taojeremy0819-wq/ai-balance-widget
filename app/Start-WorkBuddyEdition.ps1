# WorkBuddy local edition entry point. Supports both flat dev layout and root/app installed layout.
[CmdletBinding()]
param(
    [switch]$Demo,
    [switch]$Version,
    [switch]$TrendWindow,
    [string]$Theme = '',
    [string]$Layout = '',
    [switch]$OpenSettings,
    [int]$IntervalSeconds = 0
)
$ErrorActionPreference = 'Stop'
$codeDir = $PSScriptRoot
$parentDir = Split-Path -Parent $codeDir
$dataDir = if ((Split-Path -Leaf $codeDir) -ieq 'app' -and $parentDir -and (
    (Test-Path -LiteralPath (Join-Path $parentDir 'AIUsageWidget.exe')) -or
    (Test-Path -LiteralPath (Join-Path $parentDir 'ai-install.json')) -or
    (Test-Path -LiteralPath (Join-Path $parentDir 'ai-config.json'))
)) { $parentDir } else { $codeDir }

try {
    . (Join-Path $codeDir 'UsageValidation.ps1')
    . (Join-Path $codeDir 'WidgetConfig.ps1')
    $configPath = Join-Path $dataDir 'ai-config.json'
    if (-not $Demo -and -not $Version -and -not (Test-Path -LiteralPath $configPath)) {
        $preset = Get-WidgetConfigDefaults
        $agySnap = Join-Path $env:USERPROFILE '.gemini\antigravity\plugin_data\agy-powertools\quota-snapshots.json'
        $hasAgySnap = (Test-Path -LiteralPath $agySnap)
        foreach ($kind in @($preset.providers.Keys)) {
            $preset.providers[$kind] = ($kind -in @('codex', 'deepseek', 'workbuddy')) -or ($kind -eq 'gemini' -and $hasAgySnap)
        }
        $preset.language = 'zh-CN'
        $preset.theme = 'dark'
        $preset.showTrend = $false
        $preset.showForecast = $false
        $preset.requestTimeoutSeconds = 25
        [void](Write-WidgetConfig -Config $preset -Path $configPath)
    }
    $params = @{}
    if ($Demo) { $params.Demo = $true }
    if ($Version) { $params.Version = $true }
    if ($TrendWindow) { $params.TrendWindow = $true }
    if ($Theme) { $params.Theme = $Theme }
    if ($Layout) { $params.Layout = $Layout }
    if ($OpenSettings) { $params.OpenSettings = $true }
    if ($PSBoundParameters.ContainsKey('IntervalSeconds') -and $IntervalSeconds -ge 15) {
        $params.IntervalSeconds = $IntervalSeconds
    }
    & (Join-Path $codeDir 'AiUsageWidget.ps1') @params
} catch {
    $startupError = $_
    $safeMessage = 'Startup failed before validation helpers could load.'
    if (Get-Command Convert-SafeLogText -ErrorAction SilentlyContinue) {
        $safeMessage = Convert-SafeLogText $startupError.Exception.Message 1000
    } else {
        $safeMessage = [string]$startupError.Exception.Message
    }
    try {
        $errorLog = Join-Path $dataDir 'startup-error.log'
        [IO.File]::WriteAllText($errorLog, ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + "`r`n" + $safeMessage + "`r`n" + $startupError.ScriptStackTrace), [Text.UTF8Encoding]::new($false))
    } catch { }
    Write-Error -Message $safeMessage -ErrorAction Continue
    exit 1
}