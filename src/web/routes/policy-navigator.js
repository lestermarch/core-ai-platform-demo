const express = require('express');
const crypto = require('crypto');
const { callApim } = require('../lib/apim');
const { appendThreadMessages } = require('../lib/cosmos');
const { buildAgentRequest, extractAnswer } = require('../lib/foundry');

const router = express.Router();
const AGENT_ID = 'policy-navigator';

router.get('/policy-navigator', (req, res) => {
  res.render('policy-navigator/index', {
    pageTitle: 'Policy Navigator',
    threadId: req.query.threadId || ''
  });
});

router.post('/policy-navigator/ask', async (req, res, next) => {
  try {
    const question = (req.body.question || '').trim();
    const threadId = req.body.threadId || crypto.randomUUID();

    if (!question) {
      return res.status(400).json({ error: 'Enter a policy question.' });
    }

    const apiResponse = await callApim({
      path: '/policy-navigator/openai/v1/responses',
      subscriptionKey: process.env.APIM_POLICY_NAV_KEY,
      bearerToken: req.session?.accessToken || 'anonymous',
      body: buildAgentRequest({ agentName: AGENT_ID, input: question })
    });

    const { answer, citations } = extractAnswer(apiResponse);

    try {
      await appendThreadMessages({
        agentId: AGENT_ID,
        threadId,
        messages: [
          { role: 'user', content: question },
          { role: 'assistant', content: answer, citations }
        ]
      });
    } catch (cosmosErr) {
      // Don't fail the request just because we couldn't persist the thread.
      req.log?.warn?.({ err: cosmosErr }, 'Failed to persist policy-navigator thread');
    }

    return res.json({ threadId, answer, citations });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
