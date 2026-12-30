// Original score and weather of the open sea, synthesised from nothing.
// Usage: node tools/open_sea_score.mjs -> assets/audio/open_sea_{calm,storm}.wav,
// open_sea_wind.wav, thunder.wav. Both themes share one harmony and one length,
// so the game crossfades between them on any beat.
import { writeFileSync } from 'fs';
import { dirname, join } from 'path';
import { fileURLToPath } from 'url';
const OUT = join(dirname(fileURLToPath(import.meta.url)), '..', 'assets', 'audio');
const SR = 24000, { sin, cos, exp, pow, PI, floor, min, max, tanh, abs, round } = Math, TAU = 2 * PI;
let seed = 90210;
const rnd = () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296, noise = () => rnd() * 2 - 1;
const hz = m => 440 * pow(2, (m - 69) / 12);

// 6/8, a slow swell: 32 bars of 2.6 s.
const BAR = 2.6, STEP = BAR / 6, BARS = 32, LENGTH = BAR * BARS, N = round(LENGTH * SR);
// D dorian, then a lift to F and B flat, home through G minor and A.
const CHORDS = [
  [38, 57, 62, 65, 69], [38, 57, 62, 65, 72], [36, 55, 60, 64, 67], [43, 55, 59, 62, 67],
  [38, 57, 62, 65, 69], [41, 57, 60, 65, 69], [36, 55, 60, 64, 67], [45, 57, 60, 64, 69],
  [41, 57, 60, 65, 72], [36, 55, 60, 64, 72], [38, 57, 62, 65, 74], [34, 58, 62, 65, 70],
  [41, 57, 60, 65, 69], [36, 55, 60, 64, 67], [43, 55, 58, 62, 67], [45, 57, 61, 64, 69],
];
// [start step, length in steps, note] in bars of six steps.
const TUNE = [
  [0, 4, 69], [4, 2, 72], [6, 5, 74], [11, 1, 72], [12, 3, 72], [15, 3, 67], [18, 6, 71],
  [24, 3, 69], [27, 3, 65], [30, 4, 69], [34, 2, 67], [36, 3, 64], [39, 3, 67], [42, 6, 69],
  [48, 4, 72], [52, 2, 77], [54, 5, 76], [59, 1, 74], [60, 3, 74], [63, 3, 69], [66, 6, 70],
  [72, 3, 69], [75, 3, 72], [78, 4, 67], [82, 2, 64], [84, 3, 65], [87, 3, 67], [90, 6, 69],
];

class Mix {
  constructor(n) { this.n = n; this.l = new Float32Array(n); this.r = new Float32Array(n); this.sl = new Float32Array(n); this.sr = new Float32Array(n); }
  // Everything wraps, tails included: the loop has no seam to hide.
  add(i, v, pan, wet) { const k = ((i % this.n) + this.n) % this.n, a = v * cos((pan + 1) * PI / 4), b = v * sin((pan + 1) * PI / 4); this.l[k] += a; this.r[k] += b; this.sl[k] += a * wet; this.sr[k] += b * wet; }
}
function pluck(mix, at, note, level, pan, wet, bright = .5, ring = 3.2) {
  const f = hz(note), p = SR / f, size = floor(p - .5), frac = p - .5 - size, line = new Float32Array(size + 1);
  let last = 0; for (let i = 0; i <= size; i++) { last += (noise() - last) * bright; line[i] = last; }
  const keep = pow(.001, 1 / (f * ring)), start = round(at * SR), count = round(min(ring * 1.2, 5) * SR);
  let k = 0, low = 0;
  for (let i = 0; i < count; i++) {
    const a = line[k], b = line[(k + 1) % (size + 1)], v = a + (b - a) * (1 - frac);
    low = .5 * (v + low); line[k] = low * keep; low = v; k = (k + 1) % (size + 1);
    mix.add(start + i, v * level * min(1, i / 30) * min(1, (count - i) / 2400), pan, wet);
  }
}
// A section of bowed strings: detuned players, slow bow, overtones by brightness.
function strings(mix, at, len, note, level, pan, wet, o = {}) {
  const { players = 4, bright = .55, attack = .9, release = 1.4, vibrato = .0035, swell = 0 } = o, f = hz(note), count = round((len + release) * SR), start = round(at * SR);
  const top = min(9, floor(SR * .42 / f));
  for (let p = 0; p < players; p++) {
    const tune = 1 + (p - (players - 1) / 2) * .0021 + noise() * .0006, rate = 4.6 + rnd() * 1.1, turn = rnd() * TAU, side = pan + (p / max(1, players - 1) - .5) * .7;
    const ph = Array.from({ length: top }, () => rnd() * TAU), amp = ph.map((_, h) => pow(h + 1, -1.05) * pow(bright, h * .62));
    let phase = 0;
    for (let i = 0; i < count; i++) {
      const t = i / SR, env = (1 - exp(-t * 3 / attack)) * (t > len ? exp(-(t - len) * 4.2 / release) : 1) * (1 + swell * sin(PI * min(1, t / len)));
      phase += TAU * f * tune * (1 + vibrato * sin(rate * TAU * t + turn) * min(1, t)) / SR;
      let v = 0; for (let h = 0; h < top; h++) v += amp[h] * sin(phase * (h + 1) + ph[h]);
      mix.add(start + i, v * env * level / players, side, wet);
    }
  }
}
// A breathy low whistle, a voice alone on the water.
function whistle(mix, at, len, note, level, pan, wet, from = note) {
  const count = round((len + .5) * SR), start = round(at * SR); let phase = 0, air = 0, air2 = 0;
  for (let i = 0; i < count; i++) {
    const t = i / SR, slide = from + (note - from) * min(1, t / .09), f = hz(slide) * (1 + .0062 * sin(TAU * 5.1 * t) * min(1, max(0, t - .25) * 1.8));
    phase += TAU * f / SR; const env = (1 - exp(-t * 16)) * (t > len ? exp(-(t - len) * 9) : 1) * (.86 + .14 * sin(PI * min(1, t / len)));
    air += (noise() - air) * .35; air2 += (air - air2) * .12;
    mix.add(start + i, (sin(phase) + .26 * sin(2 * phase + .4) + .10 * sin(3 * phase) + .035 * sin(4 * phase) + (air - air2) * .16) * env * level, pan, wet);
  }
}
function horn(mix, at, len, note, level, pan, wet) {
  const f = hz(note), count = round((len + .5) * SR), start = round(at * SR); let phase = 0;
  for (let i = 0; i < count; i++) {
    const t = i / SR, env = (1 - exp(-t * 9)) * (t > len ? exp(-(t - len) * 8) : 1), blow = env * (.75 + .5 * exp(-t * 3));
    phase += TAU * f * (1 + .003 * sin(TAU * 4.7 * t) * min(1, t)) / SR; let v = 0;
    for (let h = 1; h <= 9 && h * f < SR * .42; h++) v += sin(phase * h) * pow(h, -.7) * exp(-h * h * .035 / (blow + .05));
    mix.add(start + i, v * env * level, pan, wet);
  }
}
function drum(mix, at, f, level, pan, wet, ring = .5, snap = .3) {
  const start = round(at * SR), count = round(ring * 5 * SR); let ph = 0, low = 0;
  for (let i = 0; i < count; i++) {
    const t = i / SR; ph += TAU * f * (1 + .55 * exp(-t * 32)) / SR; low += (noise() - low) * .22;
    mix.add(start + i, (sin(ph) * exp(-t / ring) + .4 * sin(ph * 1.59) * exp(-t / ring * 2.4) + low * snap * 2.4 * exp(-t * 38)) * level, pan, wet);
  }
}
function wash(mix, at, rise, fall, level, wet) {
  const start = round(at * SR), count = round((rise + fall) * SR); let lp = 0, hp = 0;
  for (let i = 0; i < count; i++) { const t = i / SR, e = t < rise ? pow(t / rise, 2.4) : exp(-(t - rise) * 3.4 / fall), n = noise(); lp += (n - lp) * .5; hp += (lp - hp) * .22; mix.add(start + i, (lp - hp) * e * level, sin(t * 1.3) * .5, wet); }
}
// Feedback delay network; two passes over the loop leave its tail in place.
function hall(mix, amount, seconds) {
  const sizes = [1031, 1327, 1523, 1871, 2053, 2311, 2539, 2803].map(s => round(s * 1.15)), lines = sizes.map(s => new Float32Array(s)), at = sizes.map(() => 0), low = sizes.map(() => 0), keep = sizes.map(s => pow(.001, s / SR / seconds));
  const n = mix.n, v = new Float32Array(8);
  for (let pass = 0; pass < 2; pass++) for (let i = 0; i < n; i++) {
    let sum = 0; for (let k = 0; k < 8; k++) { const x = lines[k][at[k]]; low[k] += (x - low[k]) * .48; v[k] = low[k]; sum += v[k]; }
    sum *= .25;
    for (let k = 0; k < 8; k++) { lines[k][at[k]] = (k % 2 ? mix.sr[i] : mix.sl[i]) * .5 + (v[k] - sum) * keep[k]; at[k] = (at[k] + 1) % sizes[k]; }
    if (pass) { mix.l[i] += (v[0] + v[2] - v[5] + v[6]) * amount; mix.r[i] += (v[1] + v[3] - v[4] + v[7]) * amount; }
  }
}
function save(name, l, r, peak) {
  let top = 0, dc = [0, 0]; for (let i = 0; i < l.length; i++) { dc[0] += l[i]; if (r) dc[1] += r[i]; }
  dc = dc.map(d => d / l.length); for (let i = 0; i < l.length; i++) top = max(top, abs(l[i] - dc[0]), r ? abs(r[i] - dc[1]) : 0);
  const drive = 1.35 / top, ch = r ? 2 : 1, data = Buffer.alloc(44 + l.length * ch * 2); let rms = 0;
  data.write('RIFF', 0); data.writeUInt32LE(data.length - 8, 4); data.write('WAVEfmt ', 8); data.writeUInt32LE(16, 16); data.writeUInt16LE(1, 20); data.writeUInt16LE(ch, 22); data.writeUInt32LE(SR, 24); data.writeUInt32LE(SR * ch * 2, 28); data.writeUInt16LE(ch * 2, 32); data.writeUInt16LE(16, 34); data.write('data', 36); data.writeUInt32LE(data.length - 44, 40);
  for (let i = 0; i < l.length; i++) for (let c = 0; c < ch; c++) { const x = tanh(((c ? r[i] : l[i]) - dc[c]) * drive) / tanh(1.35) * peak; rms += x * x; data.writeInt16LE(round(x * 32767), 44 + (i * ch + c) * 2); }
  writeFileSync(join(OUT, name), data);
  const last = l.length - 1; console.log(name, (l.length / SR).toFixed(2) + ' s', 'rms', (20 * Math.log10(Math.sqrt(rms / l.length / ch))).toFixed(1), 'dB, wrap step', abs(l[0] - l[last]).toFixed(4), 'usual', abs(l[1] - l[0]).toFixed(4));
}

function calm() {
  const m = new Mix(N);
  for (let bar = 0; bar < BARS; bar++) {
    const c = CHORDS[bar % 16], t = bar * BAR, second = bar >= 16, loud = .85 + .15 * sin(bar / BARS * TAU * 2);
    // The swell of low strings, one breath to a bar.
    strings(m, t - .25, BAR + .2, c[0], .30 * loud, -.1, .5, { players: 3, bright: .5, swell: .35 });
    for (let k = 1; k < 4; k++) strings(m, t - .3, BAR + .3, c[k], .105 * loud, -.5 + k * .28, .8, { players: 3, bright: .42, swell: .5 });
    // Harp: up and over like a wave.
    [c[0] + 12, c[1], c[2], c[3], c[4], c[2]].forEach((note, k) => pluck(m, t + k * STEP + noise() * .008, note, (k ? .36 : .46) * (.85 + .3 * rnd()), -.35 + k * .14, .55, .42));
    if (bar % 4 === 3) pluck(m, t + 4.5 * STEP, c[4] + 12, .22, .5, .9, .6);
    if (second && bar % 2 === 0) pluck(m, t + 3 * STEP, c[4] + 12, .16, .6, .9, .6);
  }
  // First time the whistle sings alone; the second time a cello answers below.
  for (const [half, voice] of [[0, 0], [1, 1]]) TUNE.forEach(([s, d, note], i) => {
    const t = half * 16 * BAR + s * STEP;
    if (!voice || s >= 48) whistle(m, t + .02, d * STEP - .07, note + (voice ? 0 : 0), .20, .15, .95, i % 3 === 0 ? note - 2 : note);
    if (voice) strings(m, t - .06, d * STEP - .02, note - 12, .34, -.25, .6, { players: 2, bright: .72, attack: .22, release: .5, vibrato: .006 });
  });
  hall(m, .42, 3.4); save('open_sea_calm.wav', m.l, m.r, .74);
}
function storm() {
  const m = new Mix(N);
  for (let bar = 0; bar < BARS; bar++) {
    const c = CHORDS[bar % 16], t = bar * BAR, big = bar % 8 >= 4 ? 1 : .8;
    // Driving low strings in twelve short bows to the bar.
    [0, 0, 12, 0, 7, 0, 0, 12, 0, 7, 12, 7].forEach((up, k) => strings(m, t + k * STEP / 2, .11, c[0] + up, (k % 6 === 0 ? .74 : k % 3 === 0 ? .58 : .42) * big, k % 2 ? .22 : -.22, .3, { players: 2, bright: .8, attack: .035, release: .16, vibrato: 0 }));
    strings(m, t - .1, BAR + .1, c[0] - 0, .34, 0, .4, { players: 3, bright: .72, attack: .3, swell: .3 });
    for (let k = 1; k < 4; k++) strings(m, t - .15, BAR + .15, c[k] + (k === 3 && big === 1 ? 12 : 0), .15 * big, -.6 + k * .32, .7, { players: 4, bright: .66, attack: .35, swell: .55, vibrato: .005 });
    [[0, 1], [2, .42], [3, .78], [5, .5], [5.5, .4]].forEach(([s, v], k) => drum(m, t + s * STEP, k === 3 ? 82 : 58, .85 * v * big, k % 2 ? .3 : -.2, .4, .30, .35));
    if (bar % 2) for (let k = 0; k < 4; k++) drum(m, t + (4 + k * .5) * STEP, 104 + k * 9, .20 + .08 * k, .45 - k * .25, .4, .14, .6);
    if (bar % 8 === 7) wash(m, t + BAR - 2.1, 2.1, 2.6, .62, .6);
    if (bar % 4 === 0) wash(m, t, .01, 1.9, .30, .5);
  }
  for (const half of [0, 1]) TUNE.forEach(([s, d, note]) => {
    const t = half * 16 * BAR + s * STEP;
    horn(m, t, d * STEP - .05, note - 12, .19, -.2, .7);
    if (half) horn(m, t + .012, d * STEP - .05, note - 5 - (note % 12 === 9 ? 0 : 1) * 0 - 12, .07, .3, .7);
    if (half || s >= 48) strings(m, t - .03, d * STEP, note, .22, .25, .7, { players: 4, bright: .75, attack: .12, release: .4, vibrato: .006 });
  });
  hall(m, .34, 2.4); save('open_sea_storm.wav', m.l, m.r, .80);
}
// Wind in the rigging and rain on the sea, 18 s without a seam.
function wind() {
  const n = SR * 18, make = salt => {
    const over = SR * 2, raw = new Float32Array(n + over); let low = 0, body = 0, b1 = 0, b2 = 0, w1 = 0, w2 = 0, hp = 0;
    for (let i = 0; i < raw.length; i++) {
      const u = i / n * TAU, gust = .6 + .24 * sin(u * 3 + salt) + .16 * sin(u * 7 + salt * 2.1), x = noise();
      low += (x - low) * .025; body += (low - body) * .3;
      const f = 2 * sin(PI * (330 + 230 * gust + 40 * sin(u * 13)) / SR); b1 += f * b2; b2 += f * (x - b1 - .10 * b2);
      const g = 2 * sin(PI * (760 + 330 * gust) / SR); w1 += g * w2; w2 += g * (x - w1 - .035 * w2);
      hp += (x - hp) * .35; const rain = (x - hp) * (.10 + .03 * sin(u * 5)) + (rnd() > .9985 ? noise() * .30 : 0);
      raw[i] = body * 4.6 * gust + b2 * .055 * gust * gust + w2 * .010 * pow(gust, 3) + rain;
    }
    const out = raw.slice(0, n); for (let i = 0; i < over; i++) { const k = i / over; out[i] = raw[i] * sin(k * PI / 2) + raw[n + i] * cos(k * PI / 2); } return out;
  };
  save('open_sea_wind.wav', make(0), make(2.4), .6);
}
function thunder() {
  const n = SR * 6, a = new Float32Array(n), claps = Array.from({ length: 13 }, (_, i) => [i ? pow(rnd(), 1.5) * 3.2 : .02, i ? .25 + rnd() * .6 : 1, .16 + rnd() * .55]); let l1 = 0, l2 = 0, l3 = 0;
  for (let i = 0; i < n; i++) {
    const t = i / SR; let e = 0; for (const [s, v, d] of claps) if (t > s) e += v * exp(-(t - s) / d) * (1 - exp(-(t - s) * 60));
    const x = noise(), cut = .012 + .20 * exp(-t * 3.2); l1 += (x - l1) * cut; l2 += (l1 - l2) * cut * 1.5; l3 += (l2 - l3) * .002;
    a[i] = (l2 - l3) * e / Math.sqrt(cut) * min(1, (n - i) / SR);
  }
  save('thunder.wav', a, null, .85);
}
const only = process.argv[2]; for (const [id, make] of Object.entries({ calm, storm, wind, thunder })) if (!only || only === id) make();
