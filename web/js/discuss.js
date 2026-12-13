// 全球讨论（网页版）：与 App 用同一套 Nostr 约定，两边的评论互通。
// 评论 = NIP-22 kind 1111，挂在 https://alicelikeeat.github.io/moon-myths/r/<文本id>/<段落指纹>
import { finalizeEvent, generateSecretKey, getPublicKey, verifyEvent, SimplePool, nip19 } from './vendor/nostr-tools.js'

export const RELAYS = ['wss://relay.damus.io', 'wss://nos.lol', 'wss://relay.primal.net', 'wss://nostr.mom']
export const SITE = 'https://alicelikeeat.github.io/moon-myths'
const pool = new SimplePool()

// 与 App 一致：去掉全部空白（Zs、制表符与换行）后取 SHA-256 前 16 位
export async function fingerprint(text) {
  const s = text.replace(/[\t\n\v\f\r\u0085\u2028\u2029\p{Zs}]/gu, '')
  const d = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(s))
  return [...new Uint8Array(d)].map(b => b.toString(16).padStart(2, '0')).join('').slice(0, 16)
}
export const anchorOf = async (textId, text) => `${SITE}/r/${textId}/${await fingerprint(text)}`

// —— 身份：私钥存在本浏览器 ——
const hex = b => [...b].map(x => x.toString(16).padStart(2, '0')).join('')
const unhex = h => new Uint8Array(h.match(/../g).map(x => parseInt(x, 16)))
export const identity = {
  get secret() {
    let h = localStorage.getItem('pure.nostr.sk')
    if (!h) { h = hex(generateSecretKey()); localStorage.setItem('pure.nostr.sk', h) }
    return unhex(h)
  },
  get pubkey() { return getPublicKey(this.secret) },
  get npub() { return nip19.npubEncode(this.pubkey) },
  get nsec() { return nip19.nsecEncode(this.secret) },
  get name() { return localStorage.getItem('pure.nostr.name') || '' },
  set name(v) { localStorage.setItem('pure.nostr.name', v.trim()); localStorage.removeItem('pure.nostr.profileSent') },
  importKey(s) {
    try {
      s = s.trim()
      const sk = s.startsWith('nsec') ? nip19.decode(s).data : unhex(s)
      if (sk.length !== 32) return false
      getPublicKey(sk); localStorage.setItem('pure.nostr.sk', hex(sk)); return true
    } catch { return false }
  },
}

const set = k => new Set(JSON.parse(localStorage.getItem(k) || '[]'))
const save = (k, s) => localStorage.setItem(k, JSON.stringify([...s]))

class Store extends EventTarget {
  byAnchor = new Map(); likes = new Map(); names = new Map(); deleted = new Set()
  fetchedAt = new Map(); inflight = new Map(); loading = new Set()
  blocked = set('pure.nostr.blocked'); hidden = set('pure.nostr.hidden')
  changed() { this.dispatchEvent(new Event('change')) }
  visible = e => !this.deleted.has(e.id) && !this.blocked.has(e.pubkey) && !this.hidden.has(e.id)
  comments(a) { return (this.byAnchor.get(a) || []).filter(this.visible) }
  count(a) { return this.comments(a).length }
  name(pk) {
    if (pk === identity.pubkey && identity.name) return identity.name
    return this.names.get(pk) || `读者 ${pk.slice(0, 4)}`
  }
  // 第一次取全部；之后只取上次之后的新评论，再刷新整本书的点赞与撤回。
  // 30 秒内重复调用跳过；force（打开讨论页、回到这个标签页）总是去取
  async loadBook(textId, force = false) {
    if (this.inflight.has(textId)) { await this.inflight.get(textId); if (!force) return }
    const now = Math.floor(Date.now() / 1000), last = this.fetchedAt.get(textId)
    if (!force && last && now - last < 30) return
    const job = this.fetch(textId, now)
    this.inflight.set(textId, job); this.loading.add(textId); this.changed()
    try { await job } finally {
      if (this.inflight.get(textId) === job) { this.inflight.delete(textId); this.loading.delete(textId) }
      this.changed()
    }
  }
  async fetch(textId, now) {
    const last = this.fetchedAt.get(textId)
    const filter = { kinds: [1111], '#t': [`pure-${textId}`], limit: last ? 500 : 2000 }
    if (last) filter.since = last - 600            // 留出时钟误差
    const evs = await pool.querySync(RELAYS, filter, { maxWait: 5000 })
    for (const e of evs) this.add(e)
    // 一个中继都没连上时 querySync 也会返回空数组，所以只在拿到东西或已经取过时才记下时间
    if (evs.length || last) this.fetchedAt.set(textId, Math.max(last || 0, now))
    await this.extras(this.idsOf(textId), evs)
  }
  idsOf(textId) {
    const p = `${SITE}/r/${textId}/`
    return [...this.byAnchor].filter(([a]) => a.startsWith(p)).flatMap(([, l]) => l.map(e => e.id))
  }
  // 讨论打开期间保持连接，别处（App、别的浏览器）新发的评论马上出现；返回关闭函数
  watch(textId) {
    const sub = pool.subscribe(RELAYS, { kinds: [1111], '#t': [`pure-${textId}`], since: Math.floor(Date.now() / 1000) - 60 }, {
      onevent: (e) => {
        if (!this.add(e)) return
        this.changed()
        if (!this.names.has(e.pubkey)) this.extras([], [e]).then(() => this.changed())
      },
    })
    return () => sub.close()
  }
  // 返回是否是新收进的评论
  add(e) {
    if (e.kind !== 1111) return false
    // 只收 Pure 自己的讨论：标签 #pure 是个常见词，别的应用的帖子也会带上
    const a = e.tags.find(t => t[0] === 'I')?.[1]; if (!a || !a.startsWith(`${SITE}/r/`)) return false
    const list = this.byAnchor.get(a) || []
    if (list.some(x => x.id === e.id) || !verifyEvent(e)) return false
    list.push(e); this.byAnchor.set(a, list)
    return true
  }
  // 点赞与撤回（ids 这些评论的）、作者昵称（evs 里新出现的作者）
  async extras(ids, evs = []) {
    if (!ids.length && !evs.length) return
    const author = new Map([...this.byAnchor.values()].flat().map(e => [e.id, e.pubkey]))
    for (let i = 0; i < ids.length; i += 200) {
      const r = await pool.querySync(RELAYS, { kinds: [5, 7], '#e': ids.slice(i, i + 200), limit: 5000 }, { maxWait: 4000 })
      for (const e of r) for (const t of e.tags.filter(t => t[0] === 'e')) {
        if (e.kind === 7 && e.content !== '-') { const s = this.likes.get(t[1]) || new Set(); s.add(e.pubkey); this.likes.set(t[1], s) }
        if (e.kind === 5 && author.get(t[1]) === e.pubkey) this.deleted.add(t[1])
      }
    }
    const need = [...new Set(evs.map(e => e.pubkey))].filter(p => !this.names.has(p)).slice(0, 300)
    if (need.length) {
      const ps = await pool.querySync(RELAYS, { kinds: [0], authors: need }, { maxWait: 4000 })
      for (const p of ps.sort((a, b) => a.created_at - b.created_at)) {
        try { const o = JSON.parse(p.content); this.names.set(p.pubkey, o.display_name || o.name || '') } catch {}
      }
    }
  }
  async publish(kind, tags, content) {
    const ev = finalizeEvent({ kind, tags, content, created_at: Math.floor(Date.now() / 1000) }, identity.secret)
    const res = await Promise.allSettled(pool.publish(RELAYS, ev))
    return res.some(r => r.status === 'fulfilled') ? ev : null
  }
  async post(target, text, parent) {
    const tags = [['I', target.anchor], ['K', 'web']]
    if (parent) tags.push(['e', parent.id, RELAYS[0], parent.pubkey], ['k', '1111'], ['p', parent.pubkey])
    else tags.push(['i', target.anchor], ['k', 'web'])
    tags.push(['t', 'pure'], ['t', `pure-${target.textId}`], ['client', 'Pure Web'])
    const ev = await this.publish(1111, tags, text)
    if (!ev) return false
    this.add(ev); await this.profile(); this.changed(); return true
  }
  async like(e) {
    const s = this.likes.get(e.id) || new Set(); if (s.has(identity.pubkey)) return
    s.add(identity.pubkey); this.likes.set(e.id, s); this.changed()
    await this.publish(7, [['e', e.id], ['p', e.pubkey], ['k', '1111']], '+')
  }
  async remove(e) {
    if (e.pubkey !== identity.pubkey) return
    this.deleted.add(e.id); this.changed()
    await this.publish(5, [['e', e.id], ['k', '1111']], '撤回')
  }
  async report(e, reason) {
    this.hide(e)
    await this.publish(1984, [['e', e.id, reason], ['p', e.pubkey]], '')
  }
  hide(e) { this.hidden.add(e.id); save('pure.nostr.hidden', this.hidden); this.changed() }
  block(pk) { this.blocked.add(pk); save('pure.nostr.blocked', this.blocked); this.changed() }
  unblock(pk) { this.blocked.delete(pk); save('pure.nostr.blocked', this.blocked); this.changed() }
  async profile() {
    if (!identity.name || localStorage.getItem('pure.nostr.profileSent')) return
    if (await this.publish(0, [], JSON.stringify({ name: identity.name, about: '在 Pure 里读哲学' }))) localStorage.setItem('pure.nostr.profileSent', '1')
  }
  // 广场：全世界在 Pure 上最新的讨论
  async latest(limit = 80) {
    const evs = await pool.querySync(RELAYS, { kinds: [1111], '#t': ['pure'], limit }, { maxWait: 5000 })
    for (const e of evs) this.add(e)
    await this.extras(evs.map(e => e.id), evs); this.changed()
    const ours = e => e.kind === 1111 && (e.tags.find(t => t[0] === 'I')?.[1] || '').startsWith(`${SITE}/r/`)
    return evs.filter(e => ours(e) && verifyEvent(e) && this.visible(e)).sort((a, b) => b.created_at - a.created_at)
  }
}
export const store = new Store()
