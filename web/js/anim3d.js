// 段落动画的 3D 渲染器（网页版）。读取与 2D 相同的剧本（anims/*.json），把每个元素放进真正的三维空间：
// 节点是有高光和反射的球体，方框是带厚度的玻璃板，箭头是会生长的光管，圆环是悬浮的环带，微粒在体积里环绕。
// 镜头每一拍换一个机位；至高段落会把镜头推向这一拍的主角。拖动旋转、双指缩放、双击复位。
// 节拍、元素状态与 2D 完全一致（共用 Timeline），所以两种模式可以随时互相切换而不丢进度。

import * as T from './vendor/three-lite.js'
import { Timeline, dark, rgba, lerp, smooth, backOut, fract, hash01 } from './anim.js'

/** 浏览器能否创建 WebGL（不能就留在 2D） */
export function webglOK() {
  try { const c = document.createElement('canvas'); return !!(c.getContext('webgl2') || c.getContext('webgl')) } catch { return false }
}

const S = 10                       // 舞台高度（世界单位）；宽度按画布比例
const FOV = 36
const reduced = () => matchMedia('(prefers-reduced-motion: reduce)').matches

// 材质颜色：比 2D 的线条色更亮、更饱和，在光照下才不发灰
const MAT = {
  light: { gold: '#c99a3f', silver: '#7f9fd0', violet: '#8e78d8', primary: '#4a4d5a', dim: '#9a9cab', red: '#e05858', green: '#3fae6a', blue: '#4a86e8' },
  dark: { gold: '#f0cf8a', silver: '#b9d2f5', violet: '#b9a8f2', primary: '#d8dae3', dim: '#8d8fa0', red: '#ff7a7a', green: '#7ee0a0', blue: '#8ab8ff' },
}
const colorCache = new Map()
function matColor(name) {
  const key = (dark() ? 'd' : 'l') + name
  let c = colorCache.get(key)
  if (!c) { const pal = dark() ? MAT.dark : MAT.light; c = new T.Color(pal[name] || pal.silver); colorCache.set(key, c) }
  return c
}

// 纵深：按颜色分层（金色＝先天的、主体一侧，靠前；紫色退后），再加一点稳定的错落，让转动时有视差
const ZC = { gold: 1.4, red: 0.7, green: 0.7, silver: 0, blue: -0.55, violet: -1.1, dim: -0.7, primary: 0.15 }

// —— 小工具 ——
function radialTexture(stops) {
  const c = document.createElement('canvas'); c.width = c.height = 128
  const g = c.getContext('2d'), gr = g.createRadialGradient(64, 64, 0, 64, 64, 64)
  for (const [o, col] of stops) gr.addColorStop(o, col)
  g.fillStyle = gr; g.fillRect(0, 0, 128, 128)
  const t = new T.CanvasTexture(c); t.colorSpace = T.SRGBColorSpace; return t
}

function roundedRect(w, h, r) {
  const s = new T.Shape(), x = -w / 2, y = -h / 2
  r = Math.max(0.001, Math.min(r, w / 2, h / 2))
  s.moveTo(x + r, y); s.lineTo(x + w - r, y); s.quadraticCurveTo(x + w, y, x + w, y + r)
  s.lineTo(x + w, y + h - r); s.quadraticCurveTo(x + w, y + h, x + w - r, y + h)
  s.lineTo(x + r, y + h); s.quadraticCurveTo(x, y + h, x, y + h - r)
  s.lineTo(x, y + r); s.quadraticCurveTo(x, y, x + r, y)
  return s
}

/** 一个小房间的反射环境：几块亮板，让玻璃和金属有真实的高光 */
function makeEnv(renderer) {
  const pm = new T.PMREMGenerator(renderer), sc = new T.Scene(), trash = []
  const box = (w, h, d, color, x = 0, y = 0, z = 0, side) => {
    const g = new T.BoxGeometry(w, h, d), m = new T.MeshBasicMaterial({ color, side, toneMapped: false })
    const o = new T.Mesh(g, m); o.position.set(x, y, z); sc.add(o); trash.push(g, m)
  }
  box(12, 12, 12, new T.Color(0.32, 0.33, 0.37), 0, 0, 0, T.BackSide)
  box(0.2, 4, 7, new T.Color(7, 7, 7), -5.8, 2.5, 0)              // 左侧主灯板
  box(7, 0.2, 7, new T.Color(2.6, 2.6, 2.8), 0, 5.8, 0)             // 顶光
  box(0.2, 2.5, 4, new T.Color(3.2, 3.6, 4.4), 5.8, 0.5, 2)         // 右侧冷色补光
  box(6, 0.2, 4, new T.Color(2.4, 1.8, 0.9), 0, -5.8, 1)            // 地面暖色反光
  const rt = pm.fromScene(sc, 0.035)
  pm.dispose(); trash.forEach(x => x.dispose())
  return rt
}

// —— 文字：画在小画布上，做成始终面向镜头的贴片 ——
class Label {
  constructor(group) {
    this.mat = new T.SpriteMaterial({ transparent: true, depthTest: false, depthWrite: false })
    this.sprite = new T.Sprite(this.mat); this.sprite.renderOrder = 20; this.sprite.visible = false
    group.add(this.sprite); this.key = ''; this.w = 0; this.h = 0
  }
  set(text, css, size, { capsule = false, serif = false } = {}) {
    const key = `${text}|${css}|${size}|${capsule}|${serif}|${dark()}`
    if (key === this.key) return
    this.key = key
    this.mat.map?.dispose(); this.mat.map = null
    if (!text) return
    const q = Math.min(3, (devicePixelRatio || 1) * 1.5), fs = size * q
    const font = `${serif ? '600' : '500'} ${fs}px ${serif ? '"Songti SC","Noto Serif SC","Source Han Serif SC","Noto Serif CJK SC",Georgia,serif' : 'system-ui,-apple-system,"PingFang SC","Noto Sans SC",sans-serif'}`
    const c = document.createElement('canvas'), g = c.getContext('2d')
    g.font = font
    const tw = Math.ceil(g.measureText(text).width), padX = capsule ? 9 * q : 3 * q, padY = capsule ? 5 * q : 3 * q
    c.width = tw + padX * 2 + 4; c.height = Math.ceil(fs * 1.25 + padY * 2 + 4)
    g.font = font; g.textAlign = 'center'; g.textBaseline = 'middle'
    if (capsule) {
      g.beginPath(); g.roundRect(2, 2, c.width - 4, c.height - 4, (c.height - 4) / 2)
      g.fillStyle = dark() ? 'rgba(40,42,50,0.78)' : 'rgba(255,255,255,0.84)'; g.fill()
      g.strokeStyle = dark() ? 'rgba(255,255,255,0.14)' : 'rgba(0,0,0,0.07)'; g.lineWidth = q; g.stroke()
    } else {
      // 细描边，让文字压在物体上时也清楚
      g.lineWidth = 3 * q; g.lineJoin = 'round'; g.strokeStyle = dark() ? 'rgba(10,11,16,0.55)' : 'rgba(255,255,255,0.7)'
      g.strokeText(text, c.width / 2, c.height / 2 + q * 0.5)
    }
    g.fillStyle = css; g.fillText(text, c.width / 2, c.height / 2 + q * 0.5)
    const tex = new T.CanvasTexture(c); tex.colorSpace = T.SRGBColorSpace; tex.anisotropy = 4
    this.mat.map = tex; this.mat.needsUpdate = true
    this.w = c.width / q; this.h = c.height / q
  }
  place(x, y, z, unit, opacity) {
    const sp = this.sprite
    sp.visible = !!this.mat.map && opacity > 0.02
    if (!sp.visible) return
    sp.position.set(x, y, z); sp.scale.set(this.w * unit, this.h * unit, 1); this.mat.opacity = Math.min(1, opacity)
  }
  dispose() { this.mat.map?.dispose(); this.mat.dispose() }
}

export class AnimPlayer3D extends Timeline {
  constructor(wrap, scene, { onBeat, onFail } = {}) {
    super(scene)
    this.is3D = true
    this.onBeat = onBeat; this.onFail = onFail
    this.wrap = wrap
    this.flat = wrap.querySelector('canvas.stage:not(.stage3d)')
    const c = this.c = document.createElement('canvas')
    c.className = 'stage stage3d'; c.setAttribute('aria-label', '3D 动画演示，可拖动旋转')
    const R = this.renderer = new T.WebGLRenderer({ canvas: c, antialias: true, alpha: true, powerPreference: 'high-performance' })
    this.pr = Math.min(2, devicePixelRatio || 1)
    R.setPixelRatio(this.pr)
    R.outputColorSpace = T.SRGBColorSpace
    R.toneMapping = T.ACESFilmicToneMapping; R.toneMappingExposure = dark() ? 1.05 : 1.0
    R.shadowMap.enabled = true; R.shadowMap.type = T.PCFSoftShadowMap
    if (this.flat) this.flat.style.display = 'none'
    wrap.prepend(c)
    // 标题、题注、操作提示：用页面文字盖在画布上，清晰且可选中
    this.hl = Object.assign(document.createElement('div'), { className: 's3d-headline' })
    this.cap = Object.assign(document.createElement('div'), { className: 's3d-caption' })
    this.tip = Object.assign(document.createElement('div'), { className: 's3d-tip', textContent: matchMedia('(hover: none)').matches ? '左右拖动转动视角 · 双指缩放 · 轻点两下复位' : '拖动旋转 · 按住 Ctrl 滚动缩放 · 双击复位' })
    wrap.append(this.hl, this.cap, this.tip)
    if (scene.caption) this.cap.textContent = scene.caption
    setTimeout(() => this.tip.classList.add('gone'), 3800)

    this.trash = []
    this.build()
    this.bindInput()
    c.addEventListener('webglcontextlost', e => { e.preventDefault(); if (!this.dead) { this.stop(); this.onFail?.() } })

    this.view = { yaw: 0, pitch: 0, zoom: 1, vy: 0, vp: 0 }
    this.frames = []; this.quality = 2
    this.loop = this.loop.bind(this)
    requestAnimationFrame(this.loop)
  }

  // —— 搭建场景 ——
  build() {
    const sc = this.sc = new T.Scene()
    this.cam = new T.PerspectiveCamera(FOV, 1, 0.5, 200)
    this.envRT = makeEnv(this.renderer); sc.environment = this.envRT.texture
    sc.add(new T.HemisphereLight(0xffffff, dark() ? 0x302818 : 0xf2e6cc, dark() ? 0.55 : 0.8))
    const key = this.key = new T.DirectionalLight(0xffffff, dark() ? 2.0 : 2.3)
    key.position.set(-3.5, 6, 14); key.castShadow = true
    key.shadow.mapSize.set(1024, 1024); key.shadow.radius = 10; key.shadow.bias = -0.0008
    Object.assign(key.shadow.camera, { left: -11, right: 11, top: 9, bottom: -9, near: 1, far: 40 })
    sc.add(key)
    const rim = new T.DirectionalLight(dark() ? 0x9fb8ff : 0xbfd0ff, 0.9); rim.position.set(7, -2, -8); sc.add(rim)
    // 接影子的背幕：看不见，只留下柔和的影子，交代前后关系
    this.catcher = new T.Mesh(new T.PlaneGeometry(60, 40), new T.ShadowMaterial({ opacity: dark() ? 0.28 : 0.07 }))
    this.catcher.position.z = -2.2; this.catcher.receiveShadow = true; sc.add(this.catcher)
    this.trash.push(this.catcher.geometry, this.catcher.material)

    // 共用的几何体与贴图
    this.geo = {
      sphere: new T.SphereGeometry(1, 48, 32), small: new T.SphereGeometry(1, 12, 8),
      torus: new T.TorusGeometry(1, 0.022, 12, 120), pulse: new T.TorusGeometry(1, 0.012, 8, 96),
      disc: new T.CircleGeometry(1, 72), cyl: new T.CylinderGeometry(1, 1, 1, 14, 1, false), cone: new T.ConeGeometry(1, 1, 18),
    }
    this.geo.cyl.translate(0, 0.5, 0); this.geo.cone.translate(0, -0.5, 0)
    const circle = new T.BufferGeometry().setFromPoints([...Array(97)].map((_, i) => new T.Vector3(Math.cos(i / 96 * 2 * Math.PI), Math.sin(i / 96 * 2 * Math.PI), 0)))
    this.geo.circle = circle
    this.tex = {
      halo: radialTexture([[0, 'rgba(255,255,255,0.9)'], [0.25, 'rgba(255,255,255,0.35)'], [1, 'rgba(255,255,255,0)']]),
      dot: radialTexture([[0, 'rgba(255,255,255,1)'], [0.45, 'rgba(255,255,255,0.8)'], [1, 'rgba(255,255,255,0)']]),
    }
    this.trash.push(...Object.values(this.geo), ...Object.values(this.tex))

    this.root = new T.Group(); sc.add(this.root)
    this.objs = {}
    this.scene.elements.forEach((e, i) => { this.objs[e.id] = this.make(e, i) })
    this.atmosphere()
  }

  mat(kind, opts = {}) {
    const m = kind === 'basic' ? new T.MeshBasicMaterial({ transparent: true, depthWrite: false, ...opts })
      : kind === 'standard' ? new T.MeshStandardMaterial({ transparent: true, roughness: 0.3, metalness: 0.2, ...opts })
        : new T.MeshPhysicalMaterial({ transparent: true, roughness: 0.12, metalness: 0.05, clearcoat: 1, clearcoatRoughness: 0.06, ...opts })
    this.trash.push(m); return m
  }

  make(e, i) {
    const g = new T.Group(); this.root.add(g)
    const o = { e, g, z: (ZC[e.color || 'silver'] ?? 0) + (hash01(i + 1.7) - 0.5) * 1.4, seed: i, label: new Label(g) }
    if (e.kind === 'text') o.z = 0.55 + (hash01(i + 3.1) - 0.5) * 0.4
    if (e.kind === 'box' || e.kind === 'bar') o.z *= 0.6
    const k = e.kind
    if (k === 'node') {
      o.body = new T.Mesh(this.geo.sphere, this.mat('phys')); o.body.castShadow = true
      o.halo = new T.Sprite(new T.SpriteMaterial({ map: this.tex.halo, transparent: true, depthWrite: false, blending: T.AdditiveBlending })); this.trash.push(o.halo.material)
      o.pulses = [0, 1].map(() => { const m = new T.Mesh(this.geo.pulse, this.mat('basic')); g.add(m); return m })
      g.add(o.halo, o.body)
    } else if (k === 'box' || k === 'bar') {
      o.body = new T.Mesh(undefined, this.mat('phys', { roughness: 0.08, depthWrite: false, side: T.DoubleSide, envMapIntensity: 1.3 })); o.body.castShadow = true; o.body.renderOrder = 2
      o.edge = new T.LineLoop(undefined, new T.LineBasicMaterial({ transparent: true })); this.trash.push(o.edge.material)
      o.pulses = [0, 1].map(() => { const m = new T.Mesh(this.geo.pulse, this.mat('basic')); g.add(m); return m })
      g.add(o.body, o.edge)
    } else if (k === 'ring') {
      if (e.dash) {
        o.body = new T.Line(this.geo.circle, new T.LineDashedMaterial({ transparent: true, dashSize: 0.05, gapSize: 0.05 }))
        o.body.computeLineDistances(); this.trash.push(o.body.material)
      } else { o.body = new T.Mesh(this.geo.torus, this.mat('phys', { metalness: 0.4, roughness: 0.2 })); o.body.castShadow = true }
      o.disc = new T.Mesh(this.geo.disc, this.mat('basic', { side: T.DoubleSide }))
      o.pulses = [0, 1].map(() => { const m = new T.Mesh(this.geo.pulse, this.mat('basic')); g.add(m); return m })
      g.add(o.disc, o.body)
    } else if (k === 'particles') {
      const n = e.n || 30, geo = new T.BufferGeometry()
      geo.setAttribute('position', new T.BufferAttribute(new Float32Array(n * 3), 3)); this.trash.push(geo)
      o.body = new T.Points(geo, new T.PointsMaterial({ map: this.tex.dot, transparent: true, depthWrite: false, size: 0.13, blending: dark() ? T.AdditiveBlending : T.NormalBlending }))
      this.trash.push(o.body.material); g.add(o.body)
    } else if (k === 'arrow' || k === 'seg') {
      if (e.dash) {
        const geo = new T.BufferGeometry(); geo.setAttribute('position', new T.BufferAttribute(new Float32Array(6), 3)); this.trash.push(geo)
        o.dash = new T.Line(geo, new T.LineDashedMaterial({ transparent: true })); this.trash.push(o.dash.material); g.add(o.dash)
      } else { o.shaft = new T.Mesh(this.geo.cyl, this.mat('standard', { emissiveIntensity: 0.35 })); o.shaft.castShadow = true; g.add(o.shaft) }
      if (k === 'arrow') { o.head = new T.Mesh(this.geo.cone, this.mat('standard', { emissiveIntensity: 0.35 })); g.add(o.head) }
      o.flow = [0, 1, 2].map(() => { const m = new T.Mesh(this.geo.small, this.mat('basic', { blending: T.AdditiveBlending })); g.add(m); return m })
      o.spark = new T.Mesh(this.geo.small, this.mat('basic', { blending: T.AdditiveBlending })); g.add(o.spark)
    } else if (k === 'circle') {
      const geo = new T.BufferGeometry(); geo.setAttribute('position', new T.BufferAttribute(new Float32Array(97 * 3), 3)); this.trash.push(geo)
      o.body = new T.Line(geo, e.dash ? new T.LineDashedMaterial({ transparent: true }) : new T.LineBasicMaterial({ transparent: true })); this.trash.push(o.body.material); g.add(o.body)
    } else if (k === 'poly' || k === 'ngon') {
      o.body = new T.Mesh(undefined, this.mat('phys', { side: T.DoubleSide, depthWrite: false, roughness: 0.1 }))
      o.edge = new T.LineLoop(undefined, new T.LineBasicMaterial({ transparent: true })); this.trash.push(o.edge.material)
      g.add(o.body, o.edge)
    }
    return o
  }

  /** 空间里的微尘和（至高段落的）缓缓转动的光束 */
  atmosphere() {
    const n = this.core ? 110 : 50, pos = new Float32Array(n * 3)
    const geo = new T.BufferGeometry(); geo.setAttribute('position', new T.BufferAttribute(pos, 3)); this.trash.push(geo)
    this.dust = new T.Points(geo, new T.PointsMaterial({ map: this.tex.dot, color: matColor('gold'), transparent: true, depthWrite: false, size: 0.075, opacity: dark() ? 0.75 : 0.55, blending: dark() ? T.AdditiveBlending : T.NormalBlending }))
    this.trash.push(this.dust.material); this.sc.add(this.dust)
    this.beams = []
    if (this.supreme) {
      const c = document.createElement('canvas'); c.width = 64; c.height = 256
      const g = c.getContext('2d'), gr = g.createLinearGradient(0, 0, 64, 0)
      gr.addColorStop(0, 'rgba(255,230,170,0)'); gr.addColorStop(0.5, 'rgba(255,230,170,1)'); gr.addColorStop(1, 'rgba(255,230,170,0)')
      g.fillStyle = gr; g.fillRect(0, 0, 64, 256)
      const fade = g.createLinearGradient(0, 0, 0, 256); fade.addColorStop(0, 'rgba(0,0,0,0)'); fade.addColorStop(1, 'rgba(0,0,0,1)')
      g.globalCompositeOperation = 'destination-in'; g.fillStyle = fade; g.fillRect(0, 0, 64, 256)
      const tex = new T.CanvasTexture(c); tex.colorSpace = T.SRGBColorSpace; this.trash.push(tex)
      const pg = new T.PlaneGeometry(1.6, 26); pg.translate(0, -13, 0); this.trash.push(pg)
      for (let i = 0; i < 4; i++) {
        const m = new T.Mesh(pg, this.mat('basic', { map: tex, blending: T.AdditiveBlending, side: T.DoubleSide, opacity: dark() ? 0.07 : 0.10 }))
        m.position.set(-9, 9, -3.4); this.sc.add(m); this.beams.push(m)
      }
    }
  }

  // —— 输入：拖动旋转、双指 / Ctrl+滚轮缩放、双击复位 ——
  bindInput() {
    const c = this.c, pts = new Map()
    let pinch0 = 0, zoom0 = 1, last = 0
    const full = () => document.fullscreenElement === this.wrap
    c.style.touchAction = 'pan-y'
    this.onFs = () => { c.style.touchAction = full() ? 'none' : 'pan-y' }
    document.addEventListener('fullscreenchange', this.onFs)
    c.addEventListener('pointerdown', e => {
      pts.set(e.pointerId, { x: e.clientX, y: e.clientY })
      if (e.pointerType === 'mouse') c.setPointerCapture(e.pointerId)
      if (pts.size === 2) { const [a, b] = [...pts.values()]; pinch0 = Math.hypot(a.x - b.x, a.y - b.y); zoom0 = this.view.zoom }
      this.view.vy = this.view.vp = 0; this.touched = performance.now()
      this.tip.classList.add('gone')
    })
    c.addEventListener('pointermove', e => {
      const p = pts.get(e.pointerId); if (!p) return
      const dx = e.clientX - p.x, dy = e.clientY - p.y
      p.x = e.clientX; p.y = e.clientY
      const v = this.view
      if (pts.size === 1) {
        v.vy = -dx * 0.006; v.yaw = Math.max(-1.15, Math.min(1.15, v.yaw + v.vy))
        if (e.pointerType !== 'touch' || full()) { v.vp = dy * 0.005; v.pitch = Math.max(-0.75, Math.min(0.75, v.pitch + v.vp)) }
      } else if (pts.size === 2 && pinch0) {
        const [a, b] = [...pts.values()]
        v.zoom = Math.max(0.55, Math.min(1.7, zoom0 * pinch0 / Math.max(1, Math.hypot(a.x - b.x, a.y - b.y))))
      }
      this.touched = performance.now()
    })
    const up = e => { pts.delete(e.pointerId); if (pts.size < 2) pinch0 = 0 }
    c.addEventListener('pointerup', up); c.addEventListener('pointercancel', up)
    c.addEventListener('wheel', e => {
      if (!e.ctrlKey && !full()) return      // 普通滚动留给页面
      e.preventDefault()
      this.view.zoom = Math.max(0.55, Math.min(1.7, this.view.zoom * Math.exp(e.deltaY * 0.004)))
    }, { passive: false })
    const reset = () => Object.assign(this.view, { yaw: 0, pitch: 0, zoom: 1, vy: 0, vp: 0 })
    c.addEventListener('dblclick', reset)
    c.addEventListener('pointerup', e => { if (e.pointerType !== 'touch') return; const n = performance.now(); if (n - last < 300) reset(); last = n })
    this.resetView = reset
  }

  loop(now) {
    if (this.dead) return
    // 自适应画质：连续掉帧就先降分辨率，再关影子
    const f = this.frames; f.push(now); if (f.length > 90) f.shift()
    if (f.length === 90 && this.quality > 0) {
      const avg = (f[89] - f[0]) / 89
      if (avg > 34) {
        if (this.quality === 2 && this.pr > 1) { this.pr = 1; this.renderer.setPixelRatio(1); this.size = ''; this.quality = 1 }
        else { this.key.castShadow = false; this.catcher.visible = false; this.quality = 0 }
        f.length = 0
      }
    }
    try { this.draw(this.time) } catch (err) { console.error(err); this.stop(); this.onFail?.(); return }
    requestAnimationFrame(this.loop)
  }

  draw(t) {
    const { c, scene } = this
    const W = c.clientWidth, H = c.clientHeight
    if (!W || !H) return
    if (this.size !== `${W}x${H}`) { this.size = `${W}x${H}`; this.renderer.setSize(W, H, false); this.cam.aspect = W / H; this.cam.updateProjectionMatrix() }
    const A = W / H, unit = S / H
    const wx = x => (x - 0.5) * S * A, wy = y => -(y - 0.5) * S
    const [b, p] = this.beatAt(t)
    if (b !== this.lastBeat) {
      this.lastBeat = b; this.onBeat?.(b)
      this.hl.textContent = scene.beats[b].headline || ''
      this.hl.classList.remove('in'); void this.hl.offsetWidth; this.hl.classList.add('in')
    }
    const k = smooth(Math.min(1, p / 0.45))
    const from = b === 0 ? this.initial : this.states[b - 1], to = this.states[b]
    const pulse = new Set(scene.beats[b].pulse || [])
    const actives = this.supreme ? this.actives[b] : new Set()
    const zf = this.supreme && actives.size ? smooth(Math.min(1, p / 0.5)) * (1 - smooth(Math.max(0, (p - this.durs[b] + 1) / 1))) : 0
    let fx = 0.5, fy = 0.5
    if (actives.size) {
      const pts = [...actives].map(id => to[id]).filter(s => s && s.opacity > 0.05)
      if (pts.length) {
        fx = Math.min(0.68, Math.max(0.32, pts.reduce((a, s) => a + s.x, 0) / pts.length))
        fy = Math.min(0.66, Math.max(0.34, pts.reduce((a, s) => a + s.y, 0) / pts.length))
      }
    }
    const cache = {}
    const mix = id => {
      if (cache[id]) return cache[id]
      const a = from[id], cc = to[id], o = this.objs[id]; if (!a || !cc) return null
      const s = { ...cc }
      for (const key of ['x', 'y', 'r', 'w', 'h', 'opacity']) s[key] = lerp(a[key], cc[key], k)
      s.color = k < 0.5 ? a.color : cc.color
      s.label = k < 0.5 && a.opacity > 0 ? a.label : cc.label
      s.pulse = pulse.has(id)
      if (s.pulse) s.r *= 1 + 0.09 * Math.sin(t * 3.2)
      const appearing = a.opacity < 0.05 && cc.opacity > 0.9
      s.z = o.z - (appearing ? 2.2 * (1 - smooth(k)) : 0) + (s.pulse ? 0.18 * Math.sin(t * 1.6 + o.seed) : 0.06 * Math.sin(t * 0.7 + o.seed * 1.3))
      if (this.supreme) {
        if (appearing) s.r *= 0.35 + 0.65 * backOut(k)
        if (zf > 0 && !actives.has(id) && this.kinds[id]?.kind !== 'arrow') s.opacity *= 1 - 0.4 * zf
        if (zf > 0 && actives.has(id)) s.z += 0.5 * zf
      }
      s.X = wx(s.x); s.Y = wy(s.y)
      return (cache[id] = s)
    }
    for (const e of scene.elements) this.update(this.objs[e.id], mix(e.id), mix, { t, unit, W, H, wx, wy })

    // 微尘：在不同纵深缓缓上升
    const dp = this.dust.geometry.attributes.position, n = dp.count, still = reduced()
    for (let i = 0; i < n; i++) {
      const z = -7 + hash01(i * 3.7) * 10.5
      const span = S * 1.6
      const y = fract(hash01(i * 7.9) + (still ? 0 : t * 0.006 * (1 + hash01(i + 2)))) * span - span / 2
      dp.setXYZ(i, (hash01(i * 1.3) - 0.5) * S * A * 1.5 + (still ? 0 : 0.25 * Math.sin(t * 0.3 + i)), y, z)
    }
    dp.needsUpdate = true
    this.beams.forEach((m, i) => { m.rotation.z = -0.55 - i * 0.2 - (still ? 0 : 0.05 * Math.sin(t * 0.21 + i * 1.7)) + this.view.yaw * 0.15; m.material.opacity = (dark() ? 0.06 : 0.09) * (0.75 + 0.25 * Math.sin(t * 0.5 + i)) })

    // 镜头：每拍一个机位 + 用户的视角 + 至高段落推近主角
    const v = this.view
    if (!this.touched || performance.now() - this.touched > 60) { v.yaw = Math.max(-1.15, Math.min(1.15, v.yaw + v.vy)); v.pitch = Math.max(-0.75, Math.min(0.75, v.pitch + v.vp)); v.vy *= 0.92; v.vp *= 0.92 }
    const bc = still ? [0, 0, 0] : this.beatCam(b, p)
    const yaw = 0.34 + bc[0] + v.yaw + (still ? 0 : 0.11 * Math.sin(t * 0.16))
    const pitch = 0.17 + bc[1] + v.pitch + (still ? 0 : 0.045 * Math.sin(t * 0.11 + 1))
    const half = Math.tan(FOV / 2 * Math.PI / 180)
    const D = Math.max(S * 1.16 / 2 / half, S * A * 1.08 / 2 / (half * A)) * v.zoom * (1 - 0.1 * zf) * (1 - bc[2])
    const tgt = new T.Vector3(wx(fx) * 0.55 * zf, wy(fy) * 0.55 * zf, 0)
    this.cam.position.set(tgt.x + D * Math.sin(yaw) * Math.cos(pitch), tgt.y + D * Math.sin(pitch), D * Math.cos(yaw) * Math.cos(pitch))
    this.cam.lookAt(tgt)

    this.hl.style.opacity = Math.min(1, p / 0.35)
    this.renderer.render(this.sc, this.cam)
  }

  /** 精致级运镜：每一拍一个机位，拍与拍之间平滑过渡（与 iPhone 版一致） */
  beatCam(b, p) {
    const o = i => i < 0 ? [0, 0, 0] : [0.16 * Math.sin(i * 2.1 + 0.4), 0.06 * Math.cos(i * 1.7), 0.05 * Math.sin(i * 1.3 + 1)]
    const a = o(b - 1), c = o(b), k = smooth(Math.min(1, p / 1.6))
    return [lerp(a[0], c[0], k), lerp(a[1], c[1], k), lerp(a[2], c[2], k)]
  }

  update(o, s, mix, { t, unit, W, H }) {
    const e = o.e, kind = e.kind, vis = !!s && s.opacity > 0.02
    o.g.visible = vis
    if (!vis) return
    const col = matColor(s.color), op = s.opacity
    const primary = a => rgba('primary', a)
    const pulseRings = (base, z) => {
      const on = this.core && s.pulse
      o.pulses.forEach((m, j) => {
        m.visible = on; if (!on) return
        const f = fract(t * 0.45 + j * 0.5)
        m.position.set(s.X, s.Y, z); m.scale.setScalar(base * (1.1 + f * 0.9))
        m.material.color.copy(col); m.material.opacity = 0.5 * (1 - f) * op
      })
    }
    if (kind === 'node') {
      const R = Math.max(0.001, s.r * unit * 1.15)
      o.body.visible = s.r >= 1
      o.body.position.set(s.X, s.Y, s.z); o.body.scale.setScalar(R)
      const m = o.body.material
      if (m.userData.c !== s.color) {
        m.userData.c = s.color; m.color.copy(col)
        const gold = s.color === 'gold'
        m.metalness = gold ? 0.85 : 0.05; m.roughness = gold ? 0.22 : 0.1
        m.emissive.copy(col); m.emissiveIntensity = gold ? 0.08 : 0.12
      }
      m.opacity = op; m.depthWrite = op > 0.95
      o.halo.position.set(s.X, s.Y, s.z - R * 0.3); o.halo.scale.setScalar(R * (this.core ? 3.6 : 3) * (s.pulse ? 1 + 0.12 * Math.sin(t * 3.2) : 1))
      o.halo.material.color.copy(col); o.halo.material.opacity = (dark() ? 0.45 : 0.3) * op * (s.pulse ? 1.3 : 1)
      pulseRings(R, s.z)
      o.label.set(s.label, primary(0.9), e.size || 12, { capsule: this.supreme })
      o.label.place(s.X, s.Y - R - 15 * unit, s.z + R * 0.6, unit, op)
    } else if (kind === 'box' || kind === 'bar') {
      const bw = Math.max(0.02, s.w * W * unit), bh = Math.max(kind === 'bar' ? 1 * unit : 0.02, s.h * H * unit), d = 0.26
      const key = `${bw.toFixed(2)}x${bh.toFixed(2)}`
      if (o.key !== key) {
        o.key = key
        o.body.geometry?.dispose(); o.edge.geometry?.dispose()
        const shape = roundedRect(bw, bh, 10 * unit)
        const geo = new T.ExtrudeGeometry(shape, { depth: d, bevelEnabled: true, bevelThickness: 0.05, bevelSize: 0.04, bevelSegments: 3, curveSegments: 6 })
        geo.translate(0, 0, -d / 2); o.body.geometry = geo
        o.edge.geometry = new T.BufferGeometry().setFromPoints(shape.getPoints(8).map(q => new T.Vector3(q.x, q.y, d / 2 + 0.051)))
      }
      const cy = kind === 'bar' ? s.Y + bh / 2 : s.Y
      o.body.position.set(s.X, cy, s.z); o.edge.position.set(s.X, cy, s.z)
      const m = o.body.material
      m.color.copy(col); m.emissive.copy(col); m.emissiveIntensity = 0.12; m.opacity = (s.pulse ? 0.55 : 0.42) * op
      o.edge.material.color.copy(col); o.edge.material.opacity = 0.85 * op
      pulseRings(Math.max(bw, bh) / 2, s.z)
      if (kind === 'box') { o.label.set(s.label, primary(1), e.size || 13); o.label.place(s.X, cy, s.z + d / 2 + 0.12, unit, op) }
      else { o.label.set(s.label, primary(0.8), e.size || 11); o.label.place(s.X, s.Y - 15 * unit, s.z + 0.2, unit, op) }
    } else if (kind === 'ring') {
      const R = Math.max(0.001, s.r * unit)
      const tilt = reduced() ? 0 : 0.12 * Math.sin(t * 0.3 + o.seed)
      o.body.position.set(s.X, s.Y, s.z); o.body.scale.setScalar(R); o.body.rotation.set(tilt, tilt * 0.6, 0)
      o.disc.position.set(s.X, s.Y, s.z - 0.01); o.disc.scale.setScalar(R); o.disc.rotation.copy(o.body.rotation)
      const m = o.body.material
      m.color.copy(col); m.opacity = op
      if (m.emissive) { m.emissive.copy(col); m.emissiveIntensity = 0.25 }
      if (e.dash) { m.dashSize = 5 * unit / R; m.gapSize = 5 * unit / R }
      o.disc.material.color.copy(col); o.disc.material.opacity = (dark() ? 0.07 : 0.06) * op
      pulseRings(R, s.z)
      o.label.set(s.label, rgba(s.color, 1), e.size || 12)
      o.label.place(s.X, s.Y + R + 12 * unit, s.z, unit, op)
    } else if (kind === 'text') {
      o.label.set(s.label, rgba(s.color === 'silver' ? 'primary' : s.color, 1), e.size || 13, { serif: true })
      o.label.place(s.X, s.Y, s.z, unit, op)
    } else if (kind === 'particles') {
      const R = s.r * unit, pos = o.body.geometry.attributes.position, n = pos.count
      for (let i = 0; i < n; i++) {
        const ang = i * 2.399 + t * 0.35, rad = R * (0.25 + 0.75 * fract(i * 0.618 + t * 0.05))
        pos.setXYZ(i, s.X + Math.cos(ang) * rad, s.Y + Math.sin(ang) * rad * 0.8, s.z + Math.sin(ang * 0.7 + i * 1.9) * rad * 0.7)
      }
      pos.needsUpdate = true
      o.body.material.color.copy(col); o.body.material.opacity = 0.9 * op; o.body.material.size = 8 * unit
      o.label.set(s.label, rgba('dim', 1), 11)
      o.label.place(s.X, s.Y - R - 14 * unit, s.z, unit, op)
    } else if (kind === 'arrow' || kind === 'seg') {
      const A = mix(e.from), C = mix(e.to)
      o.g.visible = !!(A && C); if (!A || !C) return
      const head = kind === 'arrow'
      const dx2 = (C.X - A.X), dy2 = (C.Y - A.Y), len2 = Math.hypot(dx2, dy2)
      const ext = (st, kd, ddx, ddy) => {
        const L = Math.hypot(ddx, ddy) || 1
        if (kd === 'box') return Math.min(Math.abs(ddx) > 1e-3 ? st.w * W * unit / 2 / Math.abs(ddx / L) : 1e9, Math.abs(ddy) > 1e-3 ? st.h * H * unit / 2 / Math.abs(ddy / L) : 1e9) + 4 * unit
        return kd === 'text' ? 16 * unit : kd === 'ring' ? (st.r + 4) * unit : (st.r + 5) * unit
      }
      const ka = this.kinds[e.from]?.kind, kc = this.kinds[e.to]?.kind
      const a3 = new T.Vector3(A.X, A.Y, A.z), c3 = new T.Vector3(C.X, C.Y, C.z), dir = c3.clone().sub(a3), len = dir.length()
      if (len < 1e-3 || len2 < 1e-4) { o.g.visible = false; return }
      dir.divideScalar(len)
      const s0 = head ? ext(A, ka, dx2, dy2) : 0, s1 = head ? ext(C, kc, -dx2, -dy2) : 0
      const start = a3.clone().addScaledVector(dir, s0), full = Math.max(0, len - s0 - s1), grow = s.opacity
      const tip = start.clone().addScaledVector(dir, full * grow)
      const alpha = 0.9 * Math.min(1, A.opacity + (head ? 0 : 0.3), C.opacity + (head ? 0 : 0.3))
      const rad = (e.size || 2) * unit * 0.75
      const q = new T.Vector3(0, 1, 0)
      if (o.shaft) {
        o.shaft.position.copy(start); o.shaft.quaternion.setFromUnitVectors(q, dir); o.shaft.scale.set(rad, Math.max(1e-3, full * grow), rad)
        const m = o.shaft.material; m.color.copy(col); m.emissive.copy(col); m.opacity = alpha
      } else {
        const pa = o.dash.geometry.attributes.position; pa.setXYZ(0, start.x, start.y, start.z); pa.setXYZ(1, tip.x, tip.y, tip.z); pa.needsUpdate = true
        o.dash.computeLineDistances(); const m = o.dash.material; m.color.copy(col); m.opacity = alpha; m.dashSize = 5 * unit; m.gapSize = 4 * unit
      }
      if (o.head) {
        o.head.visible = grow > 0.9
        const hl = 11 * unit
        o.head.position.copy(tip).addScaledVector(dir, hl * 0.15); o.head.quaternion.setFromUnitVectors(q, dir); o.head.scale.set(hl * 0.42, hl, hl * 0.42)
        const m = o.head.material; m.color.copy(col); m.emissive.copy(col); m.opacity = alpha
      }
      const flowOn = this.core && grow > 0.9 && full > 30 * unit && !reduced()
      o.flow.forEach((m, j) => {
        m.visible = flowOn; if (!flowOn) return
        const f = fract(t * 0.35 + j / 3)
        m.position.copy(start).addScaledVector(dir, full * f); m.scale.setScalar(rad * 1.9)
        m.material.color.copy(matColor('gold')); m.material.opacity = Math.sin(f * Math.PI) * 0.95
      })
      o.spark.visible = this.supreme && grow > 0.02 && grow < 0.97
      if (o.spark.visible) { o.spark.position.copy(tip); o.spark.scale.setScalar(4 * unit); o.spark.material.color.copy(matColor('gold')); o.spark.material.opacity = 0.95 }
      if (s.label && grow > 0.6) {
        const ux = dx2 / len2, uy = -dy2 / len2   // 画面坐标里的方向（y 向下）
        o.label.set(s.label, rgba(s.color, 0.95), e.size || 11)
        const mid = start.clone().lerp(tip, 0.5)
        o.label.place(mid.x - uy * 14 * unit, mid.y - ux * 14 * unit, mid.z + 0.15, unit, alpha)
      } else o.label.place(0, 0, 0, unit, 0)
    } else if (kind === 'circle') {
      const A = mix(e.from), C = mix(e.to); if (!A || !C) { o.g.visible = false; return }
      const rad = Math.hypot(C.X - A.X, C.Y - A.Y), a0 = Math.atan2(C.Y - A.Y, C.X - A.X), sweep = 2 * Math.PI * op
      const pa = o.body.geometry.attributes.position
      for (let i = 0; i <= 96; i++) { const a = a0 - sweep * i / 96; pa.setXYZ(i, A.X + Math.cos(a) * rad, A.Y + Math.sin(a) * rad, A.z) }
      pa.needsUpdate = true; o.body.computeLineDistances()
      const m = o.body.material; m.color.copy(col); m.opacity = 0.8
      if (e.dash) { m.dashSize = 6 * unit; m.gapSize = 5 * unit }
    } else if (kind === 'poly' || kind === 'ngon') {
      let pts
      if (kind === 'poly') pts = (e.pts || []).map(mix).filter(Boolean).map(q => [q.X, q.Y])
      else { const n = Math.max(3, e.n || 6), R = s.r * unit; pts = [...Array(n)].map((_, i) => { const a = Math.PI / 2 - 2 * Math.PI * i / n; return [s.X + Math.cos(a) * R, s.Y + Math.sin(a) * R] }) }
      if (pts.length < 3) { o.g.visible = false; return }
      const key = pts.map(q => q.map(v => v.toFixed(2)).join(',')).join(';')
      if (o.key !== key) {
        o.key = key
        o.body.geometry?.dispose(); o.edge.geometry?.dispose()
        const sh = new T.Shape(pts.map(([x, y]) => new T.Vector2(x, y)))
        o.body.geometry = new T.ExtrudeGeometry(sh, { depth: 0.12, bevelEnabled: false }); o.body.geometry.translate(0, 0, -0.06)
        o.edge.geometry = new T.BufferGeometry().setFromPoints(pts.map(([x, y]) => new T.Vector3(x, y, 0.07)))
      }
      const z = kind === 'ngon' ? s.z : o.z
      o.body.position.z = z; o.edge.position.z = z
      const m = o.body.material; m.color.copy(col); m.opacity = (0.22 + (s.pulse ? 0.12 : 0)) * op
      o.edge.material.color.copy(col); o.edge.material.opacity = 0.8 * op
      if (s.label) {
        o.label.set(s.label, primary(0.9), e.size || 13)
        o.label.place(pts.reduce((a, q) => a + q[0], 0) / pts.length, pts.reduce((a, q) => a + q[1], 0) / pts.length, z + 0.2, unit, op)
      } else o.label.place(0, 0, 0, unit, 0)
    }
  }

  stop() {
    if (this.dead) return
    this.dead = true
    document.removeEventListener('fullscreenchange', this.onFs)
    for (const o of Object.values(this.objs || {})) { o.label.dispose(); o.body?.geometry && o.e.kind !== 'node' && o.e.kind !== 'ring' && o.body.geometry.dispose(); o.edge?.geometry?.dispose() }
    for (const x of this.trash) x.dispose?.()
    this.envRT?.dispose()
    this.renderer.dispose(); this.renderer.forceContextLoss?.()
    this.c.remove(); this.hl.remove(); this.cap.remove(); this.tip.remove()
    if (this.flat) this.flat.style.display = ''
  }
}
