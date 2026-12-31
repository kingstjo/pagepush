# ADR-007: x86_64 Lambda with Composer _update-all

## Context

The spec originally called for arm64 Lambda (20% cheaper). However, Composer's
Makefile hardcodes `linux-amd64` download URLs for Pandoc and YQ with
unconditional `override` directives — there is no way to configure arm64
downloads via `.composer.mk` or environment variables.

Three options were evaluated:
1. `build-layer.sh` constructs arm64 URLs independently (bypasses Composer)
2. Fork Composer to add arm64 support (maintenance burden)
3. Use x86_64 and let `make _update-all` fetch binaries natively

## Decision

Use x86_64 (`lambda.Architecture.X86_64`) and fetch binaries via Composer's
`make _update-all`. This keeps the layer build aligned with Composer's
intended toolchain and avoids maintaining parallel download logic.

## Consequences

- Layer build uses `make _update-all` — single command, no manual URL construction
- 20% higher Lambda cost vs arm64 (~$0.0002/month difference at our scale)
- Binary architecture verification is simpler (matches Composer's defaults)
- When Composer adds arm64 Linux support, switching is a one-line CDK change

## TODO

- Open feature request on github.com/garybgenett/composer for arm64 Linux binary support
- When available, update `infra/lib/pagepush-site.ts` and `infra/lib/infra-stack.ts`
  to `lambda.Architecture.ARM_64` and update `build-layer.sh` accordingly
