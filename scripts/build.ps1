param(
    [string]$Output = ""
)

$ErrorActionPreference = "Stop"
$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$pyArgs = @((Join-Path $scriptDir "build.py"))
if ($Output -ne "") {
    $pyArgs += @("-o", $Output)
}

& python @pyArgs
if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
}
