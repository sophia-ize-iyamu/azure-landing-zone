<#
.SYNOPSIS
    Removes the landing zone (resource groups, policy assignments and budget) to stop charges after a demo.

.DESCRIPTION
    Asks for confirmation before deleting anything. Use -WhatIf to list what would be removed. Key Vault stays in
    a soft-deleted state for 7 days; in production, purge protection prevents an early purge.

.EXAMPLE
    ./scripts/Remove-LandingZone.ps1 -Prefix lz -EnvironmentName dev -WhatIf
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
    [ValidatePattern('^[a-z0-9]{2,6}$')]
    [string]$Prefix = 'lz',

    [ValidateSet('dev', 'test', 'prod')]
    [string]$EnvironmentName = 'dev'
)

$ErrorActionPreference = 'Stop'
$context = Get-AzContext
if (-not $context) { throw 'Run Connect-AzAccount first.' }
$scope = "/subscriptions/$($context.Subscription.Id)"

# Workload and shared first: their private endpoints sit in the network resource group's subnet.
foreach ($rgName in @("rg-$Prefix-workload-$EnvironmentName", "rg-$Prefix-shared-$EnvironmentName", "rg-$Prefix-network-$EnvironmentName")) {
    if (Get-AzResourceGroup -Name $rgName -ErrorAction SilentlyContinue) {
        if ($PSCmdlet.ShouldProcess($rgName, 'Remove resource group')) {
            Remove-AzResourceGroup -Name $rgName -Force | Out-Null
            Write-Host "Removed $rgName"
        }
    }
}

foreach ($assignment in @(Get-AzPolicyAssignment -Scope $scope | Where-Object { $_.Name -like "$Prefix-*" })) {
    if ($PSCmdlet.ShouldProcess($assignment.Name, 'Remove policy assignment')) {
        Remove-AzPolicyAssignment -Name $assignment.Name -Scope $scope | Out-Null
        Write-Host "Removed policy assignment $($assignment.Name)"
    }
}

$budgetName = "budget-$Prefix-$EnvironmentName"
if (Get-AzConsumptionBudget -Name $budgetName -ErrorAction SilentlyContinue) {
    if ($PSCmdlet.ShouldProcess($budgetName, 'Remove budget')) {
        Remove-AzConsumptionBudget -Name $budgetName | Out-Null
        Write-Host "Removed $budgetName"
    }
}
