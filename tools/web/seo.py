"""给搜索引擎准备的静态页面：每部原典一页、全部书目一页，外加 sitemap.xml。

网页版本身是单页应用（#/read/... 这类地址），搜索引擎只能看到首页的一个空壳。
这里在发布网站时，为每个全文生成一个不需要 JavaScript 的静态页面：
标题、作者、简介、目录和开头的正文，再加一个按钮跳进网页版继续读。

    python3 tools/web/seo.py SITE_DIR [BASE_URL]

SITE_DIR 里需要已有 data/catalog.json 和 data/texts/（pages.yml 先跑 catalog.py）。
"""
import datetime, html, json, os, sys

SITE = sys.argv[1]
BASE = (sys.argv[2] if len(sys.argv) > 2 else "https://alicelikeeat.github.io/moon-myths/").rstrip("/") + "/"
OPENING_CHARS = 6000   # 每页放多少正文（字符数），够搜索引擎认出是哪本书，又不至于太大
TOC_MAX = 60           # 目录最多列多少节

esc = lambda s: html.escape(str(s or ""), quote=True)
cat = json.load(open(os.path.join(SITE, "data", "catalog.json"), encoding="utf-8"))
today = datetime.date.today().isoformat()
LANG = {"zh": "zh-CN", "en": "en", "de": "de", "fr": "fr", "la": "la"}
LANG_NAME = {"zh": "中文", "en": "英文", "de": "德文", "fr": "法文", "la": "拉丁文"}


def author_of(t):
    # 《周易》这类没有具体作者的书，作者位置留空
    return "" if t["name"].startswith("《") else t["name"]


def head(title, desc, url, lang="zh-CN", extra=""):
    return f"""<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>{esc(title)}</title>
<meta name="description" content="{esc(desc)}">
<link rel="canonical" href="{esc(url)}">
<meta property="og:type" content="article">
<meta property="og:site_name" content="Pure">
<meta property="og:title" content="{esc(title)}">
<meta property="og:description" content="{esc(desc)}">
<meta property="og:url" content="{esc(url)}">
<meta property="og:image" content="{BASE}icon.png">
<meta name="twitter:card" content="summary">
<meta name="theme-color" content="#f6f5f9" media="(prefers-color-scheme: light)">
<meta name="theme-color" content="#0a0b10" media="(prefers-color-scheme: dark)">
<link rel="icon" href="{BASE}icon.png">
<link rel="stylesheet" href="{BASE}style.css">
<style>
  .static {{ max-width: 760px }}
  .static h1 {{ font-family: var(--serif); font-size: clamp(1.8rem, 5vw, 2.6rem); margin: 10px 0 4px; letter-spacing: .02em }}
  .static .o {{ color: var(--ink3); margin: 0 0 14px }}
  .static .lead {{ color: var(--ink2); line-height: 1.75; font-size: 1.05rem }}
  .static h2 {{ font-family: var(--serif); font-size: 1.3rem; margin: 34px 0 10px }}
  .static h3 {{ font-family: var(--serif); font-size: 1.08rem; margin: 22px 0 8px; color: var(--gold) }}
  .static p.t {{ font-family: var(--serif); line-height: 1.95; font-size: 1.06rem; margin: 0 0 12px }}
  .static .cta {{ display: flex; gap: 10px; flex-wrap: wrap; margin: 18px 0 6px }}
  .static .cta a {{ padding: .7em 1.2em; border-radius: 999px; text-decoration: none; font-weight: 600 }}
  .static .cta a.main {{ background: var(--gold); color: var(--bg) }}
  .static .cta a.alt {{ border: 1px solid var(--line); color: var(--ink) }}
  .static ol.toc {{ columns: 2 240px; color: var(--ink2); line-height: 1.7; padding-left: 1.3em }}
  .static .meta {{ color: var(--ink3); font-size: .88rem; line-height: 1.7 }}
  .static ul.shelf {{ list-style: none; padding: 0; margin: 0 }}
  .static ul.shelf li {{ padding: 10px 0; border-bottom: 1px solid var(--line) }}
  .static ul.shelf a {{ font-family: var(--serif); font-size: 1.1rem; font-weight: 600; color: var(--ink); text-decoration: none }}
  .static ul.shelf span {{ color: var(--ink3); font-size: .88rem }}
</style>
{extra}</head>
<body>
<header class="top">
  <a class="brand" href="{BASE}"><img src="{BASE}icon.png" alt="">Pure</a>
  <nav>
    <a href="{BASE}">首页</a>
    <a href="{BASE}books/">全部书目</a>
    <a href="{BASE}#/library">书库</a>
    <a href="https://github.com/alicelikeeat/moon-myths">GitHub</a>
  </nav>
</header>
<main class="static">
"""


FOOT = """<p class="meta" style="margin-top:40px">Pure 是免费、开源、无广告的哲学经典阅读器：逐段动画、形式化公式、历代注疏，以及和全世界的读者一起讨论每一段。原典均为公有领域文本。</p>
</main>
</body>
</html>
"""


def write(rel, text):
    path = os.path.join(SITE, rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def book_page(thinker, work, text):
    data = json.load(open(os.path.join(SITE, "data", "texts", text["id"] + ".json"), encoding="utf-8"))
    lang = data.get("lang", "zh")
    url = f"{BASE}books/{text['id']}/"
    author = author_of(thinker)
    orig = work["original"] if work["original"] != work["title"] else ""
    # 外文译本用译本自己的书名（例如 The Critique of Pure Reason），方便外文搜索
    if lang != "zh" and data.get("title"): orig = data["title"]
    title = f"{work['title']}{('（' + orig + '）') if orig else ''}{(' · ' + author) if author else ''} · 全文在线阅读 · Pure"
    paras = sum(len(s["paragraphs"]) for s in data["sections"])
    desc = f"在线阅读{author + '《' + work['title'] + '》' if author else '《' + work['title'] + '》'}{LANG_NAME.get(lang, '')}全文（{text['label']}，共 {paras} 段）。{work['summary']} 逐段动画、注疏与全球讨论，免费开源。"

    ld = {"@context": "https://schema.org", "@type": "Book", "name": work["title"], "url": url,
          "inLanguage": LANG.get(lang, lang), "isAccessibleForFree": True, "description": work["summary"]}
    if orig: ld["alternateName"] = orig
    if author: ld["author"] = {"@type": "Person", "name": author}
    extra = '<script type="application/ld+json">' + json.dumps(ld, ensure_ascii=False).replace("</", "<\\/") + "</script>\n"

    out = [head(title, desc, url, "zh-CN", extra)]
    out.append(f'<p class="meta">{esc(author)}{" · " if author else ""}{esc(work["year"])}</p>')
    out.append(f"<h1>{esc(work['title'])}</h1>")
    if orig: out.append(f'<p class="o">{esc(orig)}</p>')
    out.append(f'<p class="lead">{esc(work["summary"])}</p>')
    out.append(f'<div class="cta"><a class="main" href="{BASE}#/read/{esc(text["id"])}">在 Pure 里逐段阅读全文</a>'
               f'<a class="alt" href="{BASE}books/">全部书目</a></div>')
    others = [x for x in work["texts"] if x["id"] != text["id"]]
    meta = f"版本：{esc(text['label'])} · {esc(data.get('title'))} · 共 {paras} 段"
    if others:
        meta += " · 其他版本：" + "、".join(f'<a href="{BASE}books/{esc(x["id"])}/">{esc(x["label"])}</a>' for x in others)
    out.append(f'<p class="meta">{meta}<br>{esc(data.get("source"))}</p>')

    titles = [s["title"] for s in data["sections"] if s.get("title")]
    if len(titles) > 1:
        out.append("<h2>目录</h2>")
        out.append('<ol class="toc">' + "".join(f"<li>{esc(t)}</li>" for t in titles[:TOC_MAX]) + "</ol>")
        if len(titles) > TOC_MAX:
            out.append(f'<p class="meta">……共 {len(titles)} 节</p>')

    out.append(f'<h2>开篇</h2><div lang="{LANG.get(lang, lang)}">')
    used = 0
    for s in data["sections"]:
        if used >= OPENING_CHARS: break
        if s.get("title") and len(data["sections"]) > 1:
            out.append(f"<h3>{esc(s['title'])}</h3>")
        for p in s["paragraphs"]:
            if used >= OPENING_CHARS: break
            out.append(f'<p class="t">{esc(p)}</p>')
            used += len(p)
    out.append("</div>")
    out.append(f'<div class="cta"><a class="main" href="{BASE}#/read/{esc(text["id"])}">继续读全文（{paras} 段）</a></div>')
    out.append(FOOT)
    write(f"books/{text['id']}/index.html", "\n".join(out))
    return url


urls = [BASE, BASE + "books/"]
shelf = []
for t in cat["thinkers"]:
    items = []
    for w in t["works"]:
        for x in w["texts"]:
            urls.append(book_page(t, w, x))
        first = w["texts"][0]["id"]
        labels = "、".join(x["label"] for x in w["texts"])
        orig = f"（{esc(w['original'])}）" if w["original"] != w["title"] else ""
        items.append(f'<li><a href="{BASE}books/{esc(first)}/">{esc(w["title"])}</a>{orig}<br><span>{esc(w["year"])} · {esc(labels)}</span></li>')
    shelf.append(f"<h2>{esc(t['name'])}</h2><ul class=\"shelf\">{''.join(items)}</ul>")

n_works = sum(len(t["works"]) for t in cat["thinkers"])
idx_title = "全部书目 · 哲学经典全文在线阅读 · Pure"
idx_desc = f"Pure 收录的 {n_works} 部哲学经典：论语、道德经、庄子、柏拉图、康德、黑格尔、罗素……全文免费在线阅读，逐段动画、注疏与全球讨论。"
write("books/index.html", head(idx_title, idx_desc, BASE + "books/")
      + f"<h1>全部书目</h1><p class=\"lead\">{esc(idx_desc)}</p>"
      + f'<div class="cta"><a class="main" href="{BASE}#/library">打开互动书库</a></div>'
      + "\n".join(shelf) + FOOT)

sitemap = ['<?xml version="1.0" encoding="UTF-8"?>', '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">']
sitemap += [f"  <url><loc>{esc(u)}</loc><lastmod>{today}</lastmod></url>" for u in urls]
sitemap.append("</urlset>")
write("sitemap.xml", "\n".join(sitemap) + "\n")
print(f"静态书页 {len(urls) - 2} 个，sitemap 共 {len(urls)} 个地址")
