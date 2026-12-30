// Hunters of the open sea, sculpted as height fields and lit like real bodies.
// Usage: node tools/open_sea_fish.mjs -> art/scene/open-sea-hunters.png
// Rows: barracuda, swordfish, tiger shark, hammerhead, viperfish. Columns of
// 96x48 texels at 4x: body, lower jaw, pectoral fin. Fish face right, spine at
// y=24. Hinge, eye, mouth and tail are repeated in scripts/line_hunter.gd.
import { writeFileSync } from 'fs';
import { deflateSync } from 'zlib';
import { dirname, join } from 'path';
import { fileURLToPath } from 'url';
const { sqrt, abs, min, max, sin, cos, hypot, exp, PI, atan2, floor, pow } = Math;
const OUT = join(dirname(fileURLToPath(import.meta.url)), '..', 'art', 'scene', 'open-sea-hunters.png');
const W = 96, H = 48, S = 4, AA = 3;
const clamp = (x, a = 0, b = 1) => min(b, max(a, x)), mix = (a, b, t) => a + (b - a) * t;
const step = (a, b, x) => { const t = clamp((x - a) / (b - a)); return t * t * (3 - 2 * t); };
const hash = (x, y) => { const s = sin(x * 127.1 + y * 311.7) * 43758.5453; return s - floor(s); };
const noise = (x, y) => { const i = floor(x), j = floor(y); let u = x - i, v = y - j; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); return mix(mix(hash(i, j), hash(i + 1, j), u), mix(hash(i, j + 1), hash(i + 1, j + 1), u), v); };
const fbm = (x, y) => noise(x, y) * .55 + noise(x * 2.1 + 7, y * 2.1) * .28 + noise(x * 4.3, y * 4.3 + 3) * .17;
const rgb = c => [0, 2, 4].map(i => pow(parseInt(c.slice(i, i + 2), 16) / 255, 2.2));
const blend = (a, b, t) => a.map((v, i) => mix(v, b[i], clamp(t)));
// Smooth curve through knots.
function curve(k, x) {
  const n = k.length; if (x <= k[0][0]) return k[0][1]; if (x >= k[n - 1][0]) return k[n - 1][1];
  let i = 0; while (k[i + 1][0] < x) i++;
  const s = j => { if (j === 0 || j === n - 1) return j ? (k[j][1] - k[j - 1][1]) / (k[j][0] - k[j - 1][0]) : (k[1][1] - k[0][1]) / (k[1][0] - k[0][0]); const a = (k[j][1] - k[j - 1][1]) / (k[j][0] - k[j - 1][0]), b = (k[j + 1][1] - k[j][1]) / (k[j + 1][0] - k[j][0]); return a * b <= 0 ? 0 : 2 * a * b / (a + b); };
  const h = k[i + 1][0] - k[i][0], t = (x - k[i][0]) / h, t2 = t * t, t3 = t2 * t;
  return (2 * t3 - 3 * t2 + 1) * k[i][1] + (t3 - 2 * t2 + t) * h * s(i) + (3 * t2 - 2 * t3) * k[i + 1][1] + (t3 - t2) * h * s(i + 1);
}
// Signed distance to a closed outline smoothed through its corners.
function rounded(poly) {
  const out = [], n = poly.length;
  for (let i = 0; i < n; i++) { const p = [poly[(i + n - 1) % n], poly[i], poly[(i + 1) % n], poly[(i + 2) % n]]; const sharp = poly[i][2], next = poly[(i + 1) % n][2];
    for (let j = 0; j < 8; j++) { const t = j / 8, a = sharp ? p[1] : p[0], d = next ? p[2] : p[3]; const f = q => .5 * (2 * p[1][q] + (p[2][q] - a[q]) * t + (2 * a[q] - 5 * p[1][q] + 4 * p[2][q] - d[q]) * t * t + (3 * p[1][q] - a[q] - 3 * p[2][q] + d[q]) * t * t * t); out.push([f(0), f(1)]); } }
  return out;
}
function outside(poly, x, y) {
  let d = 1e9, hit = false;
  for (let i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    const [ax, ay] = poly[j], [bx, by] = poly[i], ex = bx - ax, ey = by - ay, t = clamp(((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey + 1e-9));
    d = min(d, hypot(x - ax - ex * t, y - ay - ey * t));
    if ((ay > y) !== (by > y) && x < ex * (y - ay) / (ey) + ax) hit = !hit;
  }
  return hit ? -d : d;
}
// --- Parts: height(x,y) -> z or null; ink(x,y,z) -> {c, gloss, glow} -----------
const trunk = s => ({
  z(x, y) { const a = curve(s.top, x), b = curve(s.bottom, x); if (x < s.top[0][0] || x > s.top.at(-1)[0] || y < a || y > b) return null; const v = (y - (a + b) / 2) / ((b - a) / 2 + 1e-6); return curve(s.thick, x) * pow(max(0, 1 - v * v), .55); },
  v(x, y) { const a = curve(s.top, x), b = curve(s.bottom, x); return (y - a) / max(.5, b - a); },
});
function fin(points, root, ink, o = {}) {
  const line = rounded(points), reach = o.reach || 20, lift = o.lift || 0;
  const bx = [min(...line.map(p => p[0])), max(...line.map(p => p[0])), min(...line.map(p => p[1])), max(...line.map(p => p[1]))];
  return { z(x, y) { if (x < bx[0] || x > bx[1] || y < bx[2] || y > bx[3]) return null; const d = outside(line, x, y); if (d > 0) return null; const r = hypot(x - root[0], y - root[1]), a = atan2(y - root[1], x - root[0]); return lift + min(1.1, -d * .9) + (o.rays === 0 ? 0 : .32 * pow(abs(sin(a * (o.rays || 11))), 3) * step(2, 7, r)) - r * (o.bend || .02); },
    ink(x, y) { const r = hypot(x - root[0], y - root[1]), a = atan2(y - root[1], x - root[0]), d = -outside(line, x, y); let c = blend(ink[0], ink[1], r / reach + .25 * noise(x * .7, y * .7)); if (o.rays !== 0) c = blend(c, ink[2] || ink[0], .5 * pow(abs(sin(a * (o.rays || 11))), 4)); return { c: blend(c, ink[3] || ink[1], step(1.0, .2, d) * .7), gloss: .25 }; } };
}
const tooth = (x, y, len, lean, wide = .9, up = 1) => ({
  z(px, py) { const t = (py - y) * up / len; if (t < 0 || t > 1) return null; const mid = x + lean * t * t, w = wide * pow(1 - t, .75); return abs(px - mid) > w ? null : 2.6 * sqrt(1 - pow((px - mid) / (w + .001), 2)) + 5; },
  ink() { return { c: [.86, .83, .70], gloss: .7 }; }, bare: true });
const eyeball = (x, y, r, iris, pupil = .5, glow = 0) => ({
  z(px, py) { const d = hypot(px - x, py - y); return d > r ? null : 7 + sqrt(r * r - d * d) * .8; },
  ink(px, py) { const d = hypot(px - x, py - y) / r; let c = d < pupil ? [.004, .005, .008] : blend(iris, iris.map(v => v * .25), step(pupil, .95, d)); if (hypot(px - x + r * .28, py - y + r * .34) < r * .24) c = [2, 2, 2]; return { c: d > .88 ? [.01, .015, .02] : c, gloss: .9, glow: d < .88 && d > pupil ? glow : 0 }; }, bare: true });
const lobe = (x, y, rx, ry, z, ink) => ({ z(px, py) { const d = hypot((px - x) / rx, (py - y) / ry); return d > 1 ? null : z + 3.5 * sqrt(1 - d * d); }, ink });
const lamp = (x, y, r, c) => ({ z(px, py) { return hypot(px - x, py - y) > r ? null : 9; }, ink(px, py) { const d = hypot(px - x, py - y) / r; return { c: blend([1.6, 2, 1.8], c, d), gloss: 0, glow: 1 }; }, bare: true });

function render(parts, ox, oy, img, tw) {
  const key = [-.18, -.80, .57], fill = [.35, .55, .75];
  const sample = (x, y) => {
    let best = null, z = -1e9; for (const p of parts) { const h = p.z(x, y); if (h !== null && h > z) { z = h; best = p; } }
    if (!best) return null;
    const e = .22, at = (a, b) => { const h = best.z(a, b); return h === null ? z - .5 : h; };
    let nx = (at(x - e, y) - at(x + e, y)) / (2 * e), ny = (at(x, y - e) - at(x, y + e)) / (2 * e);
    const k = best.bump; if (k) { const b = (a, c) => k(a, c); nx += (b(x - e, y) - b(x + e, y)) / (2 * e); ny += (b(x, y - e) - b(x, y + e)) / (2 * e); }
    const l = hypot(nx, ny, 1), n = [nx / l, ny / l, 1 / l], m = best.ink(x, y, z);
    // Parts that stand higher nearby press a soft shadow into this one.
    let ao = 1; if (!best.bare) for (const [a, b] of [[0, -1.2], [1.1, -.4], [-1.1, -.4], [0, 1.1]]) { let o = -1e9; for (const p of parts) { if (p === best) continue; const h = p.z(x + a, y + b); if (h !== null) o = max(o, h); } if (o > z) ao -= .11 * min(1, (o - z) / 2); }
    const d = max(0, n[0] * key[0] + n[1] * key[1] + n[2] * key[2]), f = max(0, n[0] * fill[0] + n[1] * fill[1] + n[2] * fill[2]);
    const half = [key[0], key[1], key[2] + 1], hl = hypot(...half), sp = pow(max(0, (n[0] * half[0] + n[1] * half[1] + n[2] * half[2]) / hl), 26) * m.gloss, rim = pow(1 - n[2], 3) * .22;
    const g = m.glow || 0;
    return m.c.map((v, i) => v * mix(ao * (.26 + 1.12 * d + .20 * f * [.6, .95, 1.1][i]), 1.25, g) + sp * [.75, .85, .8][i] + rim * [.25, .5, .6][i] * (1 - g));
  };
  for (let j = 0; j < H * S; j++) for (let i = 0; i < W * S; i++) {
    let c = [0, 0, 0], n = 0;
    for (let a = 0; a < AA; a++) for (let b = 0; b < AA; b++) { const q = sample((i + (a + .5) / AA) / S, (j + (b + .5) / AA) / S); if (q) { n++; for (let k = 0; k < 3; k++) c[k] += q[k]; } }
    if (!n) continue;
    const o = ((oy + j) * tw + ox + i) * 4; for (let k = 0; k < 3; k++) img[o + k] = 255 * pow(clamp(c[k] / n), 1 / 2.2); img[o + 3] = 255 * n / (AA * AA);
  }
}
// Splits a trunk along the lip: everything under it past the hinge is the jaw.
function split(s, t) {
  const under = (x, y) => x >= s.hinge[0] - 2.2 && y > curve(s.lip, x) + (x < s.hinge[0] ? (s.hinge[0] - x) * -.4 : 0);
  const cheek = (x, y) => hypot(x - s.hinge[0], y - s.hinge[1]) < 2.4;
  const ink = (x, y, z) => s.skin(x, y, t.v(x, y), z);
  return { body: { z: (x, y) => under(x, y) && !cheek(x, y) ? null : t.z(x, y), ink, bump: s.bump }, jaw: { z: (x, y) => under(x, y) || (cheek(x, y) && y > s.hinge[1] - 1) ? t.z(x, y) : null, ink, bump: s.bump } };
}
const scales = (f, a) => (x, y) => { const r = floor(y * f), q = x * f * .8 + (r % 2) * .5; return a * (abs(q - floor(q) - .5) + abs(y * f - r - .5)); };

const fish = [];
{ // Barracuda: a silver spear with a jutting jaw.
  const s = { top: [[14, 22.6], [24, 21.2], [40, 18.6], [56, 17.9], [68, 19.0], [80, 21.2], [90, 23.6]], bottom: [[14, 25.6], [24, 27.0], [40, 29.6], [56, 30.4], [68, 29.8], [80, 28.4], [88, 26.8], [90, 25.4]], thick: [[14, 1], [30, 4], [55, 5.6], [72, 4.8], [90, 1.4]], hinge: [68, 26.4], lip: [[60, 26.6], [74, 25.8], [90, 24.8]], bump: scales(.95, .16) };
  const back = rgb('243f4c'), side = rgb('8fb0b4'), belly = rgb('e4ebe2'), bar = rgb('1c3440');
  s.skin = (x, y, v) => { let c = blend(back, side, step(.10, .40, v)); c = blend(c, belly, step(.58, .85, v)); if (x < 64) c = blend(c, bar, .75 * step(.55, .9, sin((x + abs(y - 23) * .5) * .92)) * step(.66, .42, v)); const sx = floor(x / 3.4), sy = floor(y / 3); if (hash(sx, sy) > .80 && v > .5 && x < 62) c = blend(c, bar, .6 * step(1.15, .7, hypot(x - sx * 3.4 - 1.7, (y - sy * 3 - 1.5) * 1.2))); c = blend(c, rgb('b7a24e'), .25 * exp(-pow((v - .52) * 8, 2))); return { c, gloss: .75 }; };
  const p = split(s, trunk(s)), web = [rgb('37515a'), rgb('6d8a86'), rgb('22363e'), rgb('16262c')];
  const teeth = [[88, 3.6], [84.5, 2.6], [81.5, 4.2], [78, 2.4], [75, 3.2], [72, 2]].map(([x, l]) => tooth(x, curve(s.lip, x) - .5, l, -.5, .7));
  const low = [[86.5, 3.4], [83, 2.4], [79.8, 3], [76.5, 2.2]].map(([x, l]) => tooth(x, curve(s.lip, x) + .6, l, -.4, .7, -1));
  fish.push({ body: [fin([[17, 23], [10, 15], [2, 7, 1], [6, 19], [8.5, 24], [6, 29], [2, 41, 1], [10, 33], [17, 25.2]], [18, 24], web), fin([[33, 20.4], [28, 11.5, 1], [31, 14], [39, 19.6]], [37, 20], web), fin([[51, 18.6], [47, 10, 1], [51, 13], [57, 18.8]], [56, 19], web), fin([[32, 28], [27, 37, 1], [31, 34], [38, 29]], [36, 28], web), fin([[52, 30], [48, 36, 1], [52, 34.5], [57, 30]], [56, 30], web), p.body, ...teeth, eyeball(71.5, 22.2, 2.5, rgb('ffd35c'), .5)], jaw: [p.jaw, ...low], pec: [fin([[48, 23.6], [40, 24.5], [33, 30, 1], [40, 31], [48, 26.6]], [48, 25], web)] });
}
{ // Swordfish: bronze-blue back, sickle fins and a flat steel bill.
  const s = { top: [[12, 22.8], [20, 21.4], [34, 17.0], [48, 14.6], [58, 15.6], [66, 19.0], [72, 21.6], [82, 22.9], [95, 23.9]], bottom: [[12, 25.2], [20, 26.6], [34, 31.0], [48, 33.6], [58, 32.4], [66, 29.4], [71, 26.6], [82, 25.2], [95, 24.3]], thick: [[12, 1], [30, 5], [50, 8], [64, 6], [72, 2.2], [95, .7]], hinge: [63, 28], lip: [[56, 28.2], [66, 27.0], [72, 25.8], [95, 24.4]] };
  const back = rgb('1b2f52'), mid = rgb('4a6480'), bronze = rgb('9a7a4c'), belly = rgb('dcdccd');
  s.bump = (x, y) => .25 * fbm(x * .5, y * 1.4);
  s.skin = (x, y, v) => { let c = blend(back, mid, step(.14, .42, v)); c = blend(c, bronze, .75 * exp(-pow((v - .52) * 6, 2))); c = blend(c, belly, step(.62, .86, v)); c = blend(c, back, .35 * step(.6, .8, noise(x * .3, y * .12)) * step(.6, .2, v)); if (x > 70) c = blend(c, rgb('5d6672'), step(70, 78, x) * .85); if (abs(x - 57 + pow(abs(y - 24), 2) * .035) < .5 && v > .16 && v < .9) c = c.map(q => q * .3); return { c, gloss: .85 }; };
  const p = split(s, trunk(s)), web = [rgb('1e3154'), rgb('4c668a'), rgb('14233e'), rgb('0c1629')];
  // The bill stays with the skull; only the short lower jaw opens.
  const jaw = { ...p.jaw, z: (x, y) => x > 72.5 ? null : p.jaw.z(x, y) }, body = { ...p.body, z: (x, y) => { const h = trunk(s).z(x, y); return x > 72.5 ? h : p.body.z(x, y); } };
  fish.push({ body: [fin([[16, 23.4], [9, 14], [1.5, 1.5, 1], [4.5, 15], [8, 24], [4.5, 33], [1.5, 46.5, 1], [9, 34], [16, 24.8]], [17, 24], web, { rays: 0 }), fin([[60, 17.5], [55, 9], [46, 1.2, 1], [47, 8], [43, 14], [42, 17.5]], [56, 17], web, { rays: 9 }), fin([[25, 20.6], [20, 16.4, 1], [22, 19], [21, 22]], [26, 21], web, { rays: 0 }), fin([[34, 30], [27, 40, 1], [29, 34], [26, 28.4]], [33, 30], web, { rays: 0 }), body, eyeball(61.5, 22.2, 2.9, rgb('7fb4d8'), .58)], jaw: [jaw], pec: [fin([[46, 27.6], [38, 33], [28, 40.5, 1], [35, 38.5], [44, 32.5], [49, 29.4]], [48, 28], web, { rays: 0 })].map(p => p) });
}
const gills = (x0, n, gap, a, b) => (x, y, v) => { if (v < a || v > b) return 0; for (let i = 0; i < n; i++) { const g = x0 + i * gap - pow(abs(y - 24), 2) * .02; if (abs(x - g) < .42) return 1; } return 0; };
{ // Tiger shark: heavy blunt head, faded bars, a saw of teeth.
  const s = { top: [[10, 21.6], [20, 20.6], [34, 17.2], [48, 14.6], [62, 14.6], [74, 16.4], [83, 19.0], [88, 22.4]], bottom: [[10, 24.6], [20, 26.2], [34, 30.6], [48, 33.8], [62, 34.4], [74, 32.8], [82, 30.2], [86, 27.6], [88, 24.8]], thick: [[10, 1], [28, 5], [50, 9.5], [68, 9], [82, 5.5], [88, 2]], hinge: [66, 28.6], lip: [[58, 29], [68, 27.8], [78, 27.0], [88, 25.8]] };
  const back = rgb('3b4c4d'), side = rgb('70817b'), belly = rgb('e6e4d6'), bar = rgb('26373b'), g = gills(52, 5, 2.3, .28, .72);
  s.bump = (x, y) => .22 * fbm(x * 1.6, y * 1.6);
  s.skin = (x, y, v) => { let c = blend(back, side, step(.12, .52, v)); const w = sin((x + 2.2 * noise(x * .2, y * .3)) * .98 + abs(v - .1) * 2); if (x < 66) c = blend(c, bar, .72 * step(.35, .8, w) * step(.62, .30, v)); c = blend(c, belly, step(.60, .70, v + .05 * sin(x * .5))); c = blend(c, belly, .16 * step(.62, .8, noise(x * .9, y * .9))); c = c.map(q => q * (1 - .65 * g(x, y, v))); if (x > 82 && v < .5 && hypot(x - 84.5, y - 22.6) < .7) c = [.01, .01, .01]; return { c, gloss: .4 }; };
  const p = split(s, trunk(s)), web = [rgb('4a5c5c'), rgb('6a7c78'), rgb('38484a'), rgb('2a393c')], o = { rays: 0 };
  const teeth = []; for (let i = 0; i < 9; i++) teeth.push(tooth(84.5 - i * 1.9, curve(s.lip, 84.5 - i * 1.9) - .5, 2.6 - (i % 2) * .6, -.7, .95));
  const low = []; for (let i = 0; i < 7; i++) low.push(tooth(82.6 - i * 1.9, curve(s.lip, 82.6 - i * 1.9) + .8, 2.1 - (i % 2) * .4, -.5, .85, -1));
  fish.push({ body: [fin([[14, 21.4], [8, 12], [1, 1.5, 1], [3.5, 13], [6.5, 22], [4, 29], [3, 35, 1], [9, 29], [14, 25]], [15, 23], web, o), fin([[57, 16], [51, 7], [44, 2.5, 1], [44.5, 9], [41.5, 17]], [52, 16], web, o), fin([[27, 19.8], [21, 15, 1], [22, 18], [21, 21]], [26, 20], web, o), fin([[30, 29], [23, 36, 1], [24, 31.5], [23, 27.4]], [29, 29], web, o), p.body, ...teeth, eyeball(75.5, 21.4, 2.0, rgb('c9c9a4'), .42)], jaw: [p.jaw, ...low], pec: [fin([[46, 28.4], [38, 35], [29, 44, 1], [37, 41.5], [46, 36], [50, 31]], [48, 29], web, o)] });
}
{ // Hammerhead: the wide head seen a little from above, eyes at its very ends.
  const s = { top: [[10, 22.0], [20, 21.0], [34, 18.0], [48, 15.8], [60, 16.2], [72, 19.2], [82, 21.6], [86, 23.0]], bottom: [[10, 24.8], [20, 26.2], [34, 30.0], [48, 32.4], [60, 32.2], [72, 29.8], [80, 27.8], [86, 25.6]], thick: [[10, 1], [28, 4.6], [50, 8], [66, 6.4], [80, 3.4], [86, 1.6]], hinge: [66, 28.2], lip: [[58, 28.4], [68, 27.6], [78, 26.6], [86, 25.2]] };
  const back = rgb('4d5a5c'), side = rgb('8d9489'), belly = rgb('ece7d8'), g = gills(53, 5, 2.1, .30, .74);
  s.bump = (x, y) => .2 * fbm(x * 1.7, y * 1.7);
  s.skin = (x, y, v) => { let c = blend(back, side, step(.10, .55, v)); c = blend(c, rgb('9c8662'), .22 * noise(x * .15, y * .2)); c = blend(c, belly, step(.58, .72, v)); c = c.map(q => q * (1 - .6 * g(x, y, v))); return { c, gloss: .45 }; };
  const p = split(s, trunk(s)), web = [rgb('566365'), rgb('7c867f'), rgb('404c4f'), rgb('303c40')], o = { rays: 0 };
  const near = (x, y) => { const v = (y - 20) / 11; let c = blend(back, side, step(-.1, .6, v)); return { c: blend(c, belly, step(.72, .95, v)), gloss: .5 }; };
  const far = (x, y) => ({ c: blend(back, side, .15).map(q => q * .55), gloss: .2 });
  // A flat wing coming towards the viewer: narrow at the neck, square at its end.
  const bar = { z(x, y) { const w = (y - 14) / 18.4; if (w < 0 || w > 1) return null; const mid = 82.6 + 4.2 * pow(w, .8), half = mix(2.6, 4.5, step(0, .8, w)) * pow(1 - pow(w, 9), .5) * step(-.02, .12, w), u = (x - mid) / (half + .01); return abs(u) > 1 ? null : 4 + 5.5 * w + 1.9 * pow(1 - pow(abs(u), 2.6), .5); }, ink: near };
  const teeth = []; for (let i = 0; i < 5; i++) teeth.push(tooth(78 - i * 2, curve(s.lip, 78 - i * 2) - .4, 2.0, -.6, .8));
  const low = []; for (let i = 0; i < 5; i++) low.push(tooth(77 - i * 2, curve(s.lip, 77 - i * 2) + .7, 1.8, -.5, .75, -1));
  fish.push({ body: [fin([[14, 22], [8, 12], [1, 1.5, 1], [3.5, 13], [6.5, 22], [4, 28], [3, 34, 1], [9, 28.6], [14, 25]], [15, 23], web, o), fin([[59, 17], [54, 7], [49, .5, 1], [48, 8], [44, 17.6]], [55, 17], web, o), fin([[27, 20.4], [21, 16, 1], [22, 19], [21, 21.4]], [26, 20], web, o), fin([[30, 28.4], [23, 35, 1], [24, 31], [23, 27]], [29, 28], web, o), lobe(85.4, 14.6, 3.0, 4.4, -4, far), p.body, ...teeth, bar, { ...eyeball(86.6, 29.6, 1.9, rgb('e8c65a'), .42), z(px, py) { const d = hypot(px - 86.6, py - 29.6); return d > 1.9 ? null : 13 + sqrt(3.61 - d * d); } }], jaw: [p.jaw, ...low], pec: [fin([[47, 27.6], [40, 33.5], [32, 41.5, 1], [39, 39.4], [47, 34.4], [51, 30]], [49, 28], web, o)] });
}
{ // Viperfish: black glass, needle fangs, rows of cold lights and a lure.
  const s = { top: [[12, 22.4], [24, 21.0], [40, 18.4], [54, 16.4], [64, 15.0], [72, 15.4], [79, 18.0], [83, 21.8]], bottom: [[12, 25.0], [24, 26.6], [40, 29.4], [54, 31.4], [64, 34.0], [72, 35.0], [79, 33.0], [83, 29.0]], thick: [[12, 1], [30, 3.6], [54, 6.4], [68, 7.4], [83, 2.6]], hinge: [60, 28.6], lip: [[52, 29], [62, 27.4], [72, 26.0], [83, 25.0]], bump: scales(.55, .5) };
  const back = rgb('17141f'), side = rgb('3c3554'), sheen = rgb('5d7f92');
  s.skin = (x, y, v) => { let c = blend(back, side, step(.08, .5, v)); c = blend(c, sheen, .55 * step(.5, .85, noise(x * .35, y * .5)) * step(.15, .5, v)); c = blend(c, rgb('221c2c'), step(.7, .95, v)); if (abs(x - 56 + pow(abs(y - 24), 2) * .04) < .55 && v > .15 && v < .9) c = c.map(q => q * .25); return { c, gloss: 1.0 }; };
  const p = split(s, trunk(s)), web = [rgb('3a3350'), rgb('7a6a92'), rgb('1c1828'), rgb('110e19')], ice = [.25, .95, .8];
  const dots = []; for (let i = 0; i < 12; i++) { const x = 18 + i * 3.6; dots.push(lamp(x, curve(s.bottom, x) - 1.6 - .02 * i, .55 + i * .02, ice)); if (i % 2) dots.push(lamp(x, 24.4 + .04 * i, .42, ice)); }
  const teeth = [[82, 8.5, -1.2], [78.4, 5.5, -.6], [75, 7.2, -.8], [71, 4.4, -.4], [67.6, 5.2, -.4], [64.4, 3.2, -.2]].map(([x, l, k]) => tooth(x, curve(s.lip, x) - .6, l, k, .8));
  const low = [[80.6, 10.5, .9], [76.4, 6.0, .4], [72.8, 7.4, .5], [69, 4.6, .3], [65.6, 4.8, .2]].map(([x, l, k]) => tooth(x, curve(s.lip, x) + 1, l, k, .8, -1));
  const stalk = { z(x, y) { const px = [[50, 17], [52, 9], [60, 4.4], [69, 4.0], [76, 7.5]]; let d = 9; for (let i = 0; i < 60; i++) { const t = i / 60 * 4, k = min(3, floor(t)), f = t - k, a = px[k], b = px[k + 1]; d = min(d, hypot(x - mix(a[0], b[0], f), y - mix(a[1], b[1], f) + sin(f * PI) * .9)); } return d > .55 ? null : 3 + .5 - d; }, ink: () => ({ c: rgb('6a5f86'), gloss: .5 }) };
  fish.push({ body: [fin([[15, 23], [9, 15], [2, 9, 1], [6, 20], [8, 24], [6, 28], [2, 39, 1], [9, 33], [15, 25]], [16, 24], web), fin([[34, 19.6], [27, 12, 1], [29, 16], [28, 21]], [33, 20], web), fin([[36, 29], [28, 37, 1], [30, 32], [28, 27]], [35, 29], web), stalk, p.body, ...dots, ...teeth, lamp(77, 8.4, 1.7, ice), eyeball(70.4, 20.6, 3.0, [.5, 1.1, .85], .42, .8)], jaw: [p.jaw, ...low], pec: [fin([[46, 25.4], [38, 27.5], [31, 34, 1], [39, 33.6], [47, 29]], [47, 27], web)] });
}
const tw = W * 3 * S, th = H * fish.length * S, img = Buffer.alloc(tw * th * 4);
fish.forEach((f, r) => [f.body, f.jaw, f.pec].forEach((p, c) => render(p, c * W * S, r * H * S, img, tw)));
// Give transparent texels the colour of their neighbours: no dark fringes.
for (let pass = 0; pass < 6; pass++) { const old = Buffer.from(img); for (let y = 1; y < th - 1; y++) for (let x = 1; x < tw - 1; x++) { const o = (y * tw + x) * 4; if (old[o] | old[o + 1] | old[o + 2] | old[o + 3]) continue; for (const q of [4, -4, tw * 4, -tw * 4]) if (old[o + q] | old[o + q + 1] | old[o + q + 2]) { img[o] = old[o + q]; img[o + 1] = old[o + q + 1]; img[o + 2] = old[o + q + 2]; break; } } }
const crcT = Array.from({ length: 256 }, (_, n) => { for (let k = 0; k < 8; k++) n = n & 1 ? 0xedb88320 ^ (n >>> 1) : n >>> 1; return n >>> 0; });
const chunk = (t, d) => { const b = Buffer.concat([Buffer.from(t), d]); let c = ~0; for (const v of b) c = crcT[(c ^ v) & 255] ^ (c >>> 8); const o = Buffer.alloc(b.length + 8); o.writeUInt32BE(d.length); b.copy(o, 4); o.writeUInt32BE(~c >>> 0, b.length + 4); return o; };
const raw = Buffer.alloc((tw * 4 + 1) * th); for (let y = 0; y < th; y++) img.copy(raw, y * (tw * 4 + 1) + 1, y * tw * 4, (y + 1) * tw * 4);
const head = Buffer.alloc(13); head.writeUInt32BE(tw); head.writeUInt32BE(th, 4); head[8] = 8; head[9] = 6;
writeFileSync(OUT, Buffer.concat([Buffer.from('89504e470d0a1a0a', 'hex'), chunk('IHDR', head), chunk('IDAT', deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
console.log(OUT, tw, th);
