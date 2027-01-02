// The little islets beyond the pearl: a few tops of drowned hills.
//
//   node tools/islets_terrain.mjs     (from the project root, no packages)
//
// Writes the bed, the footprints and the lights of balance/far_sea.tres and the
// model art/models/islets.glb. The method is that of tools/open_sea_terrain.mjs:
// ten pixels are one unit, the game lies in the plane z = 0, and the rock crosses
// it exactly on the outline which stops the magnet. The islets stand behind that
// plane, so the boat sails past them and never into them.
import fs from "node:fs";
import zlib from "node:zlib";

const PROFILE = "balance/far_sea.tres", OUT = "art/models/islets.glb";
let profile = fs.readFileSync(PROFILE, "utf8").replace(/\r\n/g, "\n");
const W = 7040, H = 10400;
/** The waves play about this height. */
const SEA = 2.4;
/** x, z, radius and height of every islet; the far ones are only seen. */
const ISLETS = [
  [377, -35, 14, 9.5], [399, -29, 6.5, 3.4], [357, -24, 2.6, 1.6],
  [305, -42, 6, 3], [289, -52, 11, 6],
  [160, -33, 10, 6.5], [176, -27, 3.4, 2.2], [146, -25, 2.4, 1.3],
  [74, -48, 13, 8],
  [547, -31, 11, 5.2], [563, -40, 9, 8.5], [530, -25, 3, 2],
  [626, -44, 12, 7], [609, -30, 4.2, 2.6], [486, -66, 7, 3.6], [232, -58, 8, 4.6],
  [120, -150, 20, 12], [255, -190, 26, 10], [415, -165, 17, 9], [448, -172, 9, 5], [590, -185, 24, 14], [345, -230, 20, 11],
];
/** Hills of the bed, whose tops carry the islets. */
const HILLS = `0,1420 260,1300 520,900 690,640 800,610 900,760 1010,1180 1130,1640 1240,1860 1360,1700 1450,1180 1540,660 1640,520 1750,590 1850,900
 1960,1480 2100,1880 2260,1930 2400,1780 2560,1380 2700,1060 2860,930 3010,820 3130,760 3250,790 3350,880 3400,1000 3412,1190 3440,1240 3446,1520 3464,1580 3467,2010 3470,10150 5530,10150 5533,2010 5538,1560 5560,1500 5566,1240 5640,1420 5720,1760 5800,1930
 5930,1700 6040,1180 6150,780 6270,660 6390,780 6520,1160 6700,1480 7040,1580`;

/** The abyss: y, left wall and right wall of the chasm under the third islet.
 * Halls where the eels live, the hall of the chained shark, and below its floor
 * the winding way to the lighthouse, where only the pearl can go. */
const CHASM = [[2000, 3474, 5526], [2060, 3500, 5490], [2250, 3790, 5160], [2650, 3960, 5040], [3000, 3880, 5240], [3350, 3610, 5430], [3800, 3540, 5400],
  [4200, 3760, 4980], [4520, 4040, 4760], [4850, 3930, 4980], [5250, 3590, 5400], [5700, 3520, 5440], [6050, 3780, 5180], [6350, 4130, 4790], [6650, 3960, 5060],
  [6950, 3560, 5440], [7450, 3482, 5518], [7930, 3490, 5510], [8010, 3560, 5430], [8034, 4290, 4580], [8260, 4300, 4590], [8480, 3960, 4480], [8680, 3820, 4210], [8820, 3880, 4460],
  [8930, 4340, 4900], [9090, 4600, 5020], [9230, 4310, 5010], [9370, 3950, 4860], [9560, 3640, 5320], [9900, 3540, 5440], [10170, 3560, 5430]];
/** The rubble under the chains: it falls in when the islet is set free. */
const PLUG = [4435, 8120];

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
/** Breaks long straight slopes without ever turning the outline back. */
function rough(points, amount) {
  const out = [points[0]];
  for (let i = 1; i < points.length; i++) {
    const [a, b] = [points[i - 1], points[i]], dx = b[0] - a[0], dy = b[1] - a[1], n = Math.hypot(dx, dy), parts = Math.max(1, Math.round(n / 40));
    for (let k = 1; k <= parts; k++) {
      let q = [a[0] + dx * k / parts, a[1] + dy * k / parts];
      if (k < parts) {
        const j = (rnd() - .5) * 2 * amount;
        q = [q[0] - dy / n * j, q[1] + dx / n * j];
        if (q[0] < out.at(-1)[0] + 4 || q[0] > b[0] - 4) continue;
      }
      out.push(q.map(v => Math.round(v * 10) / 10));
    }
  }
  return out;
}
const BED = rough(HILLS.trim().split(/\s+/).map(p => p.split(",").map(Number)), 9);
const LEFT = [], RIGHT = [];
CHASM.forEach(([y, l, r], i) => {
  const b = CHASM[i + 1]; if (!b) { LEFT.push([l, y]); RIGHT.push([r, y]); return; }
  const parts = Math.max(1, Math.round((b[0] - y) / 44));
  for (let k = 0; k < parts; k++) {
    const u = k / parts, s = u * u * (3 - 2 * u), steep = b[0] - y > 60 ? s : u, j = k ? 1 : 0;
    LEFT.push([l + (b[1] - l) * steep + j * (rnd() - .5) * 34, y + (b[0] - y) * u].map(v => Math.round(v * 10) / 10));
    RIGHT.push([r + (b[2] - r) * steep + j * (rnd() - .5) * 34, y + (b[0] - y) * u].map(v => Math.round(v * 10) / 10));
  }
});
const inside = (poly, x, y) => {
  let odd = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [ax, ay] = poly[i], [bx, by] = poly[j];
    if (ay > y !== by > y && x < (bx - ax) * (y - ay) / (by - ay) + ax) odd = !odd;
  }
  return odd;
};
const solids = [[[-900, BED[0][1] - 60], ...BED, [W + 900, BED.at(-1)[1] - 60], [W + 900, H + 600], [-900, H + 600]],
  [[-900, LEFT[0][1]], ...LEFT, [-900, LEFT.at(-1)[1]]], [[W + 900, RIGHT[0][1]], ...RIGHT, [W + 900, RIGHT.at(-1)[1]]]];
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
const C = 2.2, X0 = -52, Y0 = Math.floor((92 - H) / 10) - 20;
const NX = Math.ceil((W / 10 + 104) / C), NY = Math.ceil((6 - Y0) / C), NZ = 34;
const flat = new Float32Array((NX + 1) * (NY + 1));
for (let j = 0; j <= NY; j++) for (let i = 0; i <= NX; i++) {
  const x = (X0 + i * C) * 10, y = 92 - (Y0 + j * C) * 10;
  flat[j * (NX + 1) + i] = Math.min(nearest(x, y)[0], 400) * (rock(x, y) ? 1 : -1);
}
function outline(x, y) {
  const u = clamp((x - X0) / C, 0, NX - .001), v = clamp((y - Y0) / C, 0, NY - .001);
  const i = Math.floor(u), j = Math.floor(v), a = u - i, b = v - j, g = (p, q) => flat[(j + q) * (NX + 1) + i + p];
  return (g(0, 0) * (1 - a) + g(1, 0) * a) * (1 - b) + (g(0, 1) * (1 - a) + g(1, 1) * a) * b;
}
/** Height of one islet over a place: a hill, its beach, a pale shelf all round
 * and then the steep side of the drowned mountain. */
function top([cx, cz, r, h], x, z) {
  const d = Math.hypot(x - cx, (z - cz) * 1.2) / r * (1 + .34 * noise(x * 1.9 / r + cx, z * 1.9 / r, 3) + .12 * noise(x * .5, z * .5, cx));
  if (d > 1) return SEA - (d < 1.45 ? 5.6 * (d - 1) : 2.52 + (d - 1.45) * (r + 3) * (1.15 + .9 * Math.min(2, d - 1.45)));
  const hill = Math.max(0, 1 - d * 1.28), side = .72 + .42 * noise(x * 2.6 / r, z * 2.6 / r, cx * .7);
  return SEA + 1.1 * step(1, .7, d) * Math.min(1, h / 4) + h * hill ** .85 * side;
}
function islets(x, y, z) {
  let f = -900;
  for (const one of ISLETS) {
    const far = Math.hypot(x - one[0], z - one[1]);
    if (far > one[2] * 2.2 + 60 || y > SEA + one[3] * 1.4 + 3) continue;
    const t = top(one, x, z), bare = step(SEA + .8, SEA + 2.4, t);
    // Ledges and split blocks above the beach.
    const broken = (1.5 * (.5 - Math.abs(noise(x * .17, y * .32, z * .17))) + .75 * noise(x * .46, y * .6, z * .46)) * (.10 + .9 * bare) * Math.min(1.25, .35 + one[3] / 9);
    // Under the shelf the mountain breaks into ribs and gullies.
    const ribs = step(SEA - 3, SEA - 16, t) * (9 * noise(x * .055, y * .045, z * .07) + 5 * noise(x * .15, y * .08, z * .16) + 1.6 * noise(x * .42, y * .24, z * .42));
    f = Math.max(f, 7 * (t - y + broken + ribs));
  }
  return f;
}
/** The far wall of the chasm: folds, ledges and hollows behind the plane of the game. */
function back(x, y, t) {
  const open = step(-95, -190, y);
  if (!open) return -900;
  const ledge = Math.abs(noise(3, y * .055 + noise(x * .012, 2, 7) * .8, x * .006));
  const at = 21 + 90 * (1 - open) + 9 * noise(x * .022, y * .018, 11) + 7 * ledge - 4 * step(.5, .9, noise(x * .05, y * .035, 31));
  return 8 * (t - at) + 26 * noise(x * .07, y * .05, t * .08) + 14 * noise(x * .2, y * .13, t * .2) + 6 * noise(x * .5, y * .3, t * .5);
}
/** While set, the same tools carve something else: the living islet. */
let shape = null, hide = null;
function body(x, y, z) {
  if (shape) return shape(x, y, z);
  const s = outline(x, y), t = -z;
  let f;
  if (s > 396) return 400;
  if (z >= 0) {
    f = s - 6 * z ** 2.2 + Math.min(1, z) * 16 * noise(x * .3, y * .3, z * .4);
    const split = 1 - 2.6 * Math.abs(noise(x * .085 + y * .02, y * .15, 3)), shelf = noise(x * .035, y * .36 + x * .05, 21);
    return Math.min(f, 38 * (2.5 - z + .75 * split + .8 * shelf + .5 * noise(x * .43, y * .47, 9)));
  }
  const loose = Math.min(1, t / 3.2);
  f = s + 62 * step(1.2, 15, t) - Math.max(0, t - 30) ** 1.6 * 1.9;
  if (f > -190) f += loose * (58 * noise(x * .055, y * .06, z * .075) + 30 * noise(x * .16, y * .10, z * .17) + 13 * noise(x * .46, y * .22, z * .46));
  // No hill climbs out of its depth, except the islets themselves.
  if (t > 1) f = Math.min(f, 10 * (-19 - y + 1.6 * noise(x * .12, 5, z * .12)));
  if (t > 6) f = Math.max(f, back(x, y, t));
  if (t > 1 && y > -130) f = Math.max(f, Math.min(islets(x, y, z), 90) - 170 * step(10, 3, t));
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
  if (hide) return hide(p, n);
  const deep = -p[1], up = n[1], wave = noise(p[0] * .11, p[1] * .11, p[2] * .11);
  const bed = noise(p[0] * .02, p[1] * .33 + p[0] * .035, p[2] * .03) + .5 * noise(p[0] * .05, p[1] * .9, 2);
  let c = mix(SLATE, STONE, .48 + .62 * bed);
  c = mix(c, VIOLET, .42 * step(.1, .7, wave) * step(70, 150, deep));
  c = mix(c, RUST, .55 * step(.25, .75, noise(p[0] * .07, p[1] * .05, 8)) * step(150, 235, deep));
  const turf = mix(mix(MOSS, SAND, .5 + .5 * wave), SILT, step(75, 170, deep));
  c = mix(c, turf, step(.34, .78, up + .22 * wave) * .88);
  c = mix(c, DARK, step(.1, .8, -up) * .62);
  // The abyss: pale drowned stone in the middle, violet slate at the bottom.
  c = mix(c, mix(ink("7d7f78"), ink("a39b86"), .5 + .6 * bed), .5 * step(230, 300, deep) * step(640, 560, deep));
  c = mix(c, mix(ink("2b3040"), ink("4c4560"), .5 + .6 * bed), .7 * step(600, 760, deep));
  // Hollows are darker than ridges.
  const open = clamp(-body(...add(p, n, 3.2)) / 32, 0, 1) * .55 + clamp(-body(...add(p, n, 1.3)) / 13, 0, 1) * .45;
  c = mul(c, .5 + .62 * open);
  // Above the islets' shelves the water is thin and the ground is coral sand.
  c = mix(c, mul(ink("e6d6a6"), 1.04), step(-9, -1, p[1]) * step(.2, .75, up) * .9);
  // Deep inside the cliff the face falls into shade: the edge is what matters.
  if (p[2] > .2) c = mul(c, 1 - .55 * step(30, 260, outline(p[0], p[1])));
  return c;
}

const TURF = ink("7f9a4f"), DRY = ink("b3ab62"), CLIFF = ink("8b8375"), LIGHT = ink("b9ad95"), BEACH = ink("e3cf9f"), WET = ink("4b4a44");
/** Islets in the light: sand by the water, layered cliffs, turf on every ledge. */
function dry(p, n) {
  if (hide) return hide(p, n);
  const up = n[1], high = p[1] - SEA, wave = noise(p[0] * .3, p[1] * .3, p[2] * .3), bed = noise(p[0] * .05, p[1] * .95 + p[0] * .06, p[2] * .05);
  let c = mix(CLIFF, LIGHT, .5 + .8 * bed);
  c = mix(c, RUST, .35 * step(.2, .7, noise(p[0] * .13, p[1] * .1, p[2] * .13)));
  c = mix(c, mix(TURF, DRY, .5 + .9 * wave), step(.50, .80, up + .22 * wave) * step(1.3, 2.3, high + .5 * wave));
  c = mix(c, BEACH, step(.45, .8, up) * step(1.9, 1.2, high + .4 * wave));
  c = mix(c, mul(c, .52), step(.75, .25, high + .25 * wave));
  c = mix(c, WET, step(.8, .3, high) * step(.7, .4, up) * .7);
  const open = clamp(-body(...add(p, n, 2.2)) / 17, 0, 1) * .6 + clamp(-body(...add(p, n, .8)) / 6, 0, 1) * .4;
  return mul(c, .50 + .58 * open);
}

/** The rock on one lattice: the whole sea on the coarse one, every islet on a fine
 * one. A band on both sides of the water line belongs to the wet and the dry look. */
function growRock({ C, X0, Y0, NX, NY, NZ, level, border, keep, dryland, free }) {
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
  if (!free) for (let n = 0; n < value.length; n++) if (value[n] > 0 && !rooted[n]) value[n] = -1;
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
    if (border && k === level) {
      const [far, at] = nearest(p[0] * 10, 92 - p[1] * 10);
      if (at && far < 14 * C) p = [at[0] / 10, (92 - at[1]) / 10, 0];
    }
    verts.set(id(i, j, k), p);
  }
  const looks = new Map();
  const look = v => { if (!looks.has(v)) { const p = verts.get(v), n = slope(p); looks.set(v, [n, paint(p, n), dryland && dry(p, n)]); } return looks.get(v); };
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
      if (axis === 2 && here && middle[2] < -3) continue;
      // Nor is the heart of a mountain: the frame ends long before it.
      if (border && middle[2] > -2 && outline(middle[0], middle[1]) > 385) continue;
      if (!keep(middle)) continue;
      const order = Math.hypot(...sub(p[0], p[2])) < Math.hypot(...sub(p[1], p[3])) ? [[0, 1, 2], [0, 2, 3]] : [[1, 2, 3], [1, 3, 0]];
      const wet = !dryland || middle[1] < SEA + 1, sunny = dryland && middle[1] > SEA - 4;
      const part = `_${Math.floor((middle[0] + 60) / 44)}_${Math.floor((20 - middle[1]) / 40)}`;
      for (let tri of order) {
        const flatN = unit(cross(sub(p[tri[1]], p[tri[0]]), sub(p[tri[2]], p[tri[0]])));
        let s = 1;
        if (flatN[0] * n[0] + flatN[1] * n[1] + flatN[2] * n[2] < 0) { tri = [tri[0], tri[2], tri[1]]; s = -1; }
        // Half faceted: broken stone, yet no visible triangles.
        const look = [tri.map(v => grain(p[v])), tri.map(v => border && middle[2] < -18 ? eyes[v][0] : unit(add(eyes[v][0], flatN, s * .9)))];
        if (wet) face("Rock" + part, "rock", tri.map(v => p[v]), tri.map(v => eyes[v][1]), ...look);
        if (sunny) face("Islet" + part, "islet", tri.map(v => p[v]), tri.map(v => eyes[v][2]), ...look);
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
function boulder(part, at, r, color, flatten = .7, material = "rock") {
  const rows = 5, sides = 8, turn = rnd() * 6, off = rnd() * 99;
  const v = (i, k) => { const a = Math.PI * i / rows, b = 2 * Math.PI * (k % sides) / sides + turn, n = [Math.sin(a) * Math.cos(b), Math.cos(a), Math.sin(a) * Math.sin(b)]; const w = r * (1 + .5 * noise(n[0] * 1.6 + off, n[1] * 1.6, n[2] * 1.6)); return [at[0] + n[0] * w, at[1] + n[1] * w * flatten, at[2] + n[2] * w]; };
  for (let i = 0; i < rows; i++) for (let k = 0; k < sides; k++) four(part, material, [v(i + 1, k), v(i, k), v(i, k + 1), v(i + 1, k + 1)].reverse(), mul(color, span(.8, 1.12) * (1.15 - .13 * i)));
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
/** What grows on the islets: turf, low bushes and a few trees bent by the wind. */
function greens() {
  let trees = 0, tufts = 0;
  const top = (x, z) => { for (let y = 24; y > SEA - 1; y -= .12) if (body(x, y, z) > 0) return y; return null; };
  for (const [cx, cz, r, h] of ISLETS) {
    const far = cz < -100, count = far ? 0 : Math.round(r * r * 1.5);
    for (let i = 0; i < count; i++) {
      const a = rnd() * 7, d = Math.sqrt(rnd()) * r * .8, x = cx + Math.cos(a) * d, z = cz + Math.sin(a) * d * .8, y = top(x, z);
      if (y === null || y < SEA + 1.7 || slope([x, y, z], .4)[1] < .62) continue;
      const tone = mix(ink("5f8040"), ink("c2b566"), rnd()), tall = span(.35, .85);
      for (let k = 0; k < 7; k++) {
        const b = rnd() * 7, p = [x + Math.cos(b) * .28, y - .08, z + Math.sin(b) * .28], w = [.055 * Math.cos(b), 0, .055], tip = add(p, [span(.1, .5) * tall, tall * span(.7, 1.1), span(-.2, .2)]);
        face("Turf", "grass", [add(p, w, -1), add(p, w), tip], [mul(tone, .55), mul(tone, .55), mul(tone, 1.15)], [[0, 0], [.1, 0], [.05, 1]], [[0, 1, .3], [0, 1, .3], [0, 1, .3]]);
      }
      tufts++;
    }
    const want = far ? 0 : h > 7 ? 4 : h > 4.5 ? 2 : h > 3 ? 1 : 0;
    for (let tries = 0, done = 0; tries < 60 && done < want; tries++) {
      const a = rnd() * 7, d = Math.sqrt(rnd()) * r * .55, x = cx + Math.cos(a) * d, z = cz + Math.abs(Math.sin(a)) * d * .7, y = top(x, z);
      if (y === null || y < SEA + 2 || slope([x, y, z], .5)[1] < .55) continue;
      const tall = span(2.1, 3.3), lean = span(.5, .95), path = [0, .3, .6, 1].map(t => [x + lean * tall * t * t, y - .25 + tall * t, z + .12 * Math.sin(t * 5)]);
      tube("Trees", "islet", path, [.20, .15, .11, .05], 6, ink("5c4636"), ink("7a624c"));
      // Flat crowns, swept to the lee side.
      for (const [t, wide] of [[.62, .8], [.82, 1.05], [1.02, .75]]) {
        const at = [x + lean * tall * t * t + wide * .45, y + tall * t - .1, z];
        for (let k = 0; k < 4; k++) boulder("Trees", add(at, [span(-.7, .9) * wide, span(-.1, .16), span(-.5, .5) * wide]), wide * span(.42, .66), mix(ink("3f6139"), ink("7d934a"), rnd()), .36, "islet");
      }
      done++; trees++;
    }
    // Fallen blocks along the beach, half in the water.
    for (let i = 0; i < (far ? 0 : r * 2.4); i++) {
      const a = rnd() * 7, d = r * span(.72, 1.12), x = cx + Math.cos(a) * d, z = cz + Math.sin(a) * d * .83, y = top(x, z) ?? SEA - .6;
      boulder("Blocks", [x, y + .1, z], span(.22, .85) * Math.min(1, .5 + h / 9), mix(CLIFF, WET, y < SEA + .7 ? .6 : .15), .72, "islet");
    }
  }
  console.log("tufts", tufts, "trees", trees);
}

const COPPER = ink("b8774a"), PATINA = ink("6fa394"), IRON = ink("59646a");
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
/** The drowned city: fronts cut into the far wall of the chasm, and what fell off them. */
const PALE = ink("b9b39c"), OCHRE = ink("a98d6a"), VERDE = ink("7f9a8c");
const wallZ = (x, y) => { for (let z = -8; z > -52; z -= .5) if (body(x, y, z) > 0) return z; return -40; };
function column(P, F, x, z, base, h, whole, r = .95, tone = PALE) {
  const n = Math.max(3, Math.round(h / 1.6)), path = [], rs = [];
  for (let i = 0; i <= n; i++) { path.push(F([x, base + h * i / n, z])); rs.push(r * (1 - .16 * i / n) * (i % 2 ? 1.05 : .97)); }
  tube(P, "rock", path, rs, 10, mul(tone, .62), mul(tone, 1.02));
  box(P, "rock", F, [x, base + .25, z], [r * 1.35, .35, r * 1.35], mul(tone, .9));
  if (whole) { box(P, "rock", F, [x, base + h + .3, z], [r * 1.3, .35, r * 1.3], tone); box(P, "rock", F, [x, base + h + .8, z], [r * 1.6, .25, r * 1.6], tone); }
}
/** A dark opening with its frame; an arch when it is round. */
function opening(P, F, x, y, w, h, round, lit) {
  const z = .12, pane = lit ? "glow" : "rock", c = lit ? mul(ink("7fe9e0"), .55) : mul(DARK, .28);
  four(P, pane, [[x - w, y, z], [x + w, y, z], [x + w, y + h, z], [x - w, y + h, z]].map(F), c);
  if (round) for (let i = 0; i < 8; i++) { const a = Math.PI * i / 8, b = Math.PI * (i + 1) / 8; face(P, pane, [[x, y + h, z], [x + w * Math.cos(a), y + h + w * Math.sin(a), z], [x + w * Math.cos(b), y + h + w * Math.sin(b), z]].map(F), c, [[0, 0], [.2, 0], [.2, .2]]); }
  for (const s of [-1, 1]) box(P, "rock", F, [x + s * (w + .3), y + h / 2, .3], [.32, h / 2, .4], PALE);
  if (round) for (let i = 0; i < 9; i++) { const a = Math.PI * (i + .5) / 9; const G = frame(F([x + (w + .35) * Math.cos(a), y + h + (w + .35) * Math.sin(a), .3]), 0, a - Math.PI / 2); box(P, "rock", G, [0, 0, 0], [(w + .35) * .19, .42, .42], mul(PALE, i === 4 ? 1.15 : .95)); }
  else box(P, "rock", F, [x, y + h + .35, .35], [w + .9, .38, .55], mul(PALE, 1.05));
  box(P, "rock", F, [x, y - .2, .5], [w + .6, .22, .7], mul(PALE, .85));
}
/** A great front: steps, a colonnade, a gable, and a storey of windows above. */
function front(cx, py, w, order, broken, turn = 0) {
  const y = (92 - py) / 10, P = `City_${Math.floor(py / 420)}_${Math.floor(cx / 24)}`;
  const z = Math.max(-30, [-.8, 0, .8].reduce((s, k) => s + wallZ(cx + k * w, y + 8), 0) / 3 + 3.5), F = frame([cx, y, z], turn, span(-.02, .02));
  const h = order * 9.5, n = Math.max(4, Math.round(w / 2.6));
  box(P, "rock", F, [0, h * 1.05, -5], [w + 1.5, h * 1.25, 5], mul(mix(PALE, VERDE, .4), .62));
  for (let i = 0; i < 4; i++) box(P, "rock", F, [0, -.5 - i * .9, 3 + i * .9], [w + 2 + i * .8, .46, 3.4 + i * .9], mul(PALE, .88 - i * .07));
  // Corbels: the whole front hangs on the cliff.
  for (let i = 0; i < 9; i++) { const x = (i / 4 - 1) * w; for (let k = 0; k < 5; k++) box(P, "rock", F, [x, -4.6 - k * 1.25, 4.6 - k * 1.5], [1.15 - k * .1, .66, 3.2], mul(mix(OCHRE, SLATE, .25 + k * .1), .82 - k * .05)); }
  for (let i = 0; i < n; i++) { const x = -w + .8 + (2 * w - 1.6) * i / (n - 1), whole = !broken.includes(i); column(P, F, x, 4.6, 0, whole ? h : h * span(.25, .7), whole, .5 + order * .42); if (i % 2 && i < n - 1) opening(P, F, x + (w - .8) / (n - 1), 0, .9 * order, h * .42, true, false); }
  const run = []; let from = null;
  for (let i = 0; i <= n; i++) { const ok = i < n && !broken.includes(i); if (ok && from === null) from = i; if (!ok && from !== null) { run.push([from, i - 1]); from = null; } }
  const at = i => -w + .8 + (2 * w - 1.6) * i / (n - 1);
  for (const [a, b] of run) if (b > a) { box(P, "rock", F, [(at(a) + at(b)) / 2, h + 1.7, 3.6], [(at(b) - at(a)) / 2 + 1.4, .8, 2.2], mul(PALE, .96)); box(P, "rock", F, [(at(a) + at(b)) / 2, h + 2.8, 3.8], [(at(b) - at(a)) / 2 + 1.9, .32, 2.7], mul(PALE, 1.1)); }
  const [a, b] = run.reduce((s, q) => q[1] - q[0] > s[1] - s[0] ? q : s, [0, 0]);
  if (b - a > 2) {
    const l = at(a) - 1.6, r = at(b) + 1.6, m = (l + r) / 2, up = h + 3.1, peak = up + (r - l) * .17;
    face(P, "rock", [[l, up, 5.4], [r, up, 5.4], [m, peak, 5.4]].map(F), mul(PALE, .8), [[0, 0], [3, 0], [1.5, 1]]);
    for (const [p, q] of [[[l - .6, up], [m, peak + .5]], [[m, peak + .5], [r + .6, up]]]) four(P, "rock", [[p[0], p[1], 6.2], [q[0], q[1], 6.2], [q[0], q[1], .5], [p[0], p[1], .5]].map(F), mul(PALE, 1.1)), four(P, "rock", [[p[0], p[1] - .7, 6.2], [q[0], q[1] - .7, 6.2], [q[0], q[1], 6.2], [p[0], p[1], 6.2]].map(F), PALE);
    tube(P, "rock", Array.from({ length: 17 }, (_, i) => F([m + Math.cos(i * Math.PI / 8) * 1.5 * order, up + (peak - up) * .38 + Math.sin(i * Math.PI / 8) * 1.5 * order, 5.6])), Array(17).fill(.22), 5, OCHRE);
  }
  for (let i = 0; i < n - 1; i++) if (rnd() < .8) opening(P, F, (at(i) + at(i + 1)) / 2, h * 1.55, .62 * order, 1.9 * order, i % 2 === 0, rnd() < .16);
}
/** Houses stacked on the wall, with stairs between them. */
function houses(cx, py, count, wide) {
  const P = `City_${Math.floor(py / 420)}_${Math.floor(cx / 24)}`;
  for (let i = 0; i < count; i++) {
    const x = cx + span(-wide, wide), y = (92 - py) / 10 + span(-13, 13), w = span(2.2, 4.6), h = span(3.2, 6.6), z = Math.max(-32, wallZ(x, y + h / 2) + 1.6), F = frame([x, y, z], span(-.22, .22), span(-.05, .05)), tone = pick([PALE, OCHRE, VERDE]);
    box(P, "rock", F, [0, h / 2, -3], [w, h / 2, 3], mul(tone, .74)); box(P, "rock", F, [0, h + .2, -3], [w + .5, .3, 3.4], mul(tone, .95)); box(P, "rock", F, [0, -.3, -2.4], [w + .5, .34, 3.2], mul(tone, .88)); for (const s of [-.7, 0, .7]) for (let k = 0; k < 3; k++) box(P, "rock", F, [s * w, -1 - k * .8, -1.6 - k * 1.3], [.34, .44, 1.9], mul(tone, .7 - k * .07));
    if (rnd() < .35) dome(P, "rock", F, [0, h + .4, -3], w * .75, mul(tone, .9), .9, 5, 12);
    const c = Math.max(1, Math.round(w / 1.5)); for (let k = 0; k < c; k++) opening(P, F, (k - (c - 1) / 2) * 2.2, h * .45, .5, h * .2, rnd() < .5, rnd() < .10);
    opening(P, F, 0, 0, .6, h * .24, true, false);
  }
  for (let i = 0; i < 2; i++) { const x = cx + span(-wide, wide) * .7, y = (92 - py) / 10 + span(-9, 6), z = wallZ(x, y) + 2, s = pick([-1, 1]), F = frame([x, y, z]); for (let k = 0; k < 11; k++) box(P, "rock", F, [s * k * 1.05, k * .62, 0], [.62, .36 + k * .05, 1.5], mul(PALE, .85)); }
}
/** Half of an arched bridge that once crossed the chasm. */
function bridge(x0, x1, py, rise, gap, z = -13) {
  const P = `Bridge_${py}`, y = (92 - py) / 10, n = 26, F = frame([0, 0, 0]);
  for (let i = 0; i < n; i++) { const u = (i + .5) / n; if (u > gap[0] && u < gap[1]) continue; const x = x0 + (x1 - x0) * u, top = y + rise * Math.sin(u * Math.PI), w = (x1 - x0) / n / 2 + .06, G = frame([x, top, z], 0, Math.atan(rise * Math.PI * Math.cos(u * Math.PI) / (x1 - x0)));
    box(P, "rock", G, [0, 0, 0], [w, .7, 2.3], PALE); for (const s of [-1, 1]) box(P, "rock", G, [0, 1.1, s * 2.1], [w * .9, .5, .28], mul(PALE, 1.06));
    const arch = Math.abs(((u * 4) % 1) - .5) * 2; box(P, "rock", F, [x, top - 2.2 - arch * arch * 4.6, z], [w, 1.8 + arch * arch * 4.6, 1.7], mul(OCHRE, .68)); }
}
function rubble(x, y, z, count) {
  for (let i = 0; i < count; i++) { const a = x + span(-9, 9), b = z + span(-4, 3), q = ground(a, y, b, 46); if (q === null) continue; const F = frame([a, q + .5, b], rnd() * 6, span(-.5, .5)); if (rnd() < .5) tube("Ruins", "rock", [F([-2, 0, 0]), F([0, .05, 0]), F([2, 0, 0])], [.85, .9, .82], 10, PALE, mul(PALE, .8)); else box("Ruins", "rock", F, [0, 0, 0], [span(.6, 1.6), span(.4, .9), span(.6, 1.2)], mul(PALE, .85)); }
}
function city() {
  front(452, 3620, 25, 1.25, [7, 8, 14], .03); front(386, 3930, 13, .8, [1], .22); front(519, 3900, 12, .8, [5, 6], -.2);
  houses(400, 3330, 7, 15); houses(508, 3400, 8, 18); houses(452, 4230, 9, 26); houses(436, 2900, 6, 22);
  bridge(356, 542, 3985, 7, [.40, .67]); bridge(362, 540, 5560, 5, [.22, .47], -15);
  front(446, 5290, 19, 1.05, [2, 3, 9], -.05); front(392, 5740, 15, .9, [6, 7], .15); front(507, 5720, 16, .95, [0, 5], -.15);
  houses(450, 4950, 8, 20); houses(450, 5980, 10, 32); houses(440, 6300, 5, 14);
  for (const [x, y] of [[385, 2250], [500, 2280], [372, 4150], [520, 4150], [372, 6000], [520, 6000], [375, 7600], [440, 7600], [520, 7600]]) rubble(x, (92 - y) / 10, -5, 14);
  // Columns that still stand on the edges.
  for (let i = 0, tries = 0; i < 16 && tries < 400; tries++) { const x = span(352, 548), y = (92 - span(2100, 7600)) / 10, z = -span(3.5, 9), q = ground(x, y, z, 14); if (q === null || slope([x, q, z])[1] < .6 || !room(x, q, 9)) continue; column("Ruins", frame([x, q - .6, z], 0, span(-.14, .14)), 0, 0, 0, span(4, 9), rnd() < .5); i++; }
}
/** Crystals on the ledges: the only light between the city and the bottom. */
function abyssLights() {
  let done = 0;
  for (let tries = 0; tries < 20000 && done < 80; tries++) { const x = span(346, 554), y = (92 - span(1500, 10100)) / 10, z = -span(2.6, 26), q = body(x, y, z) > 0 ? null : ground(x, y, z, 26); if (q === null || slope([x, q, z], 1.4)[1] < .22 || !room(x, q, 11)) continue; crystals([x, q - .1, z], span(1.6, 3.6), false); done++; }
  console.log("crystals", done);
}
/** The sunken lighthouse, leaning in its hall at the very bottom. */
function lighthouse() {
  const cx = 447, y = (92 - 10150) / 10 - 1, F = frame([cx, y, -8.5], .1, -.09), P = "Lighthouse", RED = ink("9c4436"), WHITE = ink("cfc9b6");
  const n = 22, h = 36, sides = 18, r = u => 5.1 - 2.0 * Math.pow(u, .8);
  for (let i = 0; i < n; i++) for (let k = 0; k < sides; k++) { const v = (i, k) => { const a = 2 * Math.PI * k / sides, u = i / n; return F([Math.cos(a) * r(u), u * h, Math.sin(a) * r(u)]); }; const band = Math.floor(i / 4.4) % 2, rot = noise(k * .7, i * .5, 9); four(P, "rock", [v(i, k), v(i, k + 1), v(i + 1, k + 1), v(i + 1, k)].reverse(), mul(mix(band ? RED : WHITE, VERDE, clamp(.25 + rot)), .78 + .2 * ((i * 7 + k * 3) % 5) / 5)); }
  for (let i = 0; i < 5; i++) { const u = .12 + i * .18, G = frame(F([Math.sin(i * 1.1 - 1.4) * r(u) * .55, u * h, Math.cos(i * 1.1 - 1.4) ** 2 * 0 + Math.sqrt(1 - (Math.sin(i * 1.1 - 1.4) * .55) ** 2) * r(u)]), Math.asin(Math.sin(i * 1.1 - 1.4) * .55), -.09); opening(P, G, 0, 0, .5, 1.3, true, false); }
  opening(P, frame(F([0, 0, 5.05]), 0, -.09), 0, 0, 1.0, 2.6, true, false);
  pole(P, "rock", F, [0, -3, 0], [0, .6, 0], 7.4, mul(SLATE, .9), STONE, 14, 6.0);
  pole(P, "rock", F, [0, h - .5, 0], [0, h + .5, 0], 3.4, WHITE, WHITE, 18, 4.7);
  for (let k = 0; k < 16; k++) { const a = 2 * Math.PI * k / 16, c = [Math.cos(a) * 4.4, h + .4, Math.sin(a) * 4.4]; pole(P, "rock", F, c, [c[0], h + 1.9, c[2]], .09, IRON, IRON, 5); }
  for (const q of [1.1, 1.9]) tube(P, "rock", Array.from({ length: 25 }, (_, i) => F([Math.cos(i * Math.PI / 12) * 4.4, h + q, Math.sin(i * Math.PI / 12) * 4.4])), Array(25).fill(.11), 5, IRON);
  // The lamp room: the lens is a part of its own, and its light is made by the game.
  pole(P, "rock", F, [0, h + .5, 0], [0, h + 1.5, 0], 2.5, RED, RED, 12);
  for (let k = 0; k < 8; k++) { const a = 2 * Math.PI * (k + .5) / 8; pole(P, "rock", F, [Math.cos(a) * 2.4, h + 1.5, Math.sin(a) * 2.4], [Math.cos(a) * 2.4, h + 5.2, Math.sin(a) * 2.4], .14, IRON, IRON, 5); }
  tube("Lens", "glow", [0, .5, 1.1, 1.8, 2.5, 3.0].map((q, i) => F([0, h + 1.7 + q, 0])), [.7, 1.25, 1.5, 1.45, 1.1, .5], 12, ink("ffe0a0"), ink("fff2cf"));
  dome(P, "rock", F, [0, h + 5.1, 0], 2.9, RED, .8, 6, 16); pole(P, "rock", F, [0, h + 7.2, 0], [0, h + 9.6, 0], .16, IRON, IRON, 5); boulder(P, F([0, h + 7.6, 0]), .45, IRON, 1);
  const l = F([0, h + 3.2, 0]); console.log("lens", l[0] * 10, 92 - l[1] * 10, l[2]);
  for (let i = 0; i < 26; i++) { const x = cx + span(-17, 17), z = -8.5 + span(-6, 6.5), q = ground(x, y + 20, z, 40); if (q !== null) boulder("Lighthouse", [x, q + .2, z], span(.5, 1.9), mix(STONE, WHITE, rnd() * .6), .7); }
}
/** Rubble that stops the way to the bottom. Every block falls on its own. */
function plug() {
  const y = (92 - PLUG[1]) / 10;
  for (let i = 0; i < 24; i++) { const at = [PLUG[0] / 10 + ((i % 6) - 2.5) * 5.6 + span(-1, 1), y + 7 - Math.floor(i / 6) * 4.6 + span(-1, 1), -1.5 - (i * 5 % 4) * 1.6]; boulder(`Plug_${i}`, at, span(3.3, 4.7), mul(mix(SLATE, mix(STONE, ink("4c4560"), .5), rnd()), .9), .85); }
}
function gardens() {
  const tops = rim.filter(r => Math.abs(r[2] - r[0]) / Math.hypot(r[2] - r[0], r[3] - r[1]) > .5);
  const REEF = ["d9795f", "e0a45c", "b87aa6", "6fb3aa", "d8c37a", "c9607a"].map(ink), COLD = ["d9d6c8", "c08a86", "8f9fc0", "b7a7c9"].map(ink);
  const GREEN = [ink("35705c"), ink("a3ad5f")];
  let grown = 0;
  for (let tries = 0; tries < 9000; tries++) {
    const r = pick(tops), z = rnd() < .30 ? span(-1.6, -.5) : -span(1.6, 22) * span(.5, 1);
    const x = r[0] / 10 + span(-2, 2), y = [30, 16, 9, 4].reduce((y, up) => y ?? ground(x, (92 - r[1]) / 10 + up, z), null);
    if (y === null || y > -14) continue;
    const deep = -y;
    if (slope([x, y, z])[1] < .5) continue;
    const near = z > -2.4, big = near ? .74 : span(.9, 1.5), at = [x, y - .12, z], dice = rnd();
    if (!room(x + z * .35, y, (near ? 3.6 : 2.5) * big * (deep > 150 ? 1.8 : 1))) continue;
    if (deep < 100 && dice < .42) { const tall = near ? span(3, 5) : span(5, 12); kelp(near ? "KelpNear" : `Kelp_${Math.floor(x / 60)}`, at, tall, near ? 9 : 12, GREEN); if (near) guard(x, y, 1, tall * .8); }
    else if (deep > 120 && dice < .10) crystals(at, span(1.2, 2.6) * big, near);
    else if (dice < .92) {
      const s = span(1.5, 3) * big;
      pick([fan, fan, sponges, table_, whips])(at, s, pick(deep < 100 ? REEF : [...COLD, ...REEF.slice(0, 3)]));
      if (near) guard(x, y, s * .55, s * .9);
    } else for (let k = 0; k < 3; k++) boulder("Scree", add(at, [span(-1.6, 1.6), .1, -.8 - span(0, 1.4)]), span(.3, .95) * big, mix(SLATE, STONE, rnd()));
    grown++;
  }
  console.log("plants", grown);
}

// --- The third islet --------------------------------------------------------
/** A whale asleep for so long that turf and trees grew on its back. Its own file,
 * about its own middle: x along the body, y = 0 at the water, z towards the eye. */
function livingIslet() {
  PARTS.clear();
  const L = 34, ease = (a, b, t) => a + (b - a) * clamp(t);
  const lerp = (table, u) => { for (let i = 1; i < table.length; i++) if (u <= table[i][0]) { const [a, b] = [table[i - 1], table[i]], t = clamp((u - a[0]) / (b[0] - a[0])), s = t * t * (3 - 2 * t); return a.slice(1).map((v, k) => v + (b[k + 1] - v) * s); } return table.at(-1).slice(1); };
  // u from the fluke to the snout: middle height, half height, half width.
  const BODY = [[-1, -5.5, .5, .5], [-.86, -5.4, 1.7, 1.2], [-.6, -4.9, 3.6, 3.0], [-.3, -4.5, 6.4, 6.6], [0, -4.5, 8.4, 9.4], [.3, -4.9, 9.2, 10.4], [.6, -5.3, 8.4, 9.6], [.85, -5.7, 5.9, 7.2], [1, -6.2, 2.2, 3.2]];
  const soil = (x, z) => { const d = Math.hypot((x - 2) / 23, z / 8.5); return 3.3 * step(1.02, .45, d + .22 * noise(x * .13, z * .16, 4)) * (1 + .7 * noise(x * .09, z * .14, 9)); };
  const ellipsoid = (p, c, r) => { const q = [0, 1, 2].map(i => (p[i] - c[i]) / r[i]), k = size(q); return (1 - k) * Math.min(...r); };
  const smooth = (a, b, k) => { const h = clamp(.5 + .5 * (a - b) / k); return b + (a - b) * h + k * h * (1 - h); };
  const flesh = (x, y, z) => {
    const u = x / L, [m, h, w] = lerp(BODY, clamp(u, -1, 1)), k = Math.hypot((y - m) / h, z / w), over = Math.max(0, Math.abs(x) - L);
    let f = (1 - k) * Math.min(h, w) - over * 2;
    // Flukes, lying flat and a little bent, and the long flippers.
    const a = Math.abs(z), fl = clamp(a / 13), fx = -33.5 - 5.5 * fl ** 1.5, chord = 4.6 * (1 - fl ** 2) + .25;
    f = smooth(f, Math.min((1.05 * (1 - fl * .8)) - Math.abs(y + 5.5 - 1.6 * fl * fl), (chord - Math.abs(x - fx - 1.2 * (1 - fl))) * .5), 1.2);
    const s = clamp((a - 7) / 14), px = 13 - 9 * s, py = -9 - 7 * s;
    if (a > 5) f = smooth(f, Math.min(.95 * (1 - .6 * s) - Math.abs(y - py) * .8, (3.1 * (1 - .55 * s) - Math.abs(x - px)) * .6, 21 - a), 1.5);
    return f;
  };
  shape = (x, y, z) => {
    let f = flesh(x, y, z); const u = x / L;
    // Pleats of the throat, the line of the mouth and the brow above the eye.
    if (u > -.1 && y < -6.5) f -= .38 * step(-.1, .15, u) * step(-6.5, -8.5, y) * (.5 + .5 * Math.cos(Math.atan2(z, -(y + 5)) * 34));
    const lipY = -6.6 - 2.1 * Math.sin(clamp((u - .42) / .58) * Math.PI) * .9 + .9 * clamp((u - .8) / .2);
    if (u > .40) f -= .75 * step(.42, .24, Math.abs(y - lipY)) * step(.40, .46, u);
    f += .9 * step(3.4, 1.2, Math.hypot(x - 16.5, (y + 4.6) * 1.5)) - 1.25 * step(1.9, .9, Math.hypot(x - 16.6, (y + 5.5) * 1.25));
    f += .28 * noise(x * .22, y * .3, z * .22) + .13 * noise(x * .8, y * .9, z * .8);
    // The soil on the back with broken slabs of old reef in it.
    const top = soil(x, z); if (y > 0 && top > .1) { const [m, h, w] = lerp(BODY, clamp(u, -1, 1)), crown = m + h * Math.sqrt(Math.max(0, 1 - (z / w) ** 2)); f = Math.max(f, crown + top - y + .5 * noise(x * .3, y * .4, z * .3) + .25 * noise(x * .8, y, z * .8)); }
    return f * 3;
  };
  hide = (p, n) => {
    const [x, y, z] = p, wave = noise(x * .2, y * .2, z * .2), fine = noise(x * .7, y * .7, z * .7), top = soil(x, z), [m, h, w] = lerp(BODY, clamp(x / L, -1, 1)), crown = m + h * Math.sqrt(Math.max(0, 1 - (z / w) ** 2));
    let c = mix(ink("39464d"), ink("5b6a6d"), .5 + .5 * wave); c = mix(c, ink("9fa69c"), step(-8, -12, y + 1.4 * wave) * .8);
    c = mix(c, ink("b9b49c"), step(.34, .6, fine) * step(.1, .45, noise(x * .12, y * .12, z * .12 + 5)) * .8);
    c = mix(c, ink("5d7350"), step(-4, -.5, y + wave) * .55);
    const up = n[1]; let g = mix(CLIFF, LIGHT, .5 + .7 * fine); g = mix(g, mix(TURF, DRY, .5 + .9 * wave), step(.45, .75, up + .2 * fine)); g = mix(g, BEACH, step(1.7, .7, y) * step(.4, .8, up)); g = mix(g, WET, step(.9, .3, y) * .5);
    c = mix(c, g, step(crown - .1, crown + .35, y) * step(.1, .5, top) * step(-.4, .5, y));
    return mul(c, .55 + .55 * (clamp(-body(...add(p, n, 1.6)) / 4.8) * .6 + clamp(-body(...add(p, n, .6)) / 1.8) * .4));
  };
  growRock({ C: .5, X0: -43, Y0: -19, NX: 158, NY: 62, NZ: 92, level: 45.5, border: false, free: true, keep: () => true });
  // Turf, bushes and trees of the other islets, so that nobody suspects it.
  const over = (x, z) => { for (let y = 12; y > 1; y -= .1) if (body(x, y, z) > 0) return y; return null; };
  for (let i = 0; i < 420; i++) { const x = span(-20, 24), z = span(-8, 8), y = over(x, z); if (y === null || y < 1.4 || slope([x, y, z], .4)[1] < .6 || soil(x, z) < .7) continue; const tone = mix(ink("5f8040"), ink("c2b566"), rnd()), tall = span(.35, .85); for (let k = 0; k < 7; k++) { const b = rnd() * 7, p = [x + Math.cos(b) * .28, y - .08, z + Math.sin(b) * .28], w = [.055 * Math.cos(b), 0, .055], tip = add(p, [span(.1, .5) * tall, tall * span(.7, 1.1), span(-.2, .2)]); face("Turf", "grass", [add(p, w, -1), add(p, w), tip], [mul(tone, .55), mul(tone, .55), mul(tone, 1.15)], [[0, 0], [.1, 0], [.05, 1]], [[0, 1, .3], [0, 1, .3], [0, 1, .3]]); } }
  for (const [x, z] of [[-6, 1], [3, -3], [8, 2], [14, -1]]) { const y = over(x, z); if (y === null) continue; const tall = span(2.6, 4), lean = span(.5, .95); tube("Trees", "islet", [0, .3, .6, 1].map(t => [x + lean * tall * t * t, y - .25 + tall * t, z + .12 * Math.sin(t * 5)]), [.24, .18, .13, .06], 6, ink("5c4636"), ink("7a624c")); for (const [t, wide] of [[.62, .9], [.82, 1.2], [1.02, .85]]) for (let k = 0; k < 4; k++) boulder("Trees", add([x + lean * tall * t * t + wide * .45, y + tall * t - .1, z], [span(-.7, .9) * wide, span(-.1, .16), span(-.5, .5) * wide]), wide * span(.42, .66), mix(ink("3f6139"), ink("7d934a"), rnd()), .36, "islet"); }
  for (let i = 0; i < 26; i++) { const x = span(-18, 22), z = span(-7, 8), y = over(x, z); if (y !== null) boulder("Trees", [x, y + .05, z], span(.25, .8), mix(CLIFF, LIGHT, rnd()), .7, "islet"); }
  // The eye: the ball and the lid which has been shut all this time.
  const E = frame([16.6, -5.5, 8.7]), ball = (part, r, tone, pupil) => { const rows = 10, sides = 16, v = (i, k) => { const a = Math.PI / 2 * i / rows, b = 2 * Math.PI * k / sides; return [Math.sin(a) * Math.cos(b) * r * 1.15, Math.sin(a) * Math.sin(b) * r, Math.cos(a) * r * .7]; }; for (let i = 0; i < rows; i++) for (let k = 0; k < sides; k++) { const q = [v(i, k), v(i, k + 1), v(i + 1, k + 1), v(i + 1, k)]; four(part, pupil ? "glow" : "rock", q, pupil ? (i < 3 ? mul(DARK, .12) : mix(ink("e0a848"), ink("5a3a1c"), (i - 3) / 6)) : mul(tone, .8 + .3 * i / rows), null, q.map(p => unit([p[0], p[1], p[2] * 2]))); } };
  ball("Eye", 1.25, null, true); ball("Lid", 1.42, ink("46545a"), false);
  write("art/models/living_islet.glb", "LivingIslet");
  shape = hide = null;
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
/** Small things strewn over the whole sea are cut into tiles, so that only what
 *  is near the camera is drawn. The triangles themselves stay the same. */
const STREWN = ["Coral", "Gems", "Scree", "Trees", "Turf", "Blocks", "Ruins", "KelpNear"], TILE = [56, 44];
function tile() {
  for (const [key, s] of [...PARTS]) {
    const [part, material] = key.split("|");
    if (!STREWN.includes(part)) continue;
    PARTS.delete(key);
    for (let i = 0; i < s.p.length; i += 3) {
      const at = [0, 1].map(a => Math.floor((s.p[i][a] + s.p[i + 1][a] + s.p[i + 2][a]) / 3 / TILE[a])), name = `${part}_${at[0]}_${at[1]}|${material}`;
      if (!PARTS.has(name)) PARTS.set(name, { p: [], c: [], n: [], uv: [] });
      const d = PARTS.get(name); for (const f of ["p", "c", "n", "uv"]) for (let k = 0; k < 3; k++) d[f].push(s[f][i + k]);
    }
  }
}

function write(OUT, name) {
  const TEX = { rock: "rock", leaf: "ground", glow: "rock", islet: "rock", grass: "ground" }, names = Object.keys(TEX), chunks = [];
  let length = 0, total = 0;
  const J = { asset: { version: "2.0", generator: "islets_terrain.mjs" }, scene: 0, scenes: [{ name, nodes: [0] }], nodes: [{ name, children: [] }], meshes: [],
    materials: names.map((name, i) => ({ name, doubleSided: name === "leaf" || name === "grass", pbrMetallicRoughness: { metallicFactor: 0, roughnessFactor: .92, baseColorTexture: { index: i } } })),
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
  J.buffers = [{ byteLength: length }];
  let text = Buffer.from(JSON.stringify(J)); text = Buffer.concat([text, Buffer.alloc(-text.length & 3, 32)]);
  const head = Buffer.alloc(20), mid = Buffer.alloc(8);
  head.write("glTF"); head.writeUInt32LE(2, 4); head.writeUInt32LE(28 + text.length + length, 8); head.writeUInt32LE(text.length, 12); head.write("JSON", 16);
  mid.writeUInt32LE(length, 0); mid.write("BIN\0", 4);
  fs.writeFileSync(OUT, Buffer.concat([head, text, mid, ...chunks]));
  console.log("triangles", total, "meshes", J.meshes.length, "MB", (fs.statSync(OUT).size / 1e6).toFixed(1), "footprints", FOOT.length);
}

farRanges();
gardens();
city();
abyssLights();
lighthouse();
plug();
greens();
{
  const boxes = ISLETS.map(([x, z, r, h]) => {
    const fine = z < -100 ? 1.3 : r < 5 ? .42 : .62, wide = r * (z < -100 ? 1.5 : 2.1) + 3;
    return { C: fine, X0: x - wide, Y0: SEA - 10, NX: Math.ceil(2 * wide / fine), NY: Math.ceil((h * 1.45 + 13.3) / fine), NZ: Math.ceil(2 * wide / 1.2 / fine), level: (z + wide / 1.2) / fine - .5, border: false, dryland: true, keep: p => p[1] > SEA - 10 + fine && ISLETS.reduce((a, b) => Math.hypot(p[0] - a[0], p[2] - a[1]) / a[2] <= Math.hypot(p[0] - b[0], p[2] - b[1]) / b[2] ? a : b)[0] === x };
  });
  growRock({ C, X0, Y0, NX, NY, NZ, level: 2, border: true, keep: p => p[1] < SEA - 4.4 });
  for (const box of boxes) growRock(box);
}
tile();
write(OUT, "Islets");
livingIslet();
const put = (name, value) => { const line = new RegExp(`^${name} = [^\\n]*$`, "m"), text = `${name} = ${value}`; profile = line.test(profile) ? profile.replace(line, () => text) : profile.replace(/^(right_cliff = [^\n]*)$/m, m => `${m}\n${text}`); };
put("glow_sites", `PackedVector4Array(${GLOW.flat().map(Math.round).join(", ")})`);
put("decor_footprints", `PackedVector4Array(${FOOT.flat().join(", ")})`);
put("left_cliff", `PackedVector2Array(${[[0, 92], [0, 1990], ...LEFT, [LEFT.at(-1)[0], H]].flat().join(", ")})`);
put("right_cliff", `PackedVector2Array(${[[W - 1, 92], [W - 1, 1990], ...RIGHT, [RIGHT.at(-1)[0], H]].flat().join(", ")})`);
put('"розмір_океану"', `Vector2i(${W}, ${H})`);
put('"профіль_дна"', `PackedVector2Array(${BED.flat().join(", ")})`);
fs.writeFileSync(PROFILE, profile);
