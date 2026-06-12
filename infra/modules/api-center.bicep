targetScope = 'resourceGroup'

@description('Azure region for API Center.')
param location string

@description('Stable 6-character suffix used in demo resource names.')
param resourceSuffix string

@description('Tags applied to every resource in the demo platform.')
param tags object = {}

var apiCenterName = 'dwp-aidemo-apic-${resourceSuffix}'

resource apiCenter 'Microsoft.ApiCenter/services@2024-03-01' = {
  name: apiCenterName
  location: location
  tags: tags
  sku: {
    name: 'Free'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {}
}

resource defaultWorkspace 'Microsoft.ApiCenter/services/workspaces@2024-03-01' = {
  parent: apiCenter
  name: 'default'
  properties: {
    title: 'Default workspace'
    description: 'Default API Center workspace for the DWP Core AI Platform demo.'
  }
}

resource policyNavigatorApi 'Microsoft.ApiCenter/services/workspaces/apis@2024-03-01' = {
  parent: defaultWorkspace
  name: 'policy-navigator-api'
  properties: {
    title: 'Policy Navigator API'
    description: 'APIM facade for the Policy Navigator Foundry agent.'
    kind: 'REST'
    customProperties: {
      apiType: 'rest'
    }
  }
}

resource letterRewriterApi 'Microsoft.ApiCenter/services/workspaces/apis@2024-03-01' = {
  parent: defaultWorkspace
  name: 'letter-rewriter-api'
  properties: {
    title: 'Letter Rewriter API'
    description: 'APIM facade for the Letter Rewriter Foundry agent.'
    kind: 'REST'
    customProperties: {
      apiType: 'rest'
    }
  }
}

resource getCaseStubApi 'Microsoft.ApiCenter/services/workspaces/apis@2024-03-01' = {
  parent: defaultWorkspace
  name: 'get-case-stub-api'
  properties: {
    title: 'Get Case Stub MCP Tool API'
    description: 'MCP-compatible API for returning a synthetic claimant case stub.'
    kind: 'REST'
    customProperties: {
      apiType: 'mcp'
    }
  }
}

output apiCenterName string = apiCenter.name
output apiCenterPortalUrl string = 'https://portal.azure.com/#view/Microsoft_Azure_ApiCenter/ServiceMenuBlade/~/overview/resourceId/${apiCenter.id}'
