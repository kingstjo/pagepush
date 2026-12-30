# ADR-002: System Fonts Over Google Fonts


## Context

The original site used the Inter typeface loaded from Google Fonts CDN. When Pandoc's `--embed-resources` flag is used to produce a self-contained HTML file, it base64-encodes all referenced font data inline, inflating the HTML output from 19KB to 2.1MB — a 110× size increase.

## Decision

Use a system font stack (`system-ui, sans-serif`) with no external font imports.

## Consequences

- HTML output is 19KB instead of 2.1MB.
- Zero external network requests at page load time, improving privacy and load speed.
- Visual difference is minimal: San Francisco (macOS) and Segoe UI (Windows) are both similar in appearance to Inter.
- Aligns with the Composer ecosystem convention for font handling.
