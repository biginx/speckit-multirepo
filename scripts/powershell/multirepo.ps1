#!/usr/bin/env pwsh
# Thin PowerShell wrapper for the multirepo extension. All logic lives in the
# cross-platform Python engine so behaviour is identical on every platform.
# Usage: multirepo.ps1 <init|branch|status|commit|sync-constitution> [args...]

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$engine = Join-Path $scriptDir "../python/multirepo.py"

if (-not (Test-Path $engine)) {
    Write-Error "[multirepo] engine not found at $engine"
    exit 2
}

$py = if (Get-Command python3 -ErrorAction SilentlyContinue) { "python3" } else { "python" }
& $py $engine @args
exit $LASTEXITCODE
