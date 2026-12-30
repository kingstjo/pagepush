# Contributing to PagePush

## Getting Started

1. [**Fork**](https://github.com/kingstjo/pagepush/fork) the repository
2. Clone your fork and create a branch:
   ```bash
   git clone --recurse-submodules https://github.com/<your-username>/pagepush.git
   cd pagepush && git checkout -b feat/my-change
   ```

## What Lives Here

This repo contains the **platform**, not tenant content:

| Directory | What to contribute |
|---|---|
| `infra/` | CDK stack, constructs, IAM policies |
| `lambda/` | Bootstrap script, error handling |
| `layers/` | Layer build script, dependency management |
| `docs/adr/` | Architecture decisions |
| `SPEC.md` | Technical specification |

Tenant content (Markdown, `.composer.yml`, CSS) is managed in S3, not in this repo.
The `content/` directory is an example for reference only.

## Making Changes

- Read [SPEC.md](SPEC.md) before modifying infrastructure or build pipeline
- Check [docs/adr/](docs/adr/) for architecture decisions and their rationale
- Keep commits focused — one concern per commit
- For CDK changes, follow the [AWS CDK Developer Guide](https://docs.aws.amazon.com/cdk/v2/guide/home.html)
- For Lambda/layer changes, refer to the Bootstrap Contract and Lambda Layer sections in [SPEC.md](SPEC.md)

## Submitting a Pull Request

1. Push your branch and open a PR
2. Describe what your change does and why
3. Link any related issues

## Conventions

- **Commits:** `type(scope): description` — types: `feat`, `fix`, `docs`, `chore`, `refactor`, `test`
- **Branches:** `feat/`, `fix/`, `docs/`, `chore/` prefixes

## Updating the Composer Submodule

Only maintainers should update the pinned Composer version:

```bash
cd .Composer && git pull origin main && cd ..
git add .Composer
git commit -m "chore: update Composer to $(cd .Composer && git rev-parse --short HEAD)"
```

## Questions

Open an [issue](https://github.com/kingstjo/pagepush/issues) on GitHub.
