$ErrorActionPreference = "Stop"
$repositoryRoot = Split-Path -Parent $PSScriptRoot

function Invoke-CheckStep([string]$Name, [scriptblock]$Step) {
    Write-Host "==> $Name"
    & $Step
    if ($LASTEXITCODE -ne 0) {
        throw "$Name failed with exit code $LASTEXITCODE"
    }
}

Push-Location (Join-Path $repositoryRoot "backend")
try {
    Write-Host "==> gofmt"
    $unformatted = & gofmt -l .
    if ($LASTEXITCODE -ne 0) {
        throw "gofmt failed with exit code $LASTEXITCODE"
    }
    if ($unformatted) {
        throw "gofmt needed: $($unformatted -join ', ')"
    }
    Invoke-CheckStep "go vet" { go vet ./... }
    Invoke-CheckStep "go test" { go test ./... }
}
finally {
    Pop-Location
}

Push-Location (Join-Path $repositoryRoot "app")
try {
    Invoke-CheckStep "dart format" {
        dart format --output=none --set-exit-if-changed lib test
    }
    Invoke-CheckStep "flutter analyze" { flutter analyze }
    Invoke-CheckStep "flutter test" { flutter test }
}
finally {
    Pop-Location
}

Invoke-CheckStep "line limits" {
    python (Join-Path $repositoryRoot "scripts\check_line_limits.py")
}

Write-Host "All checks passed."
