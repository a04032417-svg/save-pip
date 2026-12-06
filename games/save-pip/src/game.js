/* Save Pip! — draw one line to protect Pip. Client: rendering, input, UI, progression, platform bridge. */
(() => {
'use strict';
const { Sim, W, H, HERO_R, HERO_HH, BEE_R, INK_T, DT, strokeLength } = window.DRSim;
const LEVELS = window.DR_LEVELS;               // [{id:'1-1', world, ...}]
const WORLDS = [1, 2, 3];
const cv = document.getElementById('c');
const ctx = cv.getContext('2d');

// ---------------- layout ----------------
let DPR = 1, VW = 0, VH = 0, S = 30, OX = 0, OY = 0, UI = 1;
function resize() {
  DPR = Math.min(2, window.devicePixelRatio || 1);
  VW = window.innerWidth; VH = window.innerHeight;
  cv.width = Math.round(VW * DPR); cv.height = Math.round(VH * DPR);
  UI = Math.max(0.62, Math.min(1.5, Math.min(VW, VH * 0.8) / 520));
  frameLevel();
  staticLayer = null; bgLayer = null;
}
// Fit the camera to the part of the level that matters (Pip, hives, platforms, solution space).
function frameLevel() {
  const top = 100 * UI, bottom = 20 * UI, side = 12 * UI;
  let x0 = 0, x1 = W, y0 = 0, y1 = H;
  if (typeof level !== 'undefined' && level) {
    const h = level.hero; x0 = h.x - 2.6; x1 = h.x + 2.6; y0 = h.y - 1.7; y1 = h.y + 3.6;
    const inc = (x, y, m = 1.2) => { x0 = Math.min(x0, x - m); x1 = Math.max(x1, x + m); if (y !== null) { y0 = Math.min(y0, y - m); y1 = Math.max(y1, y + m); } };
    for (const v of level.hives) inc(v.x, v.y, 1.4);
    for (const b of level.blocks) inc(b.x, b.y, b.w / 2 + 0.6);
    for (const r of level.rocks) inc(r.x, null, 0.8);
    for (const z of level.noDraw) inc(z.x, z.y, Math.max(z.w, z.h) / 2 + 0.5);
    for (const p of level.ref.pts) inc(p[0], p[1], 1.0);
    x0 = Math.max(-1.5, x0); x1 = Math.min(W + 1.5, x1); y0 = Math.max(-0.5, y0); y1 = Math.min(H + 1, y1);
  }
  const aw = VW - side * 2, ah = VH - top - bottom;
  S = Math.min(aw / (x1 - x0), ah / (y1 - y0), Math.min(VW, VH) / 7.5);
  OX = side + aw / 2 - ((x0 + x1) / 2) * S;
  OY = top + ah / 2 + ((y0 + y1) / 2) * S;
}
window.addEventListener('resize', resize);
const sx = (x) => OX + x * S, sy = (y) => OY - y * S;
const wx = (px) => (px - OX) / S, wy = (py) => (OY - py) / S;

// ---------------- helpers ----------------
const TAU = Math.PI * 2;
const clamp = (v, a, b) => (v < a ? a : v > b ? b : v);
const lerp = (a, b, t) => a + (b - a) * t;
const ease = (t) => 1 - Math.pow(1 - clamp(t, 0, 1), 3);
const FONT = (px, w = 800) => `${w} ${Math.round(px)}px "Baloo 2", "Nunito", system-ui, -apple-system, "Segoe UI", Roboto, Arial, sans-serif`;
let rngState = 12345; const rnd = () => ((rngState = (rngState * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff);

// ---------------- localization ----------------
const L = {
  en: { play: 'PLAY', levels: 'LEVELS', w1: 'Sunny Meadow', w2: 'Rocky Canyon', w3: 'Night Forest', done: 'PIP IS SAFE!', oops: 'OOPS!', retry: 'RETRY', next: 'NEXT', hint: 'HINT', draw: 'Draw a line to protect Pip!', hold: 'Hold on!', noad: 'Ad not available', free: 'FREE HINT', trace: 'Trace the dotted line', ink: 'INK', close: 'CLOSE CALL!' },
  ar: { play: 'العب', levels: 'المراحل', w1: 'المرج المشمس', w2: 'الوادي الصخري', w3: 'غابة الليل', done: 'بيب بأمان!', oops: 'أوه!', retry: 'أعد', next: 'التالي', hint: 'تلميح', draw: 'ارسم خطًا لتحمي بيب!', hold: 'اصمد!', noad: 'الإعلان غير متاح', free: 'تلميح مجاني', trace: 'ارسم فوق الخط المنقّط', ink: 'الحبر', close: 'نجاة بأعجوبة!' },
  es: { play: 'JUGAR', levels: 'NIVELES', w1: 'Prado Soleado', w2: 'Cañón Rocoso', w3: 'Bosque Nocturno', done: '¡PIP ESTÁ A SALVO!', oops: '¡UPS!', retry: 'REINTENTAR', next: 'SIGUIENTE', hint: 'PISTA', draw: '¡Dibuja una línea para proteger a Pip!', hold: '¡Aguanta!', noad: 'Anuncio no disponible', free: 'PISTA GRATIS', trace: 'Repasa la línea punteada', ink: 'TINTA' },
  pt: { play: 'JOGAR', levels: 'NÍVEIS', w1: 'Prado Ensolarado', w2: 'Cânion Rochoso', w3: 'Floresta Noturna', done: 'PIP ESTÁ SALVO!', oops: 'OPS!', retry: 'DE NOVO', next: 'PRÓXIMO', hint: 'DICA', draw: 'Desenhe uma linha para proteger o Pip!', hold: 'Aguente!', noad: 'Anúncio indisponível', free: 'DICA GRÁTIS', trace: 'Contorne a linha pontilhada', ink: 'TINTA' },
  fr: { play: 'JOUER', levels: 'NIVEAUX', w1: 'Prairie Ensoleillée', w2: 'Canyon Rocheux', w3: 'Forêt de Nuit', done: 'PIP EST SAUVÉ !', oops: 'OUPS !', retry: 'REJOUER', next: 'SUIVANT', hint: 'INDICE', draw: 'Trace une ligne pour protéger Pip !', hold: 'Tiens bon !', noad: 'Pub indisponible', free: 'INDICE GRATUIT', trace: 'Suis la ligne pointillée', ink: 'ENCRE' },
  de: { play: 'SPIELEN', levels: 'LEVEL', w1: 'Sonnige Wiese', w2: 'Felsiger Canyon', w3: 'Nachtwald', done: 'PIP IST SICHER!', oops: 'HOPPLA!', retry: 'NOCHMAL', next: 'WEITER', hint: 'TIPP', draw: 'Zeichne eine Linie, um Pip zu schützen!', hold: 'Halte durch!', noad: 'Werbung nicht verfügbar', free: 'GRATIS-TIPP', trace: 'Fahre die gepunktete Linie nach', ink: 'TINTE' },
  ru: { play: 'ИГРАТЬ', levels: 'УРОВНИ', w1: 'Солнечный луг', w2: 'Скалистый каньон', w3: 'Ночной лес', done: 'ПИП СПАСЁН!', oops: 'УПС!', retry: 'ЕЩЁ РАЗ', next: 'ДАЛЕЕ', hint: 'ПОДСКАЗКА', draw: 'Нарисуй линию, чтобы защитить Пипа!', hold: 'Держись!', noad: 'Реклама недоступна', free: 'БЕСПЛАТНАЯ ПОДСКАЗКА', trace: 'Обведи пунктир', ink: 'ЧЕРНИЛА' },
  tr: { play: 'OYNA', levels: 'BÖLÜMLER', w1: 'Güneşli Çayır', w2: 'Kayalık Kanyon', w3: 'Gece Ormanı', done: 'PIP GÜVENDE!', oops: 'HAY AKSİ!', retry: 'TEKRAR', next: 'SONRAKİ', hint: 'İPUCU', draw: "Pip'i korumak için çizgi çiz!", hold: 'Dayan!', noad: 'Reklam yok', free: 'ÜCRETSİZ İPUCU', trace: 'Noktalı çizgiyi takip et', ink: 'MÜREKKEP' },
  id: { play: 'MAIN', levels: 'LEVEL', w1: 'Padang Cerah', w2: 'Ngarai Berbatu', w3: 'Hutan Malam', done: 'PIP SELAMAT!', oops: 'UPS!', retry: 'ULANGI', next: 'LANJUT', hint: 'PETUNJUK', draw: 'Gambar garis untuk melindungi Pip!', hold: 'Bertahanlah!', noad: 'Iklan tidak tersedia', free: 'PETUNJUK GRATIS', trace: 'Ikuti garis titik-titik', ink: 'TINTA' },
  it: { play: 'GIOCA', levels: 'LIVELLI', w1: 'Prato Soleggiato', w2: 'Canyon Roccioso', w3: 'Foresta Notturna', done: 'PIP È SALVO!', oops: 'OPS!', retry: 'RIPROVA', next: 'AVANTI', hint: 'AIUTO', draw: 'Disegna una linea per proteggere Pip!', hold: 'Resisti!', noad: 'Annuncio non disponibile', free: 'AIUTO GRATIS', trace: 'Ripassa la linea tratteggiata', ink: 'INCHIOSTRO' },
  ja: { play: 'プレイ', levels: 'ステージ', w1: 'ひだまり草原', w2: 'いわの峡谷', w3: 'よるの森', done: 'ピップは無事！', oops: 'あっ！', retry: 'リトライ', next: 'つぎへ', hint: 'ヒント', draw: '線を描いてピップを守ろう！', hold: 'がんばれ！', noad: '広告を表示できません', free: '無料ヒント', trace: '点線をなぞろう', ink: 'インク' },
  zh: { play: '开始', levels: '关卡', w1: '阳光草地', w2: '岩石峡谷', w3: '夜之森林', done: '皮普安全了！', oops: '哎呀！', retry: '重试', next: '下一关', hint: '提示', draw: '画一条线保护皮普！', hold: '坚持住！', noad: '广告暂不可用', free: '免费提示', trace: '沿着虚线画', ink: '墨水' },
};
let LANG = 'en';
const KIDS = { en: ['BOY', 'GIRL'], ar: ['ولد', 'بنت'], es: ['NIÑO', 'NIÑA'], pt: ['MENINO', 'MENINA'], fr: ['GARÇON', 'FILLE'], de: ['JUNGE', 'MÄDCHEN'], ru: ['МАЛЬЧИК', 'ДЕВОЧКА'], tr: ['ERKEK', 'KIZ'], id: ['LAKI-LAKI', 'PEREMPUAN'], it: ['BAMBINO', 'BAMBINA'], ja: ['おとこのこ', 'おんなのこ'], zh: ['男孩', '女孩'] };
const CLOSE = { es: '¡POR POCO!', pt: 'POR POUCO!', fr: 'DE JUSTESSE !', de: 'KNAPP!', ru: 'НА ВОЛОСКЕ!', tr: 'KIL PAYI!', id: 'NYARIS!', it: 'PER UN PELO!', ja: 'ギリギリ！', zh: '好险！' };
for (const k in CLOSE) L[k].close = CLOSE[k];
const T = (k) => (L[LANG] && L[LANG][k]) || L.en[k];
const RTL = () => LANG === 'ar';
function setLang(c) { c = String(c || 'en').toLowerCase().slice(0, 2); LANG = L[c] ? c : 'en'; }
setLang(new URLSearchParams(location.search).get('lang') || navigator.language);

// ---------------- platform bridge ----------------
const B = { ok: false, audioOn: true, paused: false, rewardedOk: false, interOk: false };
let adBusy = false, afterInter = null, rewardCb = null, rewardEarned = false;
const msg = (m) => { try { if (B.ok) window.bridge.platform.sendMessage(m); } catch (e) { /* */ } };
async function initBridge() {
  const br = window.bridge; if (!br) return;
  try {
    await br.initialize(); B.ok = true;
    setLang(new URLSearchParams(location.search).get('lang') || br.platform.language);
    B.audioOn = br.platform.isAudioEnabled !== false; B.paused = !!br.platform.isPaused;
    B.rewardedOk = !!br.advertisement.isRewardedSupported; B.interOk = !!br.advertisement.isInterstitialSupported;
    br.platform.on('audio_state_changed', (v) => { B.audioOn = !!v; applyVolume(); });
    br.platform.on('pause_state_changed', (v) => { B.paused = !!v; applyVolume(); });
    br.advertisement.on('interstitial_state_changed', (s) => {
      if (s === 'loading' || s === 'opened') adBusy = true;
      if (s === 'closed' || s === 'failed') { adBusy = false; const f = afterInter; afterInter = null; if (f) f(); }
      applyVolume();
    });
    br.advertisement.on('rewarded_state_changed', (s) => {
      if (s === 'loading' || s === 'opened') adBusy = true;
      if (s === 'rewarded') rewardEarned = true;
      if (s === 'closed' || s === 'failed') { adBusy = false; const cb = rewardCb; rewardCb = null; if (cb) cb(rewardEarned && s === 'closed'); rewardEarned = false; }
      applyVolume();
    });
  } catch (e) { B.ok = false; }
}
function interstitialThen(next) {
  if (!B.ok || !B.interOk) return next();
  afterInter = next;
  try { window.bridge.advertisement.showInterstitial(); } catch (e) { afterInter = null; return next(); }
  setTimeout(() => { if (afterInter === next && !adBusy) { afterInter = null; next(); } }, 1500);
}
function rewarded(cb) {
  if (!B.ok || !B.rewardedOk) return cb(false);
  rewardCb = cb; rewardEarned = false;
  try { window.bridge.advertisement.showRewarded(); } catch (e) { rewardCb = null; cb(false); }
}

// ---------------- save ----------------
const KEY = 'save_pip_v1';
const save = { stars: {}, sound: true, fails: {}, free: {}, wins: 0, seeds: {}, hat: 0, kid: 'girl' };
async function loadSave() {
  let raw = null;
  try { raw = B.ok ? await window.bridge.storage.get(KEY) : window.localStorage.getItem(KEY); } catch (e) { raw = null; }
  try { const o = typeof raw === 'string' ? JSON.parse(raw) : raw; if (o && typeof o === 'object') Object.assign(save, o); } catch (e) { /* */ }
}
let saveT = 0;
function persist() {
  clearTimeout(saveT);
  saveT = setTimeout(() => { const s = JSON.stringify(save); try { if (B.ok) window.bridge.storage.set(KEY, s).catch(() => {}); else window.localStorage.setItem(KEY, s); } catch (e) { /* */ } }, 200);
}
const levelIndex = (id) => LEVELS.findIndex((l) => l.id === id);
const unlocked = (i) => i === 0 || !!save.stars[LEVELS[i - 1].id];
const totalStars = () => Object.values(save.stars).reduce((a, b) => a + b, 0);

// ---------------- audio ----------------
let AC = null, master = null, musicGain = null, drawOsc = null, drawGain = null, buzzOsc = null, buzzGain = null;
function ensureAudio() {
  if (AC) { if (AC.state === 'suspended') AC.resume().catch(() => {}); return; }
  const A = window.AudioContext || window.webkitAudioContext; if (!A) return;
  AC = new A(); master = AC.createGain(); master.connect(AC.destination);
  musicGain = AC.createGain(); musicGain.gain.value = 0.22; musicGain.connect(master);
  buzzOsc = AC.createOscillator(); buzzOsc.type = 'sawtooth'; buzzOsc.frequency.value = 190;
  const bf = AC.createBiquadFilter(); bf.type = 'bandpass'; bf.frequency.value = 600; bf.Q.value = 2;
  const lfo = AC.createOscillator(); lfo.frequency.value = 28; const lg = AC.createGain(); lg.gain.value = 18; lfo.connect(lg); lg.connect(buzzOsc.frequency);
  buzzGain = AC.createGain(); buzzGain.gain.value = 0; buzzOsc.connect(bf); bf.connect(buzzGain); buzzGain.connect(master); buzzOsc.start(); lfo.start();
  applyVolume();
}
function applyVolume() {
  if (!master) return;
  const on = save.sound && B.audioOn && !B.paused && !adBusy && !document.hidden;
  master.gain.setTargetAtTime(on ? 0.6 : 0, AC.currentTime, 0.03);
}
function tone(f, d, type = 'sine', v = 0.25, slide = 0, delay = 0, dest) {
  if (!AC) return; const t = AC.currentTime + delay, o = AC.createOscillator(), g = AC.createGain();
  o.type = type; o.frequency.setValueAtTime(f, t); if (slide) o.frequency.exponentialRampToValueAtTime(Math.max(30, f + slide), t + d);
  g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(v, t + 0.01); g.gain.exponentialRampToValueAtTime(0.0001, t + d);
  o.connect(g); g.connect(dest || master); o.start(t); o.stop(t + d + 0.03);
}
function thud(v = 0.4) {
  if (!AC) return; const n = Math.floor(AC.sampleRate * 0.25), b = AC.createBuffer(1, n, AC.sampleRate), d = b.getChannelData(0);
  for (let i = 0; i < n; i++) d[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / n, 3);
  const s = AC.createBufferSource(), f = AC.createBiquadFilter(), g = AC.createGain(); f.type = 'lowpass'; f.frequency.value = 420; g.gain.value = v;
  s.buffer = b; s.connect(f); f.connect(g); g.connect(master); s.start();
}
const SFX = {
  click: () => tone(660, 0.06, 'triangle', 0.12),
  place: () => { tone(220, 0.12, 'triangle', 0.25, -80); thud(0.25); },
  win: () => [0, 4, 7, 12, 16].forEach((n, i) => tone(523 * Math.pow(2, n / 12), 0.3, 'triangle', 0.2, 0, i * 0.09)),
  star: (i) => tone(784 * Math.pow(2, i * 4 / 12), 0.25, 'sine', 0.22),
  fail: () => { tone(392, 0.25, 'triangle', 0.22, -120); tone(262, 0.4, 'triangle', 0.2, -90, 0.18); },
  bad: () => tone(160, 0.12, 'square', 0.08),
};
function drawSound(on, len) {
  if (!AC) return;
  if (on && !drawOsc) { drawOsc = AC.createOscillator(); drawOsc.type = 'triangle'; drawGain = AC.createGain(); drawGain.gain.value = 0.0001; drawOsc.connect(drawGain); drawGain.connect(master); drawOsc.start(); drawGain.gain.setTargetAtTime(0.06, AC.currentTime, 0.02); }
  if (drawOsc) drawOsc.frequency.setTargetAtTime(260 + len * 55, AC.currentTime, 0.03);
  if (!on && drawOsc) { const o = drawOsc, g = drawGain; g.gain.setTargetAtTime(0.0001, AC.currentTime, 0.03); setTimeout(() => { try { o.stop(); } catch (e) { /* */ } }, 200); drawOsc = null; drawGain = null; }
}
// gentle generative music per world
const MUSIC = { 1: [0, 4, 7, 9, 12], 2: [0, 3, 5, 7, 10], 3: [0, 2, 3, 7, 8] };
let beatT = 0, beatN = 0;
function musicTick(dt, world, intensity) {
  if (!AC || !save.sound) return;
  beatT -= dt; if (beatT > 0) return;
  beatT = 0.42 - intensity * 0.12; beatN++;
  const sc = MUSIC[world] || MUSIC[1], root = world === 2 ? 196 : world === 3 ? 174.6 : 261.6;
  if (beatN % 8 === 0) [0, 2, 4].forEach((k) => tone(root / 2 * Math.pow(2, sc[k] / 12), 3.2, 'sine', 0.05, 0, 0, musicGain));
  if (rnd() < 0.55 + intensity * 0.3) tone(root * Math.pow(2, sc[Math.floor(rnd() * sc.length)] / 12) * (rnd() < 0.2 ? 2 : 1), 0.35, 'triangle', 0.06 + intensity * 0.03, 0, 0, musicGain);
}

// ---------------- photoreal assets (optional; game falls back to vector art) ----------------
const ART = { img: {}, head: {}, ok: false };
async function loadArt() {
  try {
    let man = null, src = (f) => 'assets/' + f;
    if (window.DR_ASSETS) { man = window.DR_ASSETS.manifest; src = (f) => window.DR_ASSETS.files[f]; }
    else { const r = await fetch('assets/manifest.json'); if (r.ok) man = await r.json(); }
    if (!man) return;
    const want = [];
    for (const k in man.sprites) { want.push([k, man.sprites[k].file]); if (man.sprites[k].head) ART.head[k] = man.sprites[k].head; }
    for (const k in man.textures) want.push(['tx_' + k, man.textures[k]]);
    for (const k in man.backgrounds) want.push(['bg_' + k, man.backgrounds[k][0]]);
    await Promise.all(want.map(([k, f]) => new Promise((res) => { const im = new Image(); im.onload = () => { ART.img[k] = im; res(); }; im.onerror = () => res(); im.src = src(f); })));
    ART.ok = !!ART.img.bg_w1; ART.grain = makeGrain();
  } catch (e) { /* vector fallback */ }
}
function makeGrain() { const c = document.createElement('canvas'); c.width = c.height = 128; const g = c.getContext('2d'), d = g.createImageData(128, 128); for (let i = 0; i < d.data.length; i += 4) { const v = 110 + Math.random() * 145; d.data[i] = d.data[i + 1] = d.data[i + 2] = v; d.data[i + 3] = 255; } g.putImageData(d, 0, 0); return c; }
const kidSprite = (pose) => ART.img[`${save.kid}_${pose}`] || ART.img[`${save.kid}_idle`];
function drawKid(x, footY, pose, flip, t, dance) {
  const im = kidSprite(pose); if (!im) return false;
  const h = (HERO_HH * 2 + HERO_R * 2) * S * (pose === 'scared' ? 0.92 : 1.08), w = h * im.width / im.height, br = 1 + Math.sin(t * 2.4) * 0.008;
  ctx.fillStyle = 'rgba(0,0,0,0.28)'; ctx.beginPath(); ctx.ellipse(x, footY, w * 0.42, h * 0.045, 0, 0, TAU); ctx.fill();
  ctx.save(); ctx.translate(x, footY); ctx.rotate(dance); ctx.scale(flip ? -1 : 1, br); ctx.drawImage(im, -w / 2, -h, w, h);
  // the hat the player unlocked with golden seeds, placed on the face found in this pose (manifest "head")
  const hk = HATS[save.hat], hi = hk && hk !== 'none' && ART.img['hat_' + hk], hd = ART.head[save.kid + '_' + pose], fit = HAT_FIT[hk];
  if (hi && hd && fit) { const fw = hd[2] * w, hw = fw * fit[0], hh = hw * hi.height / hi.width; ctx.translate(-w / 2 + hd[0] * w, -h + hd[1] * h); ctx.rotate(hd[3] || 0); ctx.drawImage(hi, -hw / 2 + fit[2] * fw, fit[1] * fw - hh, hw, hh); }
  ctx.restore();
  return true;
}
function drawSprite(key, x, y, w, ang, flipX) {
  const im = ART.img[key]; if (!im) return false;
  const h = w * im.height / im.width; ctx.save(); ctx.translate(x, y); if (ang) ctx.rotate(ang); if (flipX) ctx.scale(-1, 1); ctx.drawImage(im, -w / 2, -h / 2, w, h); ctx.restore(); return true;
}

// ---------------- scenery ----------------
const THEME = {
  1: { sky: ['#8fd3ff', '#e9f8ff'], hill: ['#9fdc7c', '#7cc860'], ground: '#5aa846', soil: '#7a5536', top: '#86d35f', block: '#b98a5a', blockTop: '#d9ac78', ink: '#2d2a4a' },
  2: { sky: ['#ffb07a', '#ffe7c2'], hill: ['#e09763', '#c97a4c'], ground: '#b4693f', soil: '#8c4d2c', top: '#d58a55', block: '#8e5a3c', blockTop: '#b87a52', ink: '#2c1f2e' },
  3: { sky: ['#1b2050', '#4a3f7d'], hill: ['#2b3466', '#232a55'], ground: '#2f5b5c', soil: '#203a3f', top: '#4f8a7b', block: '#5a5f8a', blockTop: '#7f86b8', ink: '#0d0f1f' },
};
let bgLayer = null, staticLayer = null, staticFor = null;
function makeLayer() { const c = document.createElement('canvas'); c.width = cv.width; c.height = cv.height; const g = c.getContext('2d'); g.setTransform(DPR, 0, 0, DPR, 0, 0); return [c, g]; }
function buildBg(world) {
  const th = THEME[world];
  const [c, g] = makeLayer();
  const photo = ART.img['bg_w' + world];
  if (photo) {
    const sc = Math.max(VW / photo.width, VH / photo.height) * 1.04, w = photo.width * sc, h = photo.height * sc;
    g.filter = 'blur(1.2px) saturate(1.08)'; g.drawImage(photo, (VW - w) / 2, (VH - h) / 2, w, h); g.filter = 'none';
    const vg = g.createRadialGradient(VW / 2, VH / 2, Math.min(VW, VH) * 0.35, VW / 2, VH / 2, Math.max(VW, VH) * 0.75); vg.addColorStop(0, 'rgba(0,0,0,0)'); vg.addColorStop(1, 'rgba(0,0,0,0.32)'); g.fillStyle = vg; g.fillRect(0, 0, VW, VH);
    bgLayer = { c, world }; return;
  }
  const gr = g.createLinearGradient(0, 0, 0, VH); gr.addColorStop(0, th.sky[0]); gr.addColorStop(1, th.sky[1]); g.fillStyle = gr; g.fillRect(0, 0, VW, VH);
  if (world === 3) { // stars + moon
    for (let i = 0; i < 90; i++) { g.fillStyle = `rgba(255,255,255,${0.3 + rnd() * 0.6})`; const r = rnd() * 1.6 + 0.4; g.beginPath(); g.arc(rnd() * VW, rnd() * VH * 0.6, r, 0, TAU); g.fill(); }
    const mx = VW * 0.8, my = VH * 0.16, mr = 34 * UI; const mg = g.createRadialGradient(mx, my, mr * 0.2, mx, my, mr * 3); mg.addColorStop(0, 'rgba(255,250,220,0.5)'); mg.addColorStop(1, 'rgba(255,250,220,0)'); g.fillStyle = mg; g.fillRect(0, 0, VW, VH);
    g.fillStyle = '#fff6d8'; g.beginPath(); g.arc(mx, my, mr, 0, TAU); g.fill();
  } else {
    const sunx = world === 2 ? VW * 0.25 : VW * 0.82, suny = VH * 0.15, sr = 40 * UI;
    const sg = g.createRadialGradient(sunx, suny, sr * 0.3, sunx, suny, sr * 4); sg.addColorStop(0, 'rgba(255,255,220,0.8)'); sg.addColorStop(1, 'rgba(255,255,220,0)'); g.fillStyle = sg; g.fillRect(0, 0, VW, VH);
    g.fillStyle = world === 2 ? '#fff1c9' : '#fffbe0'; g.beginPath(); g.arc(sunx, suny, sr, 0, TAU); g.fill();
  }
  // two layers of hills / mesas / pines
  for (let layer = 0; layer < 2; layer++) {
    const base = VH * (0.62 + layer * 0.1), amp = 40 * UI * (1.4 - layer * 0.4);
    g.fillStyle = th.hill[layer]; g.globalAlpha = 0.55 + layer * 0.35; g.beginPath(); g.moveTo(0, VH);
    for (let x = 0; x <= VW + 10; x += 8) {
      let y;
      if (world === 2) { const k = Math.floor((x + layer * 300) / (160 * UI)); y = base - (k % 3 === 0 ? amp * 1.6 : k % 3 === 1 ? amp * 0.6 : amp * 1.1); }
      else if (world === 3) { const k = ((x + layer * 57) % (46 * UI)) / (46 * UI); y = base - amp * 0.5 - (k < 0.5 ? k : 1 - k) * amp * 3.2; }
      else y = base - Math.sin(x / (170 * UI) + layer * 2) * amp - Math.sin(x / (63 * UI) + layer) * amp * 0.3;
      g.lineTo(x, y);
    }
    g.lineTo(VW, VH); g.closePath(); g.fill(); g.globalAlpha = 1;
  }
  bgLayer = { c, world };
}
function buildStatic(level) {
  const th = THEME[level.world];
  const [c, g] = makeLayer();
  if (!bgLayer || bgLayer.world !== level.world) buildBg(level.world);
  g.drawImage(bgLayer.c, 0, 0, VW, VH);
  // ground: fill below chain down to the screen bottom
  for (const poly of level.ground) {
    const pts = []; for (let i = 0; i < poly.length; i += 2) pts.push([sx(poly[i]), sy(poly[i + 1])]);
    const ext = [[-50, pts[0][1]], ...pts, [VW + 50, pts[pts.length - 1][1]]];
    const soil = ART.img['tx_w' + level.world + '_soil'], top = ART.img['tx_w' + level.world + '_top'];
    let gr = g.createLinearGradient(0, OY - 2 * S, 0, VH); gr.addColorStop(0, th.ground); gr.addColorStop(0.25, th.soil); gr.addColorStop(1, th.soil);
    if (soil) { gr = g.createPattern(soil, 'repeat'); gr.setTransform(new DOMMatrix().scale(S * 2.2 / soil.width)); }
    g.fillStyle = gr; g.beginPath(); g.moveTo(ext[0][0], VH + 10); for (const p of ext) g.lineTo(p[0], p[1]); g.lineTo(VW + 50, VH + 10); g.closePath(); g.fill();
    if (top) { const tp = g.createPattern(top, 'repeat'); tp.setTransform(new DOMMatrix().scale(S * 1.6 / top.width)); g.strokeStyle = tp; g.lineWidth = Math.max(6, 0.34 * S); } else { g.strokeStyle = th.top; g.lineWidth = Math.max(4, 0.22 * S); } g.lineJoin = 'round'; g.lineCap = 'round'; g.beginPath(); ext.forEach((p, i) => (i ? g.lineTo(p[0], p[1]) : g.moveTo(p[0], p[1]))); g.stroke();
    // pebbles / grass tufts
    g.save(); g.beginPath(); g.moveTo(ext[0][0], VH + 10); for (const p of ext) g.lineTo(p[0], p[1]); g.lineTo(VW + 50, VH + 10); g.closePath(); g.clip();
    for (let i = 0; i < 70; i++) { const x = rnd() * VW, y = OY + rnd() * (VH - OY + 20) - S * 0.2; g.fillStyle = 'rgba(0,0,0,0.08)'; g.beginPath(); g.ellipse(x, y, (2 + rnd() * 5) * UI, (1.5 + rnd() * 3) * UI, 0, 0, TAU); g.fill(); }
    g.restore();
    if (level.world !== 2) {
      g.strokeStyle = level.world === 3 ? 'rgba(140,220,190,0.55)' : 'rgba(60,140,40,0.75)'; g.lineWidth = Math.max(1.5, 0.05 * S);
      for (let i = 0; i < ext.length - 1; i++) {
        const [ax, ay] = ext[i], [bx, by] = ext[i + 1], n = Math.floor(Math.hypot(bx - ax, by - ay) / (9 * UI));
        for (let k = 0; k < n; k++) { const t = (k + rnd()) / n, x = lerp(ax, bx, t), y = lerp(ay, by, t), h = (4 + rnd() * 6) * UI; g.beginPath(); g.moveTo(x, y); g.quadraticCurveTo(x + (rnd() - 0.5) * 6, y - h * 0.6, x + (rnd() - 0.5) * 5, y - h); g.stroke(); }
      }
    }
  }
  for (const b of level.blocks) {
    g.save(); g.translate(sx(b.x), sy(b.y)); g.rotate(-(b.a || 0));
    const w = b.w * S, h = b.h * S, r = Math.min(h / 2, 8 * UI);
    g.fillStyle = 'rgba(0,0,0,0.18)'; rr(g, -w / 2 + 3, -h / 2 + 4, w, h, r); g.fill();
    const bt = ART.img['tx_w' + level.world + '_soil'];
    if (bt) { const pt = g.createPattern(bt, 'repeat'); pt.setTransform(new DOMMatrix().scale(S * 2.2 / bt.width)); g.fillStyle = pt; } else g.fillStyle = th.block;
    rr(g, -w / 2, -h / 2, w, h, r); g.fill();
    const tt = ART.img['tx_w' + level.world + '_top'];
    if (tt) { const pt = g.createPattern(tt, 'repeat'); pt.setTransform(new DOMMatrix().scale(S * 1.6 / tt.width)); g.fillStyle = pt; } else g.fillStyle = th.blockTop;
    rr(g, -w / 2, -h / 2, w, h * 0.38, r); g.fill();
    g.restore();
  }
  for (const s of level.spikes) {
    const ax = sx(s.x1), ay = sy(s.y1), bx = sx(s.x2), by = sy(s.y2), n = Math.max(3, Math.round(Math.hypot(bx - ax, by - ay) / (0.22 * S)));
    for (let i = 0; i < n; i++) {
      const x0 = lerp(ax, bx, i / n), y0 = lerp(ay, by, i / n), x1 = lerp(ax, bx, (i + 1) / n), y1 = lerp(ay, by, (i + 1) / n), mx = (x0 + x1) / 2, my = (y0 + y1) / 2 - 0.32 * S;
      const sp = ART.img.spike; if (sp) { const w = Math.hypot(x1 - x0, y1 - y0) * 1.15, h = Math.max(0.36 * S, w * sp.height / sp.width); g.drawImage(sp, mx - w / 2, (y0 + y1) / 2 - h + 0.03 * S, w, h); continue; }
      const gr = g.createLinearGradient(x0, my, x1, y1); gr.addColorStop(0, '#f2f4f8'); gr.addColorStop(1, '#8a93a6');
      g.fillStyle = gr; g.beginPath(); g.moveTo(x0, y0); g.lineTo(mx, my); g.lineTo(x1, y1); g.closePath(); g.fill();
      g.strokeStyle = 'rgba(200,40,60,0.7)'; g.lineWidth = 1; g.stroke();
    }
  }
  for (const z of level.noDraw) drawNoDraw(g, z);
  for (const h of level.hives) drawHive(g, h);
  staticLayer = { c, id: level.id };
}
function rr(g, x, y, w, h, r) { g.beginPath(); g.moveTo(x + r, y); g.arcTo(x + w, y, x + w, y + h, r); g.arcTo(x + w, y + h, x, y + h, r); g.arcTo(x, y + h, x, y, r); g.arcTo(x, y, x + w, y, r); g.closePath(); }
function drawNoDraw(g, z) {
  const x = sx(z.x), y = sy(z.y), w = z.w * S, h = z.h * S;
  g.save(); g.fillStyle = 'rgba(90,90,120,0.28)';
  for (let i = 0; i < 5; i++) { g.beginPath(); g.ellipse(x + (i - 2) * w * 0.2, y + Math.sin(i * 1.7) * h * 0.12, w * 0.24, h * 0.55, 0, 0, TAU); g.fill(); }
  g.beginPath(); g.rect(x - w / 2, y - h / 2, w, h); g.clip();
  g.strokeStyle = 'rgba(220,60,80,0.45)'; g.lineWidth = 2;
  for (let k = -w; k < w; k += 10 * UI) { g.beginPath(); g.moveTo(x - w / 2 + k, y + h / 2); g.lineTo(x - w / 2 + k + h, y - h / 2); g.stroke(); }
  g.restore();
}
function drawHive(g, hv) {
  const x = sx(hv.x), y = sy(hv.y), r = 0.62 * S;
  const im = ART.img.hive; if (im) { const w = r * 2.4, h = w * im.height / im.width; g.drawImage(im, x - w / 2, y - h * 0.55, w, h); return; }
  g.strokeStyle = '#6b4a2b'; g.lineWidth = Math.max(2, 0.06 * S); g.beginPath(); g.moveTo(x, y - r * 1.1); g.lineTo(x, y - r * 2.2); g.stroke();
  for (let i = 0; i < 4; i++) {
    const yy = y - r * 0.75 + i * r * 0.5, ww = r * (0.75 + Math.sin((i + 0.5) / 4 * Math.PI) * 0.45);
    const gr = g.createLinearGradient(x - ww, yy, x + ww, yy); gr.addColorStop(0, '#d9932c'); gr.addColorStop(0.5, '#ffd36b'); gr.addColorStop(1, '#c97f1f');
    g.fillStyle = gr; g.beginPath(); g.ellipse(x, yy, ww, r * 0.3, 0, 0, TAU); g.fill();
  }
  g.fillStyle = '#3b240f'; g.beginPath(); g.ellipse(x, y + r * 0.15, r * 0.22, r * 0.18, 0, 0, TAU); g.fill();
}

// ---------------- characters ----------------
const pipCache = new Map();
function pipBody(r) {
  const k = Math.round(r); let c = pipCache.get(k); if (c) return c;
  c = document.createElement('canvas'); c.width = c.height = Math.ceil(k * 2 + 6); const g = c.getContext('2d'), m = c.width / 2;
  const gr = g.createRadialGradient(m - k * 0.35, m - k * 0.4, k * 0.1, m, m, k); gr.addColorStop(0, '#fff4dc'); gr.addColorStop(0.7, '#ffd89a'); gr.addColorStop(1, '#f2b46a');
  g.fillStyle = gr; g.beginPath(); g.arc(m, m, k, 0, TAU); g.fill(); g.strokeStyle = 'rgba(160,90,30,0.35)'; g.lineWidth = k * 0.06; g.stroke();
  pipCache.set(k, c); return c;
}
function drawHat(r, hat) {
  if (hat === 'cap') { ctx.fillStyle = '#ff4d6d'; ctx.beginPath(); ctx.arc(0, -r * 0.62, r * 0.62, Math.PI, 0); ctx.fill(); ctx.fillRect(0, -r * 0.7, r * 0.95, r * 0.14); }
  else if (hat === 'crown') { ctx.fillStyle = '#ffd23f'; ctx.beginPath(); ctx.moveTo(-r * 0.5, -r * 0.7); ctx.lineTo(-r * 0.5, -r * 1.15); ctx.lineTo(-r * 0.25, -r * 0.92); ctx.lineTo(0, -r * 1.25); ctx.lineTo(r * 0.25, -r * 0.92); ctx.lineTo(r * 0.5, -r * 1.15); ctx.lineTo(r * 0.5, -r * 0.7); ctx.closePath(); ctx.fill(); ctx.fillStyle = '#ff4d6d'; ctx.beginPath(); ctx.arc(0, -r * 0.85, r * 0.08, 0, TAU); ctx.fill(); }
  else if (hat === 'flower') { for (let i = 0; i < 5; i++) { const a = i / 5 * TAU; ctx.fillStyle = '#ff8fc7'; ctx.beginPath(); ctx.arc(r * 0.45 + Math.cos(a) * r * 0.16, -r * 0.75 + Math.sin(a) * r * 0.16, r * 0.12, 0, TAU); ctx.fill(); } ctx.fillStyle = '#ffd23f'; ctx.beginPath(); ctx.arc(r * 0.45, -r * 0.75, r * 0.1, 0, TAU); ctx.fill(); }
  else if (hat === 'wizard') { ctx.fillStyle = '#5b4bd6'; ctx.beginPath(); ctx.moveTo(-r * 0.6, -r * 0.65); ctx.lineTo(r * 0.15, -r * 1.65); ctx.lineTo(r * 0.6, -r * 0.65); ctx.closePath(); ctx.fill(); ctx.fillStyle = '#ffd23f'; ctx.beginPath(); ctx.arc(0, -r * 1.0, r * 0.08, 0, TAU); ctx.fill(); }
  else if (hat === 'bow') { ctx.fillStyle = '#ff4d9d'; ctx.beginPath(); ctx.moveTo(r * 0.3, -r * 0.8); ctx.lineTo(r * 0.0, -r * 1.0); ctx.lineTo(r * 0.0, -r * 0.6); ctx.closePath(); ctx.moveTo(r * 0.3, -r * 0.8); ctx.lineTo(r * 0.6, -r * 1.0); ctx.lineTo(r * 0.6, -r * 0.6); ctx.closePath(); ctx.fill(); }
}
function drawPip(x, y, r, mood, look, t, squash, opt = {}) {
  ctx.save(); ctx.translate(x, y);
  ctx.scale(1 + squash, 1 / (1 + squash));
  ctx.fillStyle = 'rgba(0,0,0,0.16)'; ctx.beginPath(); ctx.ellipse(0, r * 0.95, r * 0.85, r * 0.18, 0, 0, TAU); ctx.fill();
  // sprout
  if (!opt.noLeaf) {
  ctx.strokeStyle = '#3f9a3a'; ctx.lineWidth = r * 0.09; ctx.beginPath(); ctx.moveTo(0, -r * 0.92); ctx.quadraticCurveTo(r * 0.05, -r * 1.25, r * 0.02, -r * 1.35); ctx.stroke();
  ctx.fillStyle = '#6fd25a'; ctx.beginPath(); ctx.ellipse(r * 0.22, -r * 1.36, r * 0.24, r * 0.12, -0.5 + Math.sin(t * 3) * 0.15, 0, TAU); ctx.fill();
  ctx.beginPath(); ctx.ellipse(-r * 0.16, -r * 1.3, r * 0.18, r * 0.1, 0.6 - Math.sin(t * 3) * 0.15, 0, TAU); ctx.fill();
  }
  // body (cached sprite)
  const pb = pipBody(r); ctx.drawImage(pb, -pb.width / 2, -pb.height / 2);
  if (opt.hat && opt.hat !== 'none') drawHat(r, opt.hat);
  // cheeks
  ctx.fillStyle = 'rgba(255,120,120,0.35)'; ctx.beginPath(); ctx.ellipse(-r * 0.55, r * 0.2, r * 0.16, r * 0.1, 0, 0, TAU); ctx.ellipse(r * 0.55, r * 0.2, r * 0.16, r * 0.1, 0, 0, TAU); ctx.fill();
  // eyes
  const blink = ((t % 3.2) < 0.12 && mood !== 'dead') || mood === 'yawn';
  for (const s of [-1, 1]) {
    const ex = s * r * 0.33, ey = -r * 0.12;
    if (mood === 'dead') { ctx.strokeStyle = '#2d2a4a'; ctx.lineWidth = r * 0.09; ctx.beginPath(); ctx.moveTo(ex - r * 0.12, ey - r * 0.12); ctx.lineTo(ex + r * 0.12, ey + r * 0.12); ctx.moveTo(ex + r * 0.12, ey - r * 0.12); ctx.lineTo(ex - r * 0.12, ey + r * 0.12); ctx.stroke(); continue; }
    if (mood === 'happy') { ctx.strokeStyle = '#2d2a4a'; ctx.lineWidth = r * 0.09; ctx.lineCap = 'round'; ctx.beginPath(); ctx.arc(ex, ey + r * 0.05, r * 0.13, Math.PI * 1.1, Math.PI * 1.9); ctx.stroke(); continue; }
    ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.ellipse(ex, ey, r * 0.2, blink ? r * 0.03 : r * (mood === 'scared' ? 0.26 : 0.23), 0, 0, TAU); ctx.fill();
    if (!blink) { ctx.fillStyle = '#2d2a4a'; ctx.beginPath(); ctx.arc(ex + look.x * r * 0.08, ey + look.y * r * 0.08, r * (mood === 'scared' ? 0.08 : 0.11), 0, TAU); ctx.fill(); ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(ex + look.x * r * 0.08 - r * 0.04, ey + look.y * r * 0.08 - r * 0.05, r * 0.035, 0, TAU); ctx.fill(); }
    if (mood === 'scared') { ctx.strokeStyle = '#2d2a4a'; ctx.lineWidth = r * 0.06; ctx.beginPath(); ctx.moveTo(ex - s * r * 0.18, ey - r * 0.36); ctx.lineTo(ex + s * r * 0.06, ey - r * 0.29); ctx.stroke(); }
  }
  // mouth
  ctx.strokeStyle = '#2d2a4a'; ctx.fillStyle = '#7a2b3a'; ctx.lineWidth = r * 0.07; ctx.lineCap = 'round';
  if (mood === 'happy') { ctx.beginPath(); ctx.arc(0, r * 0.18, r * 0.28, 0.1, Math.PI - 0.1); ctx.closePath(); ctx.fill(); }
  else if (mood === 'yawn') { ctx.beginPath(); ctx.ellipse(0, r * 0.35, r * 0.16, r * 0.2, 0, 0, TAU); ctx.fill(); }
  else if (mood === 'scared') { ctx.beginPath(); ctx.ellipse(0, r * 0.35, r * 0.1, r * 0.13 + Math.sin(t * 30) * r * 0.02, 0, 0, TAU); ctx.fill(); }
  else if (mood === 'dead') { ctx.beginPath(); ctx.moveTo(-r * 0.15, r * 0.38); ctx.quadraticCurveTo(0, r * 0.25, r * 0.15, r * 0.38); ctx.stroke(); }
  else { ctx.beginPath(); ctx.arc(0, r * 0.22, r * 0.14, 0.2, Math.PI - 0.2); ctx.stroke(); }
  if (opt.sweat) { ctx.fillStyle = '#7fd3ff'; ctx.beginPath(); ctx.moveTo(r * 0.78, -r * 0.55); ctx.quadraticCurveTo(r * 0.98, -r * 0.2, r * 0.78, -r * 0.15); ctx.quadraticCurveTo(r * 0.6, -r * 0.2, r * 0.78, -r * 0.55); ctx.fill(); }
  ctx.restore();
}
function drawBee(x, y, ang, t, k, type) {
  const key = type === 'b' ? 'bee_big' : type === 's' ? 'bee_sneaky' : 'bee';
  if (ART.img[key]) { const w = BEE_R * S * (type === 'b' ? 5.2 : 3.6), flip = Math.cos(ang) < 0; drawSprite(key, x, y + Math.sin(t * 40 + k) * 1.2, w, flip ? ang - Math.PI : ang, flip); return; }
  const r = BEE_R * S * 1.25 * (type === 'b' ? 1.6 : 1);
  ctx.save(); ctx.translate(x, y); ctx.rotate(ang);
  const flap = Math.sin(t * 60 + k) * 0.5;
  ctx.fillStyle = 'rgba(255,255,255,0.75)';
  ctx.beginPath(); ctx.ellipse(-r * 0.1, -r * 0.9, r * 0.55, r * 0.32, -0.6 + flap, 0, TAU); ctx.fill();
  ctx.beginPath(); ctx.ellipse(-r * 0.1, r * 0.9, r * 0.55, r * 0.32, 0.6 - flap, 0, TAU); ctx.fill();
  ctx.fillStyle = '#ffcf2e'; ctx.beginPath(); ctx.ellipse(0, 0, r * 1.15, r * 0.82, 0, 0, TAU); ctx.fill();
  if (type === 'b') { ctx.fillStyle = '#e8a317'; ctx.beginPath(); ctx.ellipse(0, 0, r * 1.15, r * 0.82, 0, 0, TAU); ctx.fill(); }
  ctx.save(); ctx.clip(); ctx.fillStyle = type === 's' ? '#5b2a86' : '#2b2233'; for (const o of [-0.35, 0.15]) ctx.fillRect(o * r - r * 0.13, -r, r * 0.26, r * 2); ctx.restore();
  ctx.fillStyle = '#2b2233'; ctx.beginPath(); ctx.moveTo(-r * 1.15, 0); ctx.lineTo(-r * 1.55, -r * 0.12); ctx.lineTo(-r * 1.55, r * 0.12); ctx.fill();
  if (type === 's') { ctx.fillStyle = '#5b2a86'; ctx.fillRect(r * 0.35, -r * 0.42, r * 0.7, r * 0.28); }
  ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(r * 0.62, -r * 0.22, r * 0.24, 0, TAU); ctx.fill();
  ctx.fillStyle = '#111'; ctx.beginPath(); ctx.arc(r * 0.7, -r * 0.2, r * 0.12, 0, TAU); ctx.fill();
  ctx.strokeStyle = '#111'; ctx.lineWidth = Math.max(1, r * 0.12); ctx.beginPath(); ctx.moveTo(r * 0.4, -r * 0.55); ctx.lineTo(r * 0.85, -r * 0.4); ctx.stroke();
  ctx.restore();
}
const rockShapes = new Map();
function drawRock(x, y, r, ang, key, bouncy) {
  if (drawSprite(bouncy ? 'ball' : (key && key.__v ? 'rock_1' : 'rock_0'), x, y, r * 2.25, -ang)) return;
  let sp = rockShapes.get(key);
  if (!sp || sp.r !== Math.round(r)) {
    const c = document.createElement('canvas'), R0 = Math.round(r); c.width = c.height = R0 * 2 + 8; const g = c.getContext('2d'), m = c.width / 2;
    const gr = g.createRadialGradient(m - R0 * 0.3, m - R0 * 0.35, R0 * 0.1, m, m, R0 * 1.1);
    if (bouncy) { gr.addColorStop(0, '#ffb3d1'); gr.addColorStop(1, '#d6457f'); g.fillStyle = gr; g.beginPath(); g.arc(m, m, R0, 0, TAU); g.fill(); g.strokeStyle = 'rgba(255,255,255,0.7)'; g.lineWidth = R0 * 0.14; g.beginPath(); g.arc(m, m, R0 * 0.6, 0.3, 2.2); g.stroke(); }
    else { gr.addColorStop(0, '#b7aca3'); gr.addColorStop(1, '#6d625c'); g.fillStyle = gr; g.beginPath(); for (let i = 0; i < 9; i++) { const a = i / 9 * TAU, k = 0.86 + rnd() * 0.22; g.lineTo(m + Math.cos(a) * R0 * k, m + Math.sin(a) * R0 * k); } g.closePath(); g.fill(); g.fillStyle = 'rgba(60,50,45,0.35)'; g.beginPath(); g.arc(m + R0 * 0.25, m + R0 * 0.2, R0 * 0.18, 0, TAU); g.arc(m - R0 * 0.3, m + R0 * 0.05, R0 * 0.1, 0, TAU); g.fill(); }
    sp = { c, r: Math.round(r) }; rockShapes.set(key, sp);
  }
  ctx.save(); ctx.translate(x, y); ctx.rotate(-ang); ctx.drawImage(sp.c, -sp.c.width / 2, -sp.c.height / 2); ctx.restore();
}
function drawSeed(x, y, r, a, outline) {
  if (!outline && ART.img.seed) { ctx.globalAlpha = a; drawSprite('seed', x, y, r * 2.6, 0.3); ctx.globalAlpha = 1; return; }
  ctx.save(); ctx.globalAlpha = a; ctx.translate(x, y);
  const gr = ctx.createRadialGradient(-r * 0.3, -r * 0.4, r * 0.1, 0, 0, r * 1.2); gr.addColorStop(0, '#fff3b0'); gr.addColorStop(1, '#e0a10a');
  ctx.fillStyle = outline ? 'rgba(0,0,0,0.15)' : gr; ctx.beginPath(); ctx.ellipse(0, 0, r * 0.75, r, 0.35, 0, TAU); ctx.fill();
  if (!outline) { ctx.strokeStyle = '#b37800'; ctx.lineWidth = r * 0.12; ctx.beginPath(); ctx.moveTo(-r * 0.2, -r * 0.6); ctx.quadraticCurveTo(r * 0.1, 0, -r * 0.1, r * 0.6); ctx.stroke(); }
  ctx.restore();
}
function inkPath(pts, toScreen) { ctx.beginPath(); pts.forEach((p, i) => { const x = toScreen ? sx(p.x) : p.x, y = toScreen ? sy(p.y) : p.y; if (i) ctx.lineTo(x, y); else ctx.moveTo(x, y); }); }
function drawInk(pts, color, width, glow) {
  if (!pts || pts.length < 2) return;
  ctx.lineCap = 'round'; ctx.lineJoin = 'round';
  ctx.strokeStyle = 'rgba(0,0,0,0.18)'; ctx.lineWidth = width; ctx.save(); ctx.translate(2, 3); inkPath(pts); ctx.stroke(); ctx.restore();
  if (glow) { ctx.strokeStyle = glow; ctx.lineWidth = width * 1.8; inkPath(pts); ctx.stroke(); }
  ctx.strokeStyle = color; ctx.lineWidth = width; inkPath(pts); ctx.stroke();
  if (ART.grain) { ctx.save(); ctx.globalCompositeOperation = 'multiply'; ctx.globalAlpha = 0.55; ctx.strokeStyle = ctx.createPattern(ART.grain, 'repeat'); ctx.lineWidth = width; inkPath(pts); ctx.stroke(); ctx.restore(); }
  ctx.strokeStyle = 'rgba(255,255,255,0.28)'; ctx.lineWidth = width * 0.25; ctx.save(); ctx.translate(-width * 0.18, -width * 0.18); inkPath(pts); ctx.stroke(); ctx.restore();
}

// ---------------- game state ----------------
let scene = 'title';      // title | levels | play | intro
let viewWorld = 1, li = 0, level = null, sim = null, drawing = null, outcome = null, outcomeT = 0, slowmo = 1, shake = 0;
let parts = [], hint = null, hintT = 0, toast = '', toastT = 0, clock = 0, introT = 0, sessionT = 0, winsThisSession = 0, tutorial = 0, failsHere = 0;
const rockVel = new Map();
let ghost = null, ghostFor = -1, idleT = 0, replay = null, mainSim = null, leafGone = false, bubble = null, emojiT = 0;
const seedCount = () => Object.keys(save.seeds).length;
const HATS = ['none', 'cap', 'flower', 'crown', 'wizard', 'bow'];
// hat size and seat, in face widths: [width, bottom edge below the face top, sideways shift]
const HAT_FIT = { cap: [1.25, 0.42, 0], flower: [1.35, 0.36, 0], crown: [0.9, 0.05, 0], wizard: [1.45, 0.4, 0], bow: [0.62, 0.0, 0.33] };
const hatsUnlocked = () => Math.min(HATS.length, 1 + Math.floor(seedCount() / 3));
function loadLevel(i) {
  if (i !== li) { ghost = null; }
  li = clamp(i, 0, LEVELS.length - 1); level = LEVELS[li]; ghostFor = li; idleT = 0; replay = null; mainSim = null; leafGone = false; bubble = null;
  sim = new Sim(level); drawing = null; outcome = null; outcomeT = 0; slowmo = 1; parts = []; hint = null; hintT = 0; rockVel.clear();
  staticLayer = null; if (!bgLayer || bgLayer.world !== level.world) bgLayer = null;
  tutorial = li < 2 ? 1 : 0;
  frameLevel();
  failsHere = save.fails[level.id] || 0;
  scene = 'play'; msg('gameplay_started');
}
function retry() { loadLevel(li); }
function showHint() { hint = level.ref.pts.map((p) => ({ x: p[0], y: p[1] })); hintT = 0; }
function finishStroke() {
  if (!drawing) return;
  drawSound(false, 0);
  const ok = sim.placeStroke(drawing.pts);
  if (ok) { sim.notes = drawing.notes; bubble = { e: '😨', t: 0 }; SFX.place(); burst(sx(drawing.pts[drawing.pts.length - 1].x), sy(drawing.pts[drawing.pts.length - 1].y), '#ffffff', 8, 120); tutorial = 0; }
  else { SFX.bad(); toast = T('draw'); toastT = 1.6; }
  drawing = null;
}
function starsFor(ink) { return ink <= level.stars[0] ? 3 : ink <= level.stars[1] ? 2 : 1; }
function onOutcome(st) {
  outcome = { st, t: 0, stars: st === 'won' ? starsFor(sim.inkLen) : 0 };
  msg('gameplay_stopped');
  if (st === 'won') {
    const notes = (sim.notes || []).slice(0, 18); notes.forEach((f, i) => tone(f * 2, 0.24, 'sine', 0.11, 0, 0.25 + i * 0.085, master)); setTimeout(() => SFX.win(), 300 + notes.length * 85); confetti();
    if (sim.gold && sim.gold.taken) save.seeds[level.id] = 1;
    outcome.panelAt = 0.6; bubble = { e: outcome.stars === 3 ? '😎' : '😊', t: 0 };
    if (sim.closest.d < 0.22) { outcome.replay = true; outcome.panelAt = 99; }
    const prev = save.stars[level.id] || 0; save.stars[level.id] = Math.max(prev, outcome.stars); save.wins++; winsThisSession++;
    save.fails[level.id] = 0; persist();
  } else {
    SFX.fail(); shake = 14; slowmo = 0.25; ghost = sim.inkPts ? sim.inkPts.slice() : null; leafGone = true;
    const hp0 = sim.hero.getPosition(); parts.push({ x: sx(hp0.x), y: sy(hp0.y) - HERO_R * S * 1.35, vx: 30, vy: -60, life: 2.2, max: 2.2, c: '#6fd25a', s: HERO_R * S * 0.5, g: 2, rot: 0 });
    save.fails[level.id] = (save.fails[level.id] || 0) + 1; failsHere = save.fails[level.id]; persist();
  }
}

// ---------------- particles ----------------
function burst(x, y, color, n, spd) { for (let i = 0; i < n; i++) { const a = rnd() * TAU, v = spd * (0.3 + rnd()); parts.push({ x, y, vx: Math.cos(a) * v, vy: Math.sin(a) * v, life: 0.6, max: 0.6, c: color, s: 3 + rnd() * 4, g: 0 }); } }
function confetti() { const cols = ['#ff5d73', '#ffd23f', '#3bceac', '#5b8cff', '#c77dff']; for (let i = 0; i < 90; i++) parts.push({ x: VW * rnd(), y: -20 - rnd() * VH * 0.3, vx: (rnd() - 0.5) * 120, vy: 120 + rnd() * 160, life: 3, max: 3, c: cols[i % 5], s: 5 + rnd() * 5, g: 1, rot: rnd() * TAU }); }

// ---------------- update ----------------
function update(dt) {
  clock += dt; sessionT += dt;
  if (toastT > 0) toastT -= dt;
  if (shake > 0) shake = Math.max(0, shake - dt * 40);
  for (let i = parts.length - 1; i >= 0; i--) { const p = parts[i]; p.life -= dt; if (p.life <= 0) { parts.splice(i, 1); continue; } p.x += p.vx * dt; p.y += p.vy * dt; if (p.g === 2) { p.vy += 160 * dt; p.vx = Math.sin(p.life * 5) * 50; p.rot += dt * 3; } else if (p.g) { p.vx *= 0.99; p.rot += dt * 6; } else { p.vx *= 0.92; p.vy *= 0.92; } }
  if (scene !== 'play') { musicTick(dt, viewWorld, 0); if (buzzGain) buzzGain.gain.setTargetAtTime(0, AC.currentTime, 0.1); return; }
  hintT += dt; if (bubble) bubble.t += dt;
  if (sim.state === 'ready' && !drawing) idleT += dt;
  if (replay) { updateReplay(dt); return; }
  if (outcome && outcome.replay && outcome.t > 0.7) startReplay();
  for (const h of sim.hits.splice(0)) { burst(sx(h.x), sy(h.y), '#fff6b0', 3, 90); }
  let intensity = 0;
  if (sim.state === 'running' || (outcome && outcome.st === 'lost' && outcome.t < 1.2)) {
    if (sim.state !== 'running' && outcome && outcome.st === 'lost' && rnd() < slowmo) sim.world.step(DT, 8, 3);
    if (sim.state === 'running') {
      const steps = slowmo < 1 ? (rnd() < slowmo ? 1 : 0) : Math.max(1, Math.round(dt / DT));
      for (let i = 0; i < steps && sim.state === 'running'; i++) sim.step();
      if (sim.state !== 'running' && !outcome) onOutcome(sim.state);
      if (sim.gold && sim.gold.taken && !sim.gold.fx) { sim.gold.fx = 1; burst(sx(sim.gold.x), sy(sim.gold.y), '#ffd23f', 18, 220); [0, 7, 12].forEach((n, i) => tone(880 * Math.pow(2, n / 12), 0.2, 'sine', 0.16, 0, i * 0.06)); }
    }
    const hp = sim.hero.getPosition(); let near = 9;
    for (const b of sim.bees) { const p = b.b.getPosition(); near = Math.min(near, Math.hypot(p.x - hp.x, p.y - hp.y)); }
    for (const r of sim.rocks) {
      const p = r.b.getPosition(), v = r.b.getLinearVelocity(), k = r.b; near = Math.min(near, Math.hypot(p.x - hp.x, p.y - hp.y));
      const pv = rockVel.get(k); if (pv && Math.hypot(v.x - pv.x, v.y - pv.y) > 4) { thud(0.35); shake = Math.max(shake, 6); burst(sx(p.x), sy(p.y - r.r), '#c9b8a8', 8, 140); }
      rockVel.set(k, { x: v.x, y: v.y });
    }
    intensity = clamp(1.6 - near / 2, 0, 1);
    if (buzzGain) buzzGain.gain.setTargetAtTime(sim.bees.length && sim.state === 'running' ? 0.02 + intensity * 0.08 : 0, AC.currentTime, 0.08);
  } else if (buzzGain) buzzGain.gain.setTargetAtTime(0, AC.currentTime, 0.1);
  if (outcome && outcome.st === 'won' && outcome.t < 3) { for (const b of sim.bees) { const v = b.b.getLinearVelocity(); b.b.setLinearVelocity({ x: v.x * 0.95, y: Math.min(6, v.y + 0.4) }); } sim.world.step(DT, 8, 3); }
  if (outcome) { outcome.t += dt; if (outcome.st === 'lost' && outcome.t > 0.9) slowmo = 1; }
  musicTick(dt, level.world, intensity);
}

function noteForY(y) { const P = [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]; const k = clamp(Math.round((y - level.hero.y + 0.5) / 0.4), 0, P.length - 1); return 196 * Math.pow(2, P[k] / 12); }
// Near-miss replay: re-run the same deterministic attempt and show the closest moment in slow motion.
function startReplay() {
  outcome.replay = false; mainSim = sim;
  const r = new Sim(level); r.placeStroke(mainSim.inkPts.map((v) => ({ x: v.x, y: v.y })));
  const from = Math.max(0, mainSim.closest.t - 1.1);
  while (r.state === 'running' && r.t < from) r.step();
  replay = { sim: r, until: mainSim.closest.t + 0.45, acc: 0, z: 1, t: 0, c: mainSim.closest };
  sim = r;
}
function updateReplay(dt) {
  replay.t += dt; replay.acc += dt * 0.45;
  while (replay.acc >= DT && sim.state === 'running' && sim.t < replay.until) { sim.step(); replay.acc -= DT; }
  replay.z = lerp(replay.z, 1.7, 1 - Math.pow(0.05, dt));
  for (const h of sim.hits.splice(0)) burst(sx(h.x), sy(h.y), '#fff6b0', 3, 90);
  if (sim.t >= replay.until || sim.state !== 'running' || replay.t > 4) { sim = mainSim; replay = null; outcome.panelAt = outcome.t + 0.2; }
}

// ---------------- UI buttons ----------------
let buttons = [];
const pointer = { x: -1, y: -1, down: false };
function button(id, cx, cy, w, h, color, label, onTap, opt = {}) {
  const x = cx - w / 2, y = cy - h / 2, hov = pointer.x > x && pointer.x < x + w && pointer.y > y && pointer.y < y + h;
  const sc = hov && pointer.down ? 0.94 : opt.pulse ? 1 + Math.sin(clock * 5) * 0.035 : 1;
  ctx.save(); ctx.translate(cx, cy); ctx.scale(sc, sc);
  ctx.fillStyle = 'rgba(0,0,0,0.22)'; rr(ctx, -w / 2, -h / 2 + h * 0.09, w, h, h * 0.32); ctx.fill();
  ctx.fillStyle = opt.disabled ? '#9aa0b4' : color; rr(ctx, -w / 2, -h / 2, w, h, h * 0.32); ctx.fill();
  ctx.fillStyle = 'rgba(255,255,255,0.22)'; rr(ctx, -w / 2 + 3, -h / 2 + 3, w - 6, h * 0.42, h * 0.25); ctx.fill();
  if (opt.icon) opt.icon(label ? (RTL() ? w / 2 - h * 0.55 : -w / 2 + h * 0.55) : 0, 0, h * 0.26);
  if (label) text(label, opt.icon ? (RTL() ? -h * 0.25 : h * 0.25) : 0, h * 0.02, h * 0.4, '#fff', 'center', 900, 1, true);
  if (opt.badge) { ctx.fillStyle = '#ff4d6d'; ctx.beginPath(); ctx.arc(w / 2 - 4, -h / 2 + 4, h * 0.2, 0, TAU); ctx.fill(); }
  ctx.restore();
  buttons.push({ id, x, y, w, h, onTap, disabled: opt.disabled });
}
function text(str, x, y, px, color, align = 'center', weight = 800, alpha = 1, outline = false) {
  ctx.globalAlpha = alpha; ctx.font = FONT(px, weight); ctx.textAlign = align; ctx.textBaseline = 'middle'; ctx.direction = RTL() ? 'rtl' : 'ltr';
  if (outline) { ctx.lineJoin = 'round'; ctx.strokeStyle = 'rgba(30,20,60,0.35)'; ctx.lineWidth = px * 0.16; ctx.strokeText(str, x, y + px * 0.04); }
  ctx.fillStyle = color; ctx.fillText(str, x, y); ctx.globalAlpha = 1;
}
const IC = {
  play: (x, y, s) => { ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.moveTo(x - s * 0.6, y - s); ctx.lineTo(x + s, y); ctx.lineTo(x - s * 0.6, y + s); ctx.closePath(); ctx.fill(); },
  retry: (x, y, s) => { ctx.strokeStyle = '#fff'; ctx.lineWidth = s * 0.38; ctx.lineCap = 'round'; ctx.beginPath(); ctx.arc(x, y, s, -0.4, Math.PI * 1.55); ctx.stroke(); ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.moveTo(x + s * 1.2, y - s * 0.9); ctx.lineTo(x + s * 1.25, y + s * 0.05); ctx.lineTo(x + s * 0.35, y - s * 0.3); ctx.fill(); },
  back: (x, y, s) => { ctx.strokeStyle = '#fff'; ctx.lineWidth = s * 0.42; ctx.lineCap = 'round'; ctx.lineJoin = 'round'; const d = RTL() ? -1 : 1; ctx.beginPath(); ctx.moveTo(x + s * 0.5 * d, y - s); ctx.lineTo(x - s * 0.5 * d, y); ctx.lineTo(x + s * 0.5 * d, y + s); ctx.stroke(); },
  bulb: (x, y, s) => { ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(x, y - s * 0.25, s * 0.75, 0, TAU); ctx.fill(); ctx.fillRect(x - s * 0.35, y + s * 0.4, s * 0.7, s * 0.45); },
  film: (x, y, s) => { ctx.fillStyle = '#fff'; rr(ctx, x - s, y - s * 0.7, s * 1.4, s * 1.4, s * 0.25); ctx.fill(); ctx.beginPath(); ctx.moveTo(x + s * 0.5, y); ctx.lineTo(x + s * 1.1, y - s * 0.6); ctx.lineTo(x + s * 1.1, y + s * 0.6); ctx.closePath(); ctx.fill(); },
  sound: (x, y, s) => { ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.moveTo(x - s, y - s * 0.4); ctx.lineTo(x - s * 0.4, y - s * 0.4); ctx.lineTo(x + s * 0.2, y - s); ctx.lineTo(x + s * 0.2, y + s); ctx.lineTo(x - s * 0.4, y + s * 0.4); ctx.lineTo(x - s, y + s * 0.4); ctx.fill(); ctx.strokeStyle = '#fff'; ctx.lineWidth = s * 0.22; ctx.beginPath(); if (save.sound) { ctx.arc(x + s * 0.3, y, s * 0.6, -0.9, 0.9); ctx.stroke(); } else { ctx.moveTo(x + s * 0.5, y - s * 0.5); ctx.lineTo(x + s * 1.2, y + s * 0.5); ctx.moveTo(x + s * 1.2, y - s * 0.5); ctx.lineTo(x + s * 0.5, y + s * 0.5); ctx.stroke(); } },
  lock: (x, y, s) => { ctx.fillStyle = 'rgba(255,255,255,0.9)'; rr(ctx, x - s, y - s * 0.2, s * 2, s * 1.4, s * 0.3); ctx.fill(); ctx.strokeStyle = 'rgba(255,255,255,0.9)'; ctx.lineWidth = s * 0.35; ctx.beginPath(); ctx.arc(x, y - s * 0.2, s * 0.6, Math.PI, 0); ctx.stroke(); },
};
function star(x, y, r, filled, a = 1) {
  ctx.save(); ctx.globalAlpha = a; ctx.translate(x, y); ctx.beginPath();
  for (let i = 0; i < 10; i++) { const rad = i % 2 ? r * 0.45 : r, an = -Math.PI / 2 + i * Math.PI / 5; ctx.lineTo(Math.cos(an) * rad, Math.sin(an) * rad); }
  ctx.closePath(); ctx.fillStyle = filled ? '#ffd23f' : 'rgba(255,255,255,0.25)'; ctx.fill();
  ctx.lineWidth = r * 0.12; ctx.strokeStyle = filled ? '#e8a317' : 'rgba(0,0,0,0.15)'; ctx.stroke(); ctx.restore();
}

// ---------------- render ----------------
function render() {
  buttons = [];
  ctx.setTransform(DPR, 0, 0, DPR, 0, 0);
  if (scene === 'play') renderPlay();
  else renderMenu();
  for (const p of parts) { ctx.globalAlpha = clamp(p.life / p.max, 0, 1); ctx.fillStyle = p.c; if (p.g) { ctx.save(); ctx.translate(p.x, p.y); ctx.rotate(p.rot); ctx.fillRect(-p.s / 2, -p.s / 4, p.s, p.s / 2); ctx.restore(); } else { ctx.beginPath(); ctx.arc(p.x, p.y, p.s * 0.5, 0, TAU); ctx.fill(); } }
  ctx.globalAlpha = 1;
  if (toastT > 0) { const a = clamp(toastT, 0, 1); ctx.fillStyle = `rgba(20,16,40,${0.65 * a})`; ctx.font = FONT(20 * UI); const w = ctx.measureText(toast).width + 40 * UI; rr(ctx, VW / 2 - w / 2, VH - 86 * UI, w, 44 * UI, 22 * UI); ctx.fill(); text(toast, VW / 2, VH - 64 * UI, 20 * UI, '#fff', 'center', 800, a); }
}
function renderPlay() {
  if (!bgLayer || bgLayer.world !== level.world) buildBg(level.world);
  if (!staticLayer || staticLayer.id !== level.id) buildStatic(level);
  ctx.save();
  if (shake > 0) ctx.translate((rnd() - 0.5) * shake, (rnd() - 0.5) * shake);
  if (ART.ok) ctx.translate(Math.sin(clock * 0.7) * 1.4 + Math.sin(clock * 1.9) * 0.6, Math.cos(clock * 0.9) * 1.1);
  if (replay) { const zx = sx(replay.c.x), zy = sy(replay.c.y); ctx.translate(zx, zy); ctx.scale(replay.z, replay.z); ctx.translate(-zx, -zy); }
  ctx.drawImage(staticLayer.c, 0, 0, VW, VH);
  const th = THEME[level.world];
  // rock warnings before/while waiting
  for (const s of sim.spawners) if (s.kind === 'rock' && !s.made) {
    const x = sx(s.x), y = Math.max(sy(Math.min(s.y, H + 0.2)), 70 * UI), a = 0.5 + 0.5 * Math.sin(clock * 6);
    ctx.fillStyle = `rgba(255,80,60,${0.25 + a * 0.5})`; ctx.beginPath(); ctx.moveTo(x, y + 14 * UI); ctx.lineTo(x - 11 * UI, y - 6 * UI); ctx.lineTo(x + 11 * UI, y - 6 * UI); ctx.closePath(); ctx.fill();
    ctx.strokeStyle = `rgba(255,80,60,${0.15 + a * 0.25})`; ctx.setLineDash([4 * UI, 6 * UI]); ctx.lineWidth = 2; ctx.beginPath(); ctx.moveTo(x, y + 18 * UI); ctx.lineTo(x, sy(level.hero.y + 1)); ctx.stroke(); ctx.setLineDash([]);
  }
  // fans: housing + animated wind streaks
  for (const f of level.fans || []) {
    const dx = Math.cos(f.dir), dy = Math.sin(f.dir), hx = sx(f.x - dx * f.w / 2), hy = sy(f.y - dy * f.h / 2), rad = 0.42 * S;
    ctx.strokeStyle = 'rgba(255,255,255,0.35)'; ctx.lineWidth = 2 * UI; ctx.lineCap = 'round';
    for (let i = 0; i < 6; i++) { const k = ((clock * 1.2 + i / 6) % 1), off = (i - 2.5) / 3 * f.h * 0.4, x0 = f.x - dx * f.w / 2 + dx * f.w * k - dy * off, y0 = f.y - dy * f.h / 2 + dy * f.h * k + dx * off; ctx.globalAlpha = Math.sin(k * Math.PI) * 0.8; ctx.beginPath(); ctx.moveTo(sx(x0), sy(y0)); ctx.lineTo(sx(x0 + dx * 0.4), sy(y0 + dy * 0.4)); ctx.stroke(); }
    ctx.globalAlpha = 1;
    if (drawSprite('fan', hx, hy, rad * 2.8, 0, dx < 0)) continue;
    ctx.fillStyle = '#5d6b8a'; ctx.beginPath(); ctx.arc(hx, hy, rad, 0, TAU); ctx.fill();
    ctx.save(); ctx.translate(hx, hy); ctx.rotate(clock * 14); ctx.fillStyle = '#cfe3ff'; for (let i = 0; i < 4; i++) { ctx.rotate(TAU / 4); ctx.beginPath(); ctx.ellipse(rad * 0.45, 0, rad * 0.45, rad * 0.16, 0, 0, TAU); ctx.fill(); } ctx.restore();
  }
  // seesaw planks
  for (const pk of sim.planks) {
    const p = pk.b.getPosition(), a = pk.b.getAngle(), w = pk.w * S, h = 0.22 * S;
    ctx.strokeStyle = '#7a5a3a'; ctx.lineWidth = 0.1 * S; ctx.beginPath(); ctx.moveTo(sx(p.x), sy(p.y)); ctx.lineTo(sx(p.x) - 0.35 * S, sy(p.y) + 0.7 * S); ctx.moveTo(sx(p.x), sy(p.y)); ctx.lineTo(sx(p.x) + 0.35 * S, sy(p.y) + 0.7 * S); ctx.stroke();
    if (ART.img.plank) { drawSprite('plank', sx(p.x), sy(p.y), w * 1.04, -a); ctx.fillStyle = '#5d4a3a'; ctx.beginPath(); ctx.arc(sx(p.x), sy(p.y), 0.09 * S, 0, TAU); ctx.fill(); continue; }
    ctx.save(); ctx.translate(sx(p.x), sy(p.y)); ctx.rotate(-a); ctx.fillStyle = '#c8935b'; rr(ctx, -w / 2, -h / 2, w, h, h / 2); ctx.fill(); ctx.fillStyle = 'rgba(255,255,255,0.25)'; rr(ctx, -w / 2, -h / 2, w, h * 0.4, h / 2); ctx.fill(); ctx.restore();
    ctx.fillStyle = '#5d4a3a'; ctx.beginPath(); ctx.arc(sx(p.x), sy(p.y), 0.09 * S, 0, TAU); ctx.fill();
  }
  // ghost of the previous attempt
  if (ghost && ghostFor === li && sim.state === 'ready') { ctx.globalAlpha = 0.22; drawInk(ghost.map((v) => ({ x: sx(v.x), y: sy(v.y) })), th.ink, INK_T * 2 * S); ctx.globalAlpha = 1; }
  // hint path
  if (hint && sim.state === 'ready') {
    ctx.setLineDash([2, 12 * UI]); ctx.lineCap = 'round'; ctx.strokeStyle = 'rgba(255,255,255,0.95)'; ctx.lineWidth = INK_T * 2 * S * 0.9; inkPath(hint, true); ctx.stroke(); ctx.setLineDash([]);
    const k = (hintT * 0.6) % 1, n = hint.length - 1, idx = Math.floor(k * n), f = k * n - idx, p = hint[idx], q = hint[Math.min(n, idx + 1)];
    drawHand(sx(lerp(p.x, q.x, f)), sy(lerp(p.y, q.y, f)));
  }
  // tutorial hand on first levels
  if (tutorial && !hint && sim.state === 'ready' && !drawing) {
    const pts = level.ref.pts, n = pts.length - 1, k = ((clock * 0.55) % 1.3) / 1.0;
    if (k <= 1) {
      const vis = []; for (let i = 0; i <= Math.floor(k * n); i++) vis.push({ x: sx(pts[i][0]), y: sy(pts[i][1]) });
      ctx.globalAlpha = 0.45; drawInk(vis, th.ink, INK_T * 2 * S); ctx.globalAlpha = 1;
      const i = Math.min(n, Math.floor(k * n)); drawHand(sx(pts[i][0]), sy(pts[i][1]));
    }
  }
  // ink
  const inkColor = level.ink === 'heavy' ? '#3a4157' : th.ink, glow = level.ink === 'heavy' ? 'rgba(160,180,220,0.25)' : null;
  if (sim.ink) {
    const b = sim.ink, p = b.getPosition(), a = b.getAngle(), c = Math.cos(a), s = Math.sin(a);
    const pts = sim.inkPts.map((v) => ({ x: sx(p.x + v.x * c - v.y * s), y: sy(p.y + v.x * s + v.y * c) }));
    drawInk(pts, inkColor, INK_T * 2 * S, glow);
  } else if (drawing) drawInk(drawing.pts.map((v) => ({ x: sx(v.x), y: sy(v.y) })), inkColor, INK_T * 2 * S, glow);
  // golden seed
  if (sim.gold && !sim.gold.taken) { const b = Math.sin(clock * 3) * 0.06 * S; drawSeed(sx(sim.gold.x), sy(sim.gold.y) + b, 0.22 * S, 1); ctx.fillStyle = 'rgba(255,255,255,0.85)'; const gl = (clock * 2) % 2; if (gl < 0.4) { const k = Math.sin(gl / 0.4 * Math.PI); ctx.save(); ctx.translate(sx(sim.gold.x) + 0.12 * S, sy(sim.gold.y) - 0.15 * S + b); ctx.rotate(clock); ctx.fillRect(-k * 0.16 * S, -1.5, k * 0.32 * S, 3); ctx.fillRect(-1.5, -k * 0.16 * S, 3, k * 0.32 * S); ctx.restore(); } }
  // rocks
  for (const r of sim.rocks) { const p = r.b.getPosition(); drawRock(sx(p.x), sy(p.y), r.r * S, r.b.getAngle(), r.b, r.bouncy); }
  // hero
  const hp = sim.hero.getPosition(), hv = sim.hero.getLinearVelocity();
  let look = { x: 0, y: 0.2 }, nearD = 9, nearP = null;
  for (const b of sim.bees) { const p = b.b.getPosition(); const d = Math.hypot(p.x - hp.x, p.y - hp.y); if (d < nearD) { nearD = d; nearP = p; } }
  for (const r of sim.rocks) { const p = r.b.getPosition(); const d = Math.hypot(p.x - hp.x, p.y - hp.y); if (d < nearD) { nearD = d; nearP = p; } }
  if (nearP) look = { x: clamp((nearP.x - hp.x) / nearD, -1, 1), y: clamp(-(nearP.y - hp.y) / nearD, -1, 1) };
  else if (drawing && drawing.pts.length) { const q = drawing.pts[drawing.pts.length - 1], d = Math.hypot(q.x - hp.x, q.y - hp.y) || 1; look = { x: (q.x - hp.x) / d, y: -(q.y - hp.y) / d }; }
  let mood = 'idle', sweat = false, bfly = null;
  if (drawing && drawing.pts.length) { const q = drawing.pts[drawing.pts.length - 1]; if (Math.hypot(q.x - hp.x, q.y - hp.y) < HERO_R + 0.6) sweat = true; }
  if (sim.state === 'ready' && !drawing && idleT > 3) { const a = idleT * 1.3; bfly = { x: hp.x + Math.cos(a) * 1.1, y: hp.y + 0.9 + Math.sin(a * 1.7) * 0.35 }; const d = Math.hypot(bfly.x - hp.x, bfly.y - hp.y); look = { x: (bfly.x - hp.x) / d, y: -(bfly.y - hp.y) / d }; if (idleT > 7 && (idleT % 7) < 1.3) mood = 'yawn'; }
  if (outcome && outcome.st === 'won' && !replay) mood = 'happy'; else if (outcome && outcome.st === 'lost') mood = 'dead'; else if (nearD < 2.2 || (sim.state === 'running' && sim.bees.length)) mood = 'scared';
  const squash = clamp(Math.abs(hv.y) * 0.02, 0, 0.12) + (outcome && outcome.st === 'won' ? Math.max(0, Math.sin(outcome.t * 10)) * 0.12 : 0);
  const dance = outcome && outcome.st === 'won' ? Math.sin(outcome.t * 12) * 0.18 : 0;
  const pose = outcome && outcome.st === 'won' && !replay ? 'happy' : (outcome && outcome.st === 'lost') || nearD < 1.1 ? 'scared' : (nearD < 2.4 || sweat || (sim.state === 'running' && sim.bees.length)) ? 'surprised' : 'idle';
  const footY = sy(hp.y - HERO_HH - HERO_R) - (outcome && outcome.st === 'won' && !replay ? Math.abs(Math.sin(outcome.t * 8)) * 0.25 * S : 0);
  if (drawKid(sx(hp.x), footY, pose, nearP ? nearP.x < hp.x : false, clock, dance * 0.4)) { /* photoreal */ } else {
  ctx.save(); ctx.translate(sx(hp.x), sy(hp.y)); ctx.rotate(-sim.hero.getAngle() * 0.25 + dance); drawPip(0, outcome && outcome.st === 'won' ? -Math.abs(Math.sin(outcome.t * 8)) * 0.25 * S : 0, HERO_R * S, mood, look, clock, squash, { hat: HATS[save.hat] || 'none', noLeaf: leafGone, sweat: sweat || mood === 'scared' }); ctx.restore(); }
  if (bfly) drawButterfly(sx(bfly.x), sy(bfly.y), clock);
  if (bubble && bubble.t < 1.6) { const a = clamp(1.6 - bubble.t, 0, 1), bx = sx(hp.x) + HERO_R * S * 1.1, by = sy(hp.y) - HERO_R * S * 2.1; ctx.globalAlpha = a; ctx.fillStyle = '#fff'; ctx.beginPath(); ctx.arc(bx, by, 17 * UI, 0, TAU); ctx.fill(); ctx.beginPath(); ctx.moveTo(bx - 8 * UI, by + 12 * UI); ctx.lineTo(bx - 14 * UI, by + 22 * UI); ctx.lineTo(bx - 2 * UI, by + 15 * UI); ctx.fill(); ctx.font = FONT(20 * UI); ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.fillText(bubble.e, bx, by + 1); ctx.globalAlpha = 1; }
  // bees
  sim.bees.forEach((b, k) => { const p = b.b.getPosition(), v = b.b.getLinearVelocity(); drawBee(sx(p.x), sy(p.y), Math.atan2(-v.y, v.x), clock, k, b.type); });
  const ev = level.event; if (ev && sim.state === 'running' && sim.t >= ev.t && sim.t < ev.t + (ev.dur || 0.8)) { if (ev.type === 'wind') { ctx.strokeStyle = 'rgba(255,255,255,0.45)'; ctx.lineWidth = 3 * UI; for (let i = 0; i < 12; i++) { const y = (i * 97 + clock * 40) % VH, x = ((clock * 900 * Math.sign(ev.force) + i * 213) % (VW + 200) + VW + 200) % (VW + 200) - 100; ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + 70 * UI * Math.sign(ev.force), y); ctx.stroke(); } } else shake = Math.max(shake, 8); }
  ctx.restore();
  if (replay) { text(T('close'), VW / 2, VH * 0.2, 40 * UI, '#ffd23f', 'center', 900, clamp(replay.t * 3, 0, 1), true); text(`${Math.max(0.01, replay.c.d).toFixed(2)} m`, VW / 2, VH * 0.2 + 46 * UI, 26 * UI, '#fff', 'center', 900, clamp(replay.t * 3, 0, 1), true); return; }
  drawHUD();
  if (outcome && outcome.st === 'won' && outcome.t > (outcome.panelAt || 0.6) && !replay) drawWin();
  if (outcome && outcome.st === 'lost' && outcome.t > 1.1) drawLose();
}
function drawButterfly(x, y, t) {
  const f = Math.abs(Math.sin(t * 14)), s = 9 * UI;
  const bi = ART.img.butterfly; if (bi) { const w = 30 * UI, h = w * bi.height / bi.width; ctx.save(); ctx.translate(x, y); ctx.scale(0.18 + 0.82 * f, 1); ctx.drawImage(bi, -w / 2, -h / 2, w, h); ctx.restore(); return; }
  ctx.save(); ctx.translate(x, y); ctx.fillStyle = '#ff8fc7';
  ctx.beginPath(); ctx.ellipse(-s * 0.6 * f, -s * 0.3, s * 0.7 * f + 1, s * 0.55, -0.4, 0, TAU); ctx.ellipse(s * 0.6 * f, -s * 0.3, s * 0.7 * f + 1, s * 0.55, 0.4, 0, TAU); ctx.fill();
  ctx.fillStyle = '#c77dff'; ctx.beginPath(); ctx.ellipse(-s * 0.45 * f, s * 0.35, s * 0.45 * f + 1, s * 0.35, 0.3, 0, TAU); ctx.ellipse(s * 0.45 * f, s * 0.35, s * 0.45 * f + 1, s * 0.35, -0.3, 0, TAU); ctx.fill();
  ctx.fillStyle = '#2d2a4a'; ctx.fillRect(-1, -s * 0.7, 2, s * 1.3); ctx.restore();
}
function drawHand(x, y) {
  const hi = ART.img.hand; if (hi) { const h = 64 * UI, w = h * hi.width / hi.height; ctx.save(); ctx.translate(x, y); ctx.rotate(-0.35); ctx.shadowColor = 'rgba(0,0,0,0.3)'; ctx.shadowBlur = 8 * UI; ctx.drawImage(hi, -w * 0.38, 0, w, h); ctx.restore(); return; }
  ctx.save(); ctx.translate(x + 10 * UI, y + 14 * UI); const s = 22 * UI;
  ctx.fillStyle = 'rgba(0,0,0,0.2)'; ctx.beginPath(); ctx.ellipse(4, 6, s * 0.6, s * 0.8, -0.3, 0, TAU); ctx.fill();
  ctx.fillStyle = '#fff'; ctx.strokeStyle = '#2d2a4a'; ctx.lineWidth = 2.5 * UI;
  ctx.beginPath(); ctx.moveTo(-s * 0.15, -s * 0.6); ctx.quadraticCurveTo(-s * 0.15, -s * 0.85, 0, -s * 0.85); ctx.quadraticCurveTo(s * 0.15, -s * 0.85, s * 0.15, -s * 0.6); ctx.lineTo(s * 0.15, -s * 0.05); ctx.quadraticCurveTo(s * 0.55, -s * 0.15, s * 0.6, s * 0.2); ctx.lineTo(s * 0.5, s * 0.7); ctx.quadraticCurveTo(0, s * 0.95, -s * 0.4, s * 0.6); ctx.lineTo(-s * 0.55, s * 0.05); ctx.quadraticCurveTo(-s * 0.5, -s * 0.15, -s * 0.15, -s * 0.05); ctx.closePath(); ctx.fill(); ctx.stroke();
  ctx.restore();
}
function drawHUD() {
  const pad = 14 * UI, bh = 52 * UI, top = pad + bh / 2;
  const left = (v) => (RTL() ? VW - v : v);
  button('back', left(pad + bh / 2), top, bh, bh, '#7c6cf0', '', () => { scene = 'levels'; viewWorld = level.world; msg('gameplay_stopped'); }, { icon: IC.back });
  button('retry', left(VW - pad - bh / 2), top, bh, bh, '#3bb4f2', '', () => retry(), { icon: IC.retry });
  if (sim.state === 'ready' && !outcome) {
    const freeHint = failsHere >= 3 && !save.free[level.world];
    const canHint = freeHint || B.rewardedOk;
    if (canHint && !hint) button('hint', left(VW - pad * 2 - bh * 1.5), top, bh, bh, freeHint ? '#3bceac' : '#ffb020', '', () => {
      if (freeHint) { save.free[level.world] = 1; persist(); showHint(); }
      else rewarded((ok) => { if (ok) showHint(); else { toast = T('noad'); toastT = 2; } });
    }, { icon: freeHint ? IC.bulb : IC.film, pulse: failsHere >= 2, badge: freeHint });
  }
  // level label + ink meter
  text(`${level.world}-${level.id.split('-')[1]}`, VW / 2, top - 12 * UI, 24 * UI, '#fff', 'center', 900, 1, true);
  const mw = Math.min(220 * UI, VW * 0.42), mh = 12 * UI, mx = VW / 2 - mw / 2, my = top + 10 * UI;
  const used = sim.ink ? sim.inkLen : drawing ? drawing.len : 0, frac = clamp(1 - used / level.inkMax, 0, 1);
  ctx.fillStyle = 'rgba(20,16,40,0.35)'; rr(ctx, mx, my, mw, mh, mh / 2); ctx.fill();
  const fill = frac > 0.3 ? '#4cd88a' : frac > 0.12 ? '#ffb020' : '#ff4d6d';
  if (frac > 0) { ctx.fillStyle = fill; rr(ctx, mx, my, Math.max(mh, mw * frac), mh, mh / 2); ctx.fill(); }
  for (let k = 0; k < 2; k++) { const f = 1 - level.stars[k] / level.inkMax; if (f > 0 && f < 1) { star(mx + mw * f, my + mh / 2, 8 * UI, used <= level.stars[k]); } }
  const ev = level.event;
  if (ev && (sim.state === 'ready' || (sim.state === 'running' && sim.t < ev.t + (ev.dur || 0.8)))) {
    const ix = VW / 2 + mw / 2 + 30 * UI, iy = my + mh / 2, pulse = 1 + 0.08 * Math.sin(clock * 6);
    ctx.fillStyle = 'rgba(20,16,40,0.5)'; ctx.beginPath(); ctx.arc(ix, iy, 18 * UI * pulse, 0, TAU); ctx.fill();
    ctx.strokeStyle = '#fff'; ctx.lineWidth = 2.5 * UI; ctx.lineCap = 'round';
    if (ev.type === 'wind') { const d = Math.sign(ev.force); for (let k = -1; k <= 1; k++) { ctx.beginPath(); ctx.moveTo(ix - 9 * UI * d, iy + k * 6 * UI); ctx.lineTo(ix + 7 * UI * d, iy + k * 6 * UI); ctx.stroke(); } ctx.beginPath(); ctx.moveTo(ix + 3 * UI * d, iy - 4 * UI); ctx.lineTo(ix + 9 * UI * d, iy); ctx.lineTo(ix + 3 * UI * d, iy + 4 * UI); ctx.stroke(); }
    else { ctx.beginPath(); ctx.moveTo(ix - 10 * UI, iy); for (let k = 0; k < 5; k++) ctx.lineTo(ix - 6 * UI + k * 4 * UI, iy + (k % 2 ? 7 : -7) * UI); ctx.stroke(); }
    text(`${Math.max(0, ev.t - (sim.state === 'running' ? sim.t : 0)).toFixed(1)}s`, ix, iy + 28 * UI, 14 * UI, '#fff', 'center', 900, 1, true);
  }
  if (sim.gold) { const gx = VW / 2 - mw / 2 - 26 * UI; drawSeed(gx, my + mh / 2, 10 * UI, sim.gold.taken ? 1 : 0.35, !sim.gold.taken); }
  if (sim.state === 'ready' && !drawing && !tutorial && !hint && clock % 6 < 3) text(T('draw'), VW / 2, VH - 40 * UI, 20 * UI, '#fff', 'center', 800, 0.9, true);
  if (hint && sim.state === 'ready') text(T('trace'), VW / 2, VH - 40 * UI, 20 * UI, '#fff', 'center', 800, 0.95, true);
  if (sim.state === 'running') {
    const left2 = Math.max(0, (level.survive || 6) - sim.t), cx = VW / 2, cy = top + 46 * UI, r = 20 * UI;
    ctx.fillStyle = 'rgba(20,16,40,0.45)'; ctx.beginPath(); ctx.arc(cx, cy, r, 0, TAU); ctx.fill();
    ctx.strokeStyle = '#ffd23f'; ctx.lineWidth = 5 * UI; ctx.beginPath(); ctx.arc(cx, cy, r - 3 * UI, -Math.PI / 2, -Math.PI / 2 + TAU * (left2 / (level.survive || 6))); ctx.stroke();
    text(String(Math.ceil(left2)), cx, cy + 1, 20 * UI, '#fff', 'center', 900);
    if (sim.t < 1.2) text(T('hold'), VW / 2, VH * 0.3, 40 * UI, '#fff', 'center', 900, 1 - sim.t / 1.2, true);
  }
}
function panel(h) {
  const w = Math.min(VW * 0.86, 420 * UI), x = VW / 2 - w / 2, y = VH / 2 - h / 2;
  ctx.fillStyle = 'rgba(15,10,35,0.45)'; ctx.fillRect(0, 0, VW, VH);
  ctx.fillStyle = 'rgba(0,0,0,0.25)'; rr(ctx, x, y + 8 * UI, w, h, 28 * UI); ctx.fill();
  ctx.fillStyle = '#fffaf0'; rr(ctx, x, y, w, h, 28 * UI); ctx.fill();
  return { x, y, w };
}
function drawWin() {
  const t = outcome.t - (outcome.panelAt || 0.6), h = (level.gold ? 370 : 330) * UI, p = panel(h), cx = VW / 2;
  text(T('done'), cx, p.y + 52 * UI, 32 * UI, '#3a2f7a', 'center', 900);
  for (let i = 0; i < 3; i++) {
    const appear = clamp((t - 0.25 - i * 0.28) / 0.25, 0, 1), filled = i < outcome.stars;
    if (filled && appear > 0 && !outcome['s' + i]) { outcome['s' + i] = 1; SFX.star(i); burst(cx + (i - 1) * 78 * UI, p.y + 128 * UI, '#ffd23f', 12, 200); }
    star(cx + (i - 1) * 78 * UI, p.y + 128 * UI - (i === 1 ? 10 * UI : 0), (i === 1 ? 38 : 32) * UI * (filled ? 0.6 + 0.4 * ease(appear) + (appear < 1 ? 0.2 * Math.sin(appear * Math.PI) : 0) : 1), filled && appear > 0);
  }
  if (level.gold) { const got = !!save.seeds[level.id], a = clamp((t - 1.1) / 0.3, 0, 1); drawSeed(cx, p.y + 196 * UI, 15 * UI * (got ? 0.7 + 0.3 * ease(a) : 1), got ? 1 : 0.25, !got); }
  const bw = p.w * 0.42, bh = 60 * UI, by = p.y + h - 60 * UI;
  const nextI = li + 1 < LEVELS.length ? li + 1 : li;
  const goNext = () => {
    const go = () => { if (LEVELS[nextI].world !== level.world) { viewWorld = LEVELS[nextI].world; scene = 'levels'; } else loadLevel(nextI); };
    if (winsThisSession >= 3 && winsThisSession % 3 === 0 && sessionT > 180) interstitialThen(go); else go();
  };
  button('retry2', cx - p.w * 0.24, by, bw, bh, '#3bb4f2', '', () => retry(), { icon: IC.retry });
  button('next', cx + p.w * 0.24, by, bw, bh, '#4cd88a', T('next'), goNext, { icon: IC.play, pulse: true });
}
function drawLose() {
  const h = 300 * UI, p = panel(h), cx = VW / 2;
  text(T('oops'), cx, p.y + 58 * UI, 40 * UI, '#ff4d6d', 'center', 900);
  let kidShown = false;
  if (ART.ok) { const S0 = S; S = 96 * UI / ((HERO_HH * 2 + HERO_R * 2) * 0.92); kidShown = drawKid(cx, p.y + 186 * UI, 'scared', false, clock, 0); S = S0; }
  if (!kidShown) drawPip(cx, p.y + 128 * UI, 34 * UI, 'scared', { x: 0, y: -0.3 }, clock, 0);
  const bh = 60 * UI;
  button('retry3', cx, p.y + h - 100 * UI + bh * 0.1, p.w * 0.7, bh, '#4cd88a', T('retry'), () => retry(), { icon: IC.retry, pulse: true });
  const freeHint = failsHere >= 3 && !save.free[level.world];
  if (freeHint || B.rewardedOk) button('hint2', cx, p.y + h - 34 * UI, p.w * 0.5, bh * 0.7, freeHint ? '#3bceac' : '#ffb020', freeHint ? T('free') : T('hint'), () => {
    const then = () => { retry(); showHint(); };
    if (freeHint) { save.free[level.world] = 1; persist(); then(); } else rewarded((ok) => { if (ok) then(); else { toast = T('noad'); toastT = 2; } });
  }, { icon: freeHint ? IC.bulb : IC.film });
}
function renderMenu() {
  if (!bgLayer || bgLayer.world !== viewWorld) buildBg(viewWorld);
  ctx.drawImage(bgLayer.c, 0, 0, VW, VH);
  const th = THEME[viewWorld];
  ctx.fillStyle = th.ground; ctx.fillRect(0, VH * 0.86, VW, VH * 0.14); ctx.fillStyle = th.top; ctx.fillRect(0, VH * 0.86, VW, 6 * UI);
  if (scene === 'title') {
    const cx = VW / 2;
    drawLogo(cx, VH * 0.2);
    const bloom = totalStars(), gy = VH * 0.86;
    for (let i = 0; i < Math.min(48, bloom); i++) {
      const x = ((i * 137.5) % 1) * 0 + ((i * 0.618034) % 1) * VW, hgt = (10 + (i % 5) * 4) * UI * (1 + 0.04 * Math.sin(clock * 2 + i)), col = ['#ff5d73', '#ffd23f', '#c77dff', '#ff8fc7', '#5b8cff'][i % 5];
      ctx.strokeStyle = '#3f9a3a'; ctx.lineWidth = 2 * UI; ctx.beginPath(); ctx.moveTo(x, gy + 2); ctx.lineTo(x, gy - hgt); ctx.stroke();
      ctx.fillStyle = col; for (let k = 0; k < 5; k++) { const a = k / 5 * TAU + clock * 0.3; ctx.beginPath(); ctx.arc(x + Math.cos(a) * 4 * UI, gy - hgt + Math.sin(a) * 4 * UI, 3.2 * UI, 0, TAU); ctx.fill(); }
      ctx.fillStyle = '#fff3b0'; ctx.beginPath(); ctx.arc(x, gy - hgt, 2.4 * UI, 0, TAU); ctx.fill();
    }
    const bob = Math.sin(clock * 2.2) * 6 * UI, py = VH * 0.86 - 46 * UI + bob * 0.3;
    if (ART.ok) { const S0 = S; S = 110 * UI / (HERO_HH * 2 + HERO_R * 2); drawKid(cx, VH * 0.86 + 4, 'idle', false, clock, 0); S = S0; }
    else drawPip(cx, py, 44 * UI, 'idle', { x: Math.sin(clock * 0.7), y: 0.2 }, clock, Math.max(0, Math.sin(clock * 2.2)) * 0.05, { hat: HATS[save.hat] || 'none' });
    if (ART.ok) { const kn = KIDS[LANG] || KIDS.en; ['boy', 'girl'].forEach((k, i) => button('kid' + k, cx + (i ? 1 : -1) * 70 * UI * (RTL() ? -1 : 1), VH * 0.6 + 70 * UI, 120 * UI, 44 * UI, save.kid === k ? (k === 'girl' ? '#ff6fae' : '#4a90ff') : '#9aa0b4', kn[i], () => { save.kid = k; persist(); })); }
    if (hatsUnlocked() > 1) { buttons.push({ x: cx - 50 * UI, y: py - 60 * UI, w: 100 * UI, h: 110 * UI, onTap: () => { save.hat = (save.hat + 1) % hatsUnlocked(); persist(); burst(cx, py - 40 * UI, '#ffd23f', 10, 160); } }); }
    drawSeed(cx - 40 * UI, VH * 0.95, 11 * UI, 1); text(`${seedCount()}`, cx - 22 * UI, VH * 0.95, 20 * UI, '#fff', 'left', 900, 1, true);
    star(cx + 20 * UI, VH * 0.95, 11 * UI, true); text(`${bloom}`, cx + 36 * UI, VH * 0.95, 20 * UI, '#fff', 'left', 900, 1, true);
    for (let k = 0; k < 3; k++) { const a = clock * 1.6 + k * 2.1, x = cx + Math.cos(a) * 140 * UI, y = VH * 0.42 + Math.sin(a * 1.3) * 40 * UI; drawBee(x, y, Math.cos(a) < 0 ? 0 : Math.PI, clock, k); }
    button('play', cx, VH * (ART.ok ? 0.5 : 0.6), Math.min(VW * 0.62, 280 * UI), 74 * UI, '#4cd88a', T('play'), () => { scene = 'levels'; viewWorld = LEVELS[firstUnfinished()].world; }, { icon: IC.play, pulse: true });
    button('snd', RTL() ? 40 * UI : VW - 40 * UI, 40 * UI, 52 * UI, 52 * UI, '#7c6cf0', '', () => { save.sound = !save.sound; persist(); applyVolume(); }, { icon: IC.sound });
  } else if (scene === 'levels') {
    text(T('w' + viewWorld), VW / 2, 52 * UI, 30 * UI, '#fff', 'center', 900, 1, true);
    const wStart = LEVELS.findIndex((l) => l.world === viewWorld), wl = LEVELS.filter((l) => l.world === viewWorld);
    const cols = VW > VH ? 5 : 3, rows = Math.ceil(wl.length / cols);
    const cell = Math.min((VW * 0.9) / cols, (VH * 0.66) / rows, 118 * UI), gx = VW / 2 - (cols * cell) / 2, gy = 96 * UI;
    wl.forEach((lv, k) => {
      const i = wStart + k, c = RTL() ? cols - 1 - (k % cols) : k % cols, r = Math.floor(k / cols), x = gx + c * cell + cell / 2, y = gy + r * cell + cell / 2;
      const open = unlocked(i), st = save.stars[lv.id] || 0;
      button('lv' + i, x, y, cell * 0.8, cell * 0.8, open ? (st ? '#5b8cff' : '#ff8a3d') : '#8b8fa8', open ? String(k + 1) : '', () => { if (open) loadLevel(i); }, { icon: open ? null : IC.lock, disabled: !open, pulse: open && !st });
      if (open) for (let s = 0; s < 3; s++) star(x + (s - 1) * cell * 0.2, y + cell * 0.3, cell * 0.08, s < st);
    });
    const bw = 52 * UI;
    button('home', RTL() ? VW - 40 * UI : 40 * UI, 40 * UI, bw, bw, '#7c6cf0', '', () => { scene = 'title'; }, { icon: IC.back });
    if (viewWorld > 1) button('wprev', RTL() ? VW - 48 * UI : 48 * UI, VH * 0.93, bw, bw, '#3bb4f2', '', () => { viewWorld--; }, { icon: IC.back });
    if (viewWorld < WORLDS.length) {
      button('wnext', RTL() ? 48 * UI : VW - 48 * UI, VH * 0.93, bw, bw, '#3bb4f2', '', () => { viewWorld++; }, { icon: (x, y, s) => { ctx.save(); ctx.translate(x, y); ctx.scale(-1, 1); IC.back(0, 0, s); ctx.restore(); } });
    }
    text(`★ ${totalStars()} / ${LEVELS.length * 3}`, VW / 2, VH * 0.93, 22 * UI, '#fff', 'center', 900, 1, true);
  }
}
function drawLogo(cx, cy) {
  const s = Math.min(1.25, VW / (440 * UI)) * UI;
  ctx.save(); ctx.translate(cx, cy); ctx.rotate(-0.04 + Math.sin(clock) * 0.01);
  ctx.font = FONT(78 * s, 900); ctx.textAlign = 'center'; ctx.textBaseline = 'middle'; ctx.direction = 'ltr'; ctx.lineJoin = 'round';
  ctx.strokeStyle = '#2d2a4a'; ctx.lineWidth = 16 * s; ctx.strokeText('SAVE PIP!', 0, 0);
  const g = ctx.createLinearGradient(0, -40 * s, 0, 40 * s); g.addColorStop(0, '#ffe066'); g.addColorStop(1, '#ff9f1c'); ctx.fillStyle = g; ctx.fillText('SAVE PIP!', 0, 0);
  ctx.font = FONT(22 * s, 900); ctx.strokeStyle = '#2d2a4a'; ctx.lineWidth = 7 * s; ctx.strokeText('DRAW TO PROTECT', 0, 56 * s); ctx.fillStyle = '#fff'; ctx.fillText('DRAW TO PROTECT', 0, 56 * s);
  ctx.restore();
}
function firstUnfinished() { const i = LEVELS.findIndex((l) => !save.stars[l.id]); return i < 0 ? LEVELS.length - 1 : i; }

// ---------------- input ----------------
function addDrawPoint(px, py) {
  const p = { x: wx(px), y: wy(py) };
  const last = drawing.pts[drawing.pts.length - 1];
  const d = Math.hypot(p.x - last.x, p.y - last.y);
  if (d < 0.05) return;
  // walk the segment in small steps so the line can never jump through an obstacle
  const n = Math.ceil(d / 0.1);
  for (let k = 1; k <= n; k++) {
    const q = { x: last.x + (p.x - last.x) * k / n, y: last.y + (p.y - last.y) * k / n };
    const prev = drawing.pts[drawing.pts.length - 1], step = Math.hypot(q.x - prev.x, q.y - prev.y);
    if (drawing.len + step > level.inkMax) { finishStroke(); return; }
    if (!sim.canDrawAt(q.x, q.y)) { finishStroke(); return; }
    drawing.pts.push(q); drawing.len += step;
    if (drawing.len - drawing.lastNote >= 0.3) { drawing.lastNote = drawing.len; const f = noteForY(q.y); drawing.notes.push(f); tone(f, 0.2, 'triangle', 0.1); }
  }
  drawSound(true, drawing.len);
  if (navigator.vibrate && drawing.len - drawing.lastBuzz > 0.8) { drawing.lastBuzz = drawing.len; try { navigator.vibrate(4); } catch (e) { /* */ } }
}
function down(px, py) {
  ensureAudio();
  if (adBusy || B.paused) return;
  for (let i = buttons.length - 1; i >= 0; i--) { const b = buttons[i]; if (px > b.x && px < b.x + b.w && py > b.y && py < b.y + b.h) { if (!b.disabled) { SFX.click(); b.onTap(); } return; } }
  if (scene === 'play' && sim.state === 'ready' && !outcome) {
    const p = { x: wx(px), y: wy(py) };
    if (sim.canDrawAt(p.x, p.y)) { drawing = { pts: [p], len: 0, lastBuzz: 0, lastNote: 0, notes: [] }; idleT = 0; }
    else { SFX.bad(); }
  }
}
cv.addEventListener('pointerdown', (e) => { e.preventDefault(); pointer.x = e.clientX; pointer.y = e.clientY; pointer.down = true; try { cv.setPointerCapture(e.pointerId); } catch (x) { /* */ } down(e.clientX, e.clientY); });
cv.addEventListener('pointermove', (e) => { pointer.x = e.clientX; pointer.y = e.clientY; if (drawing) { const evs = e.getCoalescedEvents ? e.getCoalescedEvents() : [e]; for (const ev of evs) { if (!drawing) break; addDrawPoint(ev.clientX, ev.clientY); } } });
const up = () => { pointer.down = false; if (drawing) finishStroke(); };
cv.addEventListener('pointerup', up); cv.addEventListener('pointercancel', up);
cv.addEventListener('contextmenu', (e) => e.preventDefault());
window.addEventListener('keydown', (e) => { if (e.code === 'KeyR' && scene === 'play') retry(); });
document.addEventListener('visibilitychange', () => { applyVolume(); if (document.hidden && drawing) finishStroke(); });

// ---------------- loop ----------------
let last = 0;
function frame(t) {
  const dt = Math.min(1 / 20, Math.max(0, (t - last) / 1000) || 0); last = t;
  if (!B.paused && !adBusy && !document.hidden) update(dt);
  render();
  requestAnimationFrame(frame);
}
async function boot() {
  resize();
  await initBridge();
  try { if (B.ok) window.bridge.setGameLoadingProgress(70); } catch (e) { /* */ }
  await loadSave();
  await loadArt(); bgLayer = null; staticLayer = null;
  try { if (B.ok) window.bridge.setGameLoadingProgress(100); } catch (e) { /* */ }
  viewWorld = LEVELS[firstUnfinished()].world;
  render();
  requestAnimationFrame((t) => { last = t; frame(t); msg('game_ready'); });
}
// test hooks (harmless in production)
window.__pip = {
  get scene() { return scene; }, get state() { return sim ? sim.state : null; }, get outcome() { return outcome ? outcome.st : null; },
  load: (i) => loadLevel(i), count: LEVELS.length,
  playRef: () => { const ok = sim.placeStroke(level.ref.pts.map((p) => ({ x: p[0], y: p[1] }))); return ok; },
  fastForward: () => { while (sim.state === 'running') sim.step(); if (!outcome) onOutcome(sim.state); return sim.state; },
  toScreen: (x, y) => [sx(x), sy(y)], level: () => level, save,
};
boot();
})();
