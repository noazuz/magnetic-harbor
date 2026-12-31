// 3D portraits of the speakers for the dialogue card.
// Usage: node concepts/dialogue_3d/build_portraits.mjs  -> art/models/pasha.glb, ostap.glb, mermaid_portrait.glb
// Every part is sculpted as a distance field with soft joints and meshed with
// surface nets. Normals come from the field itself; COLOR_0 holds the paint and
// its alpha the baked occlusion of the whole bust.
// One unit is half a head; the face looks to +z, the head turns around (0,-.75,-.12).
import { writeFileSync } from 'fs';
import { dirname, join } from 'path';
import { fileURLToPath } from 'url';
const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'art', 'models');
const { sqrt, abs, min, max, sin, cos, hypot, exp, PI, atan2 } = Math;
const clamp = (x, a, b) => min(b, max(a, x));
const mix = (a, b, t) => a + (b - a) * t;
const step = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const smin = (a, b, k) => { const h = max(k - abs(a - b), 0) / k; return min(a, b) - h * h * k * .25; };
const smax = (a, b, k) => -smin(-a, -b, k);
const ball = (p, c, r) => hypot(p[0] - c[0], p[1] - c[1], p[2] - c[2]) - r;
const egg = (p, c, r) => {
  const x = p[0] - c[0], y = p[1] - c[1], z = p[2] - c[2];
  const k0 = hypot(x / r[0], y / r[1], z / r[2]);
  const k1 = hypot(x / r[0] ** 2, y / r[1] ** 2, z / r[2] ** 2);
  return k1 < 1e-6 ? -min(...r) : k0 * (k0 - 1) / k1;
};
const cone = (p, a, b, ra, rb) => { // capsule with two radii
  const bx = b[0] - a[0], by = b[1] - a[1], bz = b[2] - a[2];
  const px = p[0] - a[0], py = p[1] - a[1], pz = p[2] - a[2];
  const t = clamp((px * bx + py * by + pz * bz) / (bx * bx + by * by + bz * bz + 1e-9), 0, 1);
  return hypot(px - bx * t, py - by * t, pz - bz * t) - mix(ra, rb, t);
};
const chain = (p, pts, rr, k = .02) => { let d = 9; for (let i = 1; i < pts.length; i++) d = smin(d, cone(p, pts[i - 1], pts[i], rr[i - 1], rr[i]), k); return d; };
const mirror = p => [abs(p[0]), p[1], p[2]];
let seed = 5;
const rnd = () => { seed = (seed * 16807) % 2147483647; return seed / 2147483647; };
const span = (a, b) => a + (b - a) * rnd();
const hex = c => [0, 2, 4].map(i => parseInt(c.slice(i, i + 2), 16) / 255);
const blend = (a, b, t) => a.map((v, i) => mix(v, b[i], t));
const hash = (x, y, z) => { const s = sin(x * 127.1 + y * 311.7 + z * 74.7) * 43758.5453; return s - Math.floor(s); };
const noise = (x, y, z) => {
  const i = Math.floor(x), j = Math.floor(y), k = Math.floor(z); let u = x - i, v = y - j, w = z - k;
  u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); w = w * w * (3 - 2 * w);
  const h = (a, b, c) => hash(i + a, j + b, k + c);
  return mix(mix(mix(h(0, 0, 0), h(1, 0, 0), u), mix(h(0, 1, 0), h(1, 1, 0), u), v), mix(mix(h(0, 0, 1), h(1, 0, 1), u), mix(h(0, 1, 1), h(1, 1, 1), u), v), w);
};
// Strands of hair: [a,b,ra,rb] with a coarse bound, tested only when near.
const strands = list => p => {
  let d = 9;
  for (const s of list) {
    const far = hypot(p[0] - s.m[0], p[1] - s.m[1], p[2] - s.m[2]) - s.reach;
    if (far > d + .03) continue;
    d = smin(d, chain(p, s.pts, s.rr, .02), .028);
  }
  return d;
};
const strand = (pts, rr) => {
  const m = [0, 1, 2].map(i => pts.reduce((a, q) => a + q[i], 0) / pts.length);
  return { pts, rr, m, reach: max(...pts.map((q, i) => hypot(q[0] - m[0], q[1] - m[1], q[2] - m[2]) + rr[i])) };
};

// --- Surface nets ---------------------------------------------------------
function net(f, lo, hi, h) {
  const n = lo.map((a, i) => Math.ceil((hi[i] - a) / h) + 1), [nx, ny, nz] = n;
  const v = new Float32Array(nx * ny * nz).fill(1), B = 6;
  const at = (i, j, k) => i + nx * (j + ny * k);
  for (let k = 0; k < nz; k += B) for (let j = 0; j < ny; j += B) for (let i = 0; i < nx; i += B) {
    const c = [lo[0] + (i + B / 2) * h, lo[1] + (j + B / 2) * h, lo[2] + (k + B / 2) * h];
    const d = f(c);
    if (abs(d) > h * B * 1.6 + .05) { for (let c2 = k; c2 < min(nz, k + B); c2++) for (let b = j; b < min(ny, j + B); b++) for (let a = i; a < min(nx, i + B); a++) v[at(a, b, c2)] = d; continue; }
    for (let c2 = k; c2 < min(nz, k + B); c2++) for (let b = j; b < min(ny, j + B); b++) for (let a = i; a < min(nx, i + B); a++) v[at(a, b, c2)] = f([lo[0] + a * h, lo[1] + b * h, lo[2] + c2 * h]);
  }
  const id = new Int32Array(nx * ny * nz).fill(-1), pos = [], tri = [];
  const E = [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]];
  for (let k = 0; k < nz - 1; k++) for (let j = 0; j < ny - 1; j++) for (let i = 0; i < nx - 1; i++) {
    const q = []; let s = 0;
    for (let c = 0; c < 8; c++) { const x = v[at(i + (c & 1), j + (c >> 1 & 1), k + (c >> 2))]; q.push(x); if (x < 0) s++; }
    if (!s || s === 8) continue;
    let x = 0, y = 0, z = 0, m = 0;
    for (const [a, b] of E) if ((q[a] < 0) !== (q[b] < 0)) {
      const t = q[a] / (q[a] - q[b]);
      x += mix(a & 1, b & 1, t); y += mix(a >> 1 & 1, b >> 1 & 1, t); z += mix(a >> 2, b >> 2, t); m++;
    }
    id[at(i, j, k)] = pos.length;
    pos.push([lo[0] + (i + x / m) * h, lo[1] + (j + y / m) * h, lo[2] + (k + z / m) * h]);
  }
  const quad = (a, b, c, d, flip) => { if (min(a, b, c, d) < 0) return; flip ? tri.push(a, c, b, a, d, c) : tri.push(a, b, c, a, c, d); };
  for (let k = 1; k < nz - 1; k++) for (let j = 1; j < ny - 1; j++) for (let i = 1; i < nx - 1; i++) {
    const s = v[at(i, j, k)] < 0;
    if (s !== v[at(i + 1, j, k)] < 0) quad(id[at(i, j - 1, k - 1)], id[at(i, j, k - 1)], id[at(i, j, k)], id[at(i, j - 1, k)], !s);
    if (s !== v[at(i, j + 1, k)] < 0) quad(id[at(i - 1, j, k - 1)], id[at(i - 1, j, k)], id[at(i, j, k)], id[at(i, j, k - 1)], !s);
    if (s !== v[at(i, j, k + 1)] < 0) quad(id[at(i - 1, j - 1, k)], id[at(i, j - 1, k)], id[at(i, j, k)], id[at(i - 1, j, k)], !s);
  }
  // Godot takes clockwise fronts, glTF counter-clockwise: tri is glTF order.
  const e = h * .5;
  const nor = pos.map(p => {
    const g = [0, 1, 2].map(a => { const u = [...p], w = [...p]; u[a] += e; w[a] -= e; return f(u) - f(w); });
    const l = hypot(...g) || 1; return g.map(x => x / l);
  });
  return { pos, nor, tri };
}

// --- Faces ----------------------------------------------------------------
function face(o) {
  const eye = o.eye;
  return q => {
    const p = mirror(q);
    let d = egg(p, [0, .30, -.12], [.73, .77, .85]);
    d = smin(d, egg(p, [0, -.16, .13], [o.wide, .74, .62]), .22);
    d = smin(d, cone(p, [o.jaw ? .43 : .50, -.36, -.02], [o.jaw ? .12 : .17, o.chinAt ?? -.80, .44], o.jaw ?? .15, o.jaw ?? .15), .24);
    d = smin(d, ball(p, [0, o.chinAt ?? -.79, .47], o.chin), .20);
    d = smin(d, ball(p, [.37, -.10, .44], o.cheek), .20);
    d = smin(d, chain(p, [[0, .20, .66], [.25, .235, .62], [.45, .15, .45]], [.10, .11, .09]), .13);
    // Sockets and a thin living lid around each eyeball.
    d = smax(d, -egg(p, [eye[0], eye[1], eye[2] + .33], [.20, .13, .17]), .12);
    d = smin(d, ball(p, eye, o.ball + .022), .045);
    const ex = (p[0] - eye[0]) / o.lid[0], up = p[1] - eye[1] - .012 * (ex + .3);
    const arch = up > 0 ? o.lid[1] * (1 - abs(ex) ** 2.2) : o.lid[2] * (1 - ex * ex);
    if (p[2] > eye[2]) d = smax(d, -(max(abs(up) - max(arch, 0), abs(ex) * o.lid[0] - o.lid[0]) * .7), .012);
    // Nose.
    d = smin(d, chain(p, [[0, .15, .68], [0, -.02, .77], [0, -.20 + (o.snub ?? 0), .87 - (o.snub ?? 0) * .5]], [.06, .068 - (o.snub ?? 0) * .3, o.nose]), .085);
    d = smin(d, egg(p, [.070 + o.nose * .28 - (o.snub ?? 0) * .35, -.240 + (o.snub ?? 0), .80], [.056 - (o.snub ?? 0) * .25, .050 - (o.snub ?? 0) * .2, .080]), .05);
    d = smax(d, -egg(p, [.055 - (o.snub ?? 0) * .3, -.292 + (o.snub ?? 0), .845], [.030 - (o.snub ?? 0) * .2, .018 - (o.snub ?? 0) * .1, .04]), .02);
    // Soft pads where the lips are painted, and the hollow under them.
    d = smin(d, chain(p, [[0, -.445, .755], [.10, -.452, .73], [.20, -.462, .65]], [.045, .036, .012]), .06);
    d = smin(d, chain(p, [[0, -.525, .745], [.09, -.518, .722], [.17, -.490, .66]], [.050, .040, .010]), .06);
    d = smax(d, -egg(p, [0, -.625, .80], [.13, .035, .07]), .08);
    // Ears.
    let ear = egg(p, [.755, .02, -.10], [.075, .20, .135]);
    ear = smax(ear, -egg(p, [.825, .035, -.055], [.05, .125, .075]), .035);
    ear = smin(ear, egg(p, [.765, .02, -.10], [.03, .06, .05]), .03);
    d = smin(d, ear, .05);
    d = smin(d, cone(p, [0, -.70, -.16], [0, -1.55, -.26], ...(o.neck ?? [.335, .37])), .10);
    if (o.wrinkles) {
      for (let i = 0; i < 3; i++) d = smax(d, -cone(p, [0, .385 + i * .085, .74 - i * .055], [.33, .37 + i * .085, .60 - i * .055], .009, .004), .035);
      d = smax(d, -chain(p, [[.115, -.19, .79], [.20, -.30, .69], [.25, -.40, .60]], [.012, .016, .008]), .05);
      for (let i = 0; i < 3; i++) d = smax(d, -cone(p, [.43, eye[1] - .01 + (i - 1) * .02, .52], [.56, eye[1] - .01 + (i - 1) * .075, .34], .009, .004), .03);
      d = smin(d, egg(p, [eye[0], eye[1] - .125, .66], [.12, .035, .06]), .05);
    }
    return d;
  };
}
const skinPaint = (base, o) => q => {
  const p = mirror(q);
  let c = blend(base, hex('b0563f'), .34 * exp(-(((p[0] - .37) / .17) ** 2 + ((p[1] + .16) / .15) ** 2)) * step(.2, .5, p[2]));
  c = blend(c, hex('b0513c'), .34 * exp(-((p[0] / .14) ** 2 + ((p[1] + .22) / .10) ** 2)) * step(.6, .8, p[2]) * o.ruddy);
  c = blend(c, hex('b0563f'), .35 * step(.70, .82, p[0]) * step(-.3, 0, p[1]));
  c = blend(c, hex('6d4436'), .20 * exp(-(((p[0] - o.eye[0]) / .20) ** 2 + ((p[1] - o.eye[1] + .02) / .12) ** 2)) * step(.3, .6, p[2]));
  c = blend(c, hex('5b4a45'), o.stubble * step(-.28, -.50, p[1]) * step(-.98, -.8, p[1]) * (1 - .8 * exp(-((p[0] / .2) ** 2 + ((p[1] + .48) / .07) ** 2))));
  c = blend(c, hex('7a4636'), step(-.92, -1.2, p[1]) * .35);
  return c.map(v => v * (.96 + .08 * noise(q[0] * 9, q[1] * 9, q[2] * 9)));
};
const hairPaint = (dark, light, f = 1) => p => {
  const n = noise(p[0] * 13 * f, p[1] * 5 * f, p[2] * 13 * f) * .6 + noise(p[0] * 31, p[1] * 11, p[2] * 31) * .4;
  return blend(dark, light, step(.38, .78, n) * .8 + .2 * step(.5, 1.1, p[1]));
};

function pasha() {
  seed = 11;
  const o = { eye: [.262, .035, .53], ball: .185, lid: [.150, .090, .062], wide: .57, chin: .165, cheek: .17, nose: .080, ruddy: .6, stubble: .16 };
  const skin = face(o);
  // Tousled hair: a close cap under some two hundred separate locks.
  const cap = q => {
    const p = mirror(q);
    let d = egg(p, [0, .36, -.16], [.79, .80, .89]);
    const line = .50 - .20 * step(.35, .66, p[0]);         // the forehead stays bare
    d = smax(d, -max(-(p[2] - .20 - .35 * step(.62, .3, p[0])), p[1] - line), .05);
    d = smax(d, -max(-(p[2] + .02), p[1] - .16), .04);                       // in front of the ears
    return smax(d, -(p[1] + .42 + .3 * p[2]), .06);
  };
  const list = [];
  const crown = [.12, 1.05, -.18];
  for (let i = 0; i < 150; i++) {
    const y = 1 - 1.18 * (i + .5) / 150, a = i * 2.39996 + span(-.2, .2), r = sqrt(max(0, 1 - y * y));
    const n = [r * cos(a), y, r * sin(a)];
    const root = [n[0] * .74, .36 + n[1] * .75, -.16 + n[2] * .84];
    if (root[2] > .16 && root[1] < .60) continue;
    if (root[2] > -.02 && root[1] < .22) continue;
    let away = [root[0] - crown[0], (root[1] - crown[1]) * .8, root[2] - crown[2]];
    const l = hypot(...away) || 1; away = away.map((v, k) => v / l + n[k] * .30 + span(-.42, .42));
    const m = hypot(...away), len = span(.30, .50) * (root[1] > .5 ? 1.0 : .62);
    const e = away.map(v => v / m * len);
    const lift = root[1] > .55 ? .10 : .0;
    list.push(strand([root, root.map((v, k) => v + e[k] * .5 + n[k] * .09), [root[0] + e[0] + n[0] * .02, root[1] + e[1] + lift - .04, root[2] + e[2] + n[2] * .02]], [span(.10, .14), span(.075, .10), .012]));
  }
  // The ragged fringe.
  for (let i = 0; i < 17; i++) {
    const x = mix(-.60, .60, i / 16) + span(-.02, .02), z = .60 - .50 * x * x;
    const drop = span(.16, .30) + .12 * abs(x), way = span(-.03, .11);
    list.push(strand([[x * .86, .82, z - .22], [x, .70, z + .075], [x + way, .68 - drop, z + .175 - .34 * x * x]], [.11, .090, .012]));
  }
  for (const s of [-1, 1]) for (let i = 0; i < 5; i++) list.push(strand([[s * .70, .40 - i * .05, .13 - i * .06], [s * .745, .22 - i * .05, .14 - i * .055], [s * .73, .03 - i * .03, .15 - i * .05]], [.07, .05, .012]));
  const locks = strands(list);
  const hair = p => smin(cap(p), locks(p), .04);
  const brows = q => {
    const s = q[0] > 0 ? 1 : 0, p = mirror(q), y = s * .012;
    let d = 9;
    for (let i = 0; i < 9; i++) {
      const t = i / 8, x = mix(.115, .445, t), h = .252 + y + .038 * sin(PI * min(1, t * 1.1) * .8) - .035 * t * t, z = .775 - .30 * t * t;
      d = smin(d, cone(p, [x, h - .015, z], [x + .085, h + .010 - .03 * t, z + .004 - .06 * t], mix(.046, .030, t), .012), .03);
    }
    return d;
  };
  // Scarf: two loose wraps and hanging ends, with folds along the turn.
  const wrap = (p, c, R, r, tilt, ph) => {
    const y = p[1] - c[1] - tilt * p[0] - .16 * (p[2] - c[2]) * -1, x = p[0] - c[0], z = p[2] - c[2];
    const a = atan2(z, x), rad = hypot(x / R[0], z / R[1]), away = (rad - 1) * min(R[0], R[1]);
    const u = away / r[0], v = y / r[1];
    const fold = .028 * sin(atan2(v, u) * 4 + a * 1.5 + ph) + .018 * sin(atan2(v, u) * 7 - a * 2.0 + ph * 2);
    return (hypot(u, v) - 1) * min(r[0], r[1]) * .8 + fold;
  };
  const scarf = p => {
    let d = wrap(p, [0, -1.27, -.12], [.56, .58], [.17, .19], .05, 0);
    d = smin(d, wrap(p, [.02, -1.52, -.08], [.72, .72], [.19, .20], -.07, 2.1), .03);
    const tail = (a, b, c, w) => { const q = [p[0], p[1], p[2]]; let e = chain(q, [a, b, c], [w, w * 1.1, w * .95]); return e + .022 * sin(q[0] * 34 + sin(q[1] * 5) * 1.2); };
    d = smin(d, tail([-.32, -1.60, .62], [-.36, -2.05, .74], [-.38, -2.75, .70], .19), .05);
    return smin(d, tail([-.05, -1.66, .66], [-.02, -2.1, .70], [.02, -2.75, .62], .17), .04);
  };
  const jacket = q => {
    const p = mirror(q);
    let d = cone(p, [.30, -1.95, -.22], [1.10, -2.14, -.26], .46, .43);
    d = smin(d, egg(p, [0, -2.75, -.18], [1.15, .98, .66]), .25);
    d = smin(d, cone(p, [1.17, -2.20, -.24], [1.42, -3.1, -.10], .42, .36), .16);
    d += .016 * sin(p[0] * 9 + p[1] * 13 + sin(p[1] * 6) * 1.6) * step(.7, 1.2, p[0]);
    // Opened collar and lapels, each a thick folded plate.
    const plate = (a, b, c, t) => { // triangle prism as three chains filled by a smooth hull
      let e = 9; for (let i = 0; i <= 13; i++) { const u = i / 13; e = smin(e, cone(p, blend(a, b, u), blend(a, c, u), t, t), .06); } return e; };
    d = smin(d, plate([.52, -1.60, .10], [.98, -1.86, .30], [.66, -2.16, .56], .055), .02);
    d = smin(d, plate([.56, -2.06, .56], [.98, -2.24, .42], [.42, -2.95, .74], .055), .02);
    d = smin(d, chain(p, [[.55, -1.62, -.62], [.70, -1.55, -.2], [.60, -1.66, .20]], [.09, .10, .06]), .05);
    return smax(d, -egg(p, [0, -1.70, .1], [.50, .50, .62]), .06);
  };
  const seams = p => { const q = mirror(p); return min(chain(q, [[.99, -1.87, .365], [.665, -2.18, .625], [.985, -2.25, .485]], [.017, .017, .017]), chain(q, [[.995, -2.27, .48], [.72, -2.62, .70], [.44, -2.98, .81]], [.017, .017, .017])); };
  const shirt = p => egg(p, [0, -2.45, .12], [.62, .95, .48]);
  return {
    name: 'pasha', all: [skin, hair, scarf, jacket],
    head: [
      ['Skin', skin, [-.95, -1.5, -1.05], [.95, 1.15, 1.05], .027, skinPaint(hex('dc9a6b'), o)],
      ['Hair', hair, [-1.15, -.6, -1.3], [1.15, 1.5, 1.05], .029, hairPaint(hex('231c1e'), hex('5b4034'))],
      ['Brows', brows, [-.6, .1, .3], [.6, .45, .9], .012, hairPaint(hex('1c1719'), hex('33262a'))]],
    body: [
      ['Scarf', scarf, [-1.1, -2.9, -1.1], [1.1, -.95, 1.1], .034, p => blend(hex('7a2f1e'), hex('9e4a2e'), noise(p[0] * 5, p[1] * 7, p[2] * 5))],
      ['Coat', jacket, [-1.95, -2.9, -.95], [1.95, -1.3, .95], .046, p => blend(hex('34414c'), hex('566370'), step(.3, .75, noise(p[0] * 4, p[1] * 4, p[2] * 4)))],
      ['Trim', seams, [-1.3, -3, -.2], [1.3, -1.6, 1], .011, () => hex('b98a5c')],
      ['Shirt', shirt, [-.7, -2.9, -.4], [.7, -1.4, .7], .05, () => hex('4a3329')]],
    eyes: o };
}

function ostap() {
  seed = 29;
  const o = { eye: [.262, .015, .52], ball: .160, lid: [.122, .043, .034], wide: .62, chin: .17, cheek: .225, nose: .122, ruddy: 1.2, stubble: 0, wrinkles: true };
  const skin = face(o);
  const list = [];
  // Beard: rows of locks that fall from the cheeks and gather under the chin.
  for (let row = 0; row < 6; row++) for (let i = 0; i < 19; i++) {
    const t = row / 5, a = mix(-1.60, 1.60, (i + (row % 2) * .5) / 18.5) + span(-.07, .07), c = cos(a), s = sin(a);
    const y = mix(-.33, -.86, t) + .24 * abs(s) * (1 - t) + span(-.06, .06);
    if (row < 2 && c > .80) continue;                         // leaves the mouth free
    if (row === 2 && c > .93) continue;
    const R = mix(.665, .47, t * t), z = -.02 + c * mix(.66, .56, t);
    const p0 = [s * R, y, z], len = span(.30, .46) + .14 * t * c;
    const p1 = [p0[0] * 1.03 + s * .03 + span(-.03, .03), y - len * .45, z + .075 * c + .03];
    const p2 = [p0[0] * .70 + span(-.07, .07), y - len, z - .015 + .05 * c];
    list.push(strand([p0, p1, p2], [span(.085, .115), span(.070, .095), .012]));
  }
  // Moustache.
  for (const s of [-1, 1]) for (let i = 0; i < 9; i++) {
    const t = i / 8, x = mix(.025, .27, t);
    list.push(strand([[s * x, -.335 - .03 * t, .835 - .20 * t * t], [s * (x + .045), -.405 - .035 * t, .850 - .24 * t], [s * (x + .105), -.462 - .09 * t, .795 - .27 * t]], [.045, .046, .010]));
  }
  // Under the lip, and grey hair at the temples and the nape.
  for (let i = 0; i < 5; i++) list.push(strand([[mix(-.10, .10, i / 4), -.60, .73], [mix(-.12, .12, i / 4), -.70, .77], [mix(-.08, .08, i / 4), -.82, .72]], [.045, .05, .012]));
  for (const s of [-1, 1]) for (let i = 0; i < 34; i++) {
    const a = mix(.10, -2.5, (i % 17) / 16), y = i < 17 ? .30 : .10;
    if (i >= 17 && a > -.45) continue;
    const x = s * .74 * cos(a * .62), z = -.12 + .82 * sin(a * .62) + .10;
    list.push(strand([[x, y, z], [x * 1.09, y - .13, z - .02], [x * 1.07, y - span(.24, .33), z - .05]], [.075, .070, .014]));
  }
  const hair = strands(list);
  const brows = q => {
    const p = mirror(q); let d = 9;
    for (let i = 0; i < 10; i++) {
      const t = i / 9, x = mix(.105, .46, t), h = .222 + .040 * sin(PI * t * .85) - .045 * t * t, z = .790 - .30 * t * t;
      d = smin(d, cone(p, [x, h - .02, z], [x + .08, h + .022 - .05 * t, z + .025 - .07 * t], .046, .011), .025);
    }
    return d;
  };
  // Flat cap: a soft crown leaning over a stiff peak.
  const cap = p => {
    const y = p[1] - .06 * p[0];
    const r = [p[0], y, p[2]];
    let d = egg(r, [0, .70, -.10], [.93, .30, .98]);
    d = smin(d, egg(r, [.03, .82, .10], [.80, .27, .80]), .14);
    d = smin(d, egg(r, [0, .52, -.13], [.80, .17, .87]), .10);
    const a = atan2(p[2] + .1, p[0]);
    d += .012 * sin(a * 7 + p[1] * 7) * step(.6, .8, p[1]) * step(1.1, .8, y);
    const peak = max(egg(r, [0, .50 - .16 * max(0, p[2] - .55), .62], [.62, .30, .50]), abs(y - .515 + .34 * max(0, p[2] - .45) + .16 * p[0] * p[0]) - .035);
    d = smin(d, peak, .035);
    return min(d, ball(p, [0, 1.09, 0.0], .06));
  };
  const capBand = p => smax(cap(p), -egg(p, [0, .30, -.12], [.715, .75, .83]), .02);
  const coat = q => {
    const p = mirror(q);
    let d = cone(p, [.35, -1.92, -.24], [1.20, -2.16, -.28], .50, .47);
    d = smin(d, egg(p, [0, -2.8, -.16], [1.28, 1.05, .72]), .25);
    d = smin(d, cone(p, [1.28, -2.24, -.26], [1.55, -3.1, -.10], .45, .40), .16);
    d += .016 * sin(p[0] * 8 + p[1] * 12 + sin(p[1] * 6) * 1.6) * step(.75, 1.25, p[0]);
    const plate = (a, b, c, t) => { let e = 9; for (let i = 0; i <= 14; i++) { const u = i / 14; e = smin(e, cone(p, blend(a, b, u), blend(a, c, u), t, t), .06); } return e; };
    d = smax(d, -max(egg(p, [0, -2.2, .55], [.40 + .10 * step(-2.6, -1.6, p[1]), 1.05, .62]), 0 - p[2]), .05);
    d = smin(d, plate([.47, -1.48, -.05], [1.02, -1.80, .30], [.60, -2.08, .56], .062), .02);
    d = smin(d, plate([.50, -2.00, .58], [1.02, -2.20, .46], [.34, -3.0, .84], .062), .02);
    d = smin(d, chain(p, [[0, -1.34, -.66], [.45, -1.34, -.45], [.55, -1.48, .06]], [.11, .11, .08]), .06);
    return smax(d, -egg(p, [0, -1.55, .0], [.44, .50, .52]), .05);
  };
  const edges = q => { const p = mirror(q); return min(chain(p, [[1.03, -1.81, .36], [.60, -2.10, .625], [1.03, -2.21, .525]], [.014, .014, .014]), chain(p, [[1.03, -2.23, .52], [.70, -2.62, .74], [.355, -3.0, .905]], [.014, .014, .014])); };
  const vest = q => { const p = mirror(q); let d = egg(p, [0, -2.55, .08], [.62, .95, .60]); d = smax(d, -(chain(p, [[0, -2.22, .75], [.36, -1.45, .5]], [.10, .24]) ), .03); return d; };
  const shirt = q => {
    const p = mirror(q); let d = egg(p, [0, -2.25, .04], [.55, .90, .52]);
    const plate = (a, b, c, t) => { let e = 9; for (let i = 0; i <= 11; i++) { const u = i / 11; e = smin(e, cone(p, blend(a, b, u), blend(a, c, u), t, t), .05); } return e; };
    d = smin(d, plate([.36, -1.28, .10], [.44, -1.66, .40], [.10, -1.72, .56], .04), .02);
    d = smax(d, -cone(p, [0, -1.2, .1], [0, -1.62, .42], .30, .10), .03);
    return d;
  };
  const buttons = q => { const p = mirror(q); return min(egg(p, [.66, -2.36, .765], [.070, .070, .035]), egg(q, [0, -2.42, .69], [.050, .050, .035]), egg(q, [0, -2.70, .70], [.050, .050, .035])); };
  return {
    name: 'ostap', all: [skin, hair, capBand, coat, shirt],
    head: [
      ['Skin', skin, [-.95, -1.5, -1.05], [.95, 1.15, 1.05], .027, skinPaint(hex('cf8a5f'), o)],
      ['Hair', hair, [-1.05, -1.5, -1.15], [1.05, .6, 1.05], .027, hairPaint(hex('9a938a'), hex('e9e2d2'), .9)],
      ['Brows', brows, [-.65, .05, .3], [.65, .45, .95], .012, hairPaint(hex('b0a89c'), hex('ece6d8'))],
      ['Cap', capBand, [-1.1, .2, -1.25], [1.1, 1.3, 1.3], .036, p => blend(hex('2b2d38'), hex('474a58'), noise(p[0] * 6, p[1] * 6, p[2] * 6))]],
    body: [
      ['Coat', coat, [-2.1, -2.95, -1.0], [2.1, -1.1, 1.05], .046, p => blend(hex('4a4126'), hex('75683c'), step(.25, .8, noise(p[0] * 4, p[1] * 4, p[2] * 4)))],
      ['Trim', edges, [-1.2, -3, 0], [1.2, -1.7, 1.05], .012, () => hex('a98a4c')],
      ['Vest', vest, [-.75, -2.95, -.6], [.75, -1.4, .8], .027, p => blend(hex('26374a'), hex('3a5066'), noise(p[0] * 7, p[1] * 7, p[2] * 7))],
      ['Shirt', shirt, [-.7, -2.4, -.6], [.7, -1.15, .75], .026, () => hex('ddd0b4')],
      ['Buttons', buttons, [-.8, -2.85, .55], [.8, -2.2, .85], .012, () => hex('c07a48')]],
    eyes: o };
}

function mermaid() {
  seed = 63;
  const o = { eye: [.272, .015, .515], ball: .212, lid: [.184, .112, .068], snub: .05, wide: .515, chin: .120, chinAt: -.735, cheek: .200, nose: .044, ruddy: .35, stubble: 0, jaw: .13, neck: [.250, .285] };
  const skin = face(o);
  // Parted in the middle, then long wet waves over both shoulders.
  const cap = q => {
    const p = mirror(q);
    let d = egg(p, [0, .36, -.18], [.80, .80, .88]);
    d = smax(d, -max(-(p[2] - .06), p[1] - (.70 - .95 * step(.10, .80, p[0]))), .06);
    d = smax(d, -(p[1] + .55 + .2 * p[2]), .06);
    return smax(d, -(.05 - abs(q[0])) - 4 * step(.75, .5, p[1]), .08);
  };
  const list = [];
  for (const s of [-1, 1]) for (let i = 0; i < 30; i++) {
    const t = i / 29, back = mix(.34, -.95, t), wave = span(.05, .11), ph = span(0, 6), end = -span(1.9, 2.55), out = mix(.66, .30, Math.max(0, t - .5) * 2);
    const pts = [[s * .03, 1.08 - .30 * step(.35, 0, t) - .12 * t, mix(.62, -.75, t)], [s * mix(.40, .46, t), .86 - .20 * step(.3, 0, t), mix(.62, -.95, t)], [s * (out + .10), .34, mix(.42, -1.02, t)]];
    for (let k = 1; k <= 7; k++) {
      const u = k / 7, y = .38 + (end - .38) * u, front = step(.45, 1, u) * (t < .55 ? 1 : 0);
      pts.push([s * (out + .20 + .16 * step(.4, .8, u) - .16 * front * t + wave * sin(u * 9 + ph)), y, back * (1 - .45 * u) + .58 * front * (1 - t) + wave * cos(u * 8 + ph)]);
    }
    list.push(strand(pts, [.06, .11, .125, .12, .115, .11, .10, .085, .06, .015].map(v => v * span(.85, 1.1))));
  }
  const locks = strands(list), hair = p => smax(smin(cap(p), locks(p), .04), -egg(p, [0, -.24, .60], [.58, .74, .50]), .06);
  const brows = q => {
    const p = mirror(q); let d = 9;
    for (let i = 0; i < 8; i++) { const t = i / 7, x = mix(.125, .43, t), h = .318 + .030 * sin(PI * t) - .058 * t * t, z = .772 - .30 * t * t; d = smin(d, cone(p, [x, h - .006, z], [x + .07, h + .012 - .05 * t, z - .05 * t], mix(.024, .017, t), .010), .02); }
    return d;
  };
  // Fins where the ears would be.
  const fins = q => {
    const p = mirror(q); let d = 9;
    for (let i = 0; i < 5; i++) { const a = mix(1.15, -.55, i / 4), l = [.34, .46, .50, .42, .28][i]; d = min(d, cone(p, [.74, .02, .02], [.74 + cos(a) * l, .02 + sin(a) * l, -.10], .034, .010)); }
    const u = p[0] - .74, v = p[1] - .02, r = hypot(u, v), a = atan2(v, u), web = max(abs(p[2] - .02 + .24 * r) - .012, r - .37 - .05 * cos(a * 13), abs(a - .3) * .5 - .42);
    return smin(d, web, .02);
  };
  // A close garment of fish scales up to the collarbone.
  const shape = q => {
    const p = mirror(q);
    let d = cone(p, [.20, -1.84, -.22], [.84, -1.98, -.22], .35, .29);
    d = smin(d, egg(p, [0, -2.7, -.16], [.88, 1.05, .52]), .25);
    d = smin(d, cone(p, [.92, -2.04, -.22], [1.10, -3.1, -.06], .28, .22), .10);
    return smin(d, cone(p, [0, -1.30, -.20], [0, -1.62, -.22], .315, .42), .16);
  };
  const scale = p => { const a = atan2(p[0], p[2] + .3) * 6.5, row = p[1] * 6.2, odd = Math.floor(row) & 1, u = a + odd * .5, fu = u - Math.floor(u) - .5, fv = row - Math.floor(row); return [clamp(1 - hypot(fu * 1.6, fv * 1.05), 0, 1), Math.floor(u) * 3.1 + Math.floor(row) * 7.7]; };
  const top = p => smax(shape(p) - .035 * scale(p)[0], -(egg(p, [0, -1.16, .02], [.42, .22, .60])), .03);
  const collar = p => { const x = p[0], y = p[1] + 1.255 - .10 * (p[2] + .2), z = p[2] + .20, a = atan2(z, x), r = hypot(x, z); return hypot(r - .318, y) - .030 - .010 * cos(a * 16); };
  const pearls = p => { let d = 9; for (let i = 0; i < 19; i++) { const a = mix(-.35, PI + .35, i / 18), s = sin(a), x = cos(a) * .43, y = -1.35 - .30 * max(0, s), z = -.20 + .60 * s; d = min(d, ball(p, [x, y, z], i === 9 ? .082 : .048)); } return d; };
  return {
    name: 'mermaid_portrait', all: [skin, hair, top, collar],
    head: [
      ['Skin', skin, [-.95, -1.5, -1.05], [.95, 1.15, 1.05], .027, skinPaint(hex('e3b092'), o)],
      ['Hair', hair, [-1.45, -2.75, -1.35], [1.45, 1.4, 1.05], .032, p => blend(hairPaint(hex('6a2418'), hex('c9622f'))(p), hex('2f8f86'), .75 * step(-1.1, -2.3, p[1]))],
      ['Brows', brows, [-.6, .1, .3], [.6, .45, .9], .011, () => hex('6d2f1d')],
      ['Fins', fins, [-1.35, -.55, -.35], [1.35, .65, .2], .014, p => blend(hex('2f9c92'), hex('e6b56a'), step(.95, 1.25, abs(p[0])))]],
    body: [
      ['Coat', top, [-1.5, -2.95, -.95], [1.5, -1.1, .75], .027, p => { const [k, id] = scale(p), n = hash(id, 3, 1); return blend(blend(hex('17555c'), hex('3fae9c'), .25 + .6 * n), hex('d8c27a'), .30 * step(.45, .1, k)); }],
      ['Trim', collar, [-.5, -1.5, -.75], [.5, -1.1, .35], .013, () => hex('c9a45c')],
      ['Buttons', pearls, [-.7, -1.8, -.6], [.7, -1.3, .65], .013, () => hex('e9e4dc')]],
    eyes: o };
}

// --- glTF -----------------------------------------------------------------
function write(who) {
  const chunks = [], views = [], acc = [], meshes = [], nodes = [], mats = [];
  let off = 0;
  const push = (arr, target, type, count, comp, extra = {}) => {
    const b = Buffer.from(arr.buffer, arr.byteOffset, arr.byteLength), pad = (4 - b.length % 4) % 4;
    views.push({ buffer: 0, byteOffset: off, byteLength: b.length, target }); chunks.push(b, Buffer.alloc(pad)); off += b.length + pad;
    acc.push({ bufferView: views.length - 1, componentType: comp, count, type, ...extra }); return acc.length - 1;
  };
  const solid = p => { let d = 9; for (const f of who.all) d = min(d, f(p)); return d; };
  const part = ([name, f, lo, hi, h, paint]) => {
    const m = net(f, lo, hi, h), n = m.pos.length, P = new Float32Array(n * 3), N = new Float32Array(n * 3), C = new Uint8Array(n * 4);
    m.pos.forEach((p, i) => {
      const g = m.nor[i]; P.set(p, i * 3); N.set(g, i * 3);
      let shade = 0; for (const [s, w] of [[.05, .9], [.12, .7], [.26, .5]]) shade += w * max(0, s - solid(p.map((v, k) => v + g[k] * s))) / s;
      const ao = clamp(1 - shade * .62, .12, 1), c = paint(p);
      C.set([...c.map(v => Math.round(clamp(v, 0, 1) * 255)), Math.round(ao * 255)], i * 4);
    });
    const lo2 = [0, 1, 2].map(k => m.pos.reduce((a, p) => min(a, Math.fround(p[k])), 1e9)), hi2 = [0, 1, 2].map(k => m.pos.reduce((a, p) => max(a, Math.fround(p[k])), -1e9));
    const at = { POSITION: push(P, 34962, 'VEC3', n, 5126, { min: lo2, max: hi2 }), NORMAL: push(N, 34962, 'VEC3', n, 5126), COLOR_0: push(C, 34962, 'VEC4', n, 5121, { normalized: true }) };
    const idx = push(new Uint32Array(m.tri), 34963, 'SCALAR', m.tri.length, 5125);
    mats.push({ name: name.toLowerCase(), pbrMetallicRoughness: {} });
    meshes.push({ name, primitives: [{ attributes: at, indices: idx, material: mats.length - 1 }] });
    nodes.push({ name, mesh: meshes.length - 1 }); console.log(who.name, name, m.tri.length / 3);
    return nodes.length - 1;
  };
  const head = who.head.map(part), body = who.body.map(part);
  nodes.push({ name: 'Head', children: head }, { name: 'Body', children: body });
  const json = { asset: { version: '2.0', generator: 'build_portraits.mjs' }, scene: 0, scenes: [{ nodes: [nodes.length - 2, nodes.length - 1] }], nodes, meshes, materials: mats, accessors: acc, bufferViews: views, buffers: [{ byteLength: off }] };
  let j = Buffer.from(JSON.stringify(json)); j = Buffer.concat([j, Buffer.alloc((4 - j.length % 4) % 4, 32)]);
  const bin = Buffer.concat(chunks), u = (...v) => { const b = Buffer.alloc(v.length * 4); v.forEach((x, i) => b.writeUInt32LE(x, i * 4)); return b; };
  writeFileSync(join(ROOT, who.name + '.glb'), Buffer.concat([u(0x46546C67, 2, 28 + j.length + bin.length), u(j.length, 0x4E4F534A), j, u(bin.length, 0x004E4942), bin]));
}
export { egg, ball, cone, chain, smin, smax, mix, step, clamp, blend, hex, hash, noise, net, strand, strands, mirror, write };
if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const only = process.argv[2];
  for (const make of [pasha, ostap, mermaid]) if (!only || make.name === only) write(make());
}
