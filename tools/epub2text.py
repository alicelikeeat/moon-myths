"""EPUB (Project Gutenberg) -> texts/<id>.json
usage: python3 -I epub2text.py OEBPS_DIR SPINE_GLOB START_HEADING STOP_HEADING OUT ID TITLE LANG SOURCE [SKIP_HEADING ...]
Sections start at every h2/h3/h4; footnotes, page numbers and sidenotes are dropped."""
import sys, re, glob, html, json, os
d, pat, start, stop, out, tid, title, lang, source, *skip = sys.argv[1:]
files = sorted(glob.glob(os.path.join(d, pat)), key=lambda f: int(re.search(r"-h-(\d+)\.htm", f).group(1)))
s = "".join(open(f, encoding="utf-8").read() for f in files)
s = re.sub(r'<div class="footnotes?">.*?</div>\s*', "", s, flags=re.S)  # footnote bodies (one level)
s = re.sub(r'<div class="footnote">.*?</div>', "", s, flags=re.S)
s = re.sub(r'<a[^>]*class="[^"]*(footnote-marker|fnanchor|x-ebookmaker-pageno)[^"]*"[^>]*>.*?</a>', "", s, flags=re.S)
s = re.sub(r'<a[^>]*href="[^"]*#(Footnote|FNanchor|fn|Fn)[^"]*"[^>]*>.*?</a>', "", s, flags=re.S)
s = re.sub(r'<a[^>]*>\s*<sup>\[[^\]<]{1,6}\]</sup>\s*</a>', "", s)
s = re.sub(r'<p class="sidenote">.*?</p>', "", s, flags=re.S)
s = re.sub(r'<span class="pagenum">.*?</span>', "", s, flags=re.S)
def clean(x):
    x = re.sub(r"\s+", " ", x)
    x = re.sub(r"<br\s*/?>", "\n", x)
    x = re.sub(r"<[^>]+>", "", x)
    x = html.unescape(x)
    lines = [" ".join(l.split()) for l in x.split("\n")]
    return "\n".join(l for l in lines if l).strip()
tok = re.compile(r'<h([2-4])[^>]*>(.*?)</h\1>|<div class="(?:poetry-container|lg-container[^"]*)">(.*?)</div>\s*(?=<(?:p|h\d|div class="(?:poetry-container|lg-container))|$)|<p[^>]*>(.*?)</p>|<blockquote[^>]*>(.*?)</blockquote>', re.S)
secs, path, on = [], ["", "", ""], False
def hnorm(t): return re.sub(r"\(\d{1,3}\)|\[\w\]$", "", t).strip()
for m in tok.finditer(s):
    if m.group(1):
        lvl = int(m.group(1)); t = hnorm(clean(m.group(2)).replace("\n", " "))
        if not on and t.startswith(start): on = True
        if on and t.startswith(stop): break
        if not on: continue
        path[lvl - 2] = t
        for k in range(lvl - 1, 3): path[k] = ""
        secs.append({"title": " · ".join(p for p in path if p), "paragraphs": [], "_h": t})
        continue
    if not on or not secs: continue
    body = m.group(3) or m.group(4) or m.group(5) or ""
    if m.group(5): body = re.sub(r"</p>\s*<p[^>]*>", "\n", body)
    if m.group(3):
        body = re.sub(r'<div class="line[^"]*">(.*?)</div>', r"\1<br/>", body, flags=re.S)
    t = clean(body)
    if t and t.upper() not in ("END", "THE END", "FINIS", "ENDE"): secs[-1]["paragraphs"].append(t)
secs = [x for x in secs if not any(x["_h"].startswith(k) for k in skip)]
# keep headings with no body only when a child section follows; drop empty ones
secs = [x for x in secs if x["paragraphs"]]
for x in secs: x.pop("_h")
json.dump({"id": tid, "title": title, "lang": lang, "source": source, "sections": secs},
          open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(len(secs), "sections", sum(len(x["paragraphs"]) for x in secs), "paragraphs")
for x in secs: print(f'  {len(x["paragraphs"]):4d}  {x["title"][:100]}')
