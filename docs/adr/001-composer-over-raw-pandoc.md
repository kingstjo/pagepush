# ADR-001: Composer CMS Over Raw Pandoc


## Context

The project needs a build system to convert Markdown source files into HTML. Two options were evaluated: invoking raw Pandoc commands directly, or using Composer CMS as an orchestration layer invoked via `make`.

## Decision

Use Composer CMS invoked via `make`, not raw Pandoc commands directly.

## Consequences

- Build parity between local development and the Lambda execution environment.
- Requires GNU Make + Bash 5 to be present in the Lambda environment.
- The Lambda layer is ~40MB instead of ~32MB due to the additional Composer tooling.
- Future multi-format output (PDF, EPUB) is available without rework, as Composer abstracts the Pandoc invocation.
