// The dialogue card as a real object: carved oak, rope, brass and parchment.
// Usage: node concepts/dialogue_3d/render_card.mjs -> art/ui/dialogue_3d/*.png
// Units are pixels of the card (384x111); x right, y down, z to the viewer.
import { writeFileSync } from 'fs';
import { deflateSync } from 'zlib';
import { dirname, join } from 'path';
import { fileURLToPath } from 'url';
const OUT = join(dirname(fileURLToPath(import.meta.url)), '..', '..', 'art', 'ui', 'dialogue_3d');
const { sqrt, abs, min, max, sin, cos, hypot, exp, PI, atan2, floor, pow } = Math;
const clamp = (x, a, b) => min(b, max(a, x)), mix = (a, b, t) => a + (b - a) * t;
const step = (a, b, x) => { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t); };
const hash = (x, y) => { const s = sin(x * 127.1 + y * 311.7) * 43758.5453; return s - floor(s); };
const noise = (x, y) => { const i = floor(x), j = floor(y); let u = x - i, v = y - j; u = u * u * (3 - 2 * u); v = v * v * (3 - 2 * v); return mix(mix(hash(i, j), hash(i + 1, j), u), mix(hash(i, j + 1), hash(i + 1, j + 1), u), v); };
const fbm = (x, y) => noise(x, y) * .55 + noise(x * 2.1 + 7, y * 2.1) * .28 + noise(x * 4.3, y * 4.3 + 3) * .17;
const lin = c => [0, 2, 4].map(i => pow(parseInt(c.slice(i, i + 2), 16) / 255, 2.2));
const blend = (a, b, t) => a.map((v, i) => mix(v, b[i], t));
const box2 = (x, y, w, h, r) => { const a = abs(x) - w + r, b = abs(y) - h + r; return hypot(max(a, 0), max(b, 0)) + min(max(a, b), 0) - r; };
const slab = (d2, z, half, r) => { const a = d2 + r, b = abs(z) - half + r; return hypot(max(a, 0), max(b, 0)) + min(max(a, b), 0) - r; };
const W = 384, H = 111;
const WOOD = 1, PAPER = 2, ROPE = 3, BRASS = 4, ENAMEL = 5;

function rope(x, y, z, w, h, r, thick) {
  const d2 = box2(x, y, w, h, r), a = atan2(z, d2);
  const along = abs(abs(x) - w) < abs(abs(y) - h) ? y : x;
  return hypot(d2, z) - thick + .34 * sin(a * 2 + along * 1.15);
}
function card(px, py, pz) {
  const x = px - W / 2, y = py - H / 2; let d = 1e3, m = 0;
  const put = (v, id) => { if (v < d) { d = v; m = id; } };
  const outer = box2(x, y, W / 2 + 3, H / 2 + 3, 7), inner = box2(x, y, W / 2 - 7.5, H / 2 - 7.5, 3);
  const wide = abs(y) > H / 2 - 9 + 0 && abs(x) < W / 2 - 4, g = wide ? noise(px * .05, py * 1.1) : noise(px * 1.1, py * .05);
  put(slab(max(outer, -inner), pz, 6.5, 2.6) - .45 * g + .5 * exp(-pow(max(outer, -inner) + 5.2, 2) * 1.4) * step(3, 6, pz), WOOD);
  if (inner < 3) put((pz - 1.1 - .9 * fbm(px * .035, py * .05) - 1.3 * exp(inner * .22)) * .8, PAPER);
  if (abs(inner) < 6) put(rope(x, y, pz - 3.6, W / 2 - 8.6, H / 2 - 8.6, 4, 1.75), ROPE);
  const ax = W / 2 + 3.6 - abs(x), ay = H / 2 + 3.6 - abs(y);
  if (ax < 34 && ay < 34) {
    let c = box2(ax - 13, ay - 13, 13, 13, 5); c = max(c, 11.5 - hypot(ax - 28, ay - 28) + 4.5);
    put(slab(c, pz - 4, 4.6, 1.3), BRASS);
    for (const [u, v] of [[6.2, 6.2], [18.5, 5.2], [5.2, 18.5]]) put(hypot(ax - u, ay - v, (pz - 8.2) * 1.25) - 2.2, BRASS);
  }
  const nx = px - 60, ny = py - 14.5;
  if (abs(nx) < 60 && abs(ny) < 24) {
    const p = box2(nx, ny, 46, 12.2, 5);
    put(slab(p, pz - 5, 5.2, 1.6), BRASS);
    put(hypot(p + 1.9, pz - 10.2) - 1.0, BRASS);
    put(hypot(abs(nx) - 40.5, ny, (pz - 9.8) * 1.4) - 1.7, BRASS);
  }
  return [d, m];
}
const button = state => (px, py, pz) => {
  const p = box2(px - 39.5, py - 10.5, 39.5, 10.5, 6), low = state === 'pressed' ? 2.2 : 0;
  let d = slab(p, pz, 3.2, 1.4), m = BRASS;
  const rim = hypot(p + 1.6, pz - 3.0) - 1.35; if (rim < d) d = rim;
  const q = box2(px - 39.5, py - 10.5, 36.4, 7.4, 4.4), dome = slab(q, pz - 1.6 + low, 3.6 + .9 * step(0, -7, q), 1.8);
  if (dome < d) { d = dome; m = ENAMEL; }
  return [d, m];
};
const L = [-.46, -.60, .655], LL = hypot(...L), sun = L.map(v => v / LL);
function paint(m, x, y, z, state) {
  if (m === WOOD) {
    const wide = y < 9 || y > H - 9, u = wide ? x : y, v = wide ? y : x;
    const warp = fbm(u * .03, v * .25) * 5, ring = .5 + .5 * sin(v * 1.9 + warp * 3.1), fibre = noise(u * .16, v * 5.5);
    return [blend(lin('4d2f1d'), lin('94643c'), .25 + .45 * ring * fibre + .3 * fibre), .12, 14];
  }
  if (m === PAPER) {
    const edge = min(x - 8, W - 8 - x, y - 8, H - 8 - y);
    let c = blend(lin('d9bf8d'), lin('f3e4c0'), step(0, 13, edge) * .8 + .2 * fbm(x * .06, y * .06));
    c = blend(c, lin('c9a871'), .35 * step(.56, .80, fbm(x * .022 + 4, y * .034)));
    const cx = x - 330, cy = y - 40, r = hypot(cx, cy), a = atan2(cy, cx);
    let ink = 0;                                                            // a faint chart under the words
    for (let i = 0; i < 16; i++) { const t = i * PI / 8, off = abs(cx * sin(t) - cy * cos(t)); if (cx * cos(t) + cy * sin(t) > 24) ink = max(ink, (1 - step(.15, .75, off)) * .30); }
    ink = max(ink, (1 - step(.2, .8, abs(r - 24))) * .45, (1 - step(.2, .8, abs(r - 21))) * .3);
    const k = ((a / (PI / 4)) % 1 + 1) % 1, w = abs(k - .5) * 2, star = 19 * (.25 + .75 * pow(w, 3)); if (r < star) ink = max(ink, .28);
    return [blend(c, lin('9c7a4c'), ink * .55), .03, 6];
  }
  if (m === ROPE) return [blend(lin('8a6a3e'), lin('d3b37a'), noise(x * 2.2, y * 2.2)), .05, 8];
  if (m === ENAMEL) return [blend(lin(state === 'hover' ? '2b6a69' : '1d4b4f'), lin(state === 'hover' ? '347a76' : '255a5c'), fbm(x * .1, y * .2)), .75, 60];
  const patina = fbm(x * .11, y * .11);
  return [blend(blend(lin('a87c3c'), lin('c99d55'), fbm(x * .09 + 3, y * .3)), lin('6d6a42'), step(.50, .95, patina) * .35), .85, 34, true];
}
function shot(name, f, w, h, margin, scale, state) {
  const S = 2, X = (w + margin * 2) * scale, Y = (h + margin * 2) * scale, img = Buffer.alloc((X * 4 + 1) * Y);
  const near = (x, y, z) => f(x, y, z)[0];
  for (let j = 0; j < Y; j++) for (let i = 0; i < X; i++) {
    let sum = [0, 0, 0], cover = 0;
    for (let q = 0; q < S * S; q++) {
      const x = (i + (q % S + .5) / S) / scale - margin, y = (j + (floor(q / S) + .5) / S) / scale - margin;
      let z = 16, id = 0, d = 0, hit = false;
      for (let n = 0; n < 70 && z > -7; n++) { [d, id] = f(x, y, z); if (d < .035) { hit = true; break; } z -= max(d * .82, .02); }
      if (!hit) continue;
      const e = .09, n = [near(x + e, y, z) - near(x - e, y, z), near(x, y + e, z) - near(x, y - e, z), near(x, y, z + e) - near(x, y, z - e)], l = hypot(...n) || 1;
      n[0] /= l; n[1] /= l; n[2] /= l;
      let lit = 1; for (let t = .5; t < 24;) { const v = near(x + sun[0] * t, y + sun[1] * t, z + sun[2] * t); lit = min(lit, 5 * v / t + .02); if (lit < .03) break; t += clamp(v, .35, 2.5); }
      lit = clamp(lit, 0, 1);
      let ao = 0; for (const [t, k] of [[.7, .5], [1.8, .32], [4, .2]]) ao += k * max(0, t - near(x + n[0] * t, y + n[1] * t, z + n[2] * t)) / t;
      ao = clamp(1 - ao, .15, 1);
      const [c, gloss, sharp, metal] = paint(id, x, y, z, state), face = max(0, n[0] * sun[0] + n[1] * sun[1] + n[2] * sun[2]);
      const hv = [sun[0], sun[1], sun[2] + 1], hl = hypot(...hv), spec = pow(max(0, (n[0] * hv[0] + n[1] * hv[1] + n[2] * hv[2]) / hl), sharp) * gloss * lit;
      // Brass mirrors a bright sky above and a dark sea below.
      const sky = metal ? .30 + 1.0 * step(.15, -.75, n[1]) + .35 * step(.985, 1, n[2]) * (.6 + .4 * sin(x * .07 + y * .11)) : .50 - .16 * n[1];
      const k = sky * ao + 1.02 * face * (.12 + .88 * lit) * (metal ? .72 : 1);
      const tone = id === PAPER ? 1.0 : 1;
      sum[0] += (c[0] * k * tone + spec * (metal ? c[0] * 2.0 : .55)); sum[1] += (c[1] * k * tone + spec * (metal ? c[1] * 2.0 : .55)); sum[2] += (c[2] * k * .97 + spec * (metal ? c[2] * 2.0 : .55)); cover++;
    }
    const o = j * (X * 4 + 1) + 1 + i * 4;
    if (cover) for (let k = 0; k < 3; k++) img[o + k] = Math.round(255 * clamp(pow(sum[k] / cover, 1 / 2.2), 0, 1));
    img[o + 3] = Math.round(255 * cover / (S * S));
  }
  const crcT = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ c >>> 1 : c >>> 1; return c >>> 0; });
  const crc = b => { let c = ~0; for (const v of b) c = crcT[(c ^ v) & 255] ^ c >>> 8; return ~c >>> 0; };
  const chunk = (t, b) => { const o = Buffer.alloc(b.length + 12); o.writeUInt32BE(b.length); o.write(t, 4); b.copy(o, 8); o.writeUInt32BE(crc(o.subarray(4, 8 + b.length)), 8 + b.length); return o; };
  const head = Buffer.alloc(13); head.writeUInt32BE(X, 0); head.writeUInt32BE(Y, 4); head.set([8, 6, 0, 0, 0], 8);
  writeFileSync(join(OUT, name + '.png'), Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head), chunk('IDAT', deflateSync(img, { level: 9 })), chunk('IEND', Buffer.alloc(0))]));
  console.log(name, X, Y);
}
const only = process.argv[2];
if (!only || only === 'card') shot('card', card, W, H, 6, 4);
if (!only || only === 'button') for (const s of ['normal', 'hover', 'pressed']) shot('continue_' + s, button(s), 79, 21, 3, 6, s);
