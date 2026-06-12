targetScope = 'resourceGroup'

@description('Azure region for all monitoring resources.')
param location string

@description('Tags applied to every monitoring resource.')
param tags object

@description('Stable suffix used in demo resource names.')
param resourceSuffix string

var cleanSuffix = toLower(replace(resourceSuffix, '-', ''))
var lawName = 'dwp-aidemo-law-${cleanSuffix}'
var appInsightsName = 'dwp-aidemo-appi-${cleanSuffix}'

resource law 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: lawName
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
    features: {
      enableLogAccessUsingOnlyResourcePermissions: true
    }
  }
}

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  kind: 'web'
  tags: tags
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: law.id
  }
}

output lawId string = law.id
output lawName string = law.name
output appInsightsConnectionString string = appInsights.properties.ConnectionString
output appInsightsInstrumentationKey string = appInsights.properties.InstrumentationKey
output appInsightsName string = appInsights.name
output appInsightsId string = appInsights.id
