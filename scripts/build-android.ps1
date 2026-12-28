[CmdletBinding()]
param(
    [ValidateSet("x86_64", "arm64-v8a", "armeabi-v7a")]
    [string]$Architecture = "x86_64",

    [ValidateSet("debug", "profile", "release")]
    [string]$Mode = "debug"
)

$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $PSScriptRoot

$flutterTargetPlatform = switch ($Architecture) {
    "x86_64" { "android-x64" }
    "arm64-v8a" { "android-arm64" }
    "armeabi-v7a" { "android-arm" }
}

Push-Location (Join-Path $repositoryRoot "app")
try {
    & flutter build apk "--target-platform=$flutterTargetPlatform" "--$Mode"
    if ($LASTEXITCODE -ne 0) {
        throw "Flutter APK build failed with exit code $LASTEXITCODE."
    }

    $apkPath = Join-Path $repositoryRoot "app\build\app\outputs\flutter-apk\app-$Mode.apk"
    if (Test-Path $apkPath) {
        Write-Host "Built $Architecture APK: $apkPath"
    }
}
finally {
    Pop-Location
}
