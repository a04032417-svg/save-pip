/* Level generator + solver. Usage: node tools/gen.js <world 1-3> [levelsPerSlot=40] [strokesPerLevel=160]
   Generates many candidate levels per slot, measures difficulty with a random-stroke solver,
   keeps the level closest to the slot's target, and stores a verified reference solution. */
'use strict';
const os = require('os');
const path = require('path');
const fs = require('fs');
const { Worker, isMainThread, parentPort, workerData } = require('worker_threads');
const { Sim, W, H, HERO_R, HERO_HH, mulberry, strokeLength } = require('../src/sim.js');

const SLOTS = 10;
const TARGET = { 1: [0.55, 0.12], 2: [0.45, 0.1], 3: [0.35, 0.08] };
const r2 = (v) => Math.round(v * 1000) / 1000;

// ---------- level construction ----------
function groundHeightAt(poly, x) {
  for (let i = 0; i + 3 < poly.length; i += 2) if (x >= poly[i] && x <= poly[i + 2]) return poly[i + 1] + (poly[i + 3] - poly[i + 1]) * (x - poly[i]) / (poly[i + 2] - poly[i]);
  return 1;
}
function makeLevel(world, slot, seed) {
  const R = mulberry(seed * 2654435761 + world * 97 + slot);
  const U = (a, b) => a + (b - a) * R();
  const k = slot / (SLOTS - 1);
  const L = { world, slot, seed, ink: world === 3 ? 'heavy' : 'normal', inkMax: 14, survive: 5, ground: [], blocks: [], hives: [], rocks: [], spikes: [], noDraw: [] };
  // terrain
  const pts = []; let x = -3; const amp = 0.25 + k * 0.9;
  while (x <= W + 3) { pts.push(r2(x), r2(1.1 + (R() - 0.5) * amp)); x += U(1.1, 2.0); }
  pts.push(r2(W + 3), 1.1);
  const onPlatform = R() < 0.25 + 0.35 * k;
  let hx = r2(U(2.6, 7.4)), hy;
  if (onPlatform) {
    const pw = U(1.6, 2.6), py = U(3.0, 6.5);
    L.blocks.push({ x: hx, y: r2(py), w: r2(pw), h: 0.4, a: 0 });
    hy = py + 0.2 + HERO_R + HERO_HH + 0.01;
  } else {
    // flatten ground under the hero
    const gy = 1.1;
    const flat = []; for (let i = 0; i < pts.length; i += 2) if (Math.abs(pts[i] - hx) > 1.3) flat.push(pts[i], pts[i + 1]);
    flat.push(hx - 1.2, gy, hx + 1.2, gy);
    const pairs = []; for (let i = 0; i < flat.length; i += 2) pairs.push([flat[i], flat[i + 1]]);
    pairs.sort((a, b) => a[0] - b[0]);
    pts.length = 0; for (const p of pairs) pts.push(r2(p[0]), r2(p[1]));
    hy = gy + HERO_R + HERO_HH + 0.01;
  }
  L.ground.push(pts);
  L.hero = { x: hx, y: r2(hy) };
  const clampX = (v) => Math.min(9.2, Math.max(0.8, v));
  if (world === 1 || world === 3) {
    const nh = world === 3 ? 1 : slot < 3 ? 1 : R() < 0.5 + 0.4 * k ? 2 : 1;
    for (let i = 0; i < nh; i++) {
      const a = U(0.25, Math.PI - 0.25), d = U(3.4, 6);
      L.hives.push({ x: r2(clampX(hx + Math.cos(a) * d)), y: r2(Math.min(12.8, Math.max(hy + 2.2, hy + Math.sin(a) * d))), n: Math.round(8 + slot * 0.8) });
    }
  }
  if (world === 2 || world === 3) {
    const nr = world === 3 ? 2 + Math.round(k * 3) : 3 + Math.round(k * 5);
    for (let i = 0; i < nr; i++) L.rocks.push({ x: r2(clampX(hx + U(-2.6, 2.6))), y: r2(U(11.5, 13.5)), r: r2(U(0.33, 0.6)), delay: r2(U(0, 2.6)) });
    const nramps = Math.floor(R() * (1 + 2 * k));
    for (let i = 0; i < nramps; i++) L.blocks.push({ x: r2(clampX(hx + U(-3, 3))), y: r2(U(hy + 3, 10)), w: r2(U(1.2, 2.4)), h: 0.3, a: r2(U(-0.6, 0.6)) });
  }
  if (slot >= 4 && R() < 0.5) { // spikes near the hero punish pushing it away
    const gy = onPlatform ? null : 1.1;
    if (gy !== null) { const side = R() < 0.5 ? -1 : 1; const sx = hx + side * U(1.3, 1.9); L.spikes.push({ x1: r2(sx - 0.5), y1: gy + 0.02, x2: r2(sx + 0.5), y2: gy + 0.02 }); }
  }
  // world flavour: bee personalities, bouncy rocks, seesaws, fans, announced events
  for (const hv of L.hives) {
    if (world === 1 && slot >= 4) hv.mix = slot >= 8 ? ['n', 's', 's'] : ['n', 'n', 's'];
    if (world === 3) hv.mix = slot >= 5 ? ['n', 'b', 's'] : ['n', 'n', 'b'];
  }
  if (world !== 1) for (const r of L.rocks) if (R() < 0.15 + 0.35 * k) r.bouncy = true;
  L.seesaws = []; L.fans = [];
  if (world === 2 && slot >= 3 && R() < 0.6) L.seesaws.push({ x: r2(clampX(hx + U(-2.2, 2.2))), y: r2(Math.min(10.5, hy + U(3.2, 5.2))), w: r2(U(1.8, 2.8)), a: r2(U(-0.25, 0.25)) });
  if ((world === 3 || (world === 1 && slot >= 7)) && L.hives.length && R() < 0.45) {
    const hv = L.hives[0], dir = hv.x < hx ? Math.PI : 0;
    L.fans.push({ x: r2((hv.x + hx) / 2), y: r2((hv.y + hy) / 2), w: 1.8, h: 1.8, dir: r2(dir + U(-0.3, 0.3)), force: r2(U(5, 9)) });
  }
  if (slot >= 5 && R() < 0.4) L.event = world === 2 ? { type: 'quake', t: r2(U(1.2, 2.6)), dur: 0.7, force: 2.2 } : { type: 'wind', t: r2(U(1.2, 2.8)), dur: 0.9, force: r2((R() < 0.5 ? -1 : 1) * U(6, 11)) };
  if (slot >= 6 && world !== 2 && R() < 0.5) L.noDraw.push({ x: r2(hx + U(-0.4, 0.4)), y: r2(hy + U(1.2, 1.8)), w: r2(U(1.0, 1.6)), h: 0.7 });
  L.survive = r2(5 + k * 1.5);
  return L;
}

// ---------- candidate strokes ----------
function arc(cx, cy, Rr, a0, a1) { const n = Math.max(3, Math.ceil(Math.abs(a1 - a0) * Rr / 0.15)); const p = []; for (let i = 0; i <= n; i++) { const a = a0 + (a1 - a0) * i / n; p.push({ x: cx + Math.cos(a) * Rr, y: cy + Math.sin(a) * Rr }); } return p; }
function line(x0, y0, x1, y1) { const n = Math.max(2, Math.ceil(Math.hypot(x1 - x0, y1 - y0) / 0.15)); const p = []; for (let i = 0; i <= n; i++) p.push({ x: x0 + (x1 - x0) * i / n, y: y0 + (y1 - y0) * i / n }); return p; }
function poly(points) { const out = []; for (let i = 1; i < points.length; i++) { const seg = line(points[i - 1].x, points[i - 1].y, points[i].x, points[i].y); if (i > 1) seg.shift(); out.push(...seg); } return out; }
const FAMILIES = ['dome', 'wall', 'roof', 'cage', 'free'];
function candidate(L, R) {
  const U = (a, b) => a + (b - a) * R();
  const h = L.hero; const fam = FAMILIES[Math.floor(R() * FAMILIES.length)];
  let p;
  if (fam === 'dome') { const hs = U(0.6, 1.65); p = arc(h.x + U(-0.6, 0.6), h.y + U(-0.4, 0.6), U(0.95, 2.1), Math.PI / 2 - hs + U(-0.4, 0.4), Math.PI / 2 + hs + U(-0.4, 0.4)); }
  else if (fam === 'wall') { const a = U(0, Math.PI * 2), d = U(0.8, 2.4), cx = h.x + Math.cos(a) * d, cy = h.y + Math.abs(Math.sin(a)) * d, len = U(1, 3.6), ang = a + Math.PI / 2 + U(-0.5, 0.5); p = line(cx - Math.cos(ang) * len / 2, cy - Math.sin(ang) * len / 2, cx + Math.cos(ang) * len / 2, cy + Math.sin(ang) * len / 2); }
  else if (fam === 'roof') { const ax = h.x + U(-0.5, 0.5), ay = h.y + U(1.0, 2.1), l1 = U(0.8, 1.9), l2 = U(0.8, 1.9), a1 = U(-2.6, -1.9), a2 = U(-1.2, -0.5); p = poly([{ x: ax + Math.cos(a1) * l1, y: ay + Math.sin(a1) * l1 }, { x: ax, y: ay }, { x: ax + Math.cos(a2) * l2, y: ay + Math.sin(a2) * l2 }]); }
  else if (fam === 'cage') { const w = U(0.6, 1.3), top = h.y + U(0.9, 1.6), bot = h.y + U(-0.5, 0.1), cx = h.x + U(-0.3, 0.3); p = poly([{ x: cx - w, y: bot }, { x: cx - w, y: top }, { x: cx + w, y: top }, { x: cx + w, y: bot }]); }
  else { const n = 3 + Math.floor(R() * 2), q = []; for (let i = 0; i < n; i++) q.push({ x: h.x + U(-2.2, 2.2), y: h.y + U(-0.2, 2.6) }); p = poly(q); }
  return { fam, pts: p };
}

function evaluate(L, n, seed) {
  const R = mulberry(seed);
  let valid = 0, won = 0; const fams = new Set(); let best = null; const near = []; const wins = [];
  let tries = 0;
  while (valid < n && tries < n * 6) {
    tries++;
    const c = candidate(L, R);
    const s = new Sim(L);
    if (!s.validateStroke(c.pts)) continue;
    valid++;
    const res = Sim.run(L, c.pts);
    if (res.won) { won++; fams.add(c.fam); near.push(res.minDist); wins.push({ pts: c.pts, inkLen: res.inkLen, fam: c.fam }); if (!best || res.inkLen < best.inkLen) best = wins[wins.length - 1]; }
  }
  near.sort((a, b) => a - b);
  wins.sort((a, b) => a.inkLen - b.inkLen);
  return { valid, won, rate: valid ? won / valid : 0, fams: [...fams], best, wins: wins.slice(0, 12), nearMedian: near.length ? near[Math.floor(near.length / 2)] : 99 };
}
// Shorten the best solution by local perturbation (trim ends, scale about the hero).
function refine(L, best, R) {
  let cur = best;
  for (let i = 0; i < 40; i++) {
    const p = cur.pts.slice();
    const mode = R();
    let q;
    if (mode < 0.35 && p.length > 4) q = p.slice(1);
    else if (mode < 0.7 && p.length > 4) q = p.slice(0, -1);
    else { const s = 0.85 + R() * 0.12, h = L.hero; q = p.map((v) => ({ x: h.x + (v.x - h.x) * s, y: h.y + (v.y - h.y) * s })); }
    const res = Sim.run(L, q);
    if (res.won && res.inkLen < cur.inkLen) cur = { pts: q, inkLen: res.inkLen, fam: cur.fam };
  }
  return cur;
}
// A reference solution must survive rounding and small hand-tracing errors.
function roundPts(p) { return p.map((v) => ({ x: r2(v.x), y: r2(v.y) })); }
function robustness(L, pts, R, n = 12) {
  if (!Sim.run(L, pts).won) return 0;
  let ok = 0;
  for (let i = 0; i < n; i++) { const dx = (R() - 0.5) * 0.08, dy = (R() - 0.5) * 0.08; const q = pts.map((v) => ({ x: v.x + dx + (R() - 0.5) * 0.04, y: v.y + dy + (R() - 0.5) * 0.04 })); if (Sim.run(L, q).won) ok++; }
  return ok / n;
}
function pickReference(L, ev, R) {
  for (const w of ev.wins) {
    for (const cand of [refine(L, w, R), w]) {
      const pts = roundPts(cand.pts);
      const rob = robustness(L, pts, R);
      if (rob >= 0.75) return { pts, inkLen: Sim.run(L, pts).inkLen, fam: cand.fam, rob };
    }
  }
  return null;
}
// Golden seed: lies on a *different* winning line than the reference, so it rewards a creative solution.
function placeGold(L, ref, ev) {
  for (const w of ev.wins) {
    if (w.fam === ref.fam && ev.wins.length > 2) continue;
    const n = w.pts.length; if (n < 4) continue;
    const q = w.pts[Math.floor(n * (0.3 + 0.4 * ((n * 7) % 10) / 10))];
    const far = ref.pts.every((v) => Math.hypot(v.x - q.x, v.y - q.y) > 0.75);
    if (!far) continue;
    const g = { x: r2(q.x), y: r2(q.y) };
    const test = Object.assign({}, L, { gold: g });
    const a = Sim.run(test, w.pts), b = Sim.run(test, ref.pts);
    if (a.won && a.gold && !b.gold) return g;
  }
  return null;
}
function solveSlot(world, slot, perSlot, strokes) {
  const [a, b] = TARGET[world];
  const target = slot === 0 ? Math.max(a, 0.6) : a + (b - a) * (slot / (SLOTS - 1));
  let chosen = null, chosenScore = Infinity;
  for (let i = 0; i < perSlot; i++) {
    const seed = world * 100000 + slot * 1000 + i + 1;
    const L = makeLevel(world, slot, seed);
    let ev = evaluate(L, strokes, seed + 7);
    if (!ev.best) continue;
    const R = mulberry(seed + 99);
    const ref = pickReference(L, ev, R);
    if (!ref) continue;
    // final ink limit: tighter as the world progresses, then re-measure difficulty under it
    L.inkMax = r2(Math.min(14, Math.max(ref.inkLen * 1.45, ref.inkLen * (3.0 - slot * 0.17))));
    ev = evaluate(L, strokes, seed + 13);
    if (!ev.won || !Sim.run(L, ref.pts).won) continue;
    const gold = placeGold(L, ref, ev);
    const score = Math.abs(Math.log((ev.rate + 1e-3) / target)) + (ev.fams.length < 2 ? 0.6 : 0) + (ev.nearMedian > 1.2 ? 0.3 : 0) + (gold ? 0 : 0.25);
    if (score < chosenScore) {
      chosenScore = score;
      if (gold) L.gold = gold; else delete L.gold;
      chosen = Object.assign(L, {
        ref: { pts: ref.pts.map((v) => [v.x, v.y]), ink: r2(ref.inkLen), fam: ref.fam, rob: r2(ref.rob) },
        stars: [r2(ref.inkLen * 1.35), r2(ref.inkLen * 2.2)],
        stats: { rate: r2(ev.rate), target: r2(target), fams: ev.fams, near: r2(ev.nearMedian), valid: ev.valid },
      });
    }
  }
  return chosen;
}

if (isMainThread) {
  const world = Number(process.argv[2] || 1), perSlot = Number(process.argv[3] || 40), strokes = Number(process.argv[4] || 160);
  const outDir = path.join(__dirname, '..', 'levels'); fs.mkdirSync(outDir, { recursive: true });
  const nW = Math.max(1, Math.min(SLOTS, os.cpus().length));
  const queue = [...Array(SLOTS).keys()]; const results = new Array(SLOTS).fill(null);
  let running = 0; const t0 = Date.now();
  const next = () => {
    if (!queue.length) { if (!running) finish(); return; }
    const slot = queue.shift(); running++;
    const w = new Worker(__filename, { workerData: { world, slot, perSlot, strokes } });
    w.on('message', (lv) => { results[slot] = lv; });
    w.on('error', (e) => { console.error('slot', slot, e); });
    w.on('exit', () => { running--; next(); });
  };
  const finish = () => {
    const levels = results.map((lv, i) => (lv ? Object.assign(lv, { id: `${world}-${i + 1}` }) : null));
    fs.writeFileSync(path.join(outDir, `world${world}.json`), JSON.stringify(levels));
    const rep = levels.map((lv, i) => lv ? `${world}-${i + 1}: rate ${lv.stats.rate} (target ${lv.stats.target}) fams ${lv.stats.fams.join('/')} ink ${lv.ref.ink}/${lv.inkMax} near ${lv.stats.near}` : `${world}-${i + 1}: MISSING`);
    console.log(rep.join('\n')); console.log(`world ${world} done in ${((Date.now() - t0) / 1000).toFixed(0)}s`);
    if (levels.some((l) => !l)) process.exitCode = 1;
  };
  for (let i = 0; i < nW; i++) next();
} else {
  const { world, slot, perSlot, strokes } = workerData;
  parentPort.postMessage(solveSlot(world, slot, perSlot, strokes));
}
module.exports = { makeLevel, evaluate };
