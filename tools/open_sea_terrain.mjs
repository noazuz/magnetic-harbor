// The underwater landscape of the open sea, grown around its collision outline.
//
//   node tools/open_sea_terrain.mjs     (from the project root, no packages)
//
// The outline itself, with its caves, comes from tools/open_sea_outline.mjs, the
// labyrinth in the middle mountain from tools/open_sea_labyrinth.mjs.
//
// Reads the cliffs and the bed from balance/open_sea.tres, writes
// art/models/open_sea.glb and the footprints of the scenery back to the .tres.
// Ten pixels are one unit, the game lies in the plane z = 0, the sea at y = 0.
// The rock is one solid: its surface crosses z = 0 exactly on the outline which
// stops the magnet, rounds off towards the player and rises into hills behind.
import fs from "node:fs";
import zlib from "node:zlib";
import { carve, BOX, NODES, LINKS, AT } from "./open_sea_labyrinth.mjs";

const PROFILE = "balance/open_sea.tres", OUT = "art/models/open_sea.glb";
let profile = fs.readFileSync(PROFILE, "utf8");
const points = name => {
  const n = profile.match(new RegExp(`"?${name}"? = PackedVector2Array\\(([^)]+)\\)`))[1].split(",").map(Number);
  return n.flatMap((v, i) => i % 2 ? [] : [[v, n[i + 1]]]);
};
const LEFT = points("left_cliff"), RIGHT = points("right_cliff"), BED = points("профіль_дна");

// --- Small tools ------------------------------------------------------------
let seed = 20261230;
const rnd = () => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
const span = (a, b) => a + (b - a) * rnd();
const pick = list => list[Math.floor(rnd() * list.length)];
const clamp = (v, a = 0, b = 1) => Math.min(b, Math.max(a, v));
const step = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k];
const sub = (a, b) => add(a, b, -1);
const mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * clamp(t));
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const size = a => Math.hypot(...a);
const unit = a => mul(a, 1 / (size(a) || 1));
const ink = hex => [0, 2, 4].map(i => parseInt(hex.slice(i, i + 2), 16) / 255);

const table = new Float32Array(65536).map(rnd);
const cellAt = (i, j, k) => table[(i * 7919 + j * 104729 + k * 1299709) & 65535];
function noise(x, y, z) {
  const i = Math.floor(x), j = Math.floor(y), k = Math.floor(z);
  const s = t => t * t * (3 - 2 * t), u = s(x - i), v = s(y - j), w = s(z - k);
  let sum = 0;
  for (let c = 0; c < 8; c++) {
    const a = c & 1, b = c >> 1 & 1, d = c >> 2;
    sum += cellAt(i + a, j + b, k + d) * (a ? u : 1 - u) * (b ? v : 1 - v) * (d ? w : 1 - w);
  }
  return sum * 2 - 1;
}

// --- The outline ------------------------------------------------------------
const inside = (poly, x, y) => {
  let odd = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [ax, ay] = poly[i], [bx, by] = poly[j];
    if (ay > y !== by > y && x < (bx - ax) * (y - ay) / (by - ay) + ax) odd = !odd;
  }
  return odd;
};
const W = BED.at(-1)[0], H = LEFT.at(-1)[1];
const solids = [
  [[-900, 180], ...LEFT.slice(1), [-900, H]],
  [[W + 900, 300], ...RIGHT.slice(1), [W + 900, H]],
  [[-900, BED[0][1] - 60], ...BED, [W + 900, BED.at(-1)[1] - 60], [W + 900, H + 600], [-900, H + 600]],
];
const rock = (x, y) => solids.some(p => inside(p, x, y));
// Pieces of the three outlines that really face water.
const rim = [];
solids.forEach((poly, own) => {
  for (let i = 1; i < poly.length; i++) {
    const [a, b] = [poly[i - 1], poly[i]];
    const n = Math.ceil(Math.hypot(b[0] - a[0], b[1] - a[1]) / 5);
    for (let k = 0; k < n; k++) {
      const p = [0, 1].map(e => a[e] + (b[e] - a[e]) * k / n), q = [0, 1].map(e => a[e] + (b[e] - a[e]) * (k + 1) / n);
      if (!solids.some((s, o) => o !== own && inside(s, (p[0] + q[0]) / 2, (p[1] + q[1]) / 2))) rim.push([...p, ...q]);
    }
  }
});
const BIN = 60, bins = new Map();
for (const r of rim) { const k = `${Math.floor(r[0] / BIN)},${Math.floor(r[1] / BIN)}`; bins.has(k) || bins.set(k, []); bins.get(k).push(r); }
function nearest(x, y) {
  let best = 1e9, at = null;
  const i = Math.floor(x / BIN), j = Math.floor(y / BIN);
  for (let ring = 0; ring < 9; ring++) {
    if (at && best < (ring - 1) * BIN) break;
    for (let a = -ring; a <= ring; a++) for (let b = -ring; b <= ring; b++) {
      if (Math.max(Math.abs(a), Math.abs(b)) !== ring) continue;
      for (const r of bins.get(`${i + a},${j + b}`) || []) {
        const dx = r[2] - r[0], dy = r[3] - r[1], t = clamp(((x - r[0]) * dx + (y - r[1]) * dy) / (dx * dx + dy * dy || 1));
        const px = r[0] + dx * t, py = r[1] + dy * t, d = Math.hypot(x - px, y - py);
        if (d < best) { best = d; at = [px, py]; }
      }
    }
  }
  return [best, at];
}

// --- The solid --------------------------------------------------------------
const C = 1.85, X0 = -36, Y0 = Math.floor((92 - H) / 10) - 40;
const NX = Math.ceil((W / 10 + 72) / C), NY = Math.ceil((-15 - Y0) / C), NZ = 27;
const Z = k => (2.5 - k) * C;                         // the third layer of cells straddles z = 0
const flat = new Float32Array((NX + 1) * (NY + 1));
for (let j = 0; j <= NY; j++) for (let i = 0; i <= NX; i++) {
  const x = (X0 + i * C) * 10, y = 92 - (Y0 + j * C) * 10;
  flat[j * (NX + 1) + i] = Math.min(nearest(x, y)[0], 400) * (rock(x, y) ? 1 : -1);
}
// How deep a place lies under a roof of rock: 0 in open water, 1 inside a cave.
const roofs = new Float32Array(flat.length);
{
  const raw = new Float32Array(flat.length);
  for (let i = 0; i <= NX; i++) for (let j = NY, under = 0; j >= 0; j--) { const n = j * (NX + 1) + i; if (flat[n] > 0) under = 1; raw[n] = under; }
  const R = 7;
  for (let j = 0; j <= NY; j++) for (let i = 0; i <= NX; i++) { let s = 0; for (let k = -R; k <= R; k++) s += raw[j * (NX + 1) + clamp(i + k, 0, NX)]; roofs[j * (NX + 1) + i] = s / (2 * R + 1); }
}
// Everything that stands outside is placed first, on the whole mountain; then the
// labyrinth is cut and the rock itself is grown around it.
let cut = false;
const maze = (x, y) => cut ? carve(x * 10, 92 - y * 10) : 400;
const hall = (x, y) => cut ? step(1.25, .75, Math.hypot((x - 309.5) / 21, (y + 185) / 13)) : 0;
// No roof over the place where the first passage opens into the sea.
const under = (x, y) => step(-40, 30, flat[clamp(Math.round((y - Y0) / C), 0, NY) * (NX + 1) + clamp(Math.round((x - X0) / C), 0, NX)]);
const roof = (x, y) => Math.max(step(34, 6, maze(x, y)) * under(x, y), step(.45, 1, roofs[clamp(Math.round((y - Y0) / C), 0, NY) * (NX + 1) + clamp(Math.round((x - X0) / C), 0, NX)]));
function outline(x, y) {
  const u = clamp((x - X0) / C, 0, NX - .001), v = clamp((y - Y0) / C, 0, NY - .001);
  const i = Math.floor(u), j = Math.floor(v), a = u - i, b = v - j, g = (p, q) => flat[(j + q) * (NX + 1) + i + p];
  return Math.min(maze(x, y), (g(0, 0) * (1 - a) + g(1, 0) * a) * (1 - b) + (g(0, 1) * (1 - a) + g(1, 1) * a) * b);
}
// Stone stacks behind the abyss: x, height of the top, z, girth.
const STACKS = [
  [345, -150, -27, 5.2], [362, -185, -22, 4.6], [378, -118, -36, 6.6], [396, -168, -29, 5.4], [412, -138, -38, 7], [428, -194, -20, 4.6],
  [450, -108, -36, 6.4], [470, -150, -30, 6], [262, -118, -36, 6.4], [248, -158, -28, 5.2], [236, -88, -39, 6.6], [276, -184, -21, 4.8],
  [333, -72, -40, 6], [492, -86, -39, 6.4], [220, -190, -30, 6],
];
// Natural bridges: two feet, crown and thickness.
const BRIDGES = [[345, -152, 378, -134, -30, 2.9], [396, -172, 428, -196, -25, 2.5], [236, -128, 262, -140, -36, 2.8], [450, -128, 470, -152, -32, 2.6]];
function body(x, y, z) {
  const s = outline(x, y), t = -z * (1 - .42 * hall(x, y)), calm = 1 - .72 * step(60, 10, maze(x, y));
  let f;
  if (z >= 0) {
    f = s - 6 * z ** 2.2 + Math.min(1, z) * 16 * noise(x * .3, y * .3, z * .4);
    // Split blocks and ledges on the face that looks at the player.
    const split = 1 - 2.6 * Math.abs(noise(x * .085 + y * .02, y * .15, 3)), shelf = noise(x * .035, y * .36 + x * .05, 21);
    f = Math.min(f, 38 * (2.5 - z + .75 * split + .8 * shelf + .5 * noise(x * .43, y * .47, 9)));
  } else {
    const loose = Math.min(1, t / 3.2);
    f = s + 78 * step(1.2, 15, t) + 230 * roof(x, y) * step(3.5, 13, t) - Math.max(0, t - 25) ** 1.7 * 2.6;
    if (f > -190) f += calm * loose * (58 * noise(x * .055, y * .06, z * .075) + 30 * noise(x * .16, y * .10, z * .17) + 13 * noise(x * .46, y * .22, z * .46));
  }
  // No hill behind the shallow terraces climbs out of its depth.
  if (t > 1) f = Math.min(f, 10 * (-19 - y + 1.6 * noise(x * .12, 5, z * .12)));
  if (t > 9) {
    for (const [cx, top, cz, girth] of STACKS) {
      const near = Math.hypot(x - cx - 2.2 * noise(y * .05, cx, 1), (z - cz) * 1.1);
      if (near > girth * 3.2 + 4) continue;
      const down = top - y;
      const r = girth * (.55 + .45 * step(0, 26, down)) + Math.max(0, down) * .018 + .9 * noise(x * .2, y * .16, z * .2) + .8 * noise(cx, Math.floor(y / 6.5), 4);
      f = Math.max(f, 10 * Math.min(r - near, down + 1.6 * noise(x * .4, 7, z * .4)));
    }
    for (const [ax, ay, bx, by, cz, thick] of BRIDGES) {
      const u = clamp((x - ax) / (bx - ax));
      const rise = ay + (by - ay) * u + 6.5 * Math.sin(Math.PI * u);
      f = Math.max(f, 10 * (thick * (1.15 - .4 * Math.sin(Math.PI * u)) + .7 * noise(x * .3, y * .3, 5) - Math.hypot(Math.max(0, ax - x, x - bx), y - rise, z - cz)));
    }
  }
  return f;
}
const slope = (p, e = .7) => unit([0, 1, 2].map(a => { const q = [...p], r = [...p]; q[a] += e; r[a] -= e; return body(...r) - body(...q); }));

// --- Mesh parts -------------------------------------------------------------
const PARTS = new Map();
function face(part, material, p, c, uv, n) {
  let k = unit(cross(sub(p[1], p[0]), sub(p[2], p[0])));
  if (!Number.isFinite(k[0]) || size(cross(sub(p[1], p[0]), sub(p[2], p[0]))) < 1e-7) return;
  const key = `${part}|${material}`;
  PARTS.has(key) || PARTS.set(key, { p: [], n: [], uv: [], c: [] });
  const s = PARTS.get(key);
  for (let i = 0; i < 3; i++) { s.p.push(p[i]); s.n.push(n ? n[i] : k); s.uv.push(uv[i]); s.c.push(Array.isArray(c[0]) ? c[i] : c); }
}
const grain = p => [(p[0] + p[2]) * .17, (p[1] - p[2] * .4) * .21];
const four = (part, m, p, c, uv, n) => { for (const i of [[0, 1, 2], [0, 2, 3]]) face(part, m, i.map(k => p[k]), Array.isArray(c[0]) ? i.map(k => c[k]) : c, i.map(k => uv ? uv[k] : grain(p[k])), n && i.map(k => n[k])); };

const STONE = ink("6d8788"), SLATE = ink("3c5263"), DARK = ink("223240"), MOSS = ink("8fa56f"), SAND = ink("c4b58d"),
  RUST = ink("a3714d"), SILT = ink("8d9a98"), VIOLET = ink("6a6483");
/** Living turf near the light, bare slate below it, ore and pale silt at the bottom. */
function paint(p, n) {
  const deep = -p[1], up = n[1], wave = noise(p[0] * .11, p[1] * .11, p[2] * .11);
  const bed = noise(p[0] * .02, p[1] * .33 + p[0] * .035, p[2] * .03) + .5 * noise(p[0] * .05, p[1] * .9, 2);
  let c = mix(SLATE, STONE, .48 + .62 * bed);
  c = mix(c, VIOLET, .42 * step(.1, .7, wave) * step(70, 150, deep));
  c = mix(c, RUST, .55 * step(.25, .75, noise(p[0] * .07, p[1] * .05, 8)) * step(150, 235, deep));
  const turf = mix(mix(MOSS, SAND, .5 + .5 * wave), SILT, step(75, 170, deep));
  c = mix(c, turf, step(.34, .78, up + .22 * wave) * .88);
  c = mix(c, DARK, step(.1, .8, -up) * .62);
  // Hollows are darker than ridges.
  const open = clamp(-body(...add(p, n, 3.2)) / 32, 0, 1) * .55 + clamp(-body(...add(p, n, 1.3)) / 13, 0, 1) * .45;
  c = mul(c, .5 + .62 * open);
  if (p[2] < -1.5) c = mul(c, 1 - .30 * roof(p[0], p[1]));
  // Deep inside the cliff the face falls into shade: the edge is what matters.
  if (p[2] > .2) c = mul(c, 1 - .55 * step(30, 260, outline(p[0], p[1])));
  return c;
}

/** The rock on one lattice: the whole sea on the coarse one, the labyrinth, whose
 * passages are only a few steps wide, on a lattice twice as fine. */
function growRock({ C, X0, Y0, NX, NY, NZ, level, border, keep }) {
  const Z = k => (level + .5 - k) * C;
  const value = new Float32Array((NX + 1) * (NY + 1) * (NZ + 1));
  const id = (i, j, k) => (k * (NY + 1) + j) * (NX + 1) + i;
  for (let k = 0; k <= NZ; k++) for (let j = 0; j <= NY; j++) for (let i = 0; i <= NX; i++)
    value[id(i, j, k)] = !border || i && j && i < NX && k < NZ || j === 0 ? body(X0 + i * C, Y0 + j * C, Z(k)) : -1;
  // Whatever does not stand on the bed would hang in the water: drop it.
  const rooted = new Uint8Array(value.length), queue = [];
  const visit = (i, j, k) => { const n = id(i, j, k); if (value[n] > 0 && !rooted[n]) { rooted[n] = 1; queue.push([i, j, k]); } };
  for (let k = 0; k <= NZ; k++) for (let j = 0; j <= NY; j++) for (let i = 0; i <= NX; i++) if (j === 0 || !border && (!i || i === NX || j === NY || k === NZ)) visit(i, j, k);
  while (queue.length) {
    const [i, j, k] = queue.pop();
    if (i) visit(i - 1, j, k); if (i < NX) visit(i + 1, j, k);
    if (j) visit(i, j - 1, k); if (j < NY) visit(i, j + 1, k);
    if (k) visit(i, j, k - 1); if (k < NZ) visit(i, j, k + 1);
  }
  for (let n = 0; n < value.length; n++) if (value[n] > 0 && !rooted[n]) value[n] = -1;
  // One vertex in every cell that the surface crosses (surface nets).
  const verts = new Map();
  for (let k = 0; k < NZ; k++) for (let j = 0; j < NY; j++) for (let i = 0; i < NX; i++) {
    let sum = [0, 0, 0], hits = 0;
    const g = (a, b, d) => value[id(i + a, j + b, k + d)];
    for (let a = 0; a < 2; a++) for (let b = 0; b < 2; b++) for (const e of [[a, b, 0, 0, 0, 1], [a, 0, b, 0, 1, 0], [0, a, b, 1, 0, 0]]) {
      const u = g(e[0], e[1], e[2]), v = g(e[0] + e[3], e[1] + e[4], e[2] + e[5]);
      if (u > 0 === v > 0) continue;
      const t = u / (u - v);
      sum = add(sum, [e[0] + e[3] * t, e[1] + e[4] * t, e[2] + e[5] * t]); hits++;
    }
    if (!hits) continue;
    let p = [X0 + (i + sum[0] / hits) * C, Y0 + (j + sum[1] / hits) * C, Z(k + sum[2] / hits)];
    if (k === level && maze(p[0], p[1]) < 60) {
      // Onto the wall of the labyrinth, or the cliff it opens from.
      let q = [...p];
      for (let turn = 0; turn < 4; turn++) { const s = outline(q[0], q[1]), e = .05, gx = (outline(q[0] + e, q[1]) - outline(q[0] - e, q[1])) / (2 * e), gy = (outline(q[0], q[1] + e) - outline(q[0], q[1] - e)) / (2 * e), l = gx * gx + gy * gy || 1; q = [q[0] - s * gx / l, q[1] - s * gy / l, 0]; }
      if (Math.hypot(q[0] - p[0], q[1] - p[1]) < C) p = q;
    } else if (k === level) {
      const [far, at] = nearest(p[0] * 10, 92 - p[1] * 10);
      if (at && far < 14 * C) p = [at[0] / 10, (92 - at[1]) / 10, 0];
    }
    verts.set(id(i, j, k), p);
  }
  const looks = new Map();
  const look = v => { if (!looks.has(v)) { const p = verts.get(v), n = slope(p); looks.set(v, [n, paint(p, n)]); } return looks.get(v); };
  let count = 0;
  for (let k = 0; k < NZ; k++) for (let j = 0; j < NY; j++) for (let i = 0; i < NX; i++) {
    const here = value[id(i, j, k)] > 0;
    for (const [a, b] of [[1, 2], [2, 0], [0, 1]]) {
      const axis = 3 - a - b, c = [i, j, k], d = [...c]; d[axis]++;
      const there = value[id(...d)] > 0;
      if (here === there || !c[a] || !c[b]) continue;
      const q = [[0, 0], [1, 0], [1, 1], [0, 1]].map(([u, v]) => { const e = [...c]; e[a] -= u; e[b] -= v; return id(...e); });
      if (q.some(v => !verts.has(v))) continue;
      const p = q.map(v => verts.get(v)), eyes = q.map(look);
      const middle = mul(p.reduce((s, v) => add(s, v)), .25);
      // The far side of the hills is never seen.
      const n = unit(eyes.reduce((s, e) => add(s, e[0]), [0, 0, 0]));
      if (n[2] < -.72 && middle[2] < -3) continue;
      if (!keep(middle)) continue;
      const order = Math.hypot(...sub(p[0], p[2])) < Math.hypot(...sub(p[1], p[3])) ? [[0, 1, 2], [0, 2, 3]] : [[1, 2, 3], [1, 3, 0]];
      const part = `Rock_${Math.floor((middle[0] + 40) / 44)}_${Math.floor(-middle[1] / 40)}`;
      for (let tri of order) {
        const flatN = unit(cross(sub(p[tri[1]], p[tri[0]]), sub(p[tri[2]], p[tri[0]])));
        let s = 1;
        if (flatN[0] * n[0] + flatN[1] * n[1] + flatN[2] * n[2] < 0) { tri = [tri[0], tri[2], tri[1]]; s = -1; }
        // Half faceted: broken stone, yet no visible triangles.
        face(part, "rock", tri.map(v => p[v]), tri.map(v => eyes[v][1]), tri.map(v => grain(p[v])), tri.map(v => unit(add(eyes[v][0], flatN, s * .9))));
        count++;
      }
    }
  }
  console.log("rock triangles", count);

}

// --- Ranges on the horizon of the deep --------------------------------------
function farRanges() {
  [[-62, -74, 30, .050], [-96, -52, 44, .034], [-150, -30, 60, .022]].forEach(([z, high, swing, rate], layer) => {
    const crest = x => {
      const side = Math.abs(x - W / 20) / (W / 20);
      const peak = noise(x * rate, layer * 9.7, 1) * swing + Math.abs(noise(x * rate * 2.7, layer * 5.1, 6)) * swing * .55 + noise(x * rate * 9, 3, layer) * 3.2;
      return Math.min(high - 58 + 46 * Math.min(1.35, side) + peak, [-27, -36, -50][layer] + 5 * noise(x * .09, 4, layer));
    };
    const dx = 3.2 + layer * 1.4, from = -130 - layer * 50, to = W / 10 + 130 + layer * 50;
    const rows = [0, 2.5, 7, 15, 28, 48, 80, 130, 210, 330];
    const at = (x, r) => {
      const d = rows[r], w = Math.min(1, d / 12);
      return [x + w * 3 * noise(x * .1, r, layer), crest(x) - d, z + d * .11 + w * 7 * noise(x * .085 + r * .31, d * .045, layer + 11)];
    };
    for (let x = from; x < to; x += dx) for (let r = 0; r + 1 < rows.length; r++) {
      const p = [at(x, r + 1), at(x + dx, r + 1), at(x + dx, r), at(x, r)];
      four(`Range_${layer}_${Math.floor((x - from) / 90)}`, "rock", p, p.map(q => mul(mix(SLATE, STONE, .5 + noise(q[0] * .1, q[1] * .1, 5)), r ? .8 : 1.15)));
    }
  });
}

// --- Things that grow and lie on the rock -----------------------------------
const FOOT = [];
const taken = [];
/** Lights of the deep: x, y, reach, and 1 for the ember of a vent, 0 for living glow. */
const GLOW = [];
/** First ground below a point, in units. */
function ground(x, y, z, reach = 60) {
  if (body(x, y, z) > 0) return null;
  for (let q = y; q > y - reach; q -= .25) if (body(x, q, z) > 0) return q;
  return null;
}
function tube(part, m, path, radii, sides, color, tip = color) {
  let side = null, last = null;
  path.forEach((p, i) => {
    const d = unit(sub(path[Math.min(i + 1, path.length - 1)], path[Math.max(i - 1, 0)]));
    side = side ? unit(add(side, d, -(side[0] * d[0] + side[1] * d[1] + side[2] * d[2]))) : unit(cross(d, Math.abs(d[2]) < .9 ? [0, 0, 1] : [1, 0, 0]));
    const other = cross(d, side), c = mix(color, tip, i / (path.length - 1));
    const ring = Array.from({ length: sides + 1 }, (_, k) => { const a = 2 * Math.PI * k / sides, n = add(mul(side, Math.cos(a)), other, Math.sin(a)); return [add(p, n, radii[i]), n, c]; });
    if (last) for (let k = 0; k < sides; k++) { const q = [last[k], last[k + 1], ring[k + 1], ring[k]]; four(part, m, q.map(v => v[0]), q.map(v => v[2]), null, q.map(v => v[1])); }
    last = ring;
  });
}
function boulder(part, at, r, color, flatten = .7) {
  const rows = 5, sides = 8, turn = rnd() * 6, off = rnd() * 99;
  const v = (i, k) => { const a = Math.PI * i / rows, b = 2 * Math.PI * (k % sides) / sides + turn, n = [Math.sin(a) * Math.cos(b), Math.cos(a), Math.sin(a) * Math.sin(b)]; const w = r * (1 + .5 * noise(n[0] * 1.6 + off, n[1] * 1.6, n[2] * 1.6)); return [at[0] + n[0] * w, at[1] + n[1] * w * flatten, at[2] + n[2] * w]; };
  for (let i = 0; i < rows; i++) for (let k = 0; k < sides; k++) four(part, "rock", [v(i + 1, k), v(i, k), v(i, k + 1), v(i + 1, k + 1)].reverse(), mul(color, span(.8, 1.12) * (1.15 - .13 * i)));
}
const kelp = (part, root, tall, count, tones) => {
  for (let i = 0; i < count; i++) {
    const a = i * 2.4 + rnd(), lean = [Math.cos(a) * .24, 0, Math.sin(a) * .18], s = tall * span(.6, 1.05), green = mix(tones[0], tones[1], rnd());
    const across = unit([Math.cos(a * 1.7), 0, .5]);
    let last = null;
    const n = 9;
    for (let j = 0; j <= n; j++) {
      const t = j / n, w = s * (.006 + .017 * Math.sin(Math.PI * Math.min(1, t * 1.02))) * (j % 2 ? 1.35 : .7);
      const p = add(add(root, [Math.sin(i + t * 5) * .035 * s, t * s, 0]), lean, t * t * s);
      const row = [add(p, across, -w), add(p, across, w), mul(green, .5 + .6 * t), t];
      if (last) four(part, "leaf", [last[0], last[1], row[1], row[0]], [last[2], last[2], row[2], row[2]], [[0, last[3]], [1, last[3]], [1, t], [0, t]]);
      last = row;
    }
  }
};
function fan(root, s, color) {
  const grow = (p, a, len, w, left) => {
    const q = add(p, [Math.sin(a) * len, Math.cos(a) * len, span(-.1, .1) * len]);
    tube("Coral", "rock", [p, q], [w, w * .66], 4, mul(color, .75 + .1 * (4 - left)), mul(color, .95 + .1 * (4 - left)));
    if (left) for (const k of [-1, 1]) grow(q, a + k * span(.24, .52), len * span(.62, .86), w * .64, left - 1);
  };
  for (const a of [-.45, 0, .45]) grow(root, a + span(-.1, .1), s * .3, s * .042, 3);
}
function sponges(root, s, color) {
  for (let i = 0; i < 4; i++) {
    const h = s * span(.45, 1), r = s * span(.1, .17), p = add(root, [span(-.42, .42) * s, 0, span(-.3, .3) * s]), top = add(p, [span(-.12, .12) * s, h, 0]);
    tube("Coral", "rock", [add(p, [0, -.3, 0]), mix(p, top, .45), top, add(top, [0, -h * .22, 0])], [r * .55, r * .9, r * 1.12, r * .7], 7, mul(color, .72), mul(color, 1.12));
  }
}
function table_(root, s, color) {
  const top = add(root, [0, s * .5, 0]);
  tube("Coral", "rock", [add(root, [0, -.2, 0]), add(root, [0, s * .4, 0]), top], [s * .12, s * .1, s * .3], 6, mul(color, .6), color);
  const n = 11, edge = k => add(top, [Math.cos(k * 2 * Math.PI / n) * s * (.72 + .13 * Math.sin(k % n * 2.7)), .1 * s, Math.sin(k * 2 * Math.PI / n) * s * .6]);
  for (let k = 0; k < n; k++) {
    face("Coral", "rock", [add(top, [0, .05 * s, 0]), edge(k + 1), edge(k)], [mul(color, .95), mul(color, 1.25), mul(color, 1.25)], [[0, 0], [.2, 0], [.2, .2]]);
    face("Coral", "rock", [top, edge(k), edge(k + 1)], mul(color, .5), [[0, 0], [.2, 0], [.2, .2]]);
  }
}
function whips(root, s, color) {
  for (let i = 0; i < 6; i++) {
    const a = rnd() * 7, p = add(root, [span(-.3, .3) * s, -.1, span(-.2, .2) * s]);
    tube("Coral", "rock", [0, .35, .7, 1].map(t => add(p, [Math.cos(a) * t * t * s * .3, t * s * span(.94, 1), Math.sin(a) * t * s * .16])), [.07, .06, .05, .03].map(v => v * s * .5), 4, mul(color, .7), mul(color, 1.2));
  }
}
const room = (x, y, gap) => taken.every(([a, b, g]) => Math.hypot(a - x, b - y) > (g + gap) * .5) && taken.push([x, y, gap]);
/** Finds and fish keep away from whatever stands close to the plane of the game. */
const guard = (x, y, half, tall) => FOOT.push([x * 10 - half * 10, 92 - (y + tall) * 10, half * 20, tall * 10 + 3].map(Math.round));

/** A cluster of six-sided crystals that light their part of a cave. */
const GEMS = ["7fe9e0", "9fb4ff", "c79bff", "8dffc0"].map(ink);
function crystals(root, s, near, down = 1) {
  const color = GEMS[Math.floor(clamp(.5 + .5 * noise(root[0] * .013, root[1] * .02, 4), 0, .999) * GEMS.length)];
  for (let i = 0; i < 6; i++) {
    const a = rnd() * 7, lean = i ? span(.2, .75) : .08, h = s * (i ? span(.4, .85) : 1.15), r = h * span(.10, .16);
    const way = unit([Math.cos(a) * lean, down, Math.sin(a) * lean * .7]), foot = add(root, [Math.cos(a) * s * .22, -.2 * down, Math.sin(a) * s * .16]);
    tube("Gems", "glow", [foot, add(foot, way, h * .72), add(foot, way, h)], [r, r * .92, .01], 6, mul(color, .42), color);
  }
  const x = root[0] * 10, y = 92 - (root[1] + down * s * .5) * 10;
  if (GLOW.every(g => Math.hypot(g[0] - x, g[1] - y) > 215)) GLOW.push([x, y, 96, 0]);
  if (near) guard(root[0], down > 0 ? root[1] : root[1] - s, s * .5, s);
}
/** Stone teeth on the roofs of the caves, and what has dripped below them. */
function caves() {
  const tops = rim.filter(r => Math.abs(r[2] - r[0]) / Math.hypot(r[2] - r[0], r[3] - r[1]) > .6 && rock((r[0] + r[2]) / 2, (r[1] + r[3]) / 2 - 6) && r[0] > 30 && r[0] < W - 30);
  let hung = 0;
  for (let i = 0; i < 1500; i++) {
    const r = pick(tops), x = r[0] / 10 + span(-1, 1), z = -span(1.4, 9);
    let y = (92 - r[1]) / 10 - 5;
    if (roof(x, y) < .5 || body(x, y, z) > 0) continue;
    while (body(x, y, z) <= 0 && y < 0) y += .25;
    if (!room(x + z * .4, y, 2.6)) continue;
    if (rnd() < .13) { crystals([x, y, z], span(1, 2.1), false, -1); continue; }
    const h = span(1.4, 6.5) * (rnd() < .3 ? 1.3 : .8), w = h * span(.13, .2) + .15, tone = mix(STONE, SILT, rnd());
    // Knotted, a little bent, spreading into the roof; small ones hang beside it.
    for (let twin = 0; twin < 3; twin++) {
      const k = twin ? span(.3, .6) : 1, ox = x + (twin ? (twin > 1 ? 1 : -1) * w * span(1.2, 2.2) : 0), oz = z + (twin ? span(-.6, .6) : 0), bend = span(-.05, .05) * h, path = [], r = [];
      for (let i = 0; i <= 7; i++) { const u = i / 7; path.push([ox + bend * u * u, y + 1.4 - (h * k + 1.4) * u, oz]); r.push(Math.max(.03, w * k * (2.6 * (1 - u) ** 3 + .85 * (1 - u) + .12) * span(.82, 1.18))); }
      tube("Teeth", "rock", path, r, 8, mul(STONE, .34), mul(tone, .8));
    }
    const g = ground(x, y - h - .5, z);
    if (g !== null && y - g < 26 && rnd() < .55) tube("Teeth", "rock", [[x, g - .5, z], [x, g + h * .3, z], [x + .1, g + h * .62, z]], [w * 2, w * 1.1, .05], 7, mul(tone, .7), tone);
    hung++;
  }
  console.log("stone teeth", hung);
}

// --- What people have left here ---------------------------------------------
const WOOD = ink("8a6a4a"), PLANK = ink("6c5641"), COPPER = ink("b8774a"), PATINA = ink("6fa394"), IRON = ink("59646a"), MARBLE = ink("c9c8b4"), LAMP = ink("ffc36b");
/** A local frame: turned about y, then rolled about z, then moved. */
function frame(at, turn = 0, roll = 0, scale = 1) {
  const [c, s, a, b] = [Math.cos(turn), Math.sin(turn), Math.cos(roll), Math.sin(roll)];
  return p => { const x = p[0] * scale, y = p[1] * scale, z = p[2] * scale, u = x * c + z * s, w = z * c - x * s; return [at[0] + u * a - y * b, at[1] + u * b + y * a, at[2] + w]; };
}
function box(part, m, F, at, half, color) {
  const v = i => F([0, 1, 2].map(a => at[a] + half[a] * (i >> a & 1 ? 1 : -1)));
  for (const q of [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]) four(part, m, q.map(v), mul(color, span(.88, 1.1)));
}
const pole = (part, m, F, a, b, r, color, tip = color, sides = 8, end = r) => tube(part, m, [F(a), F(b)], [r, end], sides, color, tip);
function dome(part, m, F, at, r, color, tall = 1, rows = 6, sides = 16) {
  const v = (i, k) => { const a = Math.PI / 2 * i / rows, b = 2 * Math.PI * k / sides; return F([at[0] + r * Math.sin(a) * Math.cos(b), at[1] + r * tall * Math.cos(a), at[2] + r * Math.sin(a) * Math.sin(b)]); };
  for (let i = 0; i < rows; i++) for (let k = 0; k < sides; k++) four(part, m, [v(i + 1, k), v(i, k), v(i, k + 1), v(i + 1, k + 1)], mul(mix(color, PATINA, .35 + .5 * noise(i * .7 + at[0], k * .6, r)), .8 + .3 * (1 - i / rows)));
}
const lamp = (F, p, reach) => { const q = F(p); GLOW.push([q[0] * 10, 92 - q[1] * 10, reach, 1]); };
function porthole(part, F, at, r, lit = true) {
  tube(part, "metal", [F(at), F(add(at, [0, 0, .3]))], [r * 1.35, r * 1.3], 12, COPPER, mul(COPPER, 1.2));
  const n = 12, ring = k => F(add(at, [Math.cos(k * 2 * Math.PI / n) * r, Math.sin(k * 2 * Math.PI / n) * r, .34]));
  for (let k = 0; k < n; k++) face(part, lit ? "glow" : "metal", [F(add(at, [0, 0, .34])), ring(k), ring(k + 1)], lit ? [mul(LAMP, 1.05), mul(LAMP, .8), mul(LAMP, .8)] : DARK, [[0, 0], [.1, 0], [.1, .1]]);
}
/** The ground under a whole building: its middle height, so nothing hovers. */
const stand = (x, z, wide, from) => { const all = [-1, -.5, 0, .5, 1].map(k => ground(x + k * wide, from, z)).filter(v => v !== null).sort((a, b) => a - b); if (!all.length) throw new Error(`no ground at ${x}, ${z}`); return all[all.length >> 1]; };

/** A three-masted ship broken on the western terrace. */
function galleon() {
  const y = stand(86, -9, 13, -15.5), F = frame([86, y + 2.3, -9], .16, .13), L = 17, P = "Galleon";
  const beam = u => 4.3 * Math.pow(Math.sin(Math.PI * clamp(.10 + .84 * u)), .55), top = u => 2.6 + 4.6 * (u - .45) ** 2 * (u < .45 ? 3.2 : 2.1), keel = u => -3.6 + 4.2 * step(.78, 1, u);
  const skin = (u, k) => { const a = -Math.PI / 2 + Math.PI * k / 12, w = Math.sign(Math.sin(a)) * Math.abs(Math.sin(a)) ** .62 * beam(u); return [(u * 2 - 1) * L, keel(u) + (top(u) - keel(u)) * (1 - Math.cos(a)) ** .85, w]; };
  for (let i = 0; i < 30; i++) for (let k = 0; k < 12; k++) {
    const u = i / 30, hole = noise(i * .31, k * .52, 40) > .30 || (i > 13 && i < 18 && k > 6);
    if (hole) continue;
    four(P, "wood", [skin(u, k), skin(u + 1 / 30, k), skin(u + 1 / 30, k + 1), skin(u, k + 1)].map(F), mul(mix(PLANK, WOOD, rnd()), k % 3 ? 1 : .72));
  }
  for (let i = 0; i <= 15; i++) tube(P, "wood", Array.from({ length: 13 }, (_, k) => F(mul(skin(i / 15, k), .985))), Array(13).fill(.2), 5, mul(WOOD, .62));
  for (const k of [0, 12]) tube(P, "wood", Array.from({ length: 21 }, (_, i) => F(add(skin(i / 20, k), [0, .25, 0]))), Array(21).fill(.26), 6, WOOD);
  for (let i = 3; i < 27; i++) if (i < 12 || i > 18) box(P, "wood", F, [(i / 15 - 1) * L, 1.5, 0], [.5, .12, beam(i / 30) * .9], mix(PLANK, WOOD, rnd()));
  // Stern castle with its windows, and the bowsprit.
  box(P, "wood", F, [-14.4, 5.2, 0], [2.4, 1.7, 2.8], PLANK);
  box(P, "wood", F, [-14.4, 7.1, 0], [2.8, .22, 3.2], WOOD);
  for (const x of [-15.7, -14.4, -13.1]) box(P, "metal", F, [x, 5.4, 2.82], [.42, .62, .08], DARK);
  pole(P, "wood", F, [14, 4.4, 0], [23, 8.2, 0], .4, WOOD, PLANK, 8, .16);
  for (const [x, h, lean, broken] of [[-8.5, 12, -.05, 0], [1, 9, .1, 1], [9.5, 11.5, .06, 0]]) {
    const tip = [x + h * lean, 1.4 + h, 0];
    pole(P, "wood", F, [x, 0, 0], tip, .46, PLANK, WOOD, 8, broken ? .4 : .2);
    if (broken) { pole(P, "wood", F, [x + 1, 3, 3], [x + 10, -1, 8], .36, PLANK, WOOD, 8, .2); continue; }
    for (const [at, half] of [[.55, 4.4], [.84, 2.9]]) {
      const yard = [x + h * lean * at, 1.4 + h * at, .3], tilt = span(-.16, .16);
      pole(P, "wood", F, add(yard, [-half, -half * tilt, 0]), add(yard, [half, half * tilt, 0]), .17, WOOD, WOOD, 6);
      // A rag of sail; UV.y grows downwards, so the current moves its hem.
      for (let k = 0; k < 7; k++) {
        if (rnd() < .3) continue;
        const a = -half + k * half * 2 / 7, b = a + half * 2 / 7, drop = span(1.2, 3.6), c = mul(ink("b9b49c"), span(.7, 1));
        four(P, "leaf", [[a, a * tilt, .1], [b, b * tilt, .1], [b - .1, b * tilt - drop * .8, .3], [a + .2, a * tilt - drop, .4]].map(q => F(add(yard, q))), c, [[0, 0], [1, 0], [1, .8], [0, 1]]);
      }
    }
    for (const side of [-1, 1]) for (const k of [-1.6, 0, 1.6]) pole(P, "wood", F, [x + k, 2.6, side * 3.7], add(tip, [0, -1, 0]), .05, DARK, DARK, 3);
  }
  for (let i = 0; i < 12; i++) { const x = 86 + span(-17, 17), z = -span(3.4, 6), g = ground(x, -16, z); if (g !== null) tube(P, "wood", [[x, g + .1, z], [x + span(1, 3.4), g + span(.1, .9), z + .6]], [.16, .12], 5, PLANK, WOOD); }
}

/** Columns of a drowned temple on the summit in the middle of the sea. */
function temple() {
  const cx = 311, y = stand(cx, -9, 11, -42), F = frame([cx, y, -10.5], .07, .025), P = "Temple", D = [13, 5.2];
  for (let i = 0; i < 4; i++) box(P, "rock", F, [0, -2.6 + i * .8 + (i ? 0 : -2), 0], [D[0] + 2.4 - i * .8, i ? .42 : 2.4, D[1] + 2.4 - i * .8], mul(MARBLE, .8 + .06 * i));
  const column = (x, z, h, whole) => {
    const n = 7, path = [], r = [];
    for (let i = 0; i <= n; i++) { path.push(F([x, .2 + h * i / n, z])); r.push(.82 - .16 * i / n + (i % 2 ? .03 : 0)); }
    tube(P, "rock", path, r, 12, mul(MARBLE, .72), MARBLE);
    box(P, "rock", F, [x, .25, z], [1.1, .3, 1.1], MARBLE);
    if (whole) { box(P, "rock", F, [x, h + .45, z], [1.15, .32, 1.15], MARBLE); }
  };
  const heights = [9, 9, 9, 5.4, 9, 9, 3.1];
  heights.forEach((h, i) => { const x = -11.4 + i * 3.8; column(x, D[1] - 1, h, h === 9); column(x, -D[1] + 1, i === 5 ? 6 : 9, i !== 5); });
  for (const [a, b, z] of [[-12.6, -2.6, 1], [2.6, 8.8, 1], [-12.6, 6.8, -1]]) box(P, "rock", F, [(a + b) / 2, 10.5, z * (D[1] - 1)], [(b - a) / 2, .75, 1.05], mul(MARBLE, .92));
  // One slope of the gable has survived.
  const g = [[-12.8, 11.3], [-2.4, 11.3], [-2.4, 14.6]];
  for (const z of [D[1] - 1.7, D[1] - .3]) face(P, "rock", (z > 4 ? g : [...g].reverse()).map(([a, b]) => F([a, b, z])), MARBLE, [[0, 0], [2, 0], [2, 1]]);
  for (let i = 0; i < 3; i++) { const [a, b] = [g[i], g[(i + 1) % 3]]; four(P, "rock", [[...a, D[1] - 1.7], [...a, D[1] - .3], [...b, D[1] - .3], [...b, D[1] - 1.7]].map(F), mul(MARBLE, .8)); }
  // A sphere of dark metal in stone rings, still glowing at the seams.
  boulder(P, F([0, 4.1, 0]), 1.5, PATINA, 1);
  box(P, "rock", F, [0, 1.3, 0], [1.6, 1.3, 1.6], mul(MARBLE, .85));
  for (const tilt of [0, 1.1, 2.2]) tube(P, "glow", Array.from({ length: 25 }, (_, k) => { const a = k * Math.PI / 12; return F([Math.cos(a) * 2.5, 4.1 + Math.sin(a) * 2.5 * Math.cos(tilt), Math.sin(a) * 2.5 * Math.sin(tilt)]); }), Array(25).fill(.13), 5, GEMS[0]);
  GLOW.push([...(q => [q[0] * 10, 92 - q[1] * 10])(F([0, 4.1, 0])), 165, 0]);
  for (let i = 0; i < 9; i++) { const x = cx + span(-22, 22), z = -span(3.2, 5.5), q = ground(x, -44, z); if (q !== null) tube(P, "rock", [[x, q + .4, z], [x + span(1.5, 3), q + .5 + span(-.3, .5), z + span(-.6, .4)]], [.8, .76], 10, MARBLE, mul(MARBLE, .8)); }
}

/** Copper domes of an abandoned diving station on the eastern terrace. */
function station() {
  const cx = 626, y = stand(cx, -9, 13, -19), F = frame([cx, y + 1.6, -9.5], -.1), P = "Station";
  for (const [x, r, tall] of [[0, 6, 1.05], [-12.5, 4.2, .95], [12, 4.6, 1]]) {
    pole(P, "metal", F, [x, 0, 0], [x, 2.4, 0], r, mul(COPPER, .7), COPPER, 18);
    pole(P, "metal", F, [x, 2.3, 0], [x, 2.8, 0], r * 1.06, IRON, IRON, 18);
    dome(P, "metal", F, [x, 2.7, 0], r, COPPER, tall);
    for (let k = 0; k < 6; k++) { const a = k * Math.PI / 3 + .4; pole(P, "metal", F, [x + Math.cos(a) * r * .85, .4, Math.sin(a) * r * .85], [x + Math.cos(a) * r * 1.15, -7, Math.sin(a) * r * 1.15], .3, IRON, IRON, 6); }
    for (let k = 0; k <= 8; k++) { const a = k * Math.PI / 8; tube(P, "metal", Array.from({ length: 7 }, (_, i) => { const b = Math.PI / 2 * i / 6; return F([x + Math.cos(a) * Math.cos(b) * r * 1.015, 2.7 + Math.sin(b) * r * tall * 1.015, Math.sin(a) * Math.cos(b) * r * 1.015]); }), Array(7).fill(.13), 4, IRON); }
    const n = r > 5 ? 3 : 2;
    for (let k = 0; k < n; k++) { const off = (k - (n - 1) / 2) * r * .62; porthole(P, F, [x + off, 3.9, Math.sqrt(Math.max(1, r * r * .94 - off * off)) * .985], r * .15, !(x > 0 && k)); }
    lamp(F, [x, 4, r], r * 21);
  }
  for (const s of [-1, 1]) { tube(P, "metal", [[s * 5, 2, 0], [s * 7, 2.1, .3], [s * 9.4, 2, 0]].map(F), [1.35, 1.3, 1.35], 12, COPPER, PATINA); for (const x of [6, 7.4]) pole(P, "metal", F, [s * x, 2.05, 0], [s * (x + .35), 2.05, 0], 1.5, IRON, IRON, 12); }
  // The hatch, the mast with its lamp, and a bell that never went back up.
  pole(P, "metal", F, [0, 8.8, 0], [0, 10.3, 0], 1.3, IRON, COPPER, 12);
  pole(P, "metal", F, [12, 7, 0], [12.6, 13, 0], .16, IRON, IRON, 6);
  boulder("StationLamp", F([12.6, 13.2, 0]), .4, IRON, 1);
  const B = frame([cx - 24, stand(cx - 24, -5.6, 2, -19) + 1.7, -5.6], .3, -.3);
  tube(P, "metal", [[0, -1.8, 0], [0, .4, 0], [0, 1.6, 0], [0, 2.3, 0]].map(B), [2, 1.8, 1.2, .3], 14, COPPER, PATINA); porthole(P, B, [0, 0, 1.75], .5, false);
}

/** A riveted submarine lying in the trench. */
function submarine() {
  const cx = 391, y = stand(cx, -11, 8, -172), F = frame([cx, y + 2.6, -11], -.14, -.10), P = "Submarine", n = 22;
  const r = u => 3.1 * Math.pow(Math.sin(Math.PI * clamp(.03 + .94 * u)), .5);
  for (let i = 0; i < n; i++) for (let k = 0; k < 16; k++) {
    if (i > 12 && i < 16 && k > 1 && k < 6) continue;
    const v = (i, k) => { const a = 2 * Math.PI * k / 16; return F([(i / n * 2 - 1) * 14, Math.sin(a) * r(i / n), Math.cos(a) * r(i / n)]); };
    four(P, "metal", [v(i, k), v(i + 1, k), v(i + 1, k + 1), v(i, k + 1)], mul(mix(IRON, RUST, .5 + .8 * noise(i * .3, k * .4, 3)), i % 4 ? 1 : .7));
  }
  for (const u of [.25, .5, .75]) tube(P, "metal", Array.from({ length: 17 }, (_, k) => F([(u * 2 - 1) * 14, Math.sin(k * Math.PI / 8) * r(u) * 1.02, Math.cos(k * Math.PI / 8) * r(u) * 1.02])), Array(17).fill(.16), 4, COPPER);
  pole(P, "metal", F, [-1.5, 2.6, 0], [-1.5, 5.8, 0], 1.6, IRON, RUST, 12, 1.4); dome(P, "metal", F, [-1.5, 5.8, 0], 1.45, COPPER, .5);
  pole(P, "metal", F, [-1, 6, 0], [-1, 9, 0], .15, IRON); pole(P, "metal", F, [-1, 9, 0], [.2, 9, 0], .2, IRON);
  for (const x of [-8, -4.6, 1.2]) porthole(P, F, [x, .7, r((x / 14 + 1) / 2) * .95], .62, x < -4);
  lamp(F, [-6.3, .7, 3.2], 92);
  for (const s of [-1, 1]) { box(P, "metal", F, [-12.6, 0, s * 2.1], [1.5, .12, 1.5], IRON); box(P, "metal", F, [-12.6, s * 2.1, 0], [1.5, 1.5, .12], IRON); }
  for (let k = 0; k < 4; k++) { const a = k * Math.PI / 2 + .5; pole(P, "metal", F, [-14.4, 0, 0], [-14.6, Math.cos(a) * 1.9, Math.sin(a) * 1.9], .3, COPPER, COPPER, 5, .5); }
}

/** An anchor far too big for any ship, with the start of its chain. */
function anchor() {
  const cx = 439, y = stand(cx, -7.5, 5, -160), F = frame([cx, y, -7.5], .25, .32), P = "Anchor";
  pole(P, "metal", F, [0, .4, 0], [0, 15, 0], .95, IRON, RUST, 10, .7);
  pole(P, "metal", F, [0, 13, -5], [0, 13, 5], .55, RUST, IRON, 8);
  const arm = Array.from({ length: 13 }, (_, i) => { const a = Math.PI * (1.08 + .84 * i / 12); return F([Math.cos(a) * 7, 7.2 + Math.sin(a) * 7, 0]); });
  tube(P, "metal", arm, arm.map((_, i) => .55 + .5 * Math.sin(Math.PI * i / 12)), 9, IRON, RUST);
  for (const s of [-1, 1]) { const p = [s * 6.8, 5.6, 0]; for (const [a, b] of [[1, -1], [-1, 1]]) face(P, "metal", (a > 0 ? [[0, 3.2, 0], [-1.5, -1, .2], [1.5, -1, .2]] : [[0, 3.2, 0], [1.5, -1, -.2], [-1.5, -1, -.2]]).map(q => F(add(p, q))), RUST, [[0, 0], [1, 0], [1, 1]]); }
  const ring = (c, r, thick, flat, turn) => { const G = frame(c, turn, flat); tube(P, "metal", Array.from({ length: 15 }, (_, k) => { const a = k * Math.PI / 7; return G([Math.cos(a) * r * 1.35, Math.sin(a) * r, 0]); }), Array(15).fill(thick), 7, IRON, RUST); };
  ring(F([0, 16.2, 0]), 1.5, .38, 0, 1.2);
  let last = F([0, 17.4, 0]);
  // Steepest way down that stays above the ground, one link at a time.
  for (let i = 0; i < 26; i++) {
    let p;
    for (let a = -1.35; a < 1.3; a += .05) {
      p = [last[0] - Math.cos(a) * 2.05, last[1] + Math.sin(a) * 2.05, -7.5 + Math.sin(i * .5) * .5];
      if (a >= -1.05 + i * .02 && body(p[0], p[1] - .7, p[2]) <= 0) break;
    }
    const mid = mul(add(p, last), .5);
    ring(mid, 1.05, .3, Math.atan2(p[1] - last[1], p[0] - last[0]), i % 2 ? .25 : 1.25);
    last = p;
  }
}

/** Where the chains of the buoys are made fast. */
const MOORINGS = [];
function moorings() {
  for (const x of [42, 150, 262, 445, 552, 662]) {
    const z = -2.6, y = ground(x, -16, z, 230);
    if (y === null) throw new Error("no ground for a buoy");
    boulder("Moorings", [x, y + .5, z], 1.5, mul(IRON, 1.1), .7);
    MOORINGS.push([x, y + 1.2, z]);
  }
}

function gardens() {
  const tops = rim.filter(r => {
    const dx = r[2] - r[0], dy = r[3] - r[1], n = Math.hypot(dx, dy), mx = (r[0] + r[2]) / 2, my = (r[1] + r[3]) / 2;
    return Math.abs(dx) / n > .55 && !rock(mx, my - 6) && mx > -240 && mx < W + 240 && my < 2330;
  });
  const REEF = ["d9795f", "e0a45c", "b87aa6", "6fb3aa", "d8c37a", "c9607a"].map(ink), COLD = ["d9d6c8", "c08a86", "8f9fc0", "b7a7c9"].map(ink);
  const GREEN = [ink("35705c"), ink("a3ad5f")], RED = [ink("6b3b47"), ink("a86b5c")];
  let grown = 0;
  for (let tries = 0; tries < 11500; tries++) {
    const r = pick(tops), z = rnd() < .34 ? span(-1.6, -.5) : -span(1.6, 17) * span(.5, 1);
    const x = r[0] / 10 + span(-2, 2), y = [16, 9, 4].reduce((y, up) => y ?? ground(x, (92 - r[1]) / 10 + up, z), null);
    if (y === null || y > -20) continue;
    const deep = -y, n = slope([x, y, z]);
    if (n[1] < .5) continue;
    const near = z > -2.4, big = near ? .74 : span(.9, 1.5), at = [x, y - .12, z], dice = rnd(), dark = roof(x, y + 3) > .3;
    if (!room(x + z * .35, y, (near ? 3.6 : 2.5) * big * (deep > 170 ? 1.9 : 1))) continue;
    if (dark && dice < .30) crystals(at, span(1.1, 2.5) * big, near);
    else if (!dark && deep < 95 && dice < .34) { const tall = near ? span(3, 5) : span(5, 11); kelp(near ? "KelpNear" : `Kelp_${Math.floor(x / 60)}`, at, tall, near ? 9 : 12, GREEN); if (near) guard(x, y, 1, tall * .8); }
    else if (deep < 150 && dice < .85) {
      const color = pick(deep < 100 ? REEF : [...COLD, ...REEF.slice(0, 3)]), s = span(1.6, 3.1) * big;
      pick([fan, fan, sponges, table_, whips])(at, s, color);
      if (near) guard(x, y, s * .55, s * .9);
    } else if (dice < .93) {
      const s = span(1.3, 2.7) * big, color = pick(COLD);
      if (deep > 170 && rnd() < .4) kelp("KelpNear", at, s * 1.3, 4, RED); else pick([fan, sponges, whips])(at, s, color);
      if (near) guard(x, y, s * .5, s * .9);
      if (deep > 95 && z > -5 && GLOW.every(g => Math.hypot(g[0] - x * 10, g[1] - 92 + y * 10) > 330)) {
        for (let k = 0; k < 7; k++) boulder("Glow", add(at, [span(-1, 1), span(.3, 1.8), span(0, .6)]), span(.10, .2), ink("9ff0dc"), 1);
        GLOW.push([x * 10, 92 - (y + 1) * 10, 78, 0]);
      }
    } else for (let k = 0; k < 3; k++) boulder("Scree", add(at, [span(-1.6, 1.6), .1, -.8 - span(0, 1.4)]), span(.3, .95) * big, mix(SLATE, STONE, rnd()));
    grown++;
  }
  console.log("plants", grown);
}

/** What lives in the labyrinth: teeth on the roofs, crystals at the crossroads. */
function labyrinth() {
  seed = 90417;
  const spots = [];
  for (const [i, j] of LINKS) for (const t of [.2, .5, .8]) spots.push([0, 1, 2].map(k => NODES[i][k] + (NODES[j][k] - NODES[i][k]) * t));
  let teeth = 0, tufts = 0;
  for (const [px, py, pr] of spots) {
    if (px < 2830) continue;
    const x = px / 10 + span(-1, 1), y = (92 - py) / 10;
    for (let k = 0; k < 3; k++) {
      const z = -span(1.3, 4.4), ox = x + span(-3.2, 3.2);
      if (body(ox, y, z) > 0 || rnd() < .35) continue;
      let top = y; while (body(ox, top, z) <= 0 && top < y + 16) top += .1;
      if (top >= y + 16) continue;
      const h = Math.min(span(.7, 3), pr * .05), w = h * span(.13, .2) + .06, tone = mix(STONE, SILT, rnd());
      tube("Teeth", "rock", [0, .3, .6, 1].map(u => [ox, top + .5 - (h + .5) * u, z]), [w * 2.2, w * 1.2, w * .7, .02], 6, mul(STONE, .34), mul(tone, .8)); teeth++;
    }
    const z = -span(1.2, 3), low = ground(x, y, z, 12);
    if (low !== null && rnd() < .5) { const s = span(.5, 1.1), color = pick(["c08a86", "8f9fc0", "b7a7c9", "9ff0dc"].map(ink)); pick([whips, sponges, whips])([x, low - .05, z], s, color); tufts++; }
  }
  // Lights: two by the mouth, one at most crossroads, a wreath in the great hall.
  const gem = (x, y, s, down, z = -1.9) => {
    let q = y; const way = down > 0 ? -.1 : .1;
    while (body(x, q, z) <= 0 && Math.abs(q - y) < 14) q += way;
    if (Math.abs(q - y) < 14) crystals([x, q, z], s, false, down);
  };
  const at = (name, s, down, dx = 0) => { const h = AT(name); gem(h[0] / 10 + dx, (92 - h[1]) / 10, s, down); };
  gem(281, -71, 1.9, 1, -2.4); gem(289, -72, 1.7, -1);
  for (const [name, s, down] of [["hub", 2, 1], ["b1", 1.5, -1], ["b3", 1.8, 1], ["c2", 1.8, -1], ["c4", 1.6, -1], ["d1", 1.5, 1], ["d3", 2, -1], ["d5", 1.8, 1], ["e2", 1.8, -1], ["e4", 1.7, 1], ["f2", 1.5, -1], ["f5", 1.9, 1], ["g2", 1.8, 1], ["g5", 1.8, -1], ["e6", 1.4, 1]]) at(name, s, down);
  for (const [dx, s, down] of [[-11, 2.6, 1], [-6, 3, -1], [3, 2.6, -1], [10, 3.2, 1], [16, 2.4, -1]]) { const h = AT("grotto"); gem(h[0] / 10 + 3 + dx, (92 - h[1]) / 10, s, down, -4.6); }
  for (const [dx, s] of [[-8, 1.5], [9, 2]]) sponges([309 + dx, ground(309 + dx, -186, -4) ?? -197, -4], s * 1.6, ink("b7a7c9"));
  // Nothing may come to rest over the mouth.
  FOOT.push([2700, 700, 180, 150]);
  console.log("labyrinth: teeth", teeth, "tufts", tufts);
}

/** Black smokers on the hill in the middle of the abyss. */
const VENTS = [];
function vents() {
  for (const [x, z, h, r] of [[371.5, -3.2, 8.5, 1.15], [366, -5.6, 12.5, 1.5], [406.6, -2.7, 6.2, .95], [411, -4.6, 10, 1.3], [416, -3.4, 5.4, .9], [262, -5, 9, 1.2], [257, -3.4, 5.6, .9], [462, -4, 8, 1.1], [466, -6, 11, 1.3]]) {
    const y = [-150, -170, -185, -200].reduce((y, from) => y ?? ground(x, from, z), null);
    if (y === null) continue;
    const n = 9, path = [], girth = [];
    for (let i = 0; i <= n; i++) {
      const t = i / n;
      path.push([x + .5 * Math.sin(t * 4 + x), y - .6 + t * h, z + .3 * Math.cos(t * 5 + x)]);
      girth.push(r * (1.25 - .72 * t + .26 * Math.sin(i * 2.3 + x)) * (i === n ? .62 : 1));
    }
    tube("Vents", "rock", path, girth, 9, ink("4a4442"), ink("d08a4a"));
    for (let k = 0; k < 5; k++) { const a = rnd() * 7, b = path[2 + k % 4]; tube("Vents", "rock", [b, add(b, [Math.cos(a) * r * 1.4, .9, Math.sin(a) * r]), add(b, [Math.cos(a) * r * 1.5, 2.1, Math.sin(a) * r])], [.34, .3, .16].map(v => v * r), 5, ink("5a4a42"), ink("e0b070")); }
    for (let k = 0; k < 9; k++) { const a = rnd() * 7, q = add([x, y, z], [Math.cos(a) * r * span(1.3, 2.4), 0, Math.sin(a) * r * 1.2]), g = ground(q[0], y + 5, q[2]); if (g !== null) tube("Vents", "rock", [[q[0], g - .2, q[2]], [q[0] + .1, g + .9, q[2]], [q[0] + .2, g + span(1.2, 2), q[2]]], [.09, .1, .15], 5, ink("e8e2d2"), ink("e0482f")); }
    VENTS.push([...path.at(-1)]);
    GLOW.push([path.at(-1)[0] * 10, 92 - path.at(-1)[1] * 10, 62 + h * 5, 1]);
    if (z > -3.3) guard(x, y, r * 1.2, h);
  }
}

/** Bones of a great whale in the hall under the eastern cliff. */
function whaleFall() {
  const bone = ink("ddd6bd"), old = ink("97a08f"), z = -4.2, from = 522, long = 40, spine = [];
  for (let i = 0; i <= 26; i++) {
    const t = i / 26, x = from + t * long, y = ground(x, -116, z);
    spine.push([x, y + .8 + .7 * Math.sin(Math.PI * Math.min(1, t * 1.5)) * (t < .67 ? 1 : .2), z + Math.sin(t * 3) * .7]);
  }
  // The bed has steps, a backbone has not.
  for (let pass = 0; pass < 14; pass++) { const y = spine.map(p => p[1]); for (let i = 1; i < 26; i++) spine[i][1] = (y[i - 1] + y[i] + y[i + 1]) / 3; }
  spine.forEach((p, i) => {
    const s = .85 * (1.05 - .7 * i / 26);
    tube("Whale", "rock", [add(p, [-.5, 0, 0]), add(p, [.5, 0, 0])], [s, s * .92], 7, bone, old);
    tube("Whale", "rock", [p, add(p, [.35, s * 2.4, 0])], [s * .3, s * .12], 4, bone, old);
    if (i > 5 && i < 17) for (const side of [-1, 1]) {
      const big = Math.sin(Math.PI * (i - 3) / 16), rib = [0, .25, .5, .75, 1].map(t => add(p, [side * .5 + 1.5 * t * t, big * 6.4 * Math.sin(t * 1.75), side * big * (2.5 * Math.sin(t * 2.7) + .3)]));
      tube("Whale", "rock", rib, [.34, .32, .28, .22, .10], 5, bone, mul(bone, 1.1));
    }
  });
  // Skull and the two long jaws.
  const h = spine[0];
  tube("Whale", "rock", [add(h, [.4, .1, 0]), add(h, [-1.6, .5, 0]), add(h, [-4, .1, 0]), add(h, [-8.2, -.5, 0])], [.8, 1.7, 1.05, .22], 8, bone, old);
  for (const side of [-1, 1]) tube("Whale", "rock", [[-1.2, -.5, side * 1.7], [-4, -.7, side * 2.3], [-7, -.6, side * 1.5], [-9.2, -.4, side * .3]].map(v => add(h, v)), [.36, .34, .28, .16], 6, bone, old);
}

// --- GLB --------------------------------------------------------------------
/** Mean linear light of a shared tile, so that colours keep their value. */
function level(file) {
  const b = fs.readFileSync(file), w = b.readUInt32BE(16), h = b.readUInt32BE(20), channels = { 0: 1, 2: 3, 6: 4 }[b[25]];
  const idat = [];
  for (let at = 8; at < b.length;) { const n = b.readUInt32BE(at); if (b.toString("latin1", at + 4, at + 8) === "IDAT") idat.push(b.subarray(at + 8, at + 8 + n)); at += n + 12; }
  const raw = zlib.inflateSync(Buffer.concat(idat)), row = w * channels, prev = new Uint8Array(row);
  let sum = 0;
  for (let y = 0; y < h; y++) {
    const kind = raw[y * (row + 1)], line = raw.subarray(y * (row + 1) + 1, (y + 1) * (row + 1));
    for (let i = 0; i < row; i++) {
      const a = i >= channels ? line[i - channels] : 0, u = prev[i], c = i >= channels ? prev[i - channels] : 0, e = a + u - c;
      const guess = Math.abs(e - a) <= Math.abs(e - u) && Math.abs(e - a) <= Math.abs(e - c) ? a : Math.abs(e - u) <= Math.abs(e - c) ? u : c;
      line[i] = line[i] + [0, a, u, a + u >> 1, guess][kind];
    }
    for (let i = 0; i < row; i += channels) sum += ((line[i] / 255 + .055) / 1.055) ** 2.4;
    prev.set(line);
  }
  return sum / (w * h);
}
function write() {
  const TEX = { rock: "rock", leaf: "ground", wood: "wood", metal: "metal", glow: "rock" }, names = Object.keys(TEX), chunks = [];
  let length = 0, total = 0;
  const J = { asset: { version: "2.0", generator: "open_sea_terrain.mjs" }, scene: 0, scenes: [{ name: "OpenSea", nodes: [0] }], nodes: [{ name: "OpenSea", children: [] }], meshes: [],
    materials: names.map((name, i) => ({ name, doubleSided: name === "leaf", pbrMetallicRoughness: { metallicFactor: 0, roughnessFactor: .92, baseColorTexture: { index: i } } })),
    textures: names.map((_, i) => ({ sampler: 0, source: i })), images: names.map(n => ({ name: `${TEX[n]}_${n}`, uri: `brasswater_bay_${TEX[n]}.png` })),
    samplers: [{ magFilter: 9728, minFilter: 9986, wrapS: 10497, wrapT: 10497 }], accessors: [], bufferViews: [] };
  const store = (array, type, componentType, target, extra = {}) => {
    const data = Buffer.from(array.buffer);
    J.bufferViews.push({ buffer: 0, byteOffset: length, byteLength: data.length, target });
    chunks.push(data, Buffer.alloc(-data.length & 3)); length += data.length + (-data.length & 3);
    J.accessors.push({ bufferView: J.bufferViews.length - 1, componentType, type, count: array.length / { SCALAR: 1, VEC2: 2, VEC3: 3, VEC4: 4 }[type], ...extra });
    return J.accessors.length - 1;
  };
  for (const [key, s] of [...PARTS].sort((a, b) => a[0] < b[0] ? -1 : 1)) {
    const [part, material] = key.split("|"), light = level(`art/models/brasswater_bay_${TEX[material]}.png`);
    const seen = new Map(), index = [], P = [], N = [], U = [], K = [], lo = [1e9, 1e9, 1e9], hi = [-1e9, -1e9, -1e9];
    s.p.forEach((p, i) => {
      let c = s.c[i];
      const grey = (c[0] + c[1] + c[2]) / 3;
      c = c.map(v => { v = clamp(v + (grey - v) * .12); v = v <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4; return Math.round(clamp(v / light * .88) * 65535); });
      const id = [...p.map(v => Math.round(v * 1024)), ...s.n[i].map(v => Math.round(v * 60)), ...s.uv[i].map(v => Math.round(v * 256)), ...c].join();
      if (!seen.has(id)) { seen.set(id, seen.size); P.push(...p); N.push(...unit(s.n[i])); U.push(...s.uv[i]); K.push(...c, 65535); p.forEach((v, a) => { lo[a] = Math.min(lo[a], Math.fround(v)); hi[a] = Math.max(hi[a], Math.fround(v)); }); }
      index.push(seen.get(id));
    });
    total += index.length / 3;
    J.meshes.push({ name: part, primitives: [{ material: names.indexOf(material), indices: store(new Uint32Array(index), "SCALAR", 5125, 34963), attributes: {
      POSITION: store(new Float32Array(P), "VEC3", 5126, 34962, { min: lo, max: hi }), NORMAL: store(new Float32Array(N), "VEC3", 5126, 34962),
      TEXCOORD_0: store(new Float32Array(U), "VEC2", 5126, 34962), COLOR_0: store(new Uint16Array(K), "VEC4", 5123, 34962, { normalized: true }) } }] });
    J.nodes.push({ name: part, mesh: J.meshes.length - 1 }); J.nodes[0].children.push(J.nodes.length - 1);
  }
  MOORINGS.forEach((v, i) => { J.nodes.push({ name: `Buoy_${i}`, translation: v }); J.nodes[0].children.push(J.nodes.length - 1); });
  VENTS.forEach((v, i) => { J.nodes.push({ name: `Vent_${i}`, translation: v }); J.nodes[0].children.push(J.nodes.length - 1); });
  J.buffers = [{ byteLength: length }];
  let text = Buffer.from(JSON.stringify(J)); text = Buffer.concat([text, Buffer.alloc(-text.length & 3, 32)]);
  const head = Buffer.alloc(20), mid = Buffer.alloc(8);
  head.write("glTF"); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + text.length + length, 8); head.writeUInt32LE(text.length, 12); head.write("JSON", 16);
  mid.writeUInt32LE(length, 0); mid.write("BIN\0", 4);
  fs.writeFileSync(OUT, Buffer.concat([head, text, mid, ...chunks]));
  console.log("triangles", total, "meshes", J.meshes.length, "MB", (fs.statSync(OUT).size / 1e6).toFixed(1), "footprints", FOOT.length);
}

farRanges();
vents();
whaleFall();
galleon();
temple();
station();
submarine();
anchor();
moorings();
caves();
gardens();
cut = true;
{
  // The fine lattice shares every second node with the coarse one; the two
  // surfaces overlap by a cell, so no seam can open between them.
  const i0 = Math.floor((BOX[0] / 10 - X0) / C), i1 = Math.ceil((BOX[2] / 10 - X0) / C), j0 = Math.floor(((92 - BOX[3]) / 10 - Y0) / C), j1 = Math.ceil(((92 - BOX[1]) / 10 - Y0) / C);
  const a = [X0 + i0 * C, Y0 + j0 * C], b = [X0 + i1 * C, Y0 + j1 * C], back = -13.5 * C / 2;
  const within = (p, m) => p[0] > a[0] + m && p[0] < b[0] - m && p[1] > a[1] + m && p[1] < b[1] - m && p[2] > back + m;
  growRock({ C, X0, Y0, NX, NY, NZ, level: 2, border: true, keep: p => !within(p, C) });
  growRock({ C: C / 2, X0: a[0], Y0: a[1], NX: (i1 - i0) * 2, NY: (j1 - j0) * 2, NZ: 19, level: 5, border: false, keep: () => true });
}
labyrinth();
write();
profile = profile.replace(/(decor_footprints|glow_sites) = [^\n]*\n/g, "").replace(/(right_cliff = [^\n]*\n)/, `$1decor_footprints = PackedVector4Array(${FOOT.flat().join(", ")})\nglow_sites = PackedVector4Array(${GLOW.flat().map(Math.round).join(", ")})\n`);
fs.writeFileSync(PROFILE, profile);
