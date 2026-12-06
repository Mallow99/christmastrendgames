param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$LoopArgs
)

$ErrorActionPreference = "Stop"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

Push-Location $RepoRoot
try {
    $env:PYTHONPATH = $RepoRoot
    $env:PYTHONUTF8 = "1"
    & py -3 -m tools.agent_loop.loop @LoopArgs
    exit $LASTEXITCODE
} finally {
    Pop-Location
}
