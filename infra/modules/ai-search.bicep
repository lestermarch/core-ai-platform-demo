targetScope = 'resourceGroup'

@description('Azure region for Azure AI Search.')
param location string

@description('Tags applied to Azure AI Search.')
param tags object

@description('Stable suffix used in demo resource names.')
param resourceSuffix string

@description('Log Analytics workspace resource ID for diagnostic settings.')
param logAnalyticsWorkspaceId string

var cleanSuffix = toLower(replace(resourceSuffix, '-', ''))
var searchServiceName = take('dwpaidemosrch${cleanSuffix}', 60)

resource searchService 'Microsoft.Search/searchServices@2025-05-01' = {
  name: searchServiceName
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  sku: {
    name: 'basic'
  }
  properties: {
    replicaCount: 1
    partitionCount: 1
    publicNetworkAccess: 'enabled'
    authOptions: {
      aadOrApiKey: {}
    }
    semanticSearch: 'free'
  }
}

resource searchDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'diag-${searchService.name}'
  scope: searchService
  properties: {
    workspaceId: logAnalyticsWorkspaceId
    logs: [
      {
        category: 'OperationLogs'
        enabled: true
      }
    ]
    metrics: [
      {
        category: 'AllMetrics'
        enabled: true
      }
    ]
  }
}

output name string = searchService.name
output endpoint string = 'https://${searchService.name}.search.windows.net'
output id string = searchService.id
output principalId string = searchService.identity.principalId
