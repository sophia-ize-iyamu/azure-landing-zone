// Subscription guardrails from Azure built-in policy definitions.
targetScope = 'subscription'

param prefix string
param allowedLocations array
param requiredTagName string

@description('Effect for the secure-transfer policy. Use Audit to report only, Deny to block.')
@allowed([
  'Audit'
  'Deny'
])
param secureTransferEffect string = 'Deny'

// Built-in definition IDs (Microsoft.Authorization/policyDefinitions)
var allowedLocationsDefinition = 'e56962a6-4747-49cd-b67b-bf8b01975c4c'
var allowedResourceGroupLocationsDefinition = 'e765b5de-1225-4ba3-bd56-1ac6695af988'
var requireResourceGroupTagDefinition = '96670d01-0a4d-4649-9c89-2d3abc0a5025'
var secureTransferDefinition = '404c3081-a854-4457-ae30-26a93ef643f9'

resource allowedLocationsAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: '${prefix}-allowed-locations'
  properties: {
    displayName: 'Landing zone: resources only in Canadian regions'
    policyDefinitionId: tenantResourceId('Microsoft.Authorization/policyDefinitions', allowedLocationsDefinition)
    enforcementMode: 'Default'
    parameters: {
      listOfAllowedLocations: {
        value: allowedLocations
      }
    }
  }
}

resource allowedResourceGroupLocationsAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: '${prefix}-allowed-rg-locations'
  properties: {
    displayName: 'Landing zone: resource groups only in Canadian regions'
    policyDefinitionId: tenantResourceId('Microsoft.Authorization/policyDefinitions', allowedResourceGroupLocationsDefinition)
    enforcementMode: 'Default'
    parameters: {
      listOfAllowedLocations: {
        value: allowedLocations
      }
    }
  }
}

resource requireOwnerTagAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: '${prefix}-require-${requiredTagName}-tag'
  properties: {
    displayName: 'Landing zone: resource groups need an ${requiredTagName} tag'
    policyDefinitionId: tenantResourceId('Microsoft.Authorization/policyDefinitions', requireResourceGroupTagDefinition)
    enforcementMode: 'Default'
    parameters: {
      tagName: {
        value: requiredTagName
      }
    }
  }
}

resource secureTransferAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: '${prefix}-storage-secure-transfer'
  properties: {
    displayName: 'Landing zone: storage accounts must use secure transfer'
    policyDefinitionId: tenantResourceId('Microsoft.Authorization/policyDefinitions', secureTransferDefinition)
    enforcementMode: 'Default'
    parameters: {
      effect: {
        value: secureTransferEffect
      }
    }
  }
}

output assignmentNames array = [
  allowedLocationsAssignment.name
  allowedResourceGroupLocationsAssignment.name
  requireOwnerTagAssignment.name
  secureTransferAssignment.name
]
