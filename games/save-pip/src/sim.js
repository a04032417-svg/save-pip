/* Draw Rescue — deterministic simulation shared by the game (browser) and the level tools (node). */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) module.exports = factory(require('../vendor/planck.min.js'));
  else root.DRSim = factory(root.planck);
})(typeof self !== 'undefined' ? self : this, function (pl) {
  'use strict';
  const DT = 1 / 60;
  const W = 10, H = 14;                 // level design box (meters)
  const HERO_R = 0.26, HERO_HH = 0.34, BEE_R = 0.14, INK_T = 0.085; // child: capsule, 1.2 m tall
  const CAT = { GROUND: 1, INK: 2, HERO: 4, BEE: 8, ROCK: 16, SPIKE: 32 };
  const INKS = {
    normal: { density: 1.0, friction: 0.6, restitution: 0.05, type: 'dynamic' },
    heavy: { density: 4.5, friction: 0.8, restitution: 0.0, type: 'dynamic' },
    sticky: { density: 1.0, friction: 0.9, restitution: 0.0, type: 'static' },
    rubber: { density: 0.8, friction: 0.5, restitution: 0.85, type: 'dynamic' },
  };

  function mulberry(seed) {
    let a = seed >>> 0;
    return function () { a = (a + 0x6D2B79F5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; };
  }

  // Remove points closer than `minD`, keep endpoints.
  function simplify(pts, minD) {
    if (pts.length < 2) return pts.slice();
    const out = [pts[0]];
    for (let i = 1; i < pts.length; i++) {
      const l = out[out.length - 1];
      if (Math.hypot(pts[i].x - l.x, pts[i].y - l.y) >= minD || i === pts.length - 1) out.push(pts[i]);
    }
    return out;
  }
  function strokeLength(pts) { let s = 0; for (let i = 1; i < pts.length; i++) s += Math.hypot(pts[i].x - pts[i - 1].x, pts[i].y - pts[i - 1].y); return s; }

  function heroDist(x, y, hp) { const dy = Math.max(Math.abs(y - hp.y) - HERO_HH, 0); return Math.hypot(x - hp.x, dy); }
  class Sim {
    constructor(level) {
      this.level = level;
      this.world = new pl.World({ gravity: { x: 0, y: -10 } });
      this.t = 0; this.started = false; this.state = 'ready'; // ready | running | won | lost
      this.failReason = null; this.minHazardDist = 99; this.events = [];
      this.rng = mulberry((level.seed || 1) * 7919 + 17);
      this.bees = []; this.rocks = []; this.statics = []; this.spawners = []; this.planks = [];
      this.gold = level.gold ? { x: level.gold.x, y: level.gold.y, taken: false } : null;
      this.closest = { d: 99, t: 0, x: level.hero.x, y: level.hero.y };
      this.ink = null; this.inkPts = null; this.hits = [];
      this._build();
      this.world.on('begin-contact', (c) => this._contact(c));
    }
    _fix(body, shape, cat, extra) {
      const mask = extra && extra.mask !== undefined ? extra.mask : 0xffff;
      return body.createFixture(shape, Object.assign({ density: 1, friction: 0.6, restitution: 0, filterCategoryBits: cat, filterMaskBits: mask }, extra || {}));
    }
    _build() {
      const L = this.level, w = this.world;
      const g = w.createBody({ type: 'static' }); g.setUserData({ kind: 'ground' }); this.ground = g;
      for (const poly of L.ground || []) {
        const v = []; for (let i = 0; i < poly.length; i += 2) v.push({ x: poly[i], y: poly[i + 1] });
        this._fix(g, new pl.Chain(v, false), CAT.GROUND, { friction: 0.8 });
      }
      for (const b of L.blocks || []) this._fix(g, new pl.Box(b.w / 2, b.h / 2, { x: b.x, y: b.y }, b.a || 0), CAT.GROUND, { friction: 0.8 });
      for (const s of L.spikes || []) {
        const f = this._fix(g, new pl.Edge({ x: s.x1, y: s.y1 }, { x: s.x2, y: s.y2 }), CAT.SPIKE);
        f.setUserData({ kind: 'spike' });
      }
      for (const sw of L.seesaws || []) { // plank on a pivot: falling ink or rocks can tip it
        const pb = w.createBody({ type: 'dynamic', position: { x: sw.x, y: sw.y }, angle: sw.a || 0, angularDamping: 0.3 });
        pb.setUserData({ kind: 'plank' });
        this._fix(pb, new pl.Box(sw.w / 2, 0.11), CAT.GROUND, { density: 0.8, friction: 0.7 });
        w.createJoint(new pl.RevoluteJoint({}, g, pb, { x: sw.x, y: sw.y }));
        this.planks.push({ b: pb, w: sw.w });
      }
      const h = w.createBody({ type: 'dynamic', position: { x: L.hero.x, y: L.hero.y }, fixedRotation: true });
      h.setUserData({ kind: 'hero' });
      for (const oy of [-HERO_HH, HERO_HH]) this._fix(h, new pl.Circle({ x: 0, y: oy }, HERO_R), CAT.HERO, { density: 1.6, friction: 0.9 });
      this._fix(h, new pl.Box(HERO_R * 0.98, HERO_HH), CAT.HERO, { density: 1.6, friction: 0.9 });
      this.hero = h;
      for (const hv of L.hives || []) this.spawners.push({ kind: 'bee', x: hv.x, y: hv.y, n: hv.n || 10, every: 0.11, next: 0.15, made: 0, mix: hv.mix || null });
      for (const r of L.rocks || []) this.spawners.push({ kind: 'rock', x: r.x, y: r.y, r: r.r || 0.45, at: r.delay || 0, made: 0, n: 1, bouncy: !!r.bouncy });
    }
    // Is a point allowed for drawing? (outside static geometry, hero, no-draw zones, inside bounds)
    canDrawAt(x, y) {
      const L = this.level;
      if (x < -0.5 || x > W + 0.5 || y < -0.5 || y > H + 2) return false;
      for (const z of L.noDraw || []) if (x > z.x - z.w / 2 && x < z.x + z.w / 2 && y > z.y - z.h / 2 && y < z.y + z.h / 2) return false;
      const hp = this.hero.getPosition();
      if (heroDist(x, y, hp) < HERO_R + INK_T + 0.06) return false;
      for (const hv of L.hives || []) if (Math.hypot(x - hv.x, y - hv.y) < 0.75) return false;
      for (let f = this.ground.getFixtureList(); f; f = f.getNext()) {
        const t = f.getType();
        if (t === 'polygon' && f.testPoint({ x, y })) return false;
      }
      // keep a small gap from chains/edges so ink never starts inside terrain
      if (this._distToTerrain(x, y) < INK_T + 0.03) return false;
      return true;
    }
    _distToTerrain(x, y) {
      let best = 99;
      const seg = (ax, ay, bx, by) => { const dx = bx - ax, dy = by - ay, l2 = dx * dx + dy * dy || 1e-9; let t = ((x - ax) * dx + (y - ay) * dy) / l2; t = t < 0 ? 0 : t > 1 ? 1 : t; const d = Math.hypot(x - ax - dx * t, y - ay - dy * t); if (d < best) best = d; };
      for (const poly of this.level.ground || []) for (let i = 0; i + 3 < poly.length; i += 2) seg(poly[i], poly[i + 1], poly[i + 2], poly[i + 3]);
      for (const s of this.level.spikes || []) seg(s.x1, s.y1, s.x2, s.y2);
      // terrain below a ground chain counts as solid
      for (const poly of this.level.ground || []) {
        for (let i = 0; i + 3 < poly.length; i += 2) {
          const ax = poly[i], ay = poly[i + 1], bx = poly[i + 2], by = poly[i + 3];
          if (x >= Math.min(ax, bx) && x <= Math.max(ax, bx) && bx !== ax) { const gy = ay + (by - ay) * (x - ax) / (bx - ax); if (y < gy) return 0; }
        }
      }
      return best;
    }
    // Validates a stroke: returns cleaned points or null.
    validateStroke(pts) {
      const p = simplify(pts, 0.16);
      if (p.length < 2 || strokeLength(p) < 0.35) return null;
      if (strokeLength(p) > this.level.inkMax + 1e-6) return null;
      for (let i = 0; i < p.length; i++) {
        if (!this.canDrawAt(p[i].x, p[i].y)) return null;
        if (i > 0) { // check midpoints along long segments
          const a = p[i - 1], b = p[i], n = Math.ceil(Math.hypot(b.x - a.x, b.y - a.y) / 0.12);
          for (let k = 1; k < n; k++) { const t = k / n; if (!this.canDrawAt(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t)) return null; }
        }
      }
      return p;
    }
    placeStroke(pts) {
      const p = this.validateStroke(pts);
      if (!p) return false;
      const ink = INKS[this.level.ink || 'normal'];
      const b = this.world.createBody({ type: ink.type, position: { x: 0, y: 0 }, bullet: true, angularDamping: 0.1 });
      b.setUserData({ kind: 'ink' });
      const opt = { density: ink.density, friction: ink.friction, restitution: ink.restitution };
      for (let i = 0; i < p.length; i++) {
        this._fix(b, new pl.Circle({ x: p[i].x, y: p[i].y }, INK_T), CAT.INK, opt);
        if (i > 0) {
          const a = p[i - 1], c = p[i], len = Math.hypot(c.x - a.x, c.y - a.y);
          this._fix(b, new pl.Box(len / 2, INK_T, { x: (a.x + c.x) / 2, y: (a.y + c.y) / 2 }, Math.atan2(c.y - a.y, c.x - a.x)), CAT.INK, opt);
        }
      }
      this.ink = b; this.inkPts = p; this.inkLen = strokeLength(p);
      this.state = 'running'; this.started = true;
      return true;
    }
    _contact(c) {
      const fa = c.getFixtureA(), fb = c.getFixtureB();
      const ba = fa.getBody(), bb = fb.getBody();
      const ka = (fa.getUserData() || ba.getUserData() || {}).kind, kb = (fb.getUserData() || bb.getUserData() || {}).kind;
      const pair = (k) => (ka === 'hero' && kb === k) || (kb === 'hero' && ka === k);
      if (this.state !== 'running') return;
      if ((ka === 'bee' && kb === 'ink') || (kb === 'bee' && ka === 'ink')) { if (this.hits.length < 40) { const bp = (ka === 'bee' ? ba : bb).getPosition(); this.hits.push({ x: bp.x, y: bp.y }); } }
      if (pair('bee')) this._lose('bee');
      else if (pair('spike')) this._lose('spike');
      else if (pair('rock')) {
        const rock = ka === 'rock' ? ba : bb;
        const v = rock.getLinearVelocity(), hv = this.hero.getLinearVelocity();
        if (Math.hypot(v.x - hv.x, v.y - hv.y) > 1.2) this._lose('rock');
      }
    }
    _lose(reason) { if (this.state === 'running') { this.state = 'lost'; this.failReason = reason; this.events.push({ t: this.t, e: 'lost', reason }); } }
    step() {
      if (this.state !== 'running') return;
      this.t += DT;
      const hp = this.hero.getPosition();
      for (const s of this.spawners) {
        if (s.kind === 'bee') {
          while (s.made < s.n && this.t >= s.next) {
            const type = s.mix ? s.mix[s.made % s.mix.length] : 'n';
            const big = type === 'b', rad = big ? BEE_R * 1.6 : BEE_R;
            const b = this.world.createBody({ type: 'dynamic', position: { x: s.x, y: s.y }, gravityScale: 0, linearDamping: 0.6 });
            b.setUserData({ kind: 'bee' });
            this._fix(b, new pl.Circle(rad), CAT.BEE, { density: big ? 2.2 : 0.5, restitution: 0.5, mask: 0xffff & ~CAT.BEE });
            const a = this.rng() * Math.PI * 2;
            b.setLinearVelocity({ x: Math.cos(a) * 2.5, y: Math.sin(a) * 2.5 });
            this.bees.push({ b, type, r: rad, ph: this.rng() * 6.28, f: 2 + this.rng() * 3, sp: (big ? 2.4 : 3.0) + this.rng() * 0.8, side: this.rng() < 0.5 ? -1 : 1 });
            s.made++; s.next += s.every;
          }
        } else if (s.kind === 'rock' && !s.made && this.t >= s.at) {
          const b = this.world.createBody({ type: 'dynamic', position: { x: s.x, y: s.y }, angularDamping: 0.2 });
          b.setUserData({ kind: 'rock' });
          this._fix(b, new pl.Circle(s.r), CAT.ROCK, { density: 3, friction: 0.5, restitution: s.bouncy ? 0.85 : 0.25 });
          this.rocks.push({ b, r: s.r, bouncy: s.bouncy }); s.made = 1;
        }
      }
      for (const be of this.bees) {
        const p = be.b.getPosition(), v = be.b.getLinearVelocity();
        let dx = hp.x - p.x, dy = hp.y - p.y; const d = Math.hypot(dx, dy) || 1;
        if (d < this.minHazardDist) this.minHazardDist = d;
        const gap = heroDist(p.x, p.y, hp) - HERO_R - be.r; if (gap < this.closest.d) this.closest = { d: gap, t: this.t, x: (p.x + hp.x) / 2, y: (p.y + hp.y) / 2 };
        if (be.type === 's' && d > 1.4) { dx += -dy * be.side * 0.9; dy += dx * be.side * 0.9; } // sneaky: circles around
        const dl = Math.hypot(dx, dy) || 1; dx /= dl; dy /= dl;
        const wob = Math.sin(this.t * be.f + be.ph) * 0.7, cs = Math.cos(wob), sn = Math.sin(wob);
        const tx = (dx * cs - dy * sn) * be.sp, ty = (dx * sn + dy * cs) * be.sp;
        // swarm separation: bees keep a little distance from each other like a real swarm
        let sx = 0, sy = 0;
        for (const o of this.bees) { if (o === be) continue; const q = o.b.getPosition(), ox = p.x - q.x, oy = p.y - q.y, od = ox * ox + oy * oy; if (od < 0.16 && od > 1e-6) { sx += ox / od; sy += oy / od; } }
        const m = be.b.getMass();
        be.b.applyForceToCenter({ x: ((tx - v.x) * 6 + sx * 0.25) * m, y: ((ty - v.y) * 6 + sy * 0.25) * m }, true);
      }
      for (const r of this.rocks) { const p = r.b.getPosition(); const d = Math.hypot(hp.x - p.x, hp.y - p.y) - r.r; if (d < this.minHazardDist) this.minHazardDist = d; if (heroDist(p.x, p.y, hp) - HERO_R - r.r < this.closest.d) this.closest = { d: heroDist(p.x, p.y, hp) - HERO_R - r.r, t: this.t, x: (p.x + hp.x) / 2, y: (p.y + hp.y) / 2 }; }
      // fans push bees and rocks
      for (const f of this.level.fans || []) {
        const fx = Math.cos(f.dir) * f.force, fy = Math.sin(f.dir) * f.force;
        const inF = (p) => Math.abs(p.x - f.x) < f.w / 2 && Math.abs(p.y - f.y) < f.h / 2;
        for (const be of this.bees) { const p = be.b.getPosition(); if (inF(p)) be.b.applyForceToCenter({ x: fx * be.b.getMass(), y: fy * be.b.getMass() }, true); }
        for (const r of this.rocks) { const p = r.b.getPosition(); if (inF(p)) r.b.applyForceToCenter({ x: fx * r.b.getMass() * 0.5, y: fy * r.b.getMass() * 0.5 }, true); }
      }
      // announced events: wind gusts and quakes
      const ev = this.level.event;
      if (ev && this.t >= ev.t && this.t < ev.t + (ev.dur || 0.8)) {
        if (ev.type === 'wind') {
          const push = (b, k) => b.applyForceToCenter({ x: ev.force * b.getMass() * k, y: 0 }, true);
          for (const be of this.bees) push(be.b, 1); for (const r of this.rocks) push(r.b, 0.6);
          if (this.ink && this.ink.getType() === 'dynamic') push(this.ink, 0.35);
        } else if (ev.type === 'quake' && Math.floor(this.t / DT) % 6 === 0) {
          const kick = (b) => { const m = b.getMass(); b.applyLinearImpulse({ x: (this.rng() - 0.5) * ev.force * m, y: this.rng() * ev.force * 0.6 * m }, b.getWorldCenter(), true); };
          if (this.ink && this.ink.getType() === 'dynamic') kick(this.ink); for (const r of this.rocks) kick(r.b); kick(this.hero);
        }
      }
      // golden seed: collected when any part of the ink passes over it
      if (this.gold && !this.gold.taken && this.ink) {
        const ip = this.ink.getPosition(), ia = this.ink.getAngle(), c = Math.cos(ia), sn = Math.sin(ia);
        for (const v of this.inkPts) { const x = ip.x + v.x * c - v.y * sn, y = ip.y + v.x * sn + v.y * c; if (Math.hypot(x - this.gold.x, y - this.gold.y) < 0.38) { this.gold.taken = true; this.events.push({ t: this.t, e: 'gold' }); break; } }
      }
      this.world.step(DT, 8, 3);
      const h = this.hero.getPosition();
      if (h.y < -2 || h.x < -1.5 || h.x > W + 1.5) this._lose('fall');
      if (this.state === 'running' && this.t >= (this.level.survive || 6)) { this.state = 'won'; this.events.push({ t: this.t, e: 'won' }); }
    }
    // Runs a whole attempt headlessly. Returns {won, reason, t, minDist}.
    static run(level, pts) {
      const s = new Sim(level);
      if (!s.placeStroke(pts)) return { won: false, reason: 'invalid', t: 0, minDist: 99 };
      const maxSteps = Math.ceil(((level.survive || 6) + 0.1) / DT);
      for (let i = 0; i < maxSteps && s.state === 'running'; i++) s.step();
      return { won: s.state === 'won', reason: s.failReason, t: s.t, minDist: s.minHazardDist, inkLen: s.inkLen, gold: !!(s.gold && s.gold.taken), closest: s.closest };
    }
  }
  return { Sim, DT, W, H, HERO_R, HERO_HH, heroDist, BEE_R, INK_T, INKS, simplify, strokeLength, mulberry };
});
