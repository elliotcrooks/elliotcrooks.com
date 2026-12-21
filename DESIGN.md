# elliotcrooks.com design rules (v2, 2026-12-20)

Order of priority: **legibility, then narrative, then scientific accuracy, then brand.**
When a rule here conflicts with taste, the rule wins.

The system lives in one file: `/assets/system.css`, linked as the **last** stylesheet on every page:

```html
<link rel="stylesheet" href="/assets/system.css">
</head>
```

New pages use its tokens (`--t-*`, `--text`, `--ink-2`, `--signal`, `--signal-paper`) and do not redefine them.

## Type: three faces, one job each
| Face | Used for | Never for |
|---|---|---|
| Libre Baskerville 700 | `h1`, `h2` only | body, labels, buttons, italics |
| Source Sans 3 400/600 | everything you read: body, `h3`, labels, nav, captions, tables | |
| DM Mono | numbers only: lab values, units, doses, scores, axis ticks | words, labels |

Load fonts with: `family=Libre+Baskerville:wght@400;700&family=Source+Sans+3:wght@400;600;700&family=DM+Mono:wght@400;500`

## Six sizes
| Token | Size | Role |
|---|---|---|
| `--t-label` | 13px, 600, uppercase, 0.06em | labels, nav, metadata |
| `--t-small` | 16px | captions, table rows, exam rows, notes |
| `--t-body` | 18px, line-height 1.6, max 34em | reading text |
| `--t-h3` | 20px, Source Sans 600 | item titles, teaching points, `.q` questions |
| `--t-h2` | 28–40px, Baskerville | section titles |
| `--t-h1` | 36–64px, Baskerville | page title |

No other sizes. One exception: the landing page name.

## No italics
Not in headings, not for accent words, not for questions. Emphasis inside a sentence is weight 600. Journal titles in a citation may use `<cite>`.

## Colour: few, with fixed jobs
On night (`#000d1a`):
| Token | Value | Job |
|---|---|---|
| `--text` | #EEE9E1 | all primary text (15.6:1) |
| `--ink-2` | #BCC6CE | secondary text and labels (10.7:1) |
| `--signal` | #C8102E | **fill only**: abnormal markers, H/L chips, range-bar dots, the name dot |

On ivory paper (`#F5F0E8`): text `#003049`, secondary `#33505F`, signal `#940000` (may be text here, 8.4:1).

Rules:
- **Crimson is never text on night.** It does not read. Use it as a fill: a dot, a chip, a bar.
- One text colour plus one secondary per view. No steel, sand or crimson accent words in headings.
- Steel `#669bbc` is for links and the progress bar only.

## Abnormal findings (case pages)
- Every abnormal value or finding: text weight 600 **plus** a crimson fill marker (dot) or chip (`H` / `L`). Never the word "elevated", never colour alone.
- Lab values sit on a range bar with the normal band shaded and the value as a crimson dot.
- ROS, physical exam and mental status exam use the same row component: system label, then findings with a marker (filled = abnormal, ring = normal or denied, dashed ring = not reported).

## Headings: plain clinical language
Section titles are what a clinician-scientist would write on a case presentation:
`Presentation · History · Examination · Differential diagnosis · Workup · Diagnosis: <name> · Mechanism · Family history · Treatment and outcome · Teaching points · Source`

- No staged drama ("He has gone quiet", "The clue was in the family", "The tumor comes out. She comes back.").
- Page titles state the clinical picture without giving away the diagnosis: "Psychosis, catatonia and abnormal liver tests".
- Interest comes from real clinical questions in the text (`.q`), one per section at most: "The consult question is depression. What else causes near-mutism and refusal to eat?"
- Mechanism step titles name the step: "ATP7B, the copper pump", "Receptor loss, in the leading model".

## Density
- Section padding `--sec-y` (44–72px). No section is a full screen except the one pinned mechanism moment.
- Heroes size to their content. Only the landing hero may fill the screen.
- Gap after `h2`: 16–24px. Between paragraphs: 14px.

## Motion
- One authored moment per page (case pages: the mechanism). Everything rests under `prefers-reduced-motion`.
- Clinical numbers never animate.

## Nav and listings
- `python3 tools/sync_site.py` rewrites nav and drawer on every page, the cases index list and the landing Case Files rows from `NAV` in the script and `cases/cases.json`.
- Publishing a case = add its entry to `cases/cases.json`, run the script, commit. Nav and listing updates are pushed without a separate ask (Elliot, 2026-12-20).


## Light mode (2026-12-20)
- Dark is the default. A "Light mode" button (added by `/assets/theme.js`) sits at the end of the nav and in the mobile drawer; the choice is kept in localStorage `ec_theme`.
- Light mode remaps tokens in `system.css` section 8: `--space` becomes warm white #FBF9F5, `--iv` and `--text` become ink #0B2A3D, steel darkens to #2B5F82. Ivory section grounds use `var(--paper)`, never `var(--iv)`, so they stay ivory in both themes.
- Case pages follow the toggle too (2026-12-21). Grounds that stay dark in both themes (the differential band `section.pause`, scan image bars, `.art`, case 01's crimson reveal `section.reveal.on-signal`) keep night text roles via system.css section 9. Paper sections get #F2EDE4. New case pages must pass the light-mode contrast check (4.5:1 for all text) before publishing; radiology images themselves stay on black in both themes.
- Every new page gets `theme.js` from `tools/sync_site.py`.

## Images (Elliot, 2026-12-20)
- Real images over drawn diagrams. Radiology first on case pages (neuroradiology especially), each with a plain reading of the findings.
- Allowed: CC BY, CC BY-SA and public-domain files, including the case report's own figures when the article is CC BY. Credit authors, source and licence under the image (or in the page's sources list), with a link. Label clinical photos of anyone other than the case patient "another patient".
- Not allowed: NC/ND-licensed or closed-licence journal figures (NEJM especially). Radiopaedia is CC BY-NC-SA: flag before any monetized use.
- Store images locally next to the page (no hotlinking), sized for the slot, with alt text that describes what is visible.
