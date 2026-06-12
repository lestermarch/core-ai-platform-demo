// Helpers for working with the Azure AI Foundry Responses API.

/**
 * Build the Responses API request body for a Foundry hosted agent.
 */
function buildAgentRequest({ agentName, input }) {
  return {
    input,
    agent_reference: { type: 'agent_reference', name: agentName }
  };
}

/**
 * Extract the final assistant text + citations from a Responses API payload.
 * Foundry returns: { output: [{ type:'message', content:[{ type:'output_text', text, annotations:[...] }] }, ...] }
 */
function extractAnswer(payload) {
  if (!payload || typeof payload !== 'object') {
    return { answer: typeof payload === 'string' ? payload : '', citations: [] };
  }

  const outputs = Array.isArray(payload.output) ? payload.output : [];
  const textParts = [];
  const citations = [];

  for (const item of outputs) {
    if (item.type !== 'message' || item.role !== 'assistant') continue;
    const content = Array.isArray(item.content) ? item.content : [];
    for (const part of content) {
      if (part.type === 'output_text' && typeof part.text === 'string') {
        textParts.push(part.text);
      }
      const annotations = Array.isArray(part.annotations) ? part.annotations : [];
      for (const a of annotations) {
        if (a.type === 'file_citation' || a.type === 'file_path') {
          citations.push({ title: a.filename || a.file_id || 'Document', type: a.type });
        } else if (a.type === 'url_citation') {
          citations.push({ title: a.title || a.url, url: a.url, type: a.type });
        }
      }
    }
  }

  // Fall back to any plain `output_text` field some shapes use.
  if (textParts.length === 0 && typeof payload.output_text === 'string') {
    textParts.push(payload.output_text);
  }

  return { answer: textParts.join('\n').trim(), citations };
}

module.exports = { buildAgentRequest, extractAnswer };
