// The mermaid of the labyrinth, whole, as she floats in the great hall.
//
//   node tools/mermaid_model.mjs        -> art/models/mermaid.glb
//
// Coloured and dressed after her picture in the dialogue, tools/mermaid_source.webp.
// Sculpted with the same tools as the portraits. Ten pixels of the world are one
// unit; she looks to +z and a little to the left, her hips are the origin, the
// tail curls away to the right. scripts/open_sea_mermaid.gdshader moves the tail
// and the hair by their place alone, so the parts never come apart.
import { egg, ball, cone, chain, smin, smax, mix, step, clamp, blend, hex, hash, noise, strand, strands, write } from "../concepts/dialogue_3d/build_portraits.mjs";
const { sin, cos, abs, min, max, hypot, PI, atan2 } = Math;

const HEAD = [-.10, 4.05, .15];
/** Her head leans a little to the side, as in the picture. */
const LEAN = .15, lean = p => { const x = p[0] - HEAD[0], y = p[1] - 3.45; return [HEAD[0] + x * cos(LEAN) + y * sin(LEAN), 3.45 - x * sin(LEAN) + y * cos(LEAN), p[2]]; };
const head = q => {
  const p = lean(q);
  let d = egg(p, [HEAD[0], HEAD[1] + .12, HEAD[2] - .06], [.52, .58, .58]);
  d = smin(d, egg(p, [HEAD[0], HEAD[1] - .20, HEAD[2] + .14], [.335, .36, .36]), .18);
  d = smin(d, egg(p, [HEAD[0], HEAD[1] - .49, HEAD[2] + .30], [.12, .10, .12]), .16);
  d = smin(d, cone(p, [HEAD[0], HEAD[1] + .08, HEAD[2] + .47], [HEAD[0], HEAD[1] - .12, HEAD[2] + .535], .030, .046), .07);
  return smin(d, cone(q, [HEAD[0], 3.7, .02], [-.02, 3.05, -.08], .165, .185), .10);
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
  for (const s of [-1, 1]) d = smin(d, cone(p, [s * .08, 2.92, -.07], [s * .58, 2.80, -.05], .22, .205), .16);
  d = smin(d, cone(p, [0, 1.35, 0], [0, .35, 0], .40, .60), .20);
  d = smin(d, cone(p, [0, 2.95, -.06], [0, 3.20, -.06], .26, .18), .16);
  for (const a of ARMS) d = smin(d, chain(p, [a.pts[0], a.pts[0].map((v, k) => mix(v, a.pts[1][k], .72))], [.215, .18], .05), .10);
  return d;
};
const bust = p => { let d = torso(p); for (const s of [-1, 1]) d = smin(d, egg(p, [s * .215, 2.40, .30], [.235, .225, .21]), .14); return d; };
/** Sweetheart neckline: two soft arches with a dip between them. */
const neckline = x => 2.56 + .09 * sin(clamp(abs(x) / .46, 0, 1) * PI) - .10 * step(.16, 0, abs(x)) - .10 * step(.42, .70, abs(x));
const topScale = p => scale(atan2(p[0], p[2] + .1) * 2.6, p[1] * 4.6);
const garment = p => smax(bust(p) - .045 - .030 * topScale(p)[0], max(p[1] - neckline(p[0]), abs(p[0]) - .66), .03);
const gold = p => {
  let d = belt(p);
  d = min(d, hypot(bust(p) - .07, p[1] - neckline(p[0])) - .042 + 2 * max(0, abs(p[0]) - .62));
  for (const s of [-1, 1]) d = min(d, chain(p, [[s * .40, 2.60, .40], [s * .43, 2.86, .28], [s * .40, 3.10, .02], [s * .40, 2.95, -.34]], [.048, .045, .045, .045], .02));
  for (const s of [-1, 1]) { const x = p[0] - s * .41, y = p[1] - 2.68; d = min(d, hypot(hypot(x, y) - .085, p[2] - .42) - .032); }
  d = min(d, egg(p, [0, 2.44, .47], [.13, .12, .06]) + .012 * cos(atan2(p[0], p[1] - 2.34) * 12));
  d = min(d, chain(p, [[-.27, 3.13, .10], [-.17, 2.95, .25], [-.02, 2.82, .33]], [.024, .024, .024], .01));
  return min(d, chain(p, [[.25, 3.13, .10], [.15, 2.95, .25], [-.02, 2.82, .33]], [.024, .024, .024], .01));
};
const jewel = p => egg(p, [-.02, 2.73, .37], [.055, .085, .045]);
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
  for (const s of [-1, 1]) d = min(d, web([s * (lean(p)[0] - HEAD[0]), lean(p)[1], p[2]], [.50, HEAD[1] - .02, HEAD[2] + .02], 4, .50, .74, .50, .045));
  return d;
};
const hair = (() => {
  const list = [];
  let seed = 7; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647, span = (a, b) => a + (b - a) * rnd();
  for (let i = 0; i < 54; i++) {
    const a = mix(-2.75, 2.75, i / 53), s = sin(a), c = -cos(a), long = span(2.2, 3.5), ph = span(0, 6), w = span(.12, .25);
    const crown = [HEAD[0] + .06 * s, HEAD[1] + .70, HEAD[2] - .05 + .10 * -c], pts = [crown, [HEAD[0] + .42 * s, HEAD[1] + .50, HEAD[2] - .05 + .44 * c], [HEAD[0] + .56 * s, HEAD[1] + .05, HEAD[2] - .06 + (c > 0 ? .30 : .60) * c]];
    if (c > .55) continue;
    for (let k = 1; k <= 9; k++) { const u = k / 9; pts.push([HEAD[0] + .60 * s + .85 * u * s + .25 * u * u + w * sin(u * 9 + ph), HEAD[1] + .05 - long * u * .86, HEAD[2] - .10 + .55 * c * (1 + .5 * u) - .55 * u + w * cos(u * 7 + ph)]); }
    list.push(strand(pts, [.09, .13, .14, .14, .14, .135, .13, .12, .10, .08, .055, .02]));
  }
  const locks = strands(list);
  return q => {
    const p = lean(q);
    let d = smin(locks(p), egg(p, [HEAD[0], HEAD[1] + .13, HEAD[2] - .08], [.575, .645, .625]), .06);
    d += .022 * step(.06, .0, abs(p[0] - HEAD[0])) * step(HEAD[1] + .3, HEAD[1] + .6, p[1]);      // the parting
    return smax(d, -egg(p, [HEAD[0], HEAD[1] - .14, HEAD[2] + .60], [.345, .50, .52]), .05);
  };
})();
const eyes = q => { const p = lean(q); let d = 9; for (const s of [-1, 1]) d = min(d, egg(p, [HEAD[0] + s * .185, HEAD[1] + .03, HEAD[2] + .465], [.088, .066, .05])); return d; };
const face = q => {
  const p = q[1] > 3.4 ? lean(q) : q;
  const x = abs(p[0] - HEAD[0]), y = p[1] - HEAD[1], z = p[2] - HEAD[2];
  let c = hex("e39a72");
  if (z > .2 && p[1] > 3.5) {
    c = blend(c, hex("cf6f55"), .42 * step(.18, .05, hypot(x - .25, y + .15)));
    if (hash(Math.floor(p[0] * 26), Math.floor(p[1] * 26), 1) > .74 && y < -.04 && y > -.24) c = blend(c, hex("b5603f"), .22);
    c = blend(c, hex("b24a3e"), .95 * step(1, .7, hypot(x / .120, (y + .315 - 2.2 * x * x) / .034)));
    c = blend(c, hex("55281a"), .95 * step(1, .7, hypot((x - .19) / .135, (y - .165 + 1.6 * (x - .19) ** 2) / .022)));
  }
  // Silver scales grow over the shoulders and thin out down the arm.
  const arm = abs(p[0]), out = step(.50, .68, arm) * step(1.35, .95, arm) * step(3.2, 3.0, p[1]) * step(1.9, 2.3, p[1]);
  if (out > 0) { const [k, id] = scale(atan2(p[2] + .05, p[0]) * 2.2 + p[0] * 3, p[1] * 6.5); if (hash(id, 2, 5) < out * 1.15) c = blend(c, blend(hex("5f9496"), hex("b4d8cc"), k), .88); }
  return c;
};
const PARTS = [
  ["Skin", p => smin(smin(head(p), bust(p), .04), smin(arms(p), hands(p), .05), .06), [-2.5, .6, -.9], [1.6, 5, 1.95], .036, face],
  ["Eyes", eyes, [-.6, 3.8, .4], [.3, 4.3, .8], .014, q => { const p = lean(q); const x = abs(p[0] - HEAD[0]) - .185, y = p[1] - HEAD[1] - .03, r = hypot(x, y); return y > .036 ? hex("35160f") : r < .028 ? hex("0a0f0c") : r < .064 ? hex("7f9a62") : hex("e9e0d2"); }],
  ["Hair", hair, [-2.3, .6, -2.2], [2.6, 5.2, 1], .045, p => blend(hex("581208"), hex("cf4216"), step(.25, .75, noise(p[0] * 7, p[1] * 1.6, p[2] * 7)))],
  ["Garment", garment, [-1.7, .2, -.9], [1.6, 3.6, .9], .036, p => { const [k, id] = topScale(p); return blend(blend(hex("0f4a34"), hex("3f9468"), .2 + .6 * hash(id, 3, 1)), hex("0a231b"), .55 * step(.4, .1, k)); }],
  ["Belt", p => min(gold(p), jewel(p)), [-.9, .1, -.9], [.9, 3.3, .9], .024, p => jewel(p) < .012 ? hex("bfeadf") : hex("b87a2c")],
  ["Tail", p => tail(p) - .045 * tailScale(p)[0], [-1, -4.7, -1], [4.1, .9, 1], .042, p => { const [k, id] = tailScale(p), i = tailAt(p) / curve.length; return blend(blend(blend(hex("0f4a34"), hex("3f9468"), .2 + .6 * hash(id, 5, 2)), hex("0a231b"), .45 * step(.4, .1, k)), hex("7fc0ae"), .30 * i); }],
  ["Fins", fins, [-2.1, -6, -2.2], [5.9, 4.8, 1.3], .034, p => { const ear = p[1] > 3, r = ear ? hypot(abs(p[0] - HEAD[0]) - .44, p[1] - HEAD[1]) / 1.0 : p[0] > 2.6 ? hypot(p[0] - 3.55, p[1] + 3.88) / 2.1 : .5; return blend(hex(ear ? "3f7c84" : "1f6a5a"), hex(ear ? "d8d4b0" : "b9b878"), clamp(step(.35, 1.0, r) * .85 + .25 * noise(p[0] * 5, p[1] * 5, 1), 0, 1)); }],
];
// On the screen one unit is some fifteen pixels: a finer net would never be seen.
for (const part of PARTS) if (!["Eyes", "Skin"].includes(part[0])) part[4] *= 1.45;
write({ name: "mermaid", all: PARTS.filter(p => p[0] !== "Fins").map(p => p[1]), head: PARTS.slice(0, 3), body: PARTS.slice(3) });
