# ChatGPT / Codex OAuth login & local Codex sync dialog.
# Supports browser OAuth PKCE (with copy-link for incognito second account) and syncing ~/.codex/auth.json.

function ConvertTo-Base64Url {
    param([Parameter(Mandatory)][byte[]]$Bytes)
    return ([Convert]::ToBase64String($Bytes).TrimEnd('=').Replace('+', '-').Replace('/', '_'))
}

function New-CodexOAuthPkce {
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        $vBytes = New-Object byte[] 32
        $rng.GetBytes($vBytes)
        $verifier = ConvertTo-Base64Url -Bytes $vBytes

        $sBytes = New-Object byte[] 24
        $rng.GetBytes($sBytes)
        $state = ConvertTo-Base64Url -Bytes $sBytes
    } finally {
        $rng.Dispose()
    }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $hash = $sha.ComputeHash([Text.Encoding]::ASCII.GetBytes($verifier))
        $challenge = ConvertTo-Base64Url -Bytes $hash
    } finally {
        $sha.Dispose()
    }
    return [pscustomobject]@{
        CodeVerifier  = $verifier
        CodeChallenge = $challenge
        State         = $state
    }
}

function Build-CodexAuthorizeUrl {
    param(
        [Parameter(Mandatory)][string]$ClientId,
        [Parameter(Mandatory)][string]$RedirectUri,
        [Parameter(Mandatory)][string]$CodeChallenge,
        [Parameter(Mandatory)][string]$State
    )
    $pairs = @(
        @('response_type', 'code'),
        @('client_id', $ClientId),
        @('redirect_uri', $RedirectUri),
        @('scope', 'openid profile email offline_access'),
        @('code_challenge', $CodeChallenge),
        @('code_challenge_method', 'S256'),
        @('state', $State),
        @('id_token_add_organizations', 'true'),
        @('codex_cli_simplified_flow', 'true'),
        @('originator', 'codex_cli_rs')
    )
    $qs = ($pairs | ForEach-Object { '{0}={1}' -f $_[0], [uri]::EscapeDataString($_[1]) }) -join '&'
    return ('https://auth.openai.com/oauth/authorize?' + $qs)
}

function Get-CodexIdTokenClaims {
    param([string]$IdToken)
    if (-not $IdToken) { return $null }
    try {
        $parts = $IdToken.Split('.')
        if ($parts.Count -lt 2) { return $null }
        $payload = $parts[1].Replace('-', '+').Replace('_', '/')
        $payload += '=' * ((4 - $payload.Length % 4) % 4)
        $json = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($payload))
        return ($json | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        return $null
    }
}

function Complete-CodexOAuthCodeExchange {
    param(
        [Parameter(Mandatory)][string]$Code,
        [Parameter(Mandatory)][string]$RedirectUri,
        [Parameter(Mandatory)][string]$ClientId,
        [Parameter(Mandatory)][string]$CodeVerifier,
        [Parameter(Mandatory)][string]$TokenUrl,
        [string]$SnapshotRoot,
        [string]$Language = 'en-US'
    )
    $isEn = ($Language -eq 'en-US')
    Add-Type -AssemblyName System.Net.Http
    $handler = New-Object System.Net.Http.HttpClientHandler
    $handler.UseProxy = $true
    $handler.AllowAutoRedirect = $true
    $client = New-Object System.Net.Http.HttpClient($handler)
    $client.Timeout = [TimeSpan]::FromSeconds(25)
    $resp = $null
    try {
        $kv = @(
            ('grant_type=' + [uri]::EscapeDataString('authorization_code')),
            ('code=' + [uri]::EscapeDataString($Code)),
            ('redirect_uri=' + [uri]::EscapeDataString($RedirectUri)),
            ('client_id=' + [uri]::EscapeDataString($ClientId)),
            ('code_verifier=' + [uri]::EscapeDataString($CodeVerifier))
        ) -join '&'
        $content = New-Object System.Net.Http.StringContent($kv, [Text.Encoding]::UTF8, 'application/x-www-form-urlencoded')
        $resp = $client.PostAsync($TokenUrl, $content).GetAwaiter().GetResult()
        $text = $resp.Content.ReadAsStringAsync().GetAwaiter().GetResult()
        $statusCode = [int]$resp.StatusCode
        if ($statusCode -lt 200 -or $statusCode -ge 300) {
            throw $(if ($isEn) { "Token exchange failed (HTTP $statusCode)" } else { "令牌交换失败 (HTTP $statusCode)" })
        }
        $data = $text | ConvertFrom-Json -ErrorAction Stop
    } finally {
        if ($resp) { $resp.Dispose() }
        $client.Dispose()
        $handler.Dispose()
    }

    if (-not $data.access_token -or -not $data.refresh_token) {
        throw $(if ($isEn) { 'Missing required OAuth tokens. Please try again.' } else { '登录返回缺少必要令牌，请重试' })
    }
    $claims = Get-CodexIdTokenClaims ([string]$data.id_token)
    $accountId = ''
    $email = ''
    $displayName = ''
    if ($claims) {
        if ($claims.email) { $email = [string]$claims.email }
        if ($claims.name) { $displayName = [string]$claims.name }
        $openaiAuth = $claims.'https://api.openai.com/auth'
        if ($openaiAuth -and $openaiAuth.chatgpt_account_id) {
            $accountId = [string]$openaiAuth.chatgpt_account_id
        } elseif ($claims.sub) {
            $accountId = [string]$claims.sub
        }
    }
    if (-not $accountId) {
        throw $(if ($isEn) { 'Unable to identify ChatGPT account ID. Please try again.' } else { '无法识别该 ChatGPT 账号 ID，请重试' })
    }

    $raw = [ordered]@{
        auth_mode      = 'chatgpt'
        OPENAI_API_KEY = $null
        tokens         = [ordered]@{
            id_token      = [string]$data.id_token
            access_token  = [string]$data.access_token
            refresh_token = [string]$data.refresh_token
            account_id    = [string]$accountId
        }
        last_refresh   = (Get-Date).ToUniversalTime().ToString('o')
    }
    [void](Write-SecureSnapshot -Provider 'codex' -AccountId $accountId -Value $raw -Root $SnapshotRoot)
    $fp = Get-AccountFingerprint -AccountId $accountId -Prefix 'acct'
    $rowId = if ($fp) { "codex-$fp" } else { 'codex-unknown' }
    return [pscustomobject]@{
        AccountId   = $accountId
        Email       = $email
        DisplayName = $displayName
        RowId       = $rowId
    }
}

function Show-CodexLoginDialog {
    param($Owner)
    $redirectUri = 'http://localhost:1455/auth/callback'
    $listenerPrefix = 'http://localhost:1455/auth/callback/'
    $clientId = if ($script:CodexOAuthClientId) { [string]$script:CodexOAuthClientId } else { 'app_EMoamEEZ73f0CkXaXp7hrann' }
    $tokenUrl = if ($script:CodexTokenUrl) { [string]$script:CodexTokenUrl } else { 'https://auth.openai.com/oauth/token' }

    $pkce = New-CodexOAuthPkce
    $authUrl = Build-CodexAuthorizeUrl -ClientId $clientId -RedirectUri $redirectUri -CodeChallenge $pkce.CodeChallenge -State $pkce.State

    $isDark = ((ConvertTo-WidgetTheme $script:Config.theme) -eq 'dark')
    $textC = Get-WidgetColor 'Text'
    $mutedC = Get-WidgetColor 'Muted'
    $borderC = Get-WidgetColor 'CardBorder'
    $accentC = Get-WidgetColor 'Accent'
    $uiFont = New-UiFont 'Microsoft YaHei UI' 9.0
    $smallFont = New-UiFont 'Microsoft YaHei UI' 8.0

    $form = New-Object System.Windows.Forms.Form
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $form.Text = (T 'codex.loginTitle')
    $form.ClientSize = New-Object System.Drawing.Size (Scale-Px 470), (Scale-Px 246)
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

    $lblStatus = New-Object System.Windows.Forms.Label
    $lblStatus.SetBounds((Scale-Px 18), (Scale-Px 16), (Scale-Px 434), (Scale-Px 46))
    $lblStatus.Font = $uiFont
    $lblStatus.ForeColor = $textC
    $lblStatus.Text = (T 'codex.loginOpening')
    $form.Controls.Add($lblStatus)

    $lblNote = New-Object System.Windows.Forms.Label
    $lblNote.SetBounds((Scale-Px 18), (Scale-Px 68), (Scale-Px 434), (Scale-Px 46))
    $lblNote.Font = $smallFont
    $lblNote.ForeColor = $mutedC
    $lblNote.Text = (T 'codex.loginNote')
    $form.Controls.Add($lblNote)

    $lblResult = New-Object System.Windows.Forms.Label
    $lblResult.SetBounds((Scale-Px 18), (Scale-Px 120), (Scale-Px 434), (Scale-Px 26))
    $lblResult.Font = $smallFont
    $lblResult.ForeColor = $mutedC
    $lblResult.Text = ''
    $form.Controls.Add($lblResult)

    $mkBtn = {
        param([string]$Txt, [int]$X, [int]$Y, [int]$W, [bool]$Primary = $false)
        $b = New-Object System.Windows.Forms.Button
        $b.Text = $Txt
        $b.Font = $smallFont
        $b.SetBounds((Scale-Px $X), (Scale-Px $Y), (Scale-Px $W), (Scale-Px 30))
        $b.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
        $b.FlatAppearance.BorderColor = $(if ($Primary) { $accentC } else { $borderC })
        $b.BackColor = $(if ($Primary) { $accentC } else { Get-WidgetColor 'Button' })
        $b.ForeColor = $(if ($Primary) { [System.Drawing.Color]::White } else { $textC })
        $form.Controls.Add($b)
        return $b
    }

    $btnOpen = & $mkBtn (T 'codex.loginOpenBtn') 18 158 136 $true
    $btnCopy = & $mkBtn (T 'codex.loginCopyBtn') 162 158 130 $false
    $btnSync = & $mkBtn (T 'codex.loginSyncBtn') 300 158 152 $false
    $btnCancel = & $mkBtn (T 'settings.cancel') 362 202 90 $false
    $form.CancelButton = $btnCancel

    $stateObj = @{
        Form          = $form
        Listener      = $null
        Ps            = $null
        Handle        = $null
        Cancel        = (New-Object System.Threading.CancellationTokenSource)
        Timer         = (New-Object System.Windows.Forms.Timer)
        OpenedOnce    = $false
        AddedResult   = $null
        PortError     = $null
        AuthUrl       = $authUrl
        Finished      = $false
    }
    $stateObj.Timer.Interval = 250
    $script:CodexLoginUi = $stateObj

    $stopListener = {
        $st = $script:CodexLoginUi
        if (-not $st) { return }
        try { $st.Cancel.Cancel() } catch { }
        if ($st.Listener) {
            try { $st.Listener.Stop() } catch { }
            try { $st.Listener.Close() } catch { }
            $st.Listener = $null
        }
        if ($st.Ps) {
            try { $st.Ps.Stop() } catch { }
            try { $st.Ps.Dispose() } catch { }
            $st.Ps = $null
            $st.Handle = $null
        }
    }

    $startOAuthListen = {
        $st = $script:CodexLoginUi
        if (-not $st) { return }
        & $stopListener
        $st.Cancel = New-Object System.Threading.CancellationTokenSource
        $listener = New-Object System.Net.HttpListener
        $listener.Prefixes.Add($listenerPrefix)
        try {
            $listener.Start()
        } catch {
            try { $listener.Close() } catch { }
            $st.PortError = $_.Exception.Message
            $lblStatus.ForeColor = Get-WidgetColor 'ErrorText'
            $lblStatus.Text = (T 'codex.loginPortBusy')
            return
        }
        $st.Listener = $listener
        $ps = [powershell]::Create()
        $uiLang = if ($script:Language -eq 'zh-CN') { 'zh-CN' } else { 'en-US' }
        [void]$ps.AddScript({
            param($Dir, $Listener, $ExpectedState, $RedirectUri, $ClientId, $CodeVerifier, $TokenUrl, $SnapshotRoot, $Cancel, $Lang)
            $ErrorActionPreference = 'Stop'
            $isEn = ($Lang -eq 'en-US')
            . (Join-Path $Dir 'UsageValidation.ps1')
            . (Join-Path $Dir 'SecureSnapshot.ps1')
            . (Join-Path $Dir 'CodexLogin.ps1')

            $deadline = [datetime]::UtcNow.AddMinutes(3)
            $ctxTask = $Listener.GetContextAsync()
            while (-not $ctxTask.IsCompleted) {
                if ($Cancel.IsCancellationRequested) { return [pscustomobject]@{ Canceled = $true } }
                if ([datetime]::UtcNow -gt $deadline) {
                    throw $(if ($isEn) { 'Sign-in timed out (3 minutes). Please try again.' } else { '登录超时（3 分钟），请重试' })
                }
                Start-Sleep -Milliseconds 120
            }
            $ctx = $ctxTask.GetAwaiter().GetResult()
            $req = $ctx.Request
            $resp = $ctx.Response

            $sendHtml = {
                param([string]$Title, [string]$Body, [int]$StatusCode = 200)
                $htmlLang = if ($isEn) { 'en' } else { 'zh-CN' }
                $html = "<!doctype html><html lang='$htmlLang'><head><meta charset='utf-8'><title>$Title</title><style>body{font-family:'Segoe UI','Microsoft YaHei',sans-serif;background:#18181b;color:#f4f4f5;display:flex;align-items:center;justify-content:center;height:100vh;margin:0}main{background:#27272a;padding:28px 36px;border-radius:12px;text-align:center;box-shadow:0 8px 30px rgba(0,0,0,.4)}h2{margin:0 0 10px}p{margin:0;color:#a1a1aa}</style></head><body><main><h2>$Title</h2><p>$Body</p></main></body></html>"
                $bytes = [Text.Encoding]::UTF8.GetBytes($html)
                $resp.StatusCode = $StatusCode
                $resp.ContentType = 'text/html; charset=utf-8'
                $resp.ContentLength64 = $bytes.Length
                $resp.OutputStream.Write($bytes, 0, $bytes.Length)
                $resp.OutputStream.Close()
            }

            $err = $req.QueryString['error']
            if ($err) {
                $errDesc = $req.QueryString['error_description']
                $titleTxt = if ($isEn) { 'Sign-in Incomplete' } else { '登录未完成' }
                $bodyTxt = if ($isEn) { "Authorization canceled or failed: " + [string]$errDesc } else { "授权被取消或失败：" + [string]$errDesc }
                & $sendHtml $titleTxt $bodyTxt 400
                throw $(if ($isEn) { "Authorization failed: " + $(if ($errDesc) { $errDesc } else { $err }) } else { "授权失败: " + $(if ($errDesc) { $errDesc } else { $err }) })
            }
            $gotState = [string]$req.QueryString['state']
            $code = [string]$req.QueryString['code']
            if (-not $code -or $gotState -cne $ExpectedState) {
                $titleTxt = if ($isEn) { 'Validation Failed' } else { '校验失败' }
                $bodyTxt = if ($isEn) { 'Invalid callback parameters or state mismatch. Please retry from the widget.' } else { '回调参数无效或状态不匹配，请回到悬浮窗重新发起登录。' }
                & $sendHtml $titleTxt $bodyTxt 400
                throw $(if ($isEn) { 'Callback validation failed. Please try again.' } else { '回调参数校验失败，请重试' })
            }

            try {
                $saved = Complete-CodexOAuthCodeExchange -Code $code -RedirectUri $RedirectUri -ClientId $ClientId -CodeVerifier $CodeVerifier -TokenUrl $TokenUrl -SnapshotRoot $SnapshotRoot -Language $Lang
                $acctText = if ($saved.Email) { $saved.Email } elseif ($saved.DisplayName) { $saved.DisplayName } else { $saved.RowId }
                $titleTxt = if ($isEn) { 'Signed In' } else { '登录成功' }
                $bodyTxt = if ($isEn) { "Added ChatGPT account: $acctText. You can close this tab and return to AI Balance Widget." } else { "已添加 ChatGPT 账号：$acctText。您可以关闭此标签页并返回 AI 余额悬浮窗。" }
                & $sendHtml $titleTxt $bodyTxt 200
                return [pscustomobject]@{ Canceled = $false; Result = $saved }
            } catch {
                $titleTxt = if ($isEn) { 'Save Failed' } else { '保存失败' }
                & $sendHtml $titleTxt $_.Exception.Message 500
                throw
            }
        }).AddArgument($script:WidgetDir).AddArgument($listener).AddArgument($pkce.State).AddArgument($redirectUri).AddArgument($clientId).AddArgument($pkce.CodeVerifier).AddArgument($tokenUrl).AddArgument($script:SecureSnapshotRoot).AddArgument($st.Cancel.Token).AddArgument($uiLang)
        $st.Ps = $ps
        $st.Handle = $ps.BeginInvoke()
        $lblStatus.ForeColor = $textC
        $lblStatus.Text = (T 'codex.loginWaiting')
        $st.Timer.Start()
    }

    $unhideAndRecord = {
        param([string]$RowId)
        if ($RowId -and $script:Config) {
            $hidden = @($script:Config.hiddenAccounts | Where-Object { [string]$_ -ne $RowId })
            $script:Config.hiddenAccounts = $hidden
            if (-not $script:DemoMode) {
                try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
            }
        }
    }

    $btnOpen.Add_Click({
        try {
            Start-Process -FilePath $script:CodexLoginUi.AuthUrl -ErrorAction Stop
            $lblResult.ForeColor = $mutedC
            $lblResult.Text = (T 'codex.loginBrowserOpened')
            if (-not $script:CodexLoginUi.Listener) { & $startOAuthListen }
        } catch {
            $lblResult.ForeColor = Get-WidgetColor 'ErrorText'
            $lblResult.Text = $_.Exception.Message
        }
    })
    $btnCopy.Add_Click({
        try {
            [System.Windows.Forms.Clipboard]::SetText([string]$script:CodexLoginUi.AuthUrl)
            $lblResult.ForeColor = Get-WidgetColor 'Success'
            $lblResult.Text = (T 'codex.loginCopied')
            if (-not $script:CodexLoginUi.Listener) { & $startOAuthListen }
        } catch {
            $lblResult.ForeColor = Get-WidgetColor 'ErrorText'
            $lblResult.Text = $_.Exception.Message
        }
    })
    $btnSync.Add_Click({
        try {
            $active = Read-CodexAuth $script:CodexAuthPath
            if (-not $active -or -not $active.AccountId -or -not $active.Raw) {
                $lblResult.ForeColor = Get-WidgetColor 'ErrorText'
                $lblResult.Text = (T 'cli.codexAuthMissing')
                return
            }
            [void](Write-SecureSnapshot -Provider 'codex' -AccountId $active.AccountId -Value $active.Raw)
            $rowId = Get-CodexRowId $active
            & $unhideAndRecord $rowId
            $label = if ($active.Email) { $active.Email } elseif ($active.DisplayName) { $active.DisplayName } else { $rowId }
            $script:CodexLoginUi.AddedResult = [pscustomobject]@{
                AccountId   = $active.AccountId
                Email       = $active.Email
                DisplayName = $active.DisplayName
                RowId       = $rowId
            }
            $script:CodexLoginUi.Finished = $true
            [void][System.Windows.Forms.MessageBox]::Show($form, (T 'codex.loginSyncedMsg' @($label)), (T 'codex.loginTitle'), [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information)
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        } catch {
            $lblResult.ForeColor = Get-WidgetColor 'ErrorText'
            $lblResult.Text = $_.Exception.Message
        }
    })
    $btnCancel.Add_Click({ $form.Close() })

    $stateObj.Timer.Add_Tick({
        $st = $script:CodexLoginUi
        if (-not $st -or -not $st.Handle) { return }
        if (-not $st.Handle.IsCompleted) { return }
        $st.Timer.Stop()
        try {
            $res = @($st.Ps.EndInvoke($st.Handle))
            if ($st.Ps.HadErrors) {
                $errMsg = ($st.Ps.Streams.Error | ForEach-Object { $_.Exception.Message }) -join '; '
                throw $(if ($errMsg) { $errMsg } else { '登录失败，请重试' })
            }
            if ($res.Count -gt 0 -and $res[0] -and -not $res[0].Canceled -and $res[0].Result) {
                $saved = $res[0].Result
                & $unhideAndRecord ([string]$saved.RowId)
                $st.AddedResult = $saved
                $st.Finished = $true
                $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
                $form.Close()
            }
        } catch {
            $lblStatus.ForeColor = Get-WidgetColor 'ErrorText'
            $lblStatus.Text = $_.Exception.Message
            & $stopListener
        }
    })

    $form.Add_Shown({
        & $startOAuthListen
        if ($script:CodexLoginUi.Listener) {
            try {
                Start-Process -FilePath $script:CodexLoginUi.AuthUrl -ErrorAction Stop
                $script:CodexLoginUi.OpenedOnce = $true
                $lblResult.Text = (T 'codex.loginBrowserOpened')
            } catch {
                $lblResult.Text = (T 'codex.loginManualHint')
            }
        }
    })
    $form.Add_FormClosing({
        $script:CodexLoginUi.Timer.Stop()
        & $stopListener
    })

    try {
        $dialogRes = if ($Owner) { $form.ShowDialog($Owner) } else { $form.ShowDialog() }
        return ($dialogRes -eq [System.Windows.Forms.DialogResult]::OK -or $stateObj.Finished)
    } finally {
        try { $stateObj.Timer.Stop(); $stateObj.Timer.Dispose() } catch { }
        & $stopListener
        try { $stateObj.Cancel.Dispose() } catch { }
        $script:CodexLoginUi = $null
        $form.Dispose()
    }
}
