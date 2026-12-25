# Working on the docs

This site is [Zensical](https://zensical.org), built with uv. Its look is the deck theme from the design system's
auto-dj kit (`ui_kits/auto-dj` in bitwise-media-group/design-system). The tokens and page styles are in
`docs/stylesheets/extra.css`, the header partials in `overrides/partials/`, the landing in `overrides/home.html`, and
its command rows in `docs/javascripts/auto-dj.js`.

```sh
mise run serve        # http://localhost:8004, live reload for docs/ edits
mise run docs-build   # render into site/
```

## Decision records

`docs/decisions/` holds the ADRs in [MADR](https://adr.github.io/madr/) format, published under **Decisions**. Add a new
one with the next four-digit number, list it in `docs/decisions/index.md` and in the `nav` of `zensical.toml`.

## Linting

Prose under `docs/` follows the house prettier and markdownlint rules (`mise run lint`). `docs/.markdownlint.yaml`
relaxes the fenced-code rule, because admonition and tab bodies need indentation.

## Publishing

The release workflow (`.github/workflows/release.yaml`, calling the shared one in
`bitwise-media-group/github-workflows`) builds the site with `mise run docs-build` and deploys it to GitHub Pages on
every release, so the site always documents the latest release. Pages must be set to **Settings → Pages → Source →
GitHub Actions**.
