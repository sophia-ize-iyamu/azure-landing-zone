// Azure landing zone for one application team: Canada-only regions, hub-and-spoke network with deny-by-default
// NSGs, Key Vault and Blob storage reachable only through private endpoints, central logging, policy guardrails,
// a budget alert and least-privilege access for the workload team.
targetScope = 'subscription'

@description('Short lowercase name used in every resource name (letters and digits only).')
@minLength(2)
@maxLength(6)
param prefix string = 'lz'

@description('Region for all regional resources. Only Canadian regions are allowed.')
@allowed([
  'canadacentral'
  'canadaeast'
])
param location string = 'canadacentral'

@description('Deployment environment.')
@allowed([
  'dev'
  'test'
  'prod'
])
param environmentName string = 'dev'

@description('Object ID of the Entra ID group that runs the workload. Leave empty to skip the role assignment.')
param workloadGroupObjectId string = ''

@description('Email address that receives budget alerts.')
param budgetContactEmail string

@description('Monthly budget in the subscription currency.')
param monthlyBudget int = 50

@description('Create the subscription budget. Some subscription types do not support budgets.')
param deployBudget bool = true

@description('First day of the current month, used as the budget start date.')
param budgetStartDate string = utcNow('yyyy-MM-01')

var tags = {
  environment: environmentName
  owner: 'platform-team'
  costCenter: 'landing-zone-demo'
  managedBy: 'bicep'
}
var allowedLocations = [
  'canadacentral'
  'canadaeast'
]
var suffix = uniqueString(subscription().id, prefix, environmentName)

resource rgNetwork 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: 'rg-${prefix}-network-${environmentName}'
  location: location
  tags: tags
}

resource rgShared 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: 'rg-${prefix}-shared-${environmentName}'
  location: location
  tags: tags
}

resource rgWorkload 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: 'rg-${prefix}-workload-${environmentName}'
  location: location
  tags: tags
}

module policy 'modules/policy.bicep' = {
  name: 'lz-policy-${environmentName}'
  params: {
    prefix: prefix
    allowedLocations: allowedLocations
    requiredTagName: 'owner'
  }
}

module monitoring 'modules/monitoring.bicep' = {
  name: 'lz-monitoring'
  scope: rgShared
  params: {
    name: 'log-${prefix}-${environmentName}'
    location: location
    tags: tags
  }
}

module network 'modules/network.bicep' = {
  name: 'lz-network'
  scope: rgNetwork
  params: {
    prefix: prefix
    environmentName: environmentName
    location: location
    tags: tags
    workspaceId: monitoring.outputs.workspaceId
  }
}

module keyVault 'modules/keyvault.bicep' = {
  name: 'lz-keyvault'
  scope: rgShared
  params: {
    name: take('kv${prefix}${environmentName}${suffix}', 24)
    location: location
    tags: tags
    purgeProtection: environmentName == 'prod'
    workspaceId: monitoring.outputs.workspaceId
  }
}

module storage 'modules/storage.bicep' = {
  name: 'lz-storage'
  scope: rgWorkload
  params: {
    name: take(toLower('st${prefix}${environmentName}${suffix}'), 24)
    location: location
    tags: tags
    workspaceId: monitoring.outputs.workspaceId
  }
}

module keyVaultEndpoint 'modules/private-endpoint.bicep' = {
  name: 'lz-pe-keyvault'
  scope: rgShared
  params: {
    name: 'pe-${prefix}-kv-${environmentName}'
    location: location
    tags: tags
    subnetId: network.outputs.privateEndpointSubnetId
    targetId: keyVault.outputs.id
    groupId: 'vault'
    privateDnsZoneId: network.outputs.keyVaultDnsZoneId
  }
}

module storageEndpoint 'modules/private-endpoint.bicep' = {
  name: 'lz-pe-blob'
  scope: rgWorkload
  params: {
    name: 'pe-${prefix}-blob-${environmentName}'
    location: location
    tags: tags
    subnetId: network.outputs.privateEndpointSubnetId
    targetId: storage.outputs.id
    groupId: 'blob'
    privateDnsZoneId: network.outputs.blobDnsZoneId
  }
}

module workloadAccess 'modules/rbac.bicep' = if (!empty(workloadGroupObjectId)) {
  name: 'lz-rbac-workload'
  scope: rgWorkload
  params: {
    principalId: workloadGroupObjectId
  }
}

resource budget 'Microsoft.Consumption/budgets@2023-11-01' = if (deployBudget) {
  name: 'budget-${prefix}-${environmentName}'
  properties: {
    category: 'Cost'
    amount: monthlyBudget
    timeGrain: 'Monthly'
    timePeriod: {
      startDate: budgetStartDate
    }
    notifications: {
      actualOver80Percent: {
        enabled: true
        operator: 'GreaterThan'
        threshold: 80
        thresholdType: 'Actual'
        contactEmails: [
          budgetContactEmail
        ]
      }
      forecastOver100Percent: {
        enabled: true
        operator: 'GreaterThan'
        threshold: 100
        thresholdType: 'Forecasted'
        contactEmails: [
          budgetContactEmail
        ]
      }
    }
  }
}

output networkResourceGroup string = rgNetwork.name
output sharedResourceGroup string = rgShared.name
output workloadResourceGroup string = rgWorkload.name
output keyVaultName string = keyVault.outputs.name
output storageAccountName string = storage.outputs.name
output logAnalyticsWorkspaceId string = monitoring.outputs.workspaceId
