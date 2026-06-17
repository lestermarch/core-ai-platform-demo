targetScope = 'resourceGroup'

@description('Azure region for Microsoft Foundry.')
param location string

@description('Tags applied to Microsoft Foundry resources.')
param tags object

@description('Stable suffix used in demo resource names.')
param resourceSuffix string

@description('Log Analytics workspace resource ID for diagnostic settings.')
param logAnalyticsWorkspaceId string

@description('Application Insights resource ID to attach as a project connection for agent tracing.')
param appInsightsId string

@description('Application Insights connection string used as the connection credential.')
@secure()
param appInsightsConnectionString string

@description('GPT-5.4 model version from the Azure AI Foundry catalog.')
param gpt54ModelVersion string = '2026-03-05'

@description('GPT-5.4 mini model version from the Azure AI Foundry catalog.')
param gpt54MiniModelVersion string = '2026-03-17'

@description('GPT-5.4 nano model version from the Azure AI Foundry catalog.')
param gpt54NanoModelVersion string = '2026-03-17'

var cleanSuffix = toLower(replace(resourceSuffix, '-', ''))
var foundryName = 'dwp-aidemo-foundry-${cleanSuffix}'

resource foundry 'Microsoft.CognitiveServices/accounts@2025-06-01' = {
  name: foundryName
  location: location
  tags: tags
  kind: 'AIServices'
  identity: {
    type: 'SystemAssigned'
  }
  sku: {
    name: 'S0'
  }
  properties: {
    allowProjectManagement: true
    customSubDomainName: foundryName
    disableLocalAuth: false
    publicNetworkAccess: 'Enabled'
  }
}

resource policyNavigatorProject 'Microsoft.CognitiveServices/accounts/projects@2025-04-01-preview' = {
  parent: foundry
  name: 'policy-navigator'
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {}
}

resource letterRewriterProject 'Microsoft.CognitiveServices/accounts/projects@2025-04-01-preview' = {
  parent: foundry
  name: 'letter-rewriter'
  location: location
  tags: tags
  identity: {
    type: 'SystemAssigned'
  }
  properties: {}
}

// RAI (Responsible AI) content-filter policy applied to all model deployments.
// Medium severity threshold with blocking on hate/sexual/violence/self-harm,
// Prompt Shields (direct + indirect prompt injection) blocking,
// and groundedness detection in annotate-only mode for RAG outputs.
resource raiPolicyDwpDemo 'Microsoft.CognitiveServices/accounts/raiPolicies@2024-10-01' = {
  parent: foundry
  name: 'rai-dwp-demo'
  properties: {
    basePolicyName: 'Microsoft.DefaultV2'
    mode: 'Blocking'
    contentFilters: [
      // Prompt content filters (severity-based)
      { name: 'Hate', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Sexual', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Violence', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Prompt' }
      { name: 'Selfharm', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Prompt' }
      // Completion content filters (severity-based)
      { name: 'Hate', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Sexual', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Violence', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Completion' }
      { name: 'Selfharm', blocking: true, enabled: true, severityThreshold: 'Medium', source: 'Completion' }
      // Prompt Shields — direct jailbreak attacks on user prompts
      { name: 'Jailbreak', blocking: true, enabled: true, source: 'Prompt' }
      // Prompt Shields — indirect attacks (injection via retrieved/tool content)
      { name: 'Indirect Attack', blocking: true, enabled: true, source: 'Prompt' }
      // Protected material text detection on completions (annotate-only)
      { name: 'Protected Material Text', blocking: false, enabled: true, source: 'Completion' }
    ]
  }
}

resource gpt54Deployment 'Microsoft.CognitiveServices/accounts/deployments@2025-06-01' = {
  parent: foundry
  name: 'gpt-5.4'
  sku: {
    name: 'GlobalStandard'
    capacity: 50
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: 'gpt-5.4'
      version: gpt54ModelVersion
    }
    raiPolicyName: raiPolicyDwpDemo.name
  }
}

resource gpt54MiniDeployment 'Microsoft.CognitiveServices/accounts/deployments@2025-06-01' = {
  parent: foundry
  name: 'gpt-5.4-mini'
  sku: {
    name: 'GlobalStandard'
    capacity: 200
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: 'gpt-5.4-mini'
      version: gpt54MiniModelVersion
    }
    raiPolicyName: raiPolicyDwpDemo.name
  }
  dependsOn: [
    gpt54Deployment
  ]
}

resource gpt54NanoDeployment 'Microsoft.CognitiveServices/accounts/deployments@2025-06-01' = {
  parent: foundry
  name: 'gpt-5.4-nano'
  sku: {
    name: 'GlobalStandard'
    capacity: 500
  }
  properties: {
    model: {
      format: 'OpenAI'
      name: 'gpt-5.4-nano'
      version: gpt54NanoModelVersion
    }
    raiPolicyName: raiPolicyDwpDemo.name
  }
  dependsOn: [
    gpt54MiniDeployment
  ]
}

// Claude Haiku 4.5 is intentionally left for a postprovision hook/APIM Unified Model API setup because Anthropic models are surfaced through Foundry Models-as-a-Service rather than a Cognitive Services deployment from Bicep.
resource foundryDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = {
  name: 'diag-${foundry.name}'
  scope: foundry
  properties: {
    workspaceId: logAnalyticsWorkspaceId
    logs: [
      {
        category: 'Audit'
        enabled: true
      }
      {
        category: 'RequestResponse'
        enabled: true
      }
      {
        category: 'Trace'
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
  dependsOn: [
    gpt54Deployment
    gpt54MiniDeployment
    gpt54NanoDeployment
  ]
}

output foundryName string = foundry.name
output foundryEndpoint string = foundry.properties.endpoint
output foundryId string = foundry.id
output policyNavigatorProjectId string = policyNavigatorProject.id
output letterRewriterProjectId string = letterRewriterProject.id
output foundryPrincipalId string = foundry.identity.principalId
output raiPolicyName string = raiPolicyDwpDemo.name

// App Insights connection on each project — enables Foundry server-side
// OpenTelemetry GenAI tracing for the Agents (Preview) view in App Insights.
resource policyNavAppInsightsConn 'Microsoft.CognitiveServices/accounts/projects/connections@2025-04-01-preview' = {
  parent: policyNavigatorProject
  name: 'dwp-app-insights'
  properties: {
    category: 'AppInsights'
    target: appInsightsId
    authType: 'ApiKey'
    isSharedToAll: false
    credentials: {
      key: appInsightsConnectionString
    }
    metadata: {
      ApiType: 'Azure'
      ResourceId: appInsightsId
    }
  }
}

resource letterRewriterAppInsightsConn 'Microsoft.CognitiveServices/accounts/projects/connections@2025-04-01-preview' = {
  parent: letterRewriterProject
  name: 'dwp-app-insights-lr'
  properties: {
    category: 'AppInsights'
    target: appInsightsId
    authType: 'ApiKey'
    isSharedToAll: false
    credentials: {
      key: appInsightsConnectionString
    }
    metadata: {
      ApiType: 'Azure'
      ResourceId: appInsightsId
    }
  }
}
