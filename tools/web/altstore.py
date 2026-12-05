"""生成 AltStore / SideStore 源（altstore.json），版本来自 GitHub Releases。

    GH_TOKEN=... python3 tools/web/altstore.py OUT_DIR
"""
import json, os, re, sys, urllib.request

REPO = "alicelikeeat/moon-myths"
SITE = "https://alicelikeeat.github.io/moon-myths"
req = urllib.request.Request(f"https://api.github.com/repos/{REPO}/releases?per_page=30",
                             headers={"Accept": "application/vnd.github+json",
                                      **({"Authorization": f"Bearer {os.environ['GH_TOKEN']}"} if os.environ.get("GH_TOKEN") else {})})
releases = json.load(urllib.request.urlopen(req, timeout=30))

versions = []
for r in releases:
    if r.get("draft") or r.get("prerelease"): continue
    ipa = next((a for a in r.get("assets", []) if a["name"].endswith("-unsigned.ipa") and "offline" not in a["name"]), None)
    m = re.match(r"v(\d+\.\d+)$", r["tag_name"])
    if not ipa or not m: continue
    notes = (r.get("body") or "").split("\n---")[0].replace("## 本次更新", "").strip()
    versions.append({"version": m.group(1), "buildVersion": m.group(1), "date": r["published_at"],
                     "localizedDescription": notes[:3000], "downloadURL": ipa["browser_download_url"],
                     "size": ipa["size"], "minOSVersion": "26.0"})
    if len(versions) >= 15: break

src = {
    "name": "Pure", "identifier": "io.github.alicelikeeat.pure",
    "subtitle": "逐段读懂哲学经典", "website": SITE, "iconURL": f"{SITE}/icon.png", "tintColor": "#85600F",
    "description": "Pure 的官方侧载源：免费、开源、无广告。",
    "apps": [{
        "name": "Pure", "bundleIdentifier": "com.alicelikeeat.purephilosophy", "developerName": "alicelikeeat",
        "subtitle": "至高动画 · 全球讨论 · 60+ 部原典", "iconURL": f"{SITE}/icon.png", "tintColor": "#85600F",
        "localizedDescription": "逐段读懂哲学经典：康德、《论语》、《道德经》逐段配有手写动画、形式化公式、数学分析、符号读法与历代注疏；可以和全世界的读者一起讨论每一段。收录 60 多部公有领域原典。iOS 26 Liquid Glass 设计。",
        "category": "education", "screenshots": [], "versions": versions,
        "appPermissions": {"entitlements": [], "privacy": {}},
    }],
    "news": [],
}
json.dump(src, open(os.path.join(sys.argv[1], "altstore.json"), "w"), ensure_ascii=False, indent=1)
print(f"altstore.json：{len(versions)} 个版本，最新 {versions[0]['version'] if versions else '无'}")
