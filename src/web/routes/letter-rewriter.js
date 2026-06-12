const express = require('express');
const { callApim } = require('../lib/apim');
const { buildAgentRequest, extractAnswer } = require('../lib/foundry');

const router = express.Router();
const AGENT_ID = 'letter-rewriter';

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

    const apiResponse = await callApim({
      path: '/letter-rewriter/openai/v1/responses',
      subscriptionKey: process.env.APIM_LETTER_KEY,
      bearerToken: req.session.accessToken,
      body: buildAgentRequest({ agentName: AGENT_ID, input: letter })
    });

    const { answer } = extractAnswer(apiResponse);
    return res.json({ rewritten: answer });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
module.exports.requireAuth = requireAuth;
