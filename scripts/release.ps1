[CmdletBinding()]
param(
    [string]$Version = "",

    [ValidateSet("all", "windows", "android")]
    [string]$Platform = "all",

    [string[]]$AndroidArchitectures = @("arm64-v8a"),

    [ValidateSet("apk", "aab", "both")]
    [string]$AndroidFormat = "both",

    [switch]$SkipChecks
)

$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $PSScriptRoot

function Write-Utf8Lf([string]$Path, [string]$Content) {
    $normalized = $Content -replace "`r`n", "`n"
    [System.IO.File]::WriteAllText($Path, $normalized, [System.Text.UTF8Encoding]::new($false))
}

$versionGo = Get-Content (Join-Path $repositoryRoot "backend\internal\version\version.go") -Raw
if ($versionGo -notmatch 'const Version = "([^"]+)"') {
    throw "Could not read the shared version from version.go."
}
if (-not $Version) {
    $Version = $Matches[1]
}
if ($versionGo -notmatch ('const Version = "' + [regex]::Escape($Version) + '"')) {
    throw "Requested version $Version does not match backend/internal/version/version.go."
}
$pubspec = Get-Content (Join-Path $repositoryRoot "app\pubspec.yaml") -Raw
if ($pubspec -notmatch ('(?m)^version:\s*' + [regex]::Escape($Version) + '\+(\d+)\s*$')) {
    throw "app/pubspec.yaml version does not match $Version; run scripts/bump-version.ps1 first."
}

$outDir = Join-Path $repositoryRoot "dist\v$Version"
if (Test-Path $outDir) {
    Remove-Item -Recurse -Force $outDir
}
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

if (-not $SkipChecks) {
    & (Join-Path $PSScriptRoot "check.ps1")
    if ($LASTEXITCODE -ne 0) {
        throw "Repository checks failed with exit code $LASTEXITCODE."
    }
}

$changelog = Get-Content (Join-Path $repositoryRoot "CHANGELOG.md") -Raw
$notesMatch = [regex]::Match(
    $changelog,
    "(?ms)^## v?" + [regex]::Escape($Version) + "\b.*?(?=^## v|\z)"
)
if ($notesMatch.Success -and $notesMatch.Value.Trim().Length -gt 0) {
    Write-Utf8Lf (Join-Path $outDir "RELEASE_NOTES.md") ($notesMatch.Value.Trim() + "`n")
} else {
    Write-Warning "No CHANGELOG.md section found for $Version; writing a placeholder release note."
    Write-Utf8Lf (Join-Path $outDir "RELEASE_NOTES.md") "# QILV v$Version`n`nSee CHANGELOG.md for details.`n"
}

if ($Platform -eq "all" -or $Platform -eq "windows") {
    Push-Location (Join-Path $repositoryRoot "app")
    try {
        & flutter build windows --release
        if ($LASTEXITCODE -ne 0) {
            throw "Flutter Windows release build failed with exit code $LASTEXITCODE."
        }
    }
    finally {
        Pop-Location
    }
    $releaseDir = Join-Path $repositoryRoot "app\build\windows\x64\runner\Release"
    if (-not (Test-Path $releaseDir)) {
        throw "Windows release output not found at $releaseDir"
    }
    $stagingRoot = Join-Path $outDir "staging-windows"
    $stagingApp = Join-Path $stagingRoot "qilv-$Version-windows-x64"
    New-Item -ItemType Directory -Force -Path $stagingApp | Out-Null
    Copy-Item -Recurse -Force (Join-Path $releaseDir "*") $stagingApp
    foreach ($file in @("LICENSE", "THIRD_PARTY_NOTICES.md", "README.md", "README.en.md")) {
        $source = Join-Path $repositoryRoot $file
        if (Test-Path $source) {
            Copy-Item -Force $source $stagingApp
        }
    }
    foreach ($doc in @("provider-capabilities.md", "platform-support.md", "known-issues.md", "faq.md")) {
        $source = Join-Path $repositoryRoot "docs\$doc"
        if (Test-Path $source) {
            Copy-Item -Force $source (Join-Path $stagingApp $doc)
        }
    }
    $zipPath = Join-Path $outDir "qilv-$Version-windows-x64-portable.zip"
    Compress-Archive -Path $stagingApp -DestinationPath $zipPath -CompressionLevel Optimal
    Remove-Item -Recurse -Force $stagingRoot
    Write-Host "Packaged $zipPath"
}

if ($Platform -eq "all" -or $Platform -eq "android") {
    $missing = @(
        "QILV_ANDROID_KEYSTORE",
        "QILV_ANDROID_KEYSTORE_PASSWORD",
        "QILV_ANDROID_KEY_ALIAS",
        "QILV_ANDROID_KEY_PASSWORD"
    ) | Where-Object { [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($_)) }
    if ($missing.Count -gt 0) {
        throw "Android release signing environment variables are required: $($missing -join ', ')."
    }
    $formats = switch ($AndroidFormat) {
        "apk" { @("apk") }
        "aab" { @("aab") }
        "both" { @("apk", "aab") }
    }
    foreach ($architecture in $AndroidArchitectures) {
        foreach ($format in $formats) {
            & (Join-Path $PSScriptRoot "build-android.ps1") -Architecture $architecture -Mode release -Format $format
            if ($LASTEXITCODE -ne 0) {
                throw "Android $format build failed for $architecture."
            }
            $built = if ($format -eq "aab") {
                Join-Path $repositoryRoot "app\build\app\outputs\bundle\release\app-release.aab"
            } else {
                Join-Path $repositoryRoot "app\build\app\outputs\flutter-apk\app-release.apk"
            }
            if (-not (Test-Path $built)) {
                throw "Android artifact not found: $built"
            }
            $destination = Join-Path $outDir "qilv-$Version-android-$architecture.$format"
            Copy-Item -Force $built $destination
            Write-Host "Collected $destination"
        }
    }
}

$files = Get-ChildItem $outDir -File | Where-Object { $_.Name -ne "SHA256SUMS.txt" } | Sort-Object Name
$sums = foreach ($file in $files) {
    $hash = (Get-FileHash -Algorithm SHA256 $file.FullName).Hash.ToLowerInvariant()
    "$hash  $($file.Name)"
}
Write-Utf8Lf (Join-Path $outDir "SHA256SUMS.txt") (($sums -join "`n") + "`n")

Write-Host "Release artifacts for v$Version are in $outDir"
Get-ChildItem $outDir -File | Select-Object Name, Length
