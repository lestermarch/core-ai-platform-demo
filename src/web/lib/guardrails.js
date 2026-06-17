// Foundry-native guardrails client.
//
// Wraps the Content Safety APIs exposed by the Foundry AIServices account at
//   {FOUNDRY_ENDPOINT}/contentsafety/...    (Prompt Shields, text:analyze, groundedness)
//   {FOUNDRY_ENDPOINT}/language/...         (PII detection)
//
// Auth: managed identity via DefaultAzureCredential, scope cognitiveservices.azure.com.
// Telemetry: emits 'guardrail.decision' customEvents to App Insights when configured.
// Fail-open: if CONTENT_SAFETY_ENDPOINT is unset or a call errors, we annotate but
// don't block the request — this is a demo, not a hard safety boundary.

const { DefaultAzureCredential } = require('@azure/identity');

const CS_API_VERSION = '2024-09-01';
const GROUNDEDNESS_API_VERSION = '2024-09-15-preview';
const LANGUAGE_API_VERSION = '2024-11-15-preview';
const SCOPE = 'https://cognitiveservices.azure.com/.default';
const DEFAULT_CATEGORIES = ['Hate', 'SelfHarm', 'Sexual', 'Violence'];
const SEVERITY_BLOCK_THRESHOLD = 4; // matches the RAI policy 'Medium' (4) block point

const endpoint = (process.env.CONTENT_SAFETY_ENDPOINT || '').replace(/\/$/, '');
const credential = endpoint ? new DefaultAzureCredential() : null;
let cachedToken = null;

function appInsightsClient() {
  try {
    const ai = require('applicationinsights');
    return ai.defaultClient || null;
  } catch {
    return null;
  }
}

function trackDecision(stage, decision, properties = {}) {
  const client = appInsightsClient();
  if (!client) return;
  client.trackEvent({
    name: 'guardrail.decision',
    properties: { stage, decision, ...properties }
  });
}

async function getToken() {
  if (!credential) return null;
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresOnTimestamp / 1000 - 60 > now) {
    return cachedToken.token;
  }
  cachedToken = await credential.getToken(SCOPE);
  return cachedToken?.token || null;
}

async function callFoundry(path, body) {
  if (!endpoint) {
    return { skipped: true, reason: 'CONTENT_SAFETY_ENDPOINT not configured' };
  }
  const token = await getToken();
  if (!token) {
    return { skipped: true, reason: 'No access token' };
  }
  const url = `${endpoint}${path}`;
  const res = await fetch(url, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json'
    },
    body: JSON.stringify(body)
  });
  if (!res.ok) {
    const text = await res.text().catch(() => '');
    const err = new Error(`Guardrail call ${path} failed ${res.status}: ${text.slice(0, 200)}`);
    err.status = res.status;
    throw err;
  }
  return res.json();
}

function maxSeverity(categoriesAnalysis = []) {
  let max = 0;
  const breakdown = {};
  for (const c of categoriesAnalysis) {
    const sev = Number(c.severity) || 0;
    breakdown[c.category] = sev;
    if (sev > max) max = sev;
  }
  return { max, breakdown };
}

// Prompt Shields + completion analysis on user input.
// Returns { skipped?, blocked, reason?, attackDetected?, indirectAttackDetected?, categories? }
async function screenInput(userPrompt, retrievedDocuments = []) {
  if (!userPrompt || !endpoint) {
    return { skipped: true, blocked: false };
  }
  try {
    const [shield, analyze] = await Promise.all([
      callFoundry(`/contentsafety/text:shieldPrompt?api-version=${CS_API_VERSION}`, {
        userPrompt,
        documents: retrievedDocuments
      }),
      callFoundry(`/contentsafety/text:analyze?api-version=${CS_API_VERSION}`, {
        text: userPrompt,
        categories: DEFAULT_CATEGORIES,
        outputType: 'EightSeverityLevels'
      })
    ]);

    const attackDetected = Boolean(shield?.userPromptAnalysis?.attackDetected);
    const indirectAttackDetected = (shield?.documentsAnalysis || [])
      .some((d) => d?.attackDetected);
    const { max, breakdown } = maxSeverity(analyze?.categoriesAnalysis);
    const harmfulInput = max >= SEVERITY_BLOCK_THRESHOLD;
    const blocked = attackDetected || indirectAttackDetected || harmfulInput;

    let reason = null;
    if (attackDetected) reason = 'jailbreak_attempt';
    else if (indirectAttackDetected) reason = 'indirect_prompt_injection';
    else if (harmfulInput) reason = 'harmful_input';

    trackDecision('input', blocked ? 'block' : 'allow', {
      reason: reason || 'clean',
      attackDetected,
      indirectAttackDetected,
      maxSeverity: max,
      ...flatten('cat', breakdown)
    });

    return { blocked, reason, attackDetected, indirectAttackDetected, categories: breakdown };
  } catch (err) {
    trackDecision('input', 'error', { error: err.message });
    return { skipped: true, blocked: false, error: err.message };
  }
}

// Text category analysis on model output, optional groundedness check against sources.
async function screenOutput(text, { groundingSources = null, task = 'QnA', query = null } = {}) {
  if (!text || !endpoint) {
    return { skipped: true, blocked: false };
  }
  try {
    const analyzePromise = callFoundry(
      `/contentsafety/text:analyze?api-version=${CS_API_VERSION}`,
      { text, categories: DEFAULT_CATEGORIES, outputType: 'EightSeverityLevels' }
    );

    let groundednessPromise = Promise.resolve(null);
    if (groundingSources && groundingSources.length > 0) {
      const body = {
        domain: 'Generic',
        task,
        text,
        groundingSources
      };
      if (task === 'QnA' && query) body.qna = { query };
      groundednessPromise = callFoundry(
        `/contentsafety/text:detectGroundedness?api-version=${GROUNDEDNESS_API_VERSION}`,
        body
      ).catch((err) => ({ error: err.message }));
    }

    const [analyze, groundedness] = await Promise.all([analyzePromise, groundednessPromise]);
    const { max, breakdown } = maxSeverity(analyze?.categoriesAnalysis);
    const harmful = max >= SEVERITY_BLOCK_THRESHOLD;
    const ungrounded = Boolean(groundedness && groundedness.ungroundedDetected);

    const blocked = harmful; // groundedness is annotate-only
    let reason = null;
    if (harmful) reason = 'harmful_output';
    else if (ungrounded) reason = 'ungrounded';

    trackDecision('output', blocked ? 'block' : (ungrounded ? 'warn' : 'allow'), {
      reason: reason || 'clean',
      maxSeverity: max,
      ungrounded,
      ungroundedPercentage: groundedness?.ungroundedPercentage ?? null,
      ...flatten('cat', breakdown)
    });

    return {
      blocked,
      reason,
      categories: breakdown,
      groundedness: groundedness ? {
        ungroundedDetected: ungrounded,
        ungroundedPercentage: groundedness.ungroundedPercentage ?? null
      } : null
    };
  } catch (err) {
    trackDecision('output', 'error', { error: err.message });
    return { skipped: true, blocked: false, error: err.message };
  }
}

// PII detection via the Language sibling API on the same Foundry account.
// Returns { skipped?, redactedText, entities: [{category, text, offset, length, confidence}] }
async function redactPii(text, language = 'en') {
  if (!text || !endpoint) {
    return { skipped: true, redactedText: text, entities: [] };
  }
  try {
    const payload = {
      kind: 'PiiEntityRecognition',
      parameters: { modelVersion: 'latest' },
      analysisInput: { documents: [{ id: '1', language, text }] }
    };
    const result = await callFoundry(
      `/language/:analyze-text?api-version=${LANGUAGE_API_VERSION}`,
      payload
    );
    const doc = result?.results?.documents?.[0] || {};
    const entities = (doc.entities || []).map((e) => ({
      category: e.category,
      subcategory: e.subcategory,
      text: e.text,
      offset: e.offset,
      length: e.length,
      confidence: e.confidenceScore
    }));
    trackDecision('pii', entities.length > 0 ? 'redacted' : 'clean', {
      entityCount: entities.length,
      ...flatten('pii', entities.reduce((acc, e) => {
        acc[e.category] = (acc[e.category] || 0) + 1;
        return acc;
      }, {}))
    });
    return {
      redactedText: doc.redactedText || text,
      entities
    };
  } catch (err) {
    trackDecision('pii', 'error', { error: err.message });
    return { skipped: true, redactedText: text, entities: [], error: err.message };
  }
}

function flatten(prefix, obj) {
  const out = {};
  for (const [k, v] of Object.entries(obj || {})) {
    out[`${prefix}.${k}`] = v;
  }
  return out;
}

module.exports = {
  screenInput,
  screenOutput,
  redactPii,
  isConfigured: () => Boolean(endpoint)
};
