// The collision outline of the open sea: two cliffs full of caves and the bed.
//
//   node tools/open_sea_outline.mjs && node tools/open_sea_terrain.mjs
//
// A cliff is one x for every depth, so the roof of a cave always sinks and its
// floor always rises towards the back. Points: distance from the edge, depth.
import fs from "node:fs";
const FILE = "balance/open_sea.tres", W = 7040, H = 2600;
const LEFT = `0,92 0,300 160,318 360,338 560,362 760,392 960,418 1150,446 1330,470 1470,498 1540,536
 1500,566 1380,584 1220,600 1060,620 920,644 820,676 800,706 830,734 930,752 1060,768 1220,784 1380,802 1540,822 1700,846 1830,878 1910,926 1940,980
 1930,1036 1880,1070 1750,1092 1590,1108 1420,1124 1250,1142 1090,1166 940,1200 830,1246 780,1296 800,1334 900,1362 1060,1384 1240,1402 1420,1420 1600,1440 1780,1464 1920,1494 2020,1534
 2050,1580 2000,1612 1860,1630 1690,1644 1510,1658 1320,1672 1130,1690 960,1716 860,1756 850,1800 900,1836 1040,1858 1220,1874 1410,1890 1600,1906 1790,1924 1970,1946 2120,1976 2210,2020
 2230,2070 2180,2116 2060,2146 1860,2170 1640,2190 1400,2212 1150,2240 800,2310 0,2400 0,2600`;
const RIGHT = `0,92 0,430 120,444 330,462 560,484 800,500 1040,522 1260,548 1400,578 1450,616
 1400,644 1270,660 1110,674 950,690 800,712 700,746 680,784 740,814 870,834 1030,850 1200,866 1380,884 1560,906 1720,934 1840,972 1900,1020
 1910,1060 1870,1098 1740,1120 1570,1138 1390,1156 1210,1178 1040,1212 930,1264 900,1330 940,1396 1060,1440 1220,1468 1400,1490 1590,1512 1780,1538 1950,1572 2070,1618
 2120,1672 2080,1712 1940,1734 1770,1750 1590,1766 1410,1786 1250,1816 1170,1864 1190,1912 1300,1946 1460,1968 1640,1988 1830,2010 2020,2038 2190,2076 2290,2126
 2310,2176 2250,2220 2060,2250 1700,2280 1200,2330 0,2420 0,2600`;
const BED = `0,2290 800,2270 1200,2244 1600,2236 1900,2246 2150,2240 2350,2200 2420,2080 2480,1850 2540,1580 2600,1300 2680,1020 2780,790 2890,650 3010,596 3160,584 3300,612 3410,700 3490,880 3550,1140 3610,1440 3680,1740 3750,1990 3820,2170 3930,2270 4040,2240 4130,2140 4220,2010 4310,1910 4400,1880 4490,1920 4580,2030 4680,2140 4800,2210 5000,2240 5400,2262 6000,2290 7039,2320`;
let seed = 77;
const rnd = () => { seed = seed + 0x6D2B79F5 | 0; let t = Math.imul(seed ^ seed >>> 15, 1 | seed); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0) / 4294967296; };
const read = text => text.trim().split(/\s+/).map(p => p.split(",").map(Number));
/** Breaks long straight lines without ever turning the outline back. */
function rough(points, down, amount) {
  const axis = down ? 1 : 0, out = [points[0]];
  for (let i = 1; i < points.length; i++) {
    const [a, b] = [points[i - 1], points[i]], dx = b[0] - a[0], dy = b[1] - a[1], n = Math.hypot(dx, dy);
    if (b[axis] <= a[axis]) throw new Error(`outline turns back at ${b}`);
    const parts = down && a[0] === b[0] ? 1 : Math.max(1, Math.round(n / 34));
    for (let k = 1; k <= parts; k++) {
      let q = [a[0] + dx * k / parts, a[1] + dy * k / parts];
      if (k < parts) {
        const j = (rnd() - .5) * 2 * amount;
        q = [q[0] - dy / n * j, q[1] + dx / n * j];
        if (q[axis] < out.at(-1)[axis] + (down ? 1.2 : 4) || q[axis] > b[axis] - 1.2 || q[0] < 2) continue;
      }
      out.push(q.map(v => Math.round(v * 10) / 10));
    }
  }
  return out;
}
const pack = list => `PackedVector2Array(${list.flat().join(", ")})`;
let text = fs.readFileSync(FILE, "utf8").replace(/\r\n/g, "\n");
const put = (name, value) => { const line = new RegExp(`^${name} = [^\\n]*$`, "m"); if (!line.test(text)) throw new Error(name); text = text.replace(line, () => `${name} = ${value}`); };
put('"розмір_океану"', `Vector2i(${W}, ${H})`);
put('"профіль_дна"', pack(rough(read(BED), false, 6)));
put("left_cliff", pack(rough(read(LEFT), true, 5)));
put("right_cliff", pack(rough(read(RIGHT), true, 5).map(([x, y]) => [Math.round((W - 1 - x) * 10) / 10, y])));
fs.writeFileSync(FILE, text);
