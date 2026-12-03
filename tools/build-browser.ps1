[CmdletBinding()]
param(
    [Parameter(Mandatory)] [string]$EmsdkDirectory,
    [string]$BuildDirectory = '',
    [string]$CMake = 'cmake',
    [string]$Ninja = 'ninja',
    [string]$Python = 'python',
    [ValidateRange(1, 32)] [int]$Jobs = 8,
    [string]$Endpoint = '127.0.0.1:7174:860',
    [Parameter(Mandatory)] [string]$PublicKeyFile,
    [ValidateSet('dev', 'prod')] [string]$Channel = 'dev'
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$sdk = (Resolve-Path -LiteralPath $EmsdkDirectory).Path
$publicKey = (Resolve-Path -LiteralPath $PublicKeyFile).Path
if (!$BuildDirectory) { $BuildDirectory = Join-Path $root 'out/build/browser' }
$build = [IO.Path]::GetFullPath($BuildDirectory)
$cmakePath = (Get-Command $CMake -CommandType Application | Select-Object -First 1).Source
$ninjaPath = (Get-Command $Ninja -CommandType Application | Select-Object -First 1).Source
$pythonPath = (Get-Command $Python -CommandType Application | Select-Object -First 1).Source

. (Join-Path $sdk 'emsdk_env.ps1')
& (Join-Path $sdk 'upstream/emscripten/embuilder.exe') build zlib
if ($LASTEXITCODE) { throw 'Emscripten could not build zlib.' }
$toolchain = Join-Path $sdk 'upstream/emscripten/cmake/Modules/Platform/Emscripten.cmake'
$configure = @(
    '-S', $root, '-B', $build, '-G', 'Ninja',
    '-DCMAKE_BUILD_TYPE=Release', "-DCMAKE_TOOLCHAIN_FILE=$toolchain",
    "-DCMAKE_MAKE_PROGRAM=$ninjaPath", "-DPython3_EXECUTABLE=$pythonPath",
    "-DDEFAULT_SERVER_ENDPOINT=$Endpoint", "-DUPDATER_CHANNEL=$Channel",
    "-DSERVER_RSA_PUBLIC_KEY_FILE=$publicKey"
)
& $cmakePath @configure
if ($LASTEXITCODE) { throw 'Browser configuration failed.' }
& $cmakePath --build $build --target RookhavenBrowser --parallel $Jobs
if ($LASTEXITCODE) { throw 'Browser build failed.' }
Get-Item -LiteralPath @(
    (Join-Path $build 'RookhavenBrowser.js'),
    (Join-Path $build 'RookhavenBrowser.wasm'),
    (Join-Path $build 'RookhavenBrowser.data')
) | Select-Object Name, Length, FullName
