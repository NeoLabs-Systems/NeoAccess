/* NeoAccess landing page. Uses anime.js v4 (MIT) for tweens, timelines and text splitting. */
(function () {
  'use strict';
  const A = window.anime;
  const E = A.eases;
  const $ = (s, r = document) => r.querySelector(s);
  const $$ = (s, r = document) => Array.from(r.querySelectorAll(s));
  const clamp = (v, a, b) => Math.min(b, Math.max(a, v));
  const lerp = (a, b, t) => a + (b - a) * t;
  // progress of p inside [a, b], optionally eased
  const seg = (p, a, b, ease) => { const t = clamp((p - a) / (b - a), 0, 1); return ease ? ease(t) : t; };
  const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (reduced) document.documentElement.classList.add('rm');

  /* ---------- colour scheme: the canvas reads the same tokens as the CSS ---------- */
  const lightMq = matchMedia('(prefers-color-scheme: light)');
  const T = {};
  function readTheme() {
    const cs = getComputedStyle(document.documentElement);
    const v = (n) => cs.getPropertyValue(n).trim();
    T.light = lightMq.matches;
    T.bgRgb = v('--bg-rgb').split(/\s+/).join(',');
    T.inkRgb = v('--ink-rgb').split(/\s+/).join(',');
    T.goldRgb = v('--gold-rgb').split(/\s+/).join(',');
    T.ink = v('--ink'); T.gold = v('--gold'); T.rust = v('--rust');
  }
  readTheme();

  /* ---------- install command ---------- */
  const copyBtn = $('#copy');
  copyBtn.addEventListener('click', async () => {
    try { await navigator.clipboard.writeText($('#cmd').textContent); copyBtn.textContent = 'Copied'; }
    catch (e) { getSelection().selectAllChildren($('#cmd')); copyBtn.textContent = 'Selected'; }
    setTimeout(() => { copyBtn.textContent = 'Copy'; }, 1800);
  });


  function progressOf(el) {
    const r = el.getBoundingClientRect();
    const total = r.height - innerHeight;
    return total > 0 ? clamp(-r.top / total, 0, 1) : 1;
  }

  /* =============== HERO: the mark's beam wakes sleeping machines =============== */
  const KINDS = ['Terminal', 'Screen', 'Proxmox', 'Files', 'Docker', 'JetKVM'];
  const NAMES = ['nas', 'web-1', 'mac-mini', 'pve-1', 'media', 'pi', 'backup', 'gaming-pc', 'web-2', 'router', 'studio', 'db-1', 'printer', 'attic', 'garage', 'lab', 'mail', 'wiki', 'camera', 'old-laptop'];
  const SW = 240, SH = 160; // size of one drawn screen
  const hero = { cur: 0, power: 0, mx: 0, my: 0, hasMouse: false, dial: -60, px: 0, py: 0 };
  const field = $('#field'), fx = field.getContext('2d');
  const mark = $('#mark');
  let W = 0, H = 0, CX = 0, CY = 0, R = 100;
  let screens = [], win = {};
  const waves = [];
  const sprites = { dim: [], lit: [] };
  const ink = (a) => `rgba(${T.inkRgb},${a})`, gold = (a) => `rgba(${T.goldRgb},${a})`;

  // every kind of machine has its own little picture, drawn once asleep and once awake
  function sprite(kind, lit) {
    const c = document.createElement('canvas'); c.width = SW * 2; c.height = SH * 2;
    const g = c.getContext('2d'); g.scale(2, 2);
    const css = getComputedStyle(document.documentElement);
    const a = lit ? .78 : .13, b = lit ? .34 : .08;
    const box = (x, y, w, h, r, fill) => { g.beginPath(); g.roundRect(x, y, w, h, r); g.fillStyle = fill; g.fill(); };
    box(1.5, 1.5, SW - 3, SH - 3, 14, css.getPropertyValue(lit ? '--card2' : '--bg2'));
    g.lineWidth = 3; g.strokeStyle = ink(lit ? .3 : .13); g.stroke();
    const accent = lit ? gold(1) : ink(.13);
    if (kind === 0) { // terminal
      [150, 90, 170, 60, 120].forEach((w, i) => {
        const y = 26 + i * 23, cmd = i % 2 === 0;
        if (cmd) box(20, y, 9, 8, 2, accent);
        box(cmd ? 38 : 20, y, w, 8, 3, ink(cmd ? a : b));
      });
      box(165, 118, 10, 14, 2, accent);
    } else if (kind === 1) { // desktop
      box(2, 2, SW - 4, 14, [12, 12, 0, 0], ink(b));
      box(44, 34, 130, 78, 8, ink(b)); box(44, 34, 130, 14, [8, 8, 0, 0], ink(a));
      box(96, 58, 116, 58, 8, ink(a)); box(106, 70, 60, 7, 3, accent);
      for (let i = 0; i < 5; i++) box(74 + i * 19, 130, 14, 14, 4, i === 2 ? accent : ink(a));
    } else if (kind === 2) { // virtual machines
      [.7, .35, .9, .5].forEach((v, i) => {
        const y = 28 + i * 29;
        box(20, y, 46, 9, 3, ink(a)); box(82, y, 138, 9, 4, ink(b)); box(82, y, 138 * v, 9, 4, i === 2 ? accent : ink(a));
      });
    } else if (kind === 3) { // files
      box(2, 2, 66, SH - 4, [12, 0, 0, 12], ink(b));
      [34, 26, 38].forEach((w, i) => box(16, 26 + i * 20, w, 7, 3, ink(a)));
      [90, 64, 104, 74, 88].forEach((w, i) => { box(86, 22 + i * 25, 13, 13, 3, i === 1 ? accent : ink(a)); box(110, 25 + i * 25, w, 7, 3, ink(b + .1)); });
    } else if (kind === 4) { // containers
      for (let i = 0; i < 6; i++) {
        const x = 18 + (i % 3) * 70, y = 22 + Math.floor(i / 3) * 62;
        box(x, y, 62, 54, 8, ink(b)); box(x + 10, y + 12, 8, 8, 4, i === 4 ? accent : ink(a)); box(x + 10, y + 32, 38, 7, 3, ink(a));
      }
    } else { // the machine before it has started
      box(16, 16, SW - 32, 16, 3, ink(a));
      [0, 1, 2, 3].forEach((i) => { if (i === 1) box(16, 44 + i * 22, SW - 32, 16, 3, accent); box(24, 48 + i * 22, 70, 7, 3, i === 1 && lit ? ink(.9) : ink(a)); box(150, 48 + i * 22, 44, 7, 3, ink(b + .1)); });
    }
    return c;
  }
  function paintSprites() { KINDS.forEach((_, i) => { sprites.dim[i] = sprite(i, false); sprites.lit[i] = sprite(i, true); }); }

  // repeatable randomness, so a resize does not shuffle the machines
  const rnd = (i, k) => { const v = Math.sin(i * 127.1 + k * 311.7) * 43758.5453; return v - Math.floor(v); };
  function layout() {
    const dpr = Math.min(devicePixelRatio || 1, 2);
    W = innerWidth; H = innerHeight;
    field.width = W * dpr; field.height = H * dpr;
    fx.setTransform(dpr, 0, 0, dpr, 0, 0);
    const small = W < 900;
    R = W < 700 ? W * .14 : Math.min(W * .095, H * .15);
    CX = W / 2; CY = H * (small ? .3 : .38);

    // the window everything ends up in
    const cols = small ? 4 : 9, rows = small ? 7 : 6, gap = small ? 6 : 9, bar = 46;
    const tw = Math.min((Math.min(W * .86, 1240) - gap) / cols - gap, ((H * .76 - bar - gap) / rows - gap) * SW / SH);
    const th = tw * SH / SW;
    win = { w: cols * (tw + gap) + gap, h: bar + rows * (th + gap) + gap, bar, tw };
    win.x = (W - win.w) / 2; win.y = (H - win.h) / 2 + 22;

    screens = Array.from({ length: cols * rows }, (_, i) => {
      const c = i % cols, r = Math.floor(i / cols), old = screens[i];
      const z = 1 + Math.pow(rnd(i, 1), .7) * 1.5;
      let x = (c + .5 + (rnd(i, 2) - .5) * .8) / cols * W * 1.12 - W * .06;
      let y = (r + .5 + (rnd(i, 3) - .5) * .8) / rows * H * 1.06 - H * .02;
      // keep clear of the mark
      const dx = x - CX, dy = y - CY, d = Math.hypot(dx, dy) || 1, free = R * 2.1;
      if (d < free) { x = CX + dx / d * (free + d * .3); y = CY + dy / d * (free + d * .3); }
      return {
        x, y, z, w: (small ? 92 : Math.min(190, W * .125)) / Math.pow(z, .9),
        tx: win.x + gap + c * (tw + gap) + tw / 2, ty: win.y + bar + r * (th + gap) + th / 2,
        kind: Math.floor(rnd(i, 4) * KINDS.length), name: NAMES[Math.floor(rnd(i, 5) * NAMES.length)],
        late: rnd(i, 6), tilt: (rnd(i, 7) - .5) * .16, light: old ? old.light : 0, in: old ? old.in : 0,
      };
    }).sort((a, b) => b.z - a.z);
  }

  function beam(angle, power) {
    if (power <= 0) return;
    const len = Math.hypot(W, H) * .8;
    const gr = fx.createRadialGradient(CX, CY, R, CX, CY, len);
    const k = (T.light ? .05 : .034) * power;
    gr.addColorStop(0, gold(k)); gr.addColorStop(.45, gold(k * .45)); gr.addColorStop(1, gold(0));
    fx.fillStyle = gr;
    for (let half = .26; half > .02; half -= .02) {
      fx.beginPath(); fx.moveTo(CX + Math.cos(angle) * R, CY + Math.sin(angle) * R);
      fx.arc(CX, CY, len, angle - half, angle + half); fx.closePath(); fx.fill();
    }
  }

  let clock = 0;
  function drawField(dt) {
    clock += dt;
    const p = hero.cur;
    fx.clearRect(0, 0, W, H);
    const angle = (hero.dial - 90) * Math.PI / 180;
    const searching = hero.power * (1 - seg(p, .08, .3));
    beam(angle, searching);
    waves.forEach((w) => { w.r += dt * Math.max(W, H) * .7; });
    while (waves.length && waves[0].r > Math.hypot(W, H)) waves.shift();

    // the finished window, pushed a little closer at the end
    const zoom = 1 + seg(p, .74, 1, E.inQuad) * .22;
    const frame = seg(p, .4, .6, E.outCubic);
    fx.save();
    fx.translate(W / 2, H / 2); fx.scale(zoom, zoom); fx.translate(-W / 2, -H / 2);
    if (frame > 0) {
      const grow = lerp(40, 0, frame);
      fx.globalAlpha = frame;
      fx.beginPath(); fx.roundRect(win.x - grow, win.y - grow, win.w + grow * 2, win.h + grow * 2, 20);
      fx.fillStyle = T.card; fx.fill(); fx.lineWidth = 1; fx.strokeStyle = ink(.18); fx.stroke();
      fx.font = '500 14px Geist, system-ui, sans-serif'; fx.textBaseline = 'middle';
      fx.textAlign = 'left'; fx.fillStyle = T.ink; fx.fillText('NeoAccess', win.x + 46, win.y + win.bar / 2);
      fx.textAlign = 'right'; fx.fillStyle = ink(.55); fx.font = '400 13px Geist, system-ui, sans-serif';
      fx.fillText(screens.length + ' servers', win.x + win.w - 18, win.y + win.bar / 2);
      fx.globalAlpha = 1;
    }
    for (const s of screens) {
      const g = seg(p, .1 + s.late * .2, .42 + s.late * .2, E.inOutCubic);
      const near = 1 / s.z;
      const x0 = s.x - hero.px * 46 * near + Math.sin(clock * .3 + s.late * 9) * 7 * near;
      const y0 = s.y - hero.py * 30 * near + Math.cos(clock * .26 + s.tilt * 60) * 7 * near - p * H * .25 * near;
      // light: the beam, a click's wave, or being part of the window
      let d = Math.atan2(y0 - CY, x0 - CX) - angle; d = Math.abs(Math.atan2(Math.sin(d), Math.cos(d)));
      let target = searching * clamp(1.25 - d / .2, 0, 1);
      waves.forEach((w) => { if (Math.abs(Math.hypot(x0 - w.x, y0 - w.y) - w.r) < 90) target = 1; });
      target = Math.max(target, g);
      s.light += (target - s.light) * (1 - Math.exp(-dt * (target > s.light ? 9 : 1.1)));
      s.in = Math.min(1, s.in + dt * hero.power * (.4 + s.late));
      const show = E.outCubic(s.in) * lerp(lerp(.12, 1, seg(y0, 50, 150)), 1, g); // dimmer behind the navigation
      const w = lerp(s.w, win.tw, g) * lerp(.7, 1, show), h = w * SH / SW;
      const x = lerp(x0, s.tx, g), y = lerp(y0, s.ty, g);
      fx.save();
      fx.translate(x, y); fx.rotate(s.tilt * (1 - g));
      fx.globalAlpha = show * lerp(lerp(.35, 1, near), 1, Math.max(g, s.light));
      fx.drawImage(sprites.dim[s.kind], -w / 2, -h / 2, w, h);
      fx.globalAlpha = show * s.light;
      fx.drawImage(sprites.lit[s.kind], -w / 2, -h / 2, w, h);
      const glow = s.light * (1 - g);
      if (glow > .02) { fx.globalAlpha = show * glow; fx.strokeStyle = T.gold; fx.lineWidth = 1.5; fx.beginPath(); fx.roundRect(-w / 2, -h / 2, w, h, w * .06); fx.stroke(); }
      const label = show * seg(s.light, .35, .8) * (1 - seg(g, 0, .15));
      if (label > 0 && s.z < 1.9) {
        fx.globalAlpha = label; fx.textAlign = 'left'; fx.textBaseline = 'top';
        fx.font = '500 13px Geist, system-ui, sans-serif'; fx.fillStyle = T.ink; fx.fillText(s.name, -w / 2 + 3, h / 2 + 7);
        const nw = fx.measureText(s.name).width;
        fx.font = '400 13px Geist, system-ui, sans-serif'; fx.fillStyle = T.gold; fx.fillText(KINDS[s.kind], -w / 2 + 10 + nw, h / 2 + 7);
      }
      fx.restore();
    }
    fx.restore();
  }

  // click: every machine the wave passes wakes up
  field.addEventListener('pointerdown', (e) => {
    if (hero.cur > .1) return;
    waves.push({ x: e.clientX, y: e.clientY, r: 0 });
    A.animate('#core', { scale: [1, 1.3, 1], duration: 600, ease: 'outElastic(1, .5)' });
  });
  addEventListener('pointermove', (e) => {
    if (e.pointerType !== 'mouse') return;
    hero.mx = e.clientX; hero.my = e.clientY; hero.hasMouse = true;
  }, { passive: true });
  document.addEventListener('pointerleave', () => { hero.hasMouse = false; });

  function intro() {
    const split = A.splitText('#h1', { chars: { wrap: 'clip' } });
    const sp = { v: 0 };
    A.createTimeline({ defaults: { ease: 'outExpo' } })
      .add('#ring-in', { scale: [.3, 1], opacity: [0, 1], duration: 1600 }, 0)
      .add('#dial', { scale: [.4, 1], opacity: [0, 1], duration: 1900 }, 100)
      .add('#core', { scale: [0, 1], duration: 1000, ease: 'outBack(2)' }, 400)
      .add(sp, { v: 1, duration: 1800, ease: 'inOutQuad', onUpdate: () => { hero.power = sp.v; } }, 500)
      .add(split.chars, { y: ['115%', '0%'], rotate: [6, 0], duration: 1200, delay: A.stagger(18) }, 450)
      .add('.intro-fade', { opacity: [0, 1], y: [18, 0], duration: 1100 }, 900)
      .call(() => split.chars.forEach((c) => { c.parentElement.style.overflow = 'visible'; }), 2600); // unclip descenders without reflowing the line
  }

  const heroEl = $('#hero'), heroUI = $('#hero-ui'), veil = $('#veil'), shade = $('#shade'), halo = $('#halo');
  const ringIn = $('#ring-in'), dialEl = $('#dial');
  let spinT = 0;
  function placeMark(p) {
    // the mark moves into the corner of the window and becomes its logo
    const m = seg(p, .3, .58, E.inOutCubic), size = R / 92, zoom = 1 + seg(p, .74, 1, E.inQuad) * .22;
    let x = lerp(CX, win.x + 27, m), y = lerp(CY, win.y + win.bar / 2, m);
    x = W / 2 + (x - W / 2) * zoom; y = H / 2 + (y - H / 2) * zoom;
    mark.style.transform = `translate(${x}px,${y}px) scale(${lerp(size, .115, m) * zoom})`;
    halo.style.opacity = String(1 - m);
  }
  function renderHero(dt) {
    hero.cur += (progressOf(heroEl) - hero.cur) * .12;
    const p = hero.cur;
    spinT += dt;
    // like a lighthouse, until there is a cursor to follow
    if (hero.hasMouse) {
      const aim = Math.atan2(hero.my - CY, hero.mx - CX) * 180 / Math.PI + 90;
      const d = ((aim - hero.dial) % 360 + 540) % 360 - 180;
      hero.dial += d * .07;
    } else hero.dial += dt * 26 * hero.power;
    const px = hero.hasMouse ? hero.mx / W * 2 - 1 : 0, py = hero.hasMouse ? hero.my / H * 2 - 1 : 0;
    hero.px += (px - hero.px) * .05; hero.py += (py - hero.py) * .05;
    dialEl.style.rotate = `${hero.dial}deg`;
    ringIn.style.rotate = `${-spinT * 14}deg`;
    placeMark(p);
    const u = seg(p, 0, .2);
    heroUI.style.opacity = String(1 - u);
    heroUI.style.transform = `translateY(${-u * 120}px)`;
    heroUI.style.filter = u > 0 ? `blur(${u * 8}px)` : 'none';
    heroUI.style.visibility = u < 1 ? 'visible' : 'hidden';
    shade.style.opacity = String(1 - seg(p, .1, .35));
    veil.style.opacity = String(seg(p, .88, 1));
    drawField(dt);
  }

  /* =============== SCROLL SCENES =============== */
  const scenes = $$('[data-scene]').map((el) => ({ el, name: el.dataset.scene, cur: 0, last: -1, caps: $$('.caps li', el), bar: $('[data-bar]', el) }));
  function caps(s, p, cuts) {
    let idx = 0; cuts.forEach((c, i) => { if (p >= c) idx = i + 1; });
    s.caps.forEach((li, i) => li.classList.toggle('on', i === Math.min(idx, s.caps.length - 1)));
    if (s.bar) s.bar.style.transform = 'scaleX(' + p + ')';
  }
  const typed = (text, t) => text.slice(0, Math.round(clamp(t, 0, 1) * text.length));
  const fade = (el, t, y = 14) => { el.style.opacity = t; el.style.transform = `translateY(${lerp(y, 0, t)}px)`; };

  /* ---- one server, four ways in ---- */
  const WAY_CUTS = [.27, .52, .77];
  const waysEl = $('#how'), tabs = $$('#tabs button'), tabInk = $('#tabs i');
  const panes = ['#p-term', '#p-screen', '#p-files', '#p-ctr'].map((q) => $(q));
  const TERM = [['c', 'uptime'], ['o', '21:14  up 83 days, load 0.21'], ['c', 'df -h /srv'], ['o', 'Size  Used  Free\n3.6T  1.9T  1.6T'], ['c', 'systemctl is-active backup'], ['o', 'active'], ['c', 'last -n 1 reboot'], ['o', 'reboot   Sat Oct 11 04:02']];
  const termLines = TERM.map(([k]) => { const d = document.createElement('div'); d.className = k; $('#term').append(d); return d; });
  const scrCur = $('#scr-cur');
  function wayTerm(t) {
    TERM.forEach(([k, text], i) => {
      const a = i / TERM.length * .9, s = seg(t, a, a + .1);
      termLines[i].textContent = k === 'c' ? typed(text, s) : s > 0 ? text : '';
      termLines[i].style.visibility = s > 0 ? 'visible' : 'hidden';
    });
  }
  function wayScreen(t) {
    const m = seg(t, .1, .5, E.inOutCubic), hit = seg(t, .58, .7, E.outCubic);
    scrCur.style.transform = `translate(${lerp(520, 250, m)}px,${lerp(320, 222, m) + Math.sin(m * Math.PI) * -50}px) scale(${1.2 - .25 * Math.sin(seg(t, .5, .6) * Math.PI)})`;
    $('#scr-box').style.opacity = String(1 - hit);
    $('#scr-ok').style.opacity = String(seg(t, .68, .82));
  }
  const EDIT = 'services:\n  wiki:\n    image: wiki\n    ports:\n      - "', PORT = ['8080', '9090'];
  const editEl = $('#edit'), savedEl = $('#saved');
  function wayFiles(t) {
    const del = seg(t, .25, .42), add = seg(t, .46, .66);
    const port = add > 0 ? typed(PORT[1], add) : PORT[0].slice(0, 4 - Math.round(del * 4));
    const hl = document.createElement('mark'); hl.textContent = port;
    editEl.replaceChildren(EDIT, hl, ':80"');
    savedEl.style.opacity = String(seg(t, .74, .84));
  }
  const wikiBtn = $('#wiki-btn'), wikiLed = $('#wiki-led'), wikiSt = $('#wiki-st');
  function wayCtr(t) {
    const on = t > .5;
    wikiBtn.classList.toggle('press', t > .36 && !on);
    wikiBtn.textContent = on ? 'Stop' : 'Start';
    wikiLed.classList.toggle('on', on);
    wikiSt.textContent = on ? 'up 1 second' : 'stopped at 03:12';
  }
  const WAYS = [wayTerm, wayScreen, wayFiles, wayCtr];
  let way = -1;
  function setWay(i) {
    if (i === way) return; way = i;
    tabs.forEach((b, k) => b.setAttribute('aria-pressed', String(k === i)));
    tabInk.style.transform = `translateX(${tabs[i].offsetLeft}px) scaleX(${tabs[i].offsetWidth / 100})`;
  }
  function renderWays(p, s) {
    caps(s, p, WAY_CUTS);
    setWay(WAY_CUTS.filter((c) => p >= c).length);
    WAYS.forEach((f, i) => {
      const from = i ? WAY_CUTS[i - 1] : 0, to = WAY_CUTS[i] || 1;
      // each way slides over the one before
      const open = i ? seg(p, from - .02, from + .05, E.inOutCubic) : 1;
      panes[i].style.clipPath = `inset(0 0 0 ${(1 - open) * 100}%)`;
      f(i === 0 ? lerp(.12, 1, seg(p, 0, to - .03)) : seg(p, from + .04, to - .02));
    });
  }
  tabs.forEach((b, i) => b.addEventListener('click', () => {
    if (reduced) { setWay(i); panes.forEach((el, k) => { el.style.clipPath = k === i ? 'none' : 'inset(0 0 0 100%)'; }); return; }
    const mid = lerp(i ? WAY_CUTS[i - 1] : 0, WAY_CUTS[i] || 1, .5);
    scrollTo({ top: waysEl.offsetTop + mid * (waysEl.offsetHeight - innerHeight), behavior: 'smooth' });
  }));

  /* ---- one command, many servers ---- */
  const COMMAND = 'apt upgrade -y';
  const stage = $('#many-stage'), cmdText = $('#cmd-text'), cmdRun = $('#cmd-run');
  // [output, result, when it is done]
  const RUNS = [['12 packages', 'done in 9 s', .78], ['12 packages', 'done in 8 s', .74], ['31 packages', 'done in 24 s', .92], ['3 packages', 'done in 4 s', .68], ['nothing new', 'done in 1 s', .62], ['7 packages', 'disk is full', .85]];
  const tiles = $$('.tile', stage).map((el, i) => {
    const ghost = document.createElement('span'); ghost.className = 'ghost mono'; ghost.textContent = '$ ' + COMMAND; stage.append(ghost);
    return { el, c: $('.c', el), o: $('.o', el), r: $('.r', el), led: $('.led', el), ghost, run: RUNS[i], bad: i === 5 };
  });
  let gk = .78;
  function measure() {
    const o = stage.getBoundingClientRect(), b = cmdText.getBoundingClientRect();
    gk = parseFloat(getComputedStyle(tiles[0].c).fontSize) / parseFloat(getComputedStyle(cmdText).fontSize);
    tiles.forEach((t) => {
      const r = t.c.getBoundingClientRect(), h = t.ghost.offsetHeight;
      t.from = [b.left - o.left, b.top + b.height / 2 - o.top - h / 2];
      t.to = [r.left - o.left, r.top + r.height / 2 - o.top - h / 2];
    });
  }
  function renderMany(p, s) {
    caps(s, p, [.26, .6]);
    cmdText.textContent = typed(COMMAND, seg(p, .02, .18));
    cmdRun.classList.toggle('press', p > .22 && p < .27);
    tiles.forEach((t, i) => {
      const f = seg(p, .26 + i * .025, .44 + i * .025, E.inOutCubic);
      const [ax, ay] = t.from, [bx, by] = t.to;
      t.ghost.style.opacity = f > 0 && f < 1 ? 1 : 0;
      t.ghost.style.transform = `translate(${lerp(ax, bx, f)}px,${lerp(ay, by, f)}px) scale(${lerp(1, gk, f)})`;
      t.c.style.opacity = f >= 1 ? 1 : 0;
      const end = t.run[2], work = seg(p, .46 + i * .025, end), done = p >= end;
      t.o.textContent = work > 0 ? (done || work > .5 ? t.run[0] : 'reading lists' + '.'.repeat(1 + Math.floor(work * 12) % 3)) : '\u00a0';
      t.r.textContent = done ? t.run[1] : '\u00a0';
      t.el.classList.toggle('ok', done && !t.bad); t.el.classList.toggle('bad', done && t.bad);
      t.led.classList.toggle('bad', done && t.bad); t.led.classList.toggle('on', !(done && t.bad));
    });
  }

  /* ---- where the password goes ---- */
  const SECRET = 'sunny-otter-47', CIPHER = '9f2a77c0e1b45d';
  const GLYPHS = '#%&*+=<>?/\\[]_ABCDEFGHJKLMNPRSTUVWXYZ0123456789';
  function scramble(from, to, t, seed) {
    if (t <= 0) return from; if (t >= 1) return to;
    const n = Math.max(from.length, to.length); let out = '';
    for (let i = 0; i < n; i++) out += i / n < t * 1.2 - .2 ? (to[i] || '') : GLYPHS[(i * 7 + seed + Math.floor(t * 40)) % GLYPHS.length];
    return out;
  }
  const v = {}; ['pw', 'form', 'open', 'btn', 'lines', 'in', 'dial', 'core', 'enc', 'host', 'hs', 'key', 'only', 'up1', 'up2'].forEach((k) => { v[k] = $('#v-' + k); });
  const vLines = $$('text', v.lines);
  function renderVault(p, s) {
    caps(s, p, [.4, .7]);
    // saved: the password drops into the mark and is scrambled on the way
    const drop = seg(p, .18, .34, E.inOutCubic);
    v.pw.textContent = p < .18 ? typed(SECRET, seg(p, .02, .14)) : scramble(SECRET, CIPHER, seg(p, .18, .28), 3);
    v.pw.classList.toggle('enc', drop > .3);
    v.pw.style.transform = `translate(${lerp(0, 53, drop)}px,${lerp(0, 169, drop)}px)`;
    v.pw.style.opacity = String(1 - seg(p, .31, .35));
    const lock = seg(p, .3, .42, E.inOutCubic);
    const open = seg(p, .5, .58, E.inOutCubic);
    v.dial.style.transform = `rotate(${lock * 218 - open * 38}deg)`;
    v.in.style.transform = `rotate(${-lock * 180}deg)`;
    v.core.style.fill = lock > .5 ? T.gold : T.ink;
    v.enc.style.opacity = String(seg(p, .34, .4));
    // opened: NeoAccess carries the key to the server, the browser only asked
    const form = 1 - seg(p, .36, .42), ask = seg(p, .42, .47) * (1 - seg(p, .68, .72));
    v.form.style.opacity = String(form);
    v.open.style.opacity = String(ask);
    v.btn.style.opacity = p > .49 && p < .53 ? '.6' : '1';
    const key = seg(p, .55, .66, E.inOutCubic);
    v.key.style.opacity = key > 0 && key < 1 ? 1 : 0;
    v.key.style.transform = `translateY(${lerp(54, 182, key)}px)`;
    v.host.classList.toggle('on', key >= 1);
    v.hs.textContent = key >= 1 ? 'signed in' : '';
    // and only text comes back
    const back = seg(p, .7, .8);
    [v.up1, v.up2].forEach((el) => { el.style.opacity = back; el.style.strokeDashoffset = String(-p * 900); });
    v.only.style.opacity = back;
    vLines.forEach((l, i) => { l.style.opacity = seg(p, .76 + i * .06, .8 + i * .06); });
  }

  /* ---- intro statement: words light up as you scroll ---- */
  const sayEl = $('#say'), sayActions = $('#say-actions'), introEl = $('#intro');
  const sayWords = [];
  (function wrap(node) {
    Array.from(node.childNodes).forEach((n) => {
      if (n.nodeType !== 3) { wrap(n); return; }
      const f = document.createDocumentFragment();
      n.textContent.split(/(\s+)/).forEach((t) => {
        if (!t.trim()) { f.append(t); return; }
        const w = document.createElement('span'); w.textContent = t; sayWords.push(w); f.append(w);
      });
      n.replaceWith(f);
    });
  })(sayEl);
  function renderSay(p) {
    sayWords.forEach((w, i) => { const a = .12 + i / sayWords.length * .5; w.style.opacity = lerp(.14, 1, seg(p, a, a + .06)); });
    const b = seg(p, .64, .74, E.outCubic);
    sayActions.style.opacity = b;
    sayActions.style.transform = `translateY(${lerp(16, 0, b)}px)`;
    sayActions.style.visibility = b > 0 ? 'visible' : 'hidden';
  }
  // starts while the section is still sliding in, so it never arrives empty
  function introProgress() {
    const r = introEl.getBoundingClientRect(), lead = innerHeight * .6;
    return clamp((lead - r.top) / (r.height - innerHeight + lead), 0, 1);
  }
  if (!reduced) $('#down').addEventListener('click', (e) => {
    e.preventDefault();
    scrollTo({ top: introEl.offsetTop + innerHeight * .65, behavior: 'smooth' });
  });

  const renders = { say: renderSay, ways: renderWays, many: renderMany, vault: renderVault };

  /* ---- setup track ---- */
  const track = $('#track'), trk = $('#trk'), sli = $$('.slist li');
  function renderTrack() {
    const r = track.getBoundingClientRect();
    const p = clamp((innerHeight * .75 - r.top) / (r.height + innerHeight * .2), 0, 1);
    trk.style.strokeDashoffset = 1000 - p * 1000;
    sli.forEach((li, i) => li.classList.toggle('on', p >= i * .4 + .02));
  }

  /* ---- marquee: drifts, speeds up and leans with scroll velocity ---- */
  const mqRows = $$('[data-mq]').map((el) => ({ el, dir: +el.dataset.mq, x: 0 }));
  let lastY = scrollY, vel = 0;
  function renderMarquee(dt) {
    const dy = scrollY - lastY; lastY = scrollY;
    vel += (dy - vel) * .1;
    mqRows.forEach((r) => {
      const half = r.el.scrollWidth / 2;
      r.x -= r.dir * (40 + Math.abs(vel) * 18) * dt;
      if (r.x < -half) r.x += half; if (r.x > 0) r.x -= half;
      r.el.style.transform = `translate3d(${r.x}px,0,0) skewX(${clamp(-vel * .4, -12, 12)}deg)`;
    });
  }

  /* ---- odometer numbers ---- */
  function odometers() {
    $$('[data-odo]').forEach((el) => {
      const txt = el.dataset.odo; el.setAttribute('aria-label', txt); el.textContent = '';
      const cols = [];
      for (const ch of txt) {
        const col = document.createElement('span'); col.className = 'col'; col.setAttribute('aria-hidden', 'true');
        if (/\d/.test(ch)) {
          for (let k = 0; k < 30; k++) { const s = document.createElement('span'); s.textContent = k % 10; col.appendChild(s); }
          col.dataset.to = 20 + +ch; cols.push(col);
        } else { const s = document.createElement('span'); s.textContent = ch; col.appendChild(s); }
        el.appendChild(col);
      }
      new IntersectionObserver((es, o) => {
        if (!es[0].isIntersecting) return; o.disconnect();
        cols.forEach((c, i) => A.animate(c, { y: ['0em', `-${c.dataset.to}em`], duration: 2200 + i * 250, ease: 'outExpo', delay: i * 90 }));
      }, { threshold: .6 }).observe(el);
    });
  }

  /* ---- headings rise in, char by char ---- */
  function headingReveals() {
    $$('main h2').forEach((h) => {
      h.setAttribute('aria-label', h.textContent.replace(/\s+/g, ' ').trim());
      const sp = A.splitText(h, { chars: { wrap: 'clip' } });
      A.utils.set(sp.chars, { y: '110%' });
      new IntersectionObserver((es, o) => {
        if (!es[0].isIntersecting) return; o.disconnect();
        A.animate(sp.chars, { y: ['110%', '0%'], duration: 1100, delay: A.stagger(14), ease: 'outExpo' });
      }, { threshold: .4 }).observe(h);
    });
  }

  /* ---- magnetic buttons ---- */
  function magnets() {
    if (!matchMedia('(hover: hover) and (pointer: fine)').matches) return;
    $$('.mag').forEach((b) => {
      b.addEventListener('pointermove', (e) => {
        const r = b.getBoundingClientRect();
        b.style.transform = `translate(${(e.clientX - r.left - r.width / 2) * .25}px,${(e.clientY - r.top - r.height / 2) * .35}px)`;
      });
      b.addEventListener('pointerleave', () => { b.style.transform = ''; });
    });
  }

  /* ---- small looping vignettes, played only while visible ---- */
  function whenVisible(el, anim) {
    anim.pause();
    new IntersectionObserver((es) => { es[0].isIntersecting ? anim.play() : anim.pause(); }, { threshold: .3 }).observe(el);
  }

  const SERVERS = [['nas', 'up 83 days', [22, 61, 93]], ['web-1', 'up 12 days', [71, 48, 35]], ['mac-mini', 'up 4 days', [9, 83, 57]]];
  const meters = $$('#viz-stats .meter').map((el) => ({ el, bar: $('i', el), num: $('b', el), v: 0 }));
  function setMeter(m, val) { m.v = val; m.bar.style.transform = `scaleX(${val / 100})`; m.num.textContent = Math.round(val) + '%'; m.el.classList.toggle('hot', val > 90); }
  function vignettes() {
    const stats = A.createTimeline({ loop: true });
    SERVERS.forEach(([name, up, vals], step) => {
      const at = step * 2800;
      stats.call(() => { $('#st-name').textContent = name; $('#st-up').textContent = up; }, at);
      const from = SERVERS[(step + 2) % 3][2];
      meters.forEach((m, i) => {
        const o = { v: from[i] };
        stats.add(o, { v: [from[i], vals[i]], duration: 1300, ease: 'inOutCubic', onUpdate: () => setMeter(m, o.v) }, at + i * 90);
      });
    });
    stats.add({}, { duration: 1 }, 8400);
    whenVisible($('#viz-stats'), stats);

    const wake = A.createTimeline({ loop: true, loopDelay: 1500 });
    wake.call(() => { $('#w-txt').textContent = 'asleep'; }, 0)
      .add('#w-lit', { opacity: 0, duration: 400 }, 0).add('#w-zz', { opacity: [0, 1], duration: 600 }, 200)
      .add('#w-btn', { scale: [1, .7, 1], duration: 450, ease: 'inOutQuad' }, 1500)
      .add('#viz-wake .arc', { opacity: [0, 1, 0], duration: 900, delay: A.stagger(180), ease: 'inOutQuad' }, 1700)
      .add('#w-zz', { opacity: 0, duration: 200 }, 2800)
      .add('#w-lit', { opacity: [0, .9, .2, .9], duration: 700, ease: 'linear' }, 2900)
      .call(() => { $('#w-txt').textContent = 'awake'; }, 3000);
    whenVisible($('#viz-wake'), wake);

    const ask = A.createTimeline({ loop: true, loopDelay: 2600, defaults: { ease: 'outExpo' } });
    ask.add('#ask-a', { opacity: 0, duration: 200 }, 0)
      .add('#viz-ask .q', { opacity: [0, 1], y: [10, 0], duration: 900 }, 200)
      .add('#ask-card', { opacity: [0, 1], y: [14, 0], duration: 900 }, 1100)
      .add('#ask-yes', { scale: [1, .88, 1], duration: 420, ease: 'inOutQuad' }, 2900)
      .add('#ask-card', { opacity: 0, y: -10, duration: 500 }, 3300)
      .add('#ask-a', { opacity: [0, 1], y: [10, 0], duration: 900 }, 3700);
    whenVisible($('#viz-ask'), ask);

    const modes = $$('#modes span'), pill = $('#modes .pill');
    const mt = A.createTimeline({ loop: true });
    modes.forEach((m, step) => {
      mt.call(() => {
        A.animate(pill, { x: m.offsetLeft - 4, width: m.offsetWidth, duration: 700, ease: 'outElastic(1, .7)' });
        modes.forEach((el) => el.classList.toggle('on', el === m));
      }, step * 1400);
    });
    mt.add({}, { duration: 1 }, modes.length * 1400);
    whenVisible($('#modes'), mt);

    const cta = A.createTimeline({ autoplay: false, defaults: { ease: 'outExpo' } });
    cta.add('#c-in', { rotate: [-265, 0], opacity: [0, 1], duration: 1600 }, 0)
      .add('#c-dial', { rotate: [-360, 0], scale: [.6, 1], opacity: [0, 1], duration: 2000 }, 100)
      .add('#c-core', { scale: [0, 1], duration: 900, ease: 'outBack(2.5)' }, 600);
    new IntersectionObserver((es, o) => { if (es[0].isIntersecting) { cta.play(); o.disconnect(); } }, { threshold: .5 }).observe($('#cta-mark'));
  }

  /* =============== MAIN LOOP =============== */
  let lastT = performance.now();
  function frame(now) {
    const dt = Math.min(.05, (now - lastT) / 1000); lastT = now;
    if (heroEl.getBoundingClientRect().bottom > 0 && !document.hidden) renderHero(dt);
    renderMarquee(dt);
    scenes.forEach((s) => {
      const tgt = s.name === 'say' ? introProgress() : progressOf(s.el);
      s.cur += (tgt - s.cur) * .14;
      if (Math.abs(tgt - s.cur) < .0005) s.cur = tgt;
      if (s.cur !== s.last) { renders[s.name](s.cur, s); s.last = s.cur; }
    });
    renderTrack();
    requestAnimationFrame(frame);
  }

  /* =============== BOOT =============== */
  // with reduced motion the beam stands still
  const still = () => { if (reduced) { hero.power = 1; hero.dial = 62; dialEl.style.rotate = '62deg'; placeMark(0); for (let i = 0; i < 60; i++) drawField(1 / 20); } };
  function refresh() { readTheme(); T.card = getComputedStyle(document.documentElement).getPropertyValue('--card').trim(); paintSprites(); }
  const relayout = () => { layout(); placeMark(hero.cur); measure(); way = -1; scenes.forEach((s) => { s.last = -1; }); still(); };
  refresh(); relayout();
  addEventListener('resize', relayout);
  // the canvas and the measured positions need the real font
  document.fonts.ready.then(() => { relayout(); if (reduced) setWay(0); });
  lightMq.addEventListener('change', () => { refresh(); relayout(); });

  if (reduced) {
    // every scene in its finished state
    scenes.forEach((s) => renders[s.name](1, s));
    setWay(0); panes.forEach((el, i) => { el.style.clipPath = i ? 'inset(0 0 0 100%)' : 'none'; });
    SERVERS[0][2].forEach((val, i) => setMeter(meters[i], val));
    $('#ask-a').style.display = 'none'; $('#w-lit').style.opacity = .9; $('#w-zz').style.opacity = 0; $('#w-txt').textContent = 'awake';
    trk.style.strokeDashoffset = 0; sli.forEach((li) => li.classList.add('on'));
    $$('[data-odo]').forEach((el) => { el.textContent = el.dataset.odo; });
    $('#modes span').classList.add('on'); $('#modes .pill').style.width = $('#modes span').offsetWidth + 'px';
    return;
  }
  intro();
  vignettes();
  odometers();
  headingReveals();
  magnets();
  requestAnimationFrame(frame);
})();
