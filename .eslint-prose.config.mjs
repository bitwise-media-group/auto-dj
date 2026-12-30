// Copyright 2026 BitWise Media Group Ltd
// SPDX-License-Identifier: MIT
//
// Repo-local prose lint config: extends the toolchain house rules
// (.mise/.eslint-prose.config.mjs) rather than copying them, so house rule
// changes still flow in; prose.sh prefers this file over the house one.
// Only the deltas below are repo-specific.
import house from "./.mise/.eslint-prose.config.mjs";

export default [
  ...house,
  // Docs-site pages lay out cue diagrams (div/span/b/i/small) and embed a
  // video (iframe) with inline HTML that Material renders.
  {
    files: ["docs/**/*.md"],
    rules: {
      "markdown/no-html": ["error", { allowed: ["b", "div", "i", "iframe", "small", "span"] }],
    },
  },
];
