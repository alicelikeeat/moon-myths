// Pure 网页版：书库、阅读、至高动画、全球讨论。纯静态，数据与 App 同源（texts / anims / comments）。
import { AnimPlayer } from './anim.js'
import { store, identity, anchorOf, fingerprint } from './discuss.js'

const $ = (s, el = document) => el.querySelector(s)
const h = (html) => { const t = document.createElement('template'); t.innerHTML = html.trim(); return t.content.firstElementChild }
const esc = s => String(s ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]))
const REPO = 'https://github.com/alicelikeeat/moon-myths'
const SOURCE = 'https://alicelikeeat.github.io/moon-myths/altstore.json'
const cache = new Map()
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
  const main = $('main'); main.innerHTML = ''
  window.scrollTo(0, 0)
  await (routes[name] || landing)(main, ...args)
}
addEventListener('hashchange', route)
addEventListener('DOMContentLoaded', route)

// —— 首页 ——
async function landing(main) {
  const cat = await catalog()
  main.append(h(`<section class="hero">
    <img src="icon.png" alt="Pure">
    <h1>Pure</h1>
    <p>逐段读懂哲学经典。每一段都有手写的动画、公式与评注，<br>还能和全世界的读者一起讨论每一句。</p>
    <div class="ctas">
      <a class="btn gold" href="#/library">📖 在网页里阅读</a>
      <a class="btn" href="#download">📱 安装 iPhone 版</a>
      <a class="btn" href="#/square">💬 讨论广场</a>
    </div></section>`))
  main.append(h(`<div class="features">
    <div class="glass feature"><div class="ic">👑</div><h3>至高动画</h3><p>康德、《论语》、《道德经》逐段配有动画、形式化公式、数学分析与符号读法。</p></div>
    <div class="glass feature"><div class="ic">🌏</div><h3>全球讨论</h3><p>针对每一段发表想法、回复、点赞。基于开放的 Nostr 网络，App 与网页互通。</p></div>
    <div class="glass feature"><div class="ic">📚</div><h3>${cat ? cat.thinkers.reduce((a, t) => a + t.works.length, 0) : '60'}+ 部原典</h3><p>从孔子、老子到康德、尼采、希尔伯特，全部是公有领域的原文与经典译本。</p></div>
    <div class="glass feature"><div class="ic">🔓</div><h3>免费开源</h3><p>没有广告、没有账号、没有服务器。代码与数据都在 GitHub 上公开。</p></div>
  </div>`))
  if (cat) {
    main.append(h(`<h2 class="sec">至高馆</h2>`))
    const shelf = h(`<div class="shelf"></div>`)
    for (const s of cat.supreme) {
      const w = cat.thinkers.flatMap(t => t.works.map(x => ({ ...x, who: t.name }))).find(x => x.id === s.book)
      if (!w) continue
      shelf.append(h(`<a class="glass book" href="#/read/${s.text}"><span class="badge">👑 至高</span>
        <div class="t" style="margin-top:8px">${esc(w.title)}</div><div class="o">${esc(w.who)} · ${esc(w.original)}</div>
        <div class="s">${esc(w.summary)}</div><div class="o" style="margin-top:8px">附 ${esc(s.notes)}</div></a>`))
    }
    main.append(shelf)
  }
  main.append(h(`<h2 class="sec" id="download">安装 iPhone 版</h2>`))
  main.append(h(`<div class="glass download">
    <div>Pure 是免费开源的 iOS 26 App（Liquid Glass 设计），不在 App Store 上架，用侧载工具免费安装：</div>
    <div class="ctas" style="display:flex;gap:10px;flex-wrap:wrap">
      <a class="btn gold" href="altstore://source?url=${encodeURIComponent(SOURCE)}">添加到 AltStore</a>
      <a class="btn" href="sidestore://source?url=${encodeURIComponent(SOURCE)}">添加到 SideStore</a>
      <a class="btn" href="${REPO}/releases/latest">下载 IPA</a>
    </div>
    <ol>
      <li>在 iPhone 上装好 <a href="https://altstore.io">AltStore</a> 或 <a href="https://sidestore.io">SideStore</a>（也可用 TrollStore、Sideloadly）。</li>
      <li>点上面的“添加到 AltStore / SideStore”，以后有新版本会自动提示更新。</li>
      <li>或者下载 IPA，用你习惯的工具自签安装。需要 iOS 26。</li>
    </ol>
    <div class="hint">源地址：<code>${SOURCE}</code></div>
  </div>`))
  main.append(h(`<div class="foot">Pure · <a href="${REPO}">GitHub 开源</a> · 原典均为公有领域文本 · 讨论通过 <a href="https://nostr.com">Nostr</a> 公开网络传播，不经过任何自有服务器</div>`))
}

// —— 书库 ——
async function library(main) {
  const cat = await catalog()
  if (!cat) { main.append(h(`<div class="empty">书目加载失败</div>`)); return }
  const input = h(`<input class="search" placeholder="搜索作者或书名…" aria-label="搜索">`)
  main.append(input)
  const list = h(`<div></div>`); main.append(list)
  const names = { china: '中国', west: '西方', math: '数学' }
  const render = () => {
    const q = input.value.trim().toLowerCase()
    list.innerHTML = ''
    for (const reg of ['china', 'west', 'math']) {
      const ts = cat.thinkers.filter(t => t.region === reg && (!q || (t.name + t.works.map(w => w.title + w.original).join()).toLowerCase().includes(q)))
      if (!ts.length) continue
      const sec = h(`<div class="region"><h3>${names[reg]}</h3></div>`)
      for (const t of ts) {
        const card = h(`<div class="glass thinker"><div class="n">${esc(t.name)}</div><div class="works"></div></div>`)
        for (const w of t.works) {
          const sup = cat.supreme.some(s => s.book === w.id)
          card.querySelector('.works').append(h(`<a class="btn small" href="#/read/${w.texts[0].id}" title="${esc(w.original)}">${sup ? '👑 ' : ''}${esc(w.title)}</a>`))
        }
        sec.append(card)
      }
      list.append(sec)
    }
  }
  input.oninput = render; render()
}

// —— 阅读 ——
async function read(main, textId, jump) {
  main.append(h(`<div class="empty"><span class="spin"></span> 正在载入全文…</div>`))
  const [doc, anims, notes, cat] = await Promise.all([getJSON(`data/texts/${textId}.json`), getJSON(`data/anims/${textId}.json`), getJSON(`data/comments/${textId}.json`), catalog()])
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
  const head = h(`<div class="rhead"><h1>${esc(work?.title || doc.title)}</h1></div>`)
  if (work && work.texts.length > 1) {
    const tabs = h(`<div class="seg"></div>`)
    for (const t of work.texts) tabs.append(h(`<button class="${t.id === textId ? 'on' : ''}" onclick="location.hash='#/read/${t.id}'">${esc(t.label)}</button>`))
    head.append(tabs)
  }
  main.append(head)
  main.append(h(`<div class="hint">${esc(work ? work.who + ' · ' + work.original : '')}${sceneOf.size ? ` · 动画 ${sceneOf.size} 段` : ''} · ${esc(doc.source || '')}</div>`))
  const nav = h(`<div class="secnav"><button class="btn small" data-d="-1">‹</button><select></select><button class="btn small" data-d="1">›</button></div>`)
  const sel = nav.querySelector('select')
  doc.sections.forEach((s, i) => sel.append(new Option(`${s.title}（${s.paragraphs.length}）`, i)))
  main.append(nav)
  const body = h(`<div></div>`); main.append(body)
  const nav2 = nav.cloneNode(true); nav2.querySelector('select').remove(); main.append(nav2)
  store.loadBook(textId)
  let cur = -1
  const counts = new Map()
  const refreshCounts = () => body.querySelectorAll('[data-anchor]').forEach(b => {
    const c = store.count(b.dataset.anchor); b.innerHTML = c ? `💬 <span class="count">${c}</span>` : '💬 讨论'
  })
  store.addEventListener('change', refreshCounts)
  const show = async (si, focus) => {
    cur = Math.max(0, Math.min(doc.sections.length - 1, si)); sel.value = cur
    body.innerHTML = ''
    const lang = doc.lang
    for (let i = starts[cur]; i < starts[cur] + doc.sections[cur].paragraphs.length; i++) {
      const s = sceneOf.get(i)
      const el = h(`<div class="para ${s?.tier === 'supreme' ? 'supreme' : ''}" id="p${i}">
        <div class="ptext ${lang === 'zh' ? '' : 'en'}" lang="${lang}"></div><div class="pactions"></div></div>`)
      el.querySelector('.ptext').textContent = paras[i].text
      const acts = el.querySelector('.pactions')
      if (s && ['core', 'supreme', 'plus'].includes(s.tier || (s.formula ? 'core' : ''))) {
        const b = h(`<button class="btn small ${s.tier === 'supreme' ? 'gold' : ''}">${s.tier === 'supreme' ? '👑 至高' : '✨ 动画'} · ${esc(s.title)}</button>`)
        b.onclick = () => openPlayer(s, paras[i].text, target(i)); acts.append(b)
      } else if (s) {
        const b = h(`<button class="btn small">▶︎ 动画</button>`); b.onclick = () => openPlayer(s, paras[i].text, target(i)); acts.append(b)
      }
      const zhNotes = (notes?.sources || []).map(src => [src.name, src.items?.[String(i)]]).filter(x => x[1])
      if (zhNotes.length) {
        const b = h(`<button class="btn small">📜 注疏</button>`)
        b.onclick = () => {
          const box = el.querySelector('.notes')
          if (box) { box.remove(); return }
          const nb = h(`<div class="notes"></div>`)
          for (const [nm, tx] of zhNotes) { nb.append(h(`<b>${esc(nm)}</b>`)); const d = document.createElement('div'); d.textContent = tx; d.style.whiteSpace = 'pre-wrap'; nb.append(d) }
          el.append(nb)
        }
        acts.append(b)
      }
      const d = h(`<button class="btn small ghost">💬 讨论</button>`)
      anchorOf(textId, paras[i].text).then(a => { d.dataset.anchor = a; refreshCounts() })
      d.onclick = () => openDiscussion(target(i))
      acts.append(d)
      const link = h(`<button class="btn small ghost" title="复制本段链接">🔗</button>`)
      link.onclick = async () => { const fp = await fingerprint(paras[i].text); navigator.clipboard?.writeText(`https://alicelikeeat.github.io/moon-myths/r/${textId}/${fp}`); link.textContent = '✓' }
      acts.append(link)
      body.append(el)
    }
    if (focus != null) { const el = $('#p' + focus); el?.scrollIntoView({ block: 'center' }); el?.classList.add('flash') }
    else window.scrollTo({ top: 0 })
  }
  sel.onchange = () => show(+sel.value)
  for (const b of [...nav.querySelectorAll('[data-d]'), ...nav2.querySelectorAll('[data-d]')]) b.onclick = () => show(cur + +b.dataset.d)
  const j = jump != null ? +jump : null
  if (j != null && paras[j]) show(paras[j].sec, j); else show(0)
}

// —— 动画播放 ——
let player
function openPlayer(scene, text, tgt) {
  const sh = sheet(`<div class="bar"><h2>${scene.tier === 'supreme' ? '👑 ' : ''}${esc(scene.title)}</h2><button class="btn small" data-close>关闭</button></div>
    <canvas class="stage"></canvas>
    <div class="controls"><button class="btn small" data-play>⏸</button><div class="dots"></div><button class="btn small" data-discuss>💬 讨论</button></div>
    ${scene.formula ? `<div class="formula">${esc(scene.formula)}</div>` : ''}
    ${scene.steps ? `<div class="steps">${scene.steps.map((s, i) => `<div data-step="${i}"><span class="k">${i + 1}</span><span><b>${esc(s.part)}</b> — ${esc(s.note)}</span></div>`).join('')}</div>` : ''}
    ${scene.analysis ? `<p class="analysis">${esc(scene.analysis)}</p>` : ''}
    ${scene.symbols ? `<div class="steps">${Object.entries(scene.symbols).map(([k, v]) => `<div><span class="k">${esc(k)}</span><span>${esc(v.split('｜').join(' · '))}</span></div>`).join('')}</div>` : ''}
    <details style="margin-top:10px"><summary class="hint">原文</summary><p class="ptext">${esc(text)}</p></details>`)
  const dots = sh.querySelector('.dots')
  scene.beats.forEach((b, i) => { const d = document.createElement('i'); d.title = b.headline; d.onclick = () => player.seek(i); dots.append(d) })
  player = new AnimPlayer(sh.querySelector('canvas'), scene, {
    onBeat: (b) => {
      dots.querySelectorAll('i').forEach((d, i) => d.classList.toggle('on', i === b))
      const f = scene.beats[b].f
      sh.querySelectorAll('[data-step]').forEach(d => d.style.opacity = f == null || +d.dataset.step === f ? 1 : .45)
    },
  })
  sh.querySelector('[data-play]').onclick = (e) => { player.toggle(); e.target.textContent = player.paused ? '▶︎' : '⏸' }
  sh.querySelector('[data-discuss]').onclick = () => openDiscussion(tgt)
}

// —— 弹层 ——
function sheet(inner) {
  closeSheet()
  const bg = h(`<div class="sheet-bg"><div class="sheet glass">${inner}</div></div>`)
  bg.onclick = e => { if (e.target === bg) closeSheet() }
  bg.querySelector('[data-close]')?.addEventListener('click', closeSheet)
  document.body.append(bg); document.body.style.overflow = 'hidden'
  return bg.querySelector('.sheet')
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
      <div class="menu"><button class="btn small ghost" data-m>⋯</button></div></div>
      <div class="tx"></div>
      <div class="acts"><button data-r>💬 回复</button><button data-l class="${liked ? 'liked' : ''}">${liked ? '♥' : '♡'} ${n || ''}</button></div></div></div>`)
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
  const sh = sheet(`<div class="bar"><h2>讨论</h2><button class="btn small" data-id>👤 身份</button><button class="btn small" data-close>关闭</button></div>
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
  store.loadBook(tgt.textId)
  ta.oninput = () => { ta.style.height = 'auto'; ta.style.height = ta.scrollHeight + 'px' }
  sh.querySelector('[data-send]').onclick = async (ev) => {
    const text = ta.value.trim(); if (!text) return
    // 发布前提示：公开、长期保存、无法保证彻底删除
    if (!localStorage.getItem('pure.nostr.skipWarning') && !(await confirmPublish())) return
    ev.target.disabled = true; ev.target.innerHTML = '<span class="spin"></span>'
    const ok = await store.post(tgt, text, replyTo)
    ev.target.disabled = false; ev.target.textContent = '发布'
    if (ok) { ta.value = ''; ta.style.height = ''; setReply(null) } else alert('没有连上任何中继服务器，请检查网络后重试。内容已保留。')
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
    if (m) el.querySelector('.meta').after(h(`<a class="hint" href="#/r/${m[1]}/${m[2]}" style="text-decoration:none">↪ ${esc(m[1])}</a>`))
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
