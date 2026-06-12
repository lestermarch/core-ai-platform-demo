targetScope = 'resourceGroup'

@description('Azure region for the API Management service.')
param location string

@description('Stable 6-character suffix used in demo resource names.')
param resourceSuffix string

@description('Foundry endpoint used as the backend service URL.')
param foundryEndpoint string

@description('Foundry account name, used to build the services.ai.azure.com data-plane URL for agent (Responses API) routing.')
param foundryAccountName string

@description('Application Insights instrumentation key used by the APIM logger.')
@secure()
param appInsightsInstrumentationKey string

@description('Log Analytics workspace resource ID for diagnostic settings.')
param logAnalyticsWorkspaceId string

@description('Tags applied to every resource in the demo platform.')
param tags object = {}

var apimName = 'dwp-aidemo-apim-${resourceSuffix}'
var gatewayUrl = 'https://${apimName}.azure-api.net'
var foundryAudience = 'https://ai.azure.com'
var foundryAgentRoot = 'https://${foundryAccountName}.services.ai.azure.com'
var policyNavAgentUrl = '${foundryAgentRoot}/api/projects/policy-navigator'
var letterAgentUrl = '${foundryAgentRoot}/api/projects/letter-rewriter'
var caseStubFunctionUrl = 'https://dwp-aidemo-func-${resourceSuffix}.azurewebsites.net'

resource apim 'Microsoft.ApiManagement/service@2023-09-01-preview' = {
  name: apimName
  location: location
  tags: tags
  sku: {
    name: 'BasicV2'
    capacity: 1
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publisherEmail: 'demo@dwp.gov.uk'
    publisherName: 'DWP Core AI Platform Demo'
  }
}

resource tenantIdNamedValue 'Microsoft.ApiManagement/service/namedValues@2023-09-01-preview' = {
  parent: apim
  name: 'tenant-id'
  properties: {
    displayName: 'tenant-id'
    value: subscription().tenantId
    secret: false
  }
}

resource appInsightsLogger 'Microsoft.ApiManagement/service/loggers@2023-09-01-preview' = {
  parent: apim
  name: 'applicationinsights'
  properties: {
    loggerType: 'applicationInsights'
    description: 'Application Insights logger for DWP Core AI Platform demo APIM.'
    credentials: {
      instrumentationKey: appInsightsInstrumentationKey
    }
  }
}

resource apimDiagnostic 'Microsoft.ApiManagement/service/diagnostics@2023-09-01-preview' = {
  parent: apim
  name: 'applicationinsights'
  properties: {
    loggerId: appInsightsLogger.id
    alwaysLog: 'allErrors'
    verbosity: 'information'
    logClientIp: true
    httpCorrelationProtocol: 'W3C'
    sampling: {
      samplingType: 'fixed'
      percentage: 100
    }
    frontend: {
      request: {
        headers: [
          'x-correlation-id'
          'x-user-id'
          'Content-Type'
        ]
        body: {
          bytes: 8192
        }
      }
      response: {
        headers: [
          'x-correlation-id'
          'Content-Type'
        ]
        body: {
          bytes: 8192
        }
      }
    }
    backend: {
      request: {
        headers: [
          'x-correlation-id'
          'Content-Type'
        ]
        body: {
          bytes: 8192
        }
      }
      response: {
        headers: [
          'x-correlation-id'
          'Content-Type'
        ]
        body: {
          bytes: 8192
        }
      }
    }
    largeLanguageModel: {
      logs: 'enabled'
      requests: {
        messages: 'all'
        maxSizeInBytes: 32768
      }
      responses: {
        messages: 'all'
        maxSizeInBytes: 32768
      }
    }
  }
}

resource apimLawDiagnostic 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'send-to-log-analytics'
  scope: apim
  properties: {
    workspaceId: logAnalyticsWorkspaceId
    logs: [
      {
        category: 'GatewayLogs'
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

resource policyNavBackend 'Microsoft.ApiManagement/service/backends@2023-09-01-preview' = {
  parent: apim
  name: 'foundry-policy-nav'
  properties: {
    title: 'Foundry Policy Navigator agent'
    description: 'Foundry Responses API endpoint for the policy-navigator project.'
    url: policyNavAgentUrl
    protocol: 'http'
  }
}

resource letterBackend 'Microsoft.ApiManagement/service/backends@2023-09-01-preview' = {
  parent: apim
  name: 'foundry-letter'
  properties: {
    title: 'Foundry Letter Rewriter agent'
    description: 'Foundry Responses API endpoint for the letter-rewriter project.'
    url: letterAgentUrl
    protocol: 'http'
  }
}

resource policyNavApi 'Microsoft.ApiManagement/service/apis@2023-09-01-preview' = {
  parent: apim
  name: 'policy-navigator-api'
  properties: {
    displayName: 'Policy Navigator API'
    description: 'Demo APIM facade for the policy-navigator Foundry Agent (Responses API).'
    path: 'policy-navigator'
    protocols: [
      'https'
    ]
    serviceUrl: policyNavAgentUrl
    subscriptionRequired: true
  }
}

resource letterApi 'Microsoft.ApiManagement/service/apis@2023-09-01-preview' = {
  parent: apim
  name: 'letter-rewriter-api'
  properties: {
    displayName: 'Letter Rewriter API'
    description: 'Demo APIM facade for the letter-rewriter Foundry Agent (Responses API).'
    path: 'letter-rewriter'
    protocols: [
      'https'
    ]
    serviceUrl: letterAgentUrl
    subscriptionRequired: true
  }
}

resource policyNavWildcardOperation 'Microsoft.ApiManagement/service/apis/operations@2023-09-01-preview' = {
  parent: policyNavApi
  name: 'post-wildcard'
  properties: {
    displayName: 'Forward POST requests'
    method: 'POST'
    urlTemplate: '/*'
    templateParameters: []
    responses: []
  }
}

resource letterWildcardOperation 'Microsoft.ApiManagement/service/apis/operations@2023-09-01-preview' = {
  parent: letterApi
  name: 'post-wildcard'
  properties: {
    displayName: 'Forward POST requests'
    method: 'POST'
    urlTemplate: '/*'
    templateParameters: []
    responses: []
  }
}

resource globalPolicy 'Microsoft.ApiManagement/service/policies@2023-09-01-preview' = {
  parent: apim
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: loadTextContent('../../apim-policies/global.xml')
  }
}

resource policyNavApiPolicy 'Microsoft.ApiManagement/service/apis/policies@2023-09-01-preview' = {
  parent: policyNavApi
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: loadTextContent('../../apim-policies/policy-navigator.xml')
  }
  dependsOn: [
    policyNavBackend
    policyNavWildcardOperation
    tenantIdNamedValue
  ]
}

resource letterApiPolicy 'Microsoft.ApiManagement/service/apis/policies@2023-09-01-preview' = {
  parent: letterApi
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: loadTextContent('../../apim-policies/letter-rewriter.xml')
  }
  dependsOn: [
    letterBackend
    letterWildcardOperation
    tenantIdNamedValue
  ]
}

resource policyNavSubscription 'Microsoft.ApiManagement/service/subscriptions@2023-09-01-preview' = {
  parent: apim
  name: 'policy-navigator-sub'
  properties: {
    displayName: 'policy-navigator-sub'
    scope: policyNavApi.id
    state: 'active'
    allowTracing: false
  }
}

resource letterSubscription 'Microsoft.ApiManagement/service/subscriptions@2023-09-01-preview' = {
  parent: apim
  name: 'letter-rewriter-sub'
  properties: {
    displayName: 'letter-rewriter-sub'
    scope: letterApi.id
    state: 'active'
    allowTracing: false
  }
}

// ---------------------------------------------------------------------------
// Case Stub REST API — backend for the MCP server. Imports an inline OpenAPI
// definition for the single get-case-stub operation exposed by the Function App.
// ---------------------------------------------------------------------------
resource caseStubRestApi 'Microsoft.ApiManagement/service/apis@2024-06-01-preview' = {
  parent: apim
  name: 'case-stub-api'
  properties: {
    displayName: 'Case Stub API'
    description: 'REST API surface for the get-case-stub Function backend. Wrapped by the case-stub MCP server.'
    subscriptionRequired: false
    path: 'case-stub'
    protocols: [
      'https'
    ]
    serviceUrl: caseStubFunctionUrl
    format: 'openapi+json'
    value: loadTextContent('../../apim-policies/case-stub-openapi.json')
  }
}

resource getCaseStubOperation 'Microsoft.ApiManagement/service/apis/operations@2024-06-01-preview' existing = {
  name: 'getCaseStub'
  parent: caseStubRestApi
}

// ---------------------------------------------------------------------------
// Case Stub MCP server — exposes the REST operations as MCP tools at
// {apim-gateway}/case-stub-mcp/mcp for Foundry agents and other MCP clients.
// ---------------------------------------------------------------------------
resource caseStubMcpApi 'Microsoft.ApiManagement/service/apis@2024-06-01-preview' = {
  parent: apim
  dependsOn: [
    caseStubRestApi
  ]
  name: 'case-stub-mcp'
  properties: {
    apiType: 'mcp'
    type: 'mcp'
    displayName: 'Case Stub MCP Server'
    description: 'MCP server exposing the Case Stub API as tools for Foundry agents (letter-rewriter).'
    subscriptionRequired: false
    path: 'case-stub-mcp'
    protocols: [
      'https'
    ]
    mcpTools: [
      {
        name: 'getCaseStub'
        operationId: getCaseStubOperation.id
        description: 'Read a DWP case stub (claimant initials, benefit type, status, notes) by caseId. Use before drafting a rewritten letter to ground the response in actual case context.'
      }
    ]
  }
}

resource caseStubMcpPolicy 'Microsoft.ApiManagement/service/apis/policies@2024-06-01-preview' = {
  parent: caseStubMcpApi
  name: 'policy'
  properties: {
    format: 'rawxml'
    value: loadTextContent('../../apim-policies/case-stub-mcp.xml')
  }
}

output apimName string = apim.name
output gatewayUrl string = gatewayUrl
output apimPrincipalId string = apim.identity.principalId
output policyNavApiPath string = policyNavApi.properties.path
output letterApiPath string = letterApi.properties.path
output caseStubMcpUrl string = '${gatewayUrl}/${caseStubMcpApi.properties.path}/mcp'

@secure()
output policyNavSubscriptionKey string = policyNavSubscription.listSecrets().primaryKey

@secure()
output letterSubscriptionKey string = letterSubscription.listSecrets().primaryKey
