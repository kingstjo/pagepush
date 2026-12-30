# ADR-006: Site Mode Over Custom Templates


## Context

The system needs to generate site chrome (navigation, footer, layout) around
Markdown body content. Four approaches were evaluated during prototyping:

1. **Custom Pandoc template** — extend Composer's `artifacts/template.html`.
   Creates maintenance burden when Composer updates its template.

2. **Include files** — `header.html` / `footer.html` via `c_options` with
   `--include-before-body` / `--include-after-body`. Works but duplicates
   functionality that Composer's site mode already provides.

3. **Inline HTML in Markdown** — all HTML in `index.md`. Mixes structural
   chrome with content, unreadable.

4. **Composer site mode** — `c_site=1` with `.composer.yml`. Composer
   generates Bootstrap nav/footer/layout from YAML config, processed by YQ.
   This is Composer's intended workflow.

## Decision

Use Composer site mode (`c_site=1`) with `.composer.yml` as the primary
configuration method. Tenants configure navigation, footer, branding, layout,
and metadata via YAML — no HTML authoring required.

Custom include files (`header.html`, `footer.html`) are available via
`.composer.yml` `config.pages.header` / `config.pages.footer` for advanced
use cases but are NOT the default path.

## Consequences

- Composer handles nav, footer, and layout — no custom templates to maintain
- YQ is required in the Lambda layer (processes `.composer.yml`)
- Bootstrap CSS/JS is automatically included by site mode
- Tenants configure sites via YAML, not HTML
- Custom CSS overlays available via `config.pages.css_overlay`
- Reduces tenant content to just Markdown + YAML — lowest barrier to entry
- Avoids duplicating Bootstrap grid/responsive behavior in custom CSS
