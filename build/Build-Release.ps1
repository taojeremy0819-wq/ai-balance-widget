# Build script for AI Balance Widget: compiles launcher, uninstaller, portable zip, and single-file Setup exe.
param(
    [string]$Version = '1.1.0'
)
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$appDir = Join-Path $repoRoot 'app'
$distDir = Join-Path $repoRoot 'dist'
$stageDir = Join-Path $repoRoot 'build\_stage'
$payloadZip = Join-Path $repoRoot 'build\payload.zip'
$iconPath = Join-Path $appDir 'app.ico'

$csc = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) {
    throw "未找到 .NET Framework C# 编译器: $csc"
}

Write-Host '==> 1/5 AST syntax check...'
$psFiles = Get-ChildItem -LiteralPath $appDir -Filter '*.ps1' -File
foreach ($f in $psFiles) {
    $tokens = $null; $errs = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errs)
    if ($errs -and $errs.Count -gt 0) {
        throw ("Syntax error in $($f.Name): " + $errs[0].Message)
    }
}

Write-Host '==> 2/5 Bilingual JSON key check...'
$zh = Get-Content (Join-Path $appDir 'strings\zh-CN.json') -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
$en = Get-Content (Join-Path $appDir 'strings\en-US.json') -Raw -Encoding utf8 | ConvertFrom-Json -AsHashtable
$onlyZh = @($zh.Keys | Where-Object { -not $en.ContainsKey($_) })
$onlyEn = @($en.Keys | Where-Object { -not $zh.ContainsKey($_) })
if ($onlyZh.Count -gt 0 -or $onlyEn.Count -gt 0) {
    throw "JSON key mismatch: onlyZh=($($onlyZh -join ',')) onlyEn=($($onlyEn -join ','))"
}

Write-Host '==> 3/5 Privacy safety scan...'
$forbidden = @(
    '[A-Za-z0-9._%+-]+@(?!example\.com\b)[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
    'sk-[A-Za-z0-9]{12,}',
    'eyJ[A-Za-z0-9_-]{20,}',
    'Bearer\s+[A-Za-z0-9._-]{20,}',
    'ghp_[A-Za-z0-9]{15,}',
    'gho_[A-Za-z0-9]{15,}',
    'C:\\Users\\[^\\]+'
)
$scanTargets = @(Get-ChildItem -LiteralPath $appDir -Recurse -File | Where-Object { $_.Extension -in @('.ps1', '.vbs', '.json') })
foreach ($file in $scanTargets) {
    $text = [IO.File]::ReadAllText($file.FullName, [Text.Encoding]::UTF8)
    foreach ($pat in $forbidden) {
        if ([regex]::IsMatch($text, $pat)) {
            throw "Privacy scan blocked build: pattern '$pat' matched in $($file.FullName)"
        }
    }
}

Write-Host '==> 4/5 Compiling launcher & uninstaller...'
if (Test-Path -LiteralPath $distDir) { Remove-Item -LiteralPath $distDir -Recurse -Force }
if (Test-Path -LiteralPath $stageDir) { Remove-Item -LiteralPath $stageDir -Recurse -Force }
if (Test-Path -LiteralPath $payloadZip) { Remove-Item -LiteralPath $payloadZip -Force }
New-Item -ItemType Directory -Path $distDir, "$stageDir\app\strings" -Force | Out-Null

$launcherExe = Join-Path $stageDir 'AIUsageWidget.exe'
$uninstallExe = Join-Path $stageDir 'Uninstall.exe'

& $csc /nologo /optimize+ /target:winexe /platform:anycpu /win32icon:"$iconPath" /out:"$launcherExe" `
    /r:System.Windows.Forms.dll /r:System.Drawing.dll (Join-Path $PSScriptRoot 'Launcher.cs')
if ($LASTEXITCODE -ne 0) { throw 'Failed to compile Launcher.cs' }

& $csc /nologo /optimize+ /target:winexe /platform:anycpu /win32icon:"$iconPath" /out:"$uninstallExe" `
    /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Management.dll (Join-Path $PSScriptRoot 'Uninstaller.cs')
if ($LASTEXITCODE -ne 0) { throw 'Failed to compile Uninstaller.cs' }

# Copy clean app files and docs into staging folder
Get-ChildItem -LiteralPath $appDir -File | Where-Object { $_.Extension -in @('.ps1', '.vbs', '.ico') } |
    Copy-Item -Destination "$stageDir\app" -Force
Copy-Item -LiteralPath "$appDir\strings\zh-CN.json" -Destination "$stageDir\app\strings\zh-CN.json" -Force
Copy-Item -LiteralPath "$appDir\strings\en-US.json" -Destination "$stageDir\app\strings\en-US.json" -Force
foreach ($doc in @('README.md', 'README.zh-CN.md', 'LICENSE', 'THIRD_PARTY_NOTICES.md')) {
    $docPath = Join-Path $repoRoot $doc
    if (Test-Path -LiteralPath $docPath -PathType Leaf) {
        Copy-Item -LiteralPath $docPath -Destination $stageDir -Force
    }
}

Write-Host '==> 5/5 Packaging portable zip & single-file Setup exe...'
$portableZip = Join-Path $distDir "AIUsageWidget-Portable-v$Version.zip"
$setupExe = Join-Path $distDir "AIUsageWidget-Setup-v$Version.exe"

Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory($stageDir, $portableZip, [System.IO.Compression.CompressionLevel]::Optimal, $false)
Copy-Item -LiteralPath $portableZip -Destination $payloadZip -Force

$netFxDir = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319'
& $csc /nologo /optimize+ /target:winexe /platform:anycpu /win32icon:"$iconPath" /out:"$setupExe" `
    /resource:"$payloadZip,AIUsageWidget.payload.zip" `
    /r:System.Windows.Forms.dll /r:System.Drawing.dll /r:System.Management.dll `
    /r:"$netFxDir\System.IO.Compression.dll" /r:"$netFxDir\System.IO.Compression.FileSystem.dll" `
    (Join-Path $PSScriptRoot 'Installer.cs')
if ($LASTEXITCODE -ne 0) { throw 'Failed to compile Installer.cs' }

# Clean temporary files
Remove-Item -LiteralPath $payloadZip -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath $stageDir -Recurse -Force -ErrorAction SilentlyContinue

# SHA-256 checksums
$sums = @()
foreach ($artifact in @($setupExe, $portableZip)) {
    $hash = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
    $sums += "$hash  $(Split-Path -Leaf $artifact)"
}
[IO.File]::WriteAllText((Join-Path $distDir 'SHA256SUMS.txt'), (($sums -join "`n") + "`n"), [Text.UTF8Encoding]::new($false))

Write-Host "Build completed successfully:"
Get-ChildItem -LiteralPath $distDir -File | Format-Table Name, Length
