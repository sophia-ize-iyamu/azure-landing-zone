<#
.SYNOPSIS
    Checks a deployed landing zone against its security controls and exits with code 1 if any check fails.

.DESCRIPTION
    Runs after deployment (in the pipeline or by hand after Connect-AzAccount). It reads the live resources with
    the Az PowerShell modules, so it catches drift that the template tests cannot see, such as a setting changed
    in the portal.

.EXAMPLE
    ./scripts/Test-LandingZone.ps1 -Prefix lz -EnvironmentName dev
#>
[CmdletBinding()]
param(
    [ValidatePattern('^[a-z0-9]{2,6}$')]
    [string]$Prefix = 'lz',

    [ValidateSet('dev', 'test', 'prod')]
    [string]$EnvironmentName = 'dev'
)

$ErrorActionPreference = 'Stop'
$results = [System.Collections.Generic.List[object]]::new()

function Add-Check {
    param([string]$Name, [bool]$Passed, [string]$Detail = '')
    $results.Add([pscustomobject]@{ Check = $Name; Passed = $Passed; Detail = $Detail })
}

$context = Get-AzContext
if (-not $context) { throw 'Run Connect-AzAccount first.' }

$networkRg = "rg-$Prefix-network-$EnvironmentName"
$sharedRg = "rg-$Prefix-shared-$EnvironmentName"
$workloadRg = "rg-$Prefix-workload-$EnvironmentName"

foreach ($rgName in @($networkRg, $sharedRg, $workloadRg)) {
    $rg = Get-AzResourceGroup -Name $rgName -ErrorAction SilentlyContinue
    Add-Check "Resource group $rgName exists" ($null -ne $rg)
    if ($rg) {
        Add-Check "$rgName has an owner tag" ([bool]($rg.Tags -and $rg.Tags.ContainsKey('owner'))) "$($rg.Tags['owner'])"
        Add-Check "$rgName is in a Canadian region" ($rg.Location -in @('canadacentral', 'canadaeast')) $rg.Location
    }
}

$vault = Get-AzKeyVault -ResourceGroupName $sharedRg -ErrorAction SilentlyContinue | Select-Object -First 1
if ($vault) {
    $vault = Get-AzKeyVault -VaultName $vault.VaultName -ResourceGroupName $sharedRg
    Add-Check 'Key Vault public network access is disabled' ($vault.PublicNetworkAccess -eq 'Disabled') $vault.PublicNetworkAccess
    Add-Check 'Key Vault uses RBAC authorization' ([bool]$vault.EnableRbacAuthorization)
    Add-Check 'Key Vault soft delete is on' ([bool]$vault.EnableSoftDelete)
}
else {
    Add-Check 'Key Vault exists' $false
}

$account = Get-AzStorageAccount -ResourceGroupName $workloadRg -ErrorAction SilentlyContinue | Select-Object -First 1
if ($account) {
    Add-Check 'Storage minimum TLS version is 1.2' ($account.MinimumTlsVersion -eq 'TLS1_2') $account.MinimumTlsVersion
    Add-Check 'Storage allows HTTPS only' ([bool]$account.EnableHttpsTrafficOnly)
    Add-Check 'Storage blocks anonymous blob access' ($account.AllowBlobPublicAccess -eq $false)
    Add-Check 'Storage blocks shared key access' ($account.AllowSharedKeyAccess -eq $false)
    Add-Check 'Storage public network access is disabled' ($account.PublicNetworkAccess -eq 'Disabled') $account.PublicNetworkAccess
}
else {
    Add-Check 'Storage account exists' $false
}

$endpoints = @(Get-AzPrivateEndpoint -ErrorAction SilentlyContinue | Where-Object { $_.ResourceGroupName -in @($sharedRg, $workloadRg) })
Add-Check 'Private endpoints exist for Key Vault and Blob storage' ($endpoints.Count -ge 2) "$($endpoints.Count) found"

foreach ($nsg in @(Get-AzNetworkSecurityGroup -ResourceGroupName $networkRg -ErrorAction SilentlyContinue)) {
    $inbound = @($nsg.SecurityRules | Where-Object { $_.Direction -eq 'Inbound' })
    $denyAll = $inbound | Where-Object { $_.Access -eq 'Deny' -and $_.SourceAddressPrefix -contains '*' -and $_.DestinationPortRange -contains '*' }
    Add-Check "$($nsg.Name) ends with an explicit inbound deny-all" ($null -ne $denyAll)

    $openAdmin = $inbound | Where-Object {
        $_.Access -eq 'Allow' -and
        ($_.SourceAddressPrefix -contains '*' -or $_.SourceAddressPrefix -contains 'Internet') -and
        ($_.DestinationPortRange -contains '22' -or $_.DestinationPortRange -contains '3389' -or $_.DestinationPortRange -contains '*')
    }
    Add-Check "$($nsg.Name) has no SSH, RDP or any-port rule open to the internet" ($null -eq $openAdmin)
}

$scope = "/subscriptions/$($context.Subscription.Id)"
$assignments = @(Get-AzPolicyAssignment -Scope $scope -ErrorAction SilentlyContinue | Where-Object { $_.Name -like "$Prefix-*" })
Add-Check 'Landing zone policies are assigned at the subscription' ($assignments.Count -ge 4) "$($assignments.Count) assigned"

$results | Format-Table -AutoSize | Out-String -Width 200 | Write-Host

$failed = @($results | Where-Object { -not $_.Passed })
if ($failed.Count -gt 0) {
    Write-Host "$($failed.Count) of $($results.Count) checks failed." -ForegroundColor Red
    exit 1
}
Write-Host "All $($results.Count) checks passed." -ForegroundColor Green
