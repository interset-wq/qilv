[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Version,

    [int]$Build = 0
)

$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $PSScriptRoot

if ($Version -notmatch '^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?$') {
    throw "Invalid version '$Version'. Expected SemVer like 2.0.0 or 2.0.0-rc.1."
}

$versionGoPath = Join-Path $repositoryRoot "backend\internal\version\version.go"
$pubspecPath = Join-Path $repositoryRoot "app\pubspec.yaml"
$changelogPath = Join-Path $repositoryRoot "CHANGELOG.md"

function Write-Utf8Lf([string]$Path, [string]$Content) {
    $normalized = $Content -replace "`r`n", "`n"
    [System.IO.File]::WriteAllText($Path, $normalized, [System.Text.UTF8Encoding]::new($false))
}

$versionGo = [System.IO.File]::ReadAllText($versionGoPath)
if ($versionGo -notmatch 'const Version = "[^"]+"') {
    throw "Could not find the shared version constant in $versionGoPath."
}
$versionGo = $versionGo -replace 'const Version = "[^"]+"', "const Version = `"$Version`""

$pubspec = [System.IO.File]::ReadAllText($pubspecPath)
if ($pubspec -notmatch '(?m)^version:\s*[^\s+]+\+(\d+)\s*$') {
    throw "Could not find a 'version: x.y.z+build' line in $pubspecPath."
}
$currentBuild = [int]$Matches[1]
if ($Build -eq 0) {
    $Build = $currentBuild + 1
}
if ($Build -le $currentBuild) {
    throw "Build number must increase (current $currentBuild, requested $Build)."
}
$pubspec = [regex]::Replace($pubspec, '(?m)^version:[^\r\n]*', "version: $Version+$Build", 1)

$changelog = [System.IO.File]::ReadAllText($changelogPath)
$headingPattern = '(?m)^## v?' + [regex]::Escape($Version) + '(?:\s|$)'
if ($changelog -notmatch $headingPattern) {
    $entry = "## v$Version — Release notes`n`n- Summarize the user-visible changes before tagging.`n`n"
    $firstHeading = $changelog.IndexOf("## v")
    if ($firstHeading -ge 0) {
        $changelog = $changelog.Insert($firstHeading, $entry)
    } else {
        $changelog = $changelog.TrimEnd() + "`n`n" + $entry
    }
    Write-Utf8Lf $changelogPath $changelog
}

Write-Utf8Lf $versionGoPath $versionGo
Write-Utf8Lf $pubspecPath $pubspec
Write-Host "Updated shared version to $Version (build $Build)."
