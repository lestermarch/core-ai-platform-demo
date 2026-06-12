require('dotenv').config();

if (process.env.APPLICATIONINSIGHTS_CONNECTION_STRING) {
  const appInsights = require('applicationinsights');
  appInsights.setup(process.env.APPLICATIONINSIGHTS_CONNECTION_STRING).start();
}

const path = require('path');
const express = require('express');
const nunjucks = require('nunjucks');
const session = require('express-session');
const cookieParser = require('cookie-parser');
const helmet = require('helmet');
const morgan = require('morgan');

const indexRoutes = require('./routes/index');
const policyNavigatorRoutes = require('./routes/policy-navigator');
const letterRewriterRoutes = require('./routes/letter-rewriter');
const authRoutes = require('./routes/auth');
const healthRoutes = require('./routes/health');

const app = express();
const isProduction = process.env.NODE_ENV === 'production';

const env = nunjucks.configure([
  path.join(__dirname, 'views'),
  path.join(__dirname, 'node_modules', 'govuk-frontend', 'dist')
], {
  autoescape: true,
  express: app,
  noCache: !isProduction
});

env.addGlobal('serviceName', 'DWP Core AI Platform');

app.set('view engine', 'njk');
app.set('views', path.join(__dirname, 'views'));

// Behind App Service / any reverse proxy, trust X-Forwarded-* so req.protocol
// reports 'https' and Set-Cookie Secure works correctly.
app.set('trust proxy', 1);

app.use(helmet({
  contentSecurityPolicy: false
}));
app.use(morgan(isProduction ? 'combined' : 'dev'));
app.use(cookieParser());
app.use(express.urlencoded({ extended: true, limit: '1mb' }));
app.use(express.json({ limit: '1mb' }));
app.use('/govuk', express.static(path.join(__dirname, 'node_modules', 'govuk-frontend', 'dist', 'govuk')));
app.use(express.static(path.join(__dirname, 'public')));

app.use(session({
  name: 'dwp-aidemo.sid',
  secret: process.env.SESSION_SECRET || 'replace-this-demo-session-secret',
  resave: false,
  saveUninitialized: false,
  cookie: {
    httpOnly: true,
    secure: isProduction,
    sameSite: 'lax'
  }
  // Demo only: MemoryStore is not suitable for production scale-out.
}));

app.use((req, res, next) => {
  res.locals.currentPath = req.path;
  res.locals.isAuthenticated = Boolean(req.session?.account);
  res.locals.user = req.session?.account || null;
  res.locals.navigation = [
    { href: '/', text: 'Home', active: req.path === '/' },
    { href: '/policy-navigator', text: 'Policy Navigator', active: req.path.startsWith('/policy-navigator') },
    { href: '/letter-rewriter', text: 'Letter Rewriter', active: req.path.startsWith('/letter-rewriter') },
    req.session?.account
      ? { href: '/auth/signout', text: 'Sign out', active: false }
      : { href: '/auth/signin', text: 'Sign in', active: req.path.startsWith('/auth') }
  ];
  next();
});

app.use(healthRoutes);
app.use(indexRoutes);
app.use(authRoutes);
app.use(policyNavigatorRoutes);
app.use(letterRewriterRoutes);

app.use((req, res) => {
  res.status(404).render('error', {
    pageTitle: 'Page not found',
    message: 'Page not found',
    details: 'Check the web address or use the main navigation.'
  });
});

app.use((err, req, res, next) => {
  console.error(err);
  res.status(err.status || 500).render('error', {
    pageTitle: 'Sorry, there is a problem with the service',
    message: 'Sorry, there is a problem with the service',
    details: isProduction ? 'Try again later.' : err.message
  });
});

const port = process.env.PORT || 3000;
if (require.main === module) {
  app.listen(port, () => {
    console.log(`DWP Core AI Platform web app listening on port ${port}`);
  });
}

module.exports = app;
