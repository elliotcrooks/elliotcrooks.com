#!/usr/bin/env python3
"""Keep nav and case listings identical on every page.

Run from the repo root after adding or renaming a page or a case:
    python3 tools/sync_site.py
- NAV below is the one list of top-level pages; it rewrites the desktop nav and
  the mobile drawer on every page.
- cases/cases.json is the one list of published cases; it rewrites the list on
  cases/index.html, the Case Files rows and the latest-case card on index.html.
Only cases listed in cases.json appear. Drafts stay out until added.
"""
import json, re, html, pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
NAV = [("Cases", "/cases/"), ("About", "/about.html"), ("Research", "/research.html"),
       ("Writing", "/writing.html"), ("Contact", "/contact.html"), ("Reads", "/reads.html"),
       ("Français", "/fr/cases/")]

def pages():
    for p in sorted(ROOT.glob("*.html")): yield p
    yield from sorted(ROOT.glob("cases/index.html"))
    yield from sorted(ROOT.glob("cases/*/index.html"))
    yield from sorted(ROOT.glob("fr/cases/index.html"))
    yield from sorted(ROOT.glob("fr/cases/*/index.html"))

def current(p):
    rel = p.relative_to(ROOT).as_posix()
    if rel.startswith("cases/"): return "/cases/"
    if rel.startswith("fr/"): return "/fr/cases/"
    return "/" + rel if rel != "index.html" else None

def nav_html(cur, cls):
    lis = []
    for label, href in NAV:
        a = f' class="{cls}" aria-current="page"' if href == cur else ""
        lis.append(f'    <li><a href="{href}"{a}>{label}</a></li>')
    return '<ul class="nlinks">\n' + "\n".join(lis) + "\n  </ul>"

def drawer_html(cur):
    ac = ' aria-current="page"'
    return "".join(f'<a href="{h}"{ac if h == cur else ""}>{l}</a>' for l, h in NAV)

def block(s, name, body):
    pat = re.compile(rf"(<!-- {name} -->).*?(<!-- /{name} -->)", re.S)
    if not pat.search(s): sys.exit(f"marker {name} missing")
    return pat.sub(lambda m: m.group(1) + "\n" + body + "\n" + m.group(2), s)

def thumb(c):
    return f'<img class="cthumb" src="{c["image"]}" alt="{e(c.get("alt",""))}" loading="lazy">' if c.get("image") else ""

def credit(c):
    return f'<div class="thumbc">{e(c["credit"])}</div>' if c.get("credit") else ""

e = html.escape
cases = json.loads((ROOT / "cases/cases.json").read_text())
changed = []
for p in pages():
    s0 = s = p.read_text()
    cur = current(p)
    cls = "cur" if p.relative_to(ROOT).as_posix().startswith(("cases/", "fr/")) else "active-link"
    if '/assets/theme.js' not in s and '/assets/system.css' in s:
        s = s.replace('<link rel="stylesheet" href="/assets/system.css">', '<script src="/assets/theme.js"></script>\n<link rel="stylesheet" href="/assets/system.css">', 1)
    s = re.sub(r'<ul class="nlinks">.*?</ul>', lambda m: nav_html(cur, cls), s, count=1, flags=re.S)
    s = re.sub(r'(<div class="drawer"[^>]*>\s*)(?:<a [^>]*>[^<]*</a>\s*)+',
               lambda m: m.group(1) + drawer_html(cur) + "\n  ", s, count=1)
    if p.name == "index.html" and p.parent == ROOT:
        rows = "\n".join(f'    <a class="cfrow rv" href="/cases/{c["slug"]}/"><span class="cfn">{c["n"]}</span>'
                         f'<span class="cft">{e(c["title"])}</span><span class="cfd">{e(c["meta"])}</span></a>' for c in reversed(cases))
        s = block(s, "cases:home", rows)
        last = cases[-1]
        s = block(s, "cases:latest", f'    <a class="hcase" href="/cases/{last["slug"]}/">\n      <span class="hcase-k">Latest case · {last["n"]}</span>\n'
                  f'      <span class="hcase-t">{e(last["title"])}</span>\n      <span class="hcase-go">Read the case<i aria-hidden="true"></i></span>\n    </a>')
    if p.relative_to(ROOT).as_posix() == "cases/index.html":
        items = "\n".join(f'''      <li class="case">
        <a href="/cases/{c["slug"]}/">
          <span class="n">{c["n"]}</span>{thumb(c)}
          <div>
            <h2>{e(c["title"])}</h2>
            <p>{e(c["blurb"])}</p>
            <div class="meta">{e(c["meta"])}</div>{credit(c)}
          </div>
          <span class="go">Read</span>
        </a>
      </li>''' for c in reversed(cases))
        s = block(s, "cases:list", items)
    if p.relative_to(ROOT).as_posix() == "fr/cases/index.html":
        frc = [c for c in cases if c.get("fr")]
        items = "\n".join(f'''      <li class="case">
        <a href="/fr/cases/{c["slug"]}/">
          <span class="n">{c["n"]}</span>{thumb(dict(c, alt=c["fr"].get("alt", c.get("alt", ""))))}
          <div>
            <h2>{e(c["fr"]["title"])}</h2>
            <p>{e(c["fr"]["blurb"])}</p>
            <div class="meta">{e(c["fr"]["meta"])}</div>{credit(dict(c, credit=c["fr"].get("credit", c.get("credit", ""))))}
          </div>
          <span class="go">Lire</span>
        </a>
      </li>''' for c in reversed(frc))
        s = block(s, "cases:fr", items)
    if s != s0:
        p.write_text(s); changed.append(p.relative_to(ROOT).as_posix())
print("updated:", ", ".join(changed) or "nothing")
