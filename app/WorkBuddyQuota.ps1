# WorkBuddy CN login and credits. PowerShell 5.1/7, no third-party runtime.
# Protocol and quota mapping adapted from Javis603/token-monitor (MIT).
# See THIRD_PARTY_NOTICES.md. This module never reads the WorkBuddy app's keys.

function Get-WorkBuddyField {
    param($Object, [string[]]$Names)
    foreach ($name in $Names) {
        if ($null -eq $Object) { break }
        $value = $Object.$name
        if ($null -ne $value -and [string]$value -ne '') { return $value }
    }
    return $null
}

function ConvertTo-WorkBuddyNumber {
    param($Value)
    if ($null -eq $Value -or $Value -is [bool] -or [string]$Value -eq '') { return $null }
    $number = 0.0
    if (-not [double]::TryParse([string]$Value, [Globalization.NumberStyles]::Float,
            [Globalization.CultureInfo]::InvariantCulture, [ref]$number)) { return $null }
    if ([double]::IsNaN($number) -or [double]::IsInfinity($number)) { return $null }
    return $number
}

function Get-WorkBuddyPackages {
    param($Payload)
    foreach ($candidate in @($Payload, $Payload.data, $Payload.data.data,
            $Payload.Response.Data, $Payload.data.Response.Data, $Payload.data.data.Response.Data)) {
        if ($null -eq $candidate) { continue }
        $items = $candidate.Accounts
        if ($null -ne $items -and ($items -is [array] -or $items -is [System.Collections.IList])) {
            return ,@($items)
        }
    }
    throw 'workbuddy-bad-payload'
}

function Convert-WorkBuddyCredits {
    param($Payload, [switch]$Enterprise)
    $total = 0.0; $remaining = 0.0; $used = 0.0; $count = 0; $unlimited = $false
    if ($Enterprise) {
        $data = $Payload
        if ($null -ne $Payload.data) { $data = $Payload.data }
        if ($null -ne $data.data) { $data = $data.data }
        $total = ConvertTo-WorkBuddyNumber (Get-WorkBuddyField $data @('limitNum', 'limit_num'))
        $used = ConvertTo-WorkBuddyNumber (Get-WorkBuddyField $data @('credit', 'used', 'usedNum', 'used_num'))
        if ($null -eq $total -or $null -eq $used -or $used -lt 0 -or ($total -lt 0 -and $total -ne -1)) {
            throw 'workbuddy-bad-payload'
        }
        $unlimited = ($total -eq -1)
        $remaining = if ($unlimited) { $null } else { [Math]::Max(0.0, $total - $used) }
    } else {
        $resourcePackages = Get-WorkBuddyPackages $Payload
        foreach ($package in $resourcePackages) {
            if ($null -eq $package) { throw 'workbuddy-bad-payload' }
            $statusRaw = Get-WorkBuddyField $package @('Status')
            $status = ConvertTo-WorkBuddyNumber $statusRaw
            if ($null -ne $statusRaw -and $null -eq $status) { throw 'workbuddy-bad-payload' }
            # Historical/expired packages are not a spendable balance.
            if ($null -ne $status -and $status -ne 0) { continue }
            $capacity = ConvertTo-WorkBuddyNumber (Get-WorkBuddyField $package @('CycleCapacitySizePrecise'))
            $left = ConvertTo-WorkBuddyNumber (Get-WorkBuddyField $package @('CycleCapacityRemainPrecise'))
            if ($null -eq $capacity -or $null -eq $left -or $capacity -lt 0 -or $left -lt 0) {
                throw 'workbuddy-bad-payload'
            }
            $left = [Math]::Min($capacity, $left)
            $total += $capacity; $remaining += $left; $count++
        }
        $used = [Math]::Max(0.0, $total - $remaining)
    }
    $percent = if ($total -gt 0) { [Math]::Min(100.0, 100.0 * $used / $total) } else { 0.0 }
    return [pscustomobject]@{
        Total = $total; Remaining = $remaining; Used = $used; Percent = $percent
        Unlimited = $unlimited; PackageCount = $count; FetchedAt = [datetime]::Now
    }
}

function Format-WorkBuddyCredits {
    param([double]$Value)
    return $Value.ToString('0.##', [Globalization.CultureInfo]::InvariantCulture)
}

function Test-WorkBuddySecret {
    param($Value)
    return ($Value -is [string] -and $Value.Length -gt 0 -and $Value.Length -le 65536 -and $Value -notmatch '[^\x21-\x7e]')
}

function Convert-WorkBuddyCredential {
    param($Raw, $Previous, [long]$NowMs = ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()))
    $access = $Raw.accessToken
    $refresh = if ($null -ne $Raw.refreshToken) { $Raw.refreshToken } elseif ($Previous) { $Previous.RefreshToken } else { $null }
    $domain = if ($Raw.domain) { [string]$Raw.domain } elseif ($Previous) { [string]$Previous.Domain } else { 'www.codebuddy.cn' }
    if (-not (Test-WorkBuddySecret $access) -or -not (Test-WorkBuddySecret $refresh) -or
            $domain -notin @('www.codebuddy.cn', 'codebuddy.cn', 'www.workbuddy.cn', 'workbuddy.cn', 'copilot.tencent.com')) {
        throw 'workbuddy-invalid-credential'
    }
    if ($Previous -and $domain -ne $Previous.Domain) { throw 'workbuddy-account-changed' }
    $expires = $null; $refreshExpires = if ($Previous) { $Previous.RefreshExpiresAt } else { $null }
    foreach ($field in @('expiresAt', 'refreshExpiresAt', 'expiresIn', 'refreshExpiresIn')) {
        if ($field -eq 'expiresIn' -and $null -ne $Raw.expiresAt) { continue }
        if ($field -eq 'refreshExpiresIn' -and $null -ne $Raw.refreshExpiresAt) { continue }
        $rawValue = $Raw.$field
        if ($null -eq $rawValue) { continue }
        $number = ConvertTo-WorkBuddyNumber $rawValue
        if ($null -eq $number -or $number -le 0) { throw 'workbuddy-invalid-credential' }
        $value = if ($field -like '*In') { $NowMs + 1000 * $number } else { $number }
        if ($value -gt 253402300799999) { throw 'workbuddy-invalid-credential' }
        if ($field -like 'refresh*') { $refreshExpires = [long]$value } else { $expires = [long]$value }
    }
    return [pscustomobject]@{ AccessToken = $access; RefreshToken = $refresh; Domain = $domain
        ExpiresAt = $expires; RefreshExpiresAt = $refreshExpires }
}

function Invoke-WorkBuddyRest {
    param([ValidateSet('Get', 'Post')][string]$Method = 'Get', [Parameter(Mandatory)][string]$Path,
        [hashtable]$Headers = @{}, $Body, [int]$TimeoutSec = 12)
    # No caller-supplied host, cookies or redirects, including for token polling.
    $origin = 'https://www.codebuddy.cn'
    if ($Path -match '^/v2/billing/meter/get-(?:user-resource|enterprise-user-usage)$' -or $Path -eq '/billing/meter/get-user-request-usage') {
        $origin = 'https://copilot.tencent.com'
        if ($Method -ne 'Post') { throw 'workbuddy-invalid-endpoint' }
    } elseif ($Path -notmatch '^/v2/plugin/(?:auth/state\?platform=workbuddy|auth/token\?state=[A-Za-z0-9%_.~-]+|login/account\?state=[A-Za-z0-9%_.~-]+|auth/token/refresh)$') {
        throw 'workbuddy-invalid-endpoint'
    }
    Add-Type -AssemblyName System.Net.Http
    $lastError = $null
    for ($mode = 0; $mode -le 1; $mode++) {
        $useProxy = ($mode -eq 1)
        $handler = New-Object Net.Http.HttpClientHandler
        $handler.AllowAutoRedirect = $false
        $handler.UseCookies = $false
        $handler.UseProxy = $useProxy
        $client = New-Object Net.Http.HttpClient($handler)
        $client.Timeout = [TimeSpan]::FromSeconds([Math]::Max(1, [Math]::Min(15, $TimeoutSec)))
        $client.MaxResponseContentBufferSize = 2097152
        $request = $null; $response = $null
        try {
            $request = New-Object Net.Http.HttpRequestMessage ([Net.Http.HttpMethod]::new($Method)), ($origin + $Path)
            [void]$request.Headers.TryAddWithoutValidation('Accept', 'application/json')
            # Required by the official gateway even for authenticated billing reads.
            [void]$request.Headers.TryAddWithoutValidation('X-CodeBuddy-Request', '1')
            [void]$request.Headers.TryAddWithoutValidation('User-Agent', 'AIUsageWidget/0.16.0')
            foreach ($name in $Headers.Keys) {
                if ($name -notin @('Authorization', 'X-Refresh-Token', 'X-Auth-Refresh-Source', 'X-Domain',
                        'X-User-Id', 'X-Enterprise-Id', 'X-Tenant-Id', 'X-No-User-Id', 'X-No-Enterprise-Id', 'X-No-Department-Info')) {
                    throw 'workbuddy-invalid-header'
                }
                $value = [string]$Headers[$name]
                if ($value -match '[^\x20-\x7e]') { throw 'workbuddy-invalid-header' }
                [void]$request.Headers.TryAddWithoutValidation($name, $value)
            }
            if ($Method -eq 'Post') {
                $json = if ($null -eq $Body) { '{}' } else { $Body | ConvertTo-Json -Depth 8 -Compress }
                $request.Content = New-Object Net.Http.StringContent($json, [Text.Encoding]::UTF8, 'application/json')
            }
            $response = $client.SendAsync($request).GetAwaiter().GetResult()
            $code = [int]$response.StatusCode
            if ($code -lt 200 -or $code -ge 300) {
                $errorCode = $null
                try { $errorCode = ($response.Content.ReadAsStringAsync().GetAwaiter().GetResult() | ConvertFrom-Json).code } catch { }
                if ($errorCode -eq 10085) { throw 'workbuddy-request-rejected' }
                throw ('HTTP {0}' -f $code)
            }
            $json = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()
            $payload = $json | ConvertFrom-Json -ErrorAction Stop
            if ($null -eq $payload -or $payload -is [array]) { throw 'workbuddy-bad-payload' }
            if ($payload.code -in @(401, 403, 429)) { throw ('HTTP {0}' -f $payload.code) }
            if ($payload.code -eq 12153 -or $payload.error -eq 'invalid_grant') { throw 'workbuddy-auth-expired' }
            return $payload
        } catch {
            $message = $_.Exception.Message
            if ($message -match '^(workbuddy-[a-z-]+|HTTP [0-9]{3})$') { throw $message }
            $lastError = if ($message -match '(?i)timeout|timed out|canceled') { 'workbuddy-timeout' } else { 'workbuddy-network' }
            if ($mode -eq 0) { continue }
            # Exception text can include the state/URL; never return it to UI/logs.
            throw $lastError
        } finally {
            if ($response) { $response.Dispose() }
            if ($request) { $request.Dispose() }
            $client.Dispose()
            $handler.Dispose()
        }
    }
    throw $(if ($lastError) { $lastError } else { 'workbuddy-network' })
}

function New-WorkBuddyLoginSession {
    $payload = Invoke-WorkBuddyRest -Method Post -Path '/v2/plugin/auth/state?platform=workbuddy'
    $state = $payload.data.state; $url = $payload.data.authUrl
    if ($payload.code -notin @(0, 200) -or -not (Test-WorkBuddySecret $state) -or $state.Length -gt 2048) { throw 'workbuddy-login-failed' }
    try { $uri = [uri]$url } catch { throw 'workbuddy-invalid-login-url' }
    $states = @([regex]::Matches($uri.Query, '(?:^\?|&)state=([^&]*)'))
    $platforms = @([regex]::Matches($uri.Query, '(?:^\?|&)platform=([^&]*)'))
    if (-not ([string]$url).StartsWith('https://www.codebuddy.cn/') -or $uri.AbsolutePath -ne '/login' -or
            $uri.UserInfo -or $uri.Fragment -or $states.Count -ne 1 -or $platforms.Count -ne 1 -or
            [uri]::UnescapeDataString($states[0].Groups[1].Value) -cne $state -or
            [uri]::UnescapeDataString($platforms[0].Groups[1].Value) -cne 'workbuddy') { throw 'workbuddy-invalid-login-url' }
    return [pscustomobject]@{ State = $state; AuthUrl = [string]$url; Phase = 'token'; Credential = $null
        RawCredential = $null; Deadline = [datetime]::UtcNow.AddMinutes(3); Complete = $false; Auth = $null }
}

function Receive-WorkBuddyLogin {
    param([Parameter(Mandatory)]$Session)
    if ([datetime]::UtcNow -gt $Session.Deadline) { throw 'workbuddy-login-timeout' }
    $state = [uri]::EscapeDataString([string]$Session.State)
    if ($Session.Phase -eq 'token') {
        $payload = Invoke-WorkBuddyRest -Path ('/v2/plugin/auth/token?state=' + $state)
        if ($payload.code -eq 11217) { return $Session }
        if ($payload.code -notin @(0, 200) -or -not $payload.data) { throw 'workbuddy-login-failed' }
        $Session.Credential = Convert-WorkBuddyCredential $payload.data
        $Session.RawCredential = $payload.data
        $Session.Phase = 'account'
        return $Session
    }
    $credential = $Session.Credential
    $payload = Invoke-WorkBuddyRest -Path ('/v2/plugin/login/account?state=' + $state) -Headers @{
        Authorization = ('Bearer ' + $credential.AccessToken); 'X-Domain' = $credential.Domain
        'X-No-User-Id' = 'true'; 'X-No-Enterprise-Id' = 'true'; 'X-No-Department-Info' = 'true'
    }
    if ($payload.code -eq 12151) { return $Session }
    if ($payload.code -notin @(0, 200) -or -not $payload.data) { throw 'workbuddy-login-failed' }
    $identity = $payload.data
    $userId = $identity.uid; $enterpriseId = [string]$identity.enterpriseId
    if (-not (Test-WorkBuddySecret $userId) -or $userId.Length -gt 1024 -or
            ($enterpriseId -and -not (Test-WorkBuddySecret $enterpriseId))) { throw 'workbuddy-invalid-identity' }
    $type = [string](Get-WorkBuddyField $identity @('type', 'accountType'))
    if (($type -eq 'personal' -and $enterpriseId) -or ($type -in @('enterprise', 'ultimate', 'exclusive') -and -not $enterpriseId) -or
            ($type -and $type -notin @('personal', 'enterprise', 'ultimate', 'exclusive'))) { throw 'workbuddy-invalid-identity' }
    foreach ($raw in @($identity, $Session.RawCredential)) {
        if ($raw.domain -and $raw.domain -cne $credential.Domain) { throw 'workbuddy-account-changed' }
        if ($raw.uid -and $raw.uid -cne $userId) { throw 'workbuddy-account-changed' }
        if ($raw.userId -and $raw.userId -cne $userId) { throw 'workbuddy-account-changed' }
        if ($null -ne $raw.enterpriseId -and [string]$raw.enterpriseId -cne $enterpriseId) { throw 'workbuddy-account-changed' }
    }
    $Session.Auth = [pscustomobject]@{ AccountId = $userId; EnterpriseId = $enterpriseId; Credential = $credential }
    $Session.Complete = $true; $Session.State = ''; $Session.AuthUrl = ''; $Session.RawCredential = $null
    return $Session
}

function Get-WorkBuddyAuthPath {
    param([string]$Root)
    return Get-SecureSnapshotPath -Provider 'workbuddy' -AccountId 'current' -Root $Root
}

function Read-WorkBuddyAuth {
    param([string]$Path = (Get-WorkBuddyAuthPath))
    $auth = Read-SecureSnapshot -Path $Path
    if (-not $auth -or -not (Test-WorkBuddySecret $auth.AccountId) -or $auth.AccountId.Length -gt 1024 -or
            ($auth.EnterpriseId -and -not (Test-WorkBuddySecret $auth.EnterpriseId)) -or -not $auth.Credential) { throw 'workbuddy-login-required' }
    $credential = Convert-WorkBuddyCredential $auth.Credential
    return [pscustomobject]@{ AccountId = [string]$auth.AccountId; EnterpriseId = [string]$auth.EnterpriseId
        Credential = $credential; Path = $Path; Source = 'snapshot' }
}

function Get-WorkBuddyAccounts {
    param([string]$Root)
    $list = @()
    $seenIds = @{}
    $legacyPath = Get-WorkBuddyAuthPath -Root $Root
    $files = @(Get-SecureSnapshotFiles -Provider 'workbuddy' -Root $Root | Sort-Object LastWriteTimeUtc)
    foreach ($file in $files) {
        try {
            $auth = Read-WorkBuddyAuth -Path $file.FullName
            if (-not $auth -or -not $auth.AccountId) { continue }
            $id = [string]$auth.AccountId
            if ($seenIds.ContainsKey($id)) { continue }
            $seenIds[$id] = $true
            $isLegacy = ($file.FullName -ieq $legacyPath)
            $fp = Get-AccountFingerprint -AccountId $id -Prefix 'acct'
            $rowId = if ($isLegacy) { 'workbuddy' } else { "workbuddy-$fp" }
            $auth | Add-Member -NotePropertyName RowId -NotePropertyValue $rowId -Force
            $auth | Add-Member -NotePropertyName Fingerprint -NotePropertyValue $fp -Force
            $list += $auth
        } catch { }
    }
    return @($list)
}

function Save-WorkBuddyLogin {
    param([Parameter(Mandatory)]$Auth, [string]$Root)
    # Revalidate before handing secrets to the existing current-user DPAPI store.
    if (-not (Test-WorkBuddySecret $Auth.AccountId)) { throw 'workbuddy-invalid-identity' }
    $credential = Convert-WorkBuddyCredential $Auth.Credential
    $legacyPath = Get-WorkBuddyAuthPath -Root $Root
    $existingFiles = @(Get-SecureSnapshotFiles -Provider 'workbuddy' -Root $Root)
    $acctKey = $Auth.AccountId
    if ($existingFiles.Count -eq 0 -or -not (Test-Path -LiteralPath $legacyPath)) {
        if ($existingFiles.Count -eq 0) { $acctKey = 'current' }
    } else {
        try {
            $legacyAuth = Read-WorkBuddyAuth -Path $legacyPath
            if ($legacyAuth -and [string]$legacyAuth.AccountId -eq [string]$Auth.AccountId) {
                $acctKey = 'current'
            }
        } catch {
            $acctKey = 'current'
        }
    }
    [void](Write-SecureSnapshot -Provider 'workbuddy' -AccountId $acctKey -Root $Root -Value @{
        AccountId = $Auth.AccountId; EnterpriseId = [string]$Auth.EnterpriseId; Credential = $credential
    })
}

function Update-WorkBuddyToken {
    param($Auth)
    $old = $Auth.Credential; $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    if ($old.RefreshExpiresAt -and [long]$old.RefreshExpiresAt -le $now) { throw 'workbuddy-auth-expired' }
    $headers = @{ Authorization = ('Bearer ' + $old.AccessToken); 'X-Refresh-Token' = $old.RefreshToken
        'X-Auth-Refresh-Source' = 'plugin'; 'X-Domain' = $old.Domain; 'X-User-Id' = $Auth.AccountId }
    if ($Auth.EnterpriseId) { $headers['X-Enterprise-Id'] = $Auth.EnterpriseId; $headers['X-Tenant-Id'] = $Auth.EnterpriseId }
    $payload = Invoke-WorkBuddyRest -Method Post -Path '/v2/plugin/auth/token/refresh' -Headers $headers
    if ($payload.code -notin @(0, 200) -or -not $payload.data) { throw 'workbuddy-auth-expired' }
    foreach ($identity in @($payload.data, $payload.data.account)) {
        if (-not $identity) { continue }
        if ($identity.domain -and $identity.domain -cne $old.Domain) { throw 'workbuddy-account-changed' }
        if (($identity.uid -and $identity.uid -cne $Auth.AccountId) -or
                ($identity.userId -and $identity.userId -cne $Auth.AccountId) -or
                ($null -ne $identity.enterpriseId -and [string]$identity.enterpriseId -cne $Auth.EnterpriseId)) { throw 'workbuddy-account-changed' }
    }
    $Auth.Credential = Convert-WorkBuddyCredential -Raw $payload.data -Previous $old
    # The caller holds the same file lock used by login/logout, preventing stale writes.
    Write-SecureSnapshotLocked -Path $Auth.Path -Value $Auth
    return $Auth
}

function Get-WorkBuddyBilling {
    param($Auth)
    $credential = $Auth.Credential
    $headers = @{ Authorization = ('Bearer ' + $credential.AccessToken); 'X-User-Id' = $Auth.AccountId; 'X-Domain' = $credential.Domain }
    if ($Auth.EnterpriseId) {
        $headers['X-Enterprise-Id'] = $Auth.EnterpriseId; $headers['X-Tenant-Id'] = $Auth.EnterpriseId
        $payload = Invoke-WorkBuddyRest -Method Post -Path '/v2/billing/meter/get-enterprise-user-usage' -Headers $headers
        if ($null -ne $payload.code -and $payload.code -notin @(0, 200)) { throw 'workbuddy-bad-payload' }
        return Convert-WorkBuddyCredits -Payload $payload -Enterprise
    }
    $packages = @(); $now = [datetime]::UtcNow.AddHours(8); $watch = [Diagnostics.Stopwatch]::StartNew()
    for ($page = 1; $page -le 10; $page++) {
        if ($watch.Elapsed.TotalSeconds -ge 28) { throw 'workbuddy-timeout' }
        $payload = Invoke-WorkBuddyRest -Method Post -Path '/v2/billing/meter/get-user-resource' -Headers $headers -Body @{
            PageNumber = $page; PageSize = 100; ProductCode = 'p_tcaca'; Status = @(0, 3)
            PackageEndTimeRangeBegin = $now.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
            PackageEndTimeRangeEnd = $now.AddYears(100).ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture)
        }
        if ($null -ne $payload.code -and $payload.code -notin @(0, 200)) { throw 'workbuddy-bad-payload' }
        $batch = Get-WorkBuddyPackages $payload; $packages += $batch
        if ($batch.Count -lt 100) { return Convert-WorkBuddyCredits -Payload ([pscustomobject]@{ Accounts = $packages }) }
    }
    throw 'workbuddy-too-many-packages'
}

function Get-WorkBuddyUsageSnapshot {
    param([string]$Path = (Get-WorkBuddyAuthPath), [switch]$IncludeDaily)
    return Invoke-SecureSnapshotFileLock -Path $Path -Action {
        $auth = Read-WorkBuddyAuth -Path $Path
        $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
        $renewed = $false
        if ($auth.Credential.ExpiresAt -and [long]$auth.Credential.ExpiresAt -le ($now + 60000)) {
            $auth = Update-WorkBuddyToken $auth; $renewed = $true
        }
        try { $usage = Get-WorkBuddyBilling $auth } catch {
            if (-not $renewed -and $_.Exception.Message -eq 'HTTP 401') {
                $auth = Update-WorkBuddyToken $auth
                $usage = Get-WorkBuddyBilling $auth
            } else { throw }
        }
        if ($IncludeDaily) {
            $daily = $null
            try { $daily = Get-WorkBuddyDailyUsage -Auth $auth } catch { }
            $usage | Add-Member -NotePropertyName DailyUsed -NotePropertyValue $(if ($daily) { $daily.Used } else { $null })
            $usage | Add-Member -NotePropertyName DailyDate -NotePropertyValue $(if ($daily) { $daily.Date } else { '' })
        }
        return $usage
    }
}

function Convert-WorkBuddyDailyPage {
    param($Payload, [string]$Date)
    if ($Payload.code -notin @(0,200)) { throw 'workbuddy-daily-unavailable' }
    $data = $Payload.data
    $total = ConvertTo-WorkBuddyNumber $data.total
    if ($null -eq $total -or $total -lt 0 -or $total -ne [Math]::Floor($total) -or
            $null -eq $data.data -or $data.data -isnot [array] -or $total -lt $data.data.Count) { throw 'workbuddy-daily-bad-payload' }
    $records = @()
    foreach ($item in $data.data) {
        $credit = ConvertTo-WorkBuddyNumber $item.credit
        if ($null -eq $credit -or $credit -lt 0 -or -not (Test-WorkBuddySecret $item.requestId)) { throw 'workbuddy-daily-bad-payload' }
        $text = [string]$item.requestTime
        try {
            if ($text -match '^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$') {
                $stamp = [DateTimeOffset]::ParseExact(($text + ' +08:00'), 'yyyy-MM-dd HH:mm:ss zzz', [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None)
            } elseif ($text -match '(?:Z|[+-]\d{2}:\d{2})$') {
                $stamp = [DateTimeOffset]::Parse($text, [Globalization.CultureInfo]::InvariantCulture, [Globalization.DateTimeStyles]::None)
            } else { throw 'invalid time' }
        } catch { throw 'workbuddy-daily-bad-payload' }
        if ($stamp.ToOffset([TimeSpan]::FromHours(8)).ToString('yyyy-MM-dd') -ne $Date) { throw 'workbuddy-daily-bad-payload' }
        # Keep only billing facts; prompts and model-input fields never leave this parser.
        $records += [pscustomobject]@{ Id = [string]$item.requestId; Credit = $credit; Time = $stamp.ToUnixTimeMilliseconds() }
    }
    return [pscustomobject]@{ Total = [long]$total; Records = $records }
}

function Get-WorkBuddyDailyUsage {
    param($Auth, [datetimeoffset]$Now = ([datetimeoffset]::UtcNow))
    $date = $Now.ToOffset([TimeSpan]::FromHours(8)).ToString('yyyy-MM-dd')
    $headers = @{ Authorization = ('Bearer ' + $Auth.Credential.AccessToken); 'X-User-Id' = $Auth.AccountId; 'X-Domain' = $Auth.Credential.Domain }
    if ($Auth.EnterpriseId) { $headers['X-Enterprise-Id'] = $Auth.EnterpriseId; $headers['X-Tenant-Id'] = $Auth.EnterpriseId }
    $seen = @{}; $sum = 0.0; $watch = [Diagnostics.Stopwatch]::StartNew()
    for ($page = 1; $page -le 50; $page++) {
        if ($watch.Elapsed.TotalSeconds -gt 8) { throw 'workbuddy-daily-timeout' }
        $payload = Invoke-WorkBuddyRest -Method Post -Path '/billing/meter/get-user-request-usage' -Headers $headers -TimeoutSec 4 -Body @{
            startTime = ($date + ' 00:00:00'); endTime = ($date + ' 23:59:59'); timezone = 'Asia/Shanghai'; pageNum = $page; pageSize = 100
        }
        $batch = Convert-WorkBuddyDailyPage -Payload $payload -Date $date
        $added = 0
        foreach ($record in $batch.Records) {
            if ($seen.ContainsKey($record.Id)) {
                $old = $seen[$record.Id]
                if ($old.Credit -ne $record.Credit -or $old.Time -ne $record.Time) { throw 'workbuddy-daily-bad-payload' }
                continue
            }
            $seen[$record.Id] = $record; $sum += $record.Credit; $added++
        }
        if ($seen.Count -ge $batch.Total) { return [pscustomobject]@{ Date = $date; Used = $sum; Count = $seen.Count } }
        if ($batch.Records.Count -eq 0 -or $added -eq 0) { throw 'workbuddy-daily-incomplete' }
    }
    throw 'workbuddy-daily-incomplete'
}
