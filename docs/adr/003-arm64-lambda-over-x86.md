# ADR-003: arm64 Lambda Over x86_64


## Context

AWS Lambda supports two processor architectures: `x86_64` and `arm64` (Graviton2). Both Pandoc and YQ ship static binaries for both architectures, so there is no functional constraint forcing a choice.

## Decision

Use `arm64` (Graviton2) for the Lambda function and its associated layer.

## Consequences

- ~20% cheaper per invocation compared to equivalent x86_64 functions.
- Same or better performance for I/O-bound builds such as Markdown-to-HTML conversion.
- All layer binaries must be compiled for arm64 Linux — x86_64 binaries will not execute.
- The build-layer script must verify binary architecture (e.g., via `file` command) to catch mismatches early.
