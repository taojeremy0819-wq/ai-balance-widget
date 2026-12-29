# UI-only glue. All network calls run in a background PowerShell instance.

function New-WorkBuddyLoginJob {
    param([string]$Action, $Session)
    $ps = [powershell]::Create()
    [void]$ps.AddScript({
        param($Dir, $Action, $Session, $SnapshotRoot, $Cancel)
        $ErrorActionPreference = 'Stop'
        . (Join-Path $Dir 'SecureSnapshot.ps1')
        . (Join-Path $Dir 'WorkBuddyQuota.ps1')
        if ($Cancel.IsCancellationRequested) { throw 'workbuddy-login-canceled' }
        if ($Action -eq 'start') { return New-WorkBuddyLoginSession }
        $next = Receive-WorkBuddyLogin -Session $Session
        if ($Cancel.IsCancellationRequested) { throw 'workbuddy-login-canceled' }
        if ($next.Complete) { Save-WorkBuddyLogin -Auth $next.Auth -Root $SnapshotRoot }
        return $next
    }).AddArgument($script:WidgetDir).AddArgument($Action).AddArgument($Session).AddArgument($script:SecureSnapshotRoot).AddArgument($script:WorkBuddyLoginUi.Cancel.Token)
    return @{ Ps = $ps; Handle = $ps.BeginInvoke() }
}

function Show-WorkBuddyLoginDialog {
    param($Owner)
    $form = New-Object System.Windows.Forms.Form
    $form.Text = (T 'workbuddy.loginTitle')
    $form.ClientSize = New-Object Drawing.Size (Scale-Px 430), (Scale-Px 176)
    $form.StartPosition = 'CenterParent'; $form.FormBorderStyle = 'FixedDialog'
    $form.MaximizeBox = $false; $form.MinimizeBox = $false
    $form.Font = New-Object Drawing.Font 'Microsoft YaHei UI', 9
    $label = New-Object System.Windows.Forms.Label
    $label.SetBounds((Scale-Px 18), (Scale-Px 16), (Scale-Px 394), (Scale-Px 44)); $label.Text = (T 'workbuddy.loginOpening')
    $note = New-Object System.Windows.Forms.Label
    $note.SetBounds((Scale-Px 18), (Scale-Px 65), (Scale-Px 394), (Scale-Px 40)); $note.Text = (T 'workbuddy.loginNote')
    $note.ForeColor = [Drawing.Color]::DimGray
    $retry = New-Object System.Windows.Forms.Button
    $retry.SetBounds((Scale-Px 168), (Scale-Px 128), (Scale-Px 136), (Scale-Px 28)); $retry.Text = (T 'workbuddy.loginRetry'); $retry.Enabled = $false
    $cancel = New-Object System.Windows.Forms.Button
    $cancel.SetBounds((Scale-Px 314), (Scale-Px 128), (Scale-Px 96), (Scale-Px 28)); $cancel.Text = (T 'settings.cancel')
    $form.Controls.AddRange(@($label, $note, $retry, $cancel)); $form.CancelButton = $cancel
    $timer = New-Object System.Windows.Forms.Timer; $timer.Interval = 250
    $script:WorkBuddyLoginUi = @{ Form = $form; Label = $label; Retry = $retry; Session = $null
        Job = $null; NextPoll = [datetime]::MinValue; Timer = $timer; Cancel = (New-Object Threading.CancellationTokenSource) }
    $retry.Add_Click({
        $ui = $script:WorkBuddyLoginUi
        $ui.Retry.Enabled = $false; $ui.Label.Text = (T 'workbuddy.loginOpening'); $ui.Session = $null
        $ui.Job = New-WorkBuddyLoginJob -Action 'start'; $ui.Timer.Start()
    })
    $cancel.Add_Click({ $script:WorkBuddyLoginUi.Form.Close() })
    $form.Add_FormClosing({ $script:WorkBuddyLoginUi.Cancel.Cancel() })
    $form.Add_Shown({
        $script:WorkBuddyLoginUi.Job = New-WorkBuddyLoginJob -Action 'start'
        $script:WorkBuddyLoginUi.Timer.Start()
    })
    $timer.Add_Tick({
        $ui = $script:WorkBuddyLoginUi
        if (-not $ui) { return }
        try {
            if ($ui.Job) {
                if (-not $ui.Job.Handle.IsCompleted) { return }
                $job = $ui.Job; $ui.Job = $null
                try {
                    $result = @($job.Ps.EndInvoke($job.Handle))
                    if ($job.Ps.HadErrors) { throw 'workbuddy-login-failed' }
                    if ($result.Count -ne 1) { throw 'workbuddy-login-failed' }
                    $first = ($null -eq $ui.Session); $ui.Session = $result[0]
                } finally { $job.Ps.Dispose() }
                if ($ui.Session.Complete) {
                    $ui.Form.DialogResult = [System.Windows.Forms.DialogResult]::OK; $ui.Form.Close(); return
                }
                if ($first) {
                    # The module validates exact official origin, path, platform and state.
                    Start-Process -FilePath $ui.Session.AuthUrl -ErrorAction Stop
                    $ui.Label.Text = (T 'workbuddy.loginWaiting')
                }
                $ui.NextPoll = [datetime]::UtcNow.AddSeconds(1)
            }
            if ($ui.Session -and [datetime]::UtcNow -ge $ui.NextPoll) {
                $ui.Job = New-WorkBuddyLoginJob -Action 'poll' -Session $ui.Session
            }
        } catch {
            $ui.Timer.Stop(); $ui.Session = $null; $ui.Retry.Enabled = $true
            $ui.Label.Text = (T 'workbuddy.loginFailed')
        }
    })
    try {
        $result = if ($Owner) { $form.ShowDialog($Owner) } else { $form.ShowDialog() }
        return ($result -eq [System.Windows.Forms.DialogResult]::OK)
    } finally {
        $timer.Stop(); $timer.Dispose()
        $ui = $script:WorkBuddyLoginUi
        if ($ui -and $ui.Job) { try { $ui.Job.Ps.Stop() } catch { }; $ui.Job.Ps.Dispose() }
        if ($ui) { $ui.Cancel.Dispose() }
        $script:WorkBuddyLoginUi = $null; $form.Dispose()
    }
}
