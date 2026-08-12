# CDK design tokens

Lifted from `SCSU_Design_System/Husky Course Kit - Blended.dc.html`. Every CDK
topic inlines this same block, because D2L topics must be self-contained.

## Palette

| Token | Hex | Use |
|---|---|---|
| Cardinal | `#B11226` | primary red, accents, buttons |
| Deep | `#7E0C1A` | second wedge, gradients |
| Ink | `#161616` | Loud backgrounds, headings on light |
| Cream | `#FAF7F2` | text on ink |
| Blush | `#FBE9EC` | Warm tint panels, pills |
| Blush border | `#F3D3D9` | borders on blush |
| Sand | `#F1EBE1` | page background |
| Warm border | `#EADFD0` | card borders |
| Divider | `#E0D6C8` | rules on light |
| Body | `#4a463f` | body text on light |
| Muted | `#8a847c` | secondary text |
| Faint | `#a59f96` | kickers, captions |
| On-dark body | `#cfc9c1` | body text on ink |
| On-dark muted | `#9a948c` | captions on ink |
| Pink accent | `#E8A9B2` | kickers on ink |

## Accessibility: the one part that is not a preference

Branding is the faculty designer's call. **Contrast is not.** Whatever palette
or design guide an activity uses — this one, a department's, a publisher's —
it has to meet **WCAG 2.1 AA**: `4.5:1` for normal text, `3:1` for large text
(>=24px, or >=18.66px bold) and for meaningful UI boundaries.

This is not a house style rule. Public-institution web content is subject to
accessibility regulation, and a custom-built activity is exactly the kind of
thing that escapes an institutional audit until a student is already blocked by
it. Confirm the current standard and deadlines with your accessibility office
rather than taking this file's word for it.

### Measured against this palette, 12 Aug 2026

Four of sixteen common pairings **fail**, all on the light side:

| Pairing | Ratio | AA normal (4.5) | AA large (3.0) |
|---|---|---|---|
| Muted `#8a847c` on Sand | 3.12 | FAIL | pass |
| Muted `#8a847c` on white card | 3.70 | FAIL | pass |
| Faint `#a59f96` on Sand | 2.21 | **FAIL** | **FAIL** |
| Faint `#a59f96` on white card | 2.63 | **FAIL** | **FAIL** |

Everything on Ink passes comfortably (6.02 to 16.93), as do Body, Ink headings,
and Cardinal as text or as a button fill. The problem is confined to the two
grey text tokens on light backgrounds.

`Faint` is the serious one: it is specified for kickers and captions, which are
small text, and it fails even the large-text bar. `Muted` fails only the normal
-text bar.

### The tension worth knowing before you "fix" it

Darkening both to reach `4.5:1` on Sand gives `Muted #6e6a63` and
`Faint #6d6963` — which are the same colour to the eye. **A three-step grey
hierarchy (Body / Muted / Faint) does not fit above 4.5:1 on a light
background.** There is not enough range. So this is a design decision, not a
find-and-replace:

- **Keep three steps:** demote `Faint` to a large-text-only token and say so.
  `#8c8780` reaches 3.01 on Sand — passing, but with no margin.
- **Collapse to two steps:** `Muted #6e6a63` (4.54 on Sand) and drop `Faint`.
- **Darken the backgrounds instead**, buying range for all three.

Whoever owns the branding picks. The constraint is that the result gets
measured, not eyeballed.

> **Do not let a contrast fix overwrite a colour that carries meaning.** A
> computed photon wavelength really is a specific visible colour; a spectrum
> gradient has to stay accurate. Brand and contrast rules apply to chrome —
> headers, cards, buttons, generic badges — not to anything encoding a fact
> about the content. Where the two collide, change the surrounding contrast or
> label the value in text; do not restyle the fact.

## Type

- **Loud display:** Archivo 900, uppercase, tight tracking
- **Warm display:** Epilogue 700/800, normal case
- **Body:** Public Sans 400/600/700
- **Kicker/label:** monospace, uppercase, `letter-spacing: .16em`

Loaded with **system fallbacks and no CDN link**, deliberately. The design kit
uses Google Fonts, but our own guidance says never depend on an external host:
campus policy may block it, and a blocked font should degrade, not break.

```css
--loud: 'Archivo','Arial Black','Helvetica Neue',Impact,sans-serif;
--warm: 'Epilogue','Segoe UI',Roboto,'Helvetica Neue',Arial,sans-serif;
--body: 'Public Sans',-apple-system,BlinkMacSystemFont,'Segoe UI',Roboto,Arial,sans-serif;
--mono: 'SFMono-Regular',ui-monospace,Menlo,Consolas,monospace;
```

## The two tiers

**Loud.** Ink background, diagonal cardinal wedge via `clip-path`, Archivo 900
uppercase, square corners. Used sparingly: page headers, step dividers, the one
warning that must be read.

**Warm.** White card, `#EADFD0` border, `border-radius: 20px`, soft shadow,
Epilogue headings. Everything explanatory and reassuring.

## The motif

The Husky peak: a CSS triangle, `border-left/right: transparent` with a solid
`border-bottom`. Appears as a section marker, a list bullet, and a decorative
accent. It is the thing that makes unrelated blocks read as one system.

## D2L constraints that shaped these pages

- **No fixed root height on prose topics.** The content iframe auto-resizes, so
  static pages should flow naturally. Fixed pixel heights are for *interactive*
  activities that need internal scroll.
- **No viewport units,** ever. Same reason.
- **No external stylesheet or font link.** Self-contained.
- **Name the file before deploying.** The filename becomes the topic title, and
  renaming a live topic silently corrupts it.
