targetScope = 'resourceGroup'

@description('Azure region parameter retained for consistent module composition.')
#disable-next-line no-unused-params
param location string

@description('Tags parameter retained for consistent module composition.')
#disable-next-line no-unused-params
param tags object

@description('Stable suffix parameter retained for consistent module composition.')
#disable-next-line no-unused-params
param resourceSuffix string

@description('Microsoft Foundry account name.')
param foundryName string

@description('Azure AI Search service name.')
param searchServiceName string

@description('Cosmos DB account name.')
param cosmosAccountName string

@description('Storage account name.')
param storageAccountName string

@description('Web App managed identity principal ID. Leave empty to skip Web App assignments.')
param webAppPrincipalId string = ''

@description('Foundry managed identity principal ID. Leave empty to skip Foundry assignments.')
param foundryPrincipalId string = ''

@description('Current user principal ID. Leave empty to skip current-user assignments.')
param currentUserPrincipalId string = ''

@description('APIM managed identity principal ID. Leave empty to skip APIM assignments.')
param apimPrincipalId string = ''

@description('Function App managed identity principal ID. Leave empty to skip Function App assignments.')
param functionAppPrincipalId string = ''

var cognitiveServicesUserRoleId = 'a97b65f3-24c7-4388-baec-2e87135dc908'
var azureAiDeveloperRoleId = '64702f94-c441-49e6-a78b-ef80e0188fee'
var azureAiUserRoleId = '53ca6127-db72-4b80-b1b0-d745d6d5456d'
var azureAiProjectManagerRoleId = 'eadc314b-1a2d-4efa-be10-5d325db5065e'
var azureAiAdministratorRoleId = 'b78c5d69-af96-48a3-bf8d-a8b4d589de94'
var cognitiveServicesOpenAiContributorRoleId = 'a001fd3d-188f-4b5d-821b-7da978bf7442'
var searchIndexDataContributorRoleId = '8ebe5a00-799e-43f5-93ac-243d3dce84a7'
var searchServiceContributorRoleId = '7ca78c08-252a-4471-8644-bb5ff32d4ba0'
var storageBlobDataReaderRoleId = '2a2b9908-6ea1-4ae2-8e65-a410df84e7d1'
var storageBlobDataContributorRoleId = 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
var cosmosSqlDataContributorRoleDefinitionId = '00000000-0000-0000-0000-000000000002'

resource foundry 'Microsoft.CognitiveServices/accounts@2025-06-01' existing = {
  name: foundryName
}

resource searchService 'Microsoft.Search/searchServices@2025-05-01' existing = {
  name: searchServiceName
}

resource cosmosAccount 'Microsoft.DocumentDB/databaseAccounts@2024-05-15' existing = {
  name: cosmosAccountName
}

resource storageAccount 'Microsoft.Storage/storageAccounts@2023-05-01' existing = {
  name: storageAccountName
}

resource webAppFoundryCognitiveServicesUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(webAppPrincipalId)) {
  name: guid(foundry.id, webAppPrincipalId, cognitiveServicesUserRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesUserRoleId)
    principalId: webAppPrincipalId
  }
}

resource webAppFoundryAzureAiDeveloper 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(webAppPrincipalId)) {
  name: guid(foundry.id, webAppPrincipalId, azureAiDeveloperRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', azureAiDeveloperRoleId)
    principalId: webAppPrincipalId
  }
}

resource webAppSearchIndexDataContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(webAppPrincipalId)) {
  name: guid(searchService.id, webAppPrincipalId, searchIndexDataContributorRoleId)
  scope: searchService
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', searchIndexDataContributorRoleId)
    principalId: webAppPrincipalId
  }
}

resource webAppSearchServiceContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(webAppPrincipalId)) {
  name: guid(searchService.id, webAppPrincipalId, searchServiceContributorRoleId)
  scope: searchService
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', searchServiceContributorRoleId)
    principalId: webAppPrincipalId
  }
}

resource foundrySearchIndexDataContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(foundryPrincipalId)) {
  name: guid(searchService.id, foundryPrincipalId, searchIndexDataContributorRoleId)
  scope: searchService
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', searchIndexDataContributorRoleId)
    principalId: foundryPrincipalId
  }
}

resource foundrySearchServiceContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(foundryPrincipalId)) {
  name: guid(searchService.id, foundryPrincipalId, searchServiceContributorRoleId)
  scope: searchService
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', searchServiceContributorRoleId)
    principalId: foundryPrincipalId
  }
}

resource foundryStorageBlobDataReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(foundryPrincipalId)) {
  name: guid(storageAccount.id, foundryPrincipalId, storageBlobDataReaderRoleId)
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', storageBlobDataReaderRoleId)
    principalId: foundryPrincipalId
  }
}

resource currentUserFoundryAzureAiDeveloper 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(foundry.id, currentUserPrincipalId, azureAiDeveloperRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', azureAiDeveloperRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserFoundryCognitiveServicesUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(foundry.id, currentUserPrincipalId, cognitiveServicesUserRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesUserRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserFoundryAiUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(foundry.id, currentUserPrincipalId, azureAiUserRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', azureAiUserRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserFoundryProjectManager 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(foundry.id, currentUserPrincipalId, azureAiProjectManagerRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', azureAiProjectManagerRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserFoundryAdministrator 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(foundry.id, currentUserPrincipalId, azureAiAdministratorRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', azureAiAdministratorRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserFoundryOpenAiContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(foundry.id, currentUserPrincipalId, cognitiveServicesOpenAiContributorRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesOpenAiContributorRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserSearchIndexDataContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(searchService.id, currentUserPrincipalId, searchIndexDataContributorRoleId)
  scope: searchService
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', searchIndexDataContributorRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserSearchServiceContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(searchService.id, currentUserPrincipalId, searchServiceContributorRoleId)
  scope: searchService
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', searchServiceContributorRoleId)
    principalId: currentUserPrincipalId
  }
}

resource currentUserStorageBlobDataContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(currentUserPrincipalId)) {
  name: guid(storageAccount.id, currentUserPrincipalId, storageBlobDataContributorRoleId)
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', storageBlobDataContributorRoleId)
    principalId: currentUserPrincipalId
  }
}

resource webAppCosmosSqlDataContributor 'Microsoft.DocumentDB/databaseAccounts/sqlRoleAssignments@2024-05-15' = if (!empty(webAppPrincipalId)) {
  parent: cosmosAccount
  name: guid(cosmosAccount.id, webAppPrincipalId, cosmosSqlDataContributorRoleDefinitionId)
  properties: {
    roleDefinitionId: '${cosmosAccount.id}/sqlRoleDefinitions/${cosmosSqlDataContributorRoleDefinitionId}'
    principalId: webAppPrincipalId
    scope: cosmosAccount.id
  }
}

resource foundryCosmosSqlDataContributor 'Microsoft.DocumentDB/databaseAccounts/sqlRoleAssignments@2024-05-15' = if (!empty(foundryPrincipalId)) {
  parent: cosmosAccount
  name: guid(cosmosAccount.id, foundryPrincipalId, cosmosSqlDataContributorRoleDefinitionId)
  properties: {
    roleDefinitionId: '${cosmosAccount.id}/sqlRoleDefinitions/${cosmosSqlDataContributorRoleDefinitionId}'
    principalId: foundryPrincipalId
    scope: cosmosAccount.id
  }
}

resource currentUserCosmosSqlDataContributor 'Microsoft.DocumentDB/databaseAccounts/sqlRoleAssignments@2024-05-15' = if (!empty(currentUserPrincipalId)) {
  parent: cosmosAccount
  name: guid(cosmosAccount.id, currentUserPrincipalId, cosmosSqlDataContributorRoleDefinitionId)
  properties: {
    roleDefinitionId: '${cosmosAccount.id}/sqlRoleDefinitions/${cosmosSqlDataContributorRoleDefinitionId}'
    principalId: currentUserPrincipalId
    scope: cosmosAccount.id
  }
}

var cogServicesOpenAiUserRoleId = '5e0bd9bd-7b93-4f28-af87-19fc36ad61bd'

resource apimFoundryCognitiveServicesUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(apimPrincipalId)) {
  name: guid(foundry.id, apimPrincipalId, cognitiveServicesUserRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cognitiveServicesUserRoleId)
    principalId: apimPrincipalId
    principalType: 'ServicePrincipal'
  }
}

resource apimFoundryAzureAiUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(apimPrincipalId)) {
  name: guid(foundry.id, apimPrincipalId, azureAiUserRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', azureAiUserRoleId)
    principalId: apimPrincipalId
    principalType: 'ServicePrincipal'
  }
}

resource apimFoundryAzureAiDeveloper 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(apimPrincipalId)) {
  name: guid(foundry.id, apimPrincipalId, azureAiDeveloperRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', azureAiDeveloperRoleId)
    principalId: apimPrincipalId
    principalType: 'ServicePrincipal'
  }
}

resource apimFoundryCogOpenAiUser 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(apimPrincipalId)) {
  name: guid(foundry.id, apimPrincipalId, cogServicesOpenAiUserRoleId)
  scope: foundry
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', cogServicesOpenAiUserRoleId)
    principalId: apimPrincipalId
    principalType: 'ServicePrincipal'
  }
}

output webAppAssignmentsConfigured bool = !empty(webAppPrincipalId)
output foundryAssignmentsConfigured bool = !empty(foundryPrincipalId)
output currentUserAssignmentsConfigured bool = !empty(currentUserPrincipalId)
output apimAssignmentsConfigured bool = !empty(apimPrincipalId)
output rbacConfigured bool = true

resource functionAppStorageBlobOwner 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(functionAppPrincipalId)) {
  name: guid(storageAccount.id, functionAppPrincipalId, 'b7e6dc6d-f1e8-4753-8033-0f276bb0955b')
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'b7e6dc6d-f1e8-4753-8033-0f276bb0955b')
    principalId: functionAppPrincipalId
    principalType: 'ServicePrincipal'
  }
}

resource functionAppStorageQueueContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(functionAppPrincipalId)) {
  name: guid(storageAccount.id, functionAppPrincipalId, '974c5e8b-45b9-4653-ba55-5f855dd0fb88')
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '974c5e8b-45b9-4653-ba55-5f855dd0fb88')
    principalId: functionAppPrincipalId
    principalType: 'ServicePrincipal'
  }
}

resource functionAppStorageTableContributor 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (!empty(functionAppPrincipalId)) {
  name: guid(storageAccount.id, functionAppPrincipalId, '0a9a7e1f-b9d0-4cc4-a60d-0319b160aaa3')
  scope: storageAccount
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '0a9a7e1f-b9d0-4cc4-a60d-0319b160aaa3')
    principalId: functionAppPrincipalId
    principalType: 'ServicePrincipal'
  }
}

resource functionAppCosmosDataContributor 'Microsoft.DocumentDB/databaseAccounts/sqlRoleAssignments@2024-05-15' = if (!empty(functionAppPrincipalId)) {
  parent: cosmosAccount
  name: guid(cosmosAccount.id, functionAppPrincipalId, cosmosSqlDataContributorRoleDefinitionId)
  properties: {
    roleDefinitionId: '${cosmosAccount.id}/sqlRoleDefinitions/${cosmosSqlDataContributorRoleDefinitionId}'
    principalId: functionAppPrincipalId
    scope: cosmosAccount.id
  }
}
