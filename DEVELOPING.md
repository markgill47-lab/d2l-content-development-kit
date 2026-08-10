# Working on this repo

This repo holds **both** the source project and the published site. They are not
the same files, and the direction of travel is one way.

```
D2L_Code/            <- source. Edit here.
  builds/cdk/        <- the six walkthrough pages, as authored
  harness/           <- SCORM emulator, lint, tenant profile
  skills/            <- the six AI skills
  docs/
*.html               <- published site. GENERATED. Do not hand-edit.
*.zip                <- release artifacts, rebuilt from D2L_Code/
```

## The published pages are generated

The root `.html` files are `D2L_Code/builds/cdk/*.html` with a navigation header
and footer stamped in by `build-public-site.ps1`. Two differences from source:

- file names are slugged (`02 Determine Your Path.html` -> `02-determine-your-path.html`)
- a `<style>` block and two `<nav>` elements are injected, namespaced `.cdknav`

Everything between `<script>` and `</script>` is copied verbatim. If you change
page logic, the source page and the published page must stay byte-identical
inside that block.

## Missing: build-public-site.ps1

That script was never in the kit zip this directory was seeded from, so it is
not here yet. **Copy it from the other development machine** and commit it.
Until then, edits to a walkthrough page have to be made in both places by hand:
once in `D2L_Code/builds/cdk/`, once at the repo root.

## Tests

```bash
node "D2L_Code/builds/cdk/routing.test.js"
node D2L_Code/harness/emulator.test.js
node D2L_Code/harness/lint/lint.test.js
```

`routing.test.js` lifts `decide()` and `caveatsFor()` straight out of
`02 Determine Your Path.html` with a regex. If the page's shape changes enough
that the extraction fails, the suite exits `2` rather than passing quietly.

## Two-machine sync

Pull before you start on either machine. The walkthrough pages are single large
HTML files with inline CSS and JS, so a conflict in one is painful to resolve by
hand — better to avoid the conflict than to merge it.
