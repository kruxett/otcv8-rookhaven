[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$BuildDirectory,
    [Parameter(Mandatory)] [string]$StageDirectory
)

$ErrorActionPreference = 'Stop'
$build = (Resolve-Path -LiteralPath $BuildDirectory).Path
$stage = [IO.Path]::GetFullPath($StageDirectory)
if (Test-Path -LiteralPath $stage) { throw 'Choose a new stage directory.' }

$manifest = Get-Content -LiteralPath (Join-Path $build 'generated/rookhaven_resources.json') -Raw | ConvertFrom-Json
if ($manifest.fingerprint -cnotmatch '^[a-f0-9]{64}$') { throw 'Invalid browser resource fingerprint.' }
$artifacts = [ordered]@{}
foreach ($name in @('RookhavenBrowser.data', 'RookhavenBrowser.js', 'RookhavenBrowser.wasm')) {
    $file = Get-Item -LiteralPath (Join-Path $build $name)
    if ($file.Length -le 0) { throw "Empty browser artifact $name." }
    $artifacts[$name] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
}

$assets = Join-Path $stage 'assets'
New-Item -ItemType Directory -Path $assets | Out-Null
foreach ($name in $artifacts.Keys) {
    $destination = Join-Path $assets $name
    Copy-Item -LiteralPath (Join-Path $build $name) -Destination $destination
    if ((Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant() -ne $artifacts[$name]) {
        throw "Browser artifact changed while staging $name. Wait for the build to finish and stage again."
    }
}
$release = [ordered]@{
    resourceFingerprint = $manifest.fingerprint
    artifacts = $artifacts
}
@($manifest.fingerprint, $artifacts['RookhavenBrowser.wasm']) |
    Set-Content -LiteralPath (Join-Path $stage 'browser_integrity_expected.txt') -Encoding ascii
$release | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $stage 'release.json') -Encoding utf8
$gatewayFiles = @('serve-browser-fixture.py', 'browser-loading-background.jpg')
foreach ($name in $gatewayFiles) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $name) -Destination (Join-Path $stage $name)
}
$mobileUi = Join-Path $stage 'mobile-ui'
New-Item -ItemType Directory -Path $mobileUi | Out-Null
$mobileArt = Join-Path (Split-Path $PSScriptRoot -Parent) 'data/images/game/mobile'
foreach ($name in @('attack.png', 'chat.png', 'use.png', 'keypad.png', 'keypad_pointer.png')) {
    Copy-Item -LiteralPath (Join-Path $mobileArt $name) -Destination (Join-Path $mobileUi $name)
}
$replyArt = Join-Path (Split-Path $mobileArt -Parent) 'reports/reply.png'
Copy-Item -LiteralPath $replyArt -Destination (Join-Path $mobileUi 'report-reply.png')
Get-Item -LiteralPath $stage
