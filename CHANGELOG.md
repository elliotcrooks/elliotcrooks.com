# Site change log

Elliot's standing instruction (2026-12-20): site changes are pushed automatically; every push is logged here.

| Date | Commit | Change |
|---|---|---|
| 2026-12-20 | b0e5a0d | Cases nav link on every page, cases index, case 01 scroll animation |
| 2026-12-20 | 541d219 | Impeccable critique applied across the site (contrast, focus, dead links) |
| 2026-12-20 | 4f26d54 | Colour roles; landing leads with Case Files |
| 2026-12-20 | c644fb5 | Case 02 published (Wilson disease) with local CC BY 3.0 eye photo |
| 2026-12-20 | 28e6dce | Legibility system v2: shared assets/system.css, Source Sans 3 for reading, no italics, crimson as fill only, tighter spacing; plain clinical headings on cases 01 and 02; H/L chips on case 01 labs; nav and case lists generated from cases/cases.json by tools/sync_site.py; DESIGN.md v2 |
| 2026-12-20 | d0011db | Pictures and real text: public-domain NIH TMS photo on Research; case thumbnails (with credit) on the cases index and landing; publications corrected against PubMed (journals, co-authors, DOIs, added the 2022 Biochemistry paper); education wording no longer contradicts the CV; "Dustin Tyer" corrected to Tyler; new meta descriptions |
| 2026-12-20 | 318ec53 | Case 03 published (Anton syndrome with Cotard delusions): the patient's own CT and MRI from the CC BY 4.0 report with plain readings, a findings-to-syndrome table, a CC BY-SA 3.0 aneurysm example and a public-domain Cotard portrait; added to cases.json, nav and listings regenerated || 2026-12-20 | (this) | Light mode: toggle in the nav and mobile drawer (assets/theme.js), token remap in system.css, all non-case pages pass 4.5:1 text contrast in light mode at 1440 and 390; case pages stay dark |
| 2026-12-20 | 318ec53 | Light mode (bundled into the case 03 commit): toggle in the nav and mobile drawer via assets/theme.js, token remap in system.css section 8; every non-case page passes 4.5:1 text contrast in light mode at 1440 and 390; case pages stay dark |
| 2026-12-20 | 81c2d23 | Theme script tag on cases 01 and 02 |
| 2026-12-20 | (next commit) | Change log tidy |
| 2026-12-20 | (this) | Theme script tag on case 03 |
| 2026-12-20 | (see git log) | Bio order confirmed by Elliot (PhD Stony Brook, then MD Case Western) on landing and About; DESIGN.md image rule: CC BY/BY-SA/PD figures with credit allowed |
| 2026-12-20 | (this) | Case 03 footer: credits the reused CC BY scans instead of saying no journal images are used (Elliot approved CC BY figures with credit) |
| 2026-12-20 | (this) | Cases 01 and 02: real MRIs replace drawings. Case 01 shows her own brain and pelvic MRI (CC BY 4.0) in a blind-then-reveal scan viewer with a neuroradiology reading; case 02 compares two other patients' CC BY MRIs (Wilson T2/FLAIR vs cirrhosis T1). New "Clinical syndrome" section on both pages (findings grouped, 2016 autoimmune encephalitis criteria on 01, hepatolenticular syndrome on 02). Shared .scan/.syn components in system.css section 9, assets/rad.js |
| 2026-12-20 | (this) | Case 04 published (psychosis after binge nitrous oxide): her own brain MRI, cervical cord MRI and EEG from the CC BY 4.0 report with plain readings; a CC BY example of the inverted V cord sign (another patient, Witzig et al. 2026); homocysteine and B12 on range bars; findings-to-syndrome table; added to cases.json, nav and listings regenerated. Case 03: caption class renamed so the new shared .read style does not restyle it |
| 2026-12-20 | (this) | Cases 03 and 04 moved onto the shared scan viewer (blind first, then numbered findings, assets/rad.js): his CT and MRI on 03; her brain MRI, cord MRI, EEG and the inverted-V example on 04, each with a How to read it note |
| 2026-12-20 | (this) | Folie Lucide: native French editions of cases 01 and 02 at /fr/cases/, French index, "Français" in the nav on every page; sync_site.py now covers fr/ pages (French titles in cases.json under "fr"). Case 01 mechanism step renumbered; English pages link to their French edition; case 02 twist no longer repeats the MRI point |
| 2026-12-20 | (this) | Published case 05, Paranoia, hallucinations and a negative anion gap (bromism; source CC BY-NC-ND, so no figures reused: lab values re-plotted, public-domain sodium bromide photo). Listed on home and cases index via sync_site.py. Case 04: in-range B12 dot back to neutral (shared system.css had forced it red) |
| 2026-12-20 | (this) | Published case 06, Delusions after sleepless nights with a chatbot (source all rights reserved: facts retold, no figures; public-domain ELIZA screenshot). Listed via sync_site.py. Cases 03-05: mechanism step numbers on dark changed from crimson to secondary grey |
| 2026-12-20 | (this) | Published case 07, Religious delusions in a man with lifelong epilepsy (source CC BY-NC-ND: his own MRI not reused; CC BY example of right hippocampal sclerosis from another patient, ringed and labelled). Listed via sync_site.py |
| 2026-12-20 | (this) | Published case 08, Two sisters who believe their parents are impostors (shared Capgras; source CC BY-NC with no figures; exam switch compares the two sisters; CC0 portrait of Lasègue). Listed via sync_site.py |
| 2026-12-20 | (this) | Published case 09, Sudden tics in six teenage girls (functional tics after the same TikTok videos; source not openly licensed, facts only; shared movements re-plotted; CC0 group fMRI map from another study, numbered). Listed via sync_site.py |
| 2026-12-21 | (see git log) | Light mode on case pages 01-09: dark bands, scan bars and case 01 reveal keep night text roles, paper sections stay ivory, links and captions darkened; every case page passes 4.5:1 text contrast in light mode at 1440 and 390 |
