targetScope = 'resourceGroup'

@description('Azure Policy assignment location for assignment metadata.')
param location string = resourceGroup().location

var allowedLocationsPolicyDefinitionId = tenantResourceId('Microsoft.Authorization/policyDefinitions', 'e56962a6-4747-49cd-b67b-bf8b01975c4c')
var requireTagPolicyDefinitionId = tenantResourceId('Microsoft.Authorization/policyDefinitions', '871b6d14-10aa-478d-b590-94f262ecfa99')
var diagnosticSettingsPolicyDefinitionId = tenantResourceId('Microsoft.Authorization/policyDefinitions', '7f89b1eb-583c-429a-8828-af049802c1d9')
var secureTransferPolicyDefinitionId = tenantResourceId('Microsoft.Authorization/policyDefinitions', '404c3081-a854-4457-ae30-26a93ef643f9')

resource allowedLocationsAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'dwp-demo-allowed-locations-audit'
  location: location
  properties: {
    displayName: 'DWP Demo — Allowed locations (Audit)'
    description: 'Audit resources that are not deployed to Sweden Central for the DWP Foundry demo.'
    policyDefinitionId: allowedLocationsPolicyDefinitionId
    enforcementMode: 'Default'
    parameters: {
      listOfAllowedLocations: {
        value: [
          'swedencentral'
        ]
      }
      effect: {
        value: 'Audit'
      }
    }
  }
}

resource requireEnvTagAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'dwp-demo-require-env-tag-audit'
  location: location
  properties: {
    displayName: 'DWP Demo — Require env tag (Audit)'
    description: 'Audit-only assignment for resources missing the env tag for the DWP Foundry demo.'
    policyDefinitionId: requireTagPolicyDefinitionId
    enforcementMode: 'DoNotEnforce'
    parameters: {
      tagName: {
        value: 'env'
      }
    }
  }
}

resource requireOwnerTagAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'dwp-demo-require-owner-tag-audit'
  location: location
  properties: {
    displayName: 'DWP Demo — Require owner tag (Audit)'
    description: 'Audit-only assignment for resources missing the owner tag for the DWP Foundry demo.'
    policyDefinitionId: requireTagPolicyDefinitionId
    enforcementMode: 'DoNotEnforce'
    parameters: {
      tagName: {
        value: 'owner'
      }
    }
  }
}

resource appServiceDiagnosticsAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'dwp-demo-appsvc-diag-audit'
  location: location
  properties: {
    displayName: 'DWP Demo — App Service diagnostic settings (Audit)'
    description: 'Audit App Service resources without diagnostic settings for the DWP Foundry demo.'
    policyDefinitionId: diagnosticSettingsPolicyDefinitionId
    enforcementMode: 'Default'
    parameters: {
      listOfResourceTypes: {
        value: [
          'Microsoft.Web/sites'
        ]
      }
      logsEnabled: {
        value: true
      }
      metricsEnabled: {
        value: true
      }
    }
  }
}

resource secureTransferAssignment 'Microsoft.Authorization/policyAssignments@2024-04-01' = {
  name: 'dwp-demo-storage-secure-transfer-audit'
  location: location
  properties: {
    displayName: 'DWP Demo — Storage secure transfer (Audit)'
    description: 'Audit storage accounts that do not require secure transfer for the DWP Foundry demo.'
    policyDefinitionId: secureTransferPolicyDefinitionId
    enforcementMode: 'Default'
    parameters: {
      effect: {
        value: 'Audit'
      }
    }
  }
}

output assignmentIds array = [
  allowedLocationsAssignment.id
  requireEnvTagAssignment.id
  requireOwnerTagAssignment.id
  appServiceDiagnosticsAssignment.id
  secureTransferAssignment.id
]
