# PagePush

**Markdown in. Websites out.**

PagePush turns your content into fast, professional websites — no servers to manage, no HTML to write. Upload Markdown, get a live site.

## What It Does

```mermaid
graph LR
    A["📝 Write Markdown"] --> B["☁️ Upload to S3"]
    B --> C["⚡ Auto-Build"]
    C --> D["🌐 Live Website"]

    style A fill:#f8f9fb,stroke:#0B3C5D,color:#0B3C5D
    style B fill:#f8f9fb,stroke:#0B3C5D,color:#0B3C5D
    style C fill:#0B3C5D,stroke:#0B3C5D,color:#fff
    style D fill:#F2B705,stroke:#F2B705,color:#1A1A1A
```

1. **Write** your content in Markdown
2. **Configure** your site with a simple YAML file (navigation, branding, layout)
3. **Upload** — a build runs automatically
4. **Done** — your site is live on a global CDN

## Why PagePush

| | PagePush | Traditional CMS | Hand-coded HTML |
|---|---|---|---|
| **Content format** | Markdown | WYSIWYG editor | Raw HTML |
| **Hosting** | Serverless (auto-scales) | Server required | Server required |
| **Config** | One YAML file | Admin dashboard | Code changes |
| **Cost** | < $1/month | $5–50/month | $5–50/month |
| **Build time** | ~5 seconds | N/A | Manual |
| **Multi-site** | Built-in | Separate installs | Separate deploys |

## How Sites Are Configured

No HTML. No templates. Just YAML:

```yaml
# .composer.yml — your entire site config
variables:
  site-config:
    navbars:
      brand: "My Company"
      copyright: "&copy; 2025 My Company"
    cols:
      size: [0, 12, 0]       # full-width layout

  site-nav-top:
    MENU:
      - Home: index.html
      - About: about.html
      - Contact: contact.html
```

## Multi-Tenant

```mermaid
graph TB
    S["Shared Source Bucket"] --> L1["⚡ Lambda: Acme"]
    S --> L2["⚡ Lambda: WidgetCo"]
    L1 --> D1["🌐 acme.com"]
    L2 --> D2["🌐 widgetco.com"]

    style S fill:#f8f9fb,stroke:#0B3C5D,color:#0B3C5D
    style L1 fill:#0B3C5D,stroke:#0B3C5D,color:#fff
    style L2 fill:#0B3C5D,stroke:#0B3C5D,color:#fff
    style D1 fill:#F2B705,stroke:#F2B705,color:#1A1A1A
    style D2 fill:#F2B705,stroke:#F2B705,color:#1A1A1A
```

One platform, many sites. Each tenant gets their own domain and CDN — configured with environment variables, not code changes.

## Built On

- [Composer CMS](https://github.com/garybgenett/composer) — document build engine
- [AWS Lambda](https://aws.amazon.com/lambda/) — serverless compute
- [AWS CDK](https://aws.amazon.com/cdk/) — infrastructure as code
- [CloudFront](https://aws.amazon.com/cloudfront/) — global CDN

## Quick Start

```bash
git clone --recurse-submodules https://github.com/kingstjo/pagepush.git
cd pagepush/infra
npm install
npx cdk deploy --all
```

This deploys two stacks:

| Stack | Purpose |
|---|---|
| **PagepushInfra** | Shared source bucket + Composer build layer |
| **PagepushDemo** | Demo tenant — working site out of the box |

After deploy, the demo site URL is printed as a stack output.

### Add Your Own Tenant

Copy `infra/lib/demo-stack.ts`, change the prefixes, and add one line to `infra/bin/infra.ts`:

```typescript
new AcmeStack(app, 'PagepushAcme', {
  env,
  sourceBucket: infra.sourceBucket,
  composerLayer: infra.composerLayer,
});
```

Then upload your Markdown to `s3://pagepush-sites-{account}/acme/content/`.

### Remove the Demo

Comment out the `PagepushDemo` block in `infra/bin/infra.ts`, then:

```bash
npx cdk destroy PagepushDemo
```

The shared infrastructure is untouched.
## Documentation

| Document | Audience |
|---|---|
| [SPEC.md](SPEC.md) | Developers — full technical specification, requirements, architecture |
| [Composer CMS README](https://github.com/garybgenett/composer/blob/main/README.md) | Reference — Composer configuration, variables, targets |

## License

TBD
