# Local key setup for DeepSeek balance provider (multi-account).
# Saved keys use the same current-user DPAPI storage as other widget accounts.

function Format-DeepSeekMaskedKey {
    param([string]$ApiKey)
    $key = ([string]$ApiKey).Trim()
    if (-not $key) { return '' }
    if ($key.Length -le 9) { return 'sk-****' }
    return ($key.Substring(0, 5) + '…' + $key.Substring($key.Length - 4))
}

function Get-DeepSeekWidgetAuthPath {
    return (Get-SecureSnapshotPath -Provider deepseek -AccountId 'current')
}

function Get-DeepSeekAccounts {
    $list = @()
    $seenKeys = @{}
    $legacyPath = Get-DeepSeekWidgetAuthPath
    $files = @(Get-SecureSnapshotFiles -Provider deepseek | Sort-Object LastWriteTimeUtc)
    foreach ($file in $files) {
        try {
            $stored = Read-SecureSnapshot -Path $file.FullName
            $key = ([string]$stored.ApiKey).Trim()
            if (-not $key) { continue }
            $keyFp = Get-AccountFingerprint -AccountId $key -Prefix 'key'
            if ($seenKeys.ContainsKey($keyFp)) { continue }
            $seenKeys[$keyFp] = $true
            $isLegacy = ($file.FullName -ieq $legacyPath)
            $rowId = if ($isLegacy) { 'deepseek' } else { "deepseek-$keyFp" }
            $label = if ($stored.PSObject.Properties['Label'] -and [string]$stored.Label) { ([string]$stored.Label).Trim() } else { '' }
            $list += [pscustomobject]@{
                ApiKey      = $key
                ApiKeyCount = 1
                AccountId   = $keyFp
                RowId       = $rowId
                MaskedKey   = (Format-DeepSeekMaskedKey $key)
                Label       = $label
                Path        = $file.FullName
                Source      = 'snapshot'
            }
        } catch { }
    }
    if ($list.Count -eq 0) {
        try {
            $auth = Read-ApiKeyAuth -AuthPath $script:DeepSeekAuthPath -EnvironmentValue $env:DEEPSEEK_API_KEY
            if ($auth -and ([string]$auth.ApiKey).Trim()) {
                $key = ([string]$auth.ApiKey).Trim()
                $keyFp = Get-AccountFingerprint -AccountId $key -Prefix 'key'
                $list += [pscustomobject]@{
                    ApiKey      = $key
                    ApiKeyCount = 1
                    AccountId   = $keyFp
                    RowId       = 'deepseek'
                    MaskedKey   = (Format-DeepSeekMaskedKey $key)
                    Label       = ''
                    Path        = $(if ($auth.Source) { [string]$auth.Source } else { 'external' })
                    Source      = 'file'
                }
            }
        } catch { }
    }
    return @($list)
}

function Read-DeepSeekWidgetAuth {
    $path = Get-DeepSeekWidgetAuthPath
    if (Test-Path -LiteralPath $path) {
        $stored = Read-SecureSnapshot -Path $path
        if ($stored.ApiKey) { return [pscustomobject]@{ ApiKey = [string]$stored.ApiKey; ApiKeyCount = 1 } }
    }
    $accounts = @(Get-DeepSeekAccounts)
    if ($accounts.Count -gt 0) {
        return [pscustomobject]@{ ApiKey = [string]$accounts[0].ApiKey; ApiKeyCount = 1 }
    }
    $auth = $null
    try { $auth = Read-ApiKeyAuth -AuthPath $script:DeepSeekAuthPath -EnvironmentValue $env:DEEPSEEK_API_KEY } catch { }
    if (-not $auth -or -not ([string]$auth.ApiKey).Trim()) { throw 'deepseek-key-required' }
    return $auth
}

function Save-DeepSeekWidgetKey {
    param(
        [Parameter(Mandatory)][string]$ApiKey,
        [string]$Label = ''
    )
    $key = $ApiKey.Trim()
    if ($key -notmatch '^sk-[a-zA-Z0-9_-]{8,}$' -or $key.Length -gt 512) { throw 'deepseek-invalid-key' }
    $cleanLabel = ([string]$Label).Trim()
    $keyFp = Get-AccountFingerprint -AccountId $key -Prefix 'key'
    $legacyPath = Get-DeepSeekWidgetAuthPath
    $existingFiles = @(Get-SecureSnapshotFiles -Provider deepseek)

    foreach ($file in $existingFiles) {
        try {
            $stored = Read-SecureSnapshot -Path $file.FullName
            if (([string]$stored.ApiKey).Trim() -eq $key) {
                $isLegacy = ($file.FullName -ieq $legacyPath)
                $acctKey = if ($isLegacy) { 'current' } else { $keyFp }
                $rowId = if ($isLegacy) { 'deepseek' } else { "deepseek-$keyFp" }
                $val = @{ ApiKey = $key; Label = $(if ($cleanLabel) { $cleanLabel } elseif ($stored.Label) { [string]$stored.Label } else { '' }) }
                [void](Write-SecureSnapshot -Provider deepseek -AccountId $acctKey -Value $val)
                return [pscustomobject]@{ RowId = $rowId; AccountId = $keyFp; Label = $cleanLabel; MaskedKey = (Format-DeepSeekMaskedKey $key) }
            }
        } catch { }
    }

    if ($existingFiles.Count -eq 0 -or -not (Test-Path -LiteralPath $legacyPath)) {
        $acctKey = if ($existingFiles.Count -eq 0) { 'current' } else { $keyFp }
        $rowId = if ($existingFiles.Count -eq 0) { 'deepseek' } else { "deepseek-$keyFp" }
    } else {
        $acctKey = $keyFp
        $rowId = "deepseek-$keyFp"
    }
    [void](Write-SecureSnapshot -Provider deepseek -AccountId $acctKey -Value @{ ApiKey = $key; Label = $cleanLabel })
    return [pscustomobject]@{ RowId = $rowId; AccountId = $keyFp; Label = $cleanLabel; MaskedKey = (Format-DeepSeekMaskedKey $key) }
}

function Show-DeepSeekKeyDialog {
    param($Owner)
    $isDark = ((ConvertTo-WidgetTheme $script:Config.theme) -eq 'dark')
    $textC = Get-WidgetColor 'Text'
    $mutedC = Get-WidgetColor 'Muted'
    $borderC = Get-WidgetColor 'CardBorder'
    $accentC = Get-WidgetColor 'Accent'
    $fieldC = Get-WidgetColor 'Field'
    $linkC = Get-WidgetColor 'Link'
    $uiFont = New-UiFont 'Microsoft YaHei UI' 9.0
    $smallFont = New-UiFont 'Microsoft YaHei UI' 8.0

    $form = New-Object System.Windows.Forms.Form
    $form.AutoScaleMode = [System.Windows.Forms.AutoScaleMode]::None
    $form.Text = (T 'deepseek.keyTitle')
    $form.ClientSize = New-Object Drawing.Size (Scale-Px 440), (Scale-Px 258)
    $form.StartPosition = 'CenterParent'; $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false; $form.MinimizeBox = $false
    $form.Font = $uiFont
    Set-UiThemeColor $form 'BackColor' 'Background'
    Set-UiThemeColor $form 'ForeColor' 'Text'
    if ($script:AppIconPath -and (Test-Path -LiteralPath $script:AppIconPath -PathType Leaf)) {
        try { $form.Icon = New-Object System.Drawing.Icon $script:AppIconPath } catch { }
    }
    $form.Add_Load({
        try { [void][NativeWin]::TryEnableWin11Corners([IntPtr]$this.Handle, (Get-WidgetColorRef 'WindowBorder'), $isDark) } catch { }
    })

    $note = New-Object System.Windows.Forms.Label
    $note.SetBounds((Scale-Px 18), (Scale-Px 14), (Scale-Px 404), (Scale-Px 40))
    $note.Font = $smallFont; $note.ForeColor = $mutedC
    $note.Text = (T 'deepseek.keyNote')

    $lblKey = New-Object System.Windows.Forms.Label
    $lblKey.SetBounds((Scale-Px 18), (Scale-Px 58), (Scale-Px 404), (Scale-Px 20))
    $lblKey.Font = $smallFont; $lblKey.ForeColor = $textC
    $lblKey.Text = 'API Key'

    $keyBox = New-Object System.Windows.Forms.TextBox
    $keyBox.SetBounds((Scale-Px 18), (Scale-Px 80), (Scale-Px 404), (Scale-Px 26))
    $keyBox.UseSystemPasswordChar = $true
    $keyBox.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $keyBox.BackColor = $fieldC; $keyBox.ForeColor = $textC

    $lblAlias = New-Object System.Windows.Forms.Label
    $lblAlias.SetBounds((Scale-Px 18), (Scale-Px 114), (Scale-Px 404), (Scale-Px 20))
    $lblAlias.Font = $smallFont; $lblAlias.ForeColor = $textC
    $lblAlias.Text = (T 'deepseek.labelHint')

    $aliasBox = New-Object System.Windows.Forms.TextBox
    $aliasBox.SetBounds((Scale-Px 18), (Scale-Px 136), (Scale-Px 404), (Scale-Px 26))
    $aliasBox.BorderStyle = [System.Windows.Forms.BorderStyle]::FixedSingle
    $aliasBox.BackColor = $fieldC; $aliasBox.ForeColor = $textC

    $link = New-Object System.Windows.Forms.LinkLabel
    $link.SetBounds((Scale-Px 18), (Scale-Px 170), (Scale-Px 280), (Scale-Px 22))
    $link.Font = $smallFont
    $link.LinkColor = $linkC; $link.ActiveLinkColor = $linkC; $link.VisitedLinkColor = $linkC
    $link.Text = (T 'deepseek.openKeys')
    $link.Add_LinkClicked({ Start-Process 'https://platform.deepseek.com/api_keys' })

    $errorLabel = New-Object System.Windows.Forms.Label
    $errorLabel.SetBounds((Scale-Px 18), (Scale-Px 194), (Scale-Px 404), (Scale-Px 22))
    $errorLabel.Font = $smallFont
    $errorLabel.ForeColor = Get-WidgetColor 'ErrorText'

    $save = New-Object System.Windows.Forms.Button
    $save.SetBounds((Scale-Px 226), (Scale-Px 218), (Scale-Px 94), (Scale-Px 30))
    $save.Text = (T 'settings.save'); $save.Font = $smallFont
    $save.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $save.FlatAppearance.BorderColor = $accentC; $save.BackColor = $accentC; $save.ForeColor = [Drawing.Color]::White

    $cancel = New-Object System.Windows.Forms.Button
    $cancel.SetBounds((Scale-Px 328), (Scale-Px 218), (Scale-Px 94), (Scale-Px 30))
    $cancel.Text = (T 'settings.cancel'); $cancel.Font = $smallFont
    $cancel.FlatStyle = [System.Windows.Forms.FlatStyle]::Flat
    $cancel.FlatAppearance.BorderColor = $borderC; $cancel.BackColor = Get-WidgetColor 'Button'; $cancel.ForeColor = $textC
    $cancel.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

    $form.Controls.AddRange(@($note, $lblKey, $keyBox, $lblAlias, $aliasBox, $link, $errorLabel, $save, $cancel))
    $form.AcceptButton = $save; $form.CancelButton = $cancel
    $save.Add_Click({
        try {
            $saved = Save-DeepSeekWidgetKey -ApiKey $keyBox.Text -Label $aliasBox.Text
            if ($saved -and $script:Config) {
                if ($saved.Label) {
                    $script:Config.accountAliases[[string]$saved.RowId] = [string]$saved.Label
                }
                $script:Config.hiddenAccounts = @($script:Config.hiddenAccounts | Where-Object { [string]$_ -ne [string]$saved.RowId })
                if (-not $script:DemoMode) {
                    try { [void](Write-WidgetConfig -Config $script:Config) } catch { }
                }
            }
            $form.DialogResult = [System.Windows.Forms.DialogResult]::OK
            $form.Close()
        } catch {
            $errorLabel.Text = $(if ($_.Exception.Message -match 'deepseek-invalid-key') { T 'deepseek.invalidKey' } else { T 'deepseek.saveFailed' })
        }
    })
    try {
        $result = if ($Owner) { $form.ShowDialog($Owner) } else { $form.ShowDialog() }
        return ($result -eq [System.Windows.Forms.DialogResult]::OK)
    } finally { $keyBox.Clear(); $form.Dispose() }
}
