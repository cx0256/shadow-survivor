# Run this script yourself when you want a visible game window.
# Validation during automated work uses the separate headless QA command.
$ErrorActionPreference = 'Stop'

$runtimeRoot = Join-Path $env:USERPROFILE '.taptap-maker\mcp-runtime'
if (-not (Test-Path -LiteralPath $runtimeRoot)) {
    throw 'TapTap Maker runtime root is missing. Run `taptap-maker upgrade` first.'
}
$latestDir = Get-ChildItem -LiteralPath $runtimeRoot -Directory |
    Where-Object { Test-Path -LiteralPath (Join-Path $_.FullName 'dist\maker.js') } |
    Sort-Object {
        $core = ($_.Name -split '-')[0]
        [Version]($core + $(if (($core -split '\.').Count -lt 3) { '.0' } else { '' }))
    } |
    Select-Object -Last 1

if (-not $latestDir) {
    throw 'No valid TapTap Maker runtime found under .taptap-maker\mcp-runtime.'
}
$makerEntry = Join-Path $latestDir.FullName 'dist\maker.js'

$nvmNode = Join-Path $env:LOCALAPPDATA 'Author Software\nvm\installs\v22.23.4\node.exe'
$codexNode = Join-Path $env:USERPROFILE '.cache\codex-runtimes\codex-primary-runtime\dependencies\node\bin\node.exe'
if (Test-Path -LiteralPath $nvmNode) { $gameNode = $nvmNode }
elseif (Test-Path -LiteralPath $codexNode) { $gameNode = $codexNode }
else { $gameNode = (Get-Command node -ErrorAction Stop).Source }

$statusText = & $gameNode $makerEntry preview status --target-dir $PSScriptRoot --json
if ($LASTEXITCODE -ne 0) { throw 'Could not inspect the local preview.' }
$status = $statusText | ConvertFrom-Json
if ($status.process_alive) {
    Write-Host "The game is already running (Maker $($latestDir.Name)). Close its window before starting another session."
    exit 0
}
& $gameNode $makerEntry preview start --target-dir $PSScriptRoot --json
exit $LASTEXITCODE
