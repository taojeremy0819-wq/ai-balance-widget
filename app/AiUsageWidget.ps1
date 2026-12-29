# Combined weekly usage card for Grok / Kimi / ChatGPT / Gemini / Command Code with
# the OpenRouter and DeepSeek balances. One window, one row per provider; Grok and
# ChatGPT expand to one row per account.

# Switches:
#   -Version         print the widget version and exit
#   -Demo            render fixed demo rows without credentials or network access
#   -TrendWindow     open the trend chart window on startup (smoke checks, screenshots)
#   -Theme <name>    force the dark or light palette for this run
#   -Install         register the widget in the current user's startup folder
#   -Uninstall       remove the startup registration
#   -AddAccount       register the current ChatGPT / Codex account
#   -AddGrokAccount   register the current Grok account
#   -AddGeminiAccount register the current Antigravity Gemini account
#   -MigrateSecrets   migrate legacy project-local snapshots into DPAPI storage

[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Uninstall,
    [switch]$AddAccount,
    [switch]$AddGrokAccount,
    [switch]$AddGeminiAccount,
    [switch]$AddKimiAccount,
    [switch]$AddClaudeAccount,
    [switch]$AddCommandCodeAccount,
    [switch]$AddCursorAccount,
    [switch]$AddGlmAccount,
    [switch]$AddCopilotAccount,
    [switch]$ConnectWorkBuddy,
    [switch]$MigrateSecrets,
    [switch]$Version,
    [switch]$Demo,
    [switch]$TrendWindow,
    [string]$Theme = '',
    [string]$Layout = '',
    [switch]$OpenSettings,
    [int]$IntervalSeconds = 300
)

$ErrorActionPreference = 'Stop'

# Demo mode renders fixed rows so screenshots and UI checks need neither
# credentials nor network access; it never touches credentials, history or state.
$script:AppVersion = '1.1.0'
$script:DemoMode = $false
# 趋势图窗口按需创建：$script:TrendForm 保存当前窗口，关闭后置空再重建。
# 变量名不能叫 TrendWindow：脚本顶层的 $script:X 与 -X 开关参数是同一个变量，
# 那样写会把 -TrendWindow 开关本身覆盖成窗口对象。
$script:TrendWindowRequested = $false
$script:TrendDays = 7
$script:TrendForm = $null

if ($Version) {
    Write-Host ('AI Usage Widget {0}' -f $script:AppVersion)
    return
}

function Get-TrustedPowerShellPath {
    $candidates = @(
        (Join-Path ${env:ProgramFiles} 'PowerShell\7\pwsh.exe'),
        (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe')
    )
    foreach ($candidate in $candidates) {
        if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) { return $candidate }
    }
    throw '未找到受信任的 PowerShell 路径'
}

if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne 'STA') {
    $exe = Get-TrustedPowerShellPath
    $argList = @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-WindowStyle', 'Hidden',
        '-File', $PSCommandPath
    )
    if ($Install) { $argList += '-Install' }
    if ($Uninstall) { $argList += '-Uninstall' }
    if ($AddAccount) { $argList += '-AddAccount' }
    if ($AddGrokAccount) { $argList += '-AddGrokAccount' }
    if ($AddGeminiAccount) { $argList += '-AddGeminiAccount' }
    if ($AddKimiAccount) { $argList += '-AddKimiAccount' }
    if ($AddClaudeAccount) { $argList += '-AddClaudeAccount' }
    if ($AddCommandCodeAccount) { $argList += '-AddCommandCodeAccount' }
    if ($AddCursorAccount) { $argList += '-AddCursorAccount' }
    if ($AddGlmAccount) { $argList += '-AddGlmAccount' }
    if ($AddCopilotAccount) { $argList += '-AddCopilotAccount' }
    if ($ConnectWorkBuddy) { $argList += '-ConnectWorkBuddy' }
    if ($MigrateSecrets) { $argList += '-MigrateSecrets' }
    if ($Demo) { $argList += '-Demo' }
    if ($TrendWindow) { $argList += '-TrendWindow' }
    if ($Theme) { $argList += @('-Theme', $Theme) }
    if ($Layout) { $argList += @('-Layout', $Layout) }
    if ($OpenSettings) { $argList += '-OpenSettings' }
    if ($PSBoundParameters.ContainsKey('IntervalSeconds')) { $argList += @('-IntervalSeconds', "$IntervalSeconds") }
    Start-Process -FilePath $exe -ArgumentList $argList -WindowStyle Hidden
    exit 0
}

$script:DemoMode = [bool]$Demo
$script:TrendWindowRequested = [bool]$TrendWindow
$script:OpenSettingsRequested = [bool]$OpenSettings

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch { }

$script:GrokHomeDir = if ($env:GROK_HOME) { $env:GROK_HOME } else { Join-Path $env:USERPROFILE '.grok' }
$script:GrokAuthPath = Join-Path $script:GrokHomeDir 'auth.json'
$script:GrokUsagePageUrl = 'https://grok.com/?_s=usage'

$script:KimiHomeDir = if ($env:KIMI_CODE_HOME) { $env:KIMI_CODE_HOME } else { Join-Path $env:USERPROFILE '.kimi-code' }
$script:KimiCredPath = Join-Path $script:KimiHomeDir 'credentials\kimi-code.json'
$script:KimiRegionPath = Join-Path $script:KimiHomeDir 'region'
$script:KimiOAuthClientId = '17e5f671-d194-4dfb-9706-5516cb48c098'
$script:KimiUsagePageUrl = 'https://www.kimi.com/code/console'

$script:CodexHomeDir = if ($env:CODEX_HOME) { $env:CODEX_HOME } else { Join-Path $env:USERPROFILE '.codex' }
$script:CodexAuthPath = Join-Path $script:CodexHomeDir 'auth.json'
$script:CodexOAuthClientId = 'app_EMoamEEZ73f0CkXaXp7hrann'
$script:CodexTokenUrl = 'https://auth.openai.com/oauth/token'
$script:CodexUsageUrl = 'https://chatgpt.com/backend-api/wham/usage'
$script:CodexUsagePageUrl = 'https://chatgpt.com/codex/settings/usage'

$script:CommandCodeHomeDir = if ($env:COMMAND_CODE_HOME) { $env:COMMAND_CODE_HOME } else { Join-Path $env:USERPROFILE '.commandcode' }
$script:CommandCodeAuthPath = Join-Path $script:CommandCodeHomeDir 'auth.json'
$script:CommandCodeApiBaseUrl = 'https://api.commandcode.ai'
$script:CommandCodeUsagePageUrl = 'https://commandcode.ai/usage'
$script:CommandCodeShowBalance = $false
$script:CommandCodeDisplayName = 'Command Code'

$script:OpenRouterHomeDir = if ($env:OPENROUTER_HOME) { $env:OPENROUTER_HOME } else { Join-Path $env:USERPROFILE '.openrouter' }
$script:OpenRouterAuthPath = Join-Path $script:OpenRouterHomeDir 'auth.json'
$script:OpenRouterApiBaseUrl = 'https://openrouter.ai/api/v1'
$script:OpenRouterUsagePageUrl = 'https://openrouter.ai/settings/keys'
$script:OpenRouterDisplayName = 'OpenRouter'

$script:DeepSeekHomeDir = if ($env:DEEPSEEK_HOME) { $env:DEEPSEEK_HOME } else { Join-Path $env:USERPROFILE '.deepseek' }
$script:DeepSeekAuthPath = Join-Path $script:DeepSeekHomeDir 'auth.json'
$script:DeepSeekApiBaseUrl = 'https://api.deepseek.com'
$script:DeepSeekUsagePageUrl = 'https://platform.deepseek.com/usage'
$script:DeepSeekDisplayName = 'DeepSeek'
$script:WorkBuddyUsagePageUrl = 'https://www.workbuddy.cn/'

$script:ClineProvidersPath = Join-Path $env:USERPROFILE '.cline\data\settings\providers.json'
$script:ClineUsageUrl = 'https://api.cline.bot/api/v1/users/me/plan/usage-limits'
$script:ClineRefreshUrl = 'https://api.cline.bot/api/v1/auth/refresh'
$script:ClineUsagePageUrl = 'https://app.cline.bot/dashboard/usage'
$script:ClineDisplayName = 'Cline'

$script:ClaudeHomeDir = if ($env:CLAUDE_HOME) { $env:CLAUDE_HOME } else { Join-Path $env:USERPROFILE '.claude' }
$script:ClaudeCredPath = Join-Path $script:ClaudeHomeDir '.credentials.json'
$script:ClaudeUsageUrl = 'https://api.anthropic.com/api/oauth/usage'
$script:ClaudeTokenUrl = 'https://platform.claude.com/v1/oauth/token'
$script:ClaudeTokenUrlLegacy = 'https://console.anthropic.com/v1/oauth/token'
$script:ClaudeOAuthClientId = '9d1c250a-e61b-44d9-88ed-5944d1962f5e'
$script:ClaudeUsagePageUrl = 'https://claude.ai/settings/usage'
$script:ClaudeDisplayName = 'Claude'

$script:CursorStateDbPath = if ($env:CURSOR_STATE_DB) { $env:CURSOR_STATE_DB } else { Join-Path $env:APPDATA 'Cursor\User\globalStorage\state.vscdb' }
$script:CursorUsageUrl = 'https://api2.cursor.sh/aiserver.v1.DashboardService/GetCurrentPeriodUsage'
$script:CursorUsagePageUrl = 'https://cursor.com/dashboard/spending'
$script:CursorDisplayName = 'Cursor'

$script:ZaiHomeDir = if ($env:ZAI_HOME) { $env:ZAI_HOME } else { Join-Path $env:USERPROFILE '.zai' }
$script:ZhipuHomeDir = if ($env:ZHIPU_HOME) { $env:ZHIPU_HOME } else { Join-Path $env:USERPROFILE '.zhipu' }
$script:ZaiAuthPath = Join-Path $script:ZaiHomeDir 'auth.json'
$script:ZhipuAuthPath = Join-Path $script:ZhipuHomeDir 'auth.json'
$script:ZaiApiBaseUrl = 'https://api.z.ai'
$script:ZhipuApiBaseUrl = 'https://open.bigmodel.cn'
$script:ZaiUsagePageUrl = 'https://z.ai/manage-apikey/billing'
$script:ZaiDisplayName = 'GLM'
$script:BigModelAuthPath = if ($env:BIGMODEL_HOME) { Join-Path $env:BIGMODEL_HOME 'auth.json' } else { Join-Path $env:USERPROFILE '.bigmodel\auth.json' }
$script:ZcodeConfigPath = if ($env:ZCODE_CONFIG) { $env:ZCODE_CONFIG } else { Join-Path $env:USERPROFILE '.zcode\v2\config.json' }

$script:CopilotConfigDir = if ($env:COPILOT_CONFIG_DIR) { $env:COPILOT_CONFIG_DIR } else { Join-Path $env:USERPROFILE '.config\github-copilot' }
$script:CopilotHostsPath = if ($env:GH_COPILOT_HOSTS) { $env:GH_COPILOT_HOSTS } else { Join-Path $script:CopilotConfigDir 'hosts.json' }
$script:CopilotAppsPath = Join-Path $script:CopilotConfigDir 'apps.json'
$script:CopilotOpencodeAuthPath = Join-Path $env:USERPROFILE '.local\share\opencode\auth.json'
$script:CopilotUsageUrl = 'https://api.github.com/copilot_internal/user'
$script:CopilotUsagePageUrl = 'https://github.com/settings/copilot'
$script:CopilotDisplayName = 'Copilot'

$script:UpdateRepoSlug = 'taojeremy0819-wq/ai-balance-widget'
$script:UpdateUserAgent = 'ai-usage-widget'
$script:UpdatePageUrl = 'https://github.com/' + $script:UpdateRepoSlug
$script:UpdateReleasesUrl = $script:UpdatePageUrl + '/releases'
$script:UpdateApiUrl = 'https://api.github.com/repos/' + $script:UpdateRepoSlug + '/releases/latest'

$script:SelfPath = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
$script:CodeDir = Split-Path -Parent $script:SelfPath
$script:WidgetDir = $script:CodeDir
$script:ParentDir = Split-Path -Parent $script:CodeDir
if ((Split-Path -Leaf $script:CodeDir) -ieq 'app' -and $script:ParentDir -and (
    (Test-Path -LiteralPath (Join-Path $script:ParentDir 'AIUsageWidget.exe')) -or
    (Test-Path -LiteralPath (Join-Path $script:ParentDir 'ai-install.json')) -or
    (Test-Path -LiteralPath (Join-Path $script:ParentDir 'ai-config.json'))
)) {
    $script:DataDir = $script:ParentDir
} else {
    $script:DataDir = $script:CodeDir
}
$script:ExeLauncherPath = Join-Path $script:DataDir 'AIUsageWidget.exe'
$script:UninstallExePath = Join-Path $script:DataDir 'Uninstall.exe'
$script:AppIconPath = Join-Path $script:WidgetDir 'app.ico'
$script:SecureSnapshotRoot = Join-Path $env:LOCALAPPDATA 'AIUsageWidget\accounts'
$script:StatePath = Join-Path $script:DataDir 'ai-state.json'
$script:LogPath = Join-Path $script:DataDir 'ai-widget.log'
$script:HistoryPath = Join-Path $script:DataDir 'ai-history.jsonl'
$script:RequestEventsPath = Join-Path $script:DataDir 'ai-request-events.jsonl'
$script:VbsPath = Join-Path $script:WidgetDir 'Start-AiUsageWidget.vbs'
$script:WakeEvent = $null
$script:LastErrorLogCount = @{}
$script:LastErrorLogCategory = @{}
. (Join-Path $script:WidgetDir 'UsageValidation.ps1')
. (Join-Path $script:WidgetDir 'SecureSnapshot.ps1')
. (Join-Path $script:WidgetDir 'WidgetProviders.ps1')
. (Join-Path $script:WidgetDir 'ApiKeyAuth.ps1')
. (Join-Path $script:WidgetDir 'GrokAccounts.ps1')
. (Join-Path $script:WidgetDir 'GeminiAntigravity.ps1')
. (Join-Path $script:WidgetDir 'KimiQuota.ps1')
. (Join-Path $script:WidgetDir 'CommandCodeQuota.ps1')
. (Join-Path $script:WidgetDir 'OpenRouterQuota.ps1')
. (Join-Path $script:WidgetDir 'DeepSeekQuota.ps1')
. (Join-Path $script:WidgetDir 'DeepSeekSettings.ps1')
. (Join-Path $script:WidgetDir 'WorkBuddyQuota.ps1')
. (Join-Path $script:WidgetDir 'WorkBuddyLogin.ps1')
. (Join-Path $script:WidgetDir 'CodexLogin.ps1')
. (Join-Path $script:WidgetDir 'ClineQuota.ps1')
. (Join-Path $script:WidgetDir 'ClaudeQuota.ps1')
. (Join-Path $script:WidgetDir 'CursorQuota.ps1')
. (Join-Path $script:WidgetDir 'ZaiQuota.ps1')
. (Join-Path $script:WidgetDir 'CopilotQuota.ps1')
. (Join-Path $script:WidgetDir 'WidgetUpdates.ps1')
. (Join-Path $script:WidgetDir 'ModelRequestRecorder.ps1')
. (Join-Path $script:WidgetDir 'UsageHistory.ps1')
. (Join-Path $script:WidgetDir 'DailyUsage.ps1')
. (Join-Path $script:WidgetDir 'UsageReport.ps1')
. (Join-Path $script:WidgetDir 'WidgetTrend.ps1')
. (Join-Path $script:WidgetDir 'WidgetConfig.ps1')
. (Join-Path $script:WidgetDir 'WidgetPalette.ps1')
. (Join-Path $script:WidgetDir 'WidgetStrings.ps1')
. (Join-Path $script:WidgetDir 'WidgetLayout.ps1')
. (Join-Path $script:WidgetDir 'WidgetFormat.ps1')

# 配置与语言包要在任何输出之前就绪：CLI 开关（-Install 等）也会用到同一套文案。
try {
    $script:Config = Read-WidgetConfig
    $script:Language = ConvertTo-WidgetLanguage $script:Config.language
    $script:WidgetStrings = Read-WidgetStrings -Language $script:Language -Dir $script:WidgetDir
} catch {
    $script:Config = Convert-WidgetConfig $null
    $script:Language = ConvertTo-WidgetLanguage 'auto'
    $script:WidgetStrings = Get-WidgetStringFallback
}

# -Theme 只覆盖本次运行；配置文件仍然由设置面板写入。
if ($PSBoundParameters.ContainsKey('Theme') -and $Theme) {
    $script:Config.theme = ConvertTo-WidgetTheme $Theme
}
if ($PSBoundParameters.ContainsKey('Layout') -and $Layout -in @('full', 'compact')) {
    $script:Config.layout = $Layout
}

$script:Mutex = $null
$script:LastOkAt = $null
$script:FetchRunning = $false
$script:FetchJob = $null
$script:WorkerSrc = $null
$script:WorkerPool = $null
$script:FetchGeneration = 0
$script:Fonts = $null
$script:Alerted = @{}
$script:LastPct = @{}
$script:LastUsagePct = @{}
$script:RowState = @{}
$script:AccountSpecs = @()
$script:CurrentSpecs = @()
$script:FailCount = @{}
$script:BackoffUntil = @{}
$script:IntervalItems = @{}
$script:IntervalExplicit = $PSBoundParameters.ContainsKey('IntervalSeconds')
$script:Drag = $false
$script:DragOffset = [System.Drawing.Point]::Empty
$script:UiScale = $null
$script:UiMetrics = $null
$script:State = @{ x = $null; y = $null; topMost = $false; interval = $null; lastSummaryDate = $null }
$script:LastCachePath = Join-Path $script:DataDir 'ai-last-cache.json'
$script:LastRowCache = @{}
$script:WidgetStartedAt = [datetime]::UtcNow
$script:LastProxyCheckAt = [datetime]::MinValue
$script:LastProxyAutoRetryAt = [datetime]::MinValue
# 配置在 CLI 文案之前就已读取，这里按主题取一次调色板：界面颜色全部来自它。
$script:Palette = Get-WidgetPalette $script:Config.theme
$script:TrendSeries = @{}
$script:CursorTokenCache = $null

function Write-WidgetLog {
    param([string]$Message)
    try {
        $line = '{0:o} {1}' -f (Get-Date).ToUniversalTime(), (Convert-SafeLogText $Message)
        Add-Content -LiteralPath $script:LogPath -Value $line -Encoding utf8
        $f = Get-Item -LiteralPath $script:LogPath
        if ($f.Length -gt 512KB) {
            $tail = Get-Content -LiteralPath $script:LogPath -Tail 800
            Set-Content -LiteralPath $script:LogPath -Value $tail -Encoding utf8
        }
    } catch { }
}

if (-not $script:DemoMode) {
    try {
        [void](Import-UsageHistoryLegacy -Path $script:HistoryPath)
        [void](Invoke-UsageHistoryRetention -Path $script:HistoryPath -RetentionDays $script:Config.historyRetentionDays -MaxBytes $script:Config.historyMaxBytes)
    } catch {
        Write-WidgetLog ('history initialize failed: ' + $_.Exception.Message)
    }
}

function Hide-ConsoleWindow {
    $refs = New-Object System.Collections.Generic.List[string]
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        foreach ($asm in @(
            [System.Windows.Forms.Panel].Assembly,
            [System.Windows.Forms.Control].Assembly,
            [System.Windows.Forms.ToolStrip].Assembly,
            [System.Drawing.Color].Assembly,
            [System.Drawing.Pen].Assembly,
            [System.ComponentModel.Component].Assembly,
            [System.Drawing.Drawing2D.GraphicsPath].Assembly
        )) {
            if ($asm -and $asm.Location -and -not $refs.Contains($asm.Location)) {
                [void]$refs.Add($asm.Location)
            }
        }
        $extraWinFormsPrim = Join-Path ([IO.Path]::GetDirectoryName([System.Windows.Forms.Panel].Assembly.Location)) 'System.Windows.Forms.Primitives.dll'
        if ((Test-Path -LiteralPath $extraWinFormsPrim) -and -not $refs.Contains($extraWinFormsPrim)) {
            [void]$refs.Add($extraWinFormsPrim)
        }
    } else {
        [void]$refs.Add('System.Windows.Forms')
        [void]$refs.Add('System.Drawing')
    }
    Add-Type -ReferencedAssemblies ($refs.ToArray()) -TypeDefinition @"
using System;
using System.Drawing;
using System.Runtime.InteropServices;
using System.Windows.Forms;
public static class NativeWin {
    [DllImport("kernel32.dll")] public static extern IntPtr GetConsoleWindow();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);
    [DllImport("dwmapi.dll")] public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
    [DllImport("user32.dll")] public static extern uint GetDpiForSystem();
    [DllImport("user32.dll")] public static extern uint GetDpiForWindow(IntPtr hwnd);
    [DllImport("user32.dll", EntryPoint="GetWindowLong")]
    private static extern int GetWindowLong32(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll", EntryPoint="GetWindowLongPtr")]
    private static extern IntPtr GetWindowLongPtr64(IntPtr hWnd, int nIndex);
    [DllImport("user32.dll", EntryPoint="SetWindowLong")]
    private static extern int SetWindowLong32(IntPtr hWnd, int nIndex, int dwNewLong);
    [DllImport("user32.dll", EntryPoint="SetWindowLongPtr")]
    private static extern IntPtr SetWindowLongPtr64(IntPtr hWnd, int nIndex, IntPtr dwNewLong);
    [DllImport("user32.dll")]
    public static extern bool SetLayeredWindowAttributes(IntPtr hwnd, uint crKey, byte bAlpha, uint dwFlags);

    private static IntPtr GetExStyle(IntPtr hwnd) {
        if (IntPtr.Size == 8) return GetWindowLongPtr64(hwnd, -20);
        return new IntPtr(GetWindowLong32(hwnd, -20));
    }
    private static IntPtr SetExStyle(IntPtr hwnd, IntPtr style) {
        if (IntPtr.Size == 8) return SetWindowLongPtr64(hwnd, -20, style);
        return new IntPtr(SetWindowLong32(hwnd, -20, style.ToInt32()));
    }
    public static bool SetClickThrough(IntPtr hwnd, bool enable, byte alpha) {
        if (hwnd == IntPtr.Zero) return false;
        try {
            long cur = GetExStyle(hwnd).ToInt64();
            const long WS_EX_LAYERED = 0x80000L;
            const long WS_EX_TRANSPARENT = 0x20L;
            if (enable) {
                bool hadLayered = (cur & WS_EX_LAYERED) != 0;
                long next = cur | WS_EX_LAYERED | WS_EX_TRANSPARENT;
                SetExStyle(hwnd, new IntPtr(next));
                if (!hadLayered || alpha == 255) {
                    SetLayeredWindowAttributes(hwnd, 0, alpha, 2); // LWA_ALPHA
                }
            } else {
                long next = cur & ~WS_EX_TRANSPARENT;
                SetExStyle(hwnd, new IntPtr(next));
            }
            return true;
        } catch {
            return false;
        }
    }
    public static bool IsClickThrough(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return false;
        try {
            return (GetExStyle(hwnd).ToInt64() & 0x20L) != 0;
        } catch {
            return false;
        }
    }
    public static bool TryEnableWin11Corners(IntPtr hwnd, int borderColorRef, bool isDark) {
        try {
            if (Environment.OSVersion.Version.Major < 10 || Environment.OSVersion.Version.Build < 22000) return false;
            int dark = isDark ? 1 : 0;
            DwmSetWindowAttribute(hwnd, 20, ref dark, 4);
            int round = 2; // DWMWCP_ROUND
            int hr = DwmSetWindowAttribute(hwnd, 33, ref round, 4);
            DwmSetWindowAttribute(hwnd, 34, ref borderColorRef, 4); // DWMWA_BORDER_COLOR
            return hr == 0;
        } catch {
            return false;
        }
    }
}
public class BufferedPanel : Panel {
    public BufferedPanel() {
        this.DoubleBuffered = true;
        this.SetStyle(ControlStyles.AllPaintingInWmPaint | ControlStyles.UserPaint | ControlStyles.OptimizedDoubleBuffer | ControlStyles.ResizeRedraw, true);
        this.UpdateStyles();
    }
}
public class ModernColorTable : ProfessionalColorTable {
    public Color BgColor;
    public Color BorderColor;
    public Color HoverColor;
    public Color SepColor;
    public ModernColorTable(Color bg, Color border, Color hover, Color sep) {
        BgColor = bg; BorderColor = border; HoverColor = hover; SepColor = sep;
        this.UseSystemColors = false;
    }
    public override Color MenuBorder { get { return BorderColor; } }
    public override Color MenuItemBorder { get { return Color.Transparent; } }
    public override Color MenuItemSelected { get { return HoverColor; } }
    public override Color MenuItemSelectedGradientBegin { get { return HoverColor; } }
    public override Color MenuItemSelectedGradientEnd { get { return HoverColor; } }
    public override Color ToolStripDropDownBackground { get { return BgColor; } }
    public override Color ImageMarginGradientBegin { get { return BgColor; } }
    public override Color ImageMarginGradientMiddle { get { return BgColor; } }
    public override Color ImageMarginGradientEnd { get { return BgColor; } }
    public override Color SeparatorDark { get { return SepColor; } }
    public override Color SeparatorLight { get { return Color.Transparent; } }
    public override Color CheckBackground { get { return HoverColor; } }
    public override Color CheckSelectedBackground { get { return HoverColor; } }
    public override Color CheckPressedBackground { get { return HoverColor; } }
    public override Color MenuStripGradientBegin { get { return BgColor; } }
    public override Color MenuStripGradientEnd { get { return BgColor; } }
}
public class ModernMenuRenderer : ToolStripProfessionalRenderer {
    public Color TextColor;
    public Color MutedColor;
    public Color AccentColor;
    public ModernMenuRenderer(ModernColorTable table, Color text, Color muted, Color accent) : base(table) {
        TextColor = text; MutedColor = muted; AccentColor = accent;
        this.RoundedEdges = true;
    }
    protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) {
        e.TextColor = e.Item.Enabled ? TextColor : MutedColor;
        base.OnRenderItemText(e);
    }
    protected override void OnRenderArrow(ToolStripArrowRenderEventArgs e) {
        e.ArrowColor = e.Item.Enabled ? MutedColor : Color.Gray;
        base.OnRenderArrow(e);
    }
    protected override void OnRenderItemCheck(ToolStripItemImageRenderEventArgs e) {
        Rectangle r = e.ImageRectangle;
        e.Graphics.SmoothingMode = System.Drawing.Drawing2D.SmoothingMode.AntiAlias;
        using (Pen p = new Pen(AccentColor, 1.8f)) {
            e.Graphics.DrawLine(p, r.Left + 3, r.Top + r.Height / 2, r.Left + r.Width / 2 - 1, r.Bottom - 4);
            e.Graphics.DrawLine(p, r.Left + r.Width / 2 - 1, r.Bottom - 4, r.Right - 3, r.Top + 4);
        }
    }
}
"@ -ErrorAction SilentlyContinue
    try { [NativeWin]::SetProcessDPIAware() | Out-Null } catch { }
    try {
        $hwnd = [NativeWin]::GetConsoleWindow()
        if ($hwnd -ne [IntPtr]::Zero) { [NativeWin]::ShowWindow($hwnd, 0) | Out-Null }
    } catch { }
}

function Send-BehindWindows {
    param($Form)
    if (-not $Form -or $Form.IsDisposed) { return }
    if ($Form.TopMost) { return }
    try {
        $hwnd = [IntPtr]$Form.Handle
        $behind = [IntPtr]1
        $flags = [uint32]0x0013
        [void][NativeWin]::SetWindowPos($hwnd, $behind, 0, 0, 0, 0, $flags)
    } catch {
        Write-WidgetLog ("zorder $($_.Exception.Message)")
    }
}

function Set-UiColor {
    param($Control, [string]$Property, [int]$Argb)
    if (-not $Control) { return }
    try {
        $color = [System.Drawing.Color]::FromArgb($Argb)
        $prop = $Control.GetType().GetProperty($Property)
        if ($prop) { $prop.SetValue($Control, $color, $null) }
    } catch {
        try { $Control.$Property = [System.Drawing.Color]::FromArgb($Argb) } catch { }
    }
}

# Every UI colour comes from the palette: a missing key paints magenta, so a
# half-themed window is impossible to miss instead of silently turning black.
function Get-WidgetColor {
    param([string]$Name)
    $rgb = $null
    try { if ($script:Palette) { $rgb = $script:Palette[$Name] } } catch { }
    if (-not $rgb) { return [System.Drawing.Color]::FromArgb(255, 0, 255) }
    return [System.Drawing.Color]::FromArgb([int]$rgb[0], [int]$rgb[1], [int]$rgb[2])
}

function Set-UiThemeColor {
    param($Control, [string]$Property, [string]$Name)
    Set-UiColor $Control $Property ((Get-WidgetColor $Name).ToArgb())
}

function Register-UiExceptionHandlers {
    try {
        [System.Windows.Forms.Application]::SetUnhandledExceptionMode(
            [System.Windows.Forms.UnhandledExceptionMode]::CatchException)
    } catch { }
    try {
        [System.Windows.Forms.Application]::add_ThreadException({
            param($sender, $e)
            try {
                $ex = $e.Exception
                Write-WidgetLog ("thread $($ex.GetType().FullName): $($ex.Message)")
            } catch { }
        })
    } catch { }
    try {
        [AppDomain]::CurrentDomain.add_UnhandledException({
            param($sender, $e)
            try { Write-WidgetLog ("unhandled $($e.ExceptionObject)") } catch { }
        })
    } catch { }
}

function Get-UsageColor {
    param([double]$Percent)
    if ($Percent -ge 90) { return (Get-WidgetColor 'Danger') }
    if ($Percent -ge 70) { return (Get-WidgetColor 'Warning') }
    return (Get-WidgetColor 'Ok')
}

function New-RoundRectPath {
    param([int]$X, [int]$Y, [int]$W, [int]$H, [int]$R)
    $p = New-Object System.Drawing.Drawing2D.GraphicsPath
    $d = [Math]::Min($R * 2, [Math]::Min($W, $H))
    $p.AddArc($X, $Y, $d, $d, 180, 90)
    $p.AddArc($X + $W - $d, $Y, $d, $d, 270, 90)
    $p.AddArc($X + $W - $d, $Y + $H - $d, $d, $d, 0, 90)
    $p.AddArc($X, $Y + $H - $d, $d, $d, 90, 90)
    $p.CloseFigure()
    return $p
}

function Format-CacheStamp {
    param([datetime]$Dt)
    $local = $Dt.ToLocalTime()
    if ($local.Date -eq [datetime]::Now.Date) { return $local.ToString('HH:mm') }
    return $local.ToString('MM/dd HH:mm')
}

function Read-LastRowCache {
    if (-not $script:LastCachePath -or -not (Test-Path -LiteralPath $script:LastCachePath)) { return }
    try {
        $raw = Get-Content -LiteralPath $script:LastCachePath -Raw -Encoding utf8 | ConvertFrom-Json
        if (-not $raw) { return }
        $map = @{}
        foreach ($prop in $raw.PSObject.Properties) {
            $id = [string]$prop.Name
            $v = $prop.Value
            if (-not $id -or -not $v) { continue }
            $map[$id] = @{
                percent         = $(if ($null -ne $v.percent) { [double]$v.percent } else { 0.0 })
                display         = $(if ($null -ne $v.display) { [string]$v.display } else { '' })
                burstRemaining  = $(if ($null -ne $v.burstRemaining) { [Nullable[double]][double]$v.burstRemaining } else { $null })
                weeklyRemaining = $(if ($null -ne $v.weeklyRemaining) { [Nullable[double]][double]$v.weeklyRemaining } else { $null })
                burstResetText  = $(if ($null -ne $v.burstResetText) { [string]$v.burstResetText } else { '' })
                weeklyResetText = $(if ($null -ne $v.weeklyResetText) { [string]$v.weeklyResetText } else { '' })
                detail          = $(if ($null -ne $v.detail) { [string]$v.detail } else { '' })
                cachedAt        = $(if ($v.cachedAt) { [string]$v.cachedAt } else { '' })
            }
        }
        $script:LastRowCache = $map
    } catch {
        Write-WidgetLog ('last cache ignored: ' + (Convert-SafeLogText $_.Exception.Message 120))
    }
}

function Save-LastRowCache {
    if (-not $script:LastCachePath -or $script:DemoMode) { return }
    try {
        $out = [ordered]@{}
        foreach ($k in ($script:LastRowCache.Keys | Sort-Object)) {
            $e = $script:LastRowCache[$k]
            if (-not $e) { continue }
            $out[$k] = [ordered]@{
                percent         = $e.percent
                display         = $e.display
                burstRemaining  = $e.burstRemaining
                weeklyRemaining = $e.weeklyRemaining
                burstResetText  = $e.burstResetText
                weeklyResetText = $e.weeklyResetText
                detail          = $e.detail
                cachedAt        = $e.cachedAt
            }
        }
        $json = $out | ConvertTo-Json -Depth 4
        $tmp = "$script:LastCachePath.tmp"
        [IO.File]::WriteAllText($tmp, ($json.TrimEnd("`r", "`n") + "`n"), [Text.UTF8Encoding]::new($false))
        Move-Item -LiteralPath $tmp -Destination $script:LastCachePath -Force
    } catch {
        Write-WidgetLog ('last cache save failed: ' + (Convert-SafeLogText $_.Exception.Message 120))
    }
}

function Get-LocalLoopbackProxyEndpoint {
    try {
        $reg = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop
        if ([int]$reg.ProxyEnable -ne 1) { return $null }
        $server = ([string]$reg.ProxyServer).Trim()
        if (-not $server) { return $null }
        if ($server -match '(?:^|;)\s*(?:https?=)?\s*(127\.0\.0\.1|localhost):(\d{1,5})\s*(?:;|$)') {
            return @{ Host = '127.0.0.1'; Port = [int]$Matches[2] }
        }
    } catch { }
    return $null
}

function Test-TcpPortFast {
    param([string]$HostName, [int]$Port, [int]$TimeoutMs = 80)
    $tcp = $null
    try {
        $tcp = New-Object System.Net.Sockets.TcpClient
        $ar = $tcp.BeginConnect($HostName, $Port, $null, $null)
        if ($ar.AsyncWaitHandle.WaitOne($TimeoutMs, $false) -and $tcp.Connected) {
            return $true
        }
    } catch { } finally {
        if ($tcp) { try { $tcp.Close() } catch { } }
    }
    return $false
}

function Read-State {
    if (-not (Test-Path -LiteralPath $script:StatePath)) { return }
    try {
        $raw = Get-Content -LiteralPath $script:StatePath -Raw -Encoding utf8 | ConvertFrom-Json
        if ($null -ne $raw.x) { $script:State.x = [int]$raw.x }
        if ($null -ne $raw.y) { $script:State.y = [int]$raw.y }
        if ($null -ne $raw.topMost) { $script:State.topMost = [bool]$raw.topMost }
        else { $script:State.topMost = $false }
        if ($raw.interval) { $script:State.interval = [int]$raw.interval }
        if ($raw.lastSummaryDate) { $script:State.lastSummaryDate = [string]$raw.lastSummaryDate }
    } catch { }
}

function Save-State {
    param($Form)
    try {
        if ($script:DemoMode) { return }
        if ($Form) {
            $script:State.x = $Form.Left
            $script:State.y = $Form.Top
            $script:State.topMost = [bool]$Form.TopMost
        }
        $json = @{
            x = $script:State.x
            y = $script:State.y
            topMost = $script:State.topMost
        }
        if ($script:State.interval) { $json.interval = [int]$script:State.interval }
        if ($script:State.lastSummaryDate) { $json.lastSummaryDate = [string]$script:State.lastSummaryDate }
        $json = $json | ConvertTo-Json -Compress
        $tmp = "$script:StatePath.tmp"
        Set-Content -LiteralPath $tmp -Value $json -Encoding utf8
        Move-Item -LiteralPath $tmp -Destination $script:StatePath -Force
    } catch { }
}

function Get-HttpStatusCode {
    param($ErrorRecord)
    try {
        if ($ErrorRecord.Exception.Response) { return [int]$ErrorRecord.Exception.Response.StatusCode }
    } catch { }
    $msg = [string]$ErrorRecord.Exception.Message
    try {
        if ($ErrorRecord.Exception.InnerException) {
            $msg = $msg + ' ' + $ErrorRecord.Exception.InnerException.Message
        }
    } catch { }
    if ($msg -match 'HTTP (\d{3})\b') { return [int]$Matches[1] }
    if ($msg -match 'status code does not indicate success: (\d{3})') { return [int]$Matches[1] }
    return $null
}

# HttpClient can ignore -TimeoutSec on STA/MTA edges. Run each request in a
# nested runspace with a hard WaitOne so one slow provider cannot stall the worker.
function Invoke-WidgetRest {
    param(
        [ValidateSet('Get', 'Post')]$Method = 'Get',
        [Parameter(Mandatory)][string]$Uri,
        [hashtable]$Headers,
        $Body,
        [string]$ContentType,
        [int]$TimeoutSec = $(if ($script:Config -and $script:Config.requestTimeoutSeconds) { [int]$script:Config.requestTimeoutSeconds } else { 25 })
    )
    $Uri = Assert-TrustedHttpsHost $Uri
    $rs = [runspacefactory]::CreateRunspace()
    $rs.ApartmentState = 'MTA'
    $rs.ThreadOptions = 'ReuseThread'
    $rs.Open()
    $ps = [powershell]::Create()
    $ps.Runspace = $rs
    $inner = {
        param($Method, $Uri, $Headers, $Body, $ContentType, $TimeoutSec)
        $directHosts = @('api.deepseek.com', 'api.kimi.com', 'auth.kimi.com', 'open.bigmodel.cn')
        $uriHost = ''
        try { $uriHost = ([uri]$Uri).DnsSafeHost.ToLowerInvariant() } catch { }
        $preferDirect = ($uriHost -in $directHosts)

        $invokeDirectHttp = {
            Add-Type -AssemblyName System.Net.Http
            $handler = New-Object System.Net.Http.HttpClientHandler
            $handler.UseProxy = $false
            $handler.AllowAutoRedirect = $true
            $client = New-Object System.Net.Http.HttpClient($handler)
            $client.Timeout = [TimeSpan]::FromSeconds([Math]::Max(1, $TimeoutSec))
            $req = $null; $resp = $null
            try {
                $httpMethod = if ($Method -eq 'Post') { [System.Net.Http.HttpMethod]::Post } else { [System.Net.Http.HttpMethod]::Get }
                $req = New-Object System.Net.Http.HttpRequestMessage($httpMethod, $Uri)
                if ($Headers) {
                    foreach ($hk in $Headers.Keys) {
                        if ($hk -ieq 'Content-Type') { continue }
                        [void]$req.Headers.TryAddWithoutValidation([string]$hk, [string]$Headers[$hk])
                    }
                }
                if ($null -ne $Body -and $Method -eq 'Post') {
                    $ct = if ($ContentType) { $ContentType } else { 'application/json' }
                    $media = ($ct -split ';')[0].Trim()
                    $req.Content = New-Object System.Net.Http.StringContent([string]$Body, [Text.Encoding]::UTF8, $media)
                }
                $resp = $client.SendAsync($req).GetAwaiter().GetResult()
                $code = [int]$resp.StatusCode
                if ($code -lt 200 -or $code -ge 300) {
                    throw ("HTTP {0} {1}" -f $code, $resp.ReasonPhrase)
                }
                $bytes = $resp.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult()
                if (-not $bytes -or $bytes.Length -eq 0) { return $null }
                $text = [Text.Encoding]::UTF8.GetString($bytes)
                if (-not $text.Trim()) { return $null }
                return ($text | ConvertFrom-Json)
            } finally {
                if ($resp) { $resp.Dispose() }
                if ($req) { $req.Dispose() }
                $client.Dispose()
                $handler.Dispose()
            }
        }

        if ($preferDirect) {
            try {
                return (& $invokeDirectHttp)
            } catch {
                $dMsg = [string]$_.Exception.Message
                if ($dMsg -match '^HTTP \d{3}\b') { throw }
                # Fallback to system proxy only when direct domestic connect fails without HTTP status
            }
        }

        $p = @{
            Method     = $Method
            Uri        = $Uri
            TimeoutSec = $TimeoutSec
        }
        if ($Headers) { $p.Headers = $Headers }
        if ($null -ne $Body) {
            $p.Body = $Body
            if ($ContentType) { $p.ContentType = $ContentType }
        }
        for ($attempt = 1; $attempt -le 2; $attempt++) {
            try {
                return (Invoke-RestMethod @p)
            } catch {
                $code = $null
                try { if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode } } catch { }
                $msg = [string]$_.Exception.Message
                if ($code) { throw ("HTTP {0} {1}" -f $code, $msg) }
                if ($attempt -eq 1 -and $msg -match '(?i)EOF|0 bytes|transport stream|connection.*closed|connection.*reset') {
                    Start-Sleep -Milliseconds 600
                    continue
                }
                throw
            }
        }
    }
    [void]$ps.AddScript($inner)
    [void]$ps.AddArgument($Method)
    [void]$ps.AddArgument($Uri)
    [void]$ps.AddArgument($Headers)
    [void]$ps.AddArgument($Body)
    [void]$ps.AddArgument($ContentType)
    [void]$ps.AddArgument($TimeoutSec)
    try {
        $handle = $ps.BeginInvoke()
        $ok = $handle.AsyncWaitHandle.WaitOne([int](($TimeoutSec + 5) * 1000))
        if (-not $ok) {
            try { $ps.Stop() } catch { }
            throw '请求超时'
        }
        $result = $null
        try {
            $result = $ps.EndInvoke($handle)
        } catch {
            $ex = $_.Exception
            while ($ex.InnerException -and $ex.Message -match 'EndInvoke') {
                $ex = $ex.InnerException
            }
            throw $ex.Message
        }
        if ($ps.HadErrors) {
            $err = $null
            try { $err = $ps.Streams.Error | Select-Object -First 1 } catch { }
            if ($err -and $err.Exception) {
                $ex = $err.Exception
                while ($ex.InnerException -and $ex.Message -match 'EndInvoke') { $ex = $ex.InnerException }
                throw $ex.Message
            }
            if ($err) { throw $err.ToString() }
            throw '请求失败'
        }
        if ($result.Count -eq 1) { return $result[0] }
        return $result
    } finally {
        $ps.Dispose()
        $rs.Dispose()
    }
}

# --- Grok ---

function Get-ProductLabel {
    param([string]$Name)
    switch -Regex ($Name) {
        'Build'   { 'Build'; break }
        'Chat'    { 'Chat'; break }
        'Imagine' { 'Imagine'; break }
        'Voice'   { 'Voice'; break }
        'API|Api' { 'API'; break }
        default   { $Name }
    }
}

function Read-GrokAuth {
    param([string]$Path = $script:GrokAuthPath)
    Read-GrokAuthFromFile -Path $Path
}

function Set-GrokAuthFields {
    param($Raw, [string]$KeyName, [string]$AccessToken, [string]$RefreshToken, [datetime]$ExpiresAt)
    $entry = if ($KeyName -and $Raw.PSObject.Properties[$KeyName]) {
        $Raw.PSObject.Properties[$KeyName].Value
    } else {
        $null
    }
    if (-not $entry) { throw 'Grok 登录文件缺少账号条目' }
    [void]($entry.key = $AccessToken)
    if ($RefreshToken) { [void]($entry.refresh_token = $RefreshToken) }
    $expires = $ExpiresAt.ToUniversalTime().ToString('o')
    if ($entry.PSObject.Properties['expires_at']) { $entry.expires_at = $expires }
    else { Add-Member -InputObject $entry -NotePropertyName expires_at -NotePropertyValue $expires -Force }
    return $Raw
}

function Save-GrokAuth {
    param($Auth, [string]$AccessToken, [string]$RefreshToken, [datetime]$ExpiresAt)
    $path = $Auth.Path
    if (-not $path) { $path = $script:GrokAuthPath }
    if ($path -like '*.snapshot') {
        $raw = Update-SecureSnapshot -Provider grok -AccountId $Auth.AccountId -Update {
            param($current)
            $currentAuth = Convert-GrokRawAuth -Raw $current -Path $path
            Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
            return (Set-GrokAuthFields -Raw $current -KeyName $Auth.KeyName -AccessToken $AccessToken -RefreshToken $RefreshToken -ExpiresAt $ExpiresAt)
        }
        $entry = if ($Auth.KeyName -and $raw.PSObject.Properties[$Auth.KeyName]) { $raw.PSObject.Properties[$Auth.KeyName].Value } else { $null }
        if (-not $entry) { throw 'Grok 受保护凭据缺少账号条目' }
    } else {
        try {
            $raw = Update-JsonFile -Path $path -Update {
                param($current)
                $currentAuth = Convert-GrokRawAuth -Raw $current -Path $path
                Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
                return (Set-GrokAuthFields -Raw $current -KeyName $Auth.KeyName -AccessToken $AccessToken -RefreshToken $RefreshToken -ExpiresAt $ExpiresAt)
            }
        } catch {
            if (-not (Test-CredentialAccountChanged $_) -and -not (Test-CredentialStale $_)) { throw }
            if (Test-CredentialStale $_) {
                Write-WidgetLog ('grok active credential is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
                return
            }
            $snapPath = Get-GrokSnapshotPath $Auth.AccountId
            if (Test-Path -LiteralPath $snapPath) {
                $raw = Update-SecureSnapshot -Provider grok -AccountId $Auth.AccountId -Update {
                    param($current)
                    $currentAuth = Convert-GrokRawAuth -Raw $current -Path $snapPath
                    Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
                    return (Set-GrokAuthFields -Raw $current -KeyName $Auth.KeyName -AccessToken $AccessToken -RefreshToken $RefreshToken -ExpiresAt $ExpiresAt)
                }
            } else {
                $raw = Set-GrokAuthFields -Raw $Auth.Raw -KeyName $Auth.KeyName -AccessToken $AccessToken -RefreshToken $RefreshToken -ExpiresAt $ExpiresAt
                [void](Write-SecureSnapshot -Provider grok -AccountId $Auth.AccountId -Value $raw)
            }
            $Auth.Path = $snapPath
            Write-WidgetLog ('grok active credential changed; refreshed result stored in account snapshot {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
        }
    }
    $entry = if ($Auth.KeyName -and $raw.PSObject.Properties[$Auth.KeyName]) { $raw.PSObject.Properties[$Auth.KeyName].Value } else { $null }
    if (-not $entry) { throw 'Grok 登录文件缺少账号条目' }
    $Auth.Raw = $raw
    $Auth.Entry = $entry
    if ($Auth.Path -notlike '*.snapshot' -and $Auth.AccountId) {
        $snapPath = Get-GrokSnapshotPath $Auth.AccountId
        if (Test-Path -LiteralPath $snapPath) {
            [void](Update-SecureSnapshot -Provider grok -AccountId $Auth.AccountId -Update {
                param($current)
                $currentAuth = Convert-GrokRawAuth -Raw $current -Path $snapPath
                Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
                return (Set-GrokAuthFields -Raw $current -KeyName $Auth.KeyName -AccessToken $AccessToken -RefreshToken $RefreshToken -ExpiresAt $ExpiresAt)
            })
        }
    }
    [void](Set-CredentialVersion -Auth $Auth -AccessToken $AccessToken -RefreshToken $RefreshToken -AccountId $Auth.AccountId)
}

function Update-GrokToken {
    param($Auth)
    if (-not $Auth.RefreshToken -or -not $Auth.ClientId) {
        throw '登录已过期，请运行 grok login'
    }
    $body = @{
        grant_type    = 'refresh_token'
        refresh_token = $Auth.RefreshToken
        client_id     = $Auth.ClientId
    }
    $resp = Invoke-WidgetRest -Method Post -Uri 'https://auth.x.ai/oauth2/token' -Body $body -ContentType 'application/x-www-form-urlencoded'
    if (-not $resp.access_token) { throw '刷新令牌失败，请运行 grok login' }
    $expiresIn = Assert-PositiveFiniteNumber $resp.expires_in 'Grok expires_in'
    $expires = [datetime]::UtcNow.AddSeconds($expiresIn)
    $newRefresh = if ($resp.refresh_token) { [string]$resp.refresh_token } else { $Auth.RefreshToken }
    Save-GrokAuth -Auth $Auth -AccessToken $resp.access_token -RefreshToken $newRefresh -ExpiresAt $expires
    $Auth.Token = [string]$resp.access_token
    $Auth.RefreshToken = $newRefresh
    $Auth.ExpiresAt = $expires
    Write-WidgetLog ('grok token refreshed for {0}' -f (Get-GrokRowName $Auth))
    return $Auth
}

function Sync-GrokAuthFromDisk {
    param($Auth)
    $path = $Auth.Path
    if (-not $path) { $path = $script:GrokAuthPath }
    $fresh = Read-GrokAuthFromFile -Path $path
    if (-not $fresh) { return $false }
    if ([string]$fresh.AccountId -ne [string]$Auth.AccountId) { return $false }
    $changed = ($fresh.Token -ne $Auth.Token)
    $Auth.Token = $fresh.Token
    $Auth.RefreshToken = $fresh.RefreshToken
    $Auth.ClientId = $fresh.ClientId
    $Auth.ExpiresAt = $fresh.ExpiresAt
    $Auth.Raw = $fresh.Raw
    $Auth.Entry = $fresh.Entry
    $Auth.KeyName = $fresh.KeyName
    $Auth.Email = $fresh.Email
    $Auth.AccountId = $fresh.AccountId
    $Auth.Path = $fresh.Path
    [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.Token -RefreshToken $Auth.RefreshToken -AccountId $Auth.AccountId)
    return $changed
}

function Get-GrokAuthHeaders {
    param($Auth)
    return @{
        Authorization      = "Bearer $($Auth.Token)"
        'x-xai-token-auth' = 'xai-grok-cli'
        Accept             = 'application/json'
        'User-Agent'       = 'grok-usage-widget'
    }
}

function Invoke-GrokGet {
    param($Auth, [string]$Url)
    try {
        return Invoke-WidgetRest -Method Get -Uri $Url -Headers (Get-GrokAuthHeaders $Auth)
    } catch {
        $code = Get-HttpStatusCode $_
        if ($code -notin 401, 403) { throw }
        try {
            if (Sync-GrokAuthFromDisk $Auth) {
                return Invoke-WidgetRest -Method Get -Uri $Url -Headers (Get-GrokAuthHeaders $Auth)
            }
        } catch { }
        $Auth = Update-GrokToken -Auth $Auth
        return Invoke-WidgetRest -Method Get -Uri $Url -Headers (Get-GrokAuthHeaders $Auth)
    }
}

function Get-GrokUsageSnapshot {
    param($Auth)
    if (-not $Auth) { $Auth = Read-GrokAuthFromFile -Path $script:GrokAuthPath }
    $auth = $Auth
    if ($auth.ExpiresAt -and $auth.ExpiresAt.ToUniversalTime() -lt [datetime]::UtcNow.AddMinutes(2)) {
        try { $auth = Update-GrokToken -Auth $auth } catch {
            Write-WidgetLog "grok preemptive refresh failed: $($_.Exception.Message)"
            throw
        }
    }

    $credits = Invoke-GrokGet -Auth $auth -Url 'https://cli-chat-proxy.grok.com/v1/billing?format=credits'
    $cfg = $credits.config
    if (-not $cfg) { throw '用量接口没有返回 config' }

    $pct = $null
    if ($null -ne $cfg.creditUsagePercent) {
        $pct = Assert-UsagePercent $cfg.creditUsagePercent 'Grok creditUsagePercent'
    } elseif ($cfg.onDemandCap -and $null -ne $cfg.onDemandCap.val -and (Test-FiniteNumber $cfg.onDemandCap.val) -and [double]$cfg.onDemandCap.val -gt 0) {
        if (-not $cfg.onDemandUsed -or $null -eq $cfg.onDemandUsed.val -or -not (Test-FiniteNumber $cfg.onDemandUsed.val)) {
            throw 'Grok 用量接口缺少 onDemandUsed'
        }
        $used = [double]$cfg.onDemandUsed.val
        if ($used -lt 0) { throw 'Grok onDemandUsed 无效' }
        $pct = Assert-UsagePercent ([Math]::Round(100.0 * $used / [double]$cfg.onDemandCap.val, 1)) 'Grok calculated percent'
    } else {
        throw 'Grok 用量接口缺少 creditUsagePercent'
    }

    $end = $null
    if ($cfg.currentPeriod) { $end = Convert-ApiTime $cfg.currentPeriod.end }
    if (-not $end) { $end = Convert-ApiTime $cfg.billingPeriodEnd }

    $products = @()
    if ($cfg.productUsage) {
        foreach ($p in @($cfg.productUsage)) {
            $productPercent = Convert-OptionalNumber $p.usagePercent 'Grok product usagePercent'
            if ($null -eq $productPercent) { continue }
            $products += [pscustomobject]@{
                Name    = Get-ProductLabel ([string]$p.product)
                Percent = Assert-UsagePercent $productPercent 'Grok product usagePercent'
            }
        }
    }

    $prepaid = 0
    if ($cfg.prepaidBalance -and $null -ne $cfg.prepaidBalance.val) { $prepaid = [int]$cfg.prepaidBalance.val }

    [pscustomobject]@{
        Percent      = [Math]::Round($pct, 1)
        PeriodEnd    = $end
        Products     = $products
        PrepaidCents = $prepaid
        FetchedAt    = [datetime]::Now
    }
}

# --- Kimi ---

function Get-KimiHosts {
    $oauth = 'https://auth.kimi.com'
    $base = 'https://api.kimi.com/coding/v1'
    $region = ''
    if (Test-Path -LiteralPath $script:KimiRegionPath) {
        try { $region = (Get-Content -LiteralPath $script:KimiRegionPath -Raw -Encoding utf8).Trim() } catch { }
    }
    if ($region -match 'global') {
        $oauth = 'https://auth.kimi.ai'
        $base = 'https://api.kimi.ai/coding/v1'
    }
    if ($env:KIMI_CODE_OAUTH_HOST) { $oauth = $env:KIMI_CODE_OAUTH_HOST }
    if ($env:KIMI_CODE_BASE_URL) { $base = $env:KIMI_CODE_BASE_URL }
    $oauth = Resolve-TrustedHttpsEndpoint $oauth @('auth.kimi.com', 'auth.kimi.ai')
    $base = Resolve-TrustedHttpsEndpoint $base @('api.kimi.com', 'api.kimi.ai')
    [pscustomobject]@{
        OAuthHost = $oauth.TrimEnd('/')
        BaseUrl   = $base.TrimEnd('/')
    }
}

function Find-MatchingSnapshotAccount {
    param($Active, $Snapshots)
    if (-not $Active) { return $null }
    foreach ($snap in @($Snapshots)) {
        if (-not $snap) { continue }
        if ($Active.AccountId -and $snap.AccountId -and [string]$snap.AccountId -eq [string]$Active.AccountId) {
            return [string]$snap.AccountId
        }
        $activeRefresh = if ($Active.RefreshToken) { [string]$Active.RefreshToken } elseif ($Active.Refresh) { [string]$Active.Refresh } else { $null }
        $snapRefresh = if ($snap.RefreshToken) { [string]$snap.RefreshToken } elseif ($snap.Refresh) { [string]$snap.Refresh } else { $null }
        if ($activeRefresh -and $snapRefresh -and $activeRefresh -eq $snapRefresh) { return [string]$snap.AccountId }
    }
    return [string]$Active.AccountId
}

function Get-ProviderRowId {
    param($Auth, [string]$Kind)
    $fingerprint = Get-AccountFingerprint -AccountId ([string]$Auth.AccountId) -Prefix 'acct'
    if ($fingerprint) { return ('{0}-{1}' -f $Kind, $fingerprint) }
    return ($Kind + '-unknown')
}

function Get-ProviderRowName {
    param($Auth, [string]$Prefix, [string]$Fallback)
    $fingerprint = Get-AccountFingerprint -AccountId ([string]$Auth.AccountId) -Prefix $Prefix
    if ($fingerprint) { return $fingerprint }
    return $Fallback
}

function Add-CurrentSnapshotAccount {
    param(
        [Parameter(Mandatory)][string]$Provider,
        $Auth,
        [string]$Name
    )
    if (-not $Auth -or -not $Auth.AccountId -or $null -eq $Auth.Raw) {
        Write-Host (T 'cli.accountMissing')
        return [pscustomobject]@{ Status = 'missing'; Name = $null; Path = $null }
    }
    if (-not $Name) { $Name = [string]$Auth.AccountId }
    $snapPath = Get-SecureSnapshotPath -Provider $Provider -AccountId ([string]$Auth.AccountId)
    $existed = Test-Path -LiteralPath $snapPath
    [void](Write-SecureSnapshot -Provider $Provider -AccountId ([string]$Auth.AccountId) -Value $Auth.Raw)
    $status = if ($existed) { 'same-account' } else { 'registered' }
    Write-Host (T 'cli.registered' @($Name, $snapPath))
    if (Get-Command Write-WidgetLog -ErrorAction SilentlyContinue) {
        Write-WidgetLog ("snapshot {0} {1} status={2}" -f $Provider, $Name, $status)
    }
    return [pscustomobject]@{ Status = $status; Name = $Name; Path = $snapPath }
}

function Show-AccountRegistration {
    param($Result)
    try {
        if (-not $script:Ui -or -not $script:Ui.Tray) { return }
        if ($Result.Status -eq 'same-account') {
            $script:Ui.Tray.ShowBalloonTip(8000, (T 'app.title'), (T 'cli.accountSame' @($Result.Name)), [System.Windows.Forms.ToolTipIcon]::Warning)
        } elseif ($Result.Status -eq 'registered') {
            $script:Ui.Tray.ShowBalloonTip(6000, (T 'app.title'), (T 'cli.accountRegistered' @($Result.Name)), [System.Windows.Forms.ToolTipIcon]::Info)
        } else {
            $script:Ui.Tray.ShowBalloonTip(8000, (T 'app.title'), (T 'cli.accountMissing'), [System.Windows.Forms.ToolTipIcon]::Warning)
        }
    } catch { }
}

function Get-KimiAccountId {
    param($Raw)
    if (-not $Raw) { return $null }
    foreach ($name in @('user_id', 'userId', 'account_id', 'accountId', 'email')) {
        $prop = $Raw.PSObject.Properties[$name]
        if ($prop -and [string]$prop.Value) { return ([string]$prop.Value).Trim().ToLowerInvariant() }
    }
    if ($Raw.refresh_token) { return ('refresh:' + (Get-AccountFingerprint -AccountId ([string]$Raw.refresh_token) -Prefix 'tok')) }
    return $null
}

function Convert-KimiRawAuth {
    param($Raw, [string]$Path, [string]$Source)
    if (-not $Raw -or -not $Raw.access_token -or -not $Raw.refresh_token) {
        throw 'kimi-code.json 中没有可用的登录凭证，请重新登录'
    }
    $exp = $null
    if ($Raw.expires_at) {
        try { $exp = [DateTimeOffset]::FromUnixTimeSeconds([long]$Raw.expires_at).UtcDateTime } catch { }
    }
    $accountId = Get-KimiAccountId $Raw
    if (-not $accountId) { throw 'missing-credential' }
    $authObject = [pscustomobject]@{
        Token     = [string]$Raw.access_token
        Refresh   = [string]$Raw.refresh_token
        ExpiresAt = $exp
        AccountId = $accountId
        Path      = $Path
        Source    = $Source
        Raw       = $Raw
    }
    return (Set-CredentialVersion -Auth $authObject -AccessToken $authObject.Token -RefreshToken $authObject.Refresh -AccountId $accountId)
}

function Set-KimiAuthFields {
    param($Raw, [string]$Token, [string]$Refresh, [datetime]$ExpiresAt)
    if (-not $Raw) { throw 'Kimi credential is missing' }
    $Raw.access_token = $Token
    $Raw.refresh_token = $Refresh
    if ($ExpiresAt) {
        $Raw.expires_at = [long][DateTimeOffset]::new($ExpiresAt.ToUniversalTime()).ToUnixTimeSeconds()
    }
    return $Raw
}

function Save-KimiSnapshot {
    param($Auth)
    if (-not $Auth -or -not $Auth.AccountId) { throw 'Kimi snapshot is missing an account id' }
    $path = Get-SecureSnapshotPath -Provider kimi -AccountId $Auth.AccountId
    if (Test-Path -LiteralPath $path) {
        try {
            return (Update-SecureSnapshot -Provider kimi -AccountId $Auth.AccountId -Update {
                param($current)
                $currentAuth = Convert-KimiRawAuth -Raw $current -Path $path -Source 'snapshot'
                Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.Refresh
                return (Set-KimiAuthFields -Raw $current -Token $Auth.Token -Refresh $Auth.Refresh -ExpiresAt $Auth.ExpiresAt)
            })
        } catch {
            if (Test-CredentialStale $_) {
                Write-WidgetLog ('kimi snapshot is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
                return $Auth.Raw
            }
            throw
        }
    }
    $raw = Set-KimiAuthFields -Raw $Auth.Raw -Token $Auth.Token -Refresh $Auth.Refresh -ExpiresAt $Auth.ExpiresAt
    [void](Write-SecureSnapshot -Provider kimi -AccountId $Auth.AccountId -Value $raw)
    return $raw
}

function Read-KimiAuthFromFile {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { throw 'missing-credential' }
    if ($Path -like '*.snapshot') {
        $raw = Read-SecureSnapshot -Path $Path
        $source = 'snapshot'
    } else {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
        $source = 'file'
    }
    return (Convert-KimiRawAuth -Raw $raw -Path $Path -Source $source)
}

function Read-KimiAuth {
    if (-not (Test-Path -LiteralPath $script:KimiCredPath)) {
        throw '未找到 ~/.kimi-code/credentials/kimi-code.json，请先运行 kimi 登录'
    }
    return (Read-KimiAuthFromFile -Path $script:KimiCredPath)
}

function Get-KimiSnapshotAuths {
    $list = @()
    foreach ($file in @(Get-SecureSnapshotFiles -Provider kimi)) {
        try { $list += Read-KimiAuthFromFile -Path $file.FullName } catch { }
    }
    return @($list)
}

function Get-KimiAccounts {
    $active = $null
    try { if (Test-Path -LiteralPath $script:KimiCredPath) { $active = Read-KimiAuth } } catch { $active = $null }
    if ($active) {
        $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots (Get-KimiSnapshotAuths)
        if ($matched) { $active.AccountId = $matched }
    }
    return @(Get-MergedProviderAccounts -Provider kimi -Active $active -ReadPath {
        param($Path)
        Read-KimiAuthFromFile -Path $Path
    })
}

function Sync-ActiveKimiSnapshot {
    if (-not $script:KimiCredPath -or -not (Test-Path -LiteralPath $script:KimiCredPath)) { return }
    $active = $null
    try { $active = Read-KimiAuth } catch { return }
    if (-not $active -or -not $active.Raw) { return }
    $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots (Get-KimiSnapshotAuths)
    if ($matched) { $active.AccountId = $matched }
    if (-not $active.AccountId) { return }
    [void](Write-SecureSnapshot -Provider kimi -AccountId $active.AccountId -Value $active.Raw)
}

function Add-CurrentKimiAccount {
    $active = $null
    try { if (Test-Path -LiteralPath $script:KimiCredPath) { $active = Read-KimiAuth } } catch { }
    if ($active) {
        $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots (Get-KimiSnapshotAuths)
        if ($matched) { $active.AccountId = $matched }
    }
    return (Add-CurrentSnapshotAccount -Provider kimi -Auth $active -Name $(if ($active) { Get-ProviderRowName $active 'Kimi' 'Kimi' } else { $null }))
}

function Save-KimiAuth {
    param($Auth)
    if (-not $Auth) { return }
    $source = [string]$Auth.Source
    if (-not $source -and [string]$Auth.Path -like '*.snapshot') { $source = 'snapshot' }
    if ($source -eq 'snapshot') {
        $Auth.Raw = Save-KimiSnapshot $Auth
        [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.Token -RefreshToken $Auth.Refresh -AccountId $Auth.AccountId)
        return
    }
    try {
        $raw = Update-JsonFile -Path $script:KimiCredPath -Update {
            param($current)
            $currentAuth = Convert-KimiRawAuth -Raw $current -Path $script:KimiCredPath -Source 'file'
            Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.Refresh
            return (Set-KimiAuthFields -Raw $current -Token $Auth.Token -Refresh $Auth.Refresh -ExpiresAt $Auth.ExpiresAt)
        }
    } catch {
        if (-not (Test-CredentialAccountChanged $_) -and -not (Test-CredentialStale $_)) { throw }
        if (Test-CredentialStale $_) {
            Write-WidgetLog ('kimi active credential is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
            return
        }
        $Auth.Raw = Set-KimiAuthFields -Raw $Auth.Raw -Token $Auth.Token -Refresh $Auth.Refresh -ExpiresAt $Auth.ExpiresAt
        $Auth.Path = Get-SecureSnapshotPath -Provider kimi -AccountId $Auth.AccountId
        $Auth.Source = 'snapshot'
        $Auth.Raw = Save-KimiSnapshot $Auth
        [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.Token -RefreshToken $Auth.Refresh -AccountId $Auth.AccountId)
        Write-WidgetLog ('kimi active credential changed; refreshed result stored in account snapshot {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
        return
    }
    $Auth.Raw = $raw
    $Auth.Raw = Save-KimiSnapshot $Auth
    [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.Token -RefreshToken $Auth.Refresh -AccountId $Auth.AccountId)
}

function Update-KimiToken {
    param($Auth)
    $hosts = Get-KimiHosts
    $body = @{
        client_id     = $script:KimiOAuthClientId
        grant_type    = 'refresh_token'
        refresh_token = $Auth.Refresh
    }
    $resp = Invoke-WidgetRest -Method Post -Uri "$($hosts.OAuthHost)/api/oauth/token" -Body $body -ContentType 'application/x-www-form-urlencoded'
    if (-not $resp.access_token) { throw '刷新令牌失败，请重新运行 kimi 登录' }
    $expiresIn = Assert-PositiveFiniteNumber $resp.expires_in 'Kimi expires_in'
    $expires = [datetime]::UtcNow.AddSeconds($expiresIn)
    $newRefresh = if ($resp.refresh_token) { [string]$resp.refresh_token } else { $Auth.Refresh }
    $Auth.Token = [string]$resp.access_token
    $Auth.Refresh = $newRefresh
    $Auth.ExpiresAt = $expires
    Save-KimiAuth $Auth
    Write-WidgetLog 'kimi token refreshed'
    return $Auth
}

function Invoke-KimiGet {
    param($Auth, [string]$Url)
    $headers = @{
        Authorization = "Bearer $($Auth.Token)"
        Accept        = 'application/json'
        'User-Agent'  = 'kimi-usage-widget'
    }
    try {
        return Invoke-WidgetRest -Method Get -Uri $Url -Headers $headers
    } catch {
        $code = Get-HttpStatusCode $_
        if ($code -notin 401, 403) { throw }
        if ([string]$Auth.Source -ne 'snapshot') {
            try {
                $fresh = Read-KimiAuth
                if ([string]$fresh.AccountId -eq [string]$Auth.AccountId -and $fresh.Token -and $fresh.Token -ne $Auth.Token) {
                    $Auth.Token = $fresh.Token
                    $Auth.Refresh = $fresh.Refresh
                    $Auth.ExpiresAt = $fresh.ExpiresAt
                    [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.Token -RefreshToken $Auth.Refresh -AccountId $Auth.AccountId)
                    $headers.Authorization = "Bearer $($Auth.Token)"
                    return Invoke-WidgetRest -Method Get -Uri $Url -Headers $headers
                }
            } catch { }
        }
        $Auth = Update-KimiToken -Auth $Auth
        $headers.Authorization = "Bearer $($Auth.Token)"
        return Invoke-WidgetRest -Method Get -Uri $Url -Headers $headers
    }
}

function Get-KimiUsageSnapshot {
    param($Auth)
    $auth = if ($Auth) { $Auth } else { Read-KimiAuth }
    if ($auth.ExpiresAt -and $auth.ExpiresAt -lt [datetime]::UtcNow.AddMinutes(2)) {
        try { $auth = Update-KimiToken -Auth $auth } catch {
            Write-WidgetLog "kimi preemptive refresh failed: $($_.Exception.Message)"
            throw
        }
    }
    $hosts = Get-KimiHosts
    $data = Invoke-KimiGet -Auth $auth -Url "$($hosts.BaseUrl)/usages"
    $usage = Convert-KimiUsagePayload -Data $data
    Add-Member -InputObject $usage -NotePropertyName FetchedAt -NotePropertyValue ([datetime]::Now)
    return $usage
}

# --- ChatGPT / Codex ---

function Get-TokenEmail {
    param([string]$IdToken, [switch]$DisplayName)
    if (-not $IdToken) { return $null }
    try {
        $payload = $IdToken.Split('.')[1]
        $payload = $payload.Replace('-', '+').Replace('_', '/')
        $payload += '=' * ((4 - $payload.Length % 4) % 4)
        $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload))
        $claims = $json | ConvertFrom-Json
        if ($DisplayName -and $claims.name) { return [string]$claims.name }
        if ($claims.email) { return [string]$claims.email }
    } catch { }
    return $null
}

function Convert-CodexRawAuth {
    param(
        [Parameter(Mandatory)]$Raw,
        [string]$Path
    )
    if (-not $raw.tokens -or -not $raw.tokens.access_token -or -not $raw.tokens.refresh_token) { return $null }
    $accountId = [string]$raw.tokens.account_id
    if (-not $accountId) { return $null }
    $email = Get-TokenEmail ([string]$raw.tokens.id_token)
    $authObject = [pscustomobject]@{
        Path      = $Path
        Source    = $(if ($Path -like '*.snapshot') { 'snapshot' } else { 'file' })
        Token     = [string]$raw.tokens.access_token
        Refresh   = [string]$raw.tokens.refresh_token
        AccountId = $accountId
        Email     = $email
        DisplayName = Get-TokenEmail -IdToken ([string]$raw.tokens.id_token) -DisplayName
        Raw       = $raw
    }
    return (Set-CredentialVersion -Auth $authObject -AccessToken $authObject.Token -RefreshToken $authObject.Refresh -AccountId $accountId)
}

function Read-CodexAuth {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    try {
        if ($Path -like '*.snapshot') {
            $raw = Read-SecureSnapshot -Path $Path
        } else {
            $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
        }
        return (Convert-CodexRawAuth -Raw $raw -Path $Path)
    } catch { return $null }
}

function Get-AccountLabel {
    param($Auth)
    if ($Auth.DisplayName) { return ('ChatGPT · ' + ([string]$Auth.DisplayName).Trim()) }
    if ($Auth.Email) { return ('ChatGPT · ' + [string]$Auth.Email) }
    return 'ChatGPT'
}

function Get-CodexRowId {
    param($Auth)
    $fingerprint = Get-AccountFingerprint -AccountId ([string]$Auth.AccountId) -Prefix 'acct'
    if ($fingerprint) { return ('codex-{0}' -f $fingerprint) }
    return 'codex-unknown'
}

function Get-SnapshotPath {
    param([string]$AccountId)
    return (Get-SecureSnapshotPath -Provider codex -AccountId $AccountId)
}

function Get-LegacySnapshotPath {
    param([string]$AccountId)
    Join-Path $script:WidgetDir ("chatgpt-auth-{0}.json" -f ($AccountId -replace '[<>:"/\\|?*]', '_'))
}

function Get-CodexAccounts {
    $byId = [ordered]@{}
    $active = Read-CodexAuth $script:CodexAuthPath
    if ($active) { $byId[$active.AccountId] = $active }
    foreach ($f in @(Get-SecureSnapshotFiles -Provider codex)) {
        $snap = Read-CodexAuth $f.FullName
        if ($snap -and $snap.AccountId -and -not $byId.Contains($snap.AccountId)) { $byId[$snap.AccountId] = $snap }
    }
    foreach ($f in Get-ChildItem -LiteralPath $script:WidgetDir -Filter 'chatgpt-auth-*.json' -ErrorAction SilentlyContinue) {
        $snap = Read-CodexAuth $f.FullName
        if ($snap -and $snap.AccountId) {
            try {
                $securePath = Write-SecureSnapshot -Provider codex -AccountId $snap.AccountId -Value $snap.Raw
                $snap.Path = $securePath
                if (-not $byId.Contains($snap.AccountId)) { $byId[$snap.AccountId] = $snap }
                Remove-Item -LiteralPath $f.FullName -Force -ErrorAction Stop
            } catch { }
        }
    }
    return @($byId.Values)
}

function Add-CurrentAccount {
    $active = Read-CodexAuth $script:CodexAuthPath
    if (-not $active) {
        Write-Host (T 'cli.codexAuthMissing')
        return
    }
    $snapPath = Write-SecureSnapshot -Provider codex -AccountId $active.AccountId -Value $active.Raw
    Write-Host (T 'cli.registered' @((Get-AccountLabel $active), $snapPath))
    Write-WidgetLog ("snapshot account {0}" -f (Get-AccountLabel $active))
}

function Add-CurrentGrokAccount {
    if (-not (Test-Path -LiteralPath $script:GrokAuthPath)) {
        Write-Host (T 'cli.grokAuthMissing')
        return
    }
    Sync-ActiveGrokSnapshot
    try {
        $active = Read-GrokAuthFromFile -Path $script:GrokAuthPath
        Write-Host (T 'cli.registeredGrok' @((Get-GrokRowName $active)))
        Write-WidgetLog ("snapshot grok {0}" -f (Get-GrokRowName $active))
    } catch {
        Write-WidgetLog ("snapshot grok failed: {0}" -f $_.Exception.Message)
    }
}

function Migrate-ProjectSnapshots {
    [void](Get-CodexAccounts)
    [void](Get-GrokAccounts)
    $remaining = @(
        Get-ChildItem -LiteralPath $script:WidgetDir -File -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -like 'chatgpt-auth-*.json' -or $_.Name -like 'grok-auth-*.json' }
    )
    if ($remaining.Count -gt 0) {
        throw (T 'cli.migrateLeft' @((($remaining | ForEach-Object Name) -join ', ')))
    }
    Write-Host (T 'cli.migrateDone')
}

function Set-CodexAuthFields {
    param($Raw, [string]$AccessToken, [string]$RefreshToken, [string]$IdToken)
    if (-not $Raw -or -not $Raw.tokens) { throw 'Codex 凭据缺少 tokens' }
    [void]($Raw.tokens.access_token = $AccessToken)
    [void]($Raw.tokens.refresh_token = $RefreshToken)
    if ($IdToken) { [void]($Raw.tokens.id_token = $IdToken) }
    $lastRefresh = (Get-Date).ToUniversalTime().ToString('o')
    if ($Raw.PSObject.Properties['last_refresh']) { $Raw.last_refresh = $lastRefresh }
    else { Add-Member -InputObject $Raw -NotePropertyName last_refresh -NotePropertyValue $lastRefresh -Force }
    return $Raw
}

function Save-CodexAuth {
    param($Auth, [string]$Path, [string]$AccessToken, [string]$RefreshToken, [string]$IdToken)
    if (-not $Path -and $Auth) { $Path = [string]$Auth.Path }
    if (-not $Path) { throw 'Codex credential path is missing' }
    if (-not $Auth -or -not $Auth.AccountId) { throw 'Codex credential is missing an account id' }
    if ($Path -like '*.snapshot') {
        $raw = Update-SecureSnapshot -Provider codex -AccountId $Auth.AccountId -Update {
            param($current)
            $currentAuth = Convert-CodexRawAuth -Raw $current -Path $Path
            if (-not $currentAuth) { throw 'Codex 受保护凭据缺少 account_id' }
            Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.Refresh
            return (Set-CodexAuthFields -Raw $current -AccessToken $AccessToken -RefreshToken $RefreshToken -IdToken $IdToken)
        }
    } else {
        try {
            $raw = Update-JsonFile -Path $Path -Update {
                param($current)
                $currentAuth = Convert-CodexRawAuth -Raw $current -Path $Path
                if (-not $currentAuth) { throw 'Codex 登录文件缺少 account_id' }
                Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.Refresh
                return (Set-CodexAuthFields -Raw $current -AccessToken $AccessToken -RefreshToken $RefreshToken -IdToken $IdToken)
            }
        } catch {
            if (-not (Test-CredentialAccountChanged $_) -and -not (Test-CredentialStale $_)) { throw }
            if (Test-CredentialStale $_) {
                Write-WidgetLog ('codex active credential is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
                return
            }
            $snapPath = Get-SnapshotPath $Auth.AccountId
            if (Test-Path -LiteralPath $snapPath) {
                $raw = Update-SecureSnapshot -Provider codex -AccountId $Auth.AccountId -Update {
                    param($current)
                    $currentAuth = Convert-CodexRawAuth -Raw $current -Path $snapPath
                    if (-not $currentAuth) { throw 'Codex 受保护凭据缺少 account_id' }
                    Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.Refresh
                    return (Set-CodexAuthFields -Raw $current -AccessToken $AccessToken -RefreshToken $RefreshToken -IdToken $IdToken)
                }
            } else {
                $raw = Set-CodexAuthFields -Raw $Auth.Raw -AccessToken $AccessToken -RefreshToken $RefreshToken -IdToken $IdToken
                [void](Write-SecureSnapshot -Provider codex -AccountId $Auth.AccountId -Value $raw)
            }
            $Auth.Path = $snapPath
            $Auth.Source = 'snapshot'
            Write-WidgetLog ('codex active credential changed; refreshed result stored in account snapshot {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
        }
    }
    $Auth.Raw = $raw
    [void](Set-CredentialVersion -Auth $Auth -AccessToken $AccessToken -RefreshToken $RefreshToken -AccountId $Auth.AccountId)
}

function Update-CodexToken {
    param($Auth)
    $body = @{
        client_id     = $script:CodexOAuthClientId
        grant_type    = 'refresh_token'
        refresh_token = $Auth.Refresh
    }
    $resp = Invoke-WidgetRest -Method Post -Uri $script:CodexTokenUrl -Body $body -ContentType 'application/x-www-form-urlencoded'
    if (-not $resp.access_token) { throw '刷新令牌失败，请重新登录该账号' }
    $newRefresh = if ($resp.refresh_token) { [string]$resp.refresh_token } else { $Auth.Refresh }
    $newId = if ($resp.id_token) { [string]$resp.id_token } else { $null }
    Save-CodexAuth -Auth $Auth -AccessToken $resp.access_token -RefreshToken $newRefresh -IdToken $newId
    $Auth.Token = [string]$resp.access_token
    $Auth.Refresh = $newRefresh
    Write-WidgetLog ("codex token refreshed for {0}" -f (Get-AccountLabel $Auth))
    return $Auth
}

function Sync-CodexAuthFromDisk {
    param($Auth)
    $fresh = Read-CodexAuth -Path $Auth.Path
    if (-not $fresh) { return $false }
    if ([string]$fresh.AccountId -ne [string]$Auth.AccountId) { return $false }
    $changed = ($fresh.Token -ne $Auth.Token)
    $Auth.Token = $fresh.Token
    $Auth.Refresh = $fresh.Refresh
    if ($fresh.AccountId) { $Auth.AccountId = $fresh.AccountId }
    if ($fresh.Email) { $Auth.Email = $fresh.Email }
    [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.Token -RefreshToken $Auth.Refresh -AccountId $Auth.AccountId)
    return $changed
}

function Get-CodexAuthHeaders {
    param($Auth)
    return @{
        Authorization        = "Bearer $($Auth.Token)"
        'ChatGPT-Account-Id' = $Auth.AccountId
        Accept               = 'application/json'
        'User-Agent'         = 'codex-cli'
    }
}

function Invoke-CodexGet {
    param($Auth, [string]$Url)
    try {
        return Invoke-WidgetRest -Method Get -Uri $Url -Headers (Get-CodexAuthHeaders $Auth)
    } catch {
        $code = Get-HttpStatusCode $_
        if ($code -notin 401, 403) { throw }
        if (Sync-CodexAuthFromDisk $Auth) {
            try {
                return Invoke-WidgetRest -Method Get -Uri $Url -Headers (Get-CodexAuthHeaders $Auth)
            } catch {
                $code = Get-HttpStatusCode $_
                if ($code -notin 401, 403) { throw }
            }
        }
        $Auth = Update-CodexToken -Auth $Auth
        return Invoke-WidgetRest -Method Get -Uri $Url -Headers (Get-CodexAuthHeaders $Auth)
    }
}

function Get-CodexWindowInfo {
    param($Window)
    if (-not $Window) { return $null }
    if ($null -eq $Window.limit_window_seconds -or -not (Test-FiniteNumber $Window.limit_window_seconds)) { throw 'Codex 限额窗口缺少 limit_window_seconds' }
    if ($null -eq $Window.used_percent) { throw 'Codex 限额窗口缺少 used_percent' }
    $secs = [long]$Window.limit_window_seconds
    if ($secs -le 0) { throw 'Codex 限额窗口 limit_window_seconds 无效' }
    $pct = Assert-UsagePercent $Window.used_percent 'Codex used_percent'
    $resetAt = $null
    if ($Window.reset_at) {
        try { $resetAt = [DateTimeOffset]::FromUnixTimeSeconds([long]$Window.reset_at).UtcDateTime } catch { }
    }
    $label = $null
    if ($secs -gt 0) {
        $hours = $secs / 3600.0
        if ($hours -ge 24) { $label = T 'row.windowDays' @([int][Math]::Round($hours / 24.0)) }
        elseif ($hours -eq [int]$hours) { $label = T 'row.windowHours' @([int]$hours) }
        else { $label = T 'row.windowHoursFraction' @($hours) }
    }
    [pscustomobject]@{
        Seconds = $secs
        Percent = $pct
        ResetAt = $resetAt
        Label   = $label
    }
}

function Get-CodexUsageSnapshot {
    param($Auth)
    $data = Invoke-CodexGet -Auth $Auth -Url $script:CodexUsageUrl
    if (-not $data.rate_limit) { throw '用量接口没有返回 rate_limit' }

    $primary = Get-CodexWindowInfo $data.rate_limit.primary_window
    $secondary = Get-CodexWindowInfo $data.rate_limit.secondary_window

    $weekly = $null
    $burst = $null
    foreach ($w in @($primary, $secondary)) {
        if (-not $w) { continue }
        if (-not $weekly -or $w.Seconds -gt $weekly.Seconds) {
            $burst = $weekly
            $weekly = $w
        } elseif (-not $burst) {
            $burst = $w
        }
    }
    if (-not $weekly) { throw '用量接口没有返回限额窗口' }

    $creditBalance = $null
    try {
        if ($data.credits -and $data.credits.has_credits -and $null -ne $data.credits.balance) {
            $creditBalance = [double]$data.credits.balance
        }
    } catch { }

    [pscustomobject]@{
        Percent   = [Math]::Round([double]$weekly.Percent, 1)
        PeriodEnd = $weekly.ResetAt
        Burst     = $burst
        Credits   = $creditBalance
        FetchedAt = [datetime]::Now
    }
}

function Sync-ActiveCodexSnapshot {
    param($Accounts)
    foreach ($acct in $Accounts) {
        if ($acct.Path -eq $script:CodexAuthPath) {
            $snap = Get-SnapshotPath $acct.AccountId
            if (Test-Path -LiteralPath $snap) {
                try { [void](Write-SecureSnapshot -Provider codex -AccountId $acct.AccountId -Value $acct.Raw) } catch { }
            }
        }
    }
}

# --- Command Code ---

function Test-CommandCodeCredExists {
    return Test-Path -LiteralPath $script:CommandCodeAuthPath
}

function Read-CommandCodeAuth {
    param([string]$Path = $script:CommandCodeAuthPath)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) {
        throw '未找到 ~/.commandcode/auth.json，请先安装 Command Code 并登录'
    }
    if ($Path -like '*.snapshot') {
        $raw = Read-SecureSnapshot -Path $Path
        $source = 'snapshot'
    } else {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
        $source = 'file'
    }
    if (-not $raw.apiKey) { throw 'auth.json 缺少 apiKey，请重新登录' }
    $accountId = ([string]$raw.userId).Trim().ToLowerInvariant()
    if (-not $accountId) { $accountId = 'key:' + (Get-AccountFingerprint -AccountId ([string]$raw.apiKey) -Prefix 'tok') }
    return [pscustomobject]@{
        ApiKey    = [string]$raw.apiKey
        UserId    = [string]$raw.userId
        UserName  = [string]$raw.userName
        KeyName   = [string]$raw.keyName
        AccountId = $accountId
        Path      = $Path
        Source    = $source
        Raw       = $raw
    }
}

function Get-CommandCodeAccounts {
    $active = $null
    try { if (Test-CommandCodeCredExists) { $active = Read-CommandCodeAuth } } catch { $active = $null }
    return @(Get-MergedProviderAccounts -Provider commandcode -Active $active -ReadPath {
        param($Path)
        Read-CommandCodeAuth -Path $Path
    })
}

function Sync-ActiveCommandCodeSnapshot {
    if (-not (Test-CommandCodeCredExists)) { return }
    $active = $null
    try { $active = Read-CommandCodeAuth } catch { return }
    if (-not $active -or -not $active.AccountId -or -not $active.Raw) { return }
    [void](Write-SecureSnapshot -Provider commandcode -AccountId $active.AccountId -Value $active.Raw)
}

function Add-CurrentCommandCodeAccount {
    $active = $null
    try { if (Test-CommandCodeCredExists) { $active = Read-CommandCodeAuth } } catch { }
    return (Add-CurrentSnapshotAccount -Provider commandcode -Auth $active -Name $(if ($active) { Get-ProviderRowName $active 'CommandCode' 'Command Code' } else { $null }))
}

function Get-CommandCodeAuthHeaders {
    param($Auth)
    return @{
        Authorization = "Bearer $($Auth.ApiKey)"
        Accept        = 'application/json'
        'User-Agent'  = 'command-code'
    }
}

function Invoke-CommandCodeGet {
    param($Auth, [string]$Path)
    # Command Code auth.json is a login snapshot with no refresh flow: a 401 is
    # surfaced directly to Format-FetchError ("登录已过期") instead of retried.
    return Invoke-WidgetRest -Method Get -Uri "$($script:CommandCodeApiBaseUrl)$Path" -Headers (Get-CommandCodeAuthHeaders $Auth)
}

function Get-CommandCodeOrgId {
    param($Auth)
    try {
        $resp = Invoke-WidgetRest -Method Get -Uri "$($script:CommandCodeApiBaseUrl)/alpha/whoami" -Headers (Get-CommandCodeAuthHeaders $Auth)
        if ($resp.org -and $resp.org.id) { return [string]$resp.org.id }
    } catch { }
    return $null
}

function Get-CommandCodeUsageSnapshot {
    param($Auth)
    $auth = if ($Auth) { $Auth } else { Read-CommandCodeAuth }
    $orgId = Get-CommandCodeOrgId $auth
    $path = '/alpha/billing/credits'
    if ($orgId) { $path += '?orgId=' + [uri]::EscapeDataString($orgId) }
    $data = Invoke-CommandCodeGet -Auth $auth -Path $path
    return Convert-CommandCodeCredits $data
}

function Get-CommandCodeRowData {
    param($Auth, [string]$Name)
    $u = Get-CommandCodeUsageSnapshot -Auth $Auth
    $details = @()
    if ($u.FiveHour) { $details += (T 'row.window5hPercent' @($u.FiveHour.Percent)) }
    if ($u.Weekly)   { $details += (T 'row.windowWeekPercent' @($u.Weekly.Percent)) }
    $details += Format-ResetText $u.PeriodEnd
    if ($script:CommandCodeShowBalance -and $null -ne $u.TotalRemaining) {
        $details += (T 'row.balanceUsd' @($u.TotalRemaining))
    }
    Write-WidgetLog ("usage commandcode {0} ok" -f $u.Percent)
    [pscustomobject]@{
        Percent = $u.Percent
        Detail  = ($details -join ' · ')
        Tip     = (T 'row.codexTip' @($script:CommandCodeDisplayName, (Format-PercentText $u.Percent)))
        Reset   = (Format-ResetTime $u.PeriodEnd)
        ResetAt = (ConvertTo-ResetStamp $u.PeriodEnd)
    }
}

# --- Bearer-token providers ---
# Credentials, auth headers and the authenticated GET are shared in ApiKeyAuth.ps1,
# so each provider below only keeps what is genuinely its own.

# --- OpenRouter ---

function Get-OpenRouterUsageSnapshot {
    param($Auth)
    $data = Invoke-ApiKeyGet -Auth $Auth -BaseUrl $script:OpenRouterApiBaseUrl -Path '/key'
    return Convert-OpenRouterCredits $data
}

function Get-OpenRouterRowData {
    param($Auth, [string]$Name, [string]$Id)
    $auth = if ($Auth) { $Auth } else { Read-ApiKeyAuth -AuthPath $script:OpenRouterAuthPath -EnvironmentValue $env:OPENROUTER_API_KEY }
    $usage = Get-OpenRouterUsageSnapshot -Auth $auth
    $display = if ($Name) { $Name } else { $script:OpenRouterDisplayName }
    $details = @()
    if ($usage.IsUnlimited) {
        $details += (T 'row.unlimited' @($usage.Spent))
    } else {
        $details += (T 'row.limitUsage' @($usage.Spent, $usage.Limit, $usage.Percent))
    }
    $percent = $usage.Percent
    if ($null -eq $percent) { $percent = 0.0 }
    Write-WidgetLog ("usage openrouter {0} ok" -f $percent)
    [pscustomobject]@{
        Percent    = $percent
        Detail     = ($details -join ' · ')
        Tip        = (T 'row.codexTip' @($display, (Format-PercentText $percent)))
        Reset      = $null
        ResetAt    = $null
        MetricType = $(if ($usage.IsUnlimited) { 'unlimited' } else { 'percent' })
        Value      = $usage.Spent
        Unit       = 'USD'
        Window     = [string]$usage.Period
        Used       = $usage.Spent
        Limit      = $usage.Limit
        FetchedAt = $usage.FetchedAt
    }
}

# --- DeepSeek ---

function Get-DeepSeekUsageSnapshot {
    param($Auth)
    $data = Invoke-ApiKeyGet -Auth $Auth -BaseUrl $script:DeepSeekApiBaseUrl -Path '/user/balance'
    return Convert-DeepSeekBalance $data
}

function Get-DeepSeekRowData {
    param($Auth, [string]$Name)
    $auth = if ($Auth) { $Auth } else { Read-DeepSeekWidgetAuth }
    $usage = Get-DeepSeekUsageSnapshot -Auth $auth
    $display = if ($Name) { $Name } else { $script:DeepSeekDisplayName }
    # 余额供应商没有可展示的百分比：主数值直接放金额，明细行只说充值与赠额的构成。
    $details = @()
    if (-not $usage.IsAvailable) { $details += (T 'row.balanceInsufficient') }
    $details += (T 'row.balanceToppedUp' @((Format-DeepSeekAmount $usage.ToppedUp $usage.Currency)))
    $details += (T 'row.balanceGranted' @((Format-DeepSeekAmount $usage.Granted $usage.Currency)))
    Write-WidgetLog ("usage deepseek {0} ok" -f $usage.Display)
    [pscustomobject]@{
        Percent    = 0.0
        Display    = $usage.Display
        Detail     = ($details -join ' · ')
        Tip        = (T 'row.balanceTip' @($display, $usage.Display))
        Reset      = $null
        ResetAt    = $null
        MetricType = 'balance'
        Value      = $usage.Total
        Unit       = $usage.Currency
        Window     = 'balance'
        FetchedAt  = $usage.FetchedAt
        AccountId  = (Get-AccountFingerprint -AccountId $auth.ApiKey -Prefix 'key')
    }
}

function Get-WorkBuddyRowData {
    param($Auth, [string]$Name)
    $wbPath = if ($Auth -and $Auth.PSObject.Properties['Path'] -and [string]$Auth.Path) { [string]$Auth.Path } else { Get-WorkBuddyAuthPath }
    $usage = Get-WorkBuddyUsageSnapshot -Path $wbPath -IncludeDaily
    $display = if ($usage.Unlimited) { T 'workbuddy.unlimited' } else { T 'workbuddy.balance' @((Format-WorkBuddyCredits $usage.Remaining)) }
    $detail = if ($usage.Unlimited) { T 'workbuddy.unlimited' } else {
        T 'workbuddy.detail' @((Format-WorkBuddyCredits $usage.Used), (Format-WorkBuddyCredits $usage.Total))
    }
    $tipName = if ($Name) { $Name } else { 'WorkBuddy' }
    [pscustomobject]@{
        Percent = $usage.Percent; Display = $display; Detail = $detail
        Tip = ($tipName + ' · ' + $display + ' · ' + $detail)
        Reset = $null; ResetAt = $null; MetricType = 'balance'; Value = $usage.Remaining
        Unit = 'CREDITS'; Window = 'credits'; Used = $usage.Used; Limit = $(if ($usage.Unlimited) { $null } else { $usage.Total })
        FetchedAt = $usage.FetchedAt
        DailyUsed = $usage.DailyUsed; DailyDate = $usage.DailyDate
    }
}

# --- Cline ---

function Test-ClineCredExists {
    try {
        return (@(Get-ClineAccounts).Count -gt 0)
    } catch {
        return $false
    }
}

function Read-ClineAuth {
    param([string]$Path = $script:ClineProvidersPath)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { throw 'missing-credential' }
    if ($Path -like '*.snapshot') {
        $raw = Read-SecureSnapshot -Path $Path
    } else {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
    }
    return (Convert-ClineRawAuth -Raw $raw -Path $Path)
}

function Set-ClineAuthFields {
    param($RawAuth, [string]$AccessToken, [string]$RefreshToken, [datetime]$ExpiresAt)
    if (-not $RawAuth) { throw 'Cline 凭据缺少 auth' }
    $RawAuth.accessToken = ConvertTo-ClineStoredAccessToken $AccessToken
    if ($RefreshToken) { $RawAuth.refreshToken = $RefreshToken }
    if ($ExpiresAt) {
        $epoch = [datetime]::SpecifyKind([datetime]'1970-01-01', 'Utc')
        $RawAuth.expiresAt = [int64](($ExpiresAt.ToUniversalTime() - $epoch).TotalMilliseconds)
    }
    return $RawAuth
}

function Save-ClineSnapshot {
    param($Auth)
    if (-not $Auth -or -not $Auth.AccountId) { throw 'Cline 受保护凭据缺少 accountId' }
    $path = Get-ClineSnapshotPath $Auth.AccountId
    if (Test-Path -LiteralPath $path) {
        try {
            $updated = Update-SecureSnapshot -Provider cline -AccountId $Auth.AccountId -Update {
                param($current)
                $currentAuth = Convert-ClineRawAuth -Raw $current -Path $path
                Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
                $entry = Get-ClineAuthEntry $current
                if (-not $entry -or -not $entry.Auth) { throw 'Cline 受保护凭据缺少 auth' }
                [void](Set-ClineAuthFields -RawAuth $entry.Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt)
                return $current
            }
        } catch {
            if (Test-CredentialStale $_) {
                Write-WidgetLog ('cline snapshot is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
                return $Auth.Raw
            }
            throw
        }
    } else {
        $entry = Get-ClineAuthEntry $Auth.Raw
        if (-not $entry -or -not $entry.Auth) { throw 'Cline 凭据缺少 auth' }
        [void](Set-ClineAuthFields -RawAuth $entry.Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt)
        $updated = $Auth.Raw
        [void](Write-SecureSnapshot -Provider cline -AccountId $Auth.AccountId -Value $updated)
    }
    $Auth.Raw = $updated
    $entry = Get-ClineAuthEntry $updated
    $Auth.RawProvider = $entry.Provider
    $Auth.RawSettings = $entry.Settings
    $Auth.RawAuth = $entry.Auth
    return $updated
}

function Save-ClineAuth {
    param($Auth)
    if (-not $Auth -or -not $Auth.Raw -or -not $Auth.RawAuth) { return }
    if ($Auth.Path -like '*.snapshot') {
        [void](Save-ClineSnapshot $Auth)
        [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -AccountId $Auth.AccountId)
        return
    }
    $path = [string]$Auth.Path
    if (-not $path) { $path = $script:ClineProvidersPath }
    try {
        $updated = Update-JsonFile -Path $path -Update {
                param($current)
                $currentAuth = Convert-ClineRawAuth -Raw $current -Path $path
                Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
            $entry = Get-ClineAuthEntry $current
            if (-not $entry -or -not $entry.Auth) { throw 'Cline 登录文件缺少 auth' }
            [void](Set-ClineAuthFields -RawAuth $entry.Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt)
            return $current
        }
    } catch {
        if (-not (Test-CredentialAccountChanged $_) -and -not (Test-CredentialStale $_)) { throw }
        if (Test-CredentialStale $_) {
            Write-WidgetLog ('cline active credential is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
            return
        }
        [void](Set-ClineAuthFields -RawAuth $Auth.RawAuth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt)
        $Auth.Path = Get-ClineSnapshotPath $Auth.AccountId
        $Auth.Source = 'snapshot'
        [void](Save-ClineSnapshot $Auth)
        [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -AccountId $Auth.AccountId)
        Write-WidgetLog ('cline active credential changed; refreshed result stored in account snapshot {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
        return
    }
    $Auth.Raw = $updated
    $entry = Get-ClineAuthEntry $updated
    $Auth.RawProvider = $entry.Provider
    $Auth.RawSettings = $entry.Settings
    $Auth.RawAuth = $entry.Auth
    [void](Save-ClineSnapshot $Auth)
    [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -AccountId $Auth.AccountId)
}

function Get-ClineRowId {
    param($Auth)
    $fingerprint = Get-AccountFingerprint -AccountId ([string]$Auth.AccountId) -Prefix 'acct'
    if ($fingerprint) { return ('cline-{0}' -f $fingerprint) }
    return 'cline-unknown'
}

function Get-ClineRowName {
    param($Auth)
    $fingerprint = Get-AccountFingerprint -AccountId ([string]$Auth.AccountId) -Prefix 'Cline'
    if ($fingerprint) { return $fingerprint }
    return $script:ClineDisplayName
}

function Get-ClineSnapshotPath {
    param([string]$AccountId)
    return (Get-SecureSnapshotPath -Provider cline -AccountId $AccountId)
}

function Get-ClineAccounts {
    $byId = [ordered]@{}
    $active = $null
    try { $active = Read-ClineAuth -Path $script:ClineProvidersPath } catch { }
    if ($active) {
        $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots @(
            foreach ($f in @(Get-SecureSnapshotFiles -Provider cline)) {
                try { Read-ClineAuth -Path $f.FullName } catch { }
            }
        )
        if ($matched) { $active.AccountId = $matched }
        $key = if ($active.AccountId) { [string]$active.AccountId } else { 'unknown' }
        $byId[$key] = $active
    }
    foreach ($f in @(Get-SecureSnapshotFiles -Provider cline)) {
        $snap = $null
        try { $snap = Read-ClineAuth -Path $f.FullName } catch { }
        if (-not $snap) { continue }
        $key = if ($snap.AccountId) { [string]$snap.AccountId } else { 'unknown' }
        if (-not $byId.Contains($key)) { $byId[$key] = $snap }
    }
    return @($byId.Values)
}

function Add-CurrentClineAccount {
    $active = $null
    try { $active = Read-ClineAuth -Path $script:ClineProvidersPath } catch { }
    if ($active) {
        $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots @(
            foreach ($f in @(Get-SecureSnapshotFiles -Provider cline)) {
                try { Read-ClineAuth -Path $f.FullName } catch { }
            }
        )
        if ($matched) { $active.AccountId = $matched }
    }
    if (-not $active -or -not $active.AccountId) {
        Write-Host (T 'cli.clineAuthMissing')
        return [pscustomobject]@{ Status = 'missing'; Name = $null; Path = $null }
    }
    $name = Get-ClineRowName $active
    $snapPath = Get-ClineSnapshotPath $active.AccountId
    $existed = Test-Path -LiteralPath $snapPath
    [void](Write-SecureSnapshot -Provider cline -AccountId $active.AccountId -Value $active.Raw)
    $status = if ($existed) { 'same-account' } else { 'registered' }
    Write-Host (T 'cli.registered' @($name, $snapPath))
    Write-WidgetLog ("snapshot cline {0} status={1}" -f $name, $status)
    return [pscustomobject]@{ Status = $status; Name = $name; Path = $snapPath }
}

function Sync-ActiveClineSnapshot {
    param($Accounts)
    foreach ($acct in @($Accounts)) {
        if ($acct.Path -eq $script:ClineProvidersPath) {
            $snap = Get-ClineSnapshotPath $acct.AccountId
            if (Test-Path -LiteralPath $snap) {
                try { [void](Save-ClineSnapshot $acct) } catch { }
            }
        }
    }
}

function Update-ClineToken {
    param($Auth)
    if (-not $Auth) { throw 'missing-credential' }
    $needsRefresh = (-not $Auth.ExpiresAt) -or ($Auth.ExpiresAt.ToUniversalTime() -le [datetime]::UtcNow.AddMinutes(5))
    if (-not $needsRefresh) { return $Auth }
    if (-not $Auth.RefreshToken) { throw 'token-refresh' }
    $body = @{ refreshToken = $Auth.RefreshToken; grantType = 'refresh_token' } | ConvertTo-Json -Compress
    $resp = Invoke-WidgetRest -Method Post -Uri $script:ClineRefreshUrl -Body $body -ContentType 'application/json'
    $data = $null
    try { $data = $resp.data } catch { }
    if (-not $resp -or -not $resp.success -or -not $data -or -not $data.accessToken) { throw 'token-refresh' }
    $Auth.AccessToken = ConvertTo-ClineStoredAccessToken ([string]$data.accessToken)
    if ($data.refreshToken) { $Auth.RefreshToken = [string]$data.refreshToken }
    $expiresAt = Convert-ClineAuthExpiry $data.expiresAt
    if ($expiresAt) { $Auth.ExpiresAt = $expiresAt }
    try { Save-ClineAuth $Auth } catch {
        Write-WidgetLog ('cline save token ' + (Convert-SafeLogText $_.Exception.Message 120))
        throw
    }
    return $Auth
}

function Get-ClineAuthHeaders {
    param($Auth)
    $token = ConvertTo-ClineStoredAccessToken $Auth.AccessToken
    return @{
        Authorization = "Bearer $token"
        Accept        = 'application/json'
        'User-Agent'  = 'cline/3.0.62'
    }
}

function Get-ClineUsageSnapshot {
    param($Auth)
    $auth = Update-ClineToken $Auth
    $data = Invoke-WidgetRest -Method Get -Uri $script:ClineUsageUrl -Headers (Get-ClineAuthHeaders $auth)
    return (Convert-ClineUsageLimits $data)
}

function Get-ClineRowData {
    param($Auth, [string]$Name)
    $auth = if ($Auth) { $Auth } else { Read-ClineAuth }
    $usage = Get-ClineUsageSnapshot -Auth $auth
    $details = @()
    if ($usage.FiveHour) { $details += (T 'row.window5hPercent' @($usage.FiveHour.Percent)) }
    if ($usage.Weekly)   { $details += (T 'row.windowWeekPercent' @($usage.Weekly.Percent)) }
    if ($usage.Monthly)  { $details += (T 'row.windowMonthPercent' @($usage.Monthly.Percent)) }
    $reset = Format-ResetText $usage.ResetAt
    if ($reset) { $details += $reset }
    Write-WidgetLog ("usage cline {0} ok" -f $usage.Percent)
    [pscustomobject]@{
        Percent   = $usage.Percent
        Detail    = ($details -join ' · ')
        Tip       = (T 'row.codexTip' @($script:ClineDisplayName, (Format-PercentText $usage.Percent)))
        Reset     = $(if ($usage.ResetAt) { Format-ResetTime $usage.ResetAt } else { $null })
        ResetAt   = $(if ($usage.ResetAt) { ConvertTo-ResetStamp $usage.ResetAt } else { $null })
        FetchedAt = $usage.FetchedAt
    }
}

# --- Claude Code ---

function Test-ClaudeCredExists {
    Test-Path -LiteralPath $script:ClaudeCredPath
}

function Read-ClaudeAuthFromFile {
    param([string]$Path = $script:ClaudeCredPath)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { throw 'missing-credential' }
    if ($Path -like '*.snapshot') {
        $raw = Read-SecureSnapshot -Path $Path
        $source = 'snapshot'
    } else {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json
        $source = 'file'
    }
    $auth = Convert-ClaudeRawAuth $raw
    $auth | Add-Member -NotePropertyName Path -NotePropertyValue $Path -Force
    $auth | Add-Member -NotePropertyName Source -NotePropertyValue $source -Force
    return $auth
}

function Get-ClaudeSnapshotAuths {
    $list = @()
    foreach ($file in @(Get-SecureSnapshotFiles -Provider claude)) {
        try { $list += Read-ClaudeAuthFromFile -Path $file.FullName } catch { }
    }
    return @($list)
}

function Get-ClaudeAccounts {
    $active = $null
    try { if (Test-ClaudeCredExists) { $active = Read-ClaudeAuthFromFile } } catch { $active = $null }
    if ($active) {
        $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots (Get-ClaudeSnapshotAuths)
        if ($matched) { $active.AccountId = $matched }
    }
    return @(Get-MergedProviderAccounts -Provider claude -Active $active -ReadPath {
        param($Path)
        Read-ClaudeAuthFromFile -Path $Path
    })
}

function Sync-ActiveClaudeSnapshot {
    if (-not (Test-ClaudeCredExists)) { return }
    $active = $null
    try { $active = Read-ClaudeAuthFromFile } catch { return }
    if (-not $active -or -not $active.Raw) { return }
    $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots (Get-ClaudeSnapshotAuths)
    if ($matched) { $active.AccountId = $matched }
    if (-not $active.AccountId) { return }
    [void](Write-SecureSnapshot -Provider claude -AccountId $active.AccountId -Value $active.Raw)
}

function Add-CurrentClaudeAccount {
    $active = $null
    try { if (Test-ClaudeCredExists) { $active = Read-ClaudeAuthFromFile } } catch { }
    if ($active) {
        $matched = Find-MatchingSnapshotAccount -Active $active -Snapshots (Get-ClaudeSnapshotAuths)
        if ($matched) { $active.AccountId = $matched }
    }
    return (Add-CurrentSnapshotAccount -Provider claude -Auth $active -Name $(if ($active) { Get-ProviderRowName $active 'Claude' 'Claude' } else { $null }))
}

function Set-ClaudeAuthFields {
    param($Raw, [string]$AccessToken, [string]$RefreshToken, [datetime]$ExpiresAt)
    $oauth = $null
    if ($Raw.PSObject.Properties['claudeAiOauth']) { $oauth = $Raw.claudeAiOauth }
    if (-not $oauth -and $Raw.PSObject.Properties['oauth']) { $oauth = $Raw.oauth }
    if (-not $oauth) { throw 'missing-credential' }
    if ($oauth.PSObject.Properties['accessToken']) { $oauth.accessToken = $AccessToken }
    elseif ($oauth.PSObject.Properties['access_token']) { $oauth.access_token = $AccessToken }
    else { Add-Member -InputObject $oauth -NotePropertyName accessToken -NotePropertyValue $AccessToken -Force }
    if ($RefreshToken) {
        if ($oauth.PSObject.Properties['refreshToken']) { $oauth.refreshToken = $RefreshToken }
        elseif ($oauth.PSObject.Properties['refresh_token']) { $oauth.refresh_token = $RefreshToken }
        else { Add-Member -InputObject $oauth -NotePropertyName refreshToken -NotePropertyValue $RefreshToken -Force }
    }
    if ($ExpiresAt) {
        $epoch = [datetime]::SpecifyKind([datetime]'1970-01-01', 'Utc')
        $ms = [int64]($ExpiresAt.ToUniversalTime() - $epoch).TotalMilliseconds
        if ($oauth.PSObject.Properties['expiresAt']) { $oauth.expiresAt = $ms }
        elseif ($oauth.PSObject.Properties['expires_at']) { $oauth.expires_at = $ms }
        else { Add-Member -InputObject $oauth -NotePropertyName expiresAt -NotePropertyValue $ms -Force }
    }
    return $Raw
}

function Save-ClaudeSnapshot {
    param($Auth)
    if (-not $Auth -or -not $Auth.AccountId) { throw 'Claude snapshot is missing an account id' }
    $path = Get-SecureSnapshotPath -Provider claude -AccountId $Auth.AccountId
    if (Test-Path -LiteralPath $path) {
        try {
            $updated = Update-SecureSnapshot -Provider claude -AccountId $Auth.AccountId -Update {
                param($current)
                $currentAuth = Convert-ClaudeRawAuth -Raw $current
                Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
                return (Set-ClaudeAuthFields -Raw $current -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt)
            }
        } catch {
            if (Test-CredentialStale $_) {
                Write-WidgetLog ('claude snapshot is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
                return $Auth.Raw
            }
            throw
        }
    } else {
        $updated = Set-ClaudeAuthFields -Raw $Auth.Raw -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt
        [void](Write-SecureSnapshot -Provider claude -AccountId $Auth.AccountId -Value $updated)
    }
    $Auth.Raw = $updated
    return $updated
}

function Save-ClaudeAuth {
    param($Auth, [string]$Path)
    if (-not $Path -and $Auth) { $Path = [string]$Auth.Path }
    if (-not $Path) { $Path = $script:ClaudeCredPath }
    if (-not $Auth -or -not $Path) { return }
    if ($Path -like '*.snapshot') {
        [void](Save-ClaudeSnapshot $Auth)
        [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -AccountId $Auth.AccountId)
        return
    }
    if (-not $Auth.Raw) { return }
    try {
        $updated = Update-JsonFile -Path $Path -Update {
            param($current)
            $currentAuth = Convert-ClaudeRawAuth -Raw $current
                    Assert-CredentialIdentity -ExpectedAccountId $Auth.AccountId -ActualAccountId $currentAuth.AccountId -ExpectedRefreshToken $Auth.OriginalRefreshToken -ActualRefreshToken $currentAuth.RefreshToken
            return (Set-ClaudeAuthFields -Raw $current -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt)
        }
    } catch {
        if (-not (Test-CredentialAccountChanged $_) -and -not (Test-CredentialStale $_)) { throw }
        if (Test-CredentialStale $_) {
            Write-WidgetLog ('claude active credential is newer; stale refresh discarded for {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
            return
        }
        [void](Set-ClaudeAuthFields -Raw $Auth.Raw -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -ExpiresAt $Auth.ExpiresAt)
        $Auth.Path = Get-SecureSnapshotPath -Provider claude -AccountId $Auth.AccountId
        $Auth.Source = 'snapshot'
        [void](Save-ClaudeSnapshot $Auth)
        [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -AccountId $Auth.AccountId)
        Write-WidgetLog ('claude active credential changed; refreshed result stored in account snapshot {0}' -f (Get-AccountFingerprint -AccountId $Auth.AccountId -Prefix 'acct'))
        return
    }
    $Auth.Raw = $updated
    [void](Save-ClaudeSnapshot $Auth)
    [void](Set-CredentialVersion -Auth $Auth -AccessToken $Auth.AccessToken -RefreshToken $Auth.RefreshToken -AccountId $Auth.AccountId)
}

function Update-ClaudeToken {
    param($Auth)
    if (-not $Auth -or -not $Auth.RefreshToken) { return $Auth }
    if ($Auth.ExpiresAt -and $Auth.ExpiresAt.ToUniversalTime() -gt [datetime]::UtcNow.AddMinutes(2)) { return $Auth }
    $body = 'grant_type=refresh_token&refresh_token={0}&client_id={1}' -f [Uri]::EscapeDataString($Auth.RefreshToken), [Uri]::EscapeDataString($script:ClaudeOAuthClientId)
    $resp = $null
    try {
        $resp = Invoke-WidgetRest -Method Post -Uri $script:ClaudeTokenUrl -Body $body -ContentType 'application/x-www-form-urlencoded'
    } catch {
        $resp = Invoke-WidgetRest -Method Post -Uri $script:ClaudeTokenUrlLegacy -Body $body -ContentType 'application/x-www-form-urlencoded'
    }
    $access = [string]$resp.access_token
    if (-not $access) { $access = [string]$resp.accessToken }
    if (-not $access) { throw 'token-refresh' }
    $Auth.AccessToken = $access
    $newRefresh = [string]$resp.refresh_token
    if (-not $newRefresh) { $newRefresh = [string]$resp.refreshToken }
    if ($newRefresh) { $Auth.RefreshToken = $newRefresh }
    $expiresIn = $resp.expires_in
    if (Test-FiniteNumber $expiresIn) { $Auth.ExpiresAt = [datetime]::UtcNow.AddSeconds([double]$expiresIn) }
    try { Save-ClaudeAuth $Auth } catch {
        Write-WidgetLog ('claude save token ' + (Convert-SafeLogText $_.Exception.Message 120))
        throw
    }
    return $Auth
}

function Get-ClaudeAuthHeaders {
    param($Auth)
    return @{
        Authorization        = "Bearer $($Auth.AccessToken)"
        Accept               = 'application/json'
        'anthropic-version'  = '2023-06-01'
        'anthropic-beta'     = 'oauth-2025-04-20'
        'x-app'              = 'cli'
        'User-Agent'         = 'claude-cli/2.1.201 (external, cli)'
    }
}

function Get-ClaudeUsageSnapshot {
    param($Auth)
    $auth = Update-ClaudeToken $Auth
    $data = Invoke-WidgetRest -Method Get -Uri $script:ClaudeUsageUrl -Headers (Get-ClaudeAuthHeaders $auth)
    return (Convert-ClaudeUsage $data)
}

function Get-ClaudeRowData {
    param($Auth, [string]$Name)
    $auth = if ($Auth) { $Auth } else { Read-ClaudeAuthFromFile }
    $usage = Get-ClaudeUsageSnapshot -Auth $auth
    $display = if ($Name) { $Name } else { $script:ClaudeDisplayName }
    $details = @()
    if ($usage.FiveHour) { $details += (T 'row.window5hPercent' @($usage.FiveHour.Percent)) }
    if ($usage.Weekly) { $details += (T 'row.windowWeekPercent' @($usage.Weekly.Percent)) }
    $reset = Format-ResetText $usage.ResetAt
    if ($reset) { $details += $reset }
    Write-WidgetLog ("usage claude {0} ok" -f $usage.Percent)
    [pscustomobject]@{
        Percent   = $usage.Percent
        Detail    = ($details -join ' · ')
        Tip       = (T 'row.claudeTip' @((Format-PercentText $usage.Percent)))
        Reset     = $(if ($usage.ResetAt) { Format-ResetTime $usage.ResetAt } else { $null })
        ResetAt   = $(if ($usage.ResetAt) { ConvertTo-ResetStamp $usage.ResetAt } else { $null })
        FetchedAt = $usage.FetchedAt
    }
}

# --- Cursor ---

function Get-CursorStateDbPath {
    if ($script:CursorStateDbPath) { return $script:CursorStateDbPath }
    return (Join-Path $env:APPDATA 'Cursor\User\globalStorage\state.vscdb')
}

function Read-CursorAuth {
    $path = Get-CursorStateDbPath
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { throw 'missing-credential' }
    $stamp = $null
    try { $stamp = (Get-Item -LiteralPath $path).LastWriteTimeUtc.Ticks } catch { }
    if ($script:CursorTokenCache -and $script:CursorTokenCache.Stamp -eq $stamp -and $script:CursorTokenCache.Token) {
        return [pscustomobject]@{ AccessToken = $script:CursorTokenCache.Token }
    }
    $tmp = Join-Path $env:TEMP ('cursor-state-' + [guid]::NewGuid().ToString('N') + '.vscdb')
    $stream = $null
    try {
        $stream = [IO.File]::Open($path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $out = [IO.File]::Create($tmp)
        try { $stream.CopyTo($out) } finally { $out.Dispose() }
    } finally {
        if ($stream) { $stream.Dispose() }
    }
    try {
        $bytes = [IO.File]::ReadAllBytes($tmp)
        $token = Get-CursorSqliteTextValue -Bytes $bytes -Key 'cursorAuth/accessToken'
        if (-not $token) { throw 'missing-credential' }
        $script:CursorTokenCache = @{ Stamp = $stamp; Token = $token }
        $accountId = Get-TokenEmail $token
        if ($accountId) { $accountId = $accountId.Trim().ToLowerInvariant() }
        if (-not $accountId) { $accountId = 'token:' + (Get-AccountFingerprint -AccountId $token -Prefix 'tok') }
        return [pscustomobject]@{
            AccessToken = $token
            AccountId   = $accountId
            Source      = 'live'
            Path        = $path
            Raw         = [pscustomobject]@{ accessToken = $token; accountId = $accountId }
        }
    } finally {
        try { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } catch { }
    }
}

function Read-CursorSnapshot {
    param([string]$Path)
    $raw = Read-SecureSnapshot -Path $Path
    $token = [string]$raw.accessToken
    if (-not $token) { throw 'missing-credential' }
    $accountId = [string]$raw.accountId
    if (-not $accountId) {
        $accountId = Get-TokenEmail $token
        if ($accountId) { $accountId = $accountId.Trim().ToLowerInvariant() }
    }
    if (-not $accountId) { $accountId = 'token:' + (Get-AccountFingerprint -AccountId $token -Prefix 'tok') }
    return [pscustomobject]@{
        AccessToken = $token
        AccountId   = $accountId
        Source      = 'snapshot'
        Path        = $Path
        Raw         = $raw
    }
}

function Get-CursorAccounts {
    $active = $null
    try { $active = Read-CursorAuth } catch { $active = $null }
    if ($active -and $active.AccountId -and $active.Raw) {
        try { [void](Write-SecureSnapshot -Provider cursor -AccountId $active.AccountId -Value $active.Raw) } catch { }
    }
    return @(Get-MergedProviderAccounts -Provider cursor -Active $active -ReadPath {
        param($Path)
        Read-CursorSnapshot -Path $Path
    })
}

function Sync-ActiveCursorSnapshot {
    $active = $null
    try { if (Test-CursorCredExists) { $active = Read-CursorAuth } } catch { return }
    if (-not $active -or -not $active.AccountId -or -not $active.Raw) { return }
    [void](Write-SecureSnapshot -Provider cursor -AccountId $active.AccountId -Value $active.Raw)
}

function Add-CurrentCursorAccount {
    $active = $null
    try { if (Test-CursorCredExists) { $active = Read-CursorAuth } } catch { }
    return (Add-CurrentSnapshotAccount -Provider cursor -Auth $active -Name $(if ($active) { Get-ProviderRowName $active 'Cursor' 'Cursor' } else { $null }))
}

function Test-CursorCredExists {
    $path = Get-CursorStateDbPath
    if (-not $path -or -not (Test-Path -LiteralPath $path)) { return $false }
    try {
        $auth = Read-CursorAuth
        return [bool]$auth.AccessToken
    } catch { return $false }
}

function Get-CursorUsageSnapshot {
    param($Auth)
    $auth = if ($Auth) { $Auth } else { Read-CursorAuth }
    $headers = @{
        Authorization                 = "Bearer $($auth.AccessToken)"
        Accept                        = 'application/json'
        'Content-Type'                = 'application/json'
        'Connect-Protocol-Version'    = '1'
        'User-Agent'                  = 'ai-usage-widget'
    }
    $data = Invoke-WidgetRest -Method Post -Uri $script:CursorUsageUrl -Headers $headers -Body '{}' -ContentType 'application/json'
    return (Convert-CursorPeriodUsage $data)
}

function Get-CursorRowData {
    param($Auth, [string]$Name)
    $usage = Get-CursorUsageSnapshot -Auth $Auth
    $display = if ($Name) { $Name } else { $script:CursorDisplayName }
    $details = @()
    if ($usage.Membership) { $details += $usage.Membership }
    if ($null -ne $usage.Used -and $null -ne $usage.Limit) {
        $details += (T 'row.limitUsage' @($usage.Used, $usage.Limit, $usage.Percent))
    } elseif ($null -ne $usage.Remaining) {
        $details += ('${0:0.00}' -f $usage.Remaining)
    }
    $reset = Format-ResetText $usage.ResetAt
    if ($reset) { $details += $reset }
    Write-WidgetLog ("usage cursor {0} ok" -f $usage.Percent)
    [pscustomobject]@{
        Percent   = $usage.Percent
        Detail    = ($details -join ' · ')
        Tip       = (T 'row.cursorTip' @((Format-PercentText $usage.Percent)))
        Reset     = $(if ($usage.ResetAt) { Format-ResetTime $usage.ResetAt } else { $null })
        ResetAt   = $(if ($usage.ResetAt) { ConvertTo-ResetStamp $usage.ResetAt } else { $null })
        FetchedAt = $usage.FetchedAt
    }
}

# --- GLM / Z.AI ---

# ZCode 把智谱 BigModel 的密钥放在 <home>/.zcode/v2/config.json，只读文件，不打印任何内容。
function Get-ZaiZcodeKey {
    param([string]$Path)
    if (-not $Path) { $Path = $script:ZcodeConfigPath }
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { return $null }
    try { $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json } catch { return $null }
    return (Get-ZaiBigModelKey $raw)
}

# 统一的凭证解析：环境变量 > 本机凭证文件 > ZCode 配置。
# 返回的 BaseUrl 决定走国际站还是中国站（两边接口路径一致）。
function Resolve-ZaiCredential {
    if ($env:ZAI_API_KEY) { return @{ Key = $env:ZAI_API_KEY; BaseUrl = $script:ZaiApiBaseUrl; Source = 'ZAI_API_KEY' } }
    if ($env:ZHIPU_API_KEY) { return @{ Key = $env:ZHIPU_API_KEY; BaseUrl = $script:ZhipuApiBaseUrl; Source = 'ZHIPU_API_KEY' } }
    if ($env:BIGMODEL_API_KEY) { return @{ Key = $env:BIGMODEL_API_KEY; BaseUrl = $script:ZhipuApiBaseUrl; Source = 'BIGMODEL_API_KEY' } }
    foreach ($file in @(
            @{ Path = $script:ZaiAuthPath; BaseUrl = $script:ZaiApiBaseUrl },
            @{ Path = $script:ZhipuAuthPath; BaseUrl = $script:ZhipuApiBaseUrl },
            @{ Path = $script:BigModelAuthPath; BaseUrl = $script:ZhipuApiBaseUrl })) {
        if (-not $file.Path -or -not (Test-Path -LiteralPath $file.Path)) { continue }
        $keys = @(Get-ApiKeyFileSources -Path $file.Path)
        if ($keys.Count -gt 0) { return @{ Key = $keys[0]; BaseUrl = $file.BaseUrl; Source = $file.Path } }
    }
    $zcodeKey = Get-ZaiZcodeKey
    if ($zcodeKey) { return @{ Key = $zcodeKey; BaseUrl = $script:ZhipuApiBaseUrl; Source = 'zcode' } }
    return $null
}

function Test-ZaiCredExists {
    return [bool](Resolve-ZaiCredential)
}

function Read-ZaiSnapshot {
    param([string]$Path)
    $raw = Read-SecureSnapshot -Path $Path
    $key = [string]$raw.apiKey
    if (-not $key) { throw 'missing-credential' }
    $accountId = [string]$raw.accountId
    if (-not $accountId) { $accountId = 'key:' + (Get-AccountFingerprint -AccountId $key -Prefix 'tok') }
    $baseUrl = [string]$raw.baseUrl
    if (-not $baseUrl) { $baseUrl = $script:ZaiApiBaseUrl }
    return [pscustomobject]@{
        ApiKey    = $key
        BaseUrl   = $baseUrl
        AccountId = $accountId
        Source    = 'snapshot'
        Path      = $Path
        Raw       = $raw
    }
}

function Get-ZaiActiveAuth {
    $credential = Resolve-ZaiCredential
    if (-not $credential -or -not $credential.Key) { return $null }
    $key = [string]$credential.Key
    $accountId = 'key:' + (Get-AccountFingerprint -AccountId $key -Prefix 'tok')
    return [pscustomobject]@{
        ApiKey    = $key
        BaseUrl   = [string]$credential.BaseUrl
        AccountId = $accountId
        Source    = 'live'
        Raw       = [pscustomobject]@{ apiKey = $key; baseUrl = [string]$credential.BaseUrl; accountId = $accountId }
    }
}

function Get-ZaiAccounts {
    return @(Get-MergedProviderAccounts -Provider glm -Active (Get-ZaiActiveAuth) -ReadPath {
        param($Path)
        Read-ZaiSnapshot -Path $Path
    })
}

function Sync-ActiveZaiSnapshot {
    $active = Get-ZaiActiveAuth
    if (-not $active -or -not $active.AccountId -or -not $active.Raw) { return }
    [void](Write-SecureSnapshot -Provider glm -AccountId $active.AccountId -Value $active.Raw)
}

function Add-CurrentZaiAccount {
    return (Add-CurrentSnapshotAccount -Provider glm -Auth (Get-ZaiActiveAuth) -Name $(
        $active = Get-ZaiActiveAuth
        if ($active) { Get-ProviderRowName $active 'GLM' 'GLM' } else { $null }
    ))
}

function Get-ZaiAuthHeaders {
    param($Auth)
    return @{
        Authorization     = [string]$Auth.ApiKey
        Accept            = 'application/json'
        'Accept-Language' = 'en-US,en'
        'User-Agent'      = 'ai-usage-widget'
    }
}

function Get-ZaiUsageSnapshot {
    param($Auth)
    $credential = $null
    if ($Auth -and [string]$Auth.ApiKey) {
        $baseUrl = [string]$Auth.BaseUrl
        if (-not $baseUrl) { $baseUrl = $script:ZaiApiBaseUrl }
        $credential = @{ Key = [string]$Auth.ApiKey; BaseUrl = $baseUrl }
    } else { $credential = Resolve-ZaiCredential }
    if (-not $credential) { throw 'missing-credential' }
    $baseUrl = $credential.BaseUrl
    if ($env:ZAI_API_BASE) { $baseUrl = $env:ZAI_API_BASE.Trim().TrimEnd('/') }
    $url = $baseUrl + '/api/monitor/usage/quota/limit'
    $data = Invoke-WidgetRest -Method Get -Uri $url -Headers (Get-ZaiAuthHeaders @{ ApiKey = $credential.Key })
    return (Convert-ZaiQuota $data)
}

function Get-ZaiRowData {
    param($Auth, [string]$Name)
    $usage = Get-ZaiUsageSnapshot -Auth $Auth
    $display = if ($Name) { $Name } else { $script:ZaiDisplayName }
    $details = @()
    if ($usage.Level) { $details += $usage.Level }
    if ($usage.FiveHour) { $details += (T 'row.window5hPercent' @($usage.FiveHour.Percent)) }
    if ($usage.Weekly) { $details += (T 'row.windowWeekPercent' @($usage.Weekly.Percent)) }
    $reset = Format-ResetText $usage.ResetAt
    if ($reset) { $details += $reset }
    Write-WidgetLog ("usage glm {0} ok" -f $usage.Percent)
    [pscustomobject]@{
        Percent   = $usage.Percent
        Detail    = ($details -join ' · ')
        Tip       = (T 'row.glmTip' @((Format-PercentText $usage.Percent)))
        Reset     = $(if ($usage.ResetAt) { Format-ResetTime $usage.ResetAt } else { $null })
        ResetAt   = $(if ($usage.ResetAt) { ConvertTo-ResetStamp $usage.ResetAt } else { $null })
        FetchedAt = $usage.FetchedAt
    }
}

# --- GitHub Copilot ---

# hosts.json / apps.json / OpenCode auth.json 的结构随版本变化，
# 所以只按“深度优先找第一个 token 键”读取，不绑定固定层级。
function Read-CopilotTokenFromFile {
    param([string]$Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path)) { throw 'missing-credential' }
    try { $raw = Get-Content -LiteralPath $Path -Raw -Encoding utf8 | ConvertFrom-Json } catch { throw 'missing-credential' }
    $token = Find-CopilotToken $raw
    if (-not $token) { throw 'missing-credential' }
    return $token
}

function Get-CopilotAuthToken {
    param($Auth)
    if ($null -eq $Auth) { return (Get-CopilotToken) }
    if ($Auth -is [string]) { return [string]$Auth }
    if ($Auth.Token) { return [string]$Auth.Token }
    if ($Auth.AccessToken) { return [string]$Auth.AccessToken }
    return $null
}

function Convert-CopilotAuth {
    param([string]$Token, [string]$Path, [string]$Source)
    if (-not $Token) { throw 'missing-credential' }
    $accountId = 'token:' + (Get-AccountFingerprint -AccountId $Token -Prefix 'tok')
    return [pscustomobject]@{
        Token       = $Token
        AccessToken = $Token
        AccountId   = $accountId
        Path        = $Path
        Source      = $Source
        Raw         = [pscustomobject]@{ token = $Token; accountId = $accountId }
    }
}

function Read-CopilotSnapshot {
    param([string]$Path)
    $raw = Read-SecureSnapshot -Path $Path
    $token = [string]$raw.token
    if (-not $token) { throw 'missing-credential' }
    $auth = Convert-CopilotAuth -Token $token -Path $Path -Source 'snapshot'
    if ($raw.accountId) { $auth.AccountId = [string]$raw.accountId }
    return $auth
}

function Get-CopilotAccounts {
    $active = $null
    $token = Get-CopilotToken
    if ($token) { $active = Convert-CopilotAuth -Token $token -Path 'live' -Source 'live' }
    return @(Get-MergedProviderAccounts -Provider copilot -Active $active -ReadPath {
        param($Path)
        Read-CopilotSnapshot -Path $Path
    })
}

function Sync-ActiveCopilotSnapshot {
    $token = Get-CopilotToken
    if (-not $token) { return }
    $active = Convert-CopilotAuth -Token $token -Path 'live' -Source 'live'
    [void](Write-SecureSnapshot -Provider copilot -AccountId $active.AccountId -Value $active.Raw)
}

function Add-CurrentCopilotAccount {
    $active = $null
    $token = Get-CopilotToken
    if ($token) { $active = Convert-CopilotAuth -Token $token -Path 'live' -Source 'live' }
    return (Add-CurrentSnapshotAccount -Provider copilot -Auth $active -Name $(if ($active) { Get-ProviderRowName $active 'Copilot' 'Copilot' } else { $null }))
}

function Get-CopilotToken {
    foreach ($path in @($script:CopilotHostsPath, $script:CopilotAppsPath, $script:CopilotOpencodeAuthPath)) {
        try {
            $token = Read-CopilotTokenFromFile -Path $path
            if ($token) { return $token }
        } catch { }
    }
    return $null
}

function Test-CopilotCredExists {
    return [bool](Get-CopilotToken)
}

function Get-CopilotAuthHeaders {
    param([string]$Token)
    return @{
        Authorization          = 'token ' + $Token
        Accept                 = 'application/json'
        'Editor-Version'       = 'vscode/1.96.2'
        'X-Github-Api-Version' = '2025-04-01'
        'User-Agent'           = 'ai-usage-widget'
    }
}

function Get-CopilotUsageSnapshot {
    param($Auth)
    $token = Get-CopilotAuthToken $Auth
    if (-not $token) { throw 'missing-credential' }
    $data = Invoke-WidgetRest -Method Get -Uri $script:CopilotUsageUrl -Headers (Get-CopilotAuthHeaders $token)
    $usage = Convert-CopilotQuota $data
    if (-not $usage -or -not $usage.Premium) { throw 'unexpected payload' }
    $usage.FetchedAt = (Get-Date)
    return $usage
}

function Get-CopilotRowData {
    param($Auth, [string]$Name)
    $usage = Get-CopilotUsageSnapshot -Auth $Auth
    $premium = $usage.Premium
    $details = @()
    if ($usage.Plan) { $details += $usage.Plan }
    if ($premium.Unlimited) {
        $details += (T 'row.copilotUnlimited')
    } else {
        $details += (T 'row.copilotPremium' @([Math]::Round($premium.Remaining), [Math]::Round($premium.Entitlement)))
    }
    $reset = Format-ResetText $usage.ResetAt
    if ($reset) { $details += $reset }
    Write-WidgetLog ('usage copilot {0} ok' -f $premium.UsedPercent)
    [pscustomobject]@{
        Percent   = $premium.UsedPercent
        Detail    = ($details -join ' · ')
        Tip       = (T 'row.copilotTip' @((Format-PercentText $premium.UsedPercent)))
        Reset     = $(if ($usage.ResetAt) { Format-ResetTime $usage.ResetAt } else { $null })
        ResetAt   = $(if ($usage.ResetAt) { ConvertTo-ResetStamp $usage.ResetAt } else { $null })
        FetchedAt = $usage.FetchedAt
    }
}

# --- Rows / UI ---

function Get-DemoRowTable {
    $isEn = ($script:Language -eq 'en-US')
    $cBurstReset = if ($isEn) { '3h 20m' } else { '3时20分' }
    $cWeekReset  = if ($isEn) { '4d 12h' } else { '4天12时' }
    $gBurstReset = if ($isEn) { '4h 10m' } else { '4时10分' }
    $gWeekReset  = if ($isEn) { '5d 6h' } else { '5天6时' }
    return @(
        [pscustomobject]@{ Id = 'demo-deepseek'; Kind = 'deepseek'; Name = 'DeepSeek'; OpenUrl = $script:DeepSeekUsagePageUrl; Percent = 0.0; Display = '¥128.50'; Value = 128.50; Unit = 'CNY'; Detail = ((T 'row.balanceToppedUp' @('¥120.00')) + ' · ' + (T 'row.balanceGranted' @('¥8.50'))); TrendPct = @(0, 0, 0, 0, 0, 0, 0) }
        [pscustomobject]@{ Id = 'demo-workbuddy'; Kind = 'workbuddy'; Name = 'WorkBuddy'; OpenUrl = $script:WorkBuddyUsagePageUrl; Percent = 6.25; Display = (T 'workbuddy.balance' @('2400')); DailyUsed = 18.5; Detail = (T 'workbuddy.detail' @('160', '2560')); TrendPct = @(2, 2.5, 3, 4, 4.8, 5.5, 6.25) }
        [pscustomobject]@{ Id = 'demo-codex'; Kind = 'codex'; Name = 'ChatGPT'; OpenUrl = $script:CodexUsagePageUrl; Percent = 36.0; Display = '86%'; BurstRemaining = 86.0; WeeklyRemaining = 64.0; BurstResetText = $cBurstReset; WeeklyResetText = $cWeekReset; Detail = ''; TrendPct = @(12, 18, 22, 26, 30, 33, 36) }
        [pscustomobject]@{ Id = 'demo-gemini'; Kind = 'gemini'; Name = 'Gemini'; OpenUrl = $script:GeminiUsagePageUrl; Percent = 78.0; Display = '92%'; BurstRemaining = 92.0; WeeklyRemaining = 78.0; BurstResetText = $gBurstReset; WeeklyResetText = $gWeekReset; Detail = ''; TrendPct = @(95, 92, 89, 86, 83, 80, 78) }
    )
}

function Get-DemoFetchResults {
    param($Rows)
    $results = @()
    foreach ($row in @($Rows)) {
        $results += [pscustomobject]@{
            Id      = $row.Id
            Percent = [double]$row.Percent
            Display = [string]$row.Display
            Value = $row.Value
            Unit = [string]$row.Unit
            FetchedAt = (Get-Date)
            DailyUsed = $row.DailyUsed
            DailyDate = [datetime]::UtcNow.AddHours(8).ToString('yyyy-MM-dd')
            BurstRemaining = $row.BurstRemaining
            WeeklyRemaining = $row.WeeklyRemaining
            BurstResetText = [string]$row.BurstResetText
            WeeklyResetText = [string]$row.WeeklyResetText
            Detail  = [string]$row.Detail
            Tip     = ('{0} {1}' -f $row.Name, (Format-PercentText $row.Percent))
            Reset   = $null
            ResetAt = (Get-Date).AddDays(4).ToString('o')
            Error   = $null
        }
    }
    return $results
}

function Get-ProviderRows {
    if ($script:DemoMode) { return @(Get-DemoRowTable) }
    $rows = @()
    try { Sync-ActiveGrokSnapshot } catch { Write-WidgetLog ("grok snapshot $($_.Exception.Message)") }
    foreach ($acct in @(Get-GrokAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-GrokRowId $acct
            Kind    = 'grok'
            Name    = Get-GrokRowName $acct
            OpenUrl = $script:GrokUsagePageUrl
            Auth    = $acct
        }
    }
    try { Sync-ActiveGeminiSnapshot } catch { Write-WidgetLog ("gemini snapshot $($_.Exception.Message)") }
    foreach ($acct in @(Get-GeminiAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-GeminiRowId $acct
            Kind    = 'gemini'
            Name    = Get-GeminiRowName $acct
            OpenUrl = $script:GeminiUsagePageUrl
            Auth    = $acct
        }
    }
    try { Sync-ActiveKimiSnapshot } catch { Write-WidgetLog ("kimi snapshot $($_.Exception.Message)") }
    foreach ($acct in @(Get-KimiAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-ProviderRowId $acct 'kimi'
            Kind    = 'kimi'
            Name    = Get-ProviderRowName $acct 'Kimi' 'Kimi'
            OpenUrl = $script:KimiUsagePageUrl
            Auth    = $acct
        }
    }
    foreach ($acct in @(Get-CodexAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-CodexRowId $acct
            Kind    = 'codex'
            Name    = Get-AccountLabel $acct
            OpenUrl = $script:CodexUsagePageUrl
            Auth    = $acct
        }
    }
    try { Sync-ActiveCommandCodeSnapshot } catch { Write-WidgetLog ("commandcode snapshot $($_.Exception.Message)") }
    foreach ($acct in @(Get-CommandCodeAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-ProviderRowId $acct 'commandcode'
            Kind    = 'commandcode'
            Name    = Get-ProviderRowName $acct 'CommandCode' $script:CommandCodeDisplayName
            OpenUrl = $script:CommandCodeUsagePageUrl
            Auth    = $acct
        }
    }
    if (Test-ApiKeyCredExists -AuthPath $script:OpenRouterAuthPath -EnvironmentValue $env:OPENROUTER_API_KEY) {
        # 每个本机密钥一行，行名用密钥指纹，密钥本身不进入界面与日志。
        foreach ($key in @(Get-ApiKeySources -AuthPath $script:OpenRouterAuthPath -EnvironmentValue $env:OPENROUTER_API_KEY)) {
            $rowId = Get-OpenRouterRowId $key
            if (-not $rowId) { continue }
            $rows += [pscustomobject]@{
                Id      = $rowId
                Kind    = 'openrouter'
                Name    = (Get-OpenRouterKeyFingerprint $key)
                OpenUrl = $script:OpenRouterUsagePageUrl
                Auth    = [pscustomobject]@{ ApiKey = $key; ApiKeyCount = 1 }
            }
        }
    }
    # DeepSeek: expand to one row per configured API key, or keep one setup row.
    $dsAccounts = @()
    try { $dsAccounts = @(Get-DeepSeekAccounts) } catch { $dsAccounts = @() }
    if ($dsAccounts.Count -gt 0) {
        foreach ($acct in $dsAccounts) {
            $dsName = if ($acct.Label) { [string]$acct.Label } else { $script:DeepSeekDisplayName }
            $rows += [pscustomobject]@{
                Id      = [string]$acct.RowId
                Kind    = 'deepseek'
                Name    = $dsName
                OpenUrl = $script:DeepSeekUsagePageUrl
                Auth    = $acct
            }
        }
    } else {
        $rows += [pscustomobject]@{
            Id      = 'deepseek'
            Kind    = 'deepseek'
            Name    = $script:DeepSeekDisplayName
            OpenUrl = $script:DeepSeekUsagePageUrl
            Auth    = $null
        }
    }
    # WorkBuddy: expand to one row per signed-in account, or keep one setup row.
    $wbAccounts = @()
    try { $wbAccounts = @(Get-WorkBuddyAccounts) } catch { $wbAccounts = @() }
    if ($wbAccounts.Count -gt 0) {
        foreach ($acct in $wbAccounts) {
            $rows += [pscustomobject]@{
                Id      = [string]$acct.RowId
                Kind    = 'workbuddy'
                Name    = 'WorkBuddy'
                OpenUrl = $script:WorkBuddyUsagePageUrl
                Auth    = $acct
            }
        }
    } else {
        $rows += [pscustomobject]@{
            Id      = 'workbuddy'
            Kind    = 'workbuddy'
            Name    = 'WorkBuddy'
            OpenUrl = $script:WorkBuddyUsagePageUrl
            Auth    = $null
        }
    }
    if (Test-ClineCredExists) {
        $clineAccounts = @(Get-ClineAccounts)
        Sync-ActiveClineSnapshot $clineAccounts
        foreach ($acct in $clineAccounts) {
            $rows += [pscustomobject]@{
                Id      = Get-ClineRowId $acct
                Kind    = 'cline'
                Name    = Get-ClineRowName $acct
                OpenUrl = $script:ClineUsagePageUrl
                Auth    = $acct
            }
        }
    }
    try { Sync-ActiveClaudeSnapshot } catch { Write-WidgetLog ("claude snapshot $($_.Exception.Message)") }
    foreach ($acct in @(Get-ClaudeAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-ProviderRowId $acct 'claude'
            Kind    = 'claude'
            Name    = Get-ProviderRowName $acct 'Claude' $script:ClaudeDisplayName
            OpenUrl = $script:ClaudeUsagePageUrl
            Auth    = $acct
        }
    }
    foreach ($acct in @(Get-CursorAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-ProviderRowId $acct 'cursor'
            Kind    = 'cursor'
            Name    = Get-ProviderRowName $acct 'Cursor' $script:CursorDisplayName
            OpenUrl = $script:CursorUsagePageUrl
            Auth    = $acct
        }
    }
    try { Sync-ActiveZaiSnapshot } catch { Write-WidgetLog ("glm snapshot $($_.Exception.Message)") }
    foreach ($acct in @(Get-ZaiAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-ProviderRowId $acct 'glm'
            Kind    = 'glm'
            Name    = Get-ProviderRowName $acct 'GLM' $script:ZaiDisplayName
            OpenUrl = $script:ZaiUsagePageUrl
            Auth    = $acct
        }
    }
    try { Sync-ActiveCopilotSnapshot } catch { Write-WidgetLog ("copilot snapshot $($_.Exception.Message)") }
    foreach ($acct in @(Get-CopilotAccounts)) {
        $rows += [pscustomobject]@{
            Id      = Get-ProviderRowId $acct 'copilot'
            Kind    = 'copilot'
            Name    = Get-ProviderRowName $acct 'Copilot' $script:CopilotDisplayName
            OpenUrl = $script:CopilotUsagePageUrl
            Auth    = $acct
        }
    }
    return $rows
}

function Get-StartupShortcutPath {
    Join-Path ([Environment]::GetFolderPath('Startup')) 'AI 余额悬浮窗.lnk'
}

function Get-LegacyStartupShortcutPaths {
    $dir = [Environment]::GetFolderPath('Startup')
    @(
        (Join-Path $dir 'Grok 周用量.lnk'),
        (Join-Path $dir 'Kimi 周用量.lnk'),
        (Join-Path $dir 'ChatGPT 周用量.lnk'),
        (Join-Path $dir 'AI 周用量.lnk')
    )
}

function Remove-LegacyStartupShortcuts {
    foreach ($p in (Get-LegacyStartupShortcutPaths)) {
        if (Test-Path -LiteralPath $p) {
            try { Remove-Item -LiteralPath $p -Force } catch { }
        }
    }
}

function Write-LauncherVbs {
    $content = @'
Option Explicit

Dim fso, sh, dirName, ps1Path, exePath
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh = CreateObject("WScript.Shell")

dirName = fso.GetParentFolderName(WScript.ScriptFullName)
ps1Path = dirName & "\AiUsageWidget.ps1"

If Not fso.FileExists(ps1Path) Then
    MsgBox "Widget script not found:" & vbCrLf & ps1Path, vbExclamation, "AI Usage Widget"
    WScript.Quit 1
End If

exePath = FindPowerShell()
If exePath = "" Then
    MsgBox "Neither pwsh.exe nor powershell.exe was found.", vbCritical, "AI Usage Widget"
    WScript.Quit 1
End If

sh.Run """" & exePath & """ -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File """ & ps1Path & """", 0, False

' Prefer PowerShell 7 at its default install path, then Windows PowerShell 5.1.
Function FindPowerShell()
    Dim p
    FindPowerShell = ""
    p = "C:\Program Files\PowerShell\7\pwsh.exe"
    If fso.FileExists(p) Then
        FindPowerShell = p
        Exit Function
    End If
    p = sh.ExpandEnvironmentStrings("%WINDIR%") & "\System32\WindowsPowerShell\v1.0\powershell.exe"
    If fso.FileExists(p) Then FindPowerShell = p
End Function
'@
    # Write the bytes verbatim: Set-Content appends a platform newline, which turned the
    # tracked launcher into a permanently "modified" file in a git checkout.
    [IO.File]::WriteAllText($script:VbsPath, ($content.TrimEnd("`r", "`n") + "`n"), [Text.Encoding]::ASCII)
}

function New-Shortcut {
    param([string]$Path, [string]$Target, [string]$WorkDir, [string]$Desc, [string]$IconLocation = '')
    $wsh = New-Object -ComObject WScript.Shell
    $lnk = $wsh.CreateShortcut($Path)
    $lnk.TargetPath = $Target
    $lnk.WorkingDirectory = $WorkDir
    $lnk.WindowStyle = 7
    $lnk.Description = $Desc
    if ($IconLocation) { $lnk.IconLocation = $IconLocation }
    $lnk.Save()
}

function Get-PreferredLauncherTarget {
    if ($script:ExeLauncherPath -and (Test-Path -LiteralPath $script:ExeLauncherPath -PathType Leaf)) {
        return @{ Target = $script:ExeLauncherPath; WorkDir = $script:DataDir; Icon = ($script:ExeLauncherPath + ',0') }
    }
    return @{ Target = $script:VbsPath; WorkDir = $script:WidgetDir; Icon = '' }
}

function Install-Widget {
    $launch = Get-PreferredLauncherTarget
    if ($launch.Target -eq $script:VbsPath) { Write-LauncherVbs }
    Remove-LegacyStartupShortcuts
    New-Shortcut -Path (Get-StartupShortcutPath) -Target $launch.Target -WorkDir $launch.WorkDir -Desc (T 'shortcut.desc') -IconLocation $launch.Icon
    Write-Host (T 'startup.added' @($launch.WorkDir))
}

function Uninstall-Widget {
    $p = Get-StartupShortcutPath
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
    Remove-LegacyStartupShortcuts
    Write-Host (T 'startup.removed' @($script:WidgetDir))
}

function Ensure-SingleInstance {
    $name = if ($script:DemoMode) { 'Local\AiUsageDesktopWidgetDemo' } else { 'Local\AiUsageDesktopWidget' }
    $wakeName = $name + 'Wake'
    $script:Mutex = New-Object System.Threading.Mutex($false, $name)
    $owned = $false
    try {
        $owned = $script:Mutex.WaitOne(0, $false)
    } catch [System.Threading.AbandonedMutexException] {
        $owned = $true
        Write-WidgetLog 'took over an abandoned single-instance mutex'
    }
    if (-not $owned) {
        try {
            $evt = [System.Threading.EventWaitHandle]::OpenExisting($wakeName)
            [void]$evt.Set()
            $evt.Dispose()
            Write-WidgetLog 'another instance is already running (signaled wake)'
        } catch {
            Write-WidgetLog 'another instance is already running'
        }
        exit 0
    }
    try {
        $created = $false
        $script:WakeEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, $wakeName, [ref]$created)
    } catch { }
}

function Get-ClampedLocation {
    param([int]$X, [int]$Y, [int]$W, [int]$H)
    foreach ($s in [System.Windows.Forms.Screen]::AllScreens) {
        $wa = $s.WorkingArea
        if ($X -ge ($wa.Left - 40) -and $Y -ge ($wa.Top - 40) -and $X -lt $wa.Right -and $Y -lt $wa.Bottom) {
            $nx = [Math]::Min([Math]::Max($X, $wa.Left), $wa.Right - $W)
            $ny = [Math]::Min([Math]::Max($Y, $wa.Top), $wa.Bottom - $H)
            return New-Object System.Drawing.Point $nx, $ny
        }
    }
    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    return New-Object System.Drawing.Point ($wa.Right - $W - 24), ($wa.Top + 24)
}

function New-Label {
    param($Parent, [string]$Name, [int]$X, [int]$Y, [int]$W, [int]$H, $Font, $Color, [string]$Align = 'TopLeft')
    $lbl = New-Object System.Windows.Forms.Label
    $lbl.Name = $Name
    $lbl.Location = New-Object System.Drawing.Point $X, $Y
    $lbl.Size = New-Object System.Drawing.Size $W, $H
    $lbl.Font = $Font
    Set-UiColor $lbl 'ForeColor' $Color.ToArgb()
    Set-UiColor $lbl 'BackColor' ([System.Drawing.Color]::Transparent.ToArgb())
    $lbl.TextAlign = [System.Drawing.ContentAlignment]$Align
    $lbl.Parent = $Parent
    return $lbl
}

function Test-WidgetPositionLocked {
    try { return [bool]$script:Config.lockPosition } catch { return $false }
}

function Bind-Drag {
    param($Control)
    $Control.Add_MouseDown({
        try {
            if ((Test-WidgetPositionLocked)) { return }
            if ($_.Button -eq [System.Windows.Forms.MouseButtons]::Left -and $script:Ui -and $script:Ui.Form) {
                $script:Drag = $true
                $script:DragOffset = $_.Location
            }
        } catch { }
    })
    $Control.Add_MouseMove({
        try {
            if ((Test-WidgetPositionLocked)) { return }
            if ($script:Drag -and $_.Button -eq [System.Windows.Forms.MouseButtons]::Left -and $script:Ui -and $script:Ui.Form) {
                $script:Ui.Form.Left += [int]$_.X - [int]$script:DragOffset.X
                $script:Ui.Form.Top += [int]$_.Y - [int]$script:DragOffset.Y
            }
        } catch { }
    })
    $Control.Add_MouseUp({
        try {
            if ((Test-WidgetPositionLocked)) { $script:Drag = $false; return }
            if ($script:Drag -and $script:Ui -and $script:Ui.Form) {
                $script:Drag = $false
                $f = $script:Ui.Form
                $clamped = Get-ClampedLocation $f.Left $f.Top $f.Width $f.Height
                $f.Location = New-Object System.Drawing.Point ([int]$clamped.X), ([int]$clamped.Y)
                Save-State $f
                Send-BehindWindows $f
            }
        } catch { Write-WidgetLog ("drag $($_.Exception.Message)") }
    })
    $Control.Add_MouseDoubleClick({
        try {
            $tag = $this.Tag
            $url = if ($tag -is [hashtable]) { [string]$tag.Url } else { [string]$tag }
            if ($url) { Start-Process $url }
        } catch { }
    })
}

# The layout below is authored in 96-DPI pixels, but the widget runs DPI aware
# (Hide-ConsoleWindow calls SetProcessDPIAware), so fonts declared in points
# render at the device DPI. Scaling every literal by the device scale keeps the
# design proportions on 125%/150%/200% displays; otherwise the percent label and
# the detail line overflow their fixed-size boxes and get clipped.
function Get-UiScale {
    param($Form)
    if ($null -ne $script:UiScale) { return $script:UiScale }
    $dpi = 0.0
    try {
        if ($Form -and -not $Form.IsDisposed) {
            $hwnd = $Form.Handle
            $wDpi = [double][NativeWin]::GetDpiForWindow([IntPtr]$hwnd)
            if ($wDpi -gt $dpi) { $dpi = $wDpi }
        }
    } catch { }
    try {
        $sDpi = [double][NativeWin]::GetDpiForSystem()
        if ($sDpi -gt $dpi) { $dpi = $sDpi }
    } catch { }
    try {
        if ($Form -and -not $Form.IsDisposed) {
            $graphics = $Form.CreateGraphics()
            try { if ($graphics.DpiX -gt $dpi) { $dpi = [double]$graphics.DpiX } } finally { $graphics.Dispose() }
        }
    } catch { }
    if ($dpi -le 0) {
        try {
            $g = [System.Drawing.Graphics]::FromHwnd([IntPtr]::Zero)
            try { $dpi = [double]$g.DpiX } finally { $g.Dispose() }
        } catch { }
    }
    if ($dpi -le 0 -or $dpi -gt 960) { $dpi = 96.0 }
    $script:UiScale = $dpi / 96.0
    return $script:UiScale
}

function New-UiFont {
    param([string]$Family, [double]$PtSize, [System.Drawing.FontStyle]$Style = [System.Drawing.FontStyle]::Regular)
    $pxSize = [float]([Math]::Max(8.0, $PtSize * (96.0 / 72.0) * (Get-UiScale)))
    return New-Object System.Drawing.Font $Family, $pxSize, $Style, ([System.Drawing.GraphicsUnit]::Pixel)
}

function Scale-Px {
    param([double]$Value)
    return [int][Math]::Round($Value * (Get-UiScale))
}

function Get-UiMetrics {
    param($Form)
    if ($null -ne $script:UiMetrics) { return $script:UiMetrics }
    $null = Get-UiScale $Form
    $layout = 'full'
    $showTrend = $true
    try {
        if ($script:Config) {
            $layout = [string]$script:Config.layout
            $showTrend = [bool]$script:Config.showTrend
        }
    } catch { }
    $columns = 1
    try { if ($script:Config) { $columns = [int]$script:Config.columns } } catch { }
    $script:UiMetrics = Get-WidgetLayoutMetrics -Scale (Get-UiScale) -Layout $layout -ShowTrend $showTrend -Columns $columns
    return $script:UiMetrics
}

function Get-FormHeight {
    param([int]$RowCount)
    return (Get-WidgetFormHeight -Metrics (Get-UiMetrics) -RowCount $RowCount)
}

function Get-ProviderAccentColor {
    param([string]$Kind)
    $theme = if ($script:Config -and $script:Config.theme) { [string]$script:Config.theme } else { 'dark' }
    $rgb = Get-WidgetProviderAccent -Kind $Kind -Theme $theme
    return [System.Drawing.Color]::FromArgb([int]$rgb[0], [int]$rgb[1], [int]$rgb[2])
}

function Get-WidgetColorRef {
    param([string]$Name)
    $c = Get-WidgetColor $Name
    return ([int]$c.R -bor ([int]$c.G -shl 8) -bor ([int]$c.B -shl 16))
}

function Apply-FormChrome {
    param($Form)
    if (-not $Form -or $Form.IsDisposed) { return }
    $isDark = ((ConvertTo-WidgetTheme $script:Config.theme) -eq 'dark')
    $borderRef = Get-WidgetColorRef 'WindowBorder'
    $dwmOk = $false
    try { $dwmOk = [NativeWin]::TryEnableWin11Corners([IntPtr]$Form.Handle, $borderRef, $isDark) } catch { $dwmOk = $false }
    if ($dwmOk) {
        $old = $Form.Region
        $Form.Region = $null
        if ($old) { try { $old.Dispose() } catch { } }
    } else {
        $m = Get-UiMetrics $Form
        $round = New-RoundRectPath 0 0 $Form.Width $Form.Height $m.Radius
        $old = $Form.Region
        try { $Form.Region = New-Object System.Drawing.Region($round) } catch { }
        if ($old) { try { $old.Dispose() } catch { } }
    }
    try {
        if ($script:Ui -and $script:Ui.Menu) {
            $tbl = New-Object ModernColorTable (Get-WidgetColor 'Card'), (Get-WidgetColor 'CardBorder'), (Get-WidgetColor 'CardHover'), (Get-WidgetColor 'Divider')
            $rnd = New-Object ModernMenuRenderer $tbl, (Get-WidgetColor 'Text'), (Get-WidgetColor 'Muted'), (Get-WidgetColor 'Accent')
            $script:Ui.Menu.Renderer = $rnd
            $script:Ui.Menu.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9.0)
        }
    } catch { }
}

function New-CapsuleBarControl {
    param($Parent, [int]$X, [int]$Y, [int]$W, [int]$H, $TagUrl)
    $bar = New-Object BufferedPanel
    $bar.SetBounds($X, $Y, $W, $H)
    $bar.BackColor = [System.Drawing.Color]::Transparent
    $bar.Tag = @{ Url = $TagUrl; Pct = 0.0; Color = (Get-WidgetColor 'Ok'); Color2 = (Get-WidgetColor 'Accent'); Track = (Get-WidgetColor 'Track') }
    $bar.Parent = $Parent
    $bar.Add_Paint({
        param($sender, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $data = $sender.Tag
            $w = $sender.Width
            $h = $sender.Height
            if ($w -le 2 -or $h -le 2) { return }
            $r = [Math]::Max(2, [int]($h / 2))
            $trackPath = New-RoundRectPath 0 0 ($w - 1) ($h - 1) $r
            $tb = New-Object System.Drawing.SolidBrush $data.Track
            $g.FillPath($tb, $trackPath)
            $tb.Dispose(); $trackPath.Dispose()

            $pct = [Math]::Max(0.0, [Math]::Min(100.0, [double]$data.Pct))
            if ($pct -gt 0.5) {
                $fillW = [Math]::Max($h, [int][Math]::Round($w * $pct / 100.0))
                $fillW = [Math]::Min($w - 1, $fillW)
                $fillPath = New-RoundRectPath 0 0 $fillW ($h - 1) $r
                $rect = New-Object System.Drawing.Rectangle 0, 0, ([Math]::Max(2, $fillW)), $h
                $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush $rect, $data.Color, $data.Color2, 0.0
                $g.FillPath($grad, $fillPath)
                $grad.Dispose(); $fillPath.Dispose()
            }
        } catch { }
    })
    return $bar
}

function New-ResetBadgeControl {
    param($Parent, [int]$X, [int]$Y, [int]$W, [int]$H, $TagUrl)
    $badge = New-Object BufferedPanel
    $badge.SetBounds($X, $Y, $W, $H)
    $badge.BackColor = [System.Drawing.Color]::Transparent
    $badge.Visible = $false
    $badge.Tag = @{ Url = $TagUrl; Text = '' }
    $badge.Parent = $Parent
    $badge.Add_Paint({
        param($sender, $e)
        try {
            $txt = [string]$sender.Tag.Text
            if (-not $txt) { return }
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $sc = Get-UiScale
            $w = $sender.Width - 1
            $h = $sender.Height - 1
            if ($w -le 4 -or $h -le 4) { return }
            $r = [Math]::Max(3, [int][Math]::Round($h / 2.0))
            $path = New-RoundRectPath 0 0 $w $h $r
            $bg = New-Object System.Drawing.SolidBrush (Get-WidgetColor 'ResetBadgeBg')
            $g.FillPath($bg, $path)
            $bg.Dispose()
            $pen = New-Object System.Drawing.Pen (Get-WidgetColor 'ResetBadgeBorder'), ([float][Math]::Max(1.0, 0.85 * $sc))
            $g.DrawPath($pen, $path)
            $pen.Dispose()
            $path.Dispose()

            $font = New-UiFont 'Microsoft YaHei UI' 7.25 ([System.Drawing.FontStyle]::Bold)
            $rect = New-Object System.Drawing.Rectangle 0, 0, $sender.Width, $sender.Height
            $flags = [System.Windows.Forms.TextFormatFlags]::HorizontalCenter -bor [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::SingleLine -bor [System.Windows.Forms.TextFormatFlags]::NoPadding
            [System.Windows.Forms.TextRenderer]::DrawText($g, $txt, $font, $rect, (Get-WidgetColor 'ResetBadgeText'), $flags)
            $font.Dispose()
        } catch { }
    })
    return $badge
}

function Set-ResetBadgeValue {
    param($Badge, [string]$Text)
    if (-not $Badge) { return }
    $clean = ([string]$Text).Trim()
    if (-not $clean) {
        $Badge.Tag.Text = ''
        $Badge.Visible = $false
        return
    }
    $sc = Get-UiScale
    $Badge.Tag.Text = $clean
    $font = New-UiFont 'Microsoft YaHei UI' 7.25 ([System.Drawing.FontStyle]::Bold)
    $measured = [System.Windows.Forms.TextRenderer]::MeasureText($clean, $font)
    $font.Dispose()
    $maxW = if ($Badge.Tag.MaxWidth) { [int]$Badge.Tag.MaxWidth } else { Scale-Px 132 }
    $w = [Math]::Min($maxW, [Math]::Max((Scale-Px 44), $measured.Width + (Scale-Px 14)))
    $Badge.Width = $w
    $Badge.Visible = $true
    $Badge.Invalidate()
}

function Set-CapsuleBarValue {
    param($Bar, [double]$FillPercent, [double]$RiskPercent, [System.Drawing.Color]$AccentColor)
    if (-not $Bar) { return }
    $data = $Bar.Tag
    $data.Pct = [Math]::Max(0.0, [Math]::Min(100.0, $FillPercent))
    $data.Track = Get-WidgetColor 'Track'
    if ($RiskPercent -ge 85) {
        $c1 = [System.Drawing.Color]::FromArgb(239, 68, 68)
        $c2 = [System.Drawing.Color]::FromArgb(251, 146, 60)
    } elseif ($RiskPercent -ge 65) {
        $c1 = [System.Drawing.Color]::FromArgb(245, 158, 11)
        $c2 = [System.Drawing.Color]::FromArgb(251, 191, 36)
    } else {
        $c1 = $AccentColor
        $c2 = [System.Drawing.Color]::FromArgb(
            [Math]::Min(255, $AccentColor.R + 28),
            [Math]::Min(255, $AccentColor.G + 22),
            [Math]::Min(255, $AccentColor.B + 30)
        )
    }
    $data.Color = $c1
    $data.Color2 = $c2
    $Bar.Tag = $data
    $Bar.Invalidate()
}

function Rebuild-ProviderRows {
    param($Form, $Specs)
    if ($script:Ui.RowControls) {
        foreach ($c in $script:Ui.RowControls) {
            try { $Form.Controls.Remove($c); $c.Dispose() } catch { }
        }
    }
    $script:Ui.RowControls = New-Object System.Collections.Generic.List[object]
    $script:Ui.Rows = New-Object System.Collections.Generic.List[hashtable]

    $fg = (Get-WidgetColor 'Text')
    $muted = (Get-WidgetColor 'Muted')
    $m = Get-UiMetrics $Form
    if (-not $script:Fonts) {
        $script:Fonts = @{
            Name     = New-UiFont 'Microsoft YaHei UI' ([double]$m.FontName) ([System.Drawing.FontStyle]::Bold)
            Sub      = New-UiFont 'Microsoft YaHei UI' ([double]$m.FontDetail)
            Pct      = New-UiFont 'Segoe UI Semibold' ([double]$m.FontPct)
            DualPct  = New-UiFont 'Segoe UI' ([double]$(if ($m.FontDualPct) { $m.FontDualPct } else { 12.0 })) ([System.Drawing.FontStyle]::Bold)
            SmallPct = New-UiFont 'Segoe UI Semibold' ([double]([Math]::Max(8.5, $m.FontName + 0.25)))
            Balance  = New-UiFont 'Segoe UI Semibold' ([double]([Math]::Max(11.0, $m.FontPct - 1.0)))
            Detail   = New-UiFont 'Microsoft YaHei UI' ([double]$m.FontDetail)
        }
    }
    $nameFont = $script:Fonts.Name
    $smallPctFont = $script:Fonts.SmallPct
    $detailFont = $script:Fonts.Detail
    $rowHeights = @($Specs | ForEach-Object { Get-WidgetProviderRowHeight -Metrics $m -Kind $_.Kind })
    $index = 0
    $isCompact = ($m.Layout -eq 'compact')

    foreach ($spec in $Specs) {
        $anchor = Get-WidgetLayoutRowAnchor -Metrics $m -Index $index -RowHeights $rowHeights
        $cardX = $anchor.X
        $cardY = $anchor.Y
        $cardW = $m.ContentW
        $cardH = $rowHeights[$index]
        $accent = Get-ProviderAccentColor $spec.Kind
        $amountRow = ($spec.Kind -in @('deepseek', 'workbuddy'))
        $dualBarRow = ($spec.Kind -in @('codex', 'gemini'))

        $card = New-Object BufferedPanel
        $card.SetBounds($cardX, $cardY, $cardW, $cardH)
        $card.BackColor = Get-WidgetColor 'Background'
        $cardNameTop = if ($isCompact) { Scale-Px 7 } else { Scale-Px 10 }
        $card.Tag = @{
            Url = $spec.OpenUrl
            Accent = $accent
            Radius = $m.CardRadius
            Hovered = $false
            DotCenterY = ($cardNameTop + $m.NameH / 2.0)
        }
        $card.Parent = $Form
        $card.Add_Paint({
            param($sender, $e)
            try {
                $g = $e.Graphics
                $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                $d = $sender.Tag
                $w = $sender.Width - 1
                $h = $sender.Height - 1
                $r = [int]$d.Radius
                $bgColor = if ($d.Hovered) { Get-WidgetColor 'CardHover' } else { Get-WidgetColor 'Card' }
                $bdColor = Get-WidgetColor 'CardBorder'
                $path = New-RoundRectPath 0 0 $w $h $r
                $fill = New-Object System.Drawing.SolidBrush $bgColor
                $g.FillPath($fill, $path)
                $fill.Dispose()
                $pen = New-Object System.Drawing.Pen $bdColor, ([float][Math]::Max(1.0, (Get-UiScale) * 0.85))
                $g.DrawPath($pen, $path)
                $pen.Dispose()
                $path.Dispose()

                $sc = Get-UiScale
                $barW = [Math]::Max(3, [int][Math]::Round(3.0 * $sc))
                $barX = [int][Math]::Round(4.0 * $sc)
                $barMargin = [int][Math]::Round(11.0 * $sc)
                $barH = [Math]::Max(14, $sender.Height - $barMargin * 2)
                $barY = [int](($sender.Height - $barH) / 2)
                $ab = New-Object System.Drawing.SolidBrush $d.Accent
                $ap = New-RoundRectPath $barX $barY $barW $barH ([Math]::Max(1, [int][Math]::Round(1.5 * $sc)))
                $g.FillPath($ab, $ap)
                $ab.Dispose(); $ap.Dispose()

                $dotD = [float](7.0 * $sc)
                $dotX = [float](14.0 * $sc)
                $dotY = [float]($d.DotCenterY - $dotD / 2.0)
                $dotBrush = New-Object System.Drawing.SolidBrush $d.Accent
                $g.FillEllipse($dotBrush, $dotX, $dotY, $dotD, $dotD)
                $dotBrush.Dispose()
            } catch { }
        })
        $card.Add_MouseEnter({ $this.Tag.Hovered = $true; $this.Invalidate() })
        $card.Add_MouseLeave({
            $pt = $this.PointToClient([System.Windows.Forms.Cursor]::Position)
            if (-not $this.ClientRectangle.Contains($pt)) { $this.Tag.Hovered = $false; $this.Invalidate() }
        })
        $card.Add_DoubleClick({
            try { if ($this.Tag -and $this.Tag.Url) { Start-Process ([string]$this.Tag.Url) } } catch { }
        })

        $padX = $m.CardPadX
        $innerX = $padX + (Scale-Px 12)
        $innerW = $cardW - $padX - $innerX
        $fullInnerX = $padX
        $fullInnerW = $cardW - $padX * 2

        $nameW = if ($amountRow) { Scale-Px 114 } elseif ($dualBarRow) { $innerW } else { Scale-Px 148 }
        $nameTop = $cardNameTop
        $lblName = New-Label $card "name-$index" $innerX $nameTop $nameW $m.NameH $nameFont $fg 'MiddleLeft'
        $lblName.UseCompatibleTextRendering = $false
        $lblName.Text = $spec.Name
        $lblName.Tag = $spec.OpenUrl
        $lblName.AutoEllipsis = $true

        $secondaryPct = $null; $secondaryBar = $null; $windowLabel = $null; $weeklyLabel = $null; $headerReset = $null
        $barFill = $null; $lblPct = $null; $lblDetail = $null; $trend = $null

        if ($amountRow) {
            $valTop = if ($isCompact) { Scale-Px 5 } else { Scale-Px 7 }
            $valX = $innerX + $nameW - (Scale-Px 4)
            $valW = $cardW - $padX - $valX
            $lblPct = New-Label $card "pct-$index" $valX $valTop $valW $m.PctH $script:Fonts.Balance $fg 'MiddleRight'
            $lblPct.UseCompatibleTextRendering = $false
            $lblPct.Text = '--'
            $lblPct.Tag = $spec.OpenUrl
            $lblPct.AutoEllipsis = $true

            $detTop = if ($isCompact) { Scale-Px 30 } else { Scale-Px 41 }
            $lblDetail = New-Label $card "detail-$index" $fullInnerX $detTop $fullInnerW (Scale-Px 18) $detailFont $muted 'MiddleLeft'
            $lblDetail.UseCompatibleTextRendering = $false
            $lblDetail.Text = ''
            $lblDetail.Tag = $spec.OpenUrl
            $lblDetail.AutoEllipsis = $true
        } elseif ($dualBarRow) {
            $hdrResetW = [Math]::Min((Scale-Px 190), [Math]::Max((Scale-Px 140), ($cardW - $innerX - $padX - (Scale-Px 80) - (Scale-Px 4))))
            $lblName.Width = [Math]::Max((Scale-Px 60), ($cardW - $innerX - $padX - $hdrResetW - (Scale-Px 4)))
            $hdrResetFont = New-UiFont 'Microsoft YaHei UI' 7.5
            $headerReset = New-Label $card "hreset-$index" ($cardW - $padX - $hdrResetW) $nameTop $hdrResetW $m.NameH $hdrResetFont (Get-WidgetColor 'ResetBadgeText') 'MiddleRight'
            $headerReset.UseCompatibleTextRendering = $false
            $headerReset.Text = ''
            $headerReset.Tag = $spec.OpenUrl
            $headerReset.AutoEllipsis = $true

            $lbl1Top = if ($isCompact) { Scale-Px 27 } else { Scale-Px 33 }
            $bar1Top = if ($isCompact) { Scale-Px 49 } else { Scale-Px 56 }
            $lbl2Top = if ($isCompact) { Scale-Px 58 } else { Scale-Px 68 }
            $bar2Top = if ($isCompact) { Scale-Px 80 } else { Scale-Px 91 }
            $rowLineH = if ($isCompact) { Scale-Px 20 } else { Scale-Px 22 }
            $winTagW = Scale-Px 58
            $pctW = Scale-Px 76

            $windowLabel = New-Label $card "win-$index" $fullInnerX $lbl1Top $winTagW $rowLineH $detailFont $muted 'MiddleLeft'
            $windowLabel.UseCompatibleTextRendering = $false
            $windowLabel.Text = (T 'row.short5hLabel')

            $lblPct = New-Label $card "pct-$index" ($cardW - $padX - $pctW) $lbl1Top $pctW $rowLineH $script:Fonts.DualPct $fg 'MiddleRight'
            $lblPct.UseCompatibleTextRendering = $false
            $lblPct.Text = '--%'
            $lblPct.Tag = $spec.OpenUrl

            $barFill = New-CapsuleBarControl -Parent $card -X $fullInnerX -Y $bar1Top -W $fullInnerW -H $m.BarH -TagUrl $spec.OpenUrl

            $weeklyLabel = New-Label $card "wk-$index" $fullInnerX $lbl2Top $winTagW $rowLineH $detailFont $muted 'MiddleLeft'
            $weeklyLabel.UseCompatibleTextRendering = $false
            $weeklyLabel.Text = (T 'row.shortWeekLabel')

            $secondaryPct = New-Label $card "wkpct-$index" ($cardW - $padX - $pctW) $lbl2Top $pctW $rowLineH $script:Fonts.DualPct $fg 'MiddleRight'
            $secondaryPct.UseCompatibleTextRendering = $false
            $secondaryPct.Text = '--%'
            $secondaryPct.Tag = $spec.OpenUrl

            $secondaryBar = New-CapsuleBarControl -Parent $card -X $fullInnerX -Y $bar2Top -W $fullInnerW -H $m.BarH -TagUrl $spec.OpenUrl

            $detTop = if ($isCompact) { Scale-Px 89 } else { Scale-Px 103 }
            $detH = if ($isCompact) { Scale-Px 16 } else { Scale-Px 17 }
            $lblDetail = New-Label $card "detail-$index" $fullInnerX $detTop $fullInnerW $detH $detailFont (Get-WidgetColor 'ErrorText') 'MiddleLeft'
            $lblDetail.UseCompatibleTextRendering = $false
            $lblDetail.Text = ''
            $lblDetail.Visible = $false
            $lblDetail.Tag = $spec.OpenUrl
            $lblDetail.AutoEllipsis = $true
        } else {
            $lblPct = New-Label $card "pct-$index" ($innerX + $nameW) ($nameTop - (Scale-Px 2)) ($cardW - $padX - ($innerX + $nameW)) $m.PctH $smallPctFont $fg 'MiddleRight'
            $lblPct.UseCompatibleTextRendering = $false
            $lblPct.Text = '--%'
            $lblPct.Tag = $spec.OpenUrl

            $barW = if ($m.BarTrackW -lt $fullInnerW) { $m.BarTrackW } else { $fullInnerW }
            $barFill = New-CapsuleBarControl -Parent $card -X $fullInnerX -Y $m.BarTop -W $barW -H $m.BarH -TagUrl $spec.OpenUrl

            $lblDetail = New-Label $card "detail-$index" $fullInnerX $m.DetailTop $fullInnerW (Scale-Px 18) $detailFont $muted 'MiddleLeft'
            $lblDetail.UseCompatibleTextRendering = $false
            $lblDetail.Text = ''
            $lblDetail.Tag = $spec.OpenUrl
            $lblDetail.AutoEllipsis = $true

            if ($m.BarTrackW -lt $fullInnerW) {
                $trend = New-Object BufferedPanel
                $trend.Location = New-Object System.Drawing.Point ($fullInnerX + $m.BarTrackW + $m.TrendGap), ($m.BarTop - $m.TrendPad)
                $trend.Size = New-Object System.Drawing.Size $m.TrendW, $m.TrendH
                $trend.BackColor = [System.Drawing.Color]::Transparent
                $trend.Tag = @{ Url = $spec.OpenUrl; Points = @(); Argb = $accent.ToArgb() }
                $trend.Parent = $card
                $trend.Add_Paint({
                    param($sender, $e)
                    try {
                        $data = $sender.Tag
                        if (-not $data -or -not $data.Points -or $data.Points.Count -lt 2) { return }
                        $pts = New-Object 'System.Drawing.PointF[]' $data.Points.Count
                        for ($i = 0; $i -lt $data.Points.Count; $i++) {
                            $pts[$i] = [System.Drawing.PointF]::new([float]$data.Points[$i].X, [float]$data.Points[$i].Y)
                        }
                        $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb([int]$data.Argb)), 1.5
                        $e.Graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                        $e.Graphics.DrawLines($pen, $pts)
                        $pen.Dispose()
                    } catch { }
                })
            }
        }

        $rowControls = @($card, $lblName, $headerReset, $lblPct, $barFill, $secondaryPct, $secondaryBar, $windowLabel, $weeklyLabel, $lblDetail, $trend) | Where-Object { $null -ne $_ }
        foreach ($c in $rowControls) {
            $c.ContextMenuStrip = $script:Ui.Menu
            Bind-Drag $c
            if ($c -ne $card) {
                $c.Add_MouseEnter({ param($s, $e) try { if ($s.Parent -and $s.Parent.Tag) { $s.Parent.Tag.Hovered = $true; $s.Parent.Invalidate() } } catch { } })
                $c.Add_DoubleClick({ param($s, $e) try { if ($s.Parent -and $s.Parent.Tag -and $s.Parent.Tag.Url) { Start-Process ([string]$s.Parent.Tag.Url) } } catch { } })
            }
        }
        [void]$script:Ui.RowControls.Add($card)
        $rowObj = @{
            Id               = $spec.Id
            Kind             = $spec.Kind
            Name             = $spec.Name
            Auth             = $spec.Auth
            Accent           = $accent
            Card             = $card
            Pct              = $lblPct
            BarFill          = $barFill
            SecondaryPct     = $secondaryPct
            SecondaryBarFill = $secondaryBar
            HeaderReset      = $headerReset
            Detail           = $lblDetail
            Trend            = $trend
            Controls         = $rowControls
        }
        [void]$script:Ui.Rows.Add($rowObj)
        if (-not $script:DemoMode -and $script:LastRowCache -and $script:LastRowCache.ContainsKey($spec.Id)) {
            $ce = $script:LastRowCache[$spec.Id]
            try {
                Set-RowUsage $rowObj ([double]$ce.percent) ([string]$ce.detail) ([string]$ce.display) -BurstRemaining $ce.burstRemaining -WeeklyRemaining $ce.weeklyRemaining -BurstResetText ([string]$ce.burstResetText) -WeeklyResetText ([string]$ce.weeklyResetText) | Out-Null
                if (-not $script:RowState.ContainsKey($spec.Id) -and $ce.cachedAt) {
                    $script:RowState[$spec.Id] = @{
                        LastSuccessAt = [datetime]::Parse([string]$ce.cachedAt)
                        LastText      = (Format-RowValueText -Display ([string]$ce.display) -Percent ([double]$ce.percent))
                        NextRetry     = $null
                    }
                }
            } catch { }
        }
        if ($script:Ui.Tip) {
            $initTip = (T 'tip.loading' @($spec.Name))
            foreach ($c in $rowControls) {
                try { $script:Ui.Tip.SetToolTip($c, $initTip) } catch { }
            }
        }
        $index++
    }

    if ($script:DemoMode) {
        foreach ($rowState in $script:Ui.Rows) {
            if (-not $rowState.Trend) { continue }
            $spec = @($Specs | Where-Object { $_.Id -eq $rowState.Id })[0]
            if (-not $spec -or -not $spec.TrendPct) { continue }
            $values = @($spec.TrendPct)
            $today = (Get-Date).Date
            $series = @()
            for ($i = 0; $i -lt $values.Count; $i++) {
                $series += @{ Day = $today.AddDays(-($values.Count - 1 - $i)); Pct = $values[$i] }
            }
            Set-RowTrend $rowState $series $values[$values.Count - 1]
        }
    }

    $contentH = Get-WidgetFormHeight -Metrics $m -RowCount $Specs.Count -RowHeights $rowHeights
    $screen = if ($Form.Visible) { [System.Windows.Forms.Screen]::FromPoint($Form.Location) } else { [System.Windows.Forms.Screen]::PrimaryScreen }
    $maxH = [Math]::Max((Scale-Px 220), $screen.WorkingArea.Height - (Scale-Px 24))
    $Form.AutoScroll = ($contentH -gt $maxH)
    $Form.AutoScrollMinSize = New-Object System.Drawing.Size (0, $contentH)
    $h = [Math]::Min($contentH, $maxH)
    $Form.Size = New-Object System.Drawing.Size($m.FormWidth, $h)
    if ($script:Ui.Header) {
        $script:Ui.Header.SetBounds(0, 0, $m.FormWidth, $m.HeaderH)
        if ($script:Ui.HeaderBtns) {
            $bx = $m.FormWidth - (Scale-Px 10)
            for ($bi = $script:Ui.HeaderBtns.Count - 1; $bi -ge 0; $bi--) {
                $b = $script:Ui.HeaderBtns[$bi]
                $bx -= $b.Width + (Scale-Px 2)
                $b.Left = $bx
                $b.Top = [int](($m.HeaderH - $b.Height) / 2)
            }
            if ($script:Ui.HeaderTitle) {
                $script:Ui.HeaderTitle.Width = [Math]::Max((Scale-Px 70), ($bx - (Scale-Px 38)))
            }
        }
    }
    $script:Ui.Stamp.SetBounds($m.MarginX, ($contentH - $m.StampInset), ($m.FormWidth - $m.MarginX * 2), $m.StampH)
    $script:Ui.Sig = (($Specs | ForEach-Object { $_.Id }) -join ',')
    Apply-FormChrome $Form
}

function Set-RowUsage {
    param($Row, [double]$Percent, [string]$Detail, [string]$Display, [Nullable[double]]$BurstRemaining, [Nullable[double]]$WeeklyRemaining, [string]$BurstResetText = '', [string]$WeeklyResetText = '')
    $accent = if ($Row.Accent) { $Row.Accent } else { Get-ProviderAccentColor $Row.Kind }
    $isAmount = ($Row.Kind -in @('deepseek', 'workbuddy'))
    $isDual = ($Row.Kind -in @('codex', 'gemini'))
    $text = Format-RowValueText -Display $Display -Percent $Percent

    if ($isAmount) {
        if ($Row.Pct.Text -ne $text) { $Row.Pct.Text = [string]$text }
        Set-UiColor $Row.Pct 'ForeColor' ((Get-WidgetColor 'Text').ToArgb())
    } elseif ($isDual) {
        $burstVal = if ($null -ne $BurstRemaining) { [double]$BurstRemaining } else { $Percent }
        $burstRisk = 100.0 - $burstVal
        $burstText = Format-PercentText $burstVal
        if ($Row.Pct.Text -ne $burstText) { $Row.Pct.Text = [string]$burstText }
        $burstColor = if ($burstRisk -ge 85) { Get-WidgetColor 'Danger' } elseif ($burstRisk -ge 65) { Get-WidgetColor 'Warning' } else { $accent }
        Set-UiColor $Row.Pct 'ForeColor' ($burstColor.ToArgb())
        Set-CapsuleBarValue -Bar $Row.BarFill -FillPercent $burstVal -RiskPercent $burstRisk -AccentColor $accent

        if ($Row.SecondaryPct -and $null -ne $WeeklyRemaining) {
            $wkVal = [double]$WeeklyRemaining
            $wkRisk = 100.0 - $wkVal
            $wkText = Format-PercentText $wkVal
            if ($Row.SecondaryPct.Text -ne $wkText) { $Row.SecondaryPct.Text = [string]$wkText }
            $wkColor = if ($wkRisk -ge 85) { Get-WidgetColor 'Danger' } elseif ($wkRisk -ge 65) { Get-WidgetColor 'Warning' } else { $accent }
            Set-UiColor $Row.SecondaryPct 'ForeColor' ($wkColor.ToArgb())
            Set-CapsuleBarValue -Bar $Row.SecondaryBarFill -FillPercent $wkVal -RiskPercent $wkRisk -AccentColor $accent
        }
        if ($Row.HeaderReset) {
            $isEn = ($script:Language -eq 'en-US')
            $bTxt = ([string]$BurstResetText).Trim()
            $wTxt = ([string]$WeeklyResetText).Trim()
            $hdrTxt = if ($bTxt -and $wTxt) {
                if ($isEn) { "5h $bTxt · Wk $wTxt" } else { "5h $bTxt · 周 $wTxt" }
            } elseif ($bTxt) {
                if ($isEn) { "5h $bTxt" } else { "5h ${bTxt}重置" }
            } elseif ($wTxt) {
                if ($isEn) { "Wk $wTxt" } else { "周 ${wTxt}重置" }
            } else { '' }
            if ($Row.HeaderReset.Text -ne $hdrTxt) { $Row.HeaderReset.Text = $hdrTxt }
            Set-UiThemeColor $Row.HeaderReset 'ForeColor' 'ResetBadgeText'
        }
        if ($Row.Detail) { $Row.Detail.Text = ''; $Row.Detail.Visible = $false }
    } else {
        $risk = if ($Row.Kind -eq 'gemini') { 100.0 - $Percent } else { $Percent }
        if ($Row.Pct.Text -ne $text) { $Row.Pct.Text = [string]$text }
        $valColor = if ($risk -ge 85) { Get-WidgetColor 'Danger' } elseif ($risk -ge 65) { Get-WidgetColor 'Warning' } else { $accent }
        Set-UiColor $Row.Pct 'ForeColor' ($valColor.ToArgb())
        Set-CapsuleBarValue -Bar $Row.BarFill -FillPercent $Percent -RiskPercent $risk -AccentColor $accent
    }

    if (-not $isDual -and $Row.Detail) {
        $Row.Detail.Visible = $true
        if ($Row.Detail.Text -ne $Detail) { $Row.Detail.Text = [string]$Detail }
        Set-UiThemeColor $Row.Detail 'ForeColor' 'Muted'
    }
    return $text
}

function Set-RowError {
    param($Row, [string]$Message, [switch]$Soft, [switch]$KeepHeaderReset)
    if (-not $KeepHeaderReset -and $Row.HeaderReset) { $Row.HeaderReset.Text = '' }
    $colorKey = if ($Soft) { 'Muted' } else { 'ErrorText' }
    if ($Row.Detail) {
        $Row.Detail.Visible = $true
        $Row.Detail.Text = [string]$Message
        Set-UiThemeColor $Row.Detail 'ForeColor' $colorKey
    } elseif ($Row.Pct) {
        $Row.Pct.Text = [string]$Message
        Set-UiThemeColor $Row.Pct 'ForeColor' $colorKey
    }
}

function Get-RecentRequestLabel {
    param($Row, [object[]]$Events)
    if (-not $Row) { return $null }
    $accountId = $null
    try { if ($Row.Auth -and $Row.Auth.AccountId) { $accountId = [string]$Row.Auth.AccountId } } catch { }
    $event = Get-LatestModelRequest -Path $script:RequestEventsPath -Provider $Row.Kind -AccountId $accountId -Events $Events
    if (-not $event -or -not $event.model) { return $null }
    $when = $null
    try { $when = [datetime]::Parse([string]$event.ts).ToLocalTime().ToString('HH:mm') } catch { }
    $state = if ($event.status -eq 'failed') { T 'row.requestFailed' } elseif ($event.status -eq 'started') { T 'row.requestRunning' } else { T 'row.requestDone' }
    $timeText = if ($when) { ' · ' + $when } else { '' }
    return (T 'row.latestRequest' @([string]$event.model, $state, $timeText))
}

# Row data builders are pure (no UI access) so they can run in the
# background fetch runspace; the UI thread only applies their results.
function Get-GrokRowData {
    param($Auth, [string]$Name, [string]$Id)
    if (-not $Auth) { $Auth = Read-GrokAuthFromFile -Path $script:GrokAuthPath }
    $u = Get-GrokUsageSnapshot -Auth $Auth
    $details = @()
    foreach ($p in @($u.Products)) {
        $details += ('{0} {1:0}%' -f $p.Name, $p.Percent)
    }
    $details += Format-ResetText $u.PeriodEnd
    if ($u.PrepaidCents -gt 0) {
        $details += (T 'row.extra' @($u.PrepaidCents / 100.0))
    }
    $logId = if ($Id) { $Id } else { 'grok' }
    $tipName = if ($Name) { $Name } else { 'Grok' }
    Write-WidgetLog ("usage {0} {1} ok" -f $logId, $u.Percent)
    [pscustomobject]@{
        Percent = $u.Percent
        Detail  = ($details -join ' · ')
        Tip     = (T 'row.grokTip' @($tipName, (Format-PercentText $u.Percent)))
        Reset   = (Format-ResetTime $u.PeriodEnd)
        ResetAt = (ConvertTo-ResetStamp $u.PeriodEnd)
    }
}

function Get-GeminiRowData {
    param($Auth, [string]$Name)
    $u = Get-GeminiUsageSnapshot -Auth $Auth
    $details = @()
    $resetText = if ($u.Reset5h) { Format-ResetText $u.Reset5h } else { Format-ResetText $u.PeriodEnd }
    if ($resetText) { $details += $resetText }
    if ($u.Source -eq 'local-antigravity') { $details += (T 'gemini.localSource') }
    $displayName = if ($Name) { $Name } else { 'Gemini' }
    $burstText = if ($null -ne $u.Remain5h) { Format-PercentText $u.Remain5h } else { Format-PercentText $u.Remaining }
    $r5Exact = Format-ResetTime $u.Reset5h
    $rWkExact = Format-ResetTime $u.ResetWeekly
    $tipLines = @()
    $isEn = ($script:Language -eq 'en-US')
    if ($r5Exact) { $tipLines += $(if ($isEn) { "5h reset: $r5Exact" } else { "5小时重置: $r5Exact" }) }
    if ($rWkExact) { $tipLines += $(if ($isEn) { "Weekly reset: $rWkExact" } else { "周额度重置: $rWkExact" }) }
    $geminiTip = if ($tipLines.Count -gt 0) { $tipLines -join "`n" } else { (T 'row.geminiTip' @((Format-PercentText $u.Remaining))) }
    Write-WidgetLog ("usage gemini {0} remain={1} (5h={2} wk={3}) 5hReset='{4}' wkReset='{5}' ok" -f $displayName, $u.Remaining, $u.Remain5h, $u.RemainWeekly, $r5Exact, $rWkExact)
    [pscustomobject]@{
        Percent         = $u.Remaining
        Display         = $burstText
        BurstRemaining  = $u.Remain5h
        WeeklyRemaining = $u.RemainWeekly
        BurstResetText  = (Format-CompactResetSpan $u.Reset5h)
        WeeklyResetText = (Format-CompactResetSpan $u.ResetWeekly)
        Detail          = ($details -join ' · ')
        Tip             = $geminiTip
        Reset           = (Format-ResetTime $u.PeriodEnd)
        ResetAt         = (ConvertTo-ResetStamp $u.PeriodEnd)
    }
}

function Get-KimiRowData {
    param($Auth, [string]$Name)
    $u = Get-KimiUsageSnapshot -Auth $Auth
    $details = @()
    foreach ($w in @($u.Windows)) {
        if ($w.Label) { $details += ('{0} {1:0}%' -f $w.Label, $w.Percent) }
    }
    $details += Format-ResetText $u.PeriodEnd
    if ($u.ExtraCents -gt 0) {
        $symbol = if ($u.Currency -eq 'CNY') { '¥' } else { '$' }
        $details += (T 'row.monthlyExtra' @($symbol, ($u.ExtraCents / 100.0)))
    }
    Write-WidgetLog ("usage kimi {0} ok" -f $u.Percent)
    [pscustomobject]@{
        Percent = $u.Percent
        Detail  = ($details -join ' · ')
        Tip     = (T 'row.kimiTip' @((Format-PercentText $u.Percent)))
        Reset   = (Format-ResetTime $u.PeriodEnd)
        ResetAt = (ConvertTo-ResetStamp $u.PeriodEnd)
    }
}

function Get-CodexRowData {
    param($Auth, [string]$Name, [string]$Id)
    Write-WidgetLog ("codex fetch start {0}" -f $Id)
    $u = Get-CodexUsageSnapshot -Auth $Auth
    $details = @()
    $burstRemaining = $null
    if ($u.Burst -and $u.Burst.Label) {
        $burstRemaining = 100.0 - $u.Burst.Percent
        $burstLabel = ([string]$u.Burst.Label) -replace '窗$', ''
        $details += (T 'row.remainingWindow' @($burstLabel, (Format-PercentText $burstRemaining)))
    }
    $remaining = Format-PercentText (100.0 - $u.Percent)
    $details += (T 'row.remainingWeek' @($remaining))
    if ($null -ne $u.Credits) { $details += (T 'row.balanceUsd' @($u.Credits)) }
    $burstResetAt = if ($u.Burst -and $u.Burst.ResetAt) { $u.Burst.ResetAt } else { $null }
    $r5Exact = Format-ResetTime $burstResetAt
    $rWkExact = Format-ResetTime $u.PeriodEnd
    $tipLines = @()
    $isEn = ($script:Language -eq 'en-US')
    if ($r5Exact) { $tipLines += $(if ($isEn) { "5h reset: $r5Exact" } else { "5小时重置: $r5Exact" }) }
    if ($rWkExact) { $tipLines += $(if ($isEn) { "Weekly reset: $rWkExact" } else { "周额度重置: $rWkExact" }) }
    $codexTip = if ($tipLines.Count -gt 0) { $tipLines -join "`n" } else { (T 'row.codexTip' @($Name, $remaining)) }
    Write-WidgetLog ("usage {0} {1} 5hReset='{2}' wkReset='{3}' ok" -f $Id, $u.Percent, $r5Exact, $rWkExact)
    [pscustomobject]@{
        Percent         = $u.Percent
        Display         = $(if ($null -ne $burstRemaining) { Format-PercentText $burstRemaining } else { '--' })
        BurstRemaining  = $burstRemaining
        WeeklyRemaining = (100.0 - $u.Percent)
        BurstResetText  = (Format-CompactResetSpan $burstResetAt)
        WeeklyResetText = (Format-CompactResetSpan $u.PeriodEnd)
        Detail          = ($details -join ' · ')
        Tip             = $codexTip
        Reset           = (Format-ResetTime $u.PeriodEnd)
        ResetAt         = (ConvertTo-ResetStamp $u.PeriodEnd)
    }
}

function New-SettingLabel {
    param($Parent, [string]$Text, [int]$X, [int]$Y, $Color)
    if (-not $Color) { $Color = (Get-WidgetColor 'Text') }
    $font = New-Object System.Drawing.Font('Segoe UI', 9)
    $lbl = New-Label $Parent ("lbl-" + [guid]::NewGuid().ToString('N').Substring(0, 8)) $X $Y 10 20 $font $Color 'MiddleLeft'
    $lbl.Text = $Text
    $lbl.AutoSize = $true
    return $lbl
}

function New-SettingCheckBox {
    param($Parent, [string]$Text, [int]$X, [int]$Y, [bool]$Checked)
    $box = New-Object System.Windows.Forms.CheckBox
    $box.Text = $Text
    $box.Location = New-Object System.Drawing.Point $X, $Y
    $box.AutoSize = $true
    $box.Checked = $Checked
    $box.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    Set-UiThemeColor $box 'ForeColor' 'Text'
    $box.Parent = $Parent
    return $box
}

function New-SettingNumber {
    param($Parent, [int]$X, [int]$Y, [int]$W, [double]$Value, [double]$Min, [double]$Max, [double]$Step, [int]$Decimals = 0)
    $num = New-Object System.Windows.Forms.NumericUpDown
    $num.Location = New-Object System.Drawing.Point $X, $Y
    $num.Size = New-Object System.Drawing.Size $W, (Scale-Px 24)
    $num.Minimum = [decimal]$Min
    $num.Maximum = [decimal]$Max
    $num.Increment = [decimal]$Step
    $num.DecimalPlaces = $Decimals
    $num.Value = [decimal]([Math]::Max($Min, [Math]::Min($Max, $Value)))
    $num.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    Set-UiThemeColor $num 'BackColor' 'Field'
    Set-UiThemeColor $num 'ForeColor' 'Text'
    $num.Parent = $Parent
    return $num
}

function New-SettingText {
    param($Parent, [int]$X, [int]$Y, [int]$W, [string]$Value)
    $box = New-Object System.Windows.Forms.TextBox
    $box.Location = New-Object System.Drawing.Point $X, $Y
    $box.Size = New-Object System.Drawing.Size $W, (Scale-Px 24)
    $box.Text = $Value
    $box.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    Set-UiThemeColor $box 'BackColor' 'Field'
    Set-UiThemeColor $box 'ForeColor' 'Text'
    $box.Parent = $Parent
    return $box
}

function New-SettingCombo {
    param($Parent, [int]$X, [int]$Y, [int]$W, [string[]]$Items, [int]$Index)
    $combo = New-Object System.Windows.Forms.ComboBox
    $combo.Location = New-Object System.Drawing.Point $X, $Y
    $combo.Size = New-Object System.Drawing.Size $W, (Scale-Px 24)
    $combo.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$combo.Items.AddRange([object[]]$Items)
    if ($Index -ge 0 -and $Index -lt $Items.Count) { $combo.SelectedIndex = $Index }
    $combo.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    Set-UiThemeColor $combo 'BackColor' 'Field'
    Set-UiThemeColor $combo 'ForeColor' 'Text'
    $combo.Parent = $Parent
    return $combo
}

function New-SettingButton {
    param($Parent, [string]$Text, [int]$X, [int]$Y)
    $button = New-Object System.Windows.Forms.Button
    $button.Text = $Text
    $button.Size = New-Object System.Drawing.Size (Scale-Px 84), (Scale-Px 28)
    $button.Location = New-Object System.Drawing.Point $X, $Y
    $button.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    Set-UiThemeColor $button 'BackColor' 'Button'
    Set-UiThemeColor $button 'ForeColor' 'Text'
    $button.Parent = $Parent
    return $button
}

function New-SettingMultilineText {
    param($Parent, [int]$X, [int]$Y, [int]$W, [int]$H, [string]$Value)
    $box = New-Object System.Windows.Forms.TextBox
    $box.Location = New-Object System.Drawing.Point $X, $Y
    $box.Size = New-Object System.Drawing.Size $W, $H
    $box.Text = $Value
    $box.Multiline = $true
    $box.ScrollBars = [System.Windows.Forms.ScrollBars]::Vertical
    $box.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    Set-UiThemeColor $box 'BackColor' 'Field'
    Set-UiThemeColor $box 'ForeColor' 'Text'
    $box.Parent = $Parent
    return $box
}

# Settings dialog for ai-config.json. Everything is scaled with Scale-Px and
# uses auto-sized labels, so the 150% DPI layout stays readable.
# Saving applies the interval, opacity and row layout immediately; provider
# switches rebuild the rows on the next update.
function Show-WidgetSettings {
    $current = Convert-WidgetConfig $script:Config
    $muted = (Get-WidgetColor 'Muted')
    $textC = (Get-WidgetColor 'Text')
    $cardC = (Get-WidgetColor 'Card')
    $borderC = (Get-WidgetColor 'CardBorder')
    $isDark = ((ConvertTo-WidgetTheme $script:Config.theme) -eq 'dark')
    $languages = @('auto', 'zh-CN', 'en-US')
    $languageIndex = [Math]::Max(0, [Array]::IndexOf($languages, [string]$current.language))

    $dialog = New-Object System.Windows.Forms.Form
    $dialog.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $dialog.Text = (T 'settings.title')
    $dialog.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $dialog.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.ShowInTaskbar = $false
    $dialog.ClientSize = New-Object System.Drawing.Size ((Scale-Px 384), (Scale-Px 380))
    $dialog.Font = New-UiFont 'Microsoft YaHei UI' 9.0
    Set-UiThemeColor $dialog 'BackColor' 'Background'
    Set-UiThemeColor $dialog 'ForeColor' 'Text'
    if ($script:AppIconPath -and (Test-Path -LiteralPath $script:AppIconPath -PathType Leaf)) {
        try { $dialog.Icon = New-Object System.Drawing.Icon $script:AppIconPath } catch { }
    }
    $dialog.Add_Load({
        try { [void][NativeWin]::TryEnableWin11Corners([IntPtr]$this.Handle, (Get-WidgetColorRef 'WindowBorder'), $isDark) } catch { }
    })

    $lblFont = New-UiFont 'Microsoft YaHei UI' 8.75
    $secFont = New-UiFont 'Microsoft YaHei UI' 8.75 ([System.Drawing.FontStyle]::Bold)

    $makeCard = {
        param([int]$Y, [int]$H, [string]$Title)
        $box = New-Object BufferedPanel
        $box.SetBounds((Scale-Px 14), (Scale-Px $Y), (Scale-Px 356), (Scale-Px $H))
        $box.BackColor = Get-WidgetColor 'Background'
        $box.Tag = @{ Radius = (Scale-Px 10); Title = $Title }
        $box.Parent = $dialog
        $box.Add_Paint({
            param($sender, $e)
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $p = New-RoundRectPath 0 0 ($sender.Width - 1) ($sender.Height - 1) ([int]$sender.Tag.Radius)
            $b = New-Object System.Drawing.SolidBrush (Get-WidgetColor 'Card')
            $g.FillPath($b, $p); $b.Dispose()
            $pen = New-Object System.Drawing.Pen (Get-WidgetColor 'CardBorder'), ([float][Math]::Max(1.0, (Get-UiScale) * 0.85))
            $g.DrawPath($pen, $p); $pen.Dispose(); $p.Dispose()
        })
        $tLbl = New-Label $box 'sec' (Scale-Px 12) (Scale-Px 8) (Scale-Px 300) (Scale-Px 20) $secFont $textC 'MiddleLeft'
        $tLbl.UseCompatibleTextRendering = $false
        $tLbl.Text = $Title
        return $box
    }

    $makeChk = {
        param($Parent, [string]$Text, [int]$X, [int]$Y, [bool]$Checked)
        $cb = New-Object System.Windows.Forms.CheckBox
        $cb.Text = $Text
        $cb.Font = $lblFont
        $cb.Location = New-Object System.Drawing.Point (Scale-Px $X), (Scale-Px $Y)
        $cb.Size = New-Object System.Drawing.Size (Scale-Px 104), (Scale-Px 24)
        $cb.Checked = $Checked
        $cb.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $cb.BackColor = $cardC
        $cb.ForeColor = $textC
        $cb.Parent = $Parent
        return $cb
    }

    $makeLbl = {
        param($Parent, [string]$Text, [int]$X, [int]$Y, [int]$W = 86)
        $l = New-Label $Parent ("l" + [guid]::NewGuid().ToString('N').Substring(0,6)) (Scale-Px $X) (Scale-Px $Y) (Scale-Px $W) (Scale-Px 24) $lblFont $muted 'MiddleLeft'
        $l.UseCompatibleTextRendering = $false
        $l.Text = $Text
        return $l
    }

    $makeNum = {
        param($Parent, [int]$X, [int]$Y, [int]$W, $Val, $Min, $Max, $Inc, [int]$Dec = 0)
        $n = New-Object System.Windows.Forms.NumericUpDown
        $n.Font = $lblFont
        $n.Location = New-Object System.Drawing.Point (Scale-Px $X), (Scale-Px $Y)
        $n.Size = New-Object System.Drawing.Size (Scale-Px $W), (Scale-Px 24)
        $n.Minimum = [decimal]$Min; $n.Maximum = [decimal]$Max
        $n.Increment = [decimal]$Inc; $n.DecimalPlaces = $Dec
        $n.Value = [decimal][Math]::Max($Min, [Math]::Min($Max, $Val))
        $n.BackColor = Get-WidgetColor 'Field'
        $n.ForeColor = $textC
        $n.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
        $n.Parent = $Parent
        return $n
    }

    # 分组 1：显示的服务（仅 6 家）
    $cardProv = & $makeCard 14 134 (T 'settings.sectionProviders')
    $chkCodex = & $makeChk $cardProv 'ChatGPT' 14 34 ([bool]$current.providers.codex)
    $chkGemini = & $makeChk $cardProv 'Gemini' 128 34 ([bool]$current.providers.gemini)
    $chkDeepSeek = & $makeChk $cardProv 'DeepSeek' 242 34 ([bool]$current.providers.deepseek)
    $chkWorkBuddy = & $makeChk $cardProv 'WorkBuddy' 14 62 ([bool]$current.providers.workbuddy)
    $chkClaude = & $makeChk $cardProv 'Claude' 128 62 ([bool]$current.providers.claude)
    $chkGrok = & $makeChk $cardProv 'Grok' 242 62 ([bool]$current.providers.grok)

    $btnOpenAccounts = New-Object System.Windows.Forms.Button
    $btnOpenAccounts.Text = (T 'settings.configAccountsBtn')
    $btnOpenAccounts.Font = $lblFont
    $btnOpenAccounts.SetBounds((Scale-Px 14), (Scale-Px 94), (Scale-Px 328), (Scale-Px 28))
    $btnOpenAccounts.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnOpenAccounts.FlatAppearance.BorderColor = $borderC
    $btnOpenAccounts.BackColor = Get-WidgetColor 'Button'
    $btnOpenAccounts.ForeColor = $textC
    $btnOpenAccounts.Parent = $cardProv

    # 分组 2：外观与布局
    $cardLook = & $makeCard 160 142 (T 'settings.sectionAppearance')
    $null = & $makeLbl $cardLook (T 'settings.theme') 14 34 68
    $themes = @('dark', 'light')
    $themeIndex = [Math]::Max(0, [Array]::IndexOf($themes, [string]$current.theme))
    $cmbTheme = New-Object System.Windows.Forms.ComboBox
    $cmbTheme.Font = $lblFont
    $cmbTheme.SetBounds((Scale-Px 84), (Scale-Px 34), (Scale-Px 92), (Scale-Px 24))
    $cmbTheme.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$cmbTheme.Items.AddRange([object[]]@((T 'settings.themeDark'), (T 'settings.themeLight')))
    $cmbTheme.SelectedIndex = $themeIndex
    $cmbTheme.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $cmbTheme.BackColor = Get-WidgetColor 'Field'
    $cmbTheme.ForeColor = $textC
    $cmbTheme.Parent = $cardLook

    $null = & $makeLbl $cardLook (T 'settings.language') 188 34 58
    $cmbLanguage = New-Object System.Windows.Forms.ComboBox
    $cmbLanguage.Font = $lblFont
    $cmbLanguage.SetBounds((Scale-Px 248), (Scale-Px 34), (Scale-Px 94), (Scale-Px 24))
    $cmbLanguage.DropDownStyle = [System.Windows.Forms.ComboBoxStyle]::DropDownList
    [void]$cmbLanguage.Items.AddRange([object[]]@((T 'settings.languageAuto'), (T 'settings.languageZh'), (T 'settings.languageEn')))
    $cmbLanguage.SelectedIndex = $languageIndex
    $cmbLanguage.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $cmbLanguage.BackColor = Get-WidgetColor 'Field'
    $cmbLanguage.ForeColor = $textC
    $cmbLanguage.Parent = $cardLook

    $null = & $makeLbl $cardLook (T 'settings.opacity') 14 70 72
    $numOpacity = & $makeNum $cardLook 84 70 72 $current.opacity 0.5 1.0 0.02 2

    $null = & $makeLbl $cardLook (T 'settings.columns') 188 70 58
    $numColumns = & $makeNum $cardLook 248 70 68 $current.columns 1 3 1 0

    $chkCompact = & $makeChk $cardLook (T 'settings.compact') 14 106 ([string]$current.layout -eq 'compact')
    $chkCompact.Width = Scale-Px 130
    $chkLock = & $makeChk $cardLook (T 'settings.lockPosition') 188 106 ([bool]$current.lockPosition)
    $chkLock.Width = Scale-Px 130

    $lblStatus = New-Label $dialog 'st' (Scale-Px 16) (Scale-Px 322) (Scale-Px 188) (Scale-Px 28) (New-UiFont 'Microsoft YaHei UI' 7.5) $muted 'MiddleLeft'
    $lblStatus.UseCompatibleTextRendering = $false
    $lblStatus.Text = (T 'settings.restartHint')

    $btnSave = New-Object System.Windows.Forms.Button
    $btnSave.Text = (T 'settings.save')
    $btnSave.Font = $lblFont
    $btnSave.SetBounds((Scale-Px 206), (Scale-Px 320), (Scale-Px 80), (Scale-Px 32))
    $btnSave.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnSave.FlatAppearance.BorderColor = Get-WidgetColor 'Accent'
    $btnSave.BackColor = Get-WidgetColor 'Accent'
    $btnSave.ForeColor = [System.Drawing.Color]::White
    $btnSave.Parent = $dialog

    $btnCancel = New-Object System.Windows.Forms.Button
    $btnCancel.Text = (T 'settings.cancel')
    $btnCancel.Font = $lblFont
    $btnCancel.SetBounds((Scale-Px 294), (Scale-Px 320), (Scale-Px 76), (Scale-Px 32))
    $btnCancel.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $btnCancel.FlatAppearance.BorderColor = $borderC
    $btnCancel.BackColor = Get-WidgetColor 'Button'
    $btnCancel.ForeColor = $textC
    $btnCancel.Parent = $dialog

    $btnOpenAccounts.Add_Click({
        $script:Config.providers.codex = [bool]$chkCodex.Checked
        $script:Config.providers.gemini = [bool]$chkGemini.Checked
        $script:Config.providers.deepseek = [bool]$chkDeepSeek.Checked
        $script:Config.providers.workbuddy = [bool]$chkWorkBuddy.Checked
        $script:Config.providers.claude = [bool]$chkClaude.Checked
        $script:Config.providers.grok = [bool]$chkGrok.Checked
        if (-not $script:DemoMode) {
            try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
        }
        Show-AccountManager
        $chkCodex.Checked = [bool]$script:Config.providers.codex
        $chkGemini.Checked = [bool]$script:Config.providers.gemini
        $chkDeepSeek.Checked = [bool]$script:Config.providers.deepseek
        $chkWorkBuddy.Checked = [bool]$script:Config.providers.workbuddy
        $chkClaude.Checked = [bool]$script:Config.providers.claude
        $chkGrok.Checked = [bool]$script:Config.providers.grok
    })

    $dialog.AcceptButton = $btnSave
    $dialog.CancelButton = $btnCancel
    $btnCancel.Add_Click({ $dialog.Close() })
    $btnSave.Add_Click({
        try {
            $picked = @{
                intervalSeconds       = [int]$current.intervalSeconds
                requestTimeoutSeconds = [int]$current.requestTimeoutSeconds
                opacity               = [double]$numOpacity.Value
                showTrend             = $false
                showForecast          = $false
                trendDays             = [int]$current.trendDays
                language              = $languages[$cmbLanguage.SelectedIndex]
                alertThresholds       = @($current.alertThresholds)
                quietHours            = @{ enabled = $false; start = '22:00'; end = '07:00' }
                dailySummary          = @{ enabled = $false; time = '09:00' }
                accountAliases        = $script:Config.accountAliases
                hiddenAccounts        = @($script:Config.hiddenAccounts)
                accountOrder          = @($script:Config.accountOrder)
                providers             = @{
                    codex       = [bool]$chkCodex.Checked
                    gemini      = [bool]$chkGemini.Checked
                    claude      = [bool]$chkClaude.Checked
                    grok        = [bool]$chkGrok.Checked
                    deepseek    = [bool]$chkDeepSeek.Checked
                    workbuddy   = [bool]$chkWorkBuddy.Checked
                    kimi        = $false
                    commandcode = $false
                    openrouter  = $false
                    cline       = $false
                    cursor      = $false
                    glm         = $false
                    copilot     = $false
                }
                theme                 = $themes[$cmbTheme.SelectedIndex]
                layout                = $(if ($chkCompact.Checked) { 'compact' } else { 'full' })
                columns               = [int]$numColumns.Value
                lockPosition          = [bool]$chkLock.Checked
                clickThrough          = [bool]$current.clickThrough
            }
            $script:Config = Convert-WidgetConfig $picked
            $script:State.interval = [int]$script:Config.intervalSeconds
            if (-not $script:DemoMode) {
                [void](Write-WidgetConfig -Config $script:Config)
                Save-State $script:Ui.Form
            }
            Write-WidgetLog ('settings saved: interval={0}s timeout={1}s theme={2} layout={3} lock={4} cols={5}' -f $script:Config.intervalSeconds, $script:Config.requestTimeoutSeconds, $script:Config.theme, $script:Config.layout, $script:Config.lockPosition, $script:Config.columns)
            Apply-WidgetConfig
            $dialog.Close()
        } catch {
            Write-WidgetLog ("settings save failed: $($_.Exception.Message)")
            $lblStatus.ForeColor = (Get-WidgetColor 'ErrorText')
            $lblStatus.Text = (T 'settings.saveFailed' @((Convert-SafeLogText $_.Exception.Message 80)))
        }
    })

    [void]$dialog.ShowDialog($script:Ui.Form)
    $dialog.Dispose()
}

function Get-AccountReadableIdentity {
    param($Row)
    if (-not $Row -or -not $Row.Auth) { return (T 'accounts.unconfigured') }
    $auth = $Row.Auth
    $kind = ([string]$Row.Kind).ToLowerInvariant()
    switch ($kind) {
        'deepseek' {
            if ($auth.PSObject.Properties['MaskedKey'] -and [string]$auth.MaskedKey) { return [string]$auth.MaskedKey }
            if ($auth.PSObject.Properties['AccountId'] -and [string]$auth.AccountId) { return [string]$auth.AccountId }
            return 'DeepSeek Key'
        }
        'workbuddy' {
            if ($auth.PSObject.Properties['Fingerprint'] -and [string]$auth.Fingerprint) { return [string]$auth.Fingerprint }
            if ($auth.PSObject.Properties['AccountId'] -and [string]$auth.AccountId) {
                return (Get-AccountFingerprint -AccountId ([string]$auth.AccountId) -Prefix 'acct')
            }
            return 'WorkBuddy'
        }
        default {
            if ($auth.PSObject.Properties['Email'] -and [string]$auth.Email) { return [string]$auth.Email }
            if ($auth.PSObject.Properties['DisplayName'] -and [string]$auth.DisplayName) { return [string]$auth.DisplayName }
            if ($auth.PSObject.Properties['AccountId'] -and [string]$auth.AccountId) {
                $aid = [string]$auth.AccountId
                if ($aid -match '@') { return $aid }
                return (Get-AccountFingerprint -AccountId $aid -Prefix 'acct')
            }
            return [string]$Row.Id
        }
    }
}

function Get-AccountReadableSource {
    param($Row)
    if (-not $Row -or -not $Row.Auth) { return (T 'accounts.sourceNone') }
    $auth = $Row.Auth
    $path = ''
    try { $path = [string]$auth.Path } catch { }
    $src = ''
    try { $src = [string]$auth.Source } catch { }
    if ($src -eq 'local-antigravity') { return (T 'accounts.sourceLocal') }
    if ($path -like '*.snapshot' -or $src -eq 'snapshot') { return (T 'accounts.sourceSnapshot') }
    return (T 'accounts.sourceExternal')
}

function Show-AccountManager {
    param([string]$InitialKind = '')

    $services = @(
        [pscustomobject]@{ Kind = 'codex';     Label = 'ChatGPT';   AddTextKey = 'accounts.addCodex' }
        [pscustomobject]@{ Kind = 'gemini';    Label = 'Gemini';    AddTextKey = 'accounts.addGemini' }
        [pscustomobject]@{ Kind = 'deepseek';  Label = 'DeepSeek';  AddTextKey = 'accounts.addDeepSeek' }
        [pscustomobject]@{ Kind = 'workbuddy'; Label = 'WorkBuddy'; AddTextKey = 'accounts.addWorkBuddy' }
        [pscustomobject]@{ Kind = 'claude';    Label = 'Claude';    AddTextKey = 'accounts.addClaude' }
        [pscustomobject]@{ Kind = 'grok';      Label = 'Grok';      AddTextKey = 'accounts.addGrok' }
    )
    $serviceKinds = @($services | ForEach-Object { $_.Kind })

    $muted = Get-WidgetColor 'Muted'
    $textC = Get-WidgetColor 'Text'
    $cardC = Get-WidgetColor 'Card'
    $borderC = Get-WidgetColor 'CardBorder'
    $accentC = Get-WidgetColor 'Accent'
    $isDark = ((ConvertTo-WidgetTheme $script:Config.theme) -eq 'dark')
    $uiFont = New-UiFont 'Microsoft YaHei UI' 8.75
    $boldFont = New-UiFont 'Microsoft YaHei UI' 9.5 ([System.Drawing.FontStyle]::Bold)
    $smallFont = New-UiFont 'Microsoft YaHei UI' 7.75

    # In-memory working state so switching services never loses edits.
    $workProviders = @{}
    foreach ($svc in $services) {
        $workProviders[$svc.Kind] = [bool](Test-ProviderEnabled $script:Config $svc.Kind)
    }
    $workHidden = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($h in @($script:Config.hiddenAccounts)) {
        if ($h) { [void]$workHidden.Add([string]$h) }
    }
    $workAliases = @{}
    if ($script:Config.accountAliases) {
        foreach ($k in @($script:Config.accountAliases.Keys)) {
            $workAliases[[string]$k] = [string]$script:Config.accountAliases[$k]
        }
    }
    $workOrderByKind = @{}
    $savedOrder = @($script:Config.accountOrder)
    $rowsByKind = @{}

    $reloadRows = {
        $all = @()
        try { $all = @(Get-ProviderRows | Where-Object { $serviceKinds -contains ([string]$_.Kind).ToLowerInvariant() }) } catch { $all = @() }
        foreach ($svc in $services) {
            $k = $svc.Kind
            $svcRows = @($all | Where-Object { ([string]$_.Kind).ToLowerInvariant() -eq $k })
            if ($workOrderByKind.ContainsKey($k) -and @($workOrderByKind[$k]).Count -gt 0) {
                $ord = @($workOrderByKind[$k])
                $svcRows = @($svcRows | Sort-Object {
                    $idx = [array]::IndexOf($ord, [string]$_.Id)
                    if ($idx -lt 0) { 1000000 } else { $idx }
                })
            } elseif ($savedOrder.Count -gt 0) {
                $svcRows = @($svcRows | Sort-Object {
                    $idx = [array]::IndexOf($savedOrder, [string]$_.Id)
                    if ($idx -lt 0) { 1000000 } else { $idx }
                })
            }
            $rowsByKind[$k] = @($svcRows)
            $workOrderByKind[$k] = @($svcRows | ForEach-Object { [string]$_.Id })
        }
    }
    & $reloadRows

    $form = New-Object System.Windows.Forms.Form
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $form.Text = (T 'accounts.title')
    $form.ClientSize = New-Object System.Drawing.Size (Scale-Px 676), (Scale-Px 448)
    $form.StartPosition = 'CenterParent'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.Font = $uiFont
    Set-UiThemeColor $form 'BackColor' 'Background'
    Set-UiThemeColor $form 'ForeColor' 'Text'
    if ($script:AppIconPath -and (Test-Path -LiteralPath $script:AppIconPath -PathType Leaf)) {
        try { $form.Icon = New-Object System.Drawing.Icon $script:AppIconPath } catch { }
    }
    $form.Add_Load({
        try { [void][NativeWin]::TryEnableWin11Corners([IntPtr]$this.Handle, (Get-WidgetColorRef 'WindowBorder'), $isDark) } catch { }
    })

    # Left service navigation list
    $navList = New-Object System.Windows.Forms.ListBox
    $navList.Font = $uiFont
    $navList.SetBounds((Scale-Px 14), (Scale-Px 14), (Scale-Px 146), (Scale-Px 376))
    $navList.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $navList.BackColor = $cardC
    $navList.ForeColor = $textC
    $navList.IntegralHeight = $false
    $navList.ItemHeight = Scale-Px 34
    $navList.DrawMode = [System.Windows.Forms.DrawMode]::OwnerDrawFixed
    $navList.Parent = $form

    $navList.Add_DrawItem({
        param($sender, $e)
        if ($e.Index -lt 0 -or $e.Index -ge $services.Count) { return }
        $g = $e.Graphics
        $isSel = ($e.State -band [System.Windows.Forms.DrawItemState]::Selected) -ne 0
        $bg = if ($isSel) { Get-WidgetColor 'CardHover' } else { $cardC }
        $br = New-Object System.Drawing.SolidBrush $bg
        $g.FillRectangle($br, $e.Bounds)
        $br.Dispose()
        if ($isSel) {
            $ab = New-Object System.Drawing.SolidBrush $accentC
            $g.FillRectangle($ab, $e.Bounds.X, $e.Bounds.Y + 4, (Scale-Px 3), $e.Bounds.Height - 8)
            $ab.Dispose()
        }
        $txt = [string]$sender.Items[$e.Index]
        $kind = $services[$e.Index].Kind
        $fgC = if ($workProviders[$kind]) { $textC } else { $muted }
        [System.Windows.Forms.TextRenderer]::DrawText($g, $txt, $uiFont,
            (New-Object System.Drawing.Rectangle ($e.Bounds.X + (Scale-Px 10)), $e.Bounds.Y, ($e.Bounds.Width - (Scale-Px 14)), $e.Bounds.Height),
            $fgC, [System.Windows.Forms.TextFormatFlags]::VerticalCenter -bor [System.Windows.Forms.TextFormatFlags]::Left)
    })

    # Right service panel
    $lblService = New-Label $form 'svc' (Scale-Px 176) (Scale-Px 14) (Scale-Px 220) (Scale-Px 28) $boldFont $textC 'MiddleLeft'
    $lblService.UseCompatibleTextRendering = $false

    $chkShowService = New-Object System.Windows.Forms.CheckBox
    $chkShowService.Font = $uiFont
    $chkShowService.SetBounds((Scale-Px 410), (Scale-Px 15), (Scale-Px 250), (Scale-Px 26))
    $chkShowService.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $chkShowService.BackColor = Get-WidgetColor 'Background'
    $chkShowService.ForeColor = $textC
    $chkShowService.TextAlign = 'MiddleRight'
    $chkShowService.CheckAlign = 'MiddleRight'
    $chkShowService.Parent = $form

    $lblGuide = New-Label $form 'guide' (Scale-Px 176) (Scale-Px 44) (Scale-Px 486) (Scale-Px 20) $smallFont $muted 'MiddleLeft'
    $lblGuide.UseCompatibleTextRendering = $false
    $lblGuide.Text = (T 'accounts.guide')

    $list = New-Object System.Windows.Forms.ListView
    $list.Font = $uiFont
    $list.SetBounds((Scale-Px 176), (Scale-Px 70), (Scale-Px 486), (Scale-Px 212))
    $list.View = 'Details'
    $list.FullRowSelect = $true
    $list.CheckBoxes = $true
    $list.HideSelection = $false
    $list.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $list.BackColor = $cardC
    $list.ForeColor = $textC
    [void]$list.Columns.Add((T 'accounts.colShow'), (Scale-Px 160))
    [void]$list.Columns.Add((T 'accounts.colAccount'), (Scale-Px 222))
    [void]$list.Columns.Add((T 'accounts.colSource'), (Scale-Px 96))
    $list.Parent = $form

    $mkBtn = {
        param([string]$Txt, [int]$X, [int]$Y, [int]$W, [bool]$Primary = $false)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Txt
        $b.Font = $uiFont
        $b.SetBounds((Scale-Px $X), (Scale-Px $Y), (Scale-Px $W), (Scale-Px 30))
        $b.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $b.FlatAppearance.BorderColor = $(if ($Primary) { $accentC } else { $borderC })
        $b.BackColor = $(if ($Primary) { $accentC } else { Get-WidgetColor 'Button' })
        $b.ForeColor = $(if ($Primary) { [System.Drawing.Color]::White } else { $textC })
        $b.Parent = $form
        return $b
    }

    $btnAdd = & $mkBtn '' 176 292 190 $true
    $btnDelete = & $mkBtn (T 'accounts.deleteBtn') 374 292 104 $false
    $btnUp = & $mkBtn (T 'accounts.moveUp') 488 292 84 $false
    $btnDown = & $mkBtn (T 'accounts.moveDown') 578 292 84 $false

    $aliasLabel = New-Label $form 'al' (Scale-Px 176) (Scale-Px 336) (Scale-Px 44) (Scale-Px 26) $uiFont $muted 'MiddleLeft'
    $aliasLabel.UseCompatibleTextRendering = $false
    $aliasLabel.Text = (T 'accounts.alias')

    $aliasText = New-Object System.Windows.Forms.TextBox
    $aliasText.Font = $uiFont
    $aliasText.SetBounds((Scale-Px 220), (Scale-Px 336), (Scale-Px 344), (Scale-Px 26))
    $aliasText.BackColor = Get-WidgetColor 'Field'
    $aliasText.ForeColor = $textC
    $aliasText.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $aliasText.Parent = $form

    $btnApply = & $mkBtn (T 'accounts.applyAlias') 572 334 90 $false

    $hint = New-Label $form 'hint' (Scale-Px 176) (Scale-Px 368) (Scale-Px 486) (Scale-Px 18) $smallFont (Get-WidgetColor 'Dim') 'MiddleLeft'
    $hint.UseCompatibleTextRendering = $false
    $hint.Text = (T 'accounts.aliasHint')

    $status = New-Label $form 'st' (Scale-Px 14) (Scale-Px 404) (Scale-Px 530) (Scale-Px 28) $smallFont $muted 'MiddleLeft'
    $status.UseCompatibleTextRendering = $false
    $status.Text = ''

    $btnClose = & $mkBtn (T 'accounts.close') 556 402 106 $true

    $script:MgrCurrentKind = ''
    $script:MgrSuppressEvents = $false

    $updateNavText = {
        $prevIdx = $navList.SelectedIndex
        $script:MgrSuppressEvents = $true
        $navList.BeginUpdate()
        try {
            $navList.Items.Clear()
            foreach ($svc in $services) {
                $k = $svc.Kind
                if (-not $workProviders[$k]) {
                    [void]$navList.Items.Add((T 'accounts.disabledTag' @($svc.Label)))
                } else {
                    $visibleCount = @($rowsByKind[$k] | Where-Object { $_.Auth -and -not $workHidden.Contains([string]$_.Id) }).Count
                    [void]$navList.Items.Add((T 'accounts.enabledCount' @($svc.Label, $visibleCount)))
                }
            }
            if ($prevIdx -ge 0 -and $prevIdx -lt $navList.Items.Count) {
                $navList.SelectedIndex = $prevIdx
            }
        } finally {
            $navList.EndUpdate()
            $script:MgrSuppressEvents = $false
        }
        $navList.Invalidate()
    }

    $syncAlias = {
        $item = if ($list.SelectedItems.Count -gt 0) { $list.SelectedItems[0] } else { $null }
        if (-not $item) { $aliasText.Text = ''; return }
        $aliasText.Text = [string]$item.Tag.Alias
    }

    $commitAlias = {
        if ($list.SelectedItems.Count -eq 0) { return }
        $item = $list.SelectedItems[0]
        $row = $item.Tag.Row
        $val = $aliasText.Text.Trim()
        $item.Tag.Alias = $val
        $id = [string]$row.Id
        if ($val) {
            $workAliases[$id] = $val
            $item.Text = $val
        } else {
            if ($workAliases.ContainsKey($id)) { $workAliases.Remove($id) }
            $item.Text = (Get-WidgetCleanBrandName -Kind ([string]$row.Kind) -Fallback ([string]$row.Name))
        }
    }

    $flushCurrentListState = {
        if (-not $script:MgrCurrentKind) { return }
        $newOrder = @()
        foreach ($item in $list.Items) {
            $id = [string]$item.Tag.Row.Id
            $newOrder += $id
            if ($item.Checked) {
                [void]$workHidden.Remove($id)
            } else {
                [void]$workHidden.Add($id)
            }
        }
        $workOrderByKind[$script:MgrCurrentKind] = @($newOrder)
    }

    $renderService = {
        param([string]$Kind)
        $svc = @($services | Where-Object { $_.Kind -eq $Kind })[0]
        if (-not $svc) { return }
        $script:MgrSuppressEvents = $true
        try {
            $script:MgrCurrentKind = $Kind
            $lblService.Text = $svc.Label
            $chkShowService.Text = (T 'accounts.showService' @($svc.Label))
            $chkShowService.Checked = [bool]$workProviders[$Kind]
            $btnAdd.Text = (T $svc.AddTextKey)

            $list.BeginUpdate()
            try {
                $list.Items.Clear()
                foreach ($row in @($rowsByKind[$Kind])) {
                    $id = [string]$row.Id
                    $alias = if ($workAliases.ContainsKey($id)) { [string]$workAliases[$id] } else { '' }
                    $displayName = if ($alias) { $alias } else { (Get-WidgetCleanBrandName -Kind $Kind -Fallback ([string]$row.Name)) }
                    $item = New-Object System.Windows.Forms.ListViewItem $displayName
                    [void]$item.SubItems.Add((Get-AccountReadableIdentity $row))
                    [void]$item.SubItems.Add((Get-AccountReadableSource $row))
                    $item.Checked = (-not $workHidden.Contains($id))
                    $item.Tag = @{ Row = $row; Alias = $alias }
                    [void]$list.Items.Add($item)
                }
            } finally {
                $list.EndUpdate()
            }
            if ($list.Items.Count -gt 0) {
                $list.Items[0].Selected = $true
                & $syncAlias
            } else {
                $aliasText.Text = ''
            }
        } finally {
            $script:MgrSuppressEvents = $false
        }
    }

    $list.Add_SelectedIndexChanged($syncAlias)
    $list.Add_ItemChecked({
        if ($script:MgrSuppressEvents) { return }
        & $flushCurrentListState
        & $updateNavText
    })
    $btnApply.Add_Click($commitAlias)
    $aliasText.Add_Leave($commitAlias)

    $chkShowService.Add_CheckedChanged({
        if ($script:MgrSuppressEvents -or -not $script:MgrCurrentKind) { return }
        $workProviders[$script:MgrCurrentKind] = [bool]$chkShowService.Checked
        & $updateNavText
    })

    $navList.Add_SelectedIndexChanged({
        if ($script:MgrSuppressEvents) { return }
        $idx = $navList.SelectedIndex
        if ($idx -lt 0 -or $idx -ge $services.Count) { return }
        & $commitAlias
        & $flushCurrentListState
        & $renderService $services[$idx].Kind
    })

    $move = {
        param([int]$Delta)
        if ($list.SelectedItems.Count -eq 0) { return }
        $item = $list.SelectedItems[0]
        $index = $item.Index
        $target = $index + $Delta
        if ($target -lt 0 -or $target -ge $list.Items.Count) { return }
        $script:MgrSuppressEvents = $true
        try {
            $list.Items.RemoveAt($index)
            $list.Items.Insert($target, $item)
            $item.Selected = $true
            $item.EnsureVisible()
        } finally {
            $script:MgrSuppressEvents = $false
        }
        & $flushCurrentListState
    }
    $btnUp.Add_Click({ & $move -1 })
    $btnDown.Add_Click({ & $move 1 })

    $btnAdd.Add_Click({
        $kind = $script:MgrCurrentKind
        if (-not $kind) { return }
        & $commitAlias
        & $flushCurrentListState
        try {
            switch ($kind) {
                'codex' {
                    if (Show-CodexLoginDialog -Owner $form) {
                        $workProviders['codex'] = $true
                        & $reloadRows
                        foreach ($r in @($rowsByKind['codex'])) {
                            if ($r.Auth -and $script:Config.hiddenAccounts -notcontains [string]$r.Id) {
                                [void]$workHidden.Remove([string]$r.Id)
                            }
                        }
                        & $renderService 'codex'
                        & $updateNavText
                        $status.ForeColor = Get-WidgetColor 'Success'
                        $status.Text = (T 'accounts.importOk' @('ChatGPT'))
                    }
                }
                'deepseek' {
                    if (Show-DeepSeekKeyDialog -Owner $form) {
                        $workProviders['deepseek'] = $true
                        if ($script:Config.accountAliases) {
                            foreach ($k in @($script:Config.accountAliases.Keys)) {
                                if (-not $workAliases.ContainsKey([string]$k)) {
                                    $workAliases[[string]$k] = [string]$script:Config.accountAliases[$k]
                                }
                            }
                        }
                        & $reloadRows
                        foreach ($r in @($rowsByKind['deepseek'])) {
                            if ($r.Auth -and $script:Config.hiddenAccounts -notcontains [string]$r.Id) {
                                [void]$workHidden.Remove([string]$r.Id)
                            }
                        }
                        & $renderService 'deepseek'
                        & $updateNavText
                        $status.ForeColor = Get-WidgetColor 'Success'
                        $status.Text = (T 'accounts.importOk' @('DeepSeek'))
                    }
                }
                'workbuddy' {
                    if (Show-WorkBuddyLoginDialog -Owner $form) {
                        $workProviders['workbuddy'] = $true
                        & $reloadRows
                        foreach ($r in @($rowsByKind['workbuddy'])) {
                            if ($r.Auth) { [void]$workHidden.Remove([string]$r.Id) }
                        }
                        & $renderService 'workbuddy'
                        & $updateNavText
                        $status.ForeColor = Get-WidgetColor 'Success'
                        $status.Text = (T 'accounts.importOk' @('WorkBuddy'))
                    }
                }
                'gemini' {
                    & $reloadRows
                    & $renderService 'gemini'
                    & $updateNavText
                    $hasGem = @($rowsByKind['gemini'] | Where-Object { $_.Auth }).Count -gt 0
                    $status.ForeColor = if ($hasGem) { Get-WidgetColor 'Success' } else { Get-WidgetColor 'ErrorText' }
                    $status.Text = $(if ($hasGem) { T 'accounts.geminiRefreshed' } else { T 'accounts.geminiEmpty' })
                }
                'claude' {
                    $res = Add-CurrentClaudeAccount
                    if ($res.Status -eq 'registered') {
                        $workProviders['claude'] = $true
                        & $reloadRows
                        & $renderService 'claude'
                        & $updateNavText
                        $status.ForeColor = Get-WidgetColor 'Success'
                        $status.Text = (T 'accounts.importOk' @([string]$res.Name))
                    } elseif ($res.Status -eq 'same-account') {
                        $status.ForeColor = $muted
                        $status.Text = (T 'accounts.importSame' @([string]$res.Name))
                    } else {
                        $status.ForeColor = Get-WidgetColor 'ErrorText'
                        $status.Text = (T 'accounts.importMissing')
                    }
                }
                'grok' {
                    Add-CurrentGrokAccount
                    & $reloadRows
                    $hasGrok = @($rowsByKind['grok'] | Where-Object { $_.Auth }).Count -gt 0
                    if ($hasGrok) {
                        $workProviders['grok'] = $true
                        & $renderService 'grok'
                        & $updateNavText
                        $status.ForeColor = Get-WidgetColor 'Success'
                        $status.Text = (T 'accounts.importOk' @('Grok'))
                    } else {
                        $status.ForeColor = Get-WidgetColor 'ErrorText'
                        $status.Text = (T 'accounts.importMissing')
                    }
                }
            }
        } catch {
            $status.ForeColor = Get-WidgetColor 'ErrorText'
            $status.Text = $_.Exception.Message
        }
    })

    $btnDelete.Add_Click({
        if ($list.SelectedItems.Count -eq 0) {
            $status.ForeColor = $muted
            $status.Text = (T 'accounts.deleteNone')
            return
        }
        $item = $list.SelectedItems[0]
        $row = $item.Tag.Row
        if (-not $row -or -not $row.Auth) {
            $status.ForeColor = $muted
            $status.Text = (T 'accounts.deleteNone')
            return
        }
        $kind = ([string]$row.Kind).ToLowerInvariant()
        $id = [string]$row.Id
        $ident = Get-AccountReadableIdentity $row
        $confirm = [System.Windows.Forms.MessageBox]::Show(
            $form,
            (T 'accounts.deleteConfirmBody' @($item.Text, $ident)),
            (T 'accounts.deleteConfirmTitle'),
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Question
        )
        if ($confirm -ne [System.Windows.Forms.DialogResult]::Yes) { return }

        $path = ''
        try { $path = [string]$row.Auth.Path } catch { }
        $accountId = ''
        try { $accountId = [string]$row.Auth.AccountId } catch { }
        $isExternal = ($path -and $path -notlike '*.snapshot')

        try {
            if ($path -like '*.snapshot' -and (Test-Path -LiteralPath $path)) {
                Remove-SecureSnapshot -Path $path
            } elseif ($accountId -and $kind -in @('codex', 'gemini', 'claude', 'grok')) {
                $snapPath = Get-SecureSnapshotPath -Provider $kind -AccountId $accountId
                if ($snapPath -and (Test-Path -LiteralPath $snapPath)) {
                    Remove-SecureSnapshot -Path $snapPath
                }
            }
        } catch {
            $status.ForeColor = Get-WidgetColor 'ErrorText'
            $status.Text = $_.Exception.Message
            return
        }

        if ($workAliases.ContainsKey($id)) { $workAliases.Remove($id) }
        if ($script:LastRowCache -and $script:LastRowCache.ContainsKey($id)) {
            $script:LastRowCache.Remove($id)
            if (-not $script:DemoMode) { try { Save-LastRowCache } catch { } }
        }

        if ($isExternal) {
            [void]$workHidden.Add($id)
            $script:MgrSuppressEvents = $true
            $item.Checked = $false
            $script:MgrSuppressEvents = $false
            & $flushCurrentListState
            & $updateNavText
            $status.ForeColor = $muted
            $status.Text = (T 'accounts.deleteExternalHidden')
        } else {
            & $reloadRows
            & $renderService $kind
            & $updateNavText
            $status.ForeColor = Get-WidgetColor 'Success'
            $status.Text = (T 'accounts.deleteDone' @($ident))
        }
    })

    $btnClose.Add_Click({
        & $commitAlias
        & $flushCurrentListState
        foreach ($svc in $services) {
            $script:Config.providers[$svc.Kind] = [bool]$workProviders[$svc.Kind]
        }
        $mergedOrder = @()
        foreach ($svc in $services) {
            if ($workOrderByKind.ContainsKey($svc.Kind)) {
                foreach ($oid in @($workOrderByKind[$svc.Kind])) {
                    if ($oid -and ($mergedOrder -notcontains $oid)) { $mergedOrder += [string]$oid }
                }
            }
        }
        $script:Config.accountAliases = $workAliases
        $script:Config.hiddenAccounts = @($workHidden)
        $script:Config.accountOrder = @($mergedOrder)
        if (-not $script:DemoMode) {
            try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
        }
        Clear-FetchJobs
        $script:Ui.Sig = $null
        Update-Widget -Force
        $form.Close()
    })

    # Choose initial selected service
    $startIdx = 0
    if ($InitialKind) {
        $matchIdx = [array]::IndexOf($serviceKinds, $InitialKind.ToLowerInvariant())
        if ($matchIdx -ge 0) { $startIdx = $matchIdx }
    } else {
        for ($i = 0; $i -lt $services.Count; $i++) {
            if ($workProviders[$services[$i].Kind]) { $startIdx = $i; break }
        }
    }
    & $updateNavText
    $script:MgrSuppressEvents = $true
    $navList.SelectedIndex = $startIdx
    $script:MgrSuppressEvents = $false
    & $renderService $services[$startIdx].Kind

    [void]$form.ShowDialog($script:Ui.Form)
    $form.Dispose()
}

function Show-WidgetAbout {
    $muted = (Get-WidgetColor 'Muted')
    $linkColor = (Get-WidgetColor 'Link')

    $dialog = New-Object System.Windows.Forms.Form
    $dialog.Text = (T 'about.title')
    $dialog.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
    $dialog.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $dialog.MaximizeBox = $false
    $dialog.MinimizeBox = $false
    $dialog.ShowInTaskbar = $false
    $dialog.ClientSize = New-Object System.Drawing.Size ((Scale-Px 420), (Scale-Px 268))
    $dialog.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    Set-UiThemeColor $dialog 'BackColor' 'Background'
    Set-UiThemeColor $dialog 'ForeColor' 'Text'

    $lblApp = New-SettingLabel $dialog (T 'app.title') (Scale-Px 18) (Scale-Px 16) $null
    $lblApp.Font = New-Object System.Drawing.Font('Segoe UI', 12, [System.Drawing.FontStyle]::Bold)
    [void](New-SettingLabel $dialog (T 'about.version' @($script:AppVersion)) (Scale-Px 18) (Scale-Px 48) $muted)
    [void](New-SettingLabel $dialog (T 'about.license') (Scale-Px 18) (Scale-Px 70) $muted)

    $link = New-Object System.Windows.Forms.LinkLabel
    $link.Text = $script:UpdatePageUrl
    $link.AutoSize = $true
    $link.Location = New-Object System.Drawing.Point ((Scale-Px 18), (Scale-Px 94))
    $link.LinkColor = $linkColor
    $link.ActiveLinkColor = $linkColor
    $link.VisitedLinkColor = $linkColor
    $link.LinkBehavior = [System.Windows.Forms.LinkBehavior]::HoverUnderline
    $link.Add_LinkClicked({ Start-Process $script:UpdatePageUrl })
    $link.Parent = $dialog

    $lblStatus = New-SettingLabel $dialog '' (Scale-Px 18) (Scale-Px 126) $null
    $lblStatus.MaximumSize = New-Object System.Drawing.Size ((Scale-Px 384), 0)

    $lblNotes = New-SettingLabel $dialog '' (Scale-Px 18) (Scale-Px 152) $muted
    $lblNotes.MaximumSize = New-Object System.Drawing.Size ((Scale-Px 384), 0)

    # 按钮宽度跟着文案走：英文按钮比中文长，固定宽度会把 Open download page 裁掉。
    $btnCheck = New-SettingButton $dialog (T 'about.checkUpdate') 0 (Scale-Px 222)
    $btnOpen = New-SettingButton $dialog (T 'about.openReleases') 0 (Scale-Px 222)
    $btnOpen.Visible = $false
    $btnClose = New-SettingButton $dialog (T 'about.close') 0 (Scale-Px 222)
    foreach ($button in @($btnClose, $btnOpen, $btnCheck)) {
        $button.AutoSize = $true
        $button.AutoSizeMode = [System.Windows.Forms.AutoSizeMode]::GrowAndShrink
        $button.Padding = New-Object System.Windows.Forms.Padding ((Scale-Px 10), (Scale-Px 3), (Scale-Px 10), (Scale-Px 3))
    }
    # 隐藏的按钮不占位：先排「检查更新 + 关闭」，出现新版本后再把「打开下载页」排进去。
    $layoutButtons = {
        $order = @($btnCheck)
        if ($btnOpen.Visible) { $order += $btnOpen }
        $order += $btnClose
        $gap = Scale-Px 10
        $right = (Scale-Px 420) - (Scale-Px 18)
        $total = 0
        foreach ($button in $order) { $total += $button.Width }
        if (($total + $gap * ($order.Count - 1)) -gt ($right - (Scale-Px 18))) { $gap = Scale-Px 6 }
        $x = $right - $total - ($gap * ($order.Count - 1))
        foreach ($button in $order) {
            $button.Location = New-Object System.Drawing.Point $x, (Scale-Px 222)
            $x += $button.Width + $gap
        }
    }
    & $layoutButtons

    $btnClose.Add_Click({ $dialog.Close() })
    $dialog.CancelButton = $btnClose
    $btnOpen.Add_Click({ Start-Process $script:UpdateReleasesUrl })
    $btnCheck.Add_Click({
        $btnCheck.Enabled = $false
        $btnOpen.Visible = $false
        & $layoutButtons
        $lblNotes.Text = ''
        $lblStatus.ForeColor = $muted
        $lblStatus.Text = (T 'about.checking')
        # 同步请求前先把「正在检查…」画出来，否则窗口看起来像卡住了。
        $dialog.Refresh()
        try {
            $headers = @{
                'User-Agent' = $script:UpdateUserAgent
                'Accept'     = 'application/vnd.github+json'
            }
            $release = Invoke-WidgetRest -Uri $script:UpdateApiUrl -Headers $headers -TimeoutSec 15
            $info = Get-WidgetUpdateInfo -Release $release -CurrentVersion $script:AppVersion
            Write-WidgetLog ('update check: reason={0} latest={1}' -f $info.Reason, $info.LatestVersion)
            if (Test-WidgetLocalEdition $script:AppVersion) {
                $lblStatus.ForeColor = (Get-WidgetColor 'Success')
                $lblStatus.Text = (T 'about.localEdition' @($script:AppVersion))
                if ($info.LatestVersion) { $lblNotes.Text = ('Upstream latest: ' + $info.LatestVersion) }
            } elseif ($info.HasUpdate) {
                $lblStatus.ForeColor = (Get-WidgetColor 'Success')
                $lblStatus.Text = (T 'about.updateAvailable' @($info.LatestVersion, $script:AppVersion))
                $lblNotes.Text = $(if ($info.Notes) { $info.Notes } else { $info.Name })
                $btnOpen.Visible = $true
                & $layoutButtons
            } elseif ($info.Reason -eq 'not-newer') {
                $lblStatus.Text = (T 'about.upToDate' @($script:AppVersion))
            } else {
                $lblStatus.Text = (T 'about.noRelease')
            }
        } catch {
            Write-WidgetLog ('update check failed: ' + (Convert-SafeLogText $_.Exception.Message 160))
            $lblStatus.ForeColor = (Get-WidgetColor 'ErrorText')
            $lblStatus.Text = (T 'about.checkFailed' @((Format-FetchError $_.Exception.Message)))
        } finally {
            $btnCheck.Enabled = $true
        }
    })

    [void]$dialog.ShowDialog($script:Ui.Form)
    $dialog.Dispose()
}
function Set-WidgetLockPosition {
    param([bool]$Enable, [switch]$Save)
    if ($script:Config) { $script:Config.lockPosition = $Enable }
    if ($script:Ui -and $script:Ui.LockItem) {
        try { $script:Ui.LockItem.Checked = $Enable } catch { }
    }
    if ($script:Ui -and $script:Ui.LockBtn) {
        try {
            $script:Ui.LockBtn.Tag.Active = $Enable
            $script:Ui.LockBtn.Invalidate()
        } catch { }
    }
    if ($Save -and -not $script:DemoMode -and $script:Config) {
        try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
    }
    Write-WidgetLog ("lock-position={0}" -f $Enable)
}

function Set-WidgetClickThrough {
    param([bool]$Enable, [switch]$Save, [switch]$Notify)
    if ($script:Config) { $script:Config.clickThrough = $Enable }
    if ($script:Ui -and $script:Ui.GhostItem) {
        try { $script:Ui.GhostItem.Checked = $Enable } catch { }
    }
    if ($script:Ui -and $script:Ui.GhostBtn) {
        try {
            $script:Ui.GhostBtn.Tag.Active = $Enable
            $script:Ui.GhostBtn.Invalidate()
        } catch { }
    }
    if ($script:Ui -and $script:Ui.Tip) {
        try { $script:Ui.Tip.Active = -not $Enable } catch { }
    }
    if ($Enable -and $script:Ui) {
        if ($script:Ui.Rows) {
            foreach ($r in $script:Ui.Rows) {
                try {
                    if ($r.Card -and $r.Card.Tag) {
                        $r.Card.Tag.Hovered = $false
                        $r.Card.Invalidate()
                    }
                } catch { }
            }
        }
        if ($script:Ui.HeaderBtns) {
            foreach ($b in $script:Ui.HeaderBtns) {
                try {
                    if ($b -and $b.Tag) {
                        $b.Tag.Hover = $false
                        $b.Invalidate()
                    }
                } catch { }
            }
        }
    }
    if ($script:Ui -and $script:Ui.Form -and -not $script:Ui.Form.IsDisposed -and $script:Ui.Form.IsHandleCreated) {
        $f = $script:Ui.Form
        $alpha = [byte][Math]::Max(20, [Math]::Min(255, [int][Math]::Round([double]$f.Opacity * 255.0)))
        try { [void][NativeWin]::SetClickThrough($f.Handle, $Enable, $alpha) } catch { }
        if (-not $Enable) {
            try { $f.Opacity = [double]$script:Config.opacity } catch { }
        }
    }
    if ($Save -and -not $script:DemoMode -and $script:Config) {
        try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
    }
    if ($Notify -and $script:Ui -and $script:Ui.Tray) {
        try {
            if ($Enable) {
                $script:Ui.Tray.ShowBalloonTip(4000, (T 'app.title'), (T 'ghost.enabledBalloon'), [System.Windows.Forms.ToolTipIcon]::Info)
            } else {
                $script:Ui.Tray.ShowBalloonTip(2500, (T 'app.title'), (T 'ghost.disabledBalloon'), [System.Windows.Forms.ToolTipIcon]::Info)
            }
        } catch { }
    }
    Write-WidgetLog ("click-through={0}" -f $Enable)
}

# Push the saved config into the live window without a restart.
function Apply-WidgetConfig {
    # 主题先换掉调色板，再重画窗口底色；行控件会在下一次 Update-Widget 时按新主题重建。
    try { $script:Palette = Get-WidgetPalette $script:Config.theme } catch { }
    try {
        if ($script:Ui -and $script:Ui.Form) {
            Set-UiThemeColor $script:Ui.Form 'BackColor' 'Background'
            $script:Ui.Form.Opacity = [double]$script:Config.opacity
        }
        if ($script:Ui -and $script:Ui.Stamp) {
            Set-UiThemeColor $script:Ui.Stamp 'ForeColor' 'Dim'
        }
        if ($script:Ui -and $script:Ui.Header) {
            Set-UiThemeColor $script:Ui.Header 'BackColor' 'HeaderBg'
            $script:Ui.Header.Invalidate()
        }
        if ($script:Ui -and $script:Ui.HeaderTitle) {
            Set-UiThemeColor $script:Ui.HeaderTitle 'ForeColor' 'Text'
        }
        if ($script:Ui -and $script:Ui.HeaderBtns) {
            foreach ($b in $script:Ui.HeaderBtns) { $b.Invalidate() }
        }
        if ($script:Ui -and $script:Ui.Form) { Apply-FormChrome $script:Ui.Form }
    } catch { }
    try {
        if ($script:Ui -and $script:Ui.Form -and $script:Ui.Form.Tag) {
            $timer = $script:Ui.Form.Tag
            $timer.Interval = [Math]::Max(15000, [int]$script:Config.intervalSeconds * 1000)
        }
    } catch { }
    foreach ($sec in $script:IntervalItems.Keys) {
        try { $script:IntervalItems[$sec].Checked = ([int]$sec -eq [int]$script:Config.intervalSeconds) } catch { }
    }
    try {
        Set-WidgetLockPosition -Enable ([bool]$script:Config.lockPosition)
        Set-WidgetClickThrough -Enable ([bool]$script:Config.clickThrough)
    } catch { }
    # Trend / layout switches change the bar track width and row height, so the
    # cached metrics, fonts and row signature are cleared to force a rebuild.
    $script:UiMetrics = $null
    $script:Fonts = $null
    if ($script:Ui) { $script:Ui.Sig = $null }
    Update-Widget
}
function New-WidgetForm {
    Read-State
    Read-LastRowCache
    Hide-ConsoleWindow

    $form = New-Object System.Windows.Forms.Form
    $form.Text = (T 'app.title')
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::None
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::Manual
    $m = Get-UiMetrics $form
    $form.Size = New-Object System.Drawing.Size($m.FormWidth, (Get-FormHeight 3))
    Set-UiThemeColor $form 'BackColor' 'Background'
    $form.Opacity = [double]$script:Config.opacity
    $form.TopMost = $false
    $form.ShowInTaskbar = $false
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $form.KeyPreview = $true
    $form.GetType().GetProperty('DoubleBuffered', [Reflection.BindingFlags]'NonPublic,Instance').SetValue($form, $true, $null)

    $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
    if ($null -ne $script:State.x -and $null -ne $script:State.y) {
        $form.Location = Get-ClampedLocation ([int]$script:State.x) ([int]$script:State.y) $form.Width $form.Height
    } else {
        $form.Location = New-Object System.Drawing.Point ($wa.Right - $form.Width - $m.EdgeInset), ($wa.Top + $m.EdgeInset)
    }
    Write-WidgetLog ("form location $($form.Left),$($form.Top)")

    $headerPanel = New-Object BufferedPanel
    $headerPanel.SetBounds(0, 0, $form.Width, $m.HeaderH)
    Set-UiThemeColor $headerPanel 'BackColor' 'HeaderBg'
    $headerPanel.Parent = $form
    $headerPanel.Add_Paint({
        param($sender, $e)
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $divPen = New-Object System.Drawing.Pen (Get-WidgetColor 'Divider'), 1.0
            $g.DrawLine($divPen, 0, ($sender.Height - 1), $sender.Width, ($sender.Height - 1))
            $divPen.Dispose()
            $sc = Get-UiScale
            $cy = $sender.Height / 2.0
            $d1 = [float](10.0 * $sc)
            $d2 = [float](6.0 * $sc)
            $x1 = [float](14.0 * $sc)
            $b1 = New-Object System.Drawing.SolidBrush (Get-WidgetColor 'Accent')
            $b2 = New-Object System.Drawing.SolidBrush (Get-WidgetColor 'AccentAlt')
            $g.FillEllipse($b1, $x1, [float]($cy - $d1 / 2.0), $d1, $d1)
            $g.FillEllipse($b2, [float]($x1 + 6.0 * $sc), [float]($cy - $d2 / 2.0), $d2, $d2)
            $b1.Dispose(); $b2.Dispose()
        } catch { }
    })

    $titleFont = New-UiFont 'Microsoft YaHei UI' 9.5 ([System.Drawing.FontStyle]::Bold)
    $lblHeaderTitle = New-Label $headerPanel 'header-title' (Scale-Px 34) 0 (Scale-Px 134) $m.HeaderH $titleFont (Get-WidgetColor 'Text') 'MiddleLeft'
    $lblHeaderTitle.UseCompatibleTextRendering = $false
    $lblHeaderTitle.AutoEllipsis = $true
    $lblHeaderTitle.Text = (T 'app.title')

    $makeHdrBtn = {
        param([string]$Kind, [string]$TipText, [scriptblock]$OnClick)
        $btn = New-Object BufferedPanel
        $btn.Size = New-Object System.Drawing.Size (Scale-Px 22), (Scale-Px 22)
        $btn.BackColor = [System.Drawing.Color]::Transparent
        $btn.Cursor = [System.Windows.Forms.Cursors]::Hand
        $btn.Tag = @{ Kind = $Kind; Hover = $false; Active = $false }
        $btn.Parent = $headerPanel
        $btn.Add_Paint({
            param($sender, $e)
            try {
                $g = $e.Graphics
                $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
                $d = $sender.Tag
                if ($d.Hover) {
                    $hp = New-RoundRectPath 0 0 ($sender.Width - 1) ($sender.Height - 1) 6
                    $hb = New-Object System.Drawing.SolidBrush (Get-WidgetColor 'ButtonHover')
                    $g.FillPath($hb, $hp)
                    $hb.Dispose(); $hp.Dispose()
                }
                $sc = Get-UiScale
                $c = if ($d.Active) { Get-WidgetColor 'Accent' } elseif ($d.Hover) { Get-WidgetColor 'Text' } else { Get-WidgetColor 'Muted' }
                $p = New-Object System.Drawing.Pen $c, ([float](1.45 * $sc))
                $p.StartCap = [System.Drawing.Drawing2D.LineCap]::Round
                $p.EndCap = [System.Drawing.Drawing2D.LineCap]::Round
                $cx = $sender.Width / 2.0
                $cy = $sender.Height / 2.0
                switch ($d.Kind) {
                    'refresh' {
                        $rr = 5.2 * $sc
                        $g.DrawArc($p, [float]($cx - $rr), [float]($cy - $rr), [float]($rr * 2), [float]($rr * 2), -35, 290)
                        $g.DrawLine($p, [float]($cx + 3.2 * $sc), [float]($cy - 6.0 * $sc), [float]($cx + 4.8 * $sc), [float]($cy - 2.2 * $sc))
                        $g.DrawLine($p, [float]($cx + 4.8 * $sc), [float]($cy - 2.2 * $sc), [float]($cx + 1.0 * $sc), [float]($cy - 2.4 * $sc))
                    }
                    'pin' {
                        $g.DrawLine($p, [float]($cx - 3.5 * $sc), [float]($cy - 4.5 * $sc), [float]($cx + 3.5 * $sc), [float]($cy - 4.5 * $sc))
                        $g.DrawLine($p, [float]($cx - 2.0 * $sc), [float]($cy - 4.5 * $sc), [float]($cx - 3.5 * $sc), [float]($cy + 0.5 * $sc))
                        $g.DrawLine($p, [float]($cx + 2.0 * $sc), [float]($cy - 4.5 * $sc), [float]($cx + 3.5 * $sc), [float]($cy + 0.5 * $sc))
                        $g.DrawLine($p, [float]($cx - 4.5 * $sc), [float]($cy + 0.5 * $sc), [float]($cx + 4.5 * $sc), [float]($cy + 0.5 * $sc))
                        $g.DrawLine($p, [float]$cx, [float]($cy + 0.5 * $sc), [float]$cx, [float]($cy + 5.5 * $sc))
                    }
                    'lock' {
                        $bw = 8.4 * $sc
                        $bh = 6.2 * $sc
                        $bx = $cx - $bw / 2.0
                        $by = $cy - 0.5 * $sc
                        $lp = New-RoundRectPath ([int][Math]::Round($bx)) ([int][Math]::Round($by)) ([int][Math]::Round($bw)) ([int][Math]::Round($bh)) ([Math]::Max(1, [int][Math]::Round(1.6 * $sc)))
                        $g.DrawPath($p, $lp)
                        $lp.Dispose()
                        $sw = 5.0 * $sc
                        $sh = 5.2 * $sc
                        if ($d.Active) {
                            $g.DrawArc($p, [float]($cx - $sw / 2.0), [float]($by - $sh + 1.5 * $sc), [float]$sw, [float]$sh, 180, 180)
                            $g.DrawLine($p, [float]($cx - $sw / 2.0), [float]($by - 1.2 * $sc), [float]($cx - $sw / 2.0), [float]$by)
                            $g.DrawLine($p, [float]($cx + $sw / 2.0), [float]($by - 1.2 * $sc), [float]($cx + $sw / 2.0), [float]$by)
                        } else {
                            $g.DrawArc($p, [float]($cx - $sw / 2.0), [float]($by - $sh + 0.2 * $sc), [float]$sw, [float]$sh, 180, 145)
                            $g.DrawLine($p, [float]($cx - $sw / 2.0), [float]($by - 2.3 * $sc), [float]($cx - $sw / 2.0), [float]$by)
                        }
                        $g.FillEllipse((New-Object System.Drawing.SolidBrush $c), [float]($cx - 1.0 * $sc), [float]($by + 2.0 * $sc), [float](2.0 * $sc), [float](2.0 * $sc))
                    }
                    'ghost' {
                        $pts = [System.Drawing.PointF[]]@(
                            [System.Drawing.PointF]::new([float]($cx - 3.6 * $sc), [float]($cy - 5.2 * $sc)),
                            [System.Drawing.PointF]::new([float]($cx - 3.6 * $sc), [float]($cy + 4.0 * $sc)),
                            [System.Drawing.PointF]::new([float]($cx - 1.2 * $sc), [float]($cy + 1.8 * $sc)),
                            [System.Drawing.PointF]::new([float]($cx + 0.8 * $sc), [float]($cy + 5.2 * $sc)),
                            [System.Drawing.PointF]::new([float]($cx + 2.3 * $sc), [float]($cy + 4.3 * $sc)),
                            [System.Drawing.PointF]::new([float]($cx + 0.3 * $sc), [float]($cy + 1.0 * $sc)),
                            [System.Drawing.PointF]::new([float]($cx + 3.6 * $sc), [float]($cy + 0.8 * $sc))
                        )
                        $g.DrawPolygon($p, $pts)
                        $g.DrawLine($p, [float]($cx - 5.4 * $sc), [float]($cy - 5.0 * $sc), [float]($cx + 5.4 * $sc), [float]($cy + 5.0 * $sc))
                    }
                    'settings' {
                        $rr = 3.0 * $sc
                        $g.DrawEllipse($p, [float]($cx - $rr), [float]($cy - $rr), [float]($rr * 2), [float]($rr * 2))
                        for ($a = 0; $a -lt 360; $a += 45) {
                            $rad = $a * [Math]::PI / 180.0
                            $g.DrawLine($p,
                                [float]($cx + [Math]::Cos($rad) * 4.4 * $sc), [float]($cy + [Math]::Sin($rad) * 4.4 * $sc),
                                [float]($cx + [Math]::Cos($rad) * 6.0 * $sc), [float]($cy + [Math]::Sin($rad) * 6.0 * $sc))
                        }
                    }
                    'hide' {
                        $g.DrawLine($p, [float]($cx - 4.8 * $sc), [float]$cy, [float]($cx + 4.8 * $sc), [float]$cy)
                    }
                }
                $p.Dispose()
            } catch { }
        })
        $btn.Add_MouseEnter({ $this.Tag.Hover = $true; $this.Invalidate() })
        $btn.Add_MouseLeave({ $this.Tag.Hover = $false; $this.Invalidate() })
        $btn.Add_Click($OnClick)
        return $btn
    }

    $dim = (Get-WidgetColor 'Dim')
    $footFont = New-UiFont 'Microsoft YaHei UI' 7.75
    $lblStamp = New-Label $form 'stamp' $m.MarginX ($form.Height - $m.StampInset) ($m.FormWidth - $m.MarginX * 2) $m.StampH $footFont $dim 'MiddleCenter'
    $lblStamp.UseCompatibleTextRendering = $false
    $lblStamp.Text = ''

    $menu = New-Object System.Windows.Forms.ContextMenuStrip
    $miRefresh = $menu.Items.Add((T 'menu.refresh'))
    $miInterval = New-Object System.Windows.Forms.ToolStripMenuItem (T 'menu.interval')
    foreach ($sec in 60, 300, 900, 3600) {
        $item = $miInterval.DropDownItems.Add((T 'menu.intervalMinutes' @($sec / 60)))
        $item.Tag = $sec
        $script:IntervalItems[$sec] = $item
    }
    [void]$menu.Items.Add($miInterval)
    $miAcctGroup = New-Object System.Windows.Forms.ToolStripMenuItem (T 'menu.accountsGroup')
    $acctServiceItems = [ordered]@{}
    foreach ($svcDef in @(
        @{ Kind = 'codex';     Label = 'ChatGPT' },
        @{ Kind = 'gemini';    Label = 'Gemini' },
        @{ Kind = 'deepseek';  Label = 'DeepSeek' },
        @{ Kind = 'workbuddy'; Label = 'WorkBuddy' },
        @{ Kind = 'claude';    Label = 'Claude' },
        @{ Kind = 'grok';      Label = 'Grok' }
    )) {
        $miSvc = $miAcctGroup.DropDownItems.Add((T 'menu.configService' @($svcDef.Label)))
        $miSvc.Tag = $svcDef.Kind
        $miSvc.Enabled = -not $script:DemoMode
        $acctServiceItems[$svcDef.Kind] = $miSvc
    }
    [void]$miAcctGroup.DropDownItems.Add('-')
    $miAccounts = $miAcctGroup.DropDownItems.Add((T 'menu.manageAllAccounts'))
    [void]$menu.Items.Add($miAcctGroup)

    $miOpen = New-Object System.Windows.Forms.ToolStripMenuItem (T 'menu.openUsage')
    $openServiceItems = [ordered]@{}
    $miOpenCodex = $miOpen.DropDownItems.Add('ChatGPT'); $openServiceItems['codex'] = $miOpenCodex
    $miOpenGemini = $miOpen.DropDownItems.Add('Gemini'); $openServiceItems['gemini'] = $miOpenGemini
    $miOpenDeepSeek = $miOpen.DropDownItems.Add('DeepSeek'); $openServiceItems['deepseek'] = $miOpenDeepSeek
    $miOpenWorkBuddy = $miOpen.DropDownItems.Add('WorkBuddy'); $openServiceItems['workbuddy'] = $miOpenWorkBuddy
    $miOpenClaude = $miOpen.DropDownItems.Add('Claude'); $openServiceItems['claude'] = $miOpenClaude
    $miOpenGrok = $miOpen.DropDownItems.Add('Grok'); $openServiceItems['grok'] = $miOpenGrok
    [void]$menu.Items.Add($miOpen)

    $miSettings = $menu.Items.Add((T 'menu.settings'))
    [void]$menu.Items.Add('-')
    $miTop = $menu.Items.Add((T 'menu.topMost'))
    $miTop.Checked = [bool]$script:State.topMost
    $miLock = $menu.Items.Add((T 'menu.lockPosition'))
    $miLock.Checked = [bool]$script:Config.lockPosition
    $miGhost = $menu.Items.Add((T 'menu.clickThrough'))
    $miGhost.Checked = [bool]$script:Config.clickThrough
    $startupOn = Test-Path -LiteralPath (Get-StartupShortcutPath)
    $miStart = $menu.Items.Add($(if ($startupOn) { T 'menu.startupOff' } else { T 'menu.startupOn' }))
    [void]$menu.Items.Add('-')
    $miOpenFolder = $menu.Items.Add((T 'menu.openFolder'))
    $miAbout = $menu.Items.Add((T 'menu.about'))
    $miUninstall = $menu.Items.Add((T 'menu.uninstall'))
    $miUninstall.Visible = ($script:UninstallExePath -and (Test-Path -LiteralPath $script:UninstallExePath -PathType Leaf))
    $miQuit = $menu.Items.Add((T 'menu.quit'))
    $form.ContextMenuStrip = $menu
    $form.TopMost = [bool]$script:State.topMost

    $tray = New-Object System.Windows.Forms.NotifyIcon
    $tray.Text = (T 'app.trayTip')
    $tray.Visible = $true
    $tray.ContextMenuStrip = $menu
    try {
        if ($script:AppIconPath -and (Test-Path -LiteralPath $script:AppIconPath -PathType Leaf)) {
            $appIcon = New-Object System.Drawing.Icon $script:AppIconPath
            $tray.Icon = $appIcon
            $form.Icon = $appIcon
        } elseif ($script:ExeLauncherPath -and (Test-Path -LiteralPath $script:ExeLauncherPath -PathType Leaf)) {
            $appIcon = [System.Drawing.Icon]::ExtractAssociatedIcon($script:ExeLauncherPath)
            $tray.Icon = $appIcon
            $form.Icon = $appIcon
        } else {
            $tray.Icon = [System.Drawing.Icon]::ExtractAssociatedIcon((Get-Process -Id $PID).Path)
        }
    } catch {
        $tray.Icon = [System.Drawing.SystemIcons]::Application
    }

    $tip = New-Object System.Windows.Forms.ToolTip
    $tip.InitialDelay = 300
    $tip.ReshowDelay = 200
    $tip.ShowAlways = $true

    $btnRefresh = & $makeHdrBtn 'refresh' (T 'header.refreshTip') { try { Update-Widget -Force } catch { } }
    $btnPin = & $makeHdrBtn 'pin' (T 'header.pinTip') {
        $form.TopMost = -not $form.TopMost
        $miTop.Checked = [bool]$form.TopMost
        $this.Tag.Active = [bool]$form.TopMost
        $this.Invalidate()
        Save-State $form
    }
    $btnPin.Tag.Active = [bool]$form.TopMost
    $btnLock = & $makeHdrBtn 'lock' (T 'header.lockTip') {
        Set-WidgetLockPosition -Enable (-not [bool]$script:Config.lockPosition) -Save
    }
    $btnLock.Tag.Active = [bool]$script:Config.lockPosition
    $btnGhost = & $makeHdrBtn 'ghost' (T 'header.ghostTip') {
        Set-WidgetClickThrough -Enable (-not [bool]$script:Config.clickThrough) -Save -Notify
    }
    $btnGhost.Tag.Active = [bool]$script:Config.clickThrough
    $btnSettings = & $makeHdrBtn 'settings' (T 'header.settingsTip') { Show-WidgetSettings }
    $btnHide = & $makeHdrBtn 'hide' (T 'header.hideTip') { $form.Hide() }
    $hdrBtns = @($btnRefresh, $btnPin, $btnLock, $btnGhost, $btnSettings, $btnHide)
    $tip.SetToolTip($btnRefresh, (T 'header.refreshTip'))
    $tip.SetToolTip($btnPin, (T 'header.pinTip'))
    $tip.SetToolTip($btnLock, (T 'header.lockTip'))
    $tip.SetToolTip($btnGhost, (T 'header.ghostTip'))
    $tip.SetToolTip($btnSettings, (T 'header.settingsTip'))
    $tip.SetToolTip($btnHide, (T 'header.hideTip'))

    $script:Ui = @{
        Form        = $form
        Header      = $headerPanel
        HeaderTitle = $lblHeaderTitle
        HeaderBtns  = $hdrBtns
        PinBtn      = $btnPin
        LockBtn     = $btnLock
        GhostBtn    = $btnGhost
        Stamp       = $lblStamp
        Menu        = $menu
        Tray        = $tray
        Tip         = $tip
        LockItem    = $miLock
        GhostItem   = $miGhost
        Rows        = @()
        RowControls = @()
        Sig         = ''
    }

    $form.ContextMenuStrip = $menu
    $headerPanel.ContextMenuStrip = $menu
    $lblHeaderTitle.ContextMenuStrip = $menu
    $lblStamp.ContextMenuStrip = $menu
    Bind-Drag $form
    Bind-Drag $headerPanel
    Bind-Drag $lblHeaderTitle
    Bind-Drag $lblStamp
    Apply-FormChrome $form

    $form.Add_DpiChanged({
        $script:UiScale = ([double]$_.NewDpi / 96.0)
        $script:UiMetrics = $null
        if ($script:Fonts) {
            foreach ($f in $script:Fonts.Values) { try { $f.Dispose() } catch { } }
            $script:Fonts = $null
        }
        if ($script:CurrentSpecs.Count -gt 0) { Rebuild-ProviderRows $form $script:CurrentSpecs }
    })

    $form.Add_KeyDown({
        if ($_.KeyCode -eq 'F5') { try { Update-Widget -Force } catch { Write-WidgetLog ("f5 $($_.Exception.Message)") } }
    })

    $miRefresh.Add_Click({ try { Update-Widget -Force } catch { Write-WidgetLog ("refresh $($_.Exception.Message)") } })
    $miAccounts.Add_Click({ Show-AccountManager })
    foreach ($svcKind in @($acctServiceItems.Keys)) {
        $acctServiceItems[$svcKind].Add_Click({
            $chosenKind = [string]$this.Tag
            Show-AccountManager -InitialKind $chosenKind
        })
    }
    $miSettings.Add_Click({ Show-WidgetSettings })
    $miAbout.Add_Click({ Show-WidgetAbout })
    $menu.Add_Opening({
        foreach ($svcKind in @($acctServiceItems.Keys)) {
            $acctServiceItems[$svcKind].Visible = [bool](Test-ProviderEnabled $script:Config $svcKind)
        }
        foreach ($svcKind in @($openServiceItems.Keys)) {
            $openServiceItems[$svcKind].Visible = [bool](Test-ProviderEnabled $script:Config $svcKind)
        }
        $miOpen.Visible = (@($openServiceItems.Values | Where-Object { $_.Visible }).Count -gt 0)
        $miTop.Checked = [bool]$form.TopMost
        $miLock.Checked = [bool]$script:Config.lockPosition
        $miGhost.Checked = [bool]$script:Config.clickThrough
        $curInterval = [int]$script:Config.intervalSeconds
        foreach ($k in $script:IntervalItems.Keys) { $script:IntervalItems[$k].Checked = ([int]$k -eq $curInterval) }
        $isStartup = Test-Path -LiteralPath (Get-StartupShortcutPath)
        $miStart.Text = $(if ($isStartup) { T 'menu.startupOff' } else { T 'menu.startupOn' })
    })
    foreach ($sec in $script:IntervalItems.Keys) {
        $script:IntervalItems[$sec].Add_Click({
            $chosen = [int]$this.Tag
            $timer.Interval = [Math]::Max(15000, $chosen * 1000)
            if ($script:Config) { $script:Config.intervalSeconds = $chosen }
            $script:State.interval = $chosen
            if (-not $script:DemoMode) {
                try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
                Save-State $form
            }
            foreach ($k in $script:IntervalItems.Keys) { $script:IntervalItems[$k].Checked = ([int]$k -eq $chosen) }
            try { Update-Widget } catch { Write-WidgetLog ("interval $($_.Exception.Message)") }
        })
    }
    $miOpenGrok.Add_Click({ Start-Process $script:GrokUsagePageUrl })
    $miOpenGemini.Add_Click({ Start-Process $script:GeminiUsagePageUrl })
    $miOpenCodex.Add_Click({ Start-Process $script:CodexUsagePageUrl })
    $miOpenDeepSeek.Add_Click({ Start-Process $script:DeepSeekUsagePageUrl })
    $miOpenWorkBuddy.Add_Click({ Start-Process $script:WorkBuddyUsagePageUrl })
    $miOpenClaude.Add_Click({ Start-Process $script:ClaudeUsagePageUrl })
    $miLock.Add_Click({
        Set-WidgetLockPosition -Enable (-not [bool]$script:Config.lockPosition) -Save
    })
    $miGhost.Add_Click({
        Set-WidgetClickThrough -Enable (-not [bool]$script:Config.clickThrough) -Save -Notify
    })
    $miTop.Add_Click({
        if ($form.TopMost) {
            $form.TopMost = $false
            $miTop.Checked = $false
        } else {
            $form.TopMost = $true
            $miTop.Checked = $true
        }
        if ($script:Ui -and $script:Ui.PinBtn) {
            $script:Ui.PinBtn.Tag.Active = [bool]$form.TopMost
            $script:Ui.PinBtn.Invalidate()
        }
        Save-State $form
    })
    $miStart.Add_Click({
        $path = Get-StartupShortcutPath
        if (Test-Path -LiteralPath $path) {
            Remove-Item -LiteralPath $path -Force
            $miStart.Text = (T 'menu.startupOn')
        } else {
            $launch = Get-PreferredLauncherTarget
            if ($launch.Target -eq $script:VbsPath) { Write-LauncherVbs }
            Remove-LegacyStartupShortcuts
            New-Shortcut -Path $path -Target $launch.Target -WorkDir $launch.WorkDir -Desc (T 'shortcut.desc') -IconLocation $launch.Icon
            $miStart.Text = (T 'menu.startupOff')
        }
    })
    $miOpenFolder.Add_Click({
        try { Start-Process explorer.exe -ArgumentList ('"' + $script:DataDir + '"') } catch { }
    })
    $miUninstall.Add_Click({
        try {
            if ($script:UninstallExePath -and (Test-Path -LiteralPath $script:UninstallExePath -PathType Leaf)) {
                Start-Process -FilePath $script:UninstallExePath
            }
        } catch { }
    })
    $miQuit.Add_Click({ $form.Close() })
    $tray.Add_DoubleClick({
        if ([bool]$script:Config.clickThrough) {
            Set-WidgetClickThrough -Enable $false -Save -Notify
            $form.Visible = $true
            $form.Activate()
        } else {
            $form.Visible = -not $form.Visible
            if ($form.Visible) { $form.Activate() }
        }
    })

    $configPath = Get-WidgetConfigPath
    $intervalSec = Resolve-RefreshInterval -Explicit $script:IntervalExplicit -ExplicitValue $IntervalSeconds -Config $script:Config -State $script:State -ConfigFileExists (Test-Path -LiteralPath $configPath)
    if (-not $script:IntervalExplicit -and -not (Test-Path -LiteralPath $configPath) -and $script:State.interval -and $script:Config) {
        $script:Config.intervalSeconds = $intervalSec
        if (-not $script:DemoMode) {
            try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
        }
    }
    $timer = New-Object System.Windows.Forms.Timer
    $timer.Interval = [Math]::Max(15000, $intervalSec * 1000)
    $timer.Add_Tick({
        try { Update-Widget } catch { Write-WidgetLog ("tick $($_.Exception.Message)`n$($_.ScriptStackTrace)") }
    })
    $form.Tag = $timer
    foreach ($k in $script:IntervalItems.Keys) { $script:IntervalItems[$k].Checked = ([int]$k -eq [int]$intervalSec) }

    # Fast poll timer: picks up background fetch results on the UI thread.
    $pollTimer = New-Object System.Windows.Forms.Timer
    $pollTimer.Interval = 300
    $pollTimer.Add_Tick({
        try {
            if ($script:WakeEvent -and $script:WakeEvent.WaitOne(0)) {
                if ($script:Ui -and $script:Ui.Form -and -not $script:Ui.Form.IsDisposed) {
                    $f = $script:Ui.Form
                    if ([bool]$script:Config.clickThrough) {
                        Set-WidgetClickThrough -Enable $false -Save -Notify
                    }
                    $prevTop = $f.TopMost
                    $f.Visible = $true
                    $f.WindowState = [System.Windows.Forms.FormWindowState]::Normal
                    $f.TopMost = $true
                    $f.BringToFront()
                    $f.Activate()
                    $f.TopMost = $prevTop
                    Write-WidgetLog 'window woken by second launch'
                }
            }
        } catch { }
        try { Receive-BackgroundFetch } catch { Write-WidgetLog ("poll $($_.Exception.Message)`n$($_.ScriptStackTrace)") }
        if (-not $script:FetchRunning -and $script:BackoffUntil.Count -gt 0 -and -not $script:DemoMode) {
            try {
                $nowUtc = [datetime]::UtcNow
                $dueIds = @()
                foreach ($k in @($script:BackoffUntil.Keys)) {
                    if ($nowUtc -ge $script:BackoffUntil[$k]) { $dueIds += [string]$k }
                }
                if ($dueIds.Count -gt 0) {
                    foreach ($id in $dueIds) { $script:BackoffUntil.Remove($id) }
                    Write-WidgetLog ("backoff due -> auto retry {0}" -f ($dueIds -join ','))
                    Update-Widget -OnlyIds @($dueIds)
                } elseif ((($nowUtc - $script:LastProxyCheckAt).TotalSeconds -ge 3) -and (($nowUtc - $script:LastProxyAutoRetryAt).TotalSeconds -ge 8)) {
                    $script:LastProxyCheckAt = $nowUtc
                    $netIds = @()
                    foreach ($k in @($script:BackoffUntil.Keys)) {
                        if ($script:LastErrorLogCategory[$k] -in @('network', 'timeout')) { $netIds += [string]$k }
                    }
                    if ($netIds.Count -gt 0) {
                        $ep = Get-LocalLoopbackProxyEndpoint
                        if ($ep -and (Test-TcpPortFast -HostName $ep.Host -Port $ep.Port -TimeoutMs 80)) {
                            foreach ($id in $netIds) { $script:BackoffUntil.Remove($id) }
                            $script:LastProxyAutoRetryAt = $nowUtc
                            Write-WidgetLog ("local proxy ready -> immediate retry {0}" -f ($netIds -join ','))
                            Update-Widget -OnlyIds @($netIds)
                        }
                    }
                }
            } catch {
                Write-WidgetLog ("auto-retry $($_.Exception.Message)")
            }
        }
    })
    $script:Ui.Poll = $pollTimer
    $pollTimer.Start()

    $form.Add_Deactivate({
        try { Send-BehindWindows $form } catch { Write-WidgetLog ("deactivate $($_.Exception.Message)") }
    })
    $form.Add_Shown({
        try {
            Write-WidgetLog 'form shown'
            if ([bool]$script:Config.clickThrough) {
                Set-WidgetClickThrough -Enable $true
            }
            Send-BehindWindows $form
            $timer.Start()
            Write-WidgetLog 'timer started'
            Update-Widget
            if ($script:TrendWindowRequested) {
                try { Show-WidgetTrend -Days $script:TrendDays } catch { Write-WidgetLog ("trend window $($_.Exception.Message)") }
            }
            if ($script:OpenSettingsRequested) {
                try { Show-WidgetSettings } catch { Write-WidgetLog ("settings window $($_.Exception.Message)") }
            }
        } catch { Write-WidgetLog ("shown $($_.Exception.Message)`n$($_.ScriptStackTrace)") }
    })
    $form.Add_FormClosed({
        Write-WidgetLog 'form closed'
        try { $timer.Stop(); $timer.Dispose() } catch { }
        try { $pollTimer.Stop(); $pollTimer.Dispose() } catch { }
        Close-WorkerRunspace
        if ($script:Fonts) {
            foreach ($f in $script:Fonts.Values) { try { $f.Dispose() } catch { } }
            $script:Fonts = $null
        }
        try { $tray.Visible = $false; $tray.Dispose() } catch { }
        try { $tip.Dispose() } catch { }
        Save-State $form
        if ($script:WakeEvent) { try { $script:WakeEvent.Dispose() } catch { } }
        if ($script:Mutex) { try { $script:Mutex.ReleaseMutex() } catch { } }
    })

    [System.Windows.Forms.Application]::EnableVisualStyles()
    Register-UiExceptionHandlers

    Write-WidgetLog 'run loop'
    [System.Windows.Forms.Application]::Run([System.Windows.Forms.Form]$form)
    Write-WidgetLog 'run ended'
}

function Test-ProviderBackoff {
    param([string]$Id)
    if (-not $script:BackoffUntil.ContainsKey($Id)) { return $false }
    if ([datetime]::UtcNow -ge $script:BackoffUntil[$Id]) {
        $script:BackoffUntil.Remove($Id)
        return $false
    }
    return $true
}

function Register-ProviderSuccess {
    param([string]$Id)
    if (-not $Id) { return }
    $script:FailCount[$Id] = 0
    if ($script:BackoffUntil.ContainsKey($Id)) { $script:BackoffUntil.Remove($Id) }
}

function Register-ProviderFailure {
    param([string]$Id, $ErrorRecord)
    $n = 1
    if ($script:FailCount.ContainsKey($Id)) { $n = [Math]::Min(30, [int]$script:FailCount[$Id] + 1) }
    $script:FailCount[$Id] = $n
    $category = Get-FetchFailureCategory -ErrorRecord $ErrorRecord -Message ([string]$ErrorRecord)
    $seed = if ($Id) { [int]([Math]::Abs($Id.GetHashCode()) % 20) } else { 0 }
    $sec = Get-ProviderBackoffSeconds -Category $category -FailureCount $n -JitterSeed $seed
    $script:BackoffUntil[$Id] = [datetime]::UtcNow.AddSeconds($sec)
    $prevCat = $script:LastErrorLogCategory[$Id]
    $cnt = if ($prevCat -eq $category -and $script:LastErrorLogCount.ContainsKey($Id)) { [int]$script:LastErrorLogCount[$Id] + 1 } else { 1 }
    $script:LastErrorLogCategory[$Id] = $category
    $script:LastErrorLogCount[$Id] = $cnt
    if ($cnt -eq 1 -or ($cnt % 5 -eq 0)) {
        Write-WidgetLog ("backoff {0} category={1} retry={2}s fails={3} (streak={4})" -f $Id, $category, $sec, $n, $cnt)
    }
    return $script:BackoffUntil[$Id]
}

function Update-Widget {
    param([switch]$Force, [string[]]$OnlyIds = @())
    $ui = $script:Ui
    if (-not $ui -or $ui.Form.IsDisposed) { return }
    if ($script:FetchRunning) { return }

    try {
        $allSpecs = @(Get-ProviderRows | Where-Object { Test-ProviderEnabled $script:Config $_.Kind })
        $script:AccountSpecs = $allSpecs
        $specs = @(Apply-WidgetAccountPreferences -Rows $allSpecs -Config $script:Config)
        $script:CurrentSpecs = $specs
    } catch {
        Write-WidgetLog ("rows $($_.Exception.Message)")
        return
    }
    $accounts = @($specs | Where-Object { $_.Kind -eq 'codex' } | ForEach-Object { $_.Auth })
    if ($accounts.Count -gt 0) { Sync-ActiveCodexSnapshot $accounts }

    $sig = (($specs | ForEach-Object { $_.Id }) -join ',')
    if ($sig -ne $ui.Sig) {
        Rebuild-ProviderRows $ui.Form $specs
        Write-WidgetLog ("rows rebuilt: {0}" -f $sig)
    }

    if ($specs.Count -eq 0) {
        $ui.Stamp.Text = (T 'status.noCredentials')
        if ($ui.Tray) { $ui.Tray.Text = (T 'app.trayTip') }
        return
    }
    if ($script:DemoMode) {
        Apply-FetchResults (Get-DemoFetchResults $specs)
        $ui.Stamp.Text = (T 'app.demoStamp')
        return
    }

    $script:FetchRunning = $true
    try {
        Start-BackgroundFetch $specs -Force:$Force -OnlyIds $OnlyIds
    } catch {
        $script:FetchRunning = $false
        $safeError = Convert-SafeLogText $_.Exception.Message 80
        $ui.Stamp.Text = (T 'status.startFailed' @($safeError))
        Write-WidgetLog ("start fetch failed: {0}" -f $safeError)
    }
}

# Fetch usage off the UI thread so the card stays responsive while HTTP
# requests are in flight. One MTA worker fetches every provider (each in
# its own try/catch) so WinForms STA is never blocked. The worker gets
# copies of the fetch functions plus config paths via $script: variables.
function Get-WorkerScriptSource {
    $fnNames = @(
        'Write-WidgetLog', 'Convert-ApiTime', 'Get-HttpStatusCode', 'Invoke-WidgetRest',
        'Get-WidgetText', 'T',
        'Format-PercentText', 'Format-RowValueText', 'Format-ResetText', 'Format-ShortResetText', 'Format-CompactResetSpan', 'Format-ResetTime', 'ConvertTo-ResetStamp', 'Format-FetchError',
        'Test-FiniteNumber', 'Assert-UsagePercent', 'Assert-PositiveFiniteNumber', 'Convert-UsageRatioPercent', 'Convert-OptionalNumber',
        'Assert-CredentialAccountId', 'Set-CredentialVersion', 'Assert-CredentialIdentity',
        'Test-CredentialAccountChanged', 'Test-CredentialStale',
        'Resolve-TrustedHttpsEndpoint', 'Get-WidgetTrustedHosts', 'Assert-TrustedHttpsHost', 'Get-AccountFingerprint', 'Convert-SafeLogText',
        'Get-SecureSnapshotRoot', 'Get-SecureSnapshotPath', 'ConvertTo-SnapshotCipherText',
        'ConvertFrom-SnapshotCipherText', 'Set-SecureSnapshotAcl', 'Invoke-SecureSnapshotFileLock', 'Move-SecureSnapshotFile',
        'Write-SecureSnapshotLocked', 'Write-JsonFileAtomic', 'Update-JsonFile',
        'Write-SecureSnapshot', 'Update-SecureSnapshot', 'Read-SecureSnapshot',
        'Get-SecureSnapshotFiles', 'Remove-SecureSnapshot',
        'Get-GrokAccountId', 'Get-GrokAccountFingerprint', 'Get-GrokAccountAlias', 'Get-GrokAliasPath', 'Get-GrokAliasMap',
        'Get-GrokAccountLabel', 'Get-GrokRowName', 'Get-GrokRowId',
        'Get-GrokSnapshotFileName', 'Get-GrokSnapshotPath', 'Get-GrokLegacySnapshotPath', 'Convert-GrokRawAuth', 'Read-GrokAuthFromFile',
        'Get-GrokAccounts', 'Sync-ActiveGrokSnapshot', 'Sync-GrokAuthFromDisk',
        'Get-ProductLabel', 'Read-GrokAuth', 'Set-GrokAuthFields', 'Save-GrokAuth', 'Update-GrokToken',
        'Get-GrokAuthHeaders', 'Invoke-GrokGet', 'Get-GrokUsageSnapshot', 'Get-GrokRowData',
        'Ensure-AntigravityCredType', 'Test-AntigravityCredExists', 'Read-AntigravityCred',
        'Save-AntigravityCred', 'Update-AntigravityToken', 'Get-AntigravityAuth',
        'Get-GeminiPropertyText', 'Get-GeminiJwtEmail', 'Get-GeminiAccountId', 'Convert-GeminiRawAuth',
        'Set-GeminiAuthFields', 'Save-GeminiSnapshot', 'Save-GeminiAuth',
        'Get-LocalAntigravityQuotaPath', 'Convert-EpochMsToUtcDateTime', 'Read-LocalAntigravityQuotaRecords', 'Get-LocalAntigravityQuotaSnapshot',
        'Convert-GeminiQuota', 'Invoke-AntigravityQuota', 'Get-GeminiUsageSnapshot', 'Get-GeminiRowData',
        'Get-KimiAccountId', 'Convert-KimiRawAuth', 'Read-KimiAuthFromFile',
        'Set-KimiAuthFields', 'Save-KimiSnapshot', 'Get-KimiHosts', 'Read-KimiAuth', 'Save-KimiAuth', 'Update-KimiToken',
        'Invoke-KimiGet', 'Get-KimiWindowLabel', 'Resolve-KimiUsedLimit', 'Convert-KimiUsagePayload',
        'Get-KimiUsageSnapshot', 'Get-KimiRowData',
        'Get-TokenEmail', 'Convert-CodexRawAuth', 'Read-CodexAuth', 'Get-AccountLabel', 'Get-SnapshotPath', 'Set-CodexAuthFields', 'Save-CodexAuth',
        'Update-CodexToken', 'Sync-CodexAuthFromDisk', 'Get-CodexAuthHeaders',
        'Invoke-CodexGet', 'Get-CodexWindowInfo', 'Get-CodexUsageSnapshot', 'Get-CodexRowData',
        'Test-CommandCodeCredExists', 'Read-CommandCodeAuth', 'Get-CommandCodeAuthHeaders',
        'Invoke-CommandCodeGet', 'Get-CommandCodeOrgId', 'Convert-CCWindow',
        'Convert-CommandCodeTime', 'Convert-CommandCodeCredits', 'Get-CommandCodeUsageSnapshot', 'Get-CommandCodeRowData',
        'Get-ConfigPropertyValue',
        'Get-ApiKeyFileSources', 'Get-ApiKeySources', 'Test-ApiKeyCredExists', 'Read-ApiKeyAuth', 'Get-ApiKeyAuthHeaders', 'Invoke-ApiKeyGet',
        'Get-OpenRouterKeyFingerprint', 'Get-OpenRouterRowId',
        'Convert-OpenRouterCredits', 'Get-OpenRouterUsageSnapshot', 'Get-OpenRouterRowData',
        'Get-DeepSeekCurrencySymbol', 'Format-DeepSeekAmount', 'ConvertTo-DeepSeekPurse', 'Convert-DeepSeekBalance',
        'Get-DeepSeekUsageSnapshot', 'Get-DeepSeekRowData',
        'Get-DeepSeekWidgetAuthPath', 'Read-DeepSeekWidgetAuth',
        'Get-WorkBuddyField', 'ConvertTo-WorkBuddyNumber', 'Get-WorkBuddyPackages', 'Convert-WorkBuddyCredits',
        'Format-WorkBuddyCredits', 'Test-WorkBuddySecret', 'Convert-WorkBuddyCredential', 'Invoke-WorkBuddyRest',
        'Get-WorkBuddyAuthPath', 'Read-WorkBuddyAuth', 'Update-WorkBuddyToken', 'Get-WorkBuddyBilling',
        'Get-WorkBuddyUsageSnapshot', 'Get-WorkBuddyRowData',
        'Convert-WorkBuddyDailyPage', 'Get-WorkBuddyDailyUsage',
        'Get-ClineProperty', 'Convert-ClineResetTime', 'Convert-ClineUsageLimit', 'Convert-ClineUsageLimits',
        'Convert-ClineAuthExpiry', 'ConvertTo-ClineStoredAccessToken', 'Get-ClineAuthEntry', 'Convert-ClineRawAuth',
        'Read-ClineAuth', 'Get-ClineSnapshotPath', 'Set-ClineAuthFields', 'Save-ClineSnapshot', 'Save-ClineAuth', 'Update-ClineToken',
        'Get-ClineAuthHeaders', 'Get-ClineUsageSnapshot', 'Get-ClineRowData',
        'Get-ClaudeAccountId', 'Convert-ClaudeWindow', 'Convert-ClaudeUsage', 'Convert-ClaudeRawAuth',
        'Test-ClaudeCredExists', 'Read-ClaudeAuthFromFile', 'Set-ClaudeAuthFields', 'Save-ClaudeSnapshot', 'Save-ClaudeAuth', 'Update-ClaudeToken',
        'Get-ClaudeAuthHeaders', 'Get-ClaudeUsageSnapshot', 'Get-ClaudeRowData',
        'ConvertTo-CursorDollars', 'Convert-CursorUnixMs', 'Get-CursorPlanUsageObject', 'Convert-CursorPeriodUsage',
        'Find-Utf8NeedleIndex', 'Get-CursorJwtFromBytes', 'Get-CursorSqliteTextValue',
        'Get-CursorStateDbPath', 'Read-CursorAuth', 'Test-CursorCredExists', 'Get-CursorUsageSnapshot', 'Get-CursorRowData',
        'Convert-ZaiResetTime', 'Convert-ZaiLimitItem', 'Test-ZaiFiveHourType', 'Test-ZaiWeeklyType',
        'Get-ZaiBusinessError', 'Get-ZaiBigModelKey', 'Convert-ZaiQuota',
        'Get-ZaiZcodeKey', 'Resolve-ZaiCredential', 'Test-ZaiCredExists',
        'Get-ZaiAuthHeaders', 'Get-ZaiUsageSnapshot', 'Get-ZaiRowData',
        'Get-CopilotProperty', 'Convert-CopilotQuotaDetail', 'Convert-CopilotResetDate', 'Convert-CopilotQuota',
        'ConvertTo-CopilotTokenText', 'Find-CopilotToken',
        'Get-CopilotAuthToken', 'Read-CopilotTokenFromFile', 'Get-CopilotToken', 'Test-CopilotCredExists', 'Get-CopilotAuthHeaders',
        'Get-CopilotUsageSnapshot', 'Get-CopilotRowData'
    )
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('param($Rows, $Cfg)')
    [void]$sb.AppendLine('$ErrorActionPreference = ''Stop''')
    foreach ($v in 'GrokAuthPath', 'WidgetDir', 'KimiCredPath', 'KimiRegionPath', 'KimiOAuthClientId',
                   'CodexOAuthClientId', 'CodexTokenUrl', 'CodexUsageUrl', 'LogPath',
                   'AntigravityCredTarget', 'AntigravityClientId', 'AntigravityClientSecret',
                   'AntigravityTokenUrl', 'AntigravityQuotaUrl',
                   'CommandCodeAuthPath', 'CommandCodeApiBaseUrl', 'CommandCodeShowBalance', 'CommandCodeDisplayName',
                   'OpenRouterAuthPath', 'OpenRouterApiBaseUrl', 'OpenRouterDisplayName',
                   'DeepSeekAuthPath', 'DeepSeekApiBaseUrl', 'DeepSeekDisplayName',
                   'ClineProvidersPath', 'ClineUsageUrl', 'ClineRefreshUrl', 'ClineDisplayName',
                   'ClaudeCredPath', 'ClaudeUsageUrl', 'ClaudeTokenUrl', 'ClaudeTokenUrlLegacy', 'ClaudeOAuthClientId', 'ClaudeDisplayName',
                   'CursorStateDbPath', 'CursorUsageUrl', 'CursorDisplayName', 'CursorTokenCache',
                   'ZaiAuthPath', 'ZhipuAuthPath', 'BigModelAuthPath', 'ZcodeConfigPath', 'ZaiApiBaseUrl', 'ZhipuApiBaseUrl', 'ZaiDisplayName',
                   'CopilotHostsPath', 'CopilotAppsPath', 'CopilotOpencodeAuthPath', 'CopilotUsageUrl', 'CopilotDisplayName',
                   'SecureSnapshotRoot',
                   'WidgetStrings', 'Language') {
        [void]$sb.AppendLine("`$script:$v = `$Cfg.$v")
    }
    foreach ($n in $fnNames) {
        [void]$sb.AppendLine(("function {0} {{" -f $n))
        [void]$sb.AppendLine((Get-Item "function:$n").Definition)
        [void]$sb.AppendLine('}')
    }
    [void]$sb.AppendLine(@'
$results = @()
foreach ($row in @($Rows)) {
    try {
        $d = $null
        switch ($row.Kind) {
            'grok'  { $d = Get-GrokRowData -Auth $row.Auth -Name $row.Name -Id $row.Id }
            'gemini' { $d = Get-GeminiRowData -Auth $row.Auth -Name $row.Name }
            'kimi'  { $d = Get-KimiRowData -Auth $row.Auth -Name $row.Name }
            'codex' { $d = Get-CodexRowData -Auth $row.Auth -Name $row.Name -Id $row.Id }
            'commandcode' { $d = Get-CommandCodeRowData -Auth $row.Auth -Name $row.Name }
            'openrouter' { $d = Get-OpenRouterRowData -Auth $row.Auth -Name $row.Name -Id $row.Id }
            'deepseek' { $d = Get-DeepSeekRowData -Auth $row.Auth -Name $row.Name }
            'workbuddy' { $d = Get-WorkBuddyRowData -Auth $row.Auth -Name $row.Name }
            'cline' { $d = Get-ClineRowData -Auth $row.Auth -Name $row.Name }
            'claude' { $d = Get-ClaudeRowData -Auth $row.Auth -Name $row.Name }
            'cursor' { $d = Get-CursorRowData -Auth $row.Auth -Name $row.Name }
            'glm' { $d = Get-ZaiRowData -Auth $row.Auth -Name $row.Name }
            'copilot' { $d = Get-CopilotRowData -Auth $row.Auth -Name $row.Name }
            default { throw '未找到登录凭证' }
        }
        $results += [pscustomobject]@{ Id = $row.Id; Percent = $d.Percent; Display = $d.Display; BurstRemaining = $d.BurstRemaining; WeeklyRemaining = $d.WeeklyRemaining; BurstResetText = $d.BurstResetText; WeeklyResetText = $d.WeeklyResetText; DailyUsed = $d.DailyUsed; DailyDate = $d.DailyDate; AccountId = $d.AccountId; Detail = $d.Detail; Tip = $d.Tip; Reset = $d.Reset; ResetAt = $d.ResetAt; MetricType = $d.MetricType; Value = $d.Value; Unit = $d.Unit; Window = $d.Window; Cycle = $d.Cycle; Used = $d.Used; Limit = $d.Limit; FetchedAt = $d.FetchedAt; Error = $null }
    } catch {
            $results += [pscustomobject]@{ Id = $row.Id; Percent = $null; Detail = $null; Tip = $null; Reset = $null; ResetAt = $null; Error = (Convert-SafeLogText $_.Exception.Message 240) }
    }
}
$results
'@)
    return $sb.ToString()
}

function Start-BackgroundFetch {
    param($Specs, [switch]$Force, [string[]]$OnlyIds = @())
    $cfg = @{
        GrokAuthPath       = $script:GrokAuthPath
        WidgetDir          = $script:WidgetDir
        KimiCredPath       = $script:KimiCredPath
        KimiRegionPath     = $script:KimiRegionPath
        KimiOAuthClientId  = $script:KimiOAuthClientId
        CodexOAuthClientId = $script:CodexOAuthClientId
        CodexTokenUrl      = $script:CodexTokenUrl
        CodexUsageUrl            = $script:CodexUsageUrl
        LogPath                  = $script:LogPath
        AntigravityCredTarget    = $script:AntigravityCredTarget
        AntigravityClientId      = $script:AntigravityClientId
        AntigravityClientSecret  = $script:AntigravityClientSecret
        AntigravityTokenUrl      = $script:AntigravityTokenUrl
        AntigravityQuotaUrl      = $script:AntigravityQuotaUrl
        CommandCodeAuthPath      = $script:CommandCodeAuthPath
        CommandCodeApiBaseUrl    = $script:CommandCodeApiBaseUrl
        CommandCodeShowBalance   = $script:CommandCodeShowBalance
        CommandCodeDisplayName   = $script:CommandCodeDisplayName
        OpenRouterAuthPath       = $script:OpenRouterAuthPath
        OpenRouterApiBaseUrl     = $script:OpenRouterApiBaseUrl
        OpenRouterDisplayName    = $script:OpenRouterDisplayName
        DeepSeekAuthPath         = $script:DeepSeekAuthPath
        DeepSeekApiBaseUrl       = $script:DeepSeekApiBaseUrl
        DeepSeekDisplayName      = $script:DeepSeekDisplayName
        ClineProvidersPath       = $script:ClineProvidersPath
        ClineUsageUrl            = $script:ClineUsageUrl
        ClineRefreshUrl          = $script:ClineRefreshUrl
        ClineDisplayName         = $script:ClineDisplayName
        ClaudeCredPath           = $script:ClaudeCredPath
        ClaudeUsageUrl           = $script:ClaudeUsageUrl
        ClaudeTokenUrl           = $script:ClaudeTokenUrl
        ClaudeTokenUrlLegacy     = $script:ClaudeTokenUrlLegacy
        ClaudeOAuthClientId      = $script:ClaudeOAuthClientId
        ClaudeDisplayName        = $script:ClaudeDisplayName
        CursorStateDbPath        = $script:CursorStateDbPath
        CursorUsageUrl           = $script:CursorUsageUrl
        CursorDisplayName        = $script:CursorDisplayName
        CursorTokenCache         = $script:CursorTokenCache
        ZaiAuthPath              = $script:ZaiAuthPath
        ZhipuAuthPath            = $script:ZhipuAuthPath
        BigModelAuthPath         = $script:BigModelAuthPath
        ZcodeConfigPath          = $script:ZcodeConfigPath
        ZaiApiBaseUrl            = $script:ZaiApiBaseUrl
        ZhipuApiBaseUrl          = $script:ZhipuApiBaseUrl
        ZaiDisplayName           = $script:ZaiDisplayName
        CopilotHostsPath        = $script:CopilotHostsPath
        CopilotAppsPath         = $script:CopilotAppsPath
        CopilotOpencodeAuthPath = $script:CopilotOpencodeAuthPath
        CopilotUsageUrl         = $script:CopilotUsageUrl
        CopilotDisplayName      = $script:CopilotDisplayName
        SecureSnapshotRoot       = $script:SecureSnapshotRoot
        WidgetStrings            = $script:WidgetStrings
        Language                 = $script:Language
    }
    $rows = @()
    foreach ($s in $Specs) {
        if ($OnlyIds -and $OnlyIds.Count -gt 0 -and ($s.Id -notin $OnlyIds)) { continue }
        if (-not $Force -and (Test-ProviderBackoff $s.Id)) {
            Write-WidgetLog ("skip {0} (backoff)" -f $s.Id)
            continue
        }
        $rows += [pscustomobject]@{ Id = $s.Id; Kind = $s.Kind; Name = $s.Name; Auth = $s.Auth }
    }
    if ($rows.Count -eq 0) {
        $script:FetchRunning = $false
        return
    }
    if (-not $script:WorkerSrc) { $script:WorkerSrc = Get-WorkerScriptSource }
    $chunks = @(Split-WidgetProviderRows -Rows $rows -MaxWorkers 3)
    $maxWorkers = [Math]::Max(1, $chunks.Count)
    if (-not $script:WorkerPool) {
        $script:WorkerPool = [runspacefactory]::CreateRunspacePool(1, 3)
        $script:WorkerPool.ApartmentState = 'MTA'
        $script:WorkerPool.Open()
    }
    $script:FetchGeneration++
    $generation = $script:FetchGeneration
    $jobs = @()
    foreach ($chunk in @($chunks | Where-Object { @($_).Count -gt 0 })) {
        $ps = [powershell]::Create()
        $ps.RunspacePool = $script:WorkerPool
        [void]$ps.AddScript($script:WorkerSrc)
        [void]$ps.AddArgument(@($chunk))
        [void]$ps.AddArgument($cfg)
        $jobs += @{
            Ps         = $ps
            Handle     = $ps.BeginInvoke()
            StartedAt  = Get-Date
            Rows       = @($chunk)
            Generation = $generation
        }
    }
    $script:FetchJob = @{
        Jobs       = @($jobs)
        StartedAt  = Get-Date
        Generation = $generation
        Force      = [bool]$Force
    }
    $script:Ui.Stamp.Text = (T 'status.refreshing')
    $script:Ui.Poll.Start()
}

function Convert-FetchRow {
    param($Raw, [string]$FallbackId, [string]$FallbackError)
    $id = $FallbackId
    $err = $FallbackError
    $pct = $null
    $detail = $null
    $tip = $null
    $reset = $null
    $resetAt = $null
    $display = $null
    $burstRemaining = $null; $weeklyRemaining = $null; $burstResetText = ''; $weeklyResetText = ''
    $dailyUsed = $null; $dailyDate = ''; $accountId = ''
    $metricType = $null
    $value = $null
    $unit = $null
    $window = $null
    $cycle = $null
    $used = $null
    $limit = $null
    $fetchedAt = $null
    if ($null -ne $Raw) {
        try { if ($Raw.Id) { $id = [string]$Raw.Id } } catch { }
        try { if ($Raw.Error) { $err = [string]$Raw.Error } } catch { }
        try {
            if (-not $err) { $pct = Convert-OptionalNumber -Value $Raw.Percent -Field 'provider percent' }
        } catch { if (-not $err) { $err = $_.Exception.Message } }
        try { if ($Raw.Detail) { $detail = [string]$Raw.Detail } } catch { }
        try { if ($Raw.Tip) { $tip = [string]$Raw.Tip } } catch { }
        try { if ($Raw.Reset) { $reset = [string]$Raw.Reset } } catch { }
        try { if ($Raw.ResetAt) { $resetAt = [string]$Raw.ResetAt } } catch { }
        try { if ($Raw.Display) { $display = [string]$Raw.Display } } catch { }
        try { $dailyUsed = Convert-OptionalNumber -Value $Raw.DailyUsed -Field 'daily usage' } catch { }
        try { if ($Raw.DailyDate) { $dailyDate = [string]$Raw.DailyDate }; if ($Raw.AccountId) { $accountId = [string]$Raw.AccountId } } catch { }
        try { $burstRemaining = Convert-OptionalNumber -Value $Raw.BurstRemaining -Field 'five-hour remaining'; $weeklyRemaining = Convert-OptionalNumber -Value $Raw.WeeklyRemaining -Field 'weekly remaining' } catch { if (-not $err) { $err = $_.Exception.Message } }
        try { if ($Raw.BurstResetText) { $burstResetText = [string]$Raw.BurstResetText }; if ($Raw.WeeklyResetText) { $weeklyResetText = [string]$Raw.WeeklyResetText } } catch { }
        try { if ($Raw.MetricType) { $metricType = [string]$Raw.MetricType } } catch { }
        try { $value = Convert-OptionalNumber -Value $Raw.Value -Field 'history value' } catch { }
        try { if ($Raw.Unit) { $unit = [string]$Raw.Unit } } catch { }
        try { if ($Raw.Window) { $window = [string]$Raw.Window } } catch { }
        try { if ($Raw.Cycle) { $cycle = [string]$Raw.Cycle } } catch { }
        try { $used = Convert-OptionalNumber -Value $Raw.Used -Field 'history used' } catch { }
        try { $limit = Convert-OptionalNumber -Value $Raw.Limit -Field 'history limit' } catch { }
        try { if ($Raw.FetchedAt) { $fetchedAt = [datetime]$Raw.FetchedAt } } catch { }
    }
    if (-not $id) { $id = $FallbackId }
    [pscustomobject]@{
        Id      = $id
        Percent = $pct
        Display = $display
        BurstRemaining  = $burstRemaining
        WeeklyRemaining = $weeklyRemaining
        BurstResetText  = $burstResetText
        WeeklyResetText = $weeklyResetText
        DailyUsed = $dailyUsed
        DailyDate = $dailyDate
        AccountId = $accountId
        Detail  = $detail
        Tip     = $tip
        Reset   = $reset
        ResetAt = $resetAt
        MetricType = $metricType
        Value   = $value
        Unit    = $unit
        Window  = $window
        Cycle   = $cycle
        Used    = $used
        Limit   = $limit
        FetchedAt = $fetchedAt
        Error   = $err
    }
}

function Clear-FetchJobs {
    try { if ($script:Ui -and $script:Ui.Poll) { $script:Ui.Poll.Stop() } } catch { }
    if ($script:FetchJob) {
        foreach ($job in @($script:FetchJob.Jobs)) {
            try { $job.Ps.Stop() } catch { }
            try { $job.Ps.Dispose() } catch { }
        }
        $script:FetchJob = $null
    }
    $script:FetchRunning = $false
}

function Close-WorkerRunspace {
    Clear-FetchJobs
    if ($script:WorkerPool) {
        try { $script:WorkerPool.Close() } catch { }
        try { $script:WorkerPool.Dispose() } catch { }
        $script:WorkerPool = $null
    }
}

function Receive-BackgroundFetch {
    $job = $script:FetchJob
    if (-not $job) {
        try { if (-not $script:WakeEvent) { $script:Ui.Poll.Stop() } } catch { }
        $script:FetchRunning = $false
        return
    }
    if ($job.Generation -ne $script:FetchGeneration) { Clear-FetchJobs; return }
    $batch = @()
    $remaining = @()
    $hadTimeout = $false
    foreach ($workerJob in @($job.Jobs)) {
        $done = $false
        try { $done = [bool]$workerJob.Handle.IsCompleted } catch { $done = $false }
        if (-not $done) {
            if ((Get-Date) - $workerJob.StartedAt -gt [timespan]::FromMinutes(3)) {
                $hadTimeout = $true
                try { $workerJob.Ps.Stop() } catch { }
                foreach ($row in @($workerJob.Rows)) {
                    $batch += [pscustomobject]@{ Id = $row.Id; Error = 'timeout'; Percent = $null; Detail = $null; Tip = $null; Reset = $null; ResetAt = $null }
                }
                try { $workerJob.Ps.Dispose() } catch { }
            } else {
                $remaining += $workerJob
            }
            continue
        }
        $out = $null
        try {
            $iar = $workerJob.Handle
            try { if ($iar.PSObject -and $iar.PSObject.BaseObject) { $iar = $iar.PSObject.BaseObject } } catch { }
            $out = $workerJob.Ps.EndInvoke([System.IAsyncResult]$iar)
            if ($workerJob.Ps.HadErrors) {
                $err0 = $null
                try { $err0 = $workerJob.Ps.Streams.Error | Select-Object -First 1 } catch { }
                if ($err0) { Write-WidgetLog ("bg fetch error: {0}" -f $err0.ToString()) }
            }
        } catch {
            Write-WidgetLog ("bg fetch failed: {0}" -f $_.Exception.Message)
        } finally {
            try { $workerJob.Ps.Dispose() } catch { }
        }
        foreach ($item in @($out)) {
            $rowData = Convert-FetchRow $item
            if ($rowData.Id) { $batch += ,$rowData }
        }
    }
    if (@($batch).Count -gt 0) {
        try {
            Apply-FetchResults @($batch) -StillRunning:(@($remaining).Count -gt 0)
            Write-WidgetLog ("applied {0}" -f @($batch).Count)
        } catch {
            Write-WidgetLog ("apply $($_.Exception.Message)`n$($_.ScriptStackTrace)")
        }
    } elseif (@($remaining).Count -eq 0 -and $script:Ui -and -not $script:Ui.Form.IsDisposed) {
        $script:Ui.Stamp.Text = (T 'status.updated' @([datetime]::Now.ToString('HH:mm')))
    }
    if (@($remaining).Count -gt 0) {
        $job.Jobs = @($remaining)
        if ($script:Ui -and -not $script:Ui.Form.IsDisposed) { $script:Ui.Stamp.Text = (T 'status.refreshing') }
    } else {
        $script:FetchJob = $null
        $script:FetchRunning = $false
        try { if ($script:Ui -and $script:Ui.Poll -and -not $script:WakeEvent -and $script:BackoffUntil.Count -eq 0) { $script:Ui.Poll.Stop() } } catch { }
    }
    if ($hadTimeout -and $script:Ui -and -not $script:Ui.Form.IsDisposed) { $script:Ui.Stamp.Text = (T 'status.refreshTimeout') }
}

function Set-RowTip {
    param($Row, $Lines)
    if (-not $script:Ui.Tip -or -not $Row.Controls) { return }
    $text = ($Lines | Where-Object { $_ }) -join "`n"
    foreach ($c in $Row.Controls) {
        try { $script:Ui.Tip.SetToolTip($c, $text) } catch { }
    }
}

function Set-RowTrend {
    param($Row, $Series, [double]$UsagePercent)
    if (-not $Row -or -not $Row.Trend) { return }
    $items = @($Series)
    if ($items.Count -lt 2) { return }
    $points = @(New-SparklinePath $items $Row.Trend.Width $Row.Trend.Height 2 8)
    $url = $null
    try { $url = $Row.Trend.Tag.Url } catch { }
    $Row.Trend.Tag = @{ Url = $url; Points = $points; Argb = (Get-UsageColor $UsagePercent).ToArgb() }
    $Row.Trend.Invalidate()
}

function Export-UsageHistoryInteractive {
    try {
        $stamp = [datetime]::Now.ToString('yyyyMMdd-HHmmss')
        $target = Join-Path $script:WidgetDir ('ai-usage-{0}.csv' -f $stamp)
        if (-not (Export-UsageHistoryCsv -Path $target -SourcePath $script:HistoryPath)) {
            [System.Windows.Forms.MessageBox]::Show((T 'csv.failed'), (T 'csv.title'), 'OK', 'Warning') | Out-Null
            return
        }
        Write-WidgetLog ("csv export {0}" -f $target)
        [System.Windows.Forms.MessageBox]::Show(
            (T 'csv.exported' @([Environment]::NewLine, $target)),
            (T 'csv.title'), 'OK', 'Information') | Out-Null
    } catch {
        Write-WidgetLog ("csv export failed: $($_.Exception.Message)")
    }
}

function Select-UsageReportScope {
    param($Records, [string]$DefaultMonth)
    $months = @(Get-UsageHistoryMonths $Records)
    if ($months.Count -eq 0) { return $null }
    $ids = @($Records | ForEach-Object { [string]$_.Id } | Where-Object { $_ } | Sort-Object -Unique)
    $form = New-Object System.Windows.Forms.Form
    $form.Text = (T 'report.scopeTitle')
    $form.ClientSize = New-Object System.Drawing.Size ((Scale-Px 340), (Scale-Px 150))
    $form.StartPosition = 'CenterParent'
    $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $muted = (Get-WidgetColor 'Muted')
    [void](New-SettingLabel $form (T 'report.month') (Scale-Px 14) (Scale-Px 18) $muted)
    $monthCombo = New-SettingCombo $form $months (Scale-Px 110) (Scale-Px 14) (Scale-Px 200)
    $monthIndex = [array]::IndexOf($months, $DefaultMonth)
    if ($monthIndex -ge 0) { $monthCombo.SelectedIndex = $monthIndex }
    [void](New-SettingLabel $form (T 'report.account') (Scale-Px 14) (Scale-Px 54) $muted)
    $accountItems = @((T 'report.allAccounts')) + $ids
    $accountCombo = New-SettingCombo $form $accountItems (Scale-Px 110) (Scale-Px 50) (Scale-Px 200)
    $accountCombo.SelectedIndex = 0
    $btnOk = New-SettingButton $form (T 'report.export') (Scale-Px 140) (Scale-Px 100)
    $btnCancel = New-SettingButton $form (T 'settings.cancel') (Scale-Px 230) (Scale-Px 100)
    $result = $null
    $btnOk.Add_Click({
        $selectedAccount = if ($accountCombo.SelectedIndex -gt 0) { [string]$accountCombo.SelectedItem } else { '' }
        $result = @{ Month = [string]$monthCombo.SelectedItem; Id = $selectedAccount }
        $form.Close()
    })
    $btnCancel.Add_Click({ $form.Close() })
    $form.AcceptButton = $btnOk
    $form.CancelButton = $btnCancel
    [void]$form.ShowDialog($script:Ui.Form)
    $form.Dispose()
    return $result
}

# 月度报表导出：默认导出“最近有数据的月份”，没有历史时给出明确提示。
function Export-UsageReportInteractive {
    param([string]$Kind)
    try {
        $now = [datetime]::Now
        $records = @(Read-UsageHistory -Path $script:HistoryPath)
        if ($records.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show((T 'report.empty'), (T 'csv.title'), 'OK', 'Information') | Out-Null
            return
        }
        $months = @(Get-UsageHistoryMonths $records)
        $month = if ($months.Count -gt 0) { $months[0] } else { ConvertTo-UsageReportMonth -Value $null -Now $now }
        $scope = Select-UsageReportScope -Records $records -DefaultMonth $month
        if (-not $scope) { return }
        $month = [string]$scope.Month
        $accountId = [string]$scope.Id
        $rollup = @(Get-UsageHistoryDailyRollup -Records $records -Month $month -Now $now -Id $accountId)
        $summary = @(Get-UsageHistoryMonthlySummary -Records $records -Month $month -Now $now -Id $accountId)
        $inventory = Get-UsageHistoryInventory -Path $script:HistoryPath -MaxBytes $script:Config.historyMaxBytes

        $extension = 'csv'
        $content = $null
        switch ($Kind) {
            'markdown' {
                $extension = 'md'
                $content = ConvertTo-UsageReportMarkdown -Summary $summary -Rollup $rollup -Month $month -GeneratedAt $now -Inventory $inventory
            }
            'html' {
                $extension = 'html'
                $content = ConvertTo-UsageReportHtml -Summary $summary -Rollup $rollup -Month $month -GeneratedAt $now -Inventory $inventory
            }
            default {
                $content = ConvertTo-UsageReportCsv $rollup
            }
        }
        if (-not $content) {
            [System.Windows.Forms.MessageBox]::Show((T 'report.empty'), (T 'csv.title'), 'OK', 'Information') | Out-Null
            return
        }
        $target = Join-Path $script:WidgetDir (Get-UsageReportFileName -Month $month -Extension $extension)
        # CSV 带 BOM 让 Excel 直接认出中文；Markdown / HTML 不需要 BOM。
        [IO.File]::WriteAllText($target, $content, [Text.UTF8Encoding]::new(($extension -eq 'csv')))
        Write-WidgetLog ("report export {0} {1}" -f $extension, $target)
        [System.Windows.Forms.MessageBox]::Show(
            (T 'report.exported' @([Environment]::NewLine, $target)),
            (T 'csv.title'), 'OK', 'Information') | Out-Null
    } catch {
        Write-WidgetLog ("report export failed: $($_.Exception.Message)")
        try {
            [System.Windows.Forms.MessageBox]::Show((T 'report.failed'), (T 'csv.title'), 'OK', 'Warning') | Out-Null
        } catch { }
    }
}

# 多月对比导出：默认最近 3 个月，没有历史时同样只提示、不写文件。
function Export-UsageReportComparisonInteractive {
    param([string]$Kind, [int]$Months = 3)
    try {
        $now = [datetime]::Now
        $records = @(Read-UsageHistory -Path $script:HistoryPath)
        $keys = @(Get-UsageReportComparisonMonths -Records $records -Months $Months -Now $now)
        if ($records.Count -eq 0 -or $keys.Count -eq 0) {
            [System.Windows.Forms.MessageBox]::Show((T 'report.empty'), (T 'csv.title'), 'OK', 'Information') | Out-Null
            return
        }
        $comparison = @(Get-UsageHistoryMonthComparison -Records $records -Months $keys -Now $now)
        $extension = 'md'
        $content = $null
        switch ($Kind) {
            'html' {
                $extension = 'html'
                $content = ConvertTo-UsageReportComparisonHtml -Comparison $comparison -Months $keys -GeneratedAt $now
            }
            default {
                $content = ConvertTo-UsageReportComparisonMarkdown -Comparison $comparison -Months $keys -GeneratedAt $now
            }
        }
        if (-not $content) {
            [System.Windows.Forms.MessageBox]::Show((T 'report.empty'), (T 'csv.title'), 'OK', 'Information') | Out-Null
            return
        }
        $target = Join-Path $script:WidgetDir (Get-UsageReportComparisonFileName -Months $keys -Extension $extension)
        # 对比报表是给人看与传阅的，Markdown / HTML 都不加 BOM。
        [IO.File]::WriteAllText($target, $content, [Text.UTF8Encoding]::new($false))
        Write-WidgetLog ("report export comparison {0} {1}" -f $extension, $target)
        [System.Windows.Forms.MessageBox]::Show(
            (T 'report.exported' @([Environment]::NewLine, $target)),
            (T 'csv.title'), 'OK', 'Information') | Out-Null
    } catch {
        Write-WidgetLog ("report export failed: $($_.Exception.Message)")
        try {
            [System.Windows.Forms.MessageBox]::Show((T 'report.failed'), (T 'csv.title'), 'OK', 'Warning') | Out-Null
        } catch { }
    }
}
# 趋势图文案：语言包缺键时回落到内置英文，避免窗口标题出现 trend.title 这类键名。
function Get-UsageTrendLabels {
    $labels = @{
        Title = 'AI Usage Widget - Trend chart'
        Days  = 'Last {0} days'
        Empty = 'No history yet, nothing to chart'
        Note  = 'Each line is the last sample of each day'
        Close = 'Close'
    }
    if (Get-Command T -ErrorAction SilentlyContinue) {
        $labels.Title = (Use-WidgetTextFallback (T 'trend.title') 'trend.title' $labels.Title)
        $labels.Days = (Use-WidgetTextFallback (T 'trend.days') 'trend.days' $labels.Days)
        $labels.Empty = (Use-WidgetTextFallback (T 'trend.empty') 'trend.empty' $labels.Empty)
        $labels.Note = (Use-WidgetTextFallback (T 'trend.note') 'trend.note' $labels.Note)
        $labels.Close = (Use-WidgetTextFallback (T 'about.close') 'about.close' $labels.Close)
    }
    return $labels
}

# 趋势图窗口：只读展示，不写任何文件。demo 模式用合成序列，
# 所以 -Demo -TrendWindow 在没有凭证、没有历史时也能跑冒烟与截图。
function Show-WidgetTrend {
    param([int]$Days = 7)
    $labels = Get-UsageTrendLabels
    $muted = (Get-WidgetColor 'Muted')
    $dayOptions = @(7, 14, 30)
    $days = [int]$Days
    if ($dayOptions -notcontains $days) { $days = 7 }

    # 已经打开一个趋势图时只把它提到前面，不叠第二个窗口。
    if ($script:TrendForm -and -not $script:TrendForm.IsDisposed) {
        try { $script:TrendForm.Activate() } catch { }
        return
    }

    $specs = @()
    try { $specs = @(Get-ProviderRows) } catch { $specs = @() }
    $records = @()
    if (-not $script:DemoMode) {
        try { $records = @(Read-UsageHistory -Path $script:HistoryPath -Since ((Get-Date).AddDays(-30))) } catch { $records = @() }
    }

    $form = New-Object System.Windows.Forms.Form
    $form.Text = $labels.Title
    $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::Sizable
    $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
    $form.MaximizeBox = $false
    $form.MinimizeBox = $false
    $form.ShowInTaskbar = $false
    $form.ClientSize = New-Object System.Drawing.Size ((Scale-Px 720), (Scale-Px 396))
    $form.Font = New-Object System.Drawing.Font('Segoe UI', 9)
    Set-UiThemeColor $form 'BackColor' 'Background'
    Set-UiThemeColor $form 'ForeColor' 'Text'

    $pad = Scale-Px 18
    $dayIndex = [array]::IndexOf([object[]]$dayOptions, [object]$days)
    if ($dayIndex -lt 0) { $dayIndex = 0 }
    $combo = New-SettingCombo $form $pad (Scale-Px 14) (Scale-Px 138) @($dayOptions | ForEach-Object { $labels.Days -f $_ }) $dayIndex
    [void](New-SettingLabel $form $labels.Note (Scale-Px 172) (Scale-Px 18) $muted)

    $chart = New-Object System.Windows.Forms.Panel
    $chart.Location = New-Object System.Drawing.Point $pad, (Scale-Px 48)
    $chart.Size = New-Object System.Drawing.Size (($form.ClientSize.Width - 2 * $pad), ($form.ClientSize.Height - (Scale-Px 48) - (Scale-Px 76)))
    $chart.Anchor = [System.Windows.Forms.AnchorStyles]::Top -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right -bor [System.Windows.Forms.AnchorStyles]::Bottom
    Set-UiColor $chart 'BackColor' ((Get-WidgetColor 'Field').ToArgb())
    $chart.Parent = $form

    $legend = New-SettingLabel $form '' $pad ($form.ClientSize.Height - (Scale-Px 62)) $muted
    $legend.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Left -bor [System.Windows.Forms.AnchorStyles]::Right
    $legend.MaximumSize = New-Object System.Drawing.Size (($form.ClientSize.Width - 2 * $pad - (Scale-Px 100)), 0)
    $legend.AutoEllipsis = $true

    $btnClose = New-SettingButton $form $labels.Close 0 0
    $btnClose.Anchor = [System.Windows.Forms.AnchorStyles]::Bottom -bor [System.Windows.Forms.AnchorStyles]::Right
    $btnClose.Location = New-Object System.Drawing.Point (($form.ClientSize.Width - $pad - $btnClose.Width), ($form.ClientSize.Height - (Scale-Px 42)))
    $btnClose.Add_Click({ if ($script:TrendForm) { $script:TrendForm.Close() } })
    $form.CancelButton = $btnClose

    $script:TrendUi = @{
        Form    = $form
        Chart   = $chart
        Legend  = $legend
        Combo   = $combo
        Labels  = $labels
        Specs   = $specs
        Records = $records
        Days    = $days
        # 窗口是非模态的，事件处理器在函数返回后才触发，看不到本地变量，
        # 所以下拉框选项与重建回调都要挂到 $script:TrendUi 上。
        DayOptions = $dayOptions
        Model   = @()
        Gutter  = @{ Left = (Scale-Px 36); Top = (Scale-Px 12); Right = (Scale-Px 12); Bottom = (Scale-Px 24) }
    }

    # 重建绘图模型：天数变化、窗口尺寸变化与数据变化都走这里。
    $rebuild = {
        $ui = $script:TrendUi
        if (-not $ui) { return }
        $days = [int]$ui.Days
        $startDay = ([datetime]::Now.Date).AddDays(-($days - 1))
        $entries = @()
        foreach ($spec in @($ui.Specs)) {
            $series = @()
            try {
                if ($script:DemoMode) { $series = @(New-UsageTrendDemoSeries -EndPct ([double]$spec.Percent) -Days $days) }
                else { $series = @(Get-UsageHistoryDaySeries -Records $ui.Records -Id $spec.Id -Days $days -Kind $spec.Kind) }
            } catch { $series = @() }
            if (@($series).Count -lt 1) { continue }
            $entries += @{ Id = $spec.Id; Name = $spec.Name; Series = $series }
        }
        $gutter = $ui.Gutter
        $plotW = [Math]::Max(0, $ui.Chart.ClientSize.Width - $gutter.Left - $gutter.Right)
        $plotH = [Math]::Max(0, $ui.Chart.ClientSize.Height - $gutter.Top - $gutter.Bottom)
        $model = @(Get-UsageTrendChartModel -Entries $entries -StartDay $startDay -Days $days -Width $plotW -Height $plotH -Pad 0)
        $ui.Model = $model
        $ui.Chart.Tag = @{ Days = $days; StartDay = $startDay; Model = $model }
        Write-WidgetLog ('trend rebuilt days={0} series={1} demo={2}' -f $days, @($model).Count, $script:DemoMode)
        $parts = @()
        foreach ($item in $model) {
            $value = '-'
            if (Test-FiniteNumber $item.Latest) { $value = (Get-UsageReportNumber $item.Latest) }
            $parts += ('{0} {1}%' -f $item.Name, $value)
        }
        $ui.Legend.Text = ($parts -join '   ·   ')
        $ui.Chart.Invalidate()
    }

    # 折线画在 Panel 上：坐标已经按 0 - 100 换算好，这里只补边距、坐标轴与颜色。
    $paintChart = {
        param($sender, $e)
        $ui = $script:TrendUi
        $tag = $sender.Tag
        if (-not $ui -or -not $tag) { return }
        $gridPen = $null
        $mutedBrush = $null
        try {
            $g = $e.Graphics
            $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
            $gutter = $ui.Gutter
            $font = $sender.Font
            $gridPen = New-Object System.Drawing.Pen ((Get-WidgetColor 'Track')), 1
            $mutedBrush = New-Object System.Drawing.SolidBrush ((Get-WidgetColor 'Muted'))
            $left = [float]$gutter.Left
            $top = [float]$gutter.Top
            $plotW = [float][Math]::Max(0, $sender.ClientSize.Width - $gutter.Left - $gutter.Right)
            $plotH = [float][Math]::Max(0, $sender.ClientSize.Height - $gutter.Top - $gutter.Bottom)
            if ($plotW -le 1 -or $plotH -le 1) { return }

            $range = Get-UsageTrendChartRange
            foreach ($tick in @(Get-UsageTrendChartTicks -Min $range.Min -Max $range.Max)) {
                $ratio = ($tick - $range.Min) / ($range.Max - $range.Min)
                $y = $top + $plotH * (1.0 - $ratio)
                $g.DrawLine($gridPen, $left, $y, ($left + $plotW), $y)
                $text = [string][int]$tick
                $size = $g.MeasureString($text, $font)
                $g.DrawString($text, $font, $mutedBrush, ($left - 4 - $size.Width), ($y - $size.Height / 2))
            }
            foreach ($day in @(Get-UsageTrendChartDayLabels -StartDay $tag.StartDay -Days $tag.Days)) {
                $x = $left + $plotW * $day.Offset / ($tag.Days - 1)
                $text = ([datetime]$day.Day).ToString('MM-dd')
                $size = $g.MeasureString($text, $font)
                # 首尾日期居中会顶出面板，夹回面板内，避免最后一个日期被裁掉半截。
                $textX = $x - $size.Width / 2
                $textX = [Math]::Max([float]0, [Math]::Min($textX, [float]($sender.ClientSize.Width - $size.Width)))
                $g.DrawString($text, $font, $mutedBrush, $textX, ($top + $plotH + 2))
            }

            $model = @($tag.Model)
            if ($model.Count -eq 0) {
                $text = [string]$ui.Labels.Empty
                $size = $g.MeasureString($text, $font)
                $g.DrawString($text, $font, $mutedBrush, ($left + ($plotW - $size.Width) / 2), ($top + ($plotH - $size.Height) / 2))
                return
            }
            foreach ($item in $model) {
                $points = @($item.Points)
                if ($points.Count -lt 1) { continue }
                $color = (Get-UsageColor ([double]$item.Latest))
                if ($points.Count -eq 1) {
                    $dot = New-Object System.Drawing.SolidBrush $color
                    $g.FillEllipse($dot, ($left + [float]$points[0].X - 2), ($top + [float]$points[0].Y - 2), 4, 4)
                    $dot.Dispose()
                    continue
                }
                $pts = New-Object 'System.Drawing.PointF[]' $points.Count
                for ($i = 0; $i -lt $points.Count; $i++) {
                    $pts[$i] = [System.Drawing.PointF]::new(($left + [float]$points[$i].X), ($top + [float]$points[$i].Y))
                }
                $pen = New-Object System.Drawing.Pen $color, 1.8
                $g.DrawLines($pen, $pts)
                $pen.Dispose()
            }
        } catch { } finally {
            if ($gridPen) { $gridPen.Dispose() }
            if ($mutedBrush) { $mutedBrush.Dispose() }
        }
    }

    $chart.Add_Paint($paintChart)
    # 拉伸窗口时坐标要按新的面板尺寸重算，否则折线还留在旧几何上。
    $chart.Add_Resize({
        $ui = $script:TrendUi
        if ($ui -and $ui.Rebuild) { & $ui.Rebuild }
    })
    $combo.Add_SelectedIndexChanged({
        $ui = $script:TrendUi
        if (-not $ui) { return }
        $options = @($ui.DayOptions)
        $index = [int]$ui.Combo.SelectedIndex
        if ($index -lt 0 -or $index -ge $options.Count) { return }
        $ui.Days = [int]$options[$index]
        $script:TrendDays = [int]$options[$index]
        & $ui.Rebuild
    })
    $form.Add_FormClosed({
        $script:TrendForm = $null
        $script:TrendUi = $null
    })

    $script:TrendUi.Rebuild = $rebuild
    & $rebuild
    $script:TrendForm = $form
    $form.Show()
    Write-WidgetLog ('trend window shown days={0} series={1} demo={2}' -f $days, @($script:TrendUi.Model).Count, $script:DemoMode)
    if ($script:DemoMode) {
        Write-WidgetLog ('trend demo series days={0} series={1} synthetic=true' -f $days, @($script:TrendUi.Model).Count)
    }
}
function Write-UsageHistory {
    param(
        [string]$Id,
        [double]$Percent,
        [string]$Provider,
        [string]$AccountId,
        [string]$MetricType = 'percent',
        $Value,
        [string]$Unit,
        [string]$Window,
        [string]$Cycle,
        [string]$ResetAt,
        $Used,
        $Limit,
        [string]$SampleState = 'changed'
    )
    try {
        if ($script:DemoMode) { return }
        $retentionDays = if ($script:Config) { [int]$script:Config.historyRetentionDays } else { 90 }
        $maxBytes = if ($script:Config) { [long]$script:Config.historyMaxBytes } else { 10485760 }
        [void](Write-UsageHistoryRecord -Path $script:HistoryPath -Id $Id -Provider $Provider -AccountId $AccountId `
            -MetricType $MetricType -Percent $Percent -Value $Value -Unit $Unit -Window $Window -Cycle $Cycle `
            -ResetAt $ResetAt -Used $Used -Limit $Limit -SampleState $SampleState `
            -RetentionDays $retentionDays -MaxBytes $maxBytes)
    } catch {
        Write-WidgetLog ('history write failed: ' + $_.Exception.Message)
    }
}

function Send-UsageResetAlert {
    param($Row)
    if ($script:DemoMode) { return }
    if (Test-QuietHours $script:Config) { return }
    if (-not $Row -or $Row.Kind -eq 'deepseek') { return }
    $msg = T 'alert.reset' @($Row.Name)
    Write-WidgetLog ("reset-alert {0}" -f $Row.Id)
    try {
        $script:Ui.Tray.ShowBalloonTip(6000, (T 'alert.title'), $msg, [System.Windows.Forms.ToolTipIcon]::Info)
    } catch { }
}

function Send-UsageAlert {
    param($Row, [string]$Id, [double]$Percent)
    if ($script:DemoMode) { return }
    if (Test-QuietHours $script:Config) { return }
    $usagePercent = Convert-DisplayPercentToUsagePercent $Percent $Row.Kind
    $level = 0
    foreach ($threshold in @(Resolve-AlertThresholds $script:Config $Row.Kind | Sort-Object)) {
        if ($usagePercent -ge $threshold) { $level = $threshold }
    }
    $prev = 0
    if ($script:Alerted.ContainsKey($Id)) { $prev = $script:Alerted[$Id] }
    if ($level -gt $prev) {
        $script:Alerted[$Id] = $level
        $msg = T 'alert.body' @($Row.Name, (Format-PercentText $usagePercent))
        Write-WidgetLog ("alert {0}: {1}" -f $Id, $msg)
        try {
            $script:Ui.Tray.ShowBalloonTip(6000, (T 'alert.title'), $msg, [System.Windows.Forms.ToolTipIcon]::Warning)
        } catch { }
    } elseif ($level -eq 0 -and $prev -gt 0) {
        $script:Alerted[$Id] = 0
    }
}

# 每日汇总：到点后每天最多弹一次气泡；日期写进 ai-state.json，重启后不会重复提醒。
function Send-DailySummaryIfDue {
    if ($script:DemoMode) { return }
    $now = Get-Date
    $last = [string]::Empty
    try { if ($script:State.lastSummaryDate) { $last = [string]$script:State.lastSummaryDate } } catch { }
    $due = $false
    try { $due = Test-DailySummaryDue -Config $script:Config -Now $now -LastDate $last } catch { return }
    if (-not $due) { return }
    $parts = @()
    foreach ($row in @($script:Ui.Rows)) {
        if ($row.Pct -and $row.Pct.Text -and $row.Pct.Text -ne '--%') {
            $parts += ('{0} {1}' -f $row.Name, $row.Pct.Text)
        }
    }
    if ($parts.Count -eq 0) { return }
    $script:State.lastSummaryDate = $now.ToString('yyyy-MM-dd')
    Save-State $null
    Write-WidgetLog ('daily summary sent: {0} rows' -f $parts.Count)
    $body = T 'alert.summaryBody' @($now.ToString('HH:mm'), $parts.Count, ($parts -join ', '))
    try {
        $script:Ui.Tray.ShowBalloonTip(8000, (T 'alert.summaryTitle'), $body, [System.Windows.Forms.ToolTipIcon]::Info)
    } catch { }
}

function Apply-FetchResults {
    param($Results, [switch]$StillRunning)
    $ui = $script:Ui
    if (-not $ui -or $ui.Form.IsDisposed) { return }

    $requestEvents = @(Get-ModelRequestEvents -Path $script:RequestEventsPath -Limit 5000)
    $historyRecords = @()
    $wantTrend = $true
    $showForecast = $true
    $trendDays = 7
    $historySampleMinutes = 15
    try {
        if ($script:Config) {
            $wantTrend = [bool]$script:Config.showTrend
            $showForecast = [bool]$script:Config.showForecast
            $trendDays = [int]$script:Config.trendDays
            $historySampleMinutes = [int]$script:Config.historySampleMinutes
        }
    } catch { }
    $historySince = (Get-Date).AddDays(-[Math]::Max(1, $trendDays))
    $historyRecords = @(Read-UsageHistory -Path $script:HistoryPath -Since $historySince)
    $historyLatest = @{}
    foreach ($record in $historyRecords) {
        if (-not $record -or -not $record.Id) { continue }
        $id = [string]$record.Id
        if (-not $historyLatest.ContainsKey($id) -or [datetime]$record.Ts -ge [datetime]$historyLatest[$id].Ts) {
            $historyLatest[$id] = $record
        }
    }
    $cacheDirty = $false
    foreach ($r in @($Results)) {
        if (-not $r -or -not $r.Id) { continue }
        $row = @($ui.Rows | Where-Object { $_.Id -eq $r.Id })[0]
        if (-not $row) { continue }
        if ($r.Error) {
            $nextRetry = Register-ProviderFailure $r.Id $r.Error
            $safeError = Convert-SafeLogText ([string]$r.Error) 240
            Write-WidgetLog ("error {0}: {1}" -f $r.Id, $safeError)
            $state = if ($script:RowState.ContainsKey($r.Id)) { $script:RowState[$r.Id] } else { $null }
            $cached = if (-not $script:DemoMode -and $script:LastRowCache -and $script:LastRowCache.ContainsKey($r.Id)) { $script:LastRowCache[$r.Id] } else { $null }
            if ($cached -and $row.Pct -and ($row.Pct.Text -eq '--' -or $row.Pct.Text -eq '--%')) {
                try { Set-RowUsage $row ([double]$cached.percent) ([string]$cached.detail) ([string]$cached.display) -BurstRemaining $cached.burstRemaining -WeeklyRemaining $cached.weeklyRemaining -BurstResetText ([string]$cached.burstResetText) -WeeklyResetText ([string]$cached.weeklyResetText) | Out-Null } catch { }
            }
            $lastSuccessAt = $null
            if ($state -and $state.LastSuccessAt) { $lastSuccessAt = [datetime]$state.LastSuccessAt }
            elseif ($cached -and $cached.cachedAt) { try { $lastSuccessAt = [datetime]::Parse([string]$cached.cachedAt) } catch { } }
            $lastSuccessText = if ($lastSuccessAt) { T 'row.stale' @((Format-CacheStamp $lastSuccessAt)) } else { $null }
            $cat = Get-FetchFailureCategory -Message $safeError
            $isEarlyRetry = (-not $lastSuccessAt) -and ($cat -in @('network', 'timeout')) -and (([datetime]::UtcNow - $script:WidgetStartedAt).TotalSeconds -lt 45) -and ([int]$script:FailCount[$r.Id] -le 2)
            if ($isEarlyRetry) {
                Set-RowError $row (T 'row.waitingNetwork') -Soft
            } else {
                $errorText = Format-FetchError $safeError
                if ($lastSuccessText) { $errorText += (' · ' + $lastSuccessText) }
                Set-RowError $row $errorText -KeepHeaderReset:($null -ne $cached)
            }
            Set-RowTip $row @((T 'tip.errorTitle' @($row.Name)), (Format-FetchError $safeError -Detail), $lastSuccessText, (T 'row.nextRetry' @($nextRetry.ToLocalTime().ToString('HH:mm'))))
            $script:RowState[$r.Id] = @{ LastSuccessAt = $lastSuccessAt; LastText = $(if ($state) { $state.LastText } elseif ($cached) { Format-RowValueText -Display ([string]$cached.display) -Percent ([double]$cached.percent) } else { $null }); NextRetry = $nextRetry }
        } else {
            try {
                $pct = Assert-UsagePercent $r.Percent 'provider result percent'
            } catch {
                $nextRetry = Register-ProviderFailure $r.Id $_
                $safeError = Convert-SafeLogText $_.Exception.Message
                Write-WidgetLog ("error {0}: {1}" -f $r.Id, $safeError)
                $state = if ($script:RowState.ContainsKey($r.Id)) { $script:RowState[$r.Id] } else { $null }
                $lastSuccessText = if ($state -and $state.LastSuccessAt) { T 'row.stale' @($state.LastSuccessAt.ToString('HH:mm')) } else { $null }
                $errorText = Format-FetchError $safeError
                if ($lastSuccessText) { $errorText += (' · ' + $lastSuccessText) }
                Set-RowError $row $errorText
                Set-RowTip $row @((T 'tip.errorTitle' @($row.Name)), (Format-FetchError $safeError -Detail), $lastSuccessText, (T 'row.nextRetry' @($nextRetry.ToLocalTime().ToString('HH:mm'))))
                continue
            }
            Register-ProviderSuccess $r.Id
            $recentRequest = Get-RecentRequestLabel $row $requestEvents
            $rowDetail = [string]$r.Detail
            $dailyTip = $null
            if ($row.Kind -eq 'workbuddy') {
                $rowDetail = Get-DailyUsageText -Result $r -Records $historyRecords
                $dailyTip = (T 'daily.officialTip')
            } elseif ($row.Kind -eq 'deepseek') {
                $dailyTip = (T 'deepseek.officialTip')
            }
            if ($recentRequest) { $rowDetail = @($rowDetail, $recentRequest) -join ' · ' }
            Set-RowUsage $row $pct $rowDetail $r.Display -BurstRemaining $r.BurstRemaining -WeeklyRemaining $r.WeeklyRemaining -BurstResetText $r.BurstResetText -WeeklyResetText $r.WeeklyResetText
            $script:RowState[$r.Id] = @{
                LastSuccessAt = Get-Date
                LastText = (Format-RowValueText -Display $r.Display -Percent $pct)
                NextRetry = $null
            }
            if (-not $script:DemoMode) {
                $script:LastRowCache[$r.Id] = @{
                    percent         = [double]$pct
                    display         = [string]$r.Display
                    burstRemaining  = $r.BurstRemaining
                    weeklyRemaining = $r.WeeklyRemaining
                    burstResetText  = [string]$r.BurstResetText
                    weeklyResetText = [string]$r.WeeklyResetText
                    detail          = [string]$rowDetail
                    cachedAt        = (Get-Date).ToString('o')
                }
                $cacheDirty = $true
            }
            $script:LastOkAt = Get-Date

            $usageNow = Convert-DisplayPercentToUsagePercent $pct $row.Kind
            $metricType = if ($r.MetricType) { [string]$r.MetricType } elseif ($row.Kind -eq 'deepseek') { 'balance' } else { 'percent' }
            $forecastLine = $null
            $series = @()
            if ($historyRecords.Count -gt 0 -and $metricType -eq 'percent') {
                $series = @(Get-UsageHistoryDaySeries -Records $historyRecords -Id $r.Id -Days $trendDays -Kind $row.Kind -ResetAt ([string]$r.ResetAt))
                if ($wantTrend) { Set-RowTrend $row $series $usageNow }
                if ($showForecast) {
                    $forecastSince = (Get-Date).AddDays(-[Math]::Max(1, $trendDays))
                    $forecastSeries = @(Get-UsageHistorySampleSeries -Records $historyRecords -Id $r.Id -Since $forecastSince -Kind $row.Kind -ResetAt ([string]$r.ResetAt))
                    $forecastLine = Format-ForecastText (Get-UsageForecast -Series $forecastSeries -CurrentPercent $usageNow -ResetAt $r.ResetAt)
                }
            }

            $delta = $null
            if ($script:LastPct.ContainsKey($r.Id)) { $delta = $pct - [double]$script:LastPct[$r.Id] }
            $script:LastPct[$r.Id] = $pct
            if ($script:LastUsagePct.ContainsKey($r.Id) -and -not $r.Display) {
                if (Test-UsageResetTransition $script:LastUsagePct[$r.Id] $usageNow) {
                    Send-UsageResetAlert $row
                }
            }
            $script:LastUsagePct[$r.Id] = $usageNow

            $upd = T 'status.updated' @([datetime]::Now.ToString('HH:mm'))
            if ($null -ne $delta -and [Math]::Abs($delta) -ge 0.05) {
                $sign = if ($delta -gt 0) { '+' } else { '' }
                $upd += T 'status.delta' @($sign, $delta)
            }
            Set-RowTip $row @(
                (T 'tip.rowTitle' @($row.Name, (Format-RowValueText -Display $r.Display -Percent $pct))),
                [string]$r.Detail,
                $rowDetail,
                $dailyTip,
                $recentRequest,
                $forecastLine,
                $(if ($row.Kind -in @('codex', 'gemini') -and $r.Tip) { [string]$r.Tip } elseif ($r.Reset) { T 'tip.resetAt' @([string]$r.Reset) }),
                $upd,
                (T 'tip.openUsage')
            )

            $latest = if ($historyLatest.ContainsKey($r.Id)) { $historyLatest[$r.Id] } else { $null }
            $changed = $false
            if ($metricType -eq 'percent') {
                $changed = $null -eq $latest -or $null -eq $latest.Pct -or [Math]::Abs($usageNow - [double]$latest.Pct) -ge 0.05
            } else {
                $changed = $null -eq $latest -or $null -eq $latest.Value -or [Math]::Abs([double]$r.Value - [double]$latest.Value) -ge 0.000001
            }
            $scheduled = $null -eq $latest -or ((Get-Date) - [datetime]$latest.Ts).TotalMinutes -ge $historySampleMinutes
            if ($changed -or $scheduled) {
                $accountId = ''
                try { $accountId = [string]$row.Auth.AccountId } catch { }
                if ($r.AccountId) { $accountId = [string]$r.AccountId }
                Write-UsageHistory -Id $r.Id -Percent $(if ($metricType -eq 'percent') { $usageNow } else { 0.0 }) `
                    -Provider $row.Kind -AccountId $accountId -MetricType $metricType -Value $r.Value `
                    -Unit $r.Unit -Window $r.Window -Cycle $(if ($r.Cycle) { $r.Cycle } else { $r.ResetAt }) -ResetAt $r.ResetAt `
                    -Used $r.Used -Limit $r.Limit -SampleState $(if ($changed) { 'changed' } else { 'scheduled' })
            }
            Send-UsageAlert $row $r.Id $pct
        }
    }
    if ($cacheDirty -and -not $script:DemoMode) { Save-LastRowCache }
    if (-not $StillRunning) { Send-DailySummaryIfDue }
    if ($StillRunning) {
        $ui.Stamp.Text = (T 'status.refreshing')
    } else {
        $ui.Stamp.Text = (T 'status.updated' @([datetime]::Now.ToString('HH:mm')))
    }
    $tipParts = @()
    foreach ($row in $ui.Rows) {
        if ($row.Pct -and $row.Pct.Text -and $row.Pct.Text -ne '--%') {
            $tipParts += ('{0} {1}' -f $row.Name, $row.Pct.Text)
        }
    }
    if ($tipParts.Count -gt 0) {
        $tip = $tipParts -join '  '
        if ($tip.Length -gt 63) { $tip = $tip.Substring(0, 63) }
        $ui.Tray.Text = $tip
    } elseif (-not $StillRunning) {
        $ui.Tray.Text = (T 'error.readFailed')
    }
}

if ($Install) { Install-Widget; return }
if ($Uninstall) { Uninstall-Widget; return }
if ($AddAccount) { Add-CurrentAccount; return }
if ($AddGrokAccount) { Add-CurrentGrokAccount; return }
if ($AddGeminiAccount) { Add-CurrentGeminiAccount; return }
if ($AddKimiAccount) { Add-CurrentKimiAccount; return }
if ($AddClaudeAccount) { Add-CurrentClaudeAccount; return }
if ($AddCommandCodeAccount) { Add-CurrentCommandCodeAccount; return }
if ($AddCursorAccount) { Add-CurrentCursorAccount; return }
if ($AddGlmAccount) { Add-CurrentZaiAccount; return }
if ($AddCopilotAccount) { Add-CurrentCopilotAccount; return }
if ($ConnectWorkBuddy) { if (-not $script:DemoMode) { [void](Show-WorkBuddyLoginDialog) }; return }
if ($MigrateSecrets) { Migrate-ProjectSnapshots; return }

try {
    Write-WidgetLog ('starting widget v{0}{1}' -f $script:AppVersion, $(if ($script:DemoMode) { ' (demo mode)' } else { '' }))
    Write-WidgetLog ('config interval={0}s language={1} trend={2} forecast={3}' -f $script:Config.intervalSeconds, $script:Config.language, $script:Config.showTrend, $script:Config.showForecast)
    Write-WidgetLog ('strings language={0} keys={1}' -f $script:Language, @($script:WidgetStrings.Keys).Count)
    Ensure-SingleInstance
    if (-not $script:DemoMode) {
        try { Remove-LegacyStartupShortcuts } catch { }
        if (-not (Test-Path -LiteralPath $script:ExeLauncherPath) -and -not (Test-Path -LiteralPath $script:VbsPath)) { try { Write-LauncherVbs } catch { } }
    }
    New-WidgetForm
} catch {
    Write-WidgetLog ("fatal $($_.Exception.Message)")
    throw
}
