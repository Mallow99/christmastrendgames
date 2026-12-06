param(
    [Parameter(ValueFromRemainingArguments = $true)]
    [string[]]$ExtraArgs
)

$LoopScript = Join-Path $PSScriptRoot "loop.ps1"
& $LoopScript check --full @ExtraArgs
exit $LASTEXITCODE
