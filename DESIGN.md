# elliotcrooks.com design rules

One system for the portfolio pages and every case page. Keep variety low: three faces, a few sizes, colours with fixed jobs.

## Colour roles
| Token | Hex | Job |
|---|---|---|
| `--space` | #000d1a | Night ground: heroes, case pages, footer area |
| `--pr` | #003049 | Prussian: ink on paper; the "pause" surface on case pages |
| `--iv` | #F5F0E8 | Ivory: text on night; paper ground for reading sections |
| `--st` | #669bbc | Steel: labels, metadata, headline accents, links on night |
| `--sa` | #C9B99A | Sand: labels on prussian surfaces only |
| `--signal` | #E0263A | Crimson on night. **Signal only:** the name dot, closing periods, the one word that turns the story, and abnormal findings |
| `--signal-paper` | #940000 | The same signal on paper (8:1 on ivory). Never as text on night (2.1:1) |
| `--signal-hover` | #F2596B | Hover state of signal-coloured links; small signal text on night |
| `--ink-2` | #C4CDD4 | Secondary text on night |
| `--paper-ink-2` | #33505F | Secondary text on paper |

Rules:
- Crimson is rare, so it means something. Not for section labels, decoration or generic links. On case pages it is the colour of "abnormal".
- Headline accent words (the italic word) are steel on portfolio pages. Case pages may use crimson for the one word that carries the case.
- Secondary text uses the `ink-2` tokens, not opacity, so contrast does not depend on what is underneath.
- Contrast floor: 4.5:1 for text, 3:1 for display text over 24px and for controls.

## Type
- Libre Baskerville: headings. Cormorant Garamond: reading text. DM Mono: labels, numbers, clinical values.
- Labels at least 12px. Reading text at least 18px with line-height 1.5 or more.

## Motion
- One authored moment per page. Everything rests under `prefers-reduced-motion`.
- Clinical numbers never animate through values they never had.
