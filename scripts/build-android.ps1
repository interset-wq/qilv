[CmdletBinding()]
param(
    [ValidateSet("x86_64", "arm64-v8a", "armeabi-v7a")]
    [string]$Architecture = "x86_64",

    [ValidateSet("debug", "profile", "release")]
    [string]$Mode = "debug",

    [ValidateSet("apk", "aab")]
    [string]$Format = "apk",

    [string]$OutputDirectory = ""
)

$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $PSScriptRoot

$flutterTargetPlatform = switch ($Architecture) {
    "x86_64" { "android-x64" }
    "arm64-v8a" { "android-arm64" }
    "armeabi-v7a" { "android-arm" }
}

if ($Mode -eq "release") {
    $required = @(
        "QILV_ANDROID_KEYSTORE",
        "QILV_ANDROID_KEYSTORE_PASSWORD",
        "QILV_ANDROID_KEY_ALIAS",
        "QILV_ANDROID_KEY_PASSWORD"
    )
    $missing = @($required | Where-Object { [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($_)) })
    if ($missing.Count -gt 0) {
        throw "Release builds require signing environment variables: $($missing -join ', ')."
    }
}

Push-Location (Join-Path $repositoryRoot "app")
try {
    if ($Format -eq "aab") {
        & flutter build appbundle "--target-platform=$flutterTargetPlatform" "--$Mode"
        if ($LASTEXITCODE -ne 0) {
            throw "Flutter AAB build failed with exit code $LASTEXITCODE."
        }
        $artifactPath = Join-Path $repositoryRoot "app\build\app\outputs\bundle\$Mode\app-$Mode.aab"
    } else {
        & flutter build apk "--target-platform=$flutterTargetPlatform" "--$Mode"
        if ($LASTEXITCODE -ne 0) {
            throw "Flutter APK build failed with exit code $LASTEXITCODE."
        }
        $artifactPath = Join-Path $repositoryRoot "app\build\app\outputs\flutter-apk\app-$Mode.apk"
    }

    if (-not (Test-Path $artifactPath)) {
        throw "Build output was not found: $artifactPath"
    }
    if ($OutputDirectory) {
        New-Item -ItemType Directory -Force -Path $OutputDirectory | Out-Null
        $destination = Join-Path $OutputDirectory (Split-Path $artifactPath -Leaf)
        Copy-Item -Force $artifactPath $destination
        $artifactPath = $destination
    }
    Write-Host "Built $Architecture $Format ($Mode): $artifactPath"
}
finally {
    Pop-Location
}
