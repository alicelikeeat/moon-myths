// 段落动画的网页渲染器：读取与 App 相同的剧本（anims/*.json），在 canvas 上逐拍播放。
// 元素：node / box / bar / ring / text / arrow / particles / seg / circle / poly / ngon

export const PALETTE = {
  light: { gold: [133, 92, 15], silver: [41, 77, 138], violet: [97, 64, 168], primary: [28, 28, 34], dim: [28, 28, 34, 0.4], red: [204, 51, 51], green: [46, 150, 80], blue: [40, 110, 220] },
  dark: { gold: [255, 245, 224], silver: [209, 230, 255], violet: [224, 217, 255], primary: [240, 240, 245], dim: [240, 240, 245, 0.4], red: [255, 99, 99], green: [110, 220, 140], blue: [120, 170, 255] },
}
export const dark = () => matchMedia('(prefers-color-scheme: dark)').matches
export const rgba = (name, a = 1) => {
  const c = (dark() ? PALETTE.dark : PALETTE.light)[name] || (dark() ? PALETTE.dark : PALETTE.light).silver
  return `rgba(${c[0]},${c[1]},${c[2]},${(c[3] ?? 1) * a})`
}
export const lerp = (a, b, k) => a + (b - a) * k
export const smooth = x => x * x * (3 - 2 * x)
export const backOut = x => { const c = 1.70158; return 1 + (c + 1) * Math.pow(x - 1, 3) + c * Math.pow(x - 1, 2) }
export const fract = v => v - Math.floor(v)
export const hash01 = s => fract(Math.sin(s * 12.9898) * 43758.5453)

// 节拍时间线：2D 与 3D 播放器共用。负责每一拍结束时各元素的状态、当前时刻落在哪一拍、播放 / 暂停 / 跳拍。
export class Timeline {
  constructor(scene) {
    this.scene = scene
    this.durs = scene.beats.map(b => b.dur || 6.5)
    this.total = this.durs.reduce((a, b) => a + b, 0)
    this.kinds = Object.fromEntries(scene.elements.map(e => [e.id, e]))
    this.supreme = scene.tier === 'supreme'
    this.core = ['core', 'supreme'].includes(scene.tier)
    // 每一拍结束时各元素的状态
    const cur = {}
    for (const e of scene.elements) {
      cur[e.id] = { x: e.x ?? 0.5, y: e.y ?? 0.5, r: e.r ?? 14, w: e.w ?? 0.3, h: e.h ?? 0.1, color: e.color || 'silver', label: e.label || '', opacity: (e.at || 0) > 0 ? 0 : 1 }
    }
    this.initial = structuredClone(cur)
    this.states = []
    this.actives = []
    scene.beats.forEach((b, i) => {
      for (const e of scene.elements) if ((e.at || 0) === i) cur[e.id].opacity = 1
      for (const [id, p] of Object.entries(b.set || {})) if (cur[id]) Object.assign(cur[id], p)
      for (const id of b.hide || []) if (cur[id]) cur[id].opacity = 0
      this.states.push(structuredClone(cur))
      const a = new Set(b.pulse || [])
      for (const e of scene.elements) if ((e.at || 0) === i && e.kind !== 'arrow' && e.kind !== 'text') a.add(e.id)
      for (const id of Object.keys(b.set || {})) a.add(id)
      this.actives.push(a.size * 3 > scene.elements.length * 2 ? new Set() : a)
    })
    this.t0 = performance.now(); this.paused = false; this.offset = 0; this.lastBeat = -1
  }
  get time() { return this.paused ? this.offset : this.offset + (performance.now() - this.t0) / 1000 }
  toggle() { if (this.paused) { this.t0 = performance.now(); this.paused = false } else { this.offset = this.time; this.paused = true } }
  seek(b) { let t = 0; for (let i = 0; i < b; i++) t += this.durs[i]; this.offset = t + 0.01; this.t0 = performance.now() }
  /** 从别的播放器接过进度（2D ⇄ 3D 切换时用） */
  resumeFrom(other) { this.offset = other.time; this.t0 = performance.now(); this.paused = other.paused }
  stop() { this.dead = true }
  beatAt(t) {
    let x = t % this.total
    for (let i = 0; i < this.durs.length; i++) { if (x < this.durs[i]) return [i, x]; x -= this.durs[i] }
    return [this.durs.length - 1, 0]
  }
}

export class AnimPlayer extends Timeline {
  constructor(canvas, scene, { onBeat } = {}) {
    super(scene)
    this.c = canvas; this.ctx = canvas.getContext('2d'); this.onBeat = onBeat
    this.loop = this.loop.bind(this)
    requestAnimationFrame(this.loop)
  }
  loop() {
    if (this.dead) return
    this.draw(this.time)
    requestAnimationFrame(this.loop)
  }
  draw(t) {
    const { c, ctx, scene } = this
    const dpr = devicePixelRatio || 1
    const W = c.clientWidth, H = c.clientHeight
    if (c.width !== Math.round(W * dpr)) { c.width = Math.round(W * dpr); c.height = Math.round(H * dpr) }
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0)
    ctx.clearRect(0, 0, W, H)
    const [b, p] = this.beatAt(t)
    if (b !== this.lastBeat) { this.lastBeat = b; this.onBeat?.(b) }
    const k = smooth(Math.min(1, p / 0.45))
    const from = b === 0 ? this.initial : this.states[b - 1], to = this.states[b]
    const pulse = new Set(scene.beats[b].pulse || [])
    const actives = this.supreme ? this.actives[b] : new Set()
    const zf = this.supreme && actives.size ? smooth(Math.min(1, p / 0.5)) * (1 - smooth(Math.max(0, (p - this.durs[b] + 1) / 1))) : 0
    const zoom = 1 + 0.08 * zf
    let fx = 0.5, fy = 0.5
    if (actives.size) {
      const pts = [...actives].map(id => to[id]).filter(s => s && s.opacity > 0.05)
      if (pts.length) {
        fx = Math.min(0.68, Math.max(0.32, pts.reduce((a, s) => a + s.x, 0) / pts.length))
        fy = Math.min(0.66, Math.max(0.34, pts.reduce((a, s) => a + s.y, 0) / pts.length))
      }
    }
    const mix = id => {
      const a = from[id], cc = to[id]; if (!a || !cc) return null
      const s = { ...cc }
      for (const key of ['x', 'y', 'r', 'w', 'h', 'opacity']) s[key] = lerp(a[key], cc[key], k)
      s.color = k < 0.5 ? a.color : cc.color
      s.label = k < 0.5 && a.opacity > 0 ? a.label : cc.label
      if (pulse.has(id)) s.r *= 1 + 0.09 * Math.sin(t * 3.2)
      if (this.supreme) {
        if (a.opacity < 0.05 && cc.opacity > 0.9) s.r *= 0.35 + 0.65 * backOut(k)
        if (zf > 0 && !actives.has(id) && this.kinds[id]?.kind !== 'arrow') s.opacity *= 1 - 0.35 * zf
        s.x = fx + (s.x - fx) * zoom; s.y = fy + (s.y - fy) * zoom; s.r *= zoom; s.w *= zoom; s.h *= zoom
      }
      return s
    }
    // 背景：缓慢漂浮的金色微粒
    if (this.core) for (let i = 0; i < 22; i++) {
      const x = fract(hash01(i) + t * 0.004 * (1 + hash01(i + 5))) * W
      const y = fract(hash01(i + 11) - t * 0.006 * (1 + hash01(i + 2))) * H
      this.blob(x, y, 1.2 + hash01(i + 7) * 1.6, rgba('gold', 0.12 + 0.08 * Math.sin(t + i)))
    }
    const order = scene.elements.map(e => e.id)
    // 先画连线类
    for (const id of order) {
      const e = this.kinds[id], s = mix(id); if (!s || s.opacity <= 0.02) continue
      if (e.kind === 'arrow' || e.kind === 'seg') {
        const A = mix(e.from), C = mix(e.to); if (!A || !C) continue
        this.arrow(A, C, this.kinds[e.from]?.kind, this.kinds[e.to]?.kind, s, e, W, H, t, e.kind === 'arrow')
      } else if (e.kind === 'circle') {
        const A = mix(e.from), C = mix(e.to); if (!A || !C) continue
        const ax = A.x * W, ay = A.y * H, rad = Math.hypot(C.x * W - ax, C.y * H - ay), a0 = Math.atan2(C.y * H - ay, C.x * W - ax)
        ctx.beginPath(); ctx.arc(ax, ay, rad, a0, a0 + 2 * Math.PI * s.opacity)
        ctx.strokeStyle = rgba(s.color, 0.75); ctx.lineWidth = 1.6; ctx.setLineDash(e.dash ? [6, 5] : []); ctx.stroke(); ctx.setLineDash([])
      } else if (e.kind === 'poly' || e.kind === 'ngon') {
        let pts
        if (e.kind === 'poly') pts = (e.pts || []).map(mix).filter(Boolean).map(q => [q.x * W, q.y * H])
        else { const n = Math.max(3, e.n || 6), rad = s.r; pts = [...Array(n)].map((_, i) => { const a = -Math.PI / 2 + 2 * Math.PI * i / n; return [s.x * W + Math.cos(a) * rad, s.y * H + Math.sin(a) * rad] }) }
        if (pts.length < 3) continue
        ctx.beginPath(); pts.forEach(([x, y], i) => i ? ctx.lineTo(x, y) : ctx.moveTo(x, y)); ctx.closePath()
        ctx.fillStyle = rgba(s.color, (0.2 + (pulse.has(id) ? 0.12 : 0)) * s.opacity); ctx.fill()
        ctx.strokeStyle = rgba(s.color, 0.75 * s.opacity); ctx.lineWidth = 1.4; ctx.stroke()
        if (s.label) { const mx = pts.reduce((a, q) => a + q[0], 0) / pts.length, my = pts.reduce((a, q) => a + q[1], 0) / pts.length; this.label(s.label, mx, my, rgba('primary', 0.9 * s.opacity), e.size || 13) }
      } else if (e.kind === 'particles') {
        for (let i = 0; i < (e.n || 30); i++) {
          const ang = i * 2.399 + t * 0.35, rad = s.r * (0.25 + 0.75 * fract(i * 0.618 + t * 0.05))
          this.blob(s.x * W + Math.cos(ang) * rad, s.y * H + Math.sin(ang) * rad * 0.8, 2.4, rgba(s.color, 0.75 * s.opacity))
        }
        if (s.label) this.label(s.label, s.x * W, s.y * H + s.r + 14, rgba('dim', s.opacity), 11)
      }
    }
    // 再画节点与文字
    for (const id of order) {
      const e = this.kinds[id], s = mix(id); if (!s || s.opacity <= 0.02) continue
      const x = s.x * W, y = s.y * H
      if (this.core && pulse.has(id) && ['node', 'box', 'ring', 'bar'].includes(e.kind)) {
        for (let j = 0; j < 2; j++) {
          const f = fract(t * 0.45 + j * 0.5), base = e.kind === 'box' ? Math.max(s.w * W, s.h * H) / 2 : s.r
          ctx.beginPath(); ctx.arc(x, y, base * (1.1 + f * 0.9), 0, 7); ctx.strokeStyle = rgba(s.color, 0.45 * (1 - f) * s.opacity); ctx.lineWidth = 1.5; ctx.stroke()
        }
      }
      if (e.kind === 'node') {
        if (s.r >= 1) this.sphere(x, y, s.r, s.color, s.opacity)
        if (s.label) this.label(s.label, x, y + s.r + 15, rgba('primary', 0.85 * s.opacity), e.size || 12, this.supreme)
      } else if (e.kind === 'box') {
        const bw = s.w * W, bh = s.h * H
        this.glassRect(x - bw / 2, y - bh / 2, bw, bh, s.color, s.opacity)
        if (s.label) this.label(s.label, x, y, rgba('primary', s.opacity), e.size || 13)
      } else if (e.kind === 'bar') {
        const bw = s.w * W, bh = Math.max(1, s.h * H)
        this.glassRect(x - bw / 2, y - bh, bw, bh, s.color, s.opacity)
        if (s.label) this.label(s.label, x, y + 15, rgba('primary', 0.8 * s.opacity), e.size || 11)
      } else if (e.kind === 'ring') {
        ctx.beginPath(); ctx.arc(x, y, s.r, 0, 7); ctx.strokeStyle = rgba(s.color, s.opacity); ctx.lineWidth = 1.6; ctx.setLineDash(e.dash ? [5, 5] : []); ctx.stroke(); ctx.setLineDash([])
        if (s.label) this.label(s.label, x, y - s.r - 12, rgba(s.color, s.opacity), e.size || 12)
      } else if (e.kind === 'text') {
        this.label(s.label, x, y, rgba(s.color === 'silver' ? 'primary' : s.color, s.opacity), e.size || 13, false, true)
      }
    }
    // 标题与题注
    this.headline(scene.beats[b].headline, W, p)
    if (scene.caption) this.label(scene.caption, W / 2, H - 22, rgba('gold', 0.95), 14, false, true)
  }
  blob(x, y, r, col) { const { ctx } = this; ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fillStyle = col; ctx.fill() }
  sphere(x, y, r, color, o) {
    const { ctx } = this
    const g = ctx.createRadialGradient(x - r * 0.35, y - r * 0.4, r * 0.1, x, y, r)
    g.addColorStop(0, `rgba(255,255,255,${0.95 * o})`); g.addColorStop(0.35, rgba(color, 0.55 * o)); g.addColorStop(1, rgba(color, 0.95 * o))
    ctx.save(); ctx.shadowColor = rgba(color, 0.35 * o); ctx.shadowBlur = r * 0.9; ctx.shadowOffsetY = r * 0.25
    ctx.beginPath(); ctx.arc(x, y, r, 0, 7); ctx.fillStyle = g; ctx.fill(); ctx.restore()
    ctx.beginPath(); ctx.ellipse(x - r * 0.3, y - r * 0.45, r * 0.38, r * 0.2, -0.5, 0, 7); ctx.fillStyle = `rgba(255,255,255,${0.55 * o})`; ctx.fill()
  }
  glassRect(x, y, w, h, color, o) {
    const { ctx } = this, r = Math.min(10, w / 2, h / 2)
    ctx.beginPath(); ctx.roundRect(x, y, w, h, r)
    const g = ctx.createLinearGradient(x, y, x, y + h)
    g.addColorStop(0, rgba(color, 0.32 * o)); g.addColorStop(1, rgba(color, 0.12 * o))
    ctx.fillStyle = g; ctx.fill(); ctx.strokeStyle = rgba(color, 0.7 * o); ctx.lineWidth = 1.2; ctx.stroke()
  }
  label(s, x, y, col, size = 12, capsule = false, serif = false) {
    const { ctx } = this
    ctx.font = `${serif ? '600' : '500'} ${size}px ${serif ? 'var(--serif-font), serif' : 'system-ui, -apple-system, sans-serif'}`
    ctx.font = `${serif ? '600 ' : '500 '}${size}px ${serif ? '"Songti SC","Noto Serif SC","Source Han Serif SC",Georgia,serif' : 'system-ui,-apple-system,"PingFang SC",sans-serif'}`
    ctx.textAlign = 'center'; ctx.textBaseline = 'middle'
    if (capsule) {
      const w = ctx.measureText(s).width + 18, h = size + 10
      ctx.beginPath(); ctx.roundRect(x - w / 2, y - h / 2, w, h, h / 2)
      ctx.fillStyle = dark() ? 'rgba(40,42,50,0.72)' : 'rgba(255,255,255,0.78)'; ctx.fill()
      ctx.strokeStyle = dark() ? 'rgba(255,255,255,0.12)' : 'rgba(0,0,0,0.06)'; ctx.lineWidth = 1; ctx.stroke()
    }
    ctx.fillStyle = col; ctx.fillText(s, x, y)
  }
  headline(s, W, p) {
    const { ctx } = this
    let fs = 16
    const font = f => `600 ${f}px "Songti SC","Noto Serif SC","Source Han Serif SC",Georgia,serif`
    ctx.font = font(fs); while (fs > 11 && ctx.measureText(s).width > W - 40) { fs -= 0.5; ctx.font = font(fs) }
    ctx.globalAlpha = Math.min(1, p / 0.35)
    this.label(s, W / 2, 34, rgba('primary', 0.9), fs, false, true)
    ctx.globalAlpha = 1
  }
  arrow(A, C, ka, kc, s, e, W, H, t, head) {
    const { ctx } = this
    const ax = A.x * W, ay = A.y * H, cx = C.x * W, cy = C.y * H, dx = cx - ax, dy = cy - ay, len = Math.hypot(dx, dy)
    if (len < 1) return
    const ux = dx / len, uy = dy / len
    const ext = (st, kd, ddx, ddy) => kd === 'box' ? Math.min(Math.abs(ddx) > 0.001 ? st.w * W / 2 / Math.abs(ddx / Math.hypot(ddx, ddy)) : 1e9, Math.abs(ddy) > 0.001 ? st.h * H / 2 / Math.abs(ddy / Math.hypot(ddx, ddy)) : 1e9) + 4 : kd === 'text' ? 16 : kd === 'ring' ? st.r + 4 : st.r + 5
    const s0 = head ? ext(A, ka, dx, dy) : 0, s1 = head ? ext(C, kc, -dx, -dy) : 0
    const x0 = ax + ux * s0, y0 = ay + uy * s0, full = Math.max(0, len - s0 - s1), grow = s.opacity
    const x1 = x0 + ux * full * grow, y1 = y0 + uy * full * grow
    const col = rgba(s.color, 0.85 * Math.min(1, A.opacity + (head ? 0 : 0.3), C.opacity + (head ? 0 : 0.3)))
    ctx.beginPath(); ctx.moveTo(x0, y0); ctx.lineTo(x1, y1); ctx.strokeStyle = col; ctx.lineWidth = e.size || 2; ctx.lineCap = 'round'
    ctx.setLineDash(e.dash ? [5, 4] : []); ctx.stroke(); ctx.setLineDash([])
    if (this.core && grow > 0.9 && full > 30) for (let j = 0; j < 3; j++) { const f = fract(t * 0.35 + j / 3); this.blob(x0 + ux * full * f, y0 + uy * full * f, 2.6, rgba(s.color, Math.sin(f * Math.PI) * 0.8)) }
    if (this.supreme && grow > 0.02 && grow < 0.97) { this.blob(x1, y1, 5, rgba('gold', 0.25)); this.blob(x1, y1, 2.4, rgba('gold', 0.9)) }
    if (head && grow > 0.9) {
      const hx = -ux * 9, hy = -uy * 9
      ctx.beginPath(); ctx.moveTo(x1 + hx * 0.87 - hy * 0.5, y1 + hy * 0.87 + hx * 0.5); ctx.lineTo(x1, y1); ctx.lineTo(x1 + hx * 0.87 + hy * 0.5, y1 + hy * 0.87 - hx * 0.5); ctx.stroke()
    }
    if (s.label && grow > 0.6) this.label(s.label, (x0 + x1) / 2 - uy * 14, (y0 + y1) / 2 + ux * 14, col, e.size || 11)
  }
}
