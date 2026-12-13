// Pure 网页版：书库、阅读、至高动画、全球讨论。纯静态，数据与 App 同源（texts / anims / comments）。
import { AnimPlayer } from './anim.js'
import { store, identity, anchorOf, fingerprint } from './discuss.js'
import { icon } from './icons.js'

const $ = (s, el = document) => el.querySelector(s)
const h = (html) => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstElementChild }
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]))
const REPO = 'https://github.com/alicelikeeat/moon-myths'
const SOURCE = 'https://alicelikeeat.github.io/moon-myths/altstore.json'
// 在 Pure 安卓 App 里运行（android/ 下的外壳会在 UA 末尾加 PureApp/Android）
const inApp = /PureApp\/Android/.test(navigator.userAgent)
// 安卓版暂停发布：为 false 时安装区不显示 APK 下载（恢复时和 android.yml 的 RELEASE_ANDROID 一起打开）
const ANDROID_DOWNLOAD = false
if (inApp) document.documentElement.classList.add('in-app')
const cache = new Map()
// 轻提示
export function toast(msg) {
  let t = document.querySelector('.toast')
  if (!t) { t = h(`<div class="toast glass" role="status"></div>`); document.body.append(t) }
  t.innerHTML = msg; t.classList.add('on'); clearTimeout(t._h); t._h = setTimeout(() => t.classList.remove('on'), 2200)
}
const typing = (e) => /INPUT|TEXTAREA|SELECT/.test(e.target.tagName) || e.target.isContentEditable
const recent = () => JSON.parse(localStorage.getItem('pure.recent') || '[]')
function remember(item) {   // {textId, p, title, sec}
  const r = recent().filter(x => x.textId !== item.textId)
  r.unshift({ ...item, ts: Date.now() }); localStorage.setItem('pure.recent', JSON.stringify(r.slice(0, 8)))
}
if ('serviceWorker' in navigator && location.protocol === 'https:' && !inApp) navigator.serviceWorker.register('sw.js').catch(() => {})
const getJSON = (p) => { if (!cache.has(p)) cache.set(p, fetch(p).then(r => r.ok ? r.json() : null).catch(() => null)); return cache.get(p) }
const catalog = () => getJSON('data/catalog.json')

// —— 路由 ——
const routes = { '': landing, library, read, square, r: discussLink }
async function route() {
  // 404.html 把 /moon-myths/r/... 转成 ?p=/r/...
  const q = new URLSearchParams(location.search).get('p')
  if (q) { history.replaceState(null, '', location.pathname.replace(/[^/]*$/, '') + '#' + q); }
  const [name, ...args] = location.hash.replace(/^#\/?/, '').split('/').map(decodeURIComponent)
  document.querySelectorAll('.top nav a').forEach(a => a.classList.toggle('on', a.dataset.r === (name || '')))
  closeSheet()
  const main = $('main'); main.innerHTML = ''; main.className = ''
  document.querySelectorAll('aside.toc').forEach(x => x.remove())
  window.scrollTo(0, 0)
  await (routes[name] || landing)(main, ...args)
}
addEventListener('hashchange', route)
addEventListener('keydown', e => {
  const sh = document.querySelector('.sheet')
  if (!sh) return
  if (e.key === 'Escape' && !document.querySelector('dialog[open]')) { closeSheet(); return }
  sh._onKey?.(e)
})
addEventListener('DOMContentLoaded', route)
// 安卓 App 的返回键：先关掉最上层的弹层。返回 true 表示已处理，否则 App 再后退一页
window.pureBack = () => {
  if (document.fullscreenElement) { document.exitFullscreen(); return true }
  const dlg = document.querySelector('dialog[open]')
  if (dlg) { const b = dlg.querySelector('button[value="no"], [data-ok]'); b ? b.click() : dlg.close(); return true }
  if (document.querySelector('.sheet-bg')) { closeSheet(); return true }
  const fx = document.querySelector('.finder:not([hidden]) [data-x]')
  if (fx) { fx.click(); return true }
  return false
}

// —— 首页 ——
async function landing(main) {
  main.classList.add('wide')
  const cat = await catalog()
  const works = cat ? cat.thinkers.reduce((a, t) => a + t.works.length, 0) : 69
  const hero = h(`<section class="hero2">
    <div class="copy">
      <span class="eyebrow">${icon('sparkles', 14)} 免费 · 开源 · 无广告</span>
      <h1>逐段读懂<br><em>哲学经典</em></h1>
      <p>孔子、老子、康德……每一段都配有手写的动画、形式化公式与历代注疏。读到心动处，还能和全世界的读者一起讨论。</p>
      <div class="ctas">
        <a class="btn gold big" href="#/library">${icon('book', 18)} 在网页里阅读</a>
        <a class="btn big" href="#download">${icon('phone', 18)} 安装 iPhone 版</a>
      </div>
      <div class="stats"><div><b>${works}</b><span>部原典</span></div><div><b>1,727</b><span>段手写动画</span></div><div><b>0</b><span>账号与服务器</span></div></div>
    </div>
    <div class="device glass">
      <div class="dev-top"><span class="badge">${icon('crown', 12)}</span><span class="dev-title"></span><span class="dev-book"></span></div>
      <canvas class="dev-stage" aria-label="动画演示"></canvas>
      <div class="dev-text"></div>
      <div class="dev-formula"></div>
      <div class="dev-dots" role="tablist"></div>
    </div>
  </section>`)
  main.append(hero)
  // 首屏：在三部精读书的开篇之间轮换播放，点下方圆点可切换，点画面进入那一段
  const demos = [
    { text: 'lunyu-zh', book: '论语', start: '子曰：「學而時習之' },
    { text: 'daodejing-zh', book: '道德经', start: '' , index: 1 },
    { text: 'kant-cpr-en', book: '纯粹理性批判', start: 'Human reason, in one sphere' },
  ]
  const dev = hero.querySelector('.device'), devDots = dev.querySelector('.dev-dots')
  let demoPlayer, demoIdx = 0, demoTimer
  const playDemo = async (k) => {
    demoIdx = k
    devDots.querySelectorAll('button').forEach((d, i) => d.classList.toggle('on', i === k))
    const d = demos[k], [a, t] = await Promise.all([getJSON(`data/anims/${d.text}.json`), getJSON(`data/texts/${d.text}.json`)])
    if (!a || !document.body.contains(hero) || demoIdx !== k) return
    const paras = t?.sections.flatMap(x => x.paragraphs) || []
    const sc = (d.start ? a.scenes.find(x => x.anchor.startsWith(d.start)) : a.scenes.find(x => x.tier === 'supreme')) || a.scenes[0]
    const pi = paras.findIndex(p => p.startsWith(sc.anchor))
    dev.querySelector('.dev-title').textContent = sc.title
    dev.querySelector('.dev-book').textContent = d.book
    dev.querySelector('.dev-text').textContent = pi >= 0 ? paras[pi] : ''
    dev.querySelector('.dev-formula').textContent = sc.formula || ''
    dev.onclick = (e) => { if (!e.target.closest('.dev-dots')) location.hash = `#/read/${d.text}/${Math.max(0, pi)}` }
    demoPlayer?.stop(); demoPlayer = new AnimPlayer(dev.querySelector('.dev-stage'), sc)
    clearTimeout(demoTimer); demoTimer = setTimeout(() => playDemo((k + 1) % demos.length), Math.min(24, sc.beats.reduce((x, b) => x + (b.dur || 6.5), 0)) * 1000)
  }
  demos.forEach((d, i) => { const b = h(`<button aria-label="${d.book}"></button>`); b.onclick = () => playDemo(i); devDots.append(b) })
  playDemo(0)
  const stopDemo = () => { if (!document.body.contains(hero)) { demoPlayer?.stop(); clearTimeout(demoTimer); removeEventListener('hashchange', stopDemo) } }
  addEventListener('hashchange', stopDemo)
  // 继续阅读
  const last = recent()[0]
  if (last) {
    main.append(h(`<a class="glass resume" href="#/read/${last.textId}/${last.p}">${icon('book', 18)}<span><b>继续阅读</b><span class="hint">${esc(last.title)} · ${esc(last.sec || '')}</span></span>${icon('right', 18)}</a>`))
  }
  main.append(h(`<div class="features">
    <div class="feature"><div class="fi">${icon('crown', 22)}</div><h3>逐段动画</h3><p>康德、《论语》、《道德经》逐段配有动画、形式化公式、数学分析与符号读法。</p></div>
    <div class="feature"><div class="fi">${icon('globe', 22)}</div><h3>全球讨论</h3><p>针对每一段发表想法、回复、点赞。基于开放的 Nostr 网络，App 与网页互通。</p></div>
    <div class="feature"><div class="fi">${icon('library', 22)}</div><h3>${works} 部原典</h3><p>从先秦诸子到康德、尼采、希尔伯特，全部是公有领域的原文与经典译本。</p></div>
    <div class="feature"><div class="fi">${icon('unlock', 22)}</div><h3>免费开源</h3><p>没有广告、没有账号、没有服务器。代码与数据都在 GitHub 上公开。</p></div>
  </div>`))
  if (cat) {
    main.append(h(`<h2 class="sec">精读三书</h2>`))
    const shelf = h(`<div class="shelf"></div>`)
    for (const s of cat.supreme) {
      const w = cat.thinkers.flatMap(t => t.works.map(x => ({ ...x, who: t.name }))).find(x => x.id === s.book)
      if (!w) continue
      shelf.append(h(`<a class="cover supreme" href="#/read/${s.text}">
        <span class="badge">${icon('crown', 12)}</span>
        <div class="ct">${esc(w.title)}</div><div class="co">${esc(w.original)}</div>
        <div class="cw">${esc(w.who)} · ${esc(w.year)}</div><div class="cs">${esc(w.summary)}</div>
        <div class="cn">附 ${esc(s.notes)}</div></a>`))
    }
    main.append(shelf)
  }
  if (!inApp) {
    main.append(h(`<h2 class="sec" id="download">安装 App</h2>`))
    main.append(h(`<div class="glass download">
      <div>${ANDROID_DOWNLOAD ? 'Pure 有 iPhone 版（iOS 26，Liquid Glass 设计）和安卓版，都免费开源' : 'Pure 是 iPhone App（iOS 26，Liquid Glass 设计），免费开源'}，不在应用商店上架，可以直接下载安装：</div>
      <div class="ctas">
        <a class="btn gold" href="altstore://source?url=${encodeURIComponent(SOURCE)}">${icon('download', 16)} 添加到 AltStore</a>
        <a class="btn" href="sidestore://source?url=${encodeURIComponent(SOURCE)}">${icon('download', 16)} 添加到 SideStore</a>
        <a class="btn" href="${REPO}/releases/latest">${icon('phone', 16)} 下载 IPA</a>
        ${ANDROID_DOWNLOAD ? `<a class="btn" href="${REPO}/releases/latest">${icon('download', 16)} 下载安卓 APK</a>` : ''}
      </div>
      <ol>
        <li>在 iPhone 上装好 <a href="https://altstore.io">AltStore</a> 或 <a href="https://sidestore.io">SideStore</a>（也可用 TrollStore、Sideloadly）。</li>
        <li>点上面的“添加到 AltStore / SideStore”，以后有新版本会自动提示更新。</li>
        <li>或者下载 IPA，用你习惯的工具自签安装。需要 iOS 26。</li>
        ${ANDROID_DOWNLOAD ? `<li>安卓手机：在发布页下载 <code>Pure-vX.Y.apk</code>，打开后按提示允许安装即可。需要 Android 7 以上，全文和动画都在 App 里，离线也能读。</li>` : ''}
      </ol>
      <div class="hint">源地址：<code>${SOURCE}</code></div>
    </div>`))
  }
  main.append(h(`<div class="foot"><a href="${REPO}">${icon('code', 14)} GitHub 开源</a> · MIT 许可 · 原典均为公有领域文本<br>讨论通过 <a href="https://nostr.com">Nostr</a> 公开网络传播，不经过任何自有服务器</div>`))
}

// —— 书库 ——
async function library(main) {
  const cat = await catalog()
  if (!cat) { main.append(h(`<div class="empty">书目加载失败</div>`)); return }
  main.classList.add('wide')
  main.append(h(`<h2 class="sec" style="margin-top:4px">书库</h2>`))
  const input = h(`<input class="search" placeholder="搜索作者或书名…" aria-label="搜索">`)
  main.append(input)
  const rc = recent()
  if (rc.length) {
    const row = h(`<div class="recent"><h3 class="hint">${icon('book', 14)} 最近在读</h3><div class="hscroll"></div></div>`)
    for (const r of rc) row.querySelector('.hscroll').append(h(`<a class="chip glass" href="#/read/${r.textId}/${r.p}"><b>${esc(r.title)}</b><span>${esc(r.sec || '')}</span></a>`))
    main.append(row)
  }
  let filter = 'all'
  const chips = h(`<div class="seg filters"><button data-f="all" class="on">全部</button><button data-f="china">中国</button><button data-f="west">西方</button><button data-f="math">数学</button><button data-f="sup">${icon('crown', 13)} 精读</button></div>`)
  chips.querySelectorAll('button').forEach(b => b.onclick = () => { filter = b.dataset.f; chips.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b)); render() })
  main.append(chips)
  const list = h(`<div></div>`); main.append(list)
  const names = { china: '中国', west: '西方', math: '数学' }
  const render = () => {
    const q = input.value.trim().toLowerCase()
    list.innerHTML = ''
    for (const reg of ['china', 'west', 'math']) {
      if (filter !== 'all' && filter !== 'sup' && filter !== reg) continue
      const ts = cat.thinkers.filter(t => filter !== 'sup' || t.works.some(w => cat.supreme.some(s => s.book === w.id))).filter(t => t.region === reg && (!q || (t.name + t.works.map(w => w.title + w.original).join()).toLowerCase().includes(q)))
      if (!ts.length) continue
      const sec = h(`<div class="region"><h3>${names[reg]}</h3><div class="shelf small"></div></div>`)
      for (const t of ts) {
        for (const w of t.works) {
          const sup = cat.supreme.some(s => s.book === w.id)
          if (filter === 'sup' && !sup) continue
          sec.querySelector('.shelf').append(h(`<a class="cover ${sup ? 'supreme' : ''}" href="#/read/${w.texts[0].id}">
            ${sup ? `<span class="badge">${icon('crown', 12)}</span>` : ''}
            <div class="ct">${esc(w.title)}</div><div class="co">${esc(w.original)}</div>
            <div class="cw">${esc(t.name)} · ${esc(w.year)}</div></a>`))
        }
      }
      list.append(sec)
    }
  }
  input.oninput = render; render()
}

// —— 阅读 ——
async function read(main, textId, jump) {
  main.append(h(`<div class="empty"><span class="spin"></span> 正在载入全文…</div>`))
  const [doc, anims, notes, cat, plain] = await Promise.all([getJSON(`data/texts/${textId}.json`), getJSON(`data/anims/${textId}.json`), getJSON(`data/comments/${textId}.json`), catalog(), getJSON(`data/plain/${textId}.json`)])
  main.innerHTML = ''
  if (!doc) { main.append(h(`<div class="empty">找不到这部书</div>`)); return }
  const work = cat?.thinkers.flatMap(t => t.works.map(w => ({ ...w, who: t.name }))).find(w => w.texts.some(x => x.id === textId))
  const paras = doc.sections.flatMap((s, si) => s.paragraphs.map(p => ({ text: p, sec: si })))
  const starts = []; let n = 0; for (const s of doc.sections) { starts.push(n); n += s.paragraphs.length }
  // 动画：按 anchor 找段落（与 App 一致：先找开头一致的，再找包含的）
  const sceneOf = new Map()
  for (const s of anims?.scenes || []) {
    let i = paras.findIndex(p => p.text.startsWith(s.anchor)); if (i < 0) i = paras.findIndex(p => p.text.includes(s.anchor))
    if (i >= 0 && !sceneOf.has(i)) sceneOf.set(i, s)
  }
  const target = (i) => ({ textId, text: paras[i].text, title: `${work?.title || doc.title} · ${doc.sections[paras[i].sec].title}` })
  main.classList.add('reader')
  const head = h(`<div class="rhead"><h1>${esc(work?.title || doc.title)}</h1>
    <button class="btn small icon" data-search aria-label="书内搜索" title="书内搜索（/）">${icon('search', 15)}</button>
    <div class="fsz"><button class="btn small icon" data-f="-1" aria-label="缩小字号">${icon('minus', 14)}</button>${icon('type', 15)}<button class="btn small icon" data-f="1" aria-label="放大字号">${icon('plus', 14)}</button></div></div>`)
  const setFs = v => { v = Math.max(15, Math.min(26, v)); localStorage.setItem('pure.fs', v); document.documentElement.style.setProperty('--fs', v + 'px') }
  setFs(+(localStorage.getItem('pure.fs') || 19))
  head.querySelectorAll('[data-f]').forEach(b => b.onclick = () => setFs(+(localStorage.getItem('pure.fs') || 19) + +b.dataset.f))
  if (work && work.texts.length > 1) {
    const tabs = h(`<div class="seg"></div>`)
    for (const t of work.texts) tabs.append(h(`<button class="${t.id === textId ? 'on' : ''}" onclick="location.hash='#/read/${t.id}'">${esc(t.label)}</button>`))
    head.append(tabs)
  }
  main.append(head)
  // 白话版：原文 / 对照 / 白话 三种读法（只在已有白话稿的书上出现）
  const plainFp = new Map()
  if (plain) {
    const modes = h(`<div class="seg modes" role="tablist" aria-label="读法"><button data-m="orig">${doc.lang === 'zh' ? '古文' : '原文'}</button><button data-m="both">对照</button><button data-m="plain">白话</button></div>`)
    const setMode = m => { localStorage.setItem('pure.mode', m); main.dataset.mode = m; modes.querySelectorAll('button').forEach(b => b.classList.toggle('on', b.dataset.m === m)) }
    modes.querySelectorAll('button').forEach(b => b.onclick = () => setMode(b.dataset.m))
    setMode(localStorage.getItem('pure.mode') || 'both')
    head.after(modes)
    if (plain.count < plain.total) modes.append(h(`<span class="hint">白话 ${plain.count} / ${plain.total} 段，陆续更新中</span>`))
  }
  const plainOf = async i => { if (!plain) return null; if (!plainFp.has(i)) plainFp.set(i, await fingerprint(paras[i].text)); return plain.items[plainFp.get(i)] || null }
  // 书内搜索：回车跳到下一处
  const finder = h(`<div class="finder glass" hidden><input placeholder="在本书中搜索，回车跳到下一处" aria-label="书内搜索"><span class="hint" data-n></span><button class="btn small icon" data-x aria-label="关闭搜索">${icon('x', 14)}</button></div>`)
  main.append(finder)
  const fin = finder.querySelector('input'); let hits = [], hitAt = -1, query = ''
  const openFinder = () => { finder.hidden = false; fin.focus(); fin.select() }
  head.querySelector('[data-search]').onclick = openFinder
  finder.querySelector('[data-x]').onclick = () => { finder.hidden = true; query = ''; show(cur) }
  fin.onkeydown = (e) => {
    if (e.key === 'Escape') { finder.querySelector('[data-x]').click(); return }
    if (e.key !== 'Enter') return
    const q = fin.value.trim(); if (!q) return
    if (q !== query) {
      query = q
      const inPlain = new Set(plain ? Object.values(plain.items).filter(x => x.t.includes(q) || x.s.includes(q)).map(x => x.i) : [])
      hits = paras.map((p, i) => p.text.includes(q) || inPlain.has(i) ? i : -1).filter(i => i >= 0); hitAt = -1
    }
    if (!hits.length) { finder.querySelector('[data-n]').textContent = '没有找到'; return }
    hitAt = (hitAt + (e.shiftKey ? -1 : 1) + hits.length) % hits.length
    finder.querySelector('[data-n]').textContent = `${hitAt + 1} / ${hits.length}`
    show(paras[hits[hitAt]].sec, hits[hitAt])
  }
  const bar = h(`<div class="readbar" aria-hidden="true"><i></i></div>`); document.body.append(bar)
  const onScroll = () => {
    const r = body.getBoundingClientRect(), total = Math.max(1, r.height - innerHeight * .6)
    bar.firstChild.style.width = Math.max(0, Math.min(100, -r.top / total * 100)) + '%'
    clearTimeout(onScroll._t); onScroll._t = setTimeout(() => {
      const top = [...body.querySelectorAll('.para')].find(el => el.getBoundingClientRect().bottom > 90)
      if (!top) return
      const p = +top.id.slice(1)
      history.replaceState(null, '', `#/read/${textId}/${p}`)
      remember({ textId, p, title: work?.title || doc.title, sec: doc.sections[cur].title })
    }, 400)
  }
  addEventListener('scroll', onScroll, { passive: true })
  const onKey = (e) => {
    if (typing(e) || document.querySelector('.sheet-bg') || e.metaKey || e.ctrlKey) return
    if (e.key === 'ArrowRight') show(cur + 1); else if (e.key === 'ArrowLeft') show(cur - 1)
    else if (e.key === '/') { e.preventDefault(); openFinder() }
  }
  addEventListener('keydown', onKey)
  const cleanup = () => { if (location.hash.indexOf(`#/read/${textId}`) !== 0) { bar.remove(); removeEventListener('scroll', onScroll); removeEventListener('keydown', onKey); removeEventListener('hashchange', cleanup) } }
  addEventListener('hashchange', cleanup)
  main.append(h(`<div class="hint">${esc(work ? work.who + ' · ' + work.original : '')}${sceneOf.size ? ` · 动画 ${sceneOf.size} 段` : ''} · ${esc(doc.source || '')}</div>`))
  const nav = h(`<div class="secnav"><button class="btn small icon" data-d="-1" aria-label="上一篇">${icon('left', 16)}</button><select></select><button class="btn small icon" data-d="1" aria-label="下一篇">${icon('right', 16)}</button></div>`)
  const sel = nav.querySelector('select')
  doc.sections.forEach((s, i) => sel.append(new Option(`${s.title}（${s.paragraphs.length}）`, i)))
  main.append(nav)
  // 宽屏：左侧常驻目录
  const toc = h(`<aside class="toc glass"><div class="hint">${icon('list', 14)} 目录</div></aside>`)
  doc.sections.forEach((s, i) => { const a = h(`<button data-i="${i}"></button>`); a.textContent = s.title; a.onclick = () => show(i); toc.append(a) })
  document.body.append(toc)
  const off = () => { if (location.hash.indexOf('#/read/') !== 0) { toc.remove(); removeEventListener('hashchange', off) } }
  addEventListener('hashchange', off)
  const body = h(`<div></div>`); main.append(body)
  const nav2 = nav.cloneNode(true); nav2.querySelector('select').remove(); main.append(nav2)
  store.loadBook(textId)
  let cur = -1
  const counts = new Map()
  const refreshCounts = () => body.querySelectorAll('[data-anchor]').forEach(b => {
    const c = store.count(b.dataset.anchor)
    b.innerHTML = `${icon('message', 15)}${c ? `<span class="count">${c}</span>` : '<span class="lbl">讨论</span>'}`
    b.closest('.para')?.classList.toggle('has-talk', c > 0)
  })
  store.addEventListener('change', refreshCounts)
  // 回到这个标签页时补取新评论，段落旁的讨论数跟上 App
  const onVisible = () => {
    if (location.hash.indexOf(`#/read/${textId}`) !== 0) { document.removeEventListener('visibilitychange', onVisible); return }
    if (document.visibilityState === 'visible') store.loadBook(textId)
  }
  document.addEventListener('visibilitychange', onVisible)
  const show = async (si, focus) => {
    cur = Math.max(0, Math.min(doc.sections.length - 1, si)); sel.value = cur
    toc.querySelectorAll('button').forEach(b => b.classList.toggle('on', +b.dataset.i === cur))
    body.innerHTML = ''
    const lang = doc.lang
    for (let i = starts[cur]; i < starts[cur] + doc.sections[cur].paragraphs.length; i++) {
      const s = sceneOf.get(i)
      const el = h(`<div class="para ${s?.tier === 'supreme' ? 'supreme' : ''}" id="p${i}">
        ${s?.tier === 'supreme' ? `<span class="pcrown" title="精读">${icon('crown', 13)}</span>` : ''}
        <div class="ptext ${lang === 'zh' ? '' : 'en'}" lang="${lang}"></div><div class="pactions"></div></div>`)
      // 手机上点一下段落才展开操作条；电脑上悬停即可
      el.querySelector('.ptext').onclick = () => { if (!getSelection()?.toString()) { body.querySelectorAll('.para.open').forEach(x => x !== el && x.classList.remove('open')); el.classList.toggle('open') } }
      const pt = el.querySelector('.ptext')
      if (query && paras[i].text.includes(query)) pt.innerHTML = esc(paras[i].text).split(esc(query)).join(`<mark>${esc(query)}</mark>`)
      else pt.textContent = paras[i].text
      const acts = el.querySelector('.pactions')
      plainOf(i).then(pl => {
        if (!pl) { el.classList.add('no-plain'); return }
        const box = h(`<div class="plain"><p class="pt"></p><p class="ps">${icon('sparkles', 14)}<span></span></p></div>`)
        box.querySelector('.pt').textContent = pl.t; box.querySelector('.ps span').textContent = pl.s
        if (query && pl.t.includes(query)) box.querySelector('.pt').innerHTML = esc(pl.t).split(esc(query)).join(`<mark>${esc(query)}</mark>`)
        pt.after(box)
      })
      if (s && ['core', 'supreme', 'plus'].includes(s.tier || (s.formula ? 'core' : ''))) {
        const b = h(`<button class="btn small ${s.tier === 'supreme' ? 'gold' : ''} main-act">${icon(s.tier === 'supreme' ? 'crown' : 'sparkles', 14)} ${esc(s.title)}</button>`)
        b.onclick = () => playAt(i); acts.append(b)
      } else if (s) {
        const b = h(`<button class="btn small main-act">${icon('play', 13)} 动画</button>`); b.onclick = () => playAt(i); acts.append(b)
      }
      const zhNotes = (notes?.sources || []).map(src => [src.name, src.items?.[String(i)]]).filter(x => x[1])
      if (zhNotes.length) {
        const b = h(`<button class="btn small more-act">${icon('scroll', 14)} 注疏</button>`)
        b.onclick = () => {
          const box = el.querySelector('.notes')
          if (box) { box.remove(); return }
          const nb = h(`<div class="notes"></div>`)
          for (const [nm, tx] of zhNotes) { nb.append(h(`<b>${esc(nm)}</b>`)); const d = document.createElement('div'); d.textContent = tx; d.style.whiteSpace = 'pre-wrap'; nb.append(d) }
          el.append(nb)
        }
        acts.append(b)
      }
      const d = h(`<button class="talk" aria-label="讨论">${icon('message', 15)}<span class="lbl">讨论</span></button>`)
      anchorOf(textId, paras[i].text).then(a => { d.dataset.anchor = a; refreshCounts() })
      d.onclick = () => openDiscussion(target(i))
      acts.append(d)
      const link = h(`<button class="btn small ghost more-act" title="复制本段链接">${icon('link', 14)}</button>`)
      link.onclick = async () => {
        const fp = await fingerprint(paras[i].text), url = `https://alicelikeeat.github.io/moon-myths/r/${textId}/${fp}`
        if (window.PureAndroid?.share) PureAndroid.share(target(i).title, paras[i].text.slice(0, 80), url)
        else if (navigator.share && matchMedia('(hover: none)').matches) navigator.share({ title: target(i).title, text: paras[i].text.slice(0, 80), url }).catch(() => {})
        else { await navigator.clipboard?.writeText(url); toast(`${icon('check', 16)} 已复制本段链接`) }
      }
      acts.append(link)
      body.append(el)
    }
    if (focus != null) { const el = $('#p' + focus); el?.scrollIntoView({ block: 'center' }); el?.classList.add('flash') }
    else window.scrollTo({ top: 0 })
  }
  sel.onchange = () => show(+sel.value)
  for (const b of [...nav.querySelectorAll('[data-d]'), ...nav2.querySelectorAll('[data-d]')]) b.onclick = () => show(cur + +b.dataset.d)
  // 动画连播：在本书所有带动画的段落之间前后切换
  const animated = [...sceneOf.keys()].sort((a, b) => a - b)
  function playAt(i) {
    const k = animated.indexOf(i)
    plainOf(i).then(pl => openPlayer(sceneOf.get(i), paras[i].text, target(i), {
      pos: `${k + 1} / ${animated.length}`,
      prev: k > 0 ? () => { const j = animated[k - 1]; if (paras[j].sec !== cur) show(paras[j].sec, j); playAt(j) } : null,
      next: k < animated.length - 1 ? () => { const j = animated[k + 1]; if (paras[j].sec !== cur) show(paras[j].sec, j); playAt(j) } : null,
    }, pl))
  }
  let j = jump != null ? +jump : null
  if (j == null) { const r = recent().find(x => x.textId === textId); if (r && paras[r.p]) { j = r.p; setTimeout(() => toast(`${icon('book', 16)} 已回到上次读到的地方`), 300) } }
  if (j != null && paras[j]) show(paras[j].sec, j); else show(0)
}

// —— 动画播放 ——
let player
// 立体动画：先在《纯粹理性批判》上开放（德文原文与英译），设备不支持 WebGL 就只有 2D
const THREE_D = /^kant-cpr-/
let glOK
const can3D = tgt => THREE_D.test(tgt?.textId || '') && (glOK ??= (() => { try { const c = document.createElement('canvas'); return !!(c.getContext('webgl2') || c.getContext('webgl')) } catch { return false } })())
const want3D = () => localStorage.getItem('pure.anim3d') !== '0'
function openPlayer(scene, text, tgt, nav = {}, plain = null) {
  const sh = sheet(`<div class="bar"><h2>${scene.tier === 'supreme' ? `<span class="badge">${icon('crown', 12)}</span> ` : ''}${esc(scene.title)}</h2>
      ${nav.pos ? `<span class="hint">${nav.pos}</span>` : ''}
      ${can3D(tgt) ? `<button class="btn small dim3d" data-dim aria-pressed="false" title="切换 2D / 3D（D）">3D</button>` : ''}
      <button class="btn small icon" data-full aria-label="全屏" title="全屏（F）">${icon('expand', 15)}</button>
      <button class="btn small icon" data-close aria-label="关闭" title="关闭（Esc）">${icon('x', 16)}</button></div>
    <div class="stagewrap"><canvas class="stage"></canvas>
      ${nav.prev ? `<button class="navbtn l" data-prev aria-label="上一段动画" title="上一段（↑）">${icon('left', 20)}</button>` : ''}
      ${nav.next ? `<button class="navbtn r" data-next aria-label="下一段动画" title="下一段（↓）">${icon('right', 20)}</button>` : ''}</div>
    <div class="beatbar"><i></i></div>
    ${plain ? `<div class="plain inplayer"><p class="pt">${esc(plain.t)}</p><p class="ps">${icon('sparkles', 14)}<span>${esc(plain.s)}</span></p></div>` : ''}
    <div class="headline sr-only" aria-live="polite"></div>
    <div class="controls"><button class="btn small icon" data-play aria-label="暂停" title="播放 / 暂停（空格）">${icon('pause', 15)}</button><div class="dots"></div><button class="btn small" data-discuss>${icon('message', 15)} 讨论</button></div>
    ${scene.formula ? `<div class="formula">${esc(scene.formula)}</div>` : ''}
    ${scene.steps ? `<div class="steps">${scene.steps.map((s, i) => `<div data-step="${i}"><span class="k">${i + 1}</span><span><b>${esc(s.part)}</b> — ${esc(s.note)}</span></div>`).join('')}</div>` : ''}
    ${scene.analysis ? `<p class="analysis">${esc(scene.analysis)}</p>` : ''}
    ${scene.symbols ? `<div class="steps">${Object.entries(scene.symbols).map(([k, v]) => `<div><span class="k">${esc(k)}</span><span>${esc(v.split('｜').join(' · '))}</span></div>`).join('')}</div>` : ''}
    <details style="margin-top:10px"><summary class="hint">原文</summary><p class="ptext">${esc(text)}</p></details>
    <p class="hint keys">空格 播放/暂停 · ← → 切换节拍 · ↑ ↓ 上一段/下一段 · ${can3D(tgt) ? 'D 切换 2D/3D · ' : ''}F 全屏 · Esc 关闭</p>`)
  const dots = sh.querySelector('.dots'), hl = sh.querySelector('.headline'), fill = sh.querySelector('.beatbar i')
  scene.beats.forEach((b, i) => { const d = document.createElement('button'); d.className = 'dot'; d.title = b.headline; d.setAttribute('aria-label', `第 ${i + 1} 拍：${b.headline}`); d.onclick = () => player.seek(i); dots.append(d) })
  let beat = 0
  const opts = {
    onBeat: (b) => {
      beat = b
      dots.querySelectorAll('.dot').forEach((d, i) => d.classList.toggle('on', i === b))
      hl.textContent = scene.beats[b].headline
      const f = scene.beats[b].f
      sh.querySelectorAll('[data-step]').forEach(d => d.classList.toggle('dim', !(f == null || +d.dataset.step === f)))
    },
  }
  const wrap = sh.querySelector('.stagewrap'), flat = sh.querySelector('canvas.stage'), dimBtn = sh.querySelector('[data-dim]')
  player = new AnimPlayer(flat, scene, opts)
  // 2D ⇄ 3D：换播放器时接着原来的进度播
  let mounting = 0
  const mount = async (three) => {
    const ticket = ++mounting, prev = player
    let next
    if (three) {
      try {
        const { AnimPlayer3D } = await import('./anim3d.js')
        if (ticket !== mounting || player !== prev || !document.body.contains(sh)) return
        next = new AnimPlayer3D(wrap, scene, { ...opts, onFail: () => { if (player === next) { toast(`${icon('sparkles', 16)} 这台设备暂时显示不了 3D，已换回 2D`); mount(false) } } })
      } catch (err) {
        console.warn('3D 动画不可用', err)
        if (ticket !== mounting || !document.body.contains(sh)) return
        toast(`${icon('sparkles', 16)} 这台设备暂时显示不了 3D，已换回 2D`); three = false
        if (prev && !prev.is3D) { dimBtn && (dimBtn.textContent = '3D', dimBtn.setAttribute('aria-pressed', 'false')); return }
      }
    }
    if (!next) next = new AnimPlayer(flat, scene, opts)
    if (prev) { next.resumeFrom(prev); prev.stop() }
    player = next
    if (dimBtn) { dimBtn.setAttribute('aria-pressed', String(three)); dimBtn.title = three ? '换回平面动画（D）' : '换成立体动画（D）' }
    pb.innerHTML = icon(player.paused ? 'play' : 'pause', 15)
  }
  const flip = () => { if (!dimBtn) return; const three = !player?.is3D; localStorage.setItem('pure.anim3d', three ? '1' : '0'); mount(three) }
  if (dimBtn) { dimBtn.onclick = flip; if (want3D()) mount(true) }
  const tick = () => {
    if (!player || !document.body.contains(sh)) return
    const [b, p] = player.beatAt(player.time)
    fill.style.width = (p / player.durs[b] * 100) + '%'
    requestAnimationFrame(tick)
  }
  requestAnimationFrame(tick)
  const pb = sh.querySelector('[data-play]')
  const toggle = () => { player.toggle(); pb.innerHTML = icon(player.paused ? 'play' : 'pause', 15) }
  pb.onclick = toggle
  sh.querySelector('[data-discuss]').onclick = () => openDiscussion(tgt)
  sh.querySelector('[data-prev]')?.addEventListener('click', nav.prev)
  sh.querySelector('[data-next]')?.addEventListener('click', nav.next)
  const full = () => { const el = sh.querySelector('.stagewrap'); document.fullscreenElement ? document.exitFullscreen() : el.requestFullscreen?.() }
  sh.querySelector('[data-full]').onclick = full
  // 在舞台上左右滑动切换段落
  const st = sh.querySelector('.stagewrap'); let x0 = null
  st.addEventListener('touchstart', e => { x0 = player?.is3D ? null : e.touches[0].clientX }, { passive: true })
  st.addEventListener('touchend', e => { if (x0 == null) return; const dx = e.changedTouches[0].clientX - x0; x0 = null; if (Math.abs(dx) > 60) (dx < 0 ? nav.next : nav.prev)?.() })
  sh._onKey = (e) => {
    if (typing(e)) return
    const n = scene.beats.length
    if (e.key === ' ') { e.preventDefault(); toggle() }
    else if (e.key === 'ArrowRight') { e.preventDefault(); player.seek((beat + 1) % n) }
    else if (e.key === 'ArrowLeft') { e.preventDefault(); player.seek((beat - 1 + n) % n) }
    else if (e.key === 'ArrowDown' && nav.next) { e.preventDefault(); nav.next() }
    else if (e.key === 'ArrowUp' && nav.prev) { e.preventDefault(); nav.prev() }
    else if (e.key.toLowerCase() === 'f') full()
    else if (e.key.toLowerCase() === 'd') flip()
  }
}

// —— 弹层 ——
function sheet(inner) {
  closeSheet()
  const bg = h(`<div class="sheet-bg"><div class="sheet glass">${inner}</div></div>`)
  bg.onclick = e => { if (e.target === bg) closeSheet() }
  bg.querySelector('[data-close]')?.addEventListener('click', closeSheet)
  document.body.append(bg); document.body.style.overflow = 'hidden'
  const sh = bg.querySelector('.sheet'); sh.setAttribute('role', 'dialog'); sh.setAttribute('aria-modal', 'true'); sh.tabIndex = -1
  setTimeout(() => sh.focus({ preventScroll: true }))
  return sh
}
function closeSheet() {
  player?.stop(); player = null
  document.querySelectorAll('.sheet-bg').forEach(x => x.remove()); document.body.style.overflow = ''
}

// —— 讨论 ——
const color = pk => `hsl(${parseInt(pk.slice(0, 6), 16) % 360} 42% 55%)`
const ago = s => {
  const d = Date.now() / 1000 - s
  if (d < 60) return '刚刚'; if (d < 3600) return `${Math.floor(d / 60)} 分钟前`; if (d < 86400) return `${Math.floor(d / 3600)} 小时前`
  if (d < 86400 * 30) return `${Math.floor(d / 86400)} 天前`; return new Date(s * 1000).toLocaleDateString()
}
function postEl(e, { reply = false, onReply } = {}) {
  const liked = store.likes.get(e.id)?.has(identity.pubkey), n = store.likes.get(e.id)?.size || 0
  const el = h(`<div class="post ${reply ? 'reply' : ''}">
    <div class="avatar" style="background:${color(e.pubkey)}">${esc(store.name(e.pubkey).slice(0, 1))}</div>
    <div class="body"><div class="meta"><span class="nm">${esc(store.name(e.pubkey))}</span>${e.pubkey === identity.pubkey ? '<span class="badge">我</span>' : ''}<span class="tm">· ${ago(e.created_at)}</span>
      <div class="menu"><button class="btn small ghost icon" data-m aria-label="更多">${icon('more', 16)}</button></div></div>
      <div class="tx"></div>
      <div class="acts"><button data-r>${icon('reply', 15)} 回复</button><button data-l class="${liked ? 'liked' : ''}">${icon('heart', 15, liked ? 'fill' : '')} ${n || ''}</button></div></div></div>`)
  el.querySelector('.tx').textContent = e.content
  el.querySelector('[data-r]').onclick = () => onReply?.(e)
  el.querySelector('[data-l]').onclick = () => store.like(e)
  el.querySelector('[data-m]').onclick = (ev) => {
    ev.stopPropagation()
    const m = el.querySelector('.menu'); m.querySelector('.pop')?.remove()
    const pop = h(`<div class="pop"></div>`)
    const item = (t, f) => { const b = h(`<button>${t}</button>`); b.onclick = () => { pop.remove(); f() }; pop.append(b) }
    item('复制', () => navigator.clipboard?.writeText(e.content))
    if (e.pubkey === identity.pubkey) item('撤回', () => store.remove(e))
    else {
      item('隐藏这条', () => store.hide(e)); item('屏蔽此人', () => store.block(e.pubkey))
      item('举报垃圾信息', () => store.report(e, 'spam')); item('举报骚扰或违法', () => store.report(e, 'other'))
    }
    m.append(pop); setTimeout(() => addEventListener('click', () => pop.remove(), { once: true }))
  }
  return el
}

async function openDiscussion(t) {
  const tgt = { ...t, anchor: await anchorOf(t.textId, t.text) }
  const sh = sheet(`<div class="bar"><h2>讨论</h2><button class="btn small" data-id>${icon('user', 15)} 身份</button><button class="btn small icon" data-close aria-label="关闭">${icon('x', 16)}</button></div>
    <div class="quote"><div class="hint" style="color:var(--gold);font-family:var(--sans)">${esc(tgt.title)}</div>${esc(tgt.text)}</div>
    <div class="seg"><button data-s="0" class="on">热门</button><button data-s="1">最新</button></div>
    <div class="list"></div>
    <div class="composer"><div class="hint" data-replying hidden></div>
      <div class="row"><textarea rows="1" maxlength="500" placeholder="写下你对这一段的想法…"></textarea><button class="btn gold" data-send>发布</button></div>
      <div class="hint">公开发布到 Nostr 网络 · 最多 500 字</div></div>`)
  sh.querySelector('[data-id]').onclick = openIdentity
  let sort = 0, replyTo = null
  const list = sh.querySelector('.list'), ta = sh.querySelector('textarea'), rep = sh.querySelector('[data-replying]')
  const setReply = (e) => { replyTo = e; rep.hidden = !e; if (e) { rep.innerHTML = `回复 ${esc(store.name(e.pubkey))} <a href="javascript:void 0">取消</a>`; rep.querySelector('a').onclick = () => setReply(null); ta.focus() } }
  sh.querySelectorAll('[data-s]').forEach(b => b.onclick = () => { sort = +b.dataset.s; sh.querySelectorAll('[data-s]').forEach(x => x.classList.toggle('on', x === b)); render() })
  const render = () => {
    if (!document.body.contains(sh)) { store.removeEventListener('change', render); return }
    const all = store.comments(tgt.anchor)
    const isReply = e => e.tags.some(x => x[0] === 'e')
    const replies = e => all.filter(x => x.tags.some(t => t[0] === 'e' && t[1] === e.id)).sort((a, b) => a.created_at - b.created_at)
    const score = e => (store.likes.get(e.id)?.size || 0) + replies(e).length * 2
    const top = all.filter(e => !isReply(e)).sort((a, b) => sort ? b.created_at - a.created_at : (score(b) - score(a)) || b.created_at - a.created_at)
    list.innerHTML = ''
    if (!top.length) list.append(h(store.loading.has(tgt.textId) ? `<div class="empty"><span class="spin"></span> 正在从全球网络读取…</div>` : `<div class="empty">还没有人讨论这一段。写下第一条想法吧。</div>`))
    for (const e of top) {
      list.append(postEl(e, { onReply: setReply }))
      for (const r of replies(e)) list.append(postEl(r, { reply: true, onReply: () => setReply(e) }))
    }
  }
  store.addEventListener('change', render); render()
  // 打开时补取新评论，并一直连着中继：App 或别的浏览器发的回复会自己出现；回到这个标签页时再补取一次
  store.loadBook(tgt.textId, true)
  const unwatch = store.watch(tgt.textId)
  const onVisible = () => { if (document.visibilityState === 'visible') store.loadBook(tgt.textId, true) }
  document.addEventListener('visibilitychange', onVisible)
  const gone = new MutationObserver(() => {
    if (document.body.contains(sh)) return
    unwatch(); document.removeEventListener('visibilitychange', onVisible); store.removeEventListener('change', render); gone.disconnect()
  })
  gone.observe(document.body, { childList: true })
  const cnt = sh.querySelector('.composer .hint:last-child')
  ta.oninput = () => { ta.style.height = 'auto'; ta.style.height = ta.scrollHeight + 'px'; cnt.textContent = `公开发布到 Nostr 网络 · ${ta.value.trim().length} / 500 · ⌘/Ctrl + 回车发送` }
  ta.onkeydown = (e) => { if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) { e.preventDefault(); sh.querySelector('[data-send]').click() } }
  sh.querySelector('[data-send]').onclick = async (ev) => {
    const text = ta.value.trim(); if (!text) return
    // 发布前提示：公开、长期保存、无法保证彻底删除
    if (!localStorage.getItem('pure.nostr.skipWarning') && !(await confirmPublish())) return
    ev.target.disabled = true; ev.target.innerHTML = '<span class="spin"></span>'
    const ok = await store.post(tgt, text, replyTo)
    ev.target.disabled = false; ev.target.textContent = '发布'
    if (ok) { ta.value = ''; ta.style.height = ''; setReply(null); toast(`${icon('check', 16)} 已发布到全球网络`) } else toast('没有连上任何中继服务器，请检查网络后重试。内容已保留。')
  }
}

function confirmPublish() {
  return new Promise(res => {
    const d = h(`<dialog><h3>公开发布这条评论？</h3>
      <p>评论会以“${esc(store.name(identity.pubkey))}”的名义发布到全球公开的 Nostr 网络，任何人都能看到和转载。发出后可以撤回，但无法保证所有服务器都删除。请勿写入手机号、住址等个人隐私。</p>
      <label class="hint" style="display:flex;gap:6px;margin-bottom:14px"><input type="checkbox"> 以后不再提示</label>
      <div class="row"><button class="btn" value="no">取消</button><button class="btn gold" value="yes">发布</button></div></dialog>`)
    d.querySelectorAll('button').forEach(b => b.onclick = () => {
      if (b.value === 'yes' && d.querySelector('input').checked) localStorage.setItem('pure.nostr.skipWarning', '1')
      d.close(); d.remove(); res(b.value === 'yes')
    })
    document.body.append(d); d.showModal()
  })
}

function openIdentity() {
  const d = h(`<dialog style="max-width:520px"><h3>我的讨论身份</h3>
    <p>不需要注册：身份保存在这个浏览器里。昵称会公开显示在你的评论旁。</p>
    <input class="field" placeholder="昵称" value="${esc(identity.name)}" data-n>
    <p style="margin-top:14px">公开身份</p><code class="k">${identity.npub}</code>
    <details style="margin:12px 0"><summary class="hint">备份私钥（谁拿到它就能以你的名义发言，不要发给任何人）</summary><code class="k">${identity.nsec}</code></details>
    <details style="margin:12px 0"><summary class="hint">导入 App 或其他 Nostr 客户端的身份</summary>
      <input class="field" placeholder="nsec1…" data-imp><button class="btn small" style="margin-top:8px" data-do>导入</button></details>
    ${store.blocked.size ? `<p>已屏蔽 ${store.blocked.size} 人 <button class="btn small" data-ub>全部解除</button></p>` : ''}
    <div class="row"><button class="btn gold" data-ok>完成</button></div></dialog>`)
  d.querySelector('[data-ok]').onclick = () => { const n = d.querySelector('[data-n]').value; if (n.trim() && n.trim() !== identity.name) { identity.name = n; store.profile() } d.close(); d.remove(); store.changed() }
  d.querySelector('[data-do]').onclick = () => { if (identity.importKey(d.querySelector('[data-imp]').value)) { d.close(); d.remove(); store.changed() } else alert('无法识别这个私钥') }
  d.querySelector('[data-ub]')?.addEventListener('click', () => { [...store.blocked].forEach(p => store.unblock(p)); d.close(); d.remove() })
  document.body.append(d); d.showModal()
}

// —— 广场：全世界最新的讨论 ——
async function square(main) {
  main.append(h(`<h2 class="sec" style="margin-top:6px">讨论广场</h2>`))
  main.append(h(`<div class="hint" style="margin-bottom:10px">来自 App 与网页的最新讨论。点原文可跳到对应段落。</div>`))
  const list = h(`<div class="glass" style="padding:4px 18px"><div class="empty"><span class="spin"></span> 正在从全球网络读取…</div></div>`)
  main.append(list)
  const evs = await store.latest(100)
  list.innerHTML = ''
  if (!evs.length) { list.append(h(`<div class="empty">还没有讨论。去书库挑一段，写下第一条想法吧。</div>`)); return }
  for (const e of evs) {
    const a = e.tags.find(t => t[0] === 'I')?.[1] || ''
    const m = a.match(/\/r\/([^/]+)\/([0-9a-f]+)$/)
    const el = postEl(e, { reply: false, onReply: () => m && (location.hash = `#/r/${m[1]}/${m[2]}`) })
    if (m) el.querySelector('.meta').after(h(`<a class="hint" href="#/r/${m[1]}/${m[2]}" style="text-decoration:none">${icon('book', 12)} ${esc(m[1])}</a>`))
    list.append(el)
  }
}

// —— /r/<文本>/<指纹>：打开对应段落的讨论 ——
async function discussLink(main, textId, fp) {
  const doc = await getJSON(`data/texts/${textId}.json`)
  if (!doc) { main.append(h(`<div class="empty">找不到这部书</div>`)); return }
  const paras = doc.sections.flatMap(s => s.paragraphs)
  for (let i = 0; i < paras.length; i++) {
    if (await fingerprint(paras[i]) === fp) {
      location.replace(`#/read/${textId}/${i}`)
      setTimeout(() => { const sec = doc.sections; const t = { textId, text: paras[i], title: doc.title }; openDiscussion(t) }, 400)
      return
    }
  }
  main.append(h(`<div class="empty">这一段在新版文本里已经找不到了。</div>`))
}
