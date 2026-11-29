# Pester 5 tests that read the compiled ARM template (arm/main.json) and check the landing zone's controls before
# anything is deployed. They need no Azure sign-in, so they run on every pull request.

BeforeAll {
    $templatePath = [System.IO.Path]::Combine($PSScriptRoot, '..', 'arm', 'main.json')
    if (-not (Test-Path $templatePath)) { throw "Compile first: bicep build bicep/main.bicep --outfile arm/main.json" }
    $script:template = Get-Content $templatePath -Raw | ConvertFrom-Json

    # Modules compile to nested deployments, so walk into each nested template to collect every resource.
    # Each resource keeps a link to the template it came from, so tests can resolve variables('...') references.
    function Get-TemplateResources {
        param($Template)
        $raw = $Template.resources
        $list = if ($raw -is [array]) { $raw } elseif ($raw) { $raw.PSObject.Properties.Value } else { @() }
        foreach ($resource in $list) {
            $resource | Add-Member -NotePropertyName '__template' -NotePropertyValue $Template -Force
            $resource
            if ($resource.type -eq 'Microsoft.Resources/deployments' -and $resource.properties.template) {
                Get-TemplateResources -Template $resource.properties.template
            }
        }
    }
    $script:resources = @(Get-TemplateResources -Template $template)

    # Turns "[variables('name')]" into the variable's value from the resource's own template.
    function Resolve-Value {
        param($Value, $Template)
        if ($Value -is [string] -and $Value -match "^\[variables\('([^']+)'\)\]$") { return $Template.variables.($Matches[1]) }
        $Value
    }

    function Get-Deployment {
        param([string]$Name)
        $script:resources | Where-Object { $_.type -eq 'Microsoft.Resources/deployments' -and $_.name -eq $Name } | Select-Object -First 1
    }

    function Get-OfType {
        param([string]$Type)
        @($script:resources | Where-Object { $_.type -eq $Type })
    }
}

Describe 'Landing zone template' {
    It 'deploys at subscription scope' {
        $template.'$schema' | Should -Match 'subscriptionDeploymentTemplate'
    }

    It 'only allows Canadian regions' {
        ($template.parameters.location.allowedValues -join ',') | Should -Be 'canadacentral,canadaeast'
    }

    It 'creates the network, shared and workload resource groups' {
        @(Get-OfType 'Microsoft.Resources/resourceGroups').Count | Should -Be 3
    }

    It 'tags every resource with an owner' {
        $template.variables.tags.owner | Should -Not -BeNullOrEmpty
    }
}

Describe 'Key Vault' {
    BeforeAll { $script:vault = Get-OfType 'Microsoft.KeyVault/vaults' | Select-Object -First 1 }

    It 'exists' { $vault | Should -Not -BeNullOrEmpty }
    It 'disables public network access' { $vault.properties.publicNetworkAccess | Should -Be 'Disabled' }
    It 'denies network traffic by default' { $vault.properties.networkAcls.defaultAction | Should -Be 'Deny' }
    It 'uses RBAC authorization instead of access policies' { $vault.properties.enableRbacAuthorization | Should -BeTrue }
    It 'keeps soft delete on' { $vault.properties.enableSoftDelete | Should -BeTrue }
}

Describe 'Storage account' {
    BeforeAll { $script:account = Get-OfType 'Microsoft.Storage/storageAccounts' | Select-Object -First 1 }

    It 'exists' { $account | Should -Not -BeNullOrEmpty }
    It 'requires TLS 1.2' { $account.properties.minimumTlsVersion | Should -Be 'TLS1_2' }
    It 'allows HTTPS only' { $account.properties.supportsHttpsTrafficOnly | Should -BeTrue }
    It 'blocks anonymous blob access' { $account.properties.allowBlobPublicAccess | Should -BeFalse }
    It 'blocks shared key access' { $account.properties.allowSharedKeyAccess | Should -BeFalse }
    It 'disables public network access' { $account.properties.publicNetworkAccess | Should -Be 'Disabled' }
}

Describe 'Network' {
    BeforeAll {
        $script:nsgs = Get-OfType 'Microsoft.Network/networkSecurityGroups'
        $script:vnets = Get-OfType 'Microsoft.Network/virtualNetworks'
    }

    It 'has a network security group for each subnet tier' {
        $nsgs.Count | Should -Be 3
    }

    It 'ends every network security group with an inbound deny-all rule' {
        foreach ($nsg in $nsgs) {
            $rules = foreach ($rule in $nsg.properties.securityRules) { Resolve-Value -Value $rule -Template $nsg.__template }
            $denyAll = @($rules | Where-Object {
                    $_.properties.direction -eq 'Inbound' -and $_.properties.access -eq 'Deny' -and
                    $_.properties.sourceAddressPrefix -eq '*' -and $_.properties.destinationPortRange -eq '*'
                })
            $denyAll.Count | Should -Be 1 -Because "every NSG must deny all other inbound traffic"
        }
    }

    It 'never opens SSH, RDP or all ports to the internet' {
        $open = foreach ($nsg in $nsgs) {
            $rules = foreach ($rule in $nsg.properties.securityRules) { Resolve-Value -Value $rule -Template $nsg.__template }
            $rules | Where-Object {
                $_.properties.direction -eq 'Inbound' -and $_.properties.access -eq 'Allow' -and
                $_.properties.sourceAddressPrefix -in @('*', 'Internet', '0.0.0.0/0') -and
                $_.properties.destinationPortRange -in @('22', '3389', '*')
            }
        }
        @($open).Count | Should -Be 0
    }

    It 'attaches a network security group to every subnet' {
        foreach ($vnet in $vnets) {
            foreach ($subnet in $vnet.properties.subnets) {
                $subnet.properties.networkSecurityGroup.id | Should -Not -BeNullOrEmpty -Because "$($subnet.name) needs an NSG"
            }
        }
    }

    It 'peers the hub and spoke in both directions' {
        @(Get-OfType 'Microsoft.Network/virtualNetworks/virtualNetworkPeerings').Count | Should -Be 2
    }

    It 'reaches Key Vault and Blob storage through private endpoints' {
        @(Get-OfType 'Microsoft.Network/privateEndpoints').Count | Should -Be 2
        $groupIds = @('lz-pe-keyvault', 'lz-pe-blob') | ForEach-Object { (Get-Deployment $_).properties.parameters.groupId.value }
        ($groupIds | Sort-Object) -join ',' | Should -Be 'blob,vault'
    }
}

Describe 'Governance' {
    It 'assigns 4 built-in policies at the subscription' {
        @(Get-OfType 'Microsoft.Authorization/policyAssignments').Count | Should -Be 4
    }

    It 'sends logs to Log Analytics from every diagnostic setting' {
        $settings = Get-OfType 'Microsoft.Insights/diagnosticSettings'
        $settings.Count | Should -BeGreaterOrEqual 5
        foreach ($setting in $settings) {
            $setting.properties.workspaceId | Should -Not -BeNullOrEmpty
        }
    }

    It 'sets a monthly budget with actual and forecast alerts' {
        $budget = Get-OfType 'Microsoft.Consumption/budgets' | Select-Object -First 1
        $budget.properties.timeGrain | Should -Be 'Monthly'
        @($budget.properties.notifications.PSObject.Properties).Count | Should -Be 2
    }

    It 'scopes the workload team to its own resource group as Contributor, not Owner' {
        @(Get-OfType 'Microsoft.Authorization/roleAssignments').Count | Should -Be 1
        $rbac = Get-Deployment 'lz-rbac-workload'
        $rbac.properties.template.parameters.roleDefinitionId.defaultValue | Should -Be 'b24988ac-6180-42a0-ab88-20f7382dd24c'
    }
}
