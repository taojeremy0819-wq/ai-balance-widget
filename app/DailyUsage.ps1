# Daily display helpers. All day boundaries use Beijing time, matching billing.
# Balance observations are an estimate and explicitly carry their coverage start.

function Get-ObservedDailyBalanceUsage {
    param($Records, $Current, [datetimeoffset]$Now = ([datetimeoffset]::UtcNow))
    if (-not $Current -or -not (Test-FiniteNumber $Current.Value) -or [double]$Current.Value -lt 0) { return $null }
    $beijing = [TimeSpan]::FromHours(8)
    $day = $Now.ToOffset($beijing).Date
    $stamp = ([datetimeoffset]$Current.Ts).ToOffset($beijing)
    if ($stamp.Date -ne $day -or $stamp -gt $Now) { return $null }

    $today = @(); $prior = @()
    foreach ($record in @($Records)) {
        if (-not $record -or $record.Id -ne $Current.Id -or $record.Provider -ne $Current.Provider -or
                $record.MetricType -ne 'balance' -or $record.Unit -ne $Current.Unit -or
                -not (Test-FiniteNumber $record.Value) -or [double]$record.Value -lt 0) { continue }
        try { $recordStamp = ([datetimeoffset]$record.Ts).ToOffset($beijing) } catch { continue }
        if ($recordStamp -gt $Now) { continue }
        $point = [pscustomobject]@{ Ts = $recordStamp; Value = [decimal]$record.Value; AccountId = [string]$record.AccountId }
        if ($recordStamp.Date -eq $day) { $today += $point }
        elseif ($recordStamp.Date -lt $day) { $prior += $point }
    }
    $today = @($today | Sort-Object Ts)
    $boundAccounts = @($today | Where-Object { $_.AccountId })
    $allowLegacy = ($boundAccounts.Count -eq 0 -or $boundAccounts[0].AccountId -eq [string]$Current.AccountId)
    $claim = {
        param($point)
        return ($point.AccountId -eq [string]$Current.AccountId -or (-not $point.AccountId -and $allowLegacy))
    }
    $today = @($today | Where-Object { & $claim $_ })

    # 跨日基线：当天第一条采样之前，用零点前的最后一条余额补上隔夜消费。
    # 只接受零点前 30 分钟内的记录，更早的断档会把昨天的消费算进今天。
    $baselinePoints = @($prior | Where-Object { & $claim $_ } | Where-Object {
        $_.Ts -ge $day.AddMinutes(-30) -and $_.Ts.Date -eq $day.AddDays(-1)
    } | Sort-Object Ts)
    $baseline = if ($baselinePoints.Count -gt 0) { $baselinePoints[$baselinePoints.Count - 1] } else { $null }
    if ($baseline) { $today = @($baseline) + @($today) }

    $points = @($today) + @([pscustomobject]@{ Ts = $stamp; Value = [decimal]$Current.Value; AccountId = [string]$Current.AccountId })
    $points = @($points | Sort-Object Ts)
    $sum = [decimal]0
    for ($i = 1; $i -lt $points.Count; $i++) {
        $drop = $points[$i-1].Value - $points[$i].Value
        if ($drop -gt 0) { $sum += $drop }
    }
    return [pscustomobject]@{
        Used           = [double]$sum
        Since          = $points[0].Ts
        Samples        = $points.Count
        CoversWholeDay = [bool]$baseline
    }
}

function Get-DailyUsageText {
    param($Result, $Records, [datetimeoffset]$Now = ([datetimeoffset]::UtcNow))
    if ($Result.Id -eq 'workbuddy' -or $Result.Id -eq 'demo-workbuddy') {
        $date = $Now.ToOffset([TimeSpan]::FromHours(8)).ToString('yyyy-MM-dd')
        if ($null -ne $Result.DailyUsed -and (Test-FiniteNumber $Result.DailyUsed) -and
                [double]$Result.DailyUsed -ge 0 -and $Result.DailyDate -eq $date) {
            return (T 'daily.credits' @((Format-WorkBuddyCredits $Result.DailyUsed)))
        }
        return (T 'daily.unavailable')
    }
    if ($Result.Id -eq 'deepseek' -or $Result.Id -eq 'demo-deepseek') {
        $current = [pscustomobject]@{ Id=$Result.Id; Provider='deepseek'; Unit=$Result.Unit; Value=$Result.Value; AccountId=$Result.AccountId; Ts=$Result.FetchedAt }
        $usage = Get-ObservedDailyBalanceUsage -Records $Records -Current $current -Now $Now
        if ($usage) {
            $sinceText = if ($usage.CoversWholeDay) { '00:00' } else { $usage.Since.ToString('HH:mm') }
            return (T 'daily.estimated' @((Format-DeepSeekAmount $usage.Used $Result.Unit), $sinceText))
        }
        return (T 'daily.unavailable')
    }
    return ''
}
