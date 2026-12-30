# ADR-005: Fenced Divs with HTML Comment Workaround


## Context

The landing page requires specific DOM structure for CSS grid and flexbox layouts
to work correctly. Pandoc Markdown fenced divs (`::: {.class}`) generate `<div>`
elements with CSS classes — a clean way to express layout in readable Markdown.

However, two issues were discovered:

1. **Section wrapping:** When a heading (`##`, `###`) is the first child of a fenced
   div, Pandoc merges the div into a `<section>` wrapper, absorbing the div's CSS
   classes. For example, `::: {.container}` followed by `## Heading {.fade-in}`
   produces `<section class="container fade-in">` instead of
   `<div class="container"><h2 class="fade-in">`. This breaks the CSS layout which
   expects `.container` as a width-constraining wrapper.

2. **Semantic elements:** Fenced divs can only generate `<div>` elements. HTML5
   semantic elements like `<header>`, `<section>`, `<footer>`, `<nav>` require raw
   HTML or a Lua filter.

3. **Section numbering and section-divs:** Composer's `c_toc` set to `0` (not empty)
   enables `--number-sections`. Any value in `c_level` enables `--section-divs`.
   Both must be set to empty strings.

## Decision

Use fenced divs (`::: {.class}`) for layout structure. Prevent the section-merge
behavior by placing an HTML comment `<!-- -->` before headings that are the first
child of a container div. Use raw HTML only where Pandoc cannot generate the needed
element (specifically `<header class="hero">`).

Set `c_toc` and `c_level` to empty in `.composer.mk` to prevent `--number-sections`
and `--section-divs`.

## Consequences

- Markdown body is human-readable with minimal raw HTML (only one `<header>` block)
- DOM structure matches CSS expectations when the comment workaround is used
- The `<!-- -->` workaround was discovered with Pandoc 3.15; it may not be needed
  with Composer's pinned Pandoc 3.8.3 — this should be verified
- CSS must use class selectors (`.package-card`) not element selectors (`div.package-card`)
  since some fenced divs with headings will render as `<section>` instead of `<div>`
- `.composer.mk` must set `c_toc :=` (empty, not `0`) and `c_level :=` (empty)
