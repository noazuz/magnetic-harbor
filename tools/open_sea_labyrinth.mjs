// The labyrinth inside the mountain in the middle of the open sea.
//
//   node tools/open_sea_labyrinth.mjs && node tools/open_sea_terrain.mjs
//
// Halls are discs, passages are the hulls between them, so the magnet, its line,
// the light and the rock all share one simple shape. Writes
// balance/sea_labyrinth.tres and art/scene/sea_labyrinth.png (distance to the
// walls, for the lantern). Pixels of the world: x, depth, radius.
import fs from "node:fs";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const HALLS = {
  sea: [2716, 742, 64], mouth: [2850, 796, 56], hub: [3070, 806, 90], a3: [3300, 850, 76],
  b1: [2806, 1000, 62], b2: [2995, 1020, 60], b3: [3200, 1040, 84], b4: [3420, 1060, 60],
  c1: [2738, 1195, 58], c2: [2920, 1225, 80], c3: [3110, 1250, 58], c4: [3300, 1255, 76], c5: [3490, 1270, 54],
  d1: [2700, 1400, 60], d2: [2872, 1440, 58], d3: [3050, 1455, 90], d4: [3260, 1465, 58], d5: [3460, 1480, 82],
  e1: [2620, 1600, 58], e2: [2815, 1655, 84], e3: [3010, 1680, 56], e4: [3215, 1670, 82], e6: [3575, 1690, 54],
  f1: [2598, 1810, 60], f2: [2770, 1870, 62], grotto: [3040, 1945, 130], shelf: [3150, 1945, 124], f5: [3440, 1900, 80], f6: [3610, 1890, 56],
  g1: [2590, 2020, 60], g2: [2745, 2090, 84], g3: [2950, 2180, 58], g4: [3170, 2200, 58], g5: [3410, 2130, 80],
};
const PASSAGES = `sea-mouth mouth-hub mouth-b1 hub-a3 hub-b2 hub-b3 a3-b4 b1-c1 b1-c2 b3-c3 b3-c4 b4-c5
 c1-d1 c2-d2 c2-d3 c3-d3 c4-d4 c5-d5 d1-e1 d1-e2 d3-e3 d3-e4 d4-e4 d5-e6 e2-e3
 e1-f1 e2-f2 e4-f5 e6-f6 f1-g1 f2-g2 g2-g3 g3-g4 g4-g5 f5-g5 f6-f5 f5-shelf grotto-shelf`.trim().split(/\s+/).map(p => p.split("-"));
/** Blind ends, each with its own find. */
const ENDS = ["b2", "d2", "c5", "g1", "g4", "c1", "e1", "a3"];

let seed = 4417;
const rnd = () => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
export const NODES = [], LINKS = [], OWNER = [];
const index = {};
for (const [name, p] of Object.entries(HALLS)) { index[name] = NODES.length; NODES.push(p); }
for (const [from, to] of PASSAGES) {
  const a = HALLS[from], b = HALLS[to], dx = b[0] - a[0], dy = b[1] - a[1], long = Math.hypot(dx, dy);
  const wild = from !== "sea" && !/shelf|grotto/.test(to) && from !== "mouth", n = wild ? Math.max(2, Math.round(long / 62)) : 1, bow = (rnd() - .5) * 34;
  let last = index[from];
  for (let i = 1; i < n; i++) {
    const t = i / n, off = bow * Math.sin(Math.PI * t) + (rnd() - .5) * 18, r = Math.min(62, a[2] + (b[2] - a[2]) * t) * (.80 + .24 * rnd());
    NODES.push([a[0] + dx * t - dy / long * off, a[1] + dy * t + dx / long * off, Math.max(44, r)].map(v => Math.round(v * 10) / 10));
    LINKS.push([last, NODES.length - 1]); OWNER.push([from, to]); last = NODES.length - 1;
  }
  LINKS.push([last, index[to]]); OWNER.push([from, to]);
}
/** Distance to the wall: negative in the water of the labyrinth, by one passage. */
function link(x, y, [i, j]) {
  const a = NODES[i], b = NODES[j], dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy), k = (b[2] - a[2]) / l;
  // Exact hull of two discs: the foot of the normal leans towards the wider one.
  const u = ((x - a[0]) * dx + (y - a[1]) * dy) / l, v = Math.abs((x - a[0]) * dy - (y - a[1]) * dx) / l;
  const t = Math.min(l, Math.max(0, u + v * k / Math.sqrt(1 - k * k)));
  if (Math.abs(k) >= 1) throw new Error(`disc ${a} swallows ${b}`);
  return Math.hypot(u - t, v) - (a[2] + k * t);
}
export const BOX = [2440, 640, 3680, 2280];
// Every cell keeps only the passages that can be the nearest one inside it.
const CELL = 40, cells = new Map();
function around(x, y) {
  const i = Math.floor(x / CELL), j = Math.floor(y / CELL), key = i * 1000 + j;
  if (!cells.has(key)) {
    const far = LINKS.map(l => link((i + .5) * CELL, (j + .5) * CELL, l)), limit = Math.min(...far) + CELL * 1.5;
    cells.set(key, LINKS.filter((_, n) => far[n] <= limit));
  }
  return cells.get(key);
}
export function carve(x, y) {
  if (x < BOX[0] - 40 || x > BOX[2] + 40 || y < BOX[1] - 40 || y > BOX[3] + 50) return 400;
  let d = 400;
  for (const l of around(x, y)) d = Math.min(d, link(x, y, l));
  return d;
}
export const AT = name => HALLS[name];

/** The last passage before the mermaid: a stream runs out of it. */
const STREAM = ["f5", "shelf"];
/** Who lives where: species of scripts/line_hunter.gd, hall, how many. */
const VIPER = 8, BARRACUDA = 4, TIGER = 6;
const BEASTS = [[BARRACUDA, "hub", 2], [VIPER, "b3", 1], [VIPER, "c2", 1], [BARRACUDA, "c4", 3], [VIPER, "d3", 2], [BARRACUDA, "d5", 2], [VIPER, "e2", 1], [VIPER, "e4", 2], [TIGER, "f5", 1], [BARRACUDA, "g2", 3], [VIPER, "g5", 2], [VIPER, "e6", 1]];
/** Mines on their chains, always to one side of a passage: x, depth and the
 * length of the chain, which hangs down to the floor or, below zero, up. */
function mines() {
  seed = 90211;
  const list = [], drop = (x, y, way) => { let l = 0; while (carve(x, y + l * way) < -1 && l < 260) l += 2; return l; };
  const put = (x, y, r) => {
    if (carve(x, y) > -15 || list.some(m => Math.hypot(m[0] - x, m[1] - y) < 105)) return;
    const down = drop(x, y, 1), up = drop(x, y, -1);
    list.push([x, y, down <= up * 1.4 ? down : -up].map(Math.round));
  };
  LINKS.forEach(([i, j], n) => {
    const [from, to] = OWNER[n];
    if (from === "sea" || /shelf|grotto/.test(from + to)) return;
    const a = NODES[i], b = NODES[j], dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy), t = .25 + .5 * rnd(), r = a[2] + (b[2] - a[2]) * t, way = rnd() < .5 ? -1 : 1, off = r * (.42 + .16 * rnd());
    // A magnet cannot climb: along a level passage the way lies below the mine.
    const side = off * (Math.abs(dx) > l * .7 ? Math.sign(dx) : way);
    if (rnd() < .62) put(a[0] + dx * t - dy / l * side, a[1] + dy * t + dx / l * side, r);
  });
  return list;
}

/** The shortest line from the winch above the mouth to the mermaid: a net of
 * steps through the open water, pulled straight wherever nothing is in the way. */
export function taut(from = "sea", to = "shelf", closed = []) {
  const doors = NODES.map(() => []), far = NODES.map(() => Infinity), came = [];
  LINKS.forEach(([a, b], i) => { if (closed.includes(OWNER[i].join("-"))) return; const l = Math.hypot(NODES[a][0] - NODES[b][0], NODES[a][1] - NODES[b][1]); doors[a].push([b, l]); doors[b].push([a, l]); });
  far[index[from]] = 0;
  for (const left = new Set(NODES.keys()); left.size;) { const n = [...left].reduce((a, b) => far[a] <= far[b] ? a : b); left.delete(n); for (const [m, l] of doors[n]) if (far[n] + l < far[m]) { far[m] = far[n] + l; came[m] = n; } }
  const way = []; for (let n = index[to]; n !== undefined; n = came[n]) way.unshift(NODES[n]);
  const pts = way.map(n => [n[0], n[1]]);
  for (let turn = 0; turn < 600; turn++) for (let i = 1; i < pts.length - 1; i++) {
    const [a, b] = [pts[i - 1], pts[i + 1]], dx = b[0] - a[0], dy = b[1] - a[1], t = Math.min(1, Math.max(0, ((pts[i][0] - a[0]) * dx + (pts[i][1] - a[1]) * dy) / (dx * dx + dy * dy || 1)));
    const ox = a[0] + dx * t - way[i][0], oy = a[1] + dy * t - way[i][1], k = Math.min(1, (way[i][2] - 8) / (Math.hypot(ox, oy) || 1));
    pts[i] = [way[i][0] + ox * k, way[i][1] + oy * k];
  }
  let sum = pts[0][1] - 60; for (let i = 1; i < pts.length; i++) sum += Math.hypot(pts[i][0] - pts[i - 1][0], pts[i][1] - pts[i - 1][1]);
  return sum;
}

function png(file, w, h, gray) {
  const crc = b => { let c = ~0; for (const v of b) { c ^= v; for (let k = 0; k < 8; k++) c = c >>> 1 ^ (c & 1 ? 0xEDB88320 : 0); } return ~c >>> 0; };
  const chunk = (name, data) => { const b = Buffer.concat([Buffer.from(name, "latin1"), data]), n = Buffer.alloc(4), c = Buffer.alloc(4); n.writeUInt32BE(data.length); c.writeUInt32BE(crc(b)); return Buffer.concat([n, b, c]); };
  const head = Buffer.alloc(13); head.writeUInt32BE(w, 0); head.writeUInt32BE(h, 4); head[8] = 8;
  const raw = Buffer.alloc((w + 1) * h); for (let y = 0; y < h; y++) gray.copy(raw, y * (w + 1) + 1, y * w, (y + 1) * w);
  fs.writeFileSync(file, Buffer.concat([Buffer.from("89504e470d0a1a0a", "hex"), chunk("IHDR", head), chunk("IDAT", zlib.deflateSync(raw, { level: 9 })), chunk("IEND", Buffer.alloc(0))]));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  // Passages which do not meet keep a real wall between them, and the mountain
  // keeps a crust; anything else is a mistake in the table above.
  const bed = fs.readFileSync("balance/open_sea.tres", "utf8").match(/"профіль_дна" = PackedVector2Array\(([^)]+)/)[1].split(",").map(Number);
  const top = x => { for (let i = 2; i < bed.length; i += 2) if (bed[i] >= x) return bed[i - 1] + (bed[i + 1] - bed[i - 1]) * (x - bed[i - 2]) / (bed[i] - bed[i - 2]); };
  const share = ([a, b], [c, d]) => a === c || a === d || b === c || b === d;
  let thin = 0;
  LINKS.forEach((l, i) => {
    const [a, b] = l.map(n => NODES[n]);
    for (let t = 0; t <= 1; t += .25) {
      const p = [0, 1, 2].map(k => a[k] + (b[k] - a[k]) * t);
      LINKS.forEach((m, k) => { if (k <= i || share(OWNER[i], OWNER[k]) || [i, k].every(n => /grotto|shelf/.test(OWNER[n]))) return; const wall = link(p[0], p[1], m) - p[2]; if (wall < 12) { console.log("thin wall", wall.toFixed(0), OWNER[i].join("-"), OWNER[k].join("-")); thin++; } });
      if (i > 1 && OWNER[i][0] !== "mouth") for (let q = -120; q <= 120; q += 10) { const crust = Math.hypot(q, p[1] - top(p[0] + q)) - p[2]; if (crust < 24) { console.log("thin crust", crust.toFixed(0), OWNER[i].join("-")); thin++; break; } }
    }
  });
  const flat = n => n.flat().join(", "), named = list => list.map(n => index[n]).join(", ");
  fs.writeFileSync("balance/sea_labyrinth.tres", `[gd_resource type="Resource" format=3]

[ext_resource type="Script" path="res://scripts/sea_labyrinth.gd" id="1"]
[ext_resource type="Texture2D" path="res://art/scene/sea_labyrinth.png" id="2"]

[resource]
script = ExtResource("1")
halls = PackedVector3Array(${flat(NODES)})
passages = PackedInt32Array(${flat(LINKS)})
blind_ends = PackedInt32Array(${named(ENDS)})
grotto = ${index.shelf}
stream = PackedInt32Array(${named(STREAM)})
beasts = PackedVector3Array(${flat(BEASTS.map(([kind, hall, many]) => [kind, index[hall], many]))})
mines = PackedVector3Array(${flat(mines())})
walls = ExtResource("2")
walls_area = Rect2(${BOX[0]}, ${BOX[1]}, ${BOX[2] - BOX[0]}, ${BOX[3] - BOX[1]})
`);
  const w = (BOX[2] - BOX[0]) / 2, h = (BOX[3] - BOX[1]) / 2, gray = Buffer.alloc(w * h);
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) gray[y * w + x] = Math.max(0, Math.min(255, Math.round(128 + 4 * carve(BOX[0] + x * 2 + 1, BOX[1] + y * 2 + 1))));
  png("art/scene/sea_labyrinth.png", w, h, gray);
  console.log("mines", mines().length);
  console.log("line to the mermaid", Math.round(taut()), "px");
  console.log("halls", NODES.length, "passages", LINKS.length, "problems", thin);
}
