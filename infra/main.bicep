targetScope = 'resourceGroup'

@description('Azure region for all demo resources.')
param location string = 'swedencentral'

@description('Stable 6-character suffix used in demo resource names.')
param resourceSuffix string = take(uniqueString(subscription().subscriptionId, resourceGroup().id), 6)

@description('Tags applied to every resource in the demo platform.')
param tags object = {
  env: 'demo'
  owner: 'core-ai-platform'
  dataClassification: 'OFFICIAL'
  costCentre: 'demo'
}

@description('Current user or deployment principal object ID for role assignments.')
param principalId string = ''

// Naming convention:
// - Hyphenated resources: dwp-aidemo-<component>-<suffix>
// - Globally-unique no-hyphen resources: dwpaidemo<component><suffix>

module monitoring 'modules/monitoring.bicep' = {
  name: 'monitoring'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
  }
}

module storage 'modules/storage.bicep' = {
  name: 'storage'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    logAnalyticsWorkspaceId: monitoring.outputs.lawId
  }
}

module foundry 'modules/foundry.bicep' = {
  name: 'foundry'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    logAnalyticsWorkspaceId: monitoring.outputs.lawId
    appInsightsId: monitoring.outputs.appInsightsId
    appInsightsConnectionString: monitoring.outputs.appInsightsConnectionString
  }
}

module aiSearch 'modules/ai-search.bicep' = {
  name: 'aiSearch'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    logAnalyticsWorkspaceId: monitoring.outputs.lawId
  }
}

module cosmos 'modules/cosmos.bicep' = {
  name: 'cosmos'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    logAnalyticsWorkspaceId: monitoring.outputs.lawId
  }
}

module apim 'modules/apim.bicep' = {
  name: 'apim'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    foundryEndpoint: foundry.outputs.foundryEndpoint
    foundryAccountName: foundry.outputs.foundryName
    appInsightsInstrumentationKey: monitoring.outputs.appInsightsInstrumentationKey
    logAnalyticsWorkspaceId: monitoring.outputs.lawId
  }
}

module apiCenter 'modules/api-center.bicep' = {
  name: 'apiCenter'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
  }
}

module appService 'modules/app-service.bicep' = {
  name: 'appService'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    logAnalyticsWorkspaceId: monitoring.outputs.lawId
    apimBaseUrl: apim.outputs.gatewayUrl
    apimPolicyNavKey: apim.outputs.policyNavSubscriptionKey
    apimLetterKey: apim.outputs.letterSubscriptionKey
    entraTenantId: subscription().tenantId
    entraClientId: ''
    cosmosEndpoint: cosmos.outputs.endpoint
    contentSafetyEndpoint: foundry.outputs.foundryEndpoint
    applicationInsightsConnectionString: monitoring.outputs.appInsightsConnectionString
  }
}

module functionApp 'modules/function.bicep' = {
  name: 'functionApp'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    logAnalyticsWorkspaceId: monitoring.outputs.lawId
    storageAccountName: storage.outputs.name
    applicationInsightsConnectionString: monitoring.outputs.appInsightsConnectionString
    cosmosEndpoint: cosmos.outputs.endpoint
  }
}

module rbac 'modules/rbac.bicep' = {
  name: 'rbac'
  params: {
    location: location
    tags: tags
    resourceSuffix: resourceSuffix
    foundryName: foundry.outputs.foundryName
    searchServiceName: aiSearch.outputs.name
    cosmosAccountName: cosmos.outputs.accountName
    storageAccountName: storage.outputs.name
    webAppPrincipalId: appService.outputs.webAppPrincipalId
    foundryPrincipalId: foundry.outputs.foundryPrincipalId
    currentUserPrincipalId: principalId
    apimPrincipalId: apim.outputs.apimPrincipalId
    functionAppPrincipalId: functionApp.outputs.functionPrincipalId
  }
  dependsOn: [
    functionApp
  ]
}

module policy 'modules/policy.bicep' = {
  name: 'policy'
  params: {
    location: location
  }
}

output AZURE_RESOURCE_SUFFIX string = resourceSuffix
output AZURE_RESOURCE_GROUP string = resourceGroup().name
output AZURE_LOCATION string = location
output AZURE_TENANT_ID string = subscription().tenantId
output WEB_APP_URL string = appService.outputs.webAppUrl
output WEB_APP_NAME string = appService.outputs.webAppName
output APIM_NAME string = apim.outputs.apimName
output APIM_GATEWAY_URL string = apim.outputs.gatewayUrl
output FOUNDRY_NAME string = foundry.outputs.foundryName
output FOUNDRY_ENDPOINT string = foundry.outputs.foundryEndpoint
output API_CENTER_NAME string = apiCenter.outputs.apiCenterName
output API_CENTER_PORTAL_URL string = apiCenter.outputs.apiCenterPortalUrl
output AI_SEARCH_NAME string = aiSearch.outputs.name
output AI_SEARCH_ENDPOINT string = aiSearch.outputs.endpoint
output COSMOS_ACCOUNT_NAME string = cosmos.outputs.accountName
output COSMOS_ENDPOINT string = cosmos.outputs.endpoint
output COSMOS_DATABASE string = cosmos.outputs.databaseName
output CONTENT_SAFETY_ENDPOINT string = foundry.outputs.foundryEndpoint
output FOUNDRY_RAI_POLICY_NAME string = foundry.outputs.raiPolicyName
output STORAGE_ACCOUNT_NAME string = storage.outputs.name
output FUNCTION_APP_NAME string = functionApp.outputs.functionAppName
output FUNCTION_APP_URL string = functionApp.outputs.functionAppUrl
output APPLICATIONINSIGHTS_CONNECTION_STRING string = monitoring.outputs.appInsightsConnectionString
