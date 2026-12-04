param(
    [string]$PluginPath = 'C:\ProgramData\aviutl2\Plugin\SYNC_StepScene\SYNC_StepScene.auf2',
    [string]$ImageDirectory,
    [switch]$Sequence
)

# 本番 AUF2 を検査 EXE から読み込む。
$ErrorActionPreference = 'Stop'
$PluginPath = (Resolve-Path -LiteralPath $PluginPath).ProviderPath
if ($ImageDirectory) { $ImageDirectory = [IO.Path]::GetFullPath($ImageDirectory) }
if ($Sequence -and -not $ImageDirectory) { throw 'Sequence requires ImageDirectory.' }
$projectDirectory = Split-Path -Parent $PSScriptRoot
$outputDirectory = Join-Path $projectDirectory 'Win64\Verification'
$dcuDirectory = Join-Path $outputDirectory 'DCU'
New-Item -ItemType Directory -Path $dcuDirectory -Force | Out-Null
$delphi = 'C:\Program Files (x86)\Embarcadero\Studio\37.0'
$libraryDirectory = Join-Path $delphi 'lib\Win64\release'
Push-Location $PSScriptRoot
try {
    & (Join-Path $delphi 'bin\dcc64.exe') '--no-config' '-B' '-Q' '-TX.exe' '-NSSystem;Winapi;Vcl' `
        "-U$libraryDirectory;$libraryDirectory\JA" "-E$outputDirectory" "-NU$dcuDirectory" 'StepScene_RenderTests.dpr'
    if ($LASTEXITCODE -ne 0) { throw 'StepScene verification build failed.' }
    $arguments = @($PluginPath)
    if ($ImageDirectory) { $arguments += $ImageDirectory }
    if ($Sequence) { $arguments += '--sequence' }
    & (Join-Path $outputDirectory 'StepScene_RenderTests.exe') @arguments
    if ($LASTEXITCODE -ne 0) { throw 'Production AUF2 verification failed.' }
}
finally { Pop-Location }
