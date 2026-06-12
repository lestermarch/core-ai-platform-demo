const { CosmosClient } = require('@azure/cosmos');
const { DefaultAzureCredential } = require('@azure/identity');

let containerPromise;

async function getThreadsContainer() {
  if (!process.env.COSMOS_ENDPOINT) {
    console.warn('COSMOS_ENDPOINT is not configured; thread persistence is disabled.');
    return null;
  }

  if (!containerPromise) {
    containerPromise = Promise.resolve().then(() => {
      const client = new CosmosClient({
        endpoint: process.env.COSMOS_ENDPOINT,
        aadCredentials: new DefaultAzureCredential()
      });
      const database = client.database(process.env.COSMOS_DATABASE_NAME || 'aidemo');
      return database.container(process.env.COSMOS_THREADS_CONTAINER || 'threads');
    });
  }

  return containerPromise;
}

async function appendThreadMessages({ agentId, threadId, messages }) {
  const container = await getThreadsContainer();
  if (!container) {
    return null;
  }

  const now = new Date().toISOString();
  let thread;

  try {
    const response = await container.item(threadId, agentId).read();
    thread = response.resource;
  } catch (err) {
    if (err.code !== 404) {
      throw err;
    }

    thread = {
      id: threadId,
      agentId,
      createdAt: now,
      messages: []
    };
  }

  thread.updatedAt = now;
  thread.messages.push(...messages.map((message) => ({
    ...message,
    createdAt: now
  })));

  const response = await container.items.upsert(thread);
  return response.resource;
}

module.exports = { getThreadsContainer, appendThreadMessages };
