// Original score of the last sea, synthesised from nothing.
//   node tools/abyss_score.mjs [names]  -> assets/audio/abyss_{depths,eel,battle,fury,wonder,chase,victory,farewell}.wav
// One melody runs through all of it: the song of the mermaid (mermaid_song.mjs).
// battle and fury have one length and one harmony: the game adds the second to the first.
import { writeFileSync } from "node:fs";
const SR = 24000, { sin, cos, exp, pow, PI, floor, min, max, tanh, abs, round, sqrt } = Math, TAU = 2 * PI;
let seed = 4711; const rnd = () => (seed = (seed * 1664525 + 1013904223) >>> 0) / 4294967296, noise = () => rnd() * 2 - 1;
const hz = m => 440 * pow(2, (m - 69) / 12), step = (a, b, x) => { const t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const TABLE = Float32Array.from({ length: 65536 }, (_, i) => sin(TAU * i / 65536)), wave = x => TABLE[(x * 65536) & 65535];

class Mix {
  constructor(seconds) { const n = this.n = round(seconds * SR); for (const k of ["l", "r", "sl", "sr"]) this[k] = new Float32Array(n); }
  // Everything wraps, tails included: a loop has no seam to hide.
  add(i, v, a, b, wet) { const k = ((i % this.n) + this.n) % this.n; this.l[k] += v * a; this.r[k] += v * b; this.sl[k] += v * a * wet; this.sr[k] += v * b * wet; }
}
const sides = pan => [cos((pan + 1) * PI / 4), sin((pan + 1) * PI / 4)];
const even = a => { const s = sqrt(a.reduce((m, v) => m + v * v, 0)); return a.map(v => v / s); };
const partials = (f, most, make) => even(Array.from({ length: max(1, min(most, floor(SR * .44 / f))) }, (_, h) => make(h + 1, (h + 1) * f)));
const bump = (x, c, w) => exp(-pow((x - c) / w, 2));

/** Many players on one note. `soft` and `hard` are the overtones of a quiet and of a loud sound. */
function section(m, at, len, note, level, pan, wet, o) {
  const { players = 3, soft, hard = null, attack = .5, release = .8, vibrato = .0035, late = .4, swell = 0, spread = .6, detune = .0022, air = 0, slide = 0 } = o, f = hz(note), n = round((len + release) * SR), start = round(at * SR), top = soft.length;
  for (let p = 0; p < players; p++) {
    const tune = 1 + (p - (players - 1) / 2) * detune + noise() * .0007, rate = 4.7 + rnd() * .9, turn = rnd(), [a, b] = sides(max(-1, min(1, pan + (p / max(1, players - 1) - .5) * spread * (players > 1))));
    const from = Array.from({ length: top }, () => rnd()); let ph = rnd(), low = 0;
    for (let i = 0; i < n; i++) {
      const t = i / SR, env = (1 - exp(-t * 3.2 / attack)) * (t > len ? exp(-(t - len) * 4.6 / release) : 1) * (1 + swell * sin(PI * min(1, t / len))) * min(1, (n - i) / 400);
      ph += f * tune * (1 + vibrato * wave(rate * t + turn) * min(1, t / late) + slide * exp(-t * 14)) / SR; ph -= floor(ph);
      let v = 0; const blow = hard ? min(1, env * (.62 + .5 * exp(-t * 4))) : 0;
      for (let h = 0; h < top; h++) v += (hard ? soft[h] + (hard[h] - soft[h]) * blow : soft[h]) * wave(ph * (h + 1) + from[h]);
      if (air) { low += (noise() - low) * .3; v += low * air; }
      m.add(start + i, v * env * level / sqrt(players), a, b, wet);
    }
  }
}
const bowed = (f, bright) => partials(f, 14, (h, x) => pow(h, -1.0) * pow(bright, h * .5) * (1 + .8 * bump(x, 480, 180) + .5 * bump(x, 1500, 500)));
const strings = (m, at, len, note, level, pan, wet, o = {}) => section(m, at, len, note, level, pan, wet, { players: 4, soft: bowed(hz(note), o.bright ?? .62), ...o });
const bow = (m, at, note, level, pan, wet, len = .11) => strings(m, at, len, note, level, pan, wet, { players: 2, attack: .03, release: .14, bright: .8, vibrato: 0 });
const cello = (m, at, len, note, level, pan, wet, o = {}) => section(m, at, len, note, level, pan, wet, { players: 1, soft: bowed(hz(note), .74), attack: .22, release: .5, vibrato: .0062, late: .7, swell: .35, air: .03, slide: -.012, ...o });
const brass = (m, at, len, note, level, pan, wet, o = {}) => { const f = hz(note); section(m, at, len, note, level, pan, wet, { players: 3, attack: .09, release: .28, vibrato: .002, detune: .003, slide: -.02, soft: partials(f, 16, h => pow(h, -1.7)), hard: partials(f, 16, (h, x) => pow(h, -.55) * exp(-x / 3600)), ...o }); };
const choir = (m, at, len, note, level, pan, wet, o = {}) => { const f = hz(note), ah = o.ah ?? 1; section(m, at, len, note, level, pan, wet, { players: 5, attack: .35, release: .9, vibrato: .0068, late: .3, detune: .0036, spread: 1.2, air: .05, soft: partials(f, 20, (h, x) => pow(h, -.75) * (.06 + ah * (bump(x, 680, 190) + .75 * bump(x, 1120, 240) + .25 * bump(x, 2700, 500)) + (1 - ah) * (bump(x, 340, 150) + .35 * bump(x, 800, 200)))), ...o }); };
function piano(m, at, note, level, pan, wet, hold = 5) {
  const f = hz(note), n = round(min(hold, 7) * SR), start = round(at * SR), [a, b] = sides(pan), P = [];
  for (let h = 1; h <= 12 && h * f < SR * .44; h++) for (const d of [-.0004, .0005]) P.push([h * f * sqrt(1 + .00035 * h * h) * (1 + d), pow(h, -1.25) * exp(-h * .13), (.35 + h * .34) * pow(f / 220, .45), rnd()]);
  let low = 0; for (let i = 0; i < n; i++) { const t = i / SR; low += (noise() - low) * .12; let v = low * exp(-t * 60) * .8; for (const [x, g, d, q] of P) v += wave(x * t + q) * g * (.75 * exp(-t * d * 1.7) + .25 * exp(-t * d * .4)); m.add(start + i, v * level * min(1, i / 50) * step(0, .35, (n - i) / SR), a, b, wet); }
}
function drum(m, at, f, level, pan, wet, ring = .4, snap = .35, drop = .7) {
  const start = round(at * SR), n = round(ring * 6 * SR), [a, b] = sides(pan); let ph = 0, low = 0;
  for (let i = 0; i < n; i++) { const t = i / SR; ph += f * (1 + drop * exp(-t * 28)) / SR; low += (noise() - low) * .3; m.add(start + i, (wave(ph) * exp(-t / ring) + .45 * wave(ph * 1.59) * exp(-t / ring * 2.3) + .22 * wave(ph * 2.3) * exp(-t / ring * 4) + low * snap * 2.2 * exp(-t * 34)) * level * min(1, (n - i) / 500), a, b, wet); }
}
const boom = (m, at, level, f = 41) => drum(m, at, f, level, 0, .9, .75, .5, .9);
const taiko = (m, at, level, pan = 0, f = 78) => drum(m, at, f * (1 + noise() * .015), level, pan, .6, .26, .6);
function metal(m, at, level, pan, wet, base = 320, ring = .5) { const start = round(at * SR), n = round(ring * 6 * SR), [a, b] = sides(pan); for (let i = 0; i < n; i++) { const t = i / SR; let v = 0; [1, 2.41, 3.93, 5.43, 7.2].forEach((k, j) => { if (k * base < SR * .45) v += wave(k * base * t + j * .3) * exp(-t / ring * (1 + j * .7)) / (1 + j * .6); }); m.add(start + i, v * level * min(1, i / 20), a, b, wet); } }
function wash(m, at, rise, fall, level, wet, dark = .5) { const start = round(at * SR), n = round((rise + fall) * SR); let lp = 0, hp = 0; for (let i = 0; i < n; i++) { const t = i / SR, e = t < rise ? pow(t / rise, 2.4) : exp(-(t - rise) * 3.6 / fall); lp += (noise() - lp) * dark; hp += (lp - hp) * .12; const [a, b] = sides(sin(t * 1.3) * .5); m.add(start + i, (lp - hp) * e * level * min(1, (n - i) / 800), a, b, wet); } }

/** Feedback delay network; the second pass leaves the tail of a loop in its beginning. */
function hall(m, amount, seconds) {
  const size = [1031, 1327, 1523, 1871, 2053, 2311, 2539, 2803].map(s => round(s * 1.25)), line = size.map(s => new Float32Array(s)), at = size.map(() => 0), low = size.map(() => 0), keep = size.map(s => pow(.001, s / SR / seconds)), v = new Float32Array(8);
  for (let pass = 0; pass < 2; pass++) for (let i = 0; i < m.n; i++) {
    let sum = 0; for (let k = 0; k < 8; k++) { low[k] += (line[k][at[k]] - low[k]) * .5; v[k] = low[k]; sum += v[k]; } sum *= .25;
    for (let k = 0; k < 8; k++) { line[k][at[k]] = (k % 2 ? m.sr[i] : m.sl[i]) * .5 + (v[k] - sum) * keep[k]; at[k] = (at[k] + 1) % size[k]; }
    if (pass) { m.l[i] += (v[0] + v[2] - v[5] + v[6]) * amount; m.r[i] += (v[1] + v[3] - v[4] + v[7]) * amount; }
  }
}
function save(name, m, peak, drive = 1.4, fade = 0) {
  const ch = [m.l, m.r], out = Buffer.alloc(44 + m.n * 4); let rms = 0;
  // No rumble below 42 Hz: it only eats the loudness.
  for (const c of ch) { let lo = 0; const k = 1 - exp(-TAU * 42 / SR); for (let i = max(0, m.n - SR); i < m.n; i++) lo += (c[i] - lo) * k; for (let i = 0; i < m.n; i++) { lo += (c[i] - lo) * k; c[i] -= lo; } }
  const loud = []; for (let i = 0; i < m.n; i += 400) { let s = 0; for (let k = i; k < min(m.n, i + 400); k++) s = max(s, abs(m.l[k]), abs(m.r[k])); loud.push(s); } loud.sort((a, b) => a - b);
  const top = loud[floor(loud.length * .985)], g = drive / top;
  out.write("RIFF", 0); out.writeUInt32LE(out.length - 8, 4); out.write("WAVEfmt ", 8); out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(2, 22); out.writeUInt32LE(SR, 24); out.writeUInt32LE(SR * 4, 28); out.writeUInt16LE(4, 32); out.writeUInt16LE(16, 34); out.write("data", 36); out.writeUInt32LE(m.n * 4, 40);
  for (let i = 0; i < m.n; i++) for (let c = 0; c < 2; c++) { const x = tanh(ch[c][i] * g) * peak * (fade ? step(0, fade, (m.n - i) / SR) : 1); rms += x * x; out.writeInt16LE(round(x * 32767), 44 + i * 4 + c * 2); }
  writeFileSync(new URL(`../assets/audio/${name}.wav`, import.meta.url), out); console.log(name, (m.n / SR).toFixed(1), "s, rms", (10 * Math.log10(rms / m.n / 2)).toFixed(1), "dB");
}

// Bass, then the chord in the middle of the keyboard.
const C = { Dm: [38, 57, 62, 65], C: [36, 55, 60, 64], F: [41, 57, 60, 65], Bb: [34, 58, 62, 65], Gm: [31, 55, 58, 62], A: [33, 57, 61, 64], Eb: [39, 55, 58, 63], D: [38, 57, 62, 66], Am: [33, 57, 60, 64] };
// The song: [note, beats]. Two lines of sixteen beats.
const SONG = [[62, 1.5], [65, .5], [69, 2], [67, 1], [65, 1], [64, 2], [60, 1.5], [62, .5], [65, 2], [64, 1], [60, 1], [62, 2], [69, 1.5], [72, .5], [74, 2], [72, 1], [69, 1], [67, 2], [65, 1], [67, 1], [69, 1.5], [65, .5], [64, 1], [60, 1], [62, 2]];
const sing = (tune, at, beat, play) => { for (const [n, b] of tune) { if (n) play(at, b * beat, n); at += b * beat; } return at; };
const MAKE = {};

// --- The guard: 4/4, 133 beats a minute, 40 bars -----------------------------
const BEAT = .45, BAR = BEAT * 4, S = BEAT / 4;
// Two halves of every bar.
const WAR = ["Dm", "Dm", "Dm", "Dm", "Bb", "C", "Dm", "A"].map(c => [c, c]), TALE = [["Dm", "Dm"], ["C", "C"], ["F", "F"], ["C", "Dm"], ["Dm", "Dm"], ["C", "Gm"], ["Bb", "F"], ["C", "Dm"]], DREAD = ["Bb", "C", "Dm", "Dm", "Bb", "Gm", "Eb", "A"].map(c => [c, c]);
const BATTLE = [...WAR, ...TALE, ...TALE, ...DREAD, ...TALE], ACCENT = { 0: 1, 3: .8, 6: .9, 8: .75, 11: .8, 14: .9 };
MAKE.battle = () => {
  const m = new Mix(BAR * 40);
  BATTLE.forEach((pair, bar) => {
    const t = bar * BAR, part = floor(bar / 8), slow = part === 3, last = bar % 4 === 3;
    for (let s = 0; s < 16; s++) {
      const c = C[pair[floor(s / 8)]], r = c[0], at = t + s * S, hard = ACCENT[s] ?? .42, up = [0, 0, 12, 0, 0, 7, 0, 12, 0, 0, 12, 0, 0, 7, 12, 7][s], root = r < 36 ? r + 12 : r;
      if (!slow || s % 2 === 0) { bow(m, at, root + up, .30 * hard, -.45, .25); bow(m, at, root + up + 12, .17 * hard, .45, .3); }
      if (ACCENT[s] && (!slow || s % 8 === 0)) { brass(m, at, S * 1.5, root, .30 * hard, .15, .35, { attack: .03, release: .12 }); brass(m, at, S * 1.6, root - 12, .34 * hard, -.1, .3, { attack: .03, release: .14, players: 2 }); }
      if (!slow && [3, 8, 11, 14].includes(s)) taiko(m, at, .55 * hard, s % 3 ? .35 : -.35);
      if (last && s >= 10) taiko(m, at, .3 + (s - 10) * .09, (s - 12.5) * .2, 96 - (s - 10) * 3);
    }
    boom(m, t, .95); if (!slow) { boom(m, t + 6 * S, .6, 47); drum(m, t + 4 * S, 150, .34, .1, .6, .1, 1.5); drum(m, t + 12 * S, 150, .4, .1, .6, .1, 1.5); } else { boom(m, t + 8 * S, .7); taiko(m, t + 14 * S, .5, .3, 62); taiko(m, t + 15 * S, .6, -.3, 62); }
    pair.forEach((name, half) => { const c = C[name]; for (let k = 1; k < 4; k++) strings(m, t + half * BAR / 2, BAR / 2 - .05, c[k], part ? .10 : .07, -.5 + k * .28, .7, { attack: .2, release: .35, bright: .6 }); });
    if (bar % 8 === 0) { wash(m, t - 1.3, 1.3, 2.2, .8, .7); metal(m, t, .12, .3, .8, 260, .8); }
  });
  // First the horns alone, then with the violins, at the end everybody.
  const horns = g => (at, len, n) => { brass(m, at, len * .93, n, .34 * g, -.3, .6, { attack: .08 }); brass(m, at, len * .93, n - 12, .30 * g, .25, .6, { attack: .08 }); };
  sing(SONG, 8 * BAR, BEAT, horns(1));
  sing(SONG, 16 * BAR, BEAT, (at, len, n) => { horns(.8)(at, len, n); strings(m, at, len * .95, n + 12, .24, -.2, .7, { attack: .07, release: .25, bright: .8 }); });
  sing(SONG, 32 * BAR, BEAT, (at, len, n) => { horns(1.1)(at, len, n); strings(m, at, len * .95, n + 12, .30, -.2, .7, { attack: .06, release: .25, bright: .84 }); brass(m, at, len * .9, n + 12, .15, .4, .7, { attack: .05, players: 2 }); });
  // The dread: long low brass against a slow choir.
  DREAD.forEach(([name], i) => { const c = C[name], t = (24 + i) * BAR; brass(m, t, BAR * .95, c[0] < 36 ? c[0] + 12 : c[0], .42, 0, .6, { attack: .3, release: .4 }); brass(m, t, BAR * .95, c[1], .22, .4, .6, { attack: .3, release: .4 }); for (const k of [1, 2, 3]) choir(m, t, BAR, c[k], .17, -.4 + k * .25, .9); });
  hall(m, .34, 1.9); save("abyss_battle", m, .88, 1.15);
};
// Comes on top when the chains begin to break.
MAKE.fury = () => {
  const m = new Mix(BAR * 40);
  BATTLE.forEach((pair, bar) => {
    const t = bar * BAR, slow = floor(bar / 8) === 3;
    pair.forEach((name, half) => {
      const c = C[name], at = t + half * BAR / 2;
      // The choir calls in two syllables to a half of a bar.
      for (const k of [1, 2, 3]) { choir(m, at, BEAT * 1.35, c[k] + 12, .20, -.5 + k * .3, .9, { attack: .05, release: .35 }); choir(m, at + BEAT * 1.5, BEAT * .4, c[k] + 12, .16, -.5 + k * .3, .9, { attack: .04, release: .25 }); }
      choir(m, at, BAR / 2, c[1] - 12, .20, .1, .7, { attack: .08, release: .3 });
      if (!slow) for (let s = 0; s < 8; s++) bow(m, at + s * S, [c[1], c[2], c[3], c[2], c[1] + 12, c[3], c[2], c[3]][s] + 12, s % 3 ? .10 : .17, .5, .4, .08);
    });
    for (let s = 0; s < 16; s++) { const loud = s % 4 === 0 ? .26 : s % 2 ? .10 : .16; taiko(m, t + s * S, loud, s % 2 ? .55 : -.55, 118); }
    metal(m, t, .17, -.5, .6, 410, .22); metal(m, t + 8 * S, .13, .5, .6, 470, .2); if (bar % 2) metal(m, t + 14 * S, .11, .2, .6, 540, .16);
    if (bar % 4 === 0) wash(m, t, .02, 1.6, .55, .7);
  });
  hall(m, .36, 2.1); save("abyss_fury", m, .80, 1.15);
};

// --- The eels: something winds in the dark. 24 bars of 2 s -------------------
MAKE.eel = () => {
  const B = 2, m = new Mix(B * 24), ROOT = [38, 38, 39, 38, 38, 41, 39, 37];
  for (let bar = 0; bar < 24; bar++) {
    const t = bar * B, r = ROOT[bar % 8], part = floor(bar / 8), q = B / 12;
    // Twelve to the bar, in threes and twos: it never stands quite firm.
    [0, 1, 0, 7, 6, 0, 1, 0, 12, 7, 6, 1].forEach((n, s) => { const hit = [0, 3, 6, 8, 10].includes(s); bow(m, t + s * q, r + n, hit ? .34 : .17, -.3, .3); if (part) bow(m, t + s * q, r + n + 12, hit ? .2 : .1, .4, .35); });
    for (const s of [0, 3, 6, 8, 10]) taiko(m, t + s * q, s ? .45 : .7, s % 4 ? .3 : -.3, s ? 88 : 66);
    boom(m, t, .8); if (part === 2) boom(m, t + 6 * q, .6, 48);
    strings(m, t, B, r + 12, .11, -.4, .7, { attack: .5, swell: .6 }); strings(m, t, B, r + 18 + (bar % 2), .09, .4, .8, { attack: .8, swell: .8 });
    if (bar % 4 === 3) { brass(m, t + 6 * q, q * 2.4, r, .4, 0, .5, { attack: .03 }); brass(m, t + 9 * q, q * 2.6, r + 1, .46, 0, .5, { attack: .03 }); wash(m, t + .6, 1.4, .8, .5, .6); }
    if (part === 2) { choir(m, t, B, r + 24, .13, -.3, .9, { attack: .5 }); choir(m, t, B, r + 30, .09, .3, .9, { attack: .7 }); }
  }
  // Fragments of the song, bent out of shape.
  for (const from of [8, 16]) sing([[62, 3], [65, 1], [68, 4], [67, 2], [65, 2], [63, 4], [62, 2], [63, 2], [68, 4], [67, 2], [63, 2], [62, 4]], from * B, B / 4, (at, len, n) => { brass(m, at, len * .9, n, from > 8 ? .32 : .25, .2, .7, { attack: .12 }); if (from > 8) strings(m, at, len, n + 12, .2, -.3, .8, { attack: .1, slide: -.05 }); });
  hall(m, .36, 2.2); save("abyss_eel", m, .84, 1.15);
};

// --- The way down: 12 chords of 6 s -----------------------------------------
MAKE.depths = () => {
  const B = 6, WAY = ["Dm", "Bb", "Gm", "A", "Dm", "F", "C", "Gm", "Bb", "F", "Eb", "A"], m = new Mix(B * 12);
  WAY.forEach((name, i) => {
    const c = C[name], t = i * B, more = .75 + .25 * sin(PI * i / 11), low = c[0] < 36 ? c[0] + 12 : c[0];
    strings(m, t - .6, B + .4, low - 12 < 26 ? low : low - 12, .30, 0, .5, { attack: 1.6, release: 2, bright: .5, swell: .4 }); strings(m, t - .6, B + .4, low, .20, -.3, .6, { attack: 1.6, release: 2, swell: .4 });
    for (const k of [1, 2, 3]) { choir(m, t - .8, B + .6, c[k], .15 * more, -.6 + k * .3, 1, { attack: 2, release: 2.2, ah: .25, swell: .5 }); if (i > 3) strings(m, t - .8, B + .6, c[k] + 12, .05 * more, .6 - k * .3, 1, { attack: 2.2, release: 2.2, bright: .5, swell: .6 }); }
    boom(m, t, .75, 36); taiko(m, t + 4.5, .22, -.4, 52); taiko(m, t + 4.9, .16, .4, 52);
    if (i % 2) metal(m, t + 3, .05, i % 4 > 1 ? .6 : -.6, 1, 880, 1.6);
    brass(m, t, 3.2, low, .17, .1, .8, { attack: 1.2, release: 1.4 });
  });
  sing([[62, 3], [65, 1], [69, 4], [67, 2], [65, 2], [64, 4]], 24, .75, (at, len, n) => brass(m, at, len * .95, n, .20, -.35, 1, { attack: .25, release: .6 }));
  sing([[69, 3], [72, 1], [74, 4], [72, 2], [69, 2], [67, 4], [65, 2], [67, 2], [69, 3], [65, 1], [64, 4]], 48, .75, (at, len, n) => { cello(m, at, len, n - 12, .26, .25, .9); strings(m, at, len, n, .13, -.3, 1, { attack: .4 }); });
  hall(m, .5, 3.6); save("abyss_depths", m, .74, 1.35);
};

// --- The islet wakes: the cut to the surface 1.5, the eye 5.6, it swims 8 ----
MAKE.wonder = () => {
  const m = new Mix(21);
  strings(m, 0, 5.4, 38, .3, 0, .6, { attack: 2, swell: .3 }); strings(m, 1.5, 4.2, 57, .12, -.3, .9, { attack: 2.4, swell: .5 }); strings(m, 2.5, 3.2, 64, .10, .3, .9, { attack: 2.4 }); wash(m, 2.8, 2.8, 2.4, .7, .8);
  boom(m, 5.6, .8); [[5.6, "Bb", 2.5], [8.05, "D", 2.5], [10.5, "C", 1.9], [12.35, "Gm", 1.6], [13.9, "D", 3]].forEach(([t, name, len], i) => {
    const c = C[name], g = i ? 1 : .6, low = c[0] < 36 ? c[0] + 12 : c[0]; if (i) boom(m, t, .8);
    strings(m, t, len, low, .3 * g, -.2, .7, { attack: .4 }); brass(m, t, len * .95, low, .26 * g, .2, .8, { attack: .3, release: .7 });
    for (const k of [1, 2, 3]) { strings(m, t, len, c[k] + 12, .14 * g, -.5 + k * .25, .9, { attack: .5 }); choir(m, t, len, c[k] + (k < 3 ? 12 : 0), .18 * g, .5 - k * .25, 1, { attack: .4, ah: i ? 1 : .2 }); brass(m, t, len * .95, c[k], .13 * g, 0, .8, { attack: .35, release: .7 }); }
  });
  wash(m, 6.6, 1.45, 2.6, .9, .8); sing([[62, 1.5], [66, .5], [69, 2], [67, 1], [66, .5], [64, 1.5], [62, 1], [67, 1], [69, 3]], 8.05, .61, (at, len, n) => { brass(m, at, len * .95, n, .34, -.2, .8, { attack: .1 }); strings(m, at, len, n + 12, .28, .2, .9, { attack: .12 }); });
  for (let i = 0; i < 12; i++) metal(m, 5.7 + i * .19, .035, sin(i), 1, hz([74, 77, 81, 86][i % 4] + 12 * (i > 7)), .9);
  hall(m, .46, 3); save("abyss_wonder", m, .84, 1.5, 1.6);
};

// --- The pearl: 3.4 s of dread, then jerk after jerk, 1.3 s apart -------------
MAKE.chase = () => {
  const m = new Mix(43), K = 1.3, FROM = 4.15, q = K / 8;
  strings(m, 0, 3.9, 38, .34, 0, .6, { attack: 1.5, swell: .5 }); [57, 58, 63, 64].forEach((n, i) => strings(m, .5 + i * .6, 3.4 - i * .6, n + 12, .10 + i * .02, -.5 + i * .3, .9, { attack: 1.4, vibrato: .009 })); choir(m, 1.2, 2.7, 50, .22, 0, 1, { attack: 2, ah: .1 }); wash(m, .6, 3.4, 1.6, 1.1, .7);
  const WAY = [...TALE.flat(), "Bb", "C", "Dm", "F", "Gm", "Eb", "A"];
  WAY.forEach((name, i) => {
    const c = C[name], t = FROM + i * K, g = min(1.1, .85 + .04 * i), low = c[0] < 36 ? c[0] + 12 : c[0];
    boom(m, t, 1.1 * g, 38); metal(m, t, .12 * g, .2, .7, 230, .5); for (let s = 0; s < 8; s++) { bow(m, t + s * q, low + [0, 12, 7, 12, 0, 12, 7, 13][s], (s % 2 ? .2 : .32) * g, -.4, .3); bow(m, t + s * q, c[1 + s % 3] + 12, (s % 4 ? .13 : .22) * g, .4, .4); if (s > 2) taiko(m, t + s * q, (.16 + .06 * s) * g, s % 2 ? .4 : -.4, 100 - s * 4); }
    brass(m, t, K * .5, low, .42 * g, 0, .5, { attack: .03 }); brass(m, t, K * .5, low - 12, .42 * g, 0, .5, { attack: .03 });
    for (const k of [1, 2, 3]) { choir(m, t, K * .92, c[k] + (i > 3 ? 12 : 0), .19 * g, -.5 + k * .3, .9, { attack: .06, release: .3 }); brass(m, t, K * .7, c[k], .13 * g, .4 - k * .2, .6, { attack: .05 }); }
  });
  // The pull itself lasts some nine seconds, longer only from high above.
  sing(SONG, FROM, K / 2, (at, len, n) => { brass(m, at, len * .93, n, .36, -.25, .7, { attack: .06 }); strings(m, at, len * .95, n + 12, .30, .25, .8, { attack: .07, bright: .8 }); });
  const t = FROM + WAY.length * K; boom(m, t, 1.3, 34); for (const n of [26, 38, 45, 50]) brass(m, t, 2.2, n, .32, 0, .8, { attack: .04, release: 1.6 }); for (const n of [62, 65, 69]) choir(m, t, 2.2, n, .25, 0, 1, { attack: .05, release: 2 });
  hall(m, .36, 2.4); save("abyss_chase", m, .9, 1.2, 3);
};

MAKE.victory = () => {
  const m = new Mix(8); [[0, "Bb", .55], [.6, "C", .55], [1.2, "D", 3.2]].forEach(([t, name, len]) => { const c = C[name], low = c[0] < 36 ? c[0] + 12 : c[0]; boom(m, t, .9); brass(m, t, len, low, .4, 0, .6); for (const k of [1, 2, 3]) { brass(m, t, len, c[k], .24, -.4 + k * .2, .7); choir(m, t, len, c[k] + 12, .2, .4 - k * .2, 1, { attack: .08, release: 1.4 }); strings(m, t, len, c[k] + 12, .14, 0, .9, { attack: .1, release: 1.2 }); } });
  wash(m, .1, 1.1, 2.6, .9, .8); hall(m, .42, 2.8); save("abyss_victory", m, .8, 1.5, 1.4);
};

// --- The father: beats of abyss_finale.gd --------------------------------------
// The pull 17, he lets go 40, the lamp again 48.5, its name 51.5, the deck 58.
// Then the song is played to its end over the quiet sea.
MAKE.farewell = () => {
  const m = new Mix(91), pad = (t, len, c, g, o = {}) => { for (const k of [1, 2, 3]) strings(m, t, len, c[k], g, -.5 + k * .28, .9, { attack: 1.3, release: 1.6, bright: .5, swell: .3, ...o }); strings(m, t, len, c[0] < 36 ? c[0] + 12 : c[0], g * 1.5, 0, .7, { attack: 1.2, release: 1.6, bright: .5, ...o }); };
  const broken = (t, beat, name, g, n = 4) => { const c = C[name]; [c[0] < 36 ? c[0] + 12 : c[0], c[1], c[2], c[3], c[2], c[1], c[2], c[3]].slice(0, n * 2).forEach((k, i) => piano(m, t + i * beat / 2, k, g * (i ? .55 : 1), -.15 + i * .05, .5)); };
  const A = [["Dm", 4], ["Bb", 4], ["Gm", 4], ["A", 4]], turn = (x, t, beat, play) => x.forEach(([c, b]) => { play(t, b * beat, c); t += b * beat; });
  // He is alone with his lamp: a piano, one note at a time.
  turn(A, 1, 1, (t, len, c) => { broken(t, 1, c, .30); pad(t - .3, len + .2, C[c], .045); });
  sing([[62, 3], [65, 1], [69, 4], [67, 2], [65, 2], [64, 4]], 1, 1, (t, len, n) => piano(m, t, n + 12, .46, .15, .7, len + 2));
  // The pull: the cello begins, everybody follows, and it grows until the hands part.
  const b = 23 / 24; turn([["F", 4], ["Bb", 4], ["Am", 4], ["Dm", 4], ["Bb", 2], ["C", 2], ["Dm", 2], ["A", 2]], 17, b, (t, len, c) => { const g = step(15, 40, t); pad(t - .1, len, C[c], .09 + .13 * g, { attack: .7, bright: .5 + .2 * g }); if (t > 27) for (const k of [1, 2, 3]) choir(m, t, len, C[c][k] + 12, .05 + .16 * g, .5 - k * .25, 1, { attack: .7 }); if (t < 30) broken(t, b, c, .26, len > 3 ? 4 : 2); if (t > 31) { boom(m, t, .35 + .4 * g); brass(m, t, len, C[c][1], .05 + .12 * g, .2, .8, { attack: .6 }); } });
  sing([[60, 3], [62, 1], [65, 4], [64, 2], [60, 2], [62, 4], [69, 2], [72, 2], [74, 3.7]], 17, b, (t, len, n) => { const g = step(17, 38, t); cello(m, t, len, n - (t < 32 ? 0 : 12), .36 + .1 * g, .15, .8); strings(m, t, len, n + 12, .06 + .27 * g, -.25, .9, { attack: .2, bright: .6 + .15 * g, vibrato: .005 }); });
  // His hand is gone. Nothing but one high note, and it dies too.
  strings(m, 40.1, 3.6, 86, .07, 0, 1, { attack: .05, release: 3, bright: .4, players: 2 }); piano(m, 42.6, 38, .28, 0, .8, 7); piano(m, 45.4, 62, .20, .1, .9, 5);
  // The lamp burns again.
  const q = 1.08, T = 48.5; metal(m, T, .05, .2, 1, 1174, 2);
  turn([["Dm", 4], ["Bb", 4], ["Gm", 4], ["A", 4], ["F", 4], ["Bb", 4], ["C", 2], ["A", 2], ["Dm", 6]], T, q, (t, len, c) => { const g = step(50, 56, t) * (1 - .75 * step(68, 84, t)); broken(t, q, c, .30 - .1 * step(66, 84, t), len > 3 ? 4 : 2); pad(t - .3, len + .2, C[c], .05 + .10 * g); if (g > .4) for (const k of [2, 3]) choir(m, t, len, C[c][k], .07 * g, 0, 1, { attack: 1.2, ah: .1 }); });
  sing([[62, 3], [65, 1], [69, 4], [67, 2], [65, 2], [64, 4], [60, 3], [62, 1], [65, 4], [64, 2], [61, 2], [62, 6]], T, q, (t, len, n) => { const g = 1 - .45 * step(66, 84, t); cello(m, t, len, n, .42 * g, .1, .85); if (t > 51 && t < 70) strings(m, t, len, n + 12, .15, -.3, .95, { attack: .3 }); if (t > 65) piano(m, t, n + 12, .24, .2, .8, len + 2.5); });
  piano(m, T + 34 * q, 38, .26, 0, .8, 7); piano(m, T + 34 * q + .5, 69, .16, .1, .9, 6); piano(m, T + 34 * q + 1.1, 74, .15, .2, .9, 6);
  hall(m, .46, 3.4); save("abyss_farewell", m, .82, 1.25, 4);
};
const want = process.argv.slice(2); for (const k in MAKE) if (!want.length || want.includes(k)) MAKE[k]();
