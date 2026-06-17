targetScope = 'resourceGroup'

@description('Azure region for the App Service resources.')
param location string = resourceGroup().location

@description('Stable 6-character suffix used in demo resource names.')
param resourceSuffix string

@description('Tags applied to App Service resources.')
param tags object = {}

@description('Log Analytics workspace resource ID for diagnostic settings.')
param logAnalyticsWorkspaceId string

@description('Base URL for the API Management gateway.')
param apimBaseUrl string

@secure()
@description('APIM subscription key for the policy navigator product.')
param apimPolicyNavKey string

@secure()
@description('APIM subscription key for the letter rewriter product.')
param apimLetterKey string

@description('Microsoft Entra tenant ID used by the web app.')
param entraTenantId string

@description('Microsoft Entra client ID used by the web app. This is a placeholder updated post-provision.')
param entraClientId string

@description('Cosmos DB endpoint used by the web app.')
param cosmosEndpoint string

@description('Azure AI Content Safety endpoint used by the web app for runtime guardrails.')
param contentSafetyEndpoint string = ''

@description('Application Insights connection string.')
param applicationInsightsConnectionString string

var serviceTags = union(tags, {
  'azd-service-name': 'web'
})

resource appServicePlan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: 'dwp-aidemo-plan-${resourceSuffix}'
  location: location
  tags: serviceTags
  kind: 'linux'
  sku: {
    name: 'B1'
    tier: 'Basic'
    size: 'B1'
    family: 'B'
    capacity: 1
  }
  properties: {
    reserved: true
  }
}

resource webApp 'Microsoft.Web/sites@2024-04-01' = {
  name: 'dwp-aidemo-web-${resourceSuffix}'
  location: location
  tags: serviceTags
  kind: 'app,linux'
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    serverFarmId: appServicePlan.id
    httpsOnly: true
    clientAffinityEnabled: false
    siteConfig: {
      linuxFxVersion: 'NODE|20-lts'
      alwaysOn: true
      ftpsState: 'FtpsOnly'
      minTlsVersion: '1.2'
      appSettings: [
        {
          name: 'WEBSITE_NODE_DEFAULT_VERSION'
          value: '~20'
        }
        {
          name: 'SCM_DO_BUILD_DURING_DEPLOYMENT'
          value: 'true'
        }
        {
          name: 'APIM_BASE_URL'
          value: apimBaseUrl
        }
        {
          name: 'APIM_POLICY_NAV_KEY'
          value: apimPolicyNavKey
        }
        {
          name: 'APIM_LETTER_KEY'
          value: apimLetterKey
        }
        {
          name: 'ENTRA_TENANT_ID'
          value: entraTenantId
        }
        {
          name: 'ENTRA_CLIENT_ID'
          value: entraClientId
        }
        {
          name: 'COSMOS_ENDPOINT'
          value: cosmosEndpoint
        }
        {
          name: 'COSMOS_DATABASE'
          value: 'aidemo'
        }
        {
          name: 'CONTENT_SAFETY_ENDPOINT'
          value: contentSafetyEndpoint
        }
        {
          name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
          value: applicationInsightsConnectionString
        }
        {
          name: 'ApplicationInsightsAgent_EXTENSION_VERSION'
          value: '~3'
        }
        {
          name: 'XDT_MicrosoftApplicationInsights_NodeJS'
          value: '1'
        }
        {
          name: 'NODE_ENV'
          value: 'production'
        }
        {
          name: 'WEBSITES_PORT'
          value: '3000'
        }
      ]
    }
  }
}

resource webAppDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'dwp-aidemo-web-diagnostics'
  scope: webApp
  properties: {
    workspaceId: logAnalyticsWorkspaceId
    logs: [
      {
        category: 'AppServiceHTTPLogs'
        enabled: true
      }
      {
        category: 'AppServiceConsoleLogs'
        enabled: true
      }
      {
        category: 'AppServiceAppLogs'
        enabled: true
      }
      {
        category: 'AppServicePlatformLogs'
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

output webAppName string = webApp.name
output webAppUrl string = 'https://${webApp.properties.defaultHostName}'
output webAppPrincipalId string = webApp.identity.principalId
