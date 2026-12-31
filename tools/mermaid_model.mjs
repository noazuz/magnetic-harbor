// The mermaid of the labyrinth, whole, as she floats in the great hall.
//
//   node tools/mermaid_model.mjs        -> art/models/mermaid.glb
//
// Sculpted with the same tools as the portraits. Ten pixels of the world are one
// unit; she looks to +z and a little to the left, her hips are the origin, the
// tail curls away to the right. scripts/open_sea_mermaid.gdshader moves the tail
// and the hair by their place alone, so the parts never come apart.
import { egg, ball, cone, chain, smin, smax, mix, step, clamp, blend, hex, hash, noise, strand, strands, write } from "../concepts/dialogue_3d/build_portraits.mjs";
const { sin, cos, abs, min, max, hypot, PI, atan2 } = Math;

const HEAD = [-.10, 4.05, .15];
const head = p => {
  let d = egg(p, [HEAD[0], HEAD[1] + .12, HEAD[2] - .06], [.52, .58, .58]);
  d = smin(d, egg(p, [HEAD[0], HEAD[1] - .22, HEAD[2] + .14], [.36, .40, .36]), .18);
  d = smin(d, ball(p, [HEAD[0], HEAD[1] - .10, HEAD[2] + .56], .055), .10);
  return smin(d, cone(p, [HEAD[0], 3.7, .02], [-.02, 3.05, -.08], .19, .21), .10);
};
// Left arm greets, the right one holds the pearl out.
const ARMS = [
  { pts: [[-.62, 2.86, -.05], [-1.35, 2.25, .15], [-1.95, 3.15, .55]], hand: [-2.02, 3.42, .62] },
  { pts: [[.60, 2.86, -.05], [1.15, 1.95, .25], [.72, 1.72, 1.15]], hand: [.52, 1.80, 1.35] },
];
const arms = p => { let d = 9; for (const a of ARMS) d = min(d, chain(p, a.pts, [.21, .17, .115], .06)); return d; };
const hands = p => {
  let d = 9;
  for (const [i, a] of ARMS.entries()) {
    const h = a.hand; d = min(d, smin(egg(p, h, i ? [.17, .09, .16] : [.13, .17, .08]), cone(p, a.pts[2], h, .115, .09), .06));
    for (let k = 0; k < 4; k++) d = smin(d, i ? cone(p, [h[0] - .10 + k * .07, h[1], h[2] + .08], [h[0] - .16 + k * .09, h[1] + .10, h[2] + .30], .042, .030) : cone(p, [h[0] - .09 + k * .06, h[1] + .10, h[2]], [h[0] - .17 + k * .11, h[1] + .36, h[2] + .02], .042, .028), .03);
    d = smin(d, i ? cone(p, [h[0] + .12, h[1], h[2]], [h[0] + .22, h[1] + .12, h[2] + .16], .04, .03) : cone(p, [h[0] + .10, h[1], h[2]], [h[0] + .25, h[1] + .14, h[2] + .04], .04, .03), .03);
  }
  return d;
};
const TAIL = [[0, .55, 0], [.05, -.2, .04], [.22, -1.15, .10], [.62, -2.15, .10], [1.25, -3.05, 0], [2.10, -3.70, -.15], [3.05, -3.95, -.25], [3.75, -3.85, -.25]];
const GIRTH = [.56, .74, .72, .60, .46, .32, .20, .12];
const curve = (() => { const out = []; for (let i = 0; i < TAIL.length - 1; i++) for (let k = 0; k < 6; k++) { const t = k / 6, at = j => TAIL[clamp(j, 0, TAIL.length - 1)], [a, b, c, d] = [at(i - 1), at(i), at(i + 1), at(i + 2)]; out.push([...[0, 1, 2].map(n => .5 * (2 * b[n] + (c[n] - a[n]) * t + (2 * a[n] - 5 * b[n] + 4 * c[n] - d[n]) * t * t + (3 * b[n] - a[n] - 3 * c[n] + d[n]) * t ** 3)), mix(GIRTH[i], GIRTH[i + 1], t)]); } return out; })();
const tailAt = p => { let best = 9, at = 0; curve.forEach((c, i) => { const d = hypot(p[0] - c[0], p[1] - c[1], p[2] - c[2]) - c[3]; if (d < best) { best = d; at = i; } }); return at; };
const tail = p => chain(p, curve, curve.map(c => c[3]), .03);
/** Overlapping scales along the tail and over the garment. */
const scale = (a, b) => { const odd = Math.floor(b) & 1, u = a + odd * .5, fu = u - Math.floor(u) - .5, fv = b - Math.floor(b); return [clamp(1 - hypot(fu * 1.5, fv), 0, 1), Math.floor(u) * 3.1 + Math.floor(b) * 7.7]; };
const tailScale = p => { const i = tailAt(p), c = curve[i], n = curve[min(i + 1, curve.length - 1)], l = curve[max(i - 1, 0)], w = [0, 1, 2].map(k => n[k] - l[k]), s = hypot(...w), along = ((p[0] - c[0]) * w[0] + (p[1] - c[1]) * w[1] + (p[2] - c[2]) * w[2]) / s; return scale(atan2(p[2] - c[2], (p[0] - c[0]) * w[1] / s - (p[1] - c[1]) * w[0] / s) * 2.6, (i * .155 + along) * 4.4); };
const torso = p => {
  let d = cone(p, [0, 2.55, -.08], [0, 1.35, 0], .50, .40);
  d = smin(d, cone(p, [-.52, 2.86, -.06], [.52, 2.86, -.06], .25, .25), .22);
  d = smin(d, cone(p, [0, 1.35, 0], [0, .35, 0], .40, .60), .20);
  d = smin(d, cone(p, [0, 2.95, -.06], [0, 3.22, -.06], .30, .23), .12);
  for (const a of ARMS) d = smin(d, chain(p, [a.pts[0], a.pts[0].map((v, k) => mix(v, a.pts[1][k], .72))], [.255, .205], .05), .10);
  return d;
};
const topScale = p => scale(atan2(p[0], p[2] + .1) * 2.6, p[1] * 4.6);
const garment = p => torso(p) - .05 - .035 * topScale(p)[0];
const belt = p => { const y = p[1] - .50 + .16 * p[2], x = p[0], z = p[2], r = hypot(x, z); return hypot(r - .66, y) - .055 - .012 * cos(atan2(z, x) * 14); };
const web = (p, root, rays, spread, long, up, thick = .05) => {
  // A fan of spines with skin between them.
  const u = p[0] - root[0], v = p[1] - root[1], w = p[2] - root[2], r = hypot(u, v), a = atan2(v, u), t = (a - up) / spread;
  if (r > long * 1.5) return r - long;
  const edge = long * (.70 + .34 * abs(t) ** 1.4 + .05 * cos(t * PI * rays)) * (1 - .10 * (abs(t) < .16 ? 1 - abs(t) / .16 : 0) * 2);
  return max(abs(w - .10 * r * sin(t * 5) - .12 * r) - thick - .022 * max(0, cos(t * PI * rays)) - .05 * max(0, 1 - r / .5), r - edge, (abs(t) - 1) * r * spread);
};
const fins = p => {
  let d = web(p, [3.55, -3.88, -.25], 13, 1.12, 2.1, .32);
  d = min(d, web([p[2], p[1], p[0]], [-.50, -.55, 0], 6, .62, 1.15, -2.45));            // along the back
  for (const s of [-1, 1]) d = min(d, web([s > 0 ? p[0] : -p[0], p[1], p[2]], [s > 0 ? .55 : .60, -.05, .1], 6, .55, 1.15, -.95));
  for (const s of [-1, 1]) d = min(d, web([s * (p[0] - HEAD[0]), p[1], p[2]], [.46, HEAD[1] + .02, HEAD[2] - .10], 5, .8, .40, .25, .042));
  return d;
};
const hair = (() => {
  const list = [];
  let seed = 7; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647, span = (a, b) => a + (b - a) * rnd();
  for (let i = 0; i < 46; i++) {
    const a = mix(-2.75, 2.75, i / 45), s = sin(a), c = -cos(a), long = span(2.0, 3.2), ph = span(0, 6), w = span(.07, .15);
    const crown = [HEAD[0] + .06 * s, HEAD[1] + .70, HEAD[2] - .05 + .10 * -c], pts = [crown, [HEAD[0] + .42 * s, HEAD[1] + .50, HEAD[2] - .05 + .44 * c], [HEAD[0] + .56 * s, HEAD[1] + .05, HEAD[2] - .06 + (c > 0 ? .30 : .60) * c]];
    if (c > .55) continue;
    for (let k = 1; k <= 6; k++) { const u = k / 6; pts.push([HEAD[0] + .60 * s + .55 * u * s + .35 * u * u + w * sin(u * 8 + ph), HEAD[1] + .05 - long * u * .86, HEAD[2] - .10 + .55 * c * (1 + .5 * u) - .55 * u + w * cos(u * 7 + ph)]); }
    list.push(strand(pts, [.09, .13, .14, .15, .15, .14, .12, .085, .02]));
  }
  const locks = strands(list);
  return p => smax(locks(p), -egg(p, [HEAD[0], HEAD[1] - .08, HEAD[2] + .62], [.36, .46, .50]), .05);
})();
const eyes = p => { let d = 9; for (const s of [-1, 1]) d = min(d, egg(p, [HEAD[0] + s * .185, HEAD[1] + .03, HEAD[2] + .465], [.095, .085, .05])); return d; };
const face = p => {
  const x = abs(p[0] - HEAD[0]), y = p[1] - HEAD[1], z = p[2] - HEAD[2];
  let c = hex("e3b092");
  if (z > .2 && p[1] > 3.5) {
    c = blend(c, hex("c96f5a"), .35 * step(.16, .05, hypot(x - .25, y + .16)));
    c = blend(c, hex("a8453c"), .95 * step(1, .7, hypot(x / .125, (y + .305 - 1.1 * x * x) / .038)));
    c = blend(c, hex("6d2f1d"), .9 * step(1, .7, hypot((x - .19) / .12, (y - .185 + 1.6 * (x - .17) ** 2) / .026)));
  }
  return c;
};
const PARTS = [
  ["Skin", p => min(smin(head(p), 9, .01), smin(arms(p), hands(p), .05)), [-2.5, 1.4, -.8], [1.6, 5, 1.95], .036, face],
  ["Eyes", eyes, [-.5, 3.8, .4], [.3, 4.3, .8], .014, p => { const x = abs(p[0] - HEAD[0]) - .185, y = p[1] - HEAD[1] - .03, r = hypot(x, y); return y > .055 ? hex("4a2015") : r < .028 ? hex("0a0f12") : r < .062 ? hex("1f9a8d") : hex("e9e4da"); }],
  ["Hair", hair, [-2.3, .6, -2.2], [2.6, 5.2, 1], .045, p => blend(blend(hex("7a2b1a"), hex("d0683a"), step(.35, .75, noise(p[0] * 7, p[1] * 1.6, p[2] * 7))), hex("2f9c92"), .75 * step(2.4, 1.2, p[1]))],
  ["Garment", garment, [-1.7, .2, -.9], [1.6, 3.6, .9], .036, p => { const [k, id] = topScale(p); return blend(blend(hex("17555c"), hex("3fae9c"), .3 + .6 * hash(id, 3, 1)), hex("d8c27a"), .30 * step(.4, .1, k)); }],
  ["Belt", belt, [-.9, .1, -.9], [.9, .9, .9], .034, () => hex("d0a95c")],
  ["Tail", p => tail(p) - .045 * tailScale(p)[0], [-1, -4.7, -1], [4.1, .9, 1], .042, p => { const [k, id] = tailScale(p), i = tailAt(p) / curve.length; return blend(blend(hex("1c6d70"), hex("46b8a0"), .25 + .6 * hash(id, 5, 2)), hex("e0b465"), .28 * step(.4, .1, k) + .30 * i); }],
  ["Fins", fins, [-2.1, -6, -2.2], [5.9, 4.8, 1.3], .034, p => blend(hex("2b9a90"), hex("f0c276"), clamp(step(4.2, 5.6, p[0]) + .4 * step(.3, .9, noise(p[0] * 5, p[1] * 5, 1)), 0, 1))],
];
// On the screen one unit is some fifteen pixels: a finer net would never be seen.
for (const part of PARTS) if (part[0] !== "Eyes") part[4] *= 1.45;
write({ name: "mermaid", all: PARTS.filter(p => p[0] !== "Fins").map(p => p[1]), head: PARTS.slice(0, 3), body: PARTS.slice(3) });
