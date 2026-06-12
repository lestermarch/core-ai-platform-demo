function getBaseUrl() {
  const baseUrl = process.env.APIM_BASE_URL;
  if (!baseUrl) {
    const err = new Error('APIM_BASE_URL is not configured.');
    err.status = 503;
    throw err;
  }

  return baseUrl.replace(/\/$/, '');
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function callApim({ path, subscriptionKey, bearerToken, body }) {
  if (!subscriptionKey) {
    const err = new Error('APIM subscription key is not configured.');
    err.status = 503;
    throw err;
  }

  const url = `${getBaseUrl()}${path.startsWith('/') ? path : `/${path}`}`;
  const headers = {
    'Content-Type': 'application/json',
    'Ocp-Apim-Subscription-Key': subscriptionKey
  };

  if (bearerToken) {
    headers.Authorization = `Bearer ${bearerToken}`;
  }

  let response = await fetch(url, {
    method: 'POST',
    headers,
    body: JSON.stringify(body)
  });

  if (response.status === 429) {
    await sleep(1000);
    response = await fetch(url, {
      method: 'POST',
      headers,
      body: JSON.stringify(body)
    });
  }

  const text = await response.text();
  let payload;
  try {
    payload = text ? JSON.parse(text) : {};
  } catch {
    payload = text;
  }

  if (!response.ok) {
    const err = new Error(typeof payload === 'string' ? payload : payload.message || 'APIM request failed.');
    err.status = response.status;
    err.details = payload;
    throw err;
  }

  return payload;
}

module.exports = { callApim };
