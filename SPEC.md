# Composer Sites — Project Specification

## Terminology

The key words "MUST", "MUST NOT", "REQUIRED", "SHALL", "SHALL NOT", "SHOULD",
"SHOULD NOT", "RECOMMENDED", "MAY", and "OPTIONAL" in this document are to be
interpreted as described in [[RFC 2119]] [[RFC 8174]] (collectively BCP 14) when, and only when,
they appear in ALL CAPITALS, as shown here.

## Definitions

| Term | Definition |
|---|---|
| **Composer CMS** | GNU Make-based Content Make System by Gary B. Genett. Wraps Pandoc with configuration, multi-format output, and site generation. |
| **Pandoc** | Universal document converter. Core engine Composer uses for Markdown-to-HTML conversion. |
| **YQ** | Command-line YAML processor. Used by Composer for `.composer.yml` site configuration. Required by Composer when `.composer.yml` files are present in the directory tree (verified: Makefile guards YQ execution with `ifneq ($(COMPOSER_YML_LIST),)`). The layer MUST include it because `.composer.yml` is the default tenant configuration method. |
| **`.composer.mk`** | GNU Make configuration file. Controls build variables (`c_toc`, `c_css`, `c_options`, etc.). Does NOT require YQ. |
| **`.composer.yml`** | YAML configuration file. The **primary** build configuration for site mode. Controls navbars, columns, library, metadata, search, header/footer includes, and CSS overlays. Processed by YQ. MUST be used as the default tenant configuration method. |
| **Site mode** | Composer intended website generation mode, enabled by `c_site=1`. Wraps HTML output in a Bootstrap layout with navigation panels, sidebars, metadata, and search — all driven by `.composer.yml`. |
| **Fenced div** | Pandoc Markdown extension (`::: {.class}`) that generates `<div>` elements with CSS classes. |
| **Section wrapping** | Pandoc behavior where headings inside fenced divs get wrapped in `<section>` elements, merging the div's attributes. Prevented by placing `<!-- -->` before the heading. Observed with Pandoc 3.15; not yet verified whether Pandoc 3.8.3 (Composer pinned version) exhibits the same behavior — see Open Questions. |
| **Include file** | HTML fragment injected before or after the document body via Pandoc's `--include-before-body` and `--include-after-body` flags. Available as a custom tenant override but NOT the default path — site mode handles this via `.composer.yml` `config.pages.header/footer`. |
| **Composer layer** | Lambda layer containing Pandoc, YQ, GNU Make, and Composer Makefile + artifacts. |
| **Config precedence** | Lambda env vars override S3 config, which overrides repo defaults. Env var overrides are applied via `sed -i` on `.composer.mk` before `make` runs — GNU Make `override` directives defeat command-line variable assignments (verified). |

## Overview

Static site build pipeline using **Composer CMS** on AWS Lambda, deployed via **AWS CDK**.
Content is authored in Pandoc Markdown, built to HTML by a Lambda function triggered on
source file changes in S3, and served from a deploy bucket via CloudFront.


The default build path uses Composer **site mode** (`c_site=1`) with `.composer.yml` for all site configuration — navbars, footers, layout, metadata, and CSS overlays. This is Composer intended workflow and avoids duplicating functionality with custom templates.

Build configuration is externalized via:
1. **S3 config directory** — `.composer.mk`, `.composer.yml`, and optional CSS overrides stored in a dedicated config prefix in the source bucket
2. **Lambda environment variables** — runtime overrides for bucket names, paths, and build flags

Tenants MAY provide custom `header.html` / `footer.html` include files for advanced use cases, but this is NOT expected. The `.composer.yml` YAML configuration SHOULD be sufficient for most tenant sites.

This separation allows multiple sites to share the same Lambda + layer, differentiated only by their S3 content and config paths.

---

## Architecture

```
┌─────────────┐  S3 Event   ┌──────────────┐  deploy   ┌─────────────┐  CDN    ┌────────────┐
│  S3 Source   │────────────→│    Lambda     │─────────→│  S3 Deploy   │───────→│ CloudFront │
│  Bucket      │             │  (Composer)   │          │  Bucket      │        │            │
│              │  ← pull ───│              │          │              │        │            │
│ content/*    │             │ Composer layer│          │ index.html   │        │ example.com│
└─────────────┘             └──────────────┘          │ site.css     │        └────────────┘
                                                       └─────────────┘
```

---

## Repository Structure

```
pagepush/
├── .Composer/                  ← git submodule: github.com/garybgenett/composer (pinned SHA)
├── content/                    ← source files (uploaded to S3 source bucket)
│   ├── index.md                ← page content (Pandoc Markdown with fenced divs)
│   ├── site.css               ← styling (system-ui fonts, no external font imports)
│   ├── .composer.mk            ← Composer Make config
│   └── .composer.yml           ← Composer site config (navbars, layout, metadata)
├── infra/                      ← CDK app (TypeScript)
│   ├── bin/app.ts
│   ├── lib/site-stack.ts
│   ├── cdk.json
│   ├── package.json
│   └── tsconfig.json
├── lambda/
│   └── bootstrap               ← provided.al2023 custom runtime entrypoint (shell script)
├── layers/
│   └── build-layer.sh          ← builds the Composer Lambda layer (Pandoc + YQ + Make + Composer)
├── .github/workflows/
│   └── deploy.yml              ← GitHub Actions: CDK deploy + content upload
├── .gitmodules                 ← submodule reference to Composer
├── Makefile                    ← local dev convenience (uses .Composer for local builds)
└── README.md
```

---

## Constraints

### Composer CMS

- Composer is referenced as a **git submodule** at `.Composer/`, pinned to a specific commit SHA
- Submodule source: `https://github.com/garybgenett/composer.git`
- Version updates are deliberate: `cd .Composer && git checkout <SHA> && cd .. && git add .Composer`
- The Lambda layer MUST include the Composer Makefile and artifacts, NOT just Pandoc
- The Lambda build MUST invoke Composer via `make`, not raw Pandoc commands
- This ensures the build output matches local development exactly

### Lambda Layer — Composer Build Layer

The layer MUST contain all tools Composer needs to run:

| Component | Source | Required |
|---|---|---|
| **Pandoc** | GitHub releases, version pinned to `PANDOC_VER` in Composer Makefile | Yes |
| **YQ** | GitHub releases, version pinned to `YQ_VER` in Composer Makefile | Yes |
| **GNU Make** | Amazon Linux package or static binary | Yes — MUST be included. Confirmed absent from `provided.al2023` minimal image (~85 packages, no build tools). |
| **Composer Makefile** | From `.Composer/` submodule | Yes |
| **Composer artifacts** | Extracted via `make creator` or copied from `.Composer/artifacts/` | Yes |

Layer target versions MUST match Composer's pinned versions (currently):
- Pandoc: **3.8.3** (`PANDOC_VER` in Makefile)
- YQ: **4.52.2** (`YQ_VER` in Makefile)

Layer structure:
```
/opt/
├── bin/
│   ├── pandoc              ← static arm64 binary
│   ├── yq                  ← static arm64 binary
│   └── make                ← REQUIRED (absent from al2023)
└── composer/
    ├── Makefile            ← the Composer Makefile
    └── artifacts/          ← templates, CSS, reference docs
```

The `build-layer.sh` script MUST:
1. Read `PANDOC_VER` and `YQ_VER` from the Composer Makefile (not hardcode versions)
2. Download arm64 Linux binaries from GitHub releases
3. Copy Composer Makefile and artifacts from the submodule
4. Package into a zip suitable for `aws_lambda.LayerVersion`
5. Verify binary architectures match arm64
6. Include GNU Make binary (confirmed absent from `provided.al2023` arm64 runtime)

### Lambda Function

| Setting | Value | Rationale |
|---|---|---|
| Runtime | `provided.al2023` | Minimal — no unused interpreters |
| Architecture | `arm64` | 20% cheaper than x86, Pandoc/YQ ship arm64 |
| Memory | 256 MB | Pandoc needs ~128 MB; headroom for Make |
| Timeout | 60 seconds | Generous; expect ~5 sec builds |
| Ephemeral storage | 512 MB (default) | Sufficient for source + output |

The `bootstrap` script MUST:
1. Pull source files from the S3 source bucket to `/tmp/build/`
2. Set up Composer symlink: `ln -s /opt/composer /tmp/build/.Composer`
3. Set PATH to include `/opt/bin/`
4. Run `make -f .Composer/Makefile install` (creates the project Makefile)
5. Run `make ${COMPOSER_TARGETS}` (builds via Composer; defaults to `index.html`)
6. Upload built artifacts to the S3 deploy bucket
7. Report success/failure to Lambda runtime API

The bootstrap MUST NOT:
- Call Pandoc directly (must go through Composer's `make`)
- Hardcode Pandoc flags (Composer manages these via `.composer.mk`)
- Modify the Composer Makefile or artifacts


### Bootstrap Contract

#### S3 Event Structure

The Lambda is triggered by S3 event notifications. The event payload structure:

```json
{
  "Records": [{
    "s3": {
      "bucket": { "name": "pagepush-sites" },
      "object": { "key": "acme/content/index.md" }
    }
  }]
}
```

- `Records` is always an array — bootstrap MUST iterate all records
- `Records[].s3.object.key` is URL-encoded — bootstrap MUST URL-decode before use
- `eventName` may be `ObjectCreated:Put`, `ObjectCreated:Post`, `ObjectCreated:Copy`, or `ObjectCreated:CompleteMultipartUpload`

#### Runtime API Contract

The `provided.al2023` custom runtime uses the Lambda Runtime API:

| Phase | Method | Endpoint | Purpose |
|---|---|---|---|
| Poll | `GET` | `/2018-06-01/runtime/invocation/next` | Block-wait for next event |
| Success | `POST` | `/2018-06-01/runtime/invocation/{RequestId}/response` | Return build result |
| Invocation error | `POST` | `/2018-06-01/runtime/invocation/{RequestId}/error` | Report build failure |
| Init error | `POST` | `/2018-06-01/runtime/init/error` | Report startup failure, then exit |

Base URL: `http://${AWS_LAMBDA_RUNTIME_API}/2018-06-01/...`

#### Error Handling

- Bootstrap MUST use `set -euo pipefail` during init phase only
- Bootstrap MUST NOT use `set -e` inside the processing loop — handler failures MUST be caught and reported via the `/error` endpoint, not crash the bootstrap
- Bootstrap MUST use `trap ERR` during init to report init failures to `/runtime/init/error`
- On invocation error, bootstrap MUST report to `/runtime/invocation/{RequestId}/error` and **continue the loop** — never `exit` inside the loop
- If bootstrap process exits, Lambda cold-starts a new execution environment

#### Config Override Mechanism

Composer's `.composer.mk` uses GNU Make `override` directives, which defeat command-line variable assignments (`make VAR=val` does NOT work). The bootstrap MUST use `sed -i` to modify `.composer.mk` before invoking `make`:

| Env Variable | Operation | Rationale |
|---|---|---|
| `COMPOSER_TARGETS` | **Replace** value in `.composer.mk` | Operator controls exact build targets |
| `COMPOSER_FLAGS` | **Append** to `c_options` in `.composer.mk` | Additive flags, not replacement |
| `SOURCE_BUCKET` | Shell variable only — never touches `.composer.mk` | Bootstrap plumbing |
| `DEPLOY_BUCKET` | Shell variable only — never touches `.composer.mk` | Bootstrap plumbing |

⚠️ If the bootstrap uses `make COMPOSER_TARGETS=about.html` without `sed -i`, it will silently build `index.html` instead — no error, wrong output.

### External Build Configuration

Build configuration MUST be loadable from outside the repo via S3 and Lambda env vars. The **primary configuration file** is `.composer.yml` — this is Composer native site configuration format processed by YQ. Tenants configure their site through YAML, not custom HTML templates.

#### S3 Config Directory

The source bucket MUST support a config prefix alongside content:

```
s3://<tenant>-content/
├── content/                    ← page content (index.md, etc.)
│   ├── index.md
│   └── site.css
├── config/                     ← build config
│   ├── .composer.mk            ← overrides repo defaults
│   ├── .composer.yml           ← site configuration (navbars, layout, metadata)
│   └── custom.css              ← additional CSS overlay
```

Tenants MAY also provide custom include files (`header.html`, `footer.html`) in `config/` for advanced customization, but `.composer.yml` SHOULD be used instead when Composer site mode supports the desired feature.

The bootstrap script MUST:
1. Pull `content/*` to `/tmp/build/`
2. Pull `config/*` to `/tmp/build/`, **overwriting** any same-named files from content
3. This means S3 config files take precedence over repo-bundled defaults

If `config/` is empty or missing, the build MUST fall back to repo defaults.

#### Lambda Environment Variables

The Lambda function MUST support these environment variables:

| Variable | Required | Default | Purpose |
|---|---|---|---|
| `SOURCE_BUCKET` | Yes | — | S3 bucket containing source content |
| `DEPLOY_BUCKET` | Yes | — | S3 bucket for built output |
| `CONTENT_PREFIX` | No | `content/` | S3 prefix for page content |
| `CONFIG_PREFIX` | No | `config/` | S3 prefix for build config overrides |
| `DEPLOY_PREFIX` | No | `/` | S3 prefix for output files |
| `CLOUDFRONT_DISTRIBUTION_ID` | No | — | Distribution to invalidate after deploy |
| `COMPOSER_TARGETS` | No | `index.html` | Override build targets (space-separated) |
| `COMPOSER_FLAGS` | No | — | Additional flags appended to `c_options` |

The bootstrap MUST:
- Read all env vars at invocation time (not baked into the layer)
- Use `CONTENT_PREFIX` and `CONFIG_PREFIX` to construct S3 sync paths
- If `COMPOSER_TARGETS` is set, override the value in `.composer.mk`
- If `COMPOSER_FLAGS` is set, append to `c_options` in `.composer.mk`
- If `CLOUDFRONT_DISTRIBUTION_ID` is set, run invalidation after deploy

#### Multi-Site Pattern

The opinionated default is **shared source bucket, separate deploy buckets**:

- **Source bucket** (`pagepush-sites`) — shared across all tenants, scoped by prefix.
  Content is operator-managed; tenants do not have direct S3 access.
- **Deploy buckets** (`<tenant>-hosting`) — one per tenant. Each maps 1:1 to its own
  CloudFront distribution with a separate domain, TLS certificate, and cache.

```
Shared source bucket:                  Per-tenant deploy buckets:

s3://pagepush-sites/                   s3://acme-hosting/
├── acme/                              ├── index.html
│   ├── content/                       └── site.css
│   │   ├── index.md
│   │   └── site.css                   s3://widget-co-hosting/
│   └── config/                        ├── index.html
│       ├── .composer.mk               └── site.css
│       ├── .composer.yml
│       └── custom.css
└── widget-co/
    ├── content/
    └── config/
```

Default env vars for tenant "acme":
```
SOURCE_BUCKET=pagepush-sites          # shared source bucket
CONTENT_PREFIX=acme/content/          # tenant-scoped prefix
CONFIG_PREFIX=acme/config/            # tenant-scoped prefix
DEPLOY_BUCKET=acme-hosting            # isolated deploy bucket
DEPLOY_PREFIX=/                       # root of deploy bucket
```

Tenants MAY override to fully separate buckets for complete isolation:
```
SOURCE_BUCKET=acme-content            # own source bucket
CONTENT_PREFIX=content/               # standard paths
CONFIG_PREFIX=config/
DEPLOY_BUCKET=acme-hosting
```

One Lambda + layer serves all tenants. Each tenant is a separate Lambda function
instance with different env vars pointing to their source prefix and deploy bucket.

The CDK stack MUST support creating multiple Lambda function instances from the
same layer, each with different environment variable configurations. This SHOULD
be implemented as a `PagepushSite` construct:

```typescript
const sharedSource = new s3.Bucket(this, 'SourceBucket');
const pagepushLayer = new PagepushLayer(this, 'Layer');

new PagepushSite(this, 'Acme', {
  sourceBucket: sharedSource,
  deployBucket: new s3.Bucket(this, 'AcmeHosting'),
  pagepushLayer: pagepushLayer,
  contentPrefix: 'acme/content/',
  configPrefix: 'acme/config/',
});

new PagepushSite(this, 'WidgetCo', {
  sourceBucket: sharedSource,
  deployBucket: new s3.Bucket(this, 'WidgetCoHosting'),
  pagepushLayer: pagepushLayer,
  contentPrefix: 'widget-co/content/',
  configPrefix: 'widget-co/config/',
});
```

### S3 Buckets

**Source bucket** (`pagepush-sites` — shared, one per deployment):
- Contains all tenants' content and config under tenant-scoped prefixes
- S3 event notification MUST trigger Lambda on `s3:ObjectCreated:*` for the tenant's prefix
- Default filter covers entire tenant prefix (content + config changes trigger rebuilds)
- Filter is configurable per-tenant via S3 event notification rules
- Versioning MUST be enabled (content history and rollback)
- Public access MUST be blocked
- Tenants MAY override to a dedicated source bucket for full isolation

**Deploy bucket** (`<tenant>-hosting` — one per tenant):
- Contains built HTML + CSS output for a single tenant
- MUST be configured as CloudFront origin via OAC
- Public access MUST be via CloudFront OAC only
- Cache headers SHOULD be set: `max-age=3600` for HTML, `max-age=86400` for CSS
- Each deploy bucket maps 1:1 to a CloudFront distribution

### CloudFront Distribution

- MUST use deploy S3 bucket via OAC (Origin Access Control) as origin
- MUST set `index.html` as default root object
- SHOULD use `PriceClass_100` (North America + Europe)
- MUST use TLSv1.2 minimum
- Custom domain MUST be configurable via CDK context (not hardcoded)
- Cache invalidation: Lambda MUST invalidate `/*` after deploy

### CDK Stack

- Language: **TypeScript**
- CDK version: v2 (latest)
- Single stack: `PagepushStack`
- All resources in one stack (source bucket, deploy bucket, Lambda, layer, CloudFront)
- Stack MUST accept these context parameters:
  - `domainName` (optional) — custom domain for CloudFront
  - `certificateArn` (optional) — ACM certificate ARN for custom domain
- Stack MUST output:
  - CloudFront distribution URL
  - Source bucket name
  - Deploy bucket name

### Lambda Execution Role

The Lambda execution role MUST follow least-privilege. Required permissions:

| Action | Resource | Why |
|---|---|---|
| `s3:GetObject`, `s3:GetObjectVersion` | `arn:aws:s3:::<source-bucket>/*` | Download source files |
| `s3:ListBucket`, `s3:GetBucketLocation` | `arn:aws:s3:::<source-bucket>` | Required by `aws s3 sync` (bucket-level action) |
| `s3:PutObject`, `s3:DeleteObject` | `arn:aws:s3:::<deploy-bucket>/*` | Upload built artifacts, clean stale files |
| `s3:ListBucket`, `s3:GetBucketLocation` | `arn:aws:s3:::<deploy-bucket>` | Required by `aws s3 sync` |
| `cloudfront:CreateInvalidation` | `arn:aws:cloudfront::<account-id>:distribution/<dist-id>` | Cache invalidation |
| `logs:CreateLogGroup`, `logs:CreateLogStream`, `logs:PutLogEvents` | `arn:aws:logs:<region>:<account-id>:log-group:/aws/lambda/<function-name>:*` | CloudWatch logging |

⚠️ `s3:ListBucket` is a **bucket-level** action (resource = `arn:aws:s3:::bucket`). `s3:GetObject`/`s3:PutObject` are **object-level** (resource = `arn:aws:s3:::bucket/*`). Mixing up the ARN level causes silent `AccessDenied` failures.

### Content Authoring Constraints

Content is authored in Pandoc Markdown. Site chrome (nav, footer, layout) is handled by Composer site mode via `.composer.yml` — content files SHOULD NOT contain navigation, footer, or structural wrapper HTML.

- Markdown MUST use **Pandoc fenced divs** (`:::`) for layout structure, not raw `<div>` tags
- Raw HTML SHOULD only be used for elements Pandoc cannot generate:
  - `<header>` (semantic tag — fenced divs produce `<div>` only)
  - Other HTML5 semantic elements not supported by fenced divs
- Headings that are the first child of a fenced div MUST be preceded by `<!-- -->` to prevent
  Pandoc from merging the div into a `<section>` wrapper (Pandoc 3.8.3 behavior — verify
  whether this workaround is still needed with the pinned version)
- External font imports MUST NOT be used — use `system-ui, sans-serif` font stack
- Google Fonts and CDN font references MUST NOT be used
- CSS MUST use class selectors (not element selectors) to work with both `<div>` and `<section>`
- Interactive elements (modals, forms, scripts) SHOULD be placed in custom include files referenced via `.composer.yml` `config.pages.header` / `config.pages.footer`

### Composer Configuration

#### `.composer.mk` (Make variables)

Controls build behavior. The default enables site mode:

```makefile
override c_site    := 1            # enable site mode (Bootstrap layout via .composer.yml)
override c_toc     :=              # no TOC (MUST be empty, not 0)
override c_css     := site.css     # custom stylesheet overlay
override c_level   :=              # disable --section-divs
override COMPOSER_FAILIFW :=       # allow warnings (empty = disabled)
override COMPOSER_TARGETS := index.html
```

- `c_site` MUST be `1` — the architecture requires site mode for nav/footer/layout generation
- `c_toc` MUST be empty (not 0)
- `c_level` MUST be empty
- `COMPOSER_FAILIFW` MUST be empty
- `c_options` SHOULD NOT include `--include-before-body`/`--include-after-body` when using site mode

#### `.composer.yml` (Site configuration)

The primary site configuration file. Processed by YQ.

```yaml
# NOTE: Verify actual structure with `make template.yml` — this is based on
# Makefile analysis and may require a `variables:` root key wrapper.
variables:
  site-config:
    metadata:
      homepage: "https://example.com"
      description: "Tenant site description"
    navbars:
      brand: "Site Name"
      copyright: "&copy; 2025 Tenant Name"
      search:
        name: "Search"
        site: "https://example.com"
    pages:
      css_overlay: custom          # references custom.css overlay from config/
      header: null                 # null = Composer default; set path only for advanced override
      footer: null                 # null = Composer default; set path only for advanced override
    cols:
      break: md
      size: [0, 12, 0]            # full-width content (no sidebars)
    dates:
      display: "January 2, 2006"
      timezone: "America/Los_Angeles"

  site-nav-top:
    MENU:
      - Home: index.html
      - About: about.html
      - Contact: "#contact"

  site-nav-bottom:
    INFO:
      - "&copy; 2025 Tenant Name. All Rights Reserved."
```

Tenants configure their site via YAML — no HTML authoring required. Custom include files are available but SHOULD NOT be needed for most configurations.

### GitHub Actions Workflow

Trigger: push to `main` branch

Jobs:
1. **build-layer** (runs only if `layers/` or `.Composer` changed)
   - Check out repo with submodules
   - Run `build-layer.sh`
   - Upload layer zip as artifact

2. **deploy** (runs on all pushes to main)
   - Check out repo with submodules
   - Install CDK
   - `cdk deploy` (creates/updates infrastructure)
   - `aws s3 sync content/ s3://<source-bucket>/` (triggers Lambda build)

### Local Development

Developers MUST be able to build locally using Composer without AWS:

```bash
git clone --recurse-submodules <repo-url>
cd pagepush

# One-time setup (requires GNU Make 4.4+, Bash 5+, GNU tools)
make -f .Composer/Makefile _update-all    # fetches pinned Pandoc + YQ
make -f .Composer/Makefile install        # creates project Makefile

# Build
cd content && make index.html

# Preview
open content/index.html
```

On macOS, GNU tools MUST be installed first:
```bash
brew install make gnu-sed coreutils findutils bash
export PATH="/opt/homebrew/opt/make/libexec/gnubin:..."  # see README
```

### Cost Estimate

| Component | Monthly cost (est.) |
|---|---|
| Lambda (100 builds × 256 MB × 5 sec) | $0.0002 |
| S3 storage (source + deploy, ~100 KB) | $0.003 |
| S3 requests | $0.004 |
| CloudFront (10 GB transfer) | $0.85 |
| **Total** | **< $1/month** |

---

## Interfaces

### S3 Event → Lambda

- Trigger: `s3:ObjectCreated:*` on source bucket, scoped to tenant prefix
- Default filter: entire tenant prefix (content + config changes all trigger rebuilds)
- Filter is configurable per-tenant via S3 event notification rules
- The event payload contains the bucket name and object key
- Lambda MUST rebuild all `COMPOSER_TARGETS`, not just the changed file

### Lambda → S3 Deploy

- Lambda writes built artifacts to `DEPLOY_BUCKET` at `DEPLOY_PREFIX`
- Content-Type headers MUST be set correctly:
  - `.html` → `text/html`
  - `.css` → `text/css`
- Cache-Control headers SHOULD be set per file type

### Lambda → CloudFront

- If `CLOUDFRONT_DISTRIBUTION_ID` is set, Lambda MUST create an invalidation for `/*`
- Invalidation is fire-and-forget — Lambda SHOULD NOT wait for completion (invalidations take 1-5 minutes; waiting wastes Lambda cost). Users MAY see stale content for up to 5 minutes after deploy.

### GitHub Actions → AWS

- Authentication via OIDC (GitHub Actions OpenID Connect provider)
- GitHub Actions MUST NOT use long-lived AWS access keys
- IAM role MUST be scoped to: CDK deploy permissions, S3 content upload, Lambda invoke

## Open Questions

- [ ] Verify `<!-- -->` heading workaround is needed with Pandoc 3.8.3 — observed with 3.15 but could not verify 3.8.3 behavior without running the pinned binary. Test with: `echo "::: {.wrapper}\n## Test\ncontent\n:::" | pandoc -f markdown -t html5`
- [ ] Verify `.composer.yml` YAML structure matches Composer's actual skeleton (`make template.yml`) — the `variables:` root key and `site-` prefixed sections are inferred from Makefile analysis, not confirmed
- [ ] Clarify relationship between `c_css` in `.composer.mk` and `css_overlay` in `.composer.yml` — these are different Composer mechanisms and may conflict when both are set

---

## References

### Normative References

| ID | Title | URL |
|---|---|---|
| [RFC 2119] | Key words for use in RFCs to Indicate Requirement Levels | https://www.rfc-editor.org/rfc/rfc2119 |
| [RFC 8174] | Ambiguity of Uppercase vs Lowercase in RFC 2119 Key Words | https://www.rfc-editor.org/rfc/rfc8174 |
| [Pandoc Manual] | Pandoc User's Guide (extensions, templates, filters) | https://pandoc.org/MANUAL.html |
| [Composer CMS] | Composer CMS README and documentation | https://github.com/garybgenett/composer |
| [CDK v2] | AWS Cloud Development Kit v2 (TypeScript) | https://docs.aws.amazon.com/cdk/v2/guide/home.html |

### Informative References

| ID | Title | URL |
|---|---|---|
| [CommonMark] | CommonMark Spec (Markdown standard Pandoc extends) | https://spec.commonmark.org |
| [HTML5] | HTML Living Standard (semantic elements) | https://html.spec.whatwg.org |
| [RFC 6749] | OAuth 2.0 (basis for OIDC used in GitHub Actions → AWS) | https://www.rfc-editor.org/rfc/rfc6749 |
| [OpenID Connect] | OpenID Connect Core 1.0 (GitHub Actions OIDC provider) | https://openid.net/specs/openid-connect-core-1_0.html |
| [RFC 5246] | TLS 1.2 (CloudFront minimum protocol version) | https://www.rfc-editor.org/rfc/rfc5246 |
| [RFC 8446] | TLS 1.3 (also permitted by CloudFront TLSv1.2_2021 policy) | https://www.rfc-editor.org/rfc/rfc8446 |
| [Git Submodules] | Git submodule documentation (Composer version pinning) | https://git-scm.com/book/en/v2/Git-Tools-Submodules |
| [Lambda Runtime API] | AWS Lambda custom runtime API (bootstrap contract) | https://docs.aws.amazon.com/lambda/latest/dg/runtimes-api.html |
| [S3 Event Notifications] | S3 event notification configuration | https://docs.aws.amazon.com/AmazonS3/latest/userguide/NotificationHowTo.html |
| [CloudFront OAC] | Origin Access Control for S3 origins | https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/private-content-restricting-access-to-s3.html |
