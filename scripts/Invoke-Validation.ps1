<#
.SYNOPSIS
    Local equivalent of the pipeline's Validate stage: compiles Bicep to ARM, lints it and runs the Pester tests.

.EXAMPLE
    ./scripts/Invoke-Validation.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$bicepFile = Join-Path $root 'bicep/main.bicep'
$armDir = Join-Path $root 'arm'
$armFile = Join-Path $armDir 'main.json'
New-Item -ItemType Directory -Force -Path $armDir | Out-Null

if (Get-Command bicep -ErrorAction SilentlyContinue) {
    bicep build $bicepFile --outfile $armFile
    if ($LASTEXITCODE -ne 0) { throw 'bicep build failed' }
    bicep lint $bicepFile
}
elseif (Get-Command az -ErrorAction SilentlyContinue) {
    az bicep build --file $bicepFile --outfile $armFile
    if ($LASTEXITCODE -ne 0) { throw 'az bicep build failed' }
    az bicep lint --file $bicepFile
}
else {
    throw 'Install the Bicep CLI (winget install Microsoft.Bicep) or the Azure CLI.'
}

$pester = Get-Module -ListAvailable Pester | Sort-Object Version -Descending | Select-Object -First 1
if (-not $pester -or $pester.Version.Major -lt 5) {
    throw 'Pester 5 is required: Install-Module Pester -MinimumVersion 5.5.0 -Scope CurrentUser -Force -SkipPublisherCheck'
}
Import-Module Pester -MinimumVersion 5.0.0
$config = New-PesterConfiguration
$config.Run.Path = Join-Path $root 'tests'
$config.Run.Exit = $true
$config.Output.Verbosity = 'Detailed'
Invoke-Pester -Configuration $config
