const express = require('express');
const crypto = require('crypto');
const msal = require('@azure/msal-node');

const router = express.Router();

function isAuthConfigured() {
  return Boolean(process.env.ENTRA_CLIENT_ID && process.env.ENTRA_TENANT_ID && process.env.ENTRA_CLIENT_SECRET);
}

function getScopes() {
  return (process.env.ENTRA_SCOPES || 'User.Read')
    .split(/[ ,]+/)
    .map((scope) => scope.trim())
    .filter(Boolean);
}

function getRedirectUri(req) {
  if (process.env.ENTRA_REDIRECT_URI) {
    return process.env.ENTRA_REDIRECT_URI;
  }

  return `${req.protocol}://${req.get('host')}/auth/callback`;
}

function getClient() {
  return new msal.ConfidentialClientApplication({
    auth: {
      clientId: process.env.ENTRA_CLIENT_ID,
      authority: `https://login.microsoftonline.com/${process.env.ENTRA_TENANT_ID}`,
      clientSecret: process.env.ENTRA_CLIENT_SECRET
    }
  });
}

router.get('/auth/signin', async (req, res, next) => {
  try {
    if (!isAuthConfigured()) {
      return res.status(503).render('auth/not-configured', {
        pageTitle: 'Authentication not configured'
      });
    }

    const state = crypto.randomUUID();
    req.session.authState = state;

    const authUrl = await getClient().getAuthCodeUrl({
      scopes: getScopes(),
      redirectUri: getRedirectUri(req),
      state
    });

    return res.redirect(authUrl);
  } catch (err) {
    return next(err);
  }
});

router.get('/auth/callback', async (req, res, next) => {
  try {
    if (!isAuthConfigured()) {
      return res.status(503).render('auth/not-configured', {
        pageTitle: 'Authentication not configured'
      });
    }

    if (!req.query.code || req.query.state !== req.session.authState) {
      return res.status(400).render('error', {
        pageTitle: 'Sign in failed',
        message: 'Sign in failed',
        details: 'The authentication response was invalid. Try signing in again.'
      });
    }

    const tokenResponse = await getClient().acquireTokenByCode({
      code: req.query.code,
      scopes: getScopes(),
      redirectUri: getRedirectUri(req)
    });

    req.session.account = tokenResponse.account;
    req.session.accessToken = tokenResponse.accessToken;
    delete req.session.authState;

    const returnTo = req.session.returnTo || '/letter-rewriter';
    delete req.session.returnTo;
    return res.redirect(returnTo);
  } catch (err) {
    return next(err);
  }
});

router.get('/auth/signout', (req, res, next) => {
  req.session.destroy((err) => {
    if (err) {
      return next(err);
    }

    return res.redirect('/');
  });
});

module.exports = router;
