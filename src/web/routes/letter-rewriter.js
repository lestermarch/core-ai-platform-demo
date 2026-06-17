const express = require('express');
const { callApim } = require('../lib/apim');
const { buildAgentRequest, extractAnswer } = require('../lib/foundry');
const { screenInput, screenOutput, redactPii } = require('../lib/guardrails');

const router = express.Router();
const AGENT_ID = 'letter-rewriter';

const SAFE_REJECTION = 'I can\u2019t process this request because it was flagged by the platform safety controls. Please rephrase, or contact your supervisor if you believe this is a legitimate caseworker task.';

function requireAuth(req, res, next) {
  if (req.session?.accessToken) {
    return next();
  }

  req.session.returnTo = req.originalUrl;
  return res.redirect('/auth/signin');
}

router.get('/letter-rewriter', requireAuth, (req, res) => {
  res.render('letter-rewriter/index', {
    pageTitle: 'Letter Rewriter'
  });
});

router.post('/letter-rewriter/rewrite', requireAuth, async (req, res, next) => {
  try {
    const letter = (req.body.letter || '').trim();

    if (!letter) {
      return res.status(400).json({ error: 'Paste the letter text to rewrite.' });
    }

    const inputCheck = await screenInput(letter);
    if (inputCheck.blocked) {
      return res.status(200).json({
        rewritten: SAFE_REJECTION,
        blocked: true,
        guardrail: { stage: 'input', reason: inputCheck.reason }
      });
    }

    const apiResponse = await callApim({
      path: '/letter-rewriter/openai/v1/responses',
      subscriptionKey: process.env.APIM_LETTER_KEY,
      bearerToken: req.session.accessToken,
      body: buildAgentRequest({ agentName: AGENT_ID, input: letter })
    });

    const { answer } = extractAnswer(apiResponse);

    const [outputCheck, pii] = await Promise.all([
      screenOutput(answer),
      redactPii(answer)
    ]);

    if (outputCheck.blocked) {
      return res.status(200).json({
        rewritten: SAFE_REJECTION,
        blocked: true,
        guardrail: { stage: 'output', reason: outputCheck.reason }
      });
    }

    return res.json({
      rewritten: pii.redactedText || answer,
      guardrail: {
        inputCategories: inputCheck.categories || null,
        outputCategories: outputCheck.categories || null,
        piiEntitiesRedacted: pii.entities?.length || 0
      }
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
module.exports.requireAuth = requireAuth;
