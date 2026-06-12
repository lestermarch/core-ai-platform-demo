const { app } = require('@azure/functions');
const { CosmosClient } = require('@azure/cosmos');
const { DefaultAzureCredential } = require('@azure/identity');
const appInsights = require('applicationinsights');

const CASE_STUB_CONTAINER = 'case-stub';
const CORS_HEADERS = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Methods': 'GET, POST',
  'Access-Control-Allow-Headers': 'Content-Type',
};

let cosmosContainer;

if (process.env.APPLICATIONINSIGHTS_CONNECTION_STRING) {
  appInsights
    .setup(process.env.APPLICATIONINSIGHTS_CONNECTION_STRING)
    .setAutoCollectConsole(true, true)
    .setAutoCollectDependencies(true)
    .setAutoCollectExceptions(true)
    .setAutoCollectPerformance(true, true)
    .setAutoCollectRequests(true)
    .start();
}

function jsonResponse(status, jsonBody) {
  return {
    status,
    headers: CORS_HEADERS,
    jsonBody,
  };
}

function getCosmosContainer() {
  if (cosmosContainer) {
    return cosmosContainer;
  }

  const endpoint = process.env.COSMOS_ENDPOINT;
  const databaseName = process.env.COSMOS_DATABASE || 'aidemo';

  if (!endpoint) {
    throw new Error('COSMOS_ENDPOINT is not configured');
  }

  const credential = new DefaultAzureCredential();
  const client = new CosmosClient({
    endpoint,
    aadCredentials: credential,
  });

  cosmosContainer = client.database(databaseName).container(CASE_STUB_CONTAINER);
  return cosmosContainer;
}

async function readBodyCaseId(request) {
  if (request.method !== 'POST') {
    return undefined;
  }

  try {
    const body = await request.json();
    return body && typeof body.caseId === 'string' ? body.caseId : undefined;
  } catch {
    return undefined;
  }
}

function shapeCaseStub(item) {
  return {
    caseId: item.caseId,
    claimantInitials: item.claimantInitials,
    benefit: item.benefit,
    status: item.status,
    lastUpdated: item.lastUpdated,
    notes: item.notes,
  };
}

app.http('getCaseStub', {
  methods: ['GET', 'POST'],
  authLevel: 'anonymous',
  route: 'get-case-stub',
  handler: async (request, context) => {
    const queryCaseId = request.query.get('caseId');
    const bodyCaseId = await readBodyCaseId(request);
    const caseId = (queryCaseId || bodyCaseId || '').trim();

    if (!caseId) {
      return jsonResponse(400, { error: 'missing_caseId' });
    }

    try {
      const container = getCosmosContainer();
      const querySpec = {
        query: 'SELECT TOP 1 * FROM c WHERE c.caseId = @caseId',
        parameters: [{ name: '@caseId', value: caseId }],
      };
      const { resources } = await container.items
        .query(querySpec, { partitionKey: caseId })
        .fetchAll();

      if (!resources.length) {
        return jsonResponse(404, { error: 'not_found' });
      }

      context.log(`Retrieved case stub for caseId ${caseId}`);
      return jsonResponse(200, shapeCaseStub(resources[0]));
    } catch (error) {
      context.error('Failed to retrieve case stub', error);
      return jsonResponse(500, { error: 'internal_error' });
    }
  },
});
