const express = require('express');

const router = express.Router();

router.get('/', (req, res) => {
  res.render('index', {
    pageTitle: 'DWP Core AI Platform',
    cards: [
      {
        title: 'Policy Navigator',
        href: '/policy-navigator',
        description: 'Ask questions about public DWP policy guidance and receive grounded answers with citations.'
      },
      {
        title: 'Letter Rewriter',
        href: '/letter-rewriter',
        description: 'Sign in to rewrite benefits letters in clear, plain English.'
      }
    ]
  });
});

module.exports = router;
