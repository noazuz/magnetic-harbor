// The song in the labyrinth and the pull of the pearl.
//
//   node tools/mermaid_song.mjs   -> assets/audio/mermaid_song.wav, pearl_pull.wav,
//                                 mine_beep.wav, mine_blast.wav
//
// One wordless voice: a glottal wave through the formants of "ah" and "oo", a
// slow vibrato, breath, and the long echo of a flooded cave. Every note and its
// echo wrap round the end of the tape, so the loop has no seam.
import { writeFileSync } from "node:fs";
const RATE = 24000, { sin, cos, exp, PI, max, min, floor, tanh, random } = Math, TAU = 2 * PI;
let seed = 17; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647 * 2 - 1;
const mix = (a, b, t) => a + (b - a) * t, step = (a, b, x) => { const t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const save = (name, left, right, peak) => {
  const n = left.length, most = max(...[left, right].map(c => c.reduce((m, v) => max(m, Math.abs(v)), 0))), out = Buffer.alloc(44 + n * 4);
  out.write("RIFF", 0); out.writeUInt32LE(36 + n * 4, 4); out.write("WAVEfmt ", 8); out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(2, 22);
  out.writeUInt32LE(RATE, 24); out.writeUInt32LE(RATE * 4, 28); out.writeUInt16LE(4, 32); out.writeUInt16LE(16, 34); out.write("data", 36); out.writeUInt32LE(n * 4, 40);
  for (let i = 0; i < n; i++) { out.writeInt16LE(Math.round(left[i] / most * peak * 32767), 44 + i * 4); out.writeInt16LE(Math.round(right[i] / most * peak * 32767), 46 + i * 4); }
  writeFileSync(new URL("../assets/audio/" + name, import.meta.url), out); console.log(name, (n / RATE).toFixed(1) + " s");
};
/** Echo with feedback on a ring: the tail of the tape falls on its beginning. */
const cave = (dry, shift, ring = true) => {
  const n = dry.length, wet = new Float64Array(n);
  for (const [t, g] of [[.0297, .84], [.0371, .83], [.0411, .82], [.0437, .81], [.0611, .80]]) {
    const d = floor((t + shift) * RATE), buf = new Float64Array(n); let low = 0;
    for (let lap = 0; lap < (ring ? 2 : 1); lap++) for (let i = 0; i < n; i++) { const from = i - d, back = from >= 0 ? buf[from] : ring ? buf[from + n] : 0; low += (back - low) * .55; buf[i] = dry[i] + low * g; }
    for (let i = 0; i < n; i++) wet[i] += buf[i] * .2;
  }
  let a = wet;
  for (const [t, g] of [[.0051, .7], [.0127, .7], [.0193, .6]]) { const d = floor((t + shift * .3) * RATE), b = new Float64Array(n); for (let lap = 0; lap < (ring ? 2 : 1); lap++) for (let i = 0; i < n; i++) { const j = i - d, x = j >= 0 ? a[j] : ring ? a[j + n] : 0, y = j >= 0 ? b[j] : ring ? b[j + n] : 0; b[i] = -g * a[i] + x + g * y; } a = b; }
  return a;
};
// Semitones from A3, beats; D minor, the key the calm sea is written in.
const SONG = [[5, 3], [8, 1], [12, 4], [10, 2], [8, 2], [7, 4], [3, 3], [5, 1], [8, 4], [7, 2], [3, 2], [5, 6], [null, 2],
  [12, 3], [15, 1], [17, 4], [15, 2], [12, 2], [10, 4], [8, 2], [10, 2], [12, 3], [8, 1], [7, 2], [3, 2], [5, 6], [null, 2]];
const BEAT = .62, long = SONG.reduce((s, n) => s + n[1], 0) * BEAT, N = floor(long * RATE);
const voice = (detune, late, gain, low) => {
  const out = new Float64Array(N); let at = late;
  let before = SONG[0][0];
  for (const [tone, beats] of SONG) {
    const span = beats * BEAT;
    if (tone !== null) {
      const n = floor((span + .5) * RATE), from = floor(at * RATE); let ph = 0;
      const ah = step(5, 14, tone), F = [[mix(420, 760, ah), 90, 1], [mix(900, 1250, ah), 110, .55], [2750, 160, .22], [3500, 220, .10]];
      const s = F.map(() => [0, 0]);
      for (let i = 0; i < n; i++) {
        const t = i / RATE, slide = mix(before, tone, step(0, .16, t)), f = 220 * 2 ** ((slide + low + detune + .28 * step(.35, 1.2, t) * sin(TAU * 5.1 * t)) / 12);
        ph += f / RATE; ph -= floor(ph);
        let src = 0; for (let k = 1; k * f < 5200 && k < 24; k++) src += sin(TAU * ph * k) / k ** 1.35;
        src += rnd() * .05;
        let v = 0; F.forEach(([c, b, g], j) => { const r = exp(-PI * b / RATE), y = src * (1 - r) + 2 * r * cos(TAU * c / RATE) * s[j][0] - r * r * s[j][1]; s[j][1] = s[j][0]; s[j][0] = y; v += y * g; });
        out[(from + i) % N] += (v * .5 + src * .05) * gain * step(0, .22, t) * step(span + .5, span - .12, t) * (.8 + .2 * sin(PI * min(1, t / span)));
      }
      before = tone;
    }
    at += span;
  }
  return out;
};
const lead = voice(0, 0, 1, 0), far = voice(.06, .03, .34, -12), dry = lead.map((v, i) => v + far[i]);
const L = cave(dry, 0), R = cave(dry, .0013);
save("mermaid_song.wav", L.map((v, i) => v * .75 + dry[i] * .32), R.map((v, i) => v * .75 + dry[i] * .32), .8);
// The pull, beat by beat with scripts/pearl_crossing.gd: the pearl wakes, shoots off (1.4), jerks (1.8, 2.6),
// drags the hull (3.3) and tears it under (5.0); silence (7.4), the last pull (8.3), the dark (10.4).
{
  const T = 13.2, n = floor(T * RATE), a = new Float64Array(n), b = new Float64Array(n); let l1 = 0, l2 = 0, r1 = 0, r2 = 0, ph = 0, deep = 0, cr = 0, wh = 0;
  const hit = (t, w, f, d, g) => t > w ? sin(TAU * (f * (t - w) - f * .35 * (t - w) ** 2 * exp(-(t - w)))) * exp(-(t - w) * d) * g : 0;
  for (let i = 0; i < n; i++) {
    const t = i / RATE, quiet = step(7.35, 7.8, t) * step(8.32, 8.22, t);
    const surf = step(3.3, 4.7, t) * step(5.5, 5.0, t), under = step(5.0, 5.5, t) * (1 - .94 * quiet) * step(12.6, 9.6, t);
    const crash = t > 5 ? exp(-(t - 5) * 2.4) : 0, splash = [1.8, 2.6].reduce((s, w, k) => s + (t > w ? exp(-(t - w) * 4.5) * (.45 + .3 * k) : 0), 0);
    const yank = t > 8.3 ? step(8.3, 8.42, t) * exp(-(t - 8.3) * .75) : 0;
    const bright = mix(.05, .42, Math.min(1, surf * .8 + crash + splash)) * (1 - .55 * under) + .22 * yank, k = Math.min(.6, bright);
    l1 += (rnd() - l1) * k; l2 += (l1 - l2) * k; r1 += (rnd() - r1) * k; r2 += (r1 - r2) * k;
    const water = (surf * .7 + under * .75 + crash * 1.5 + splash + yank * 1.25) / Math.sqrt(k * 5) * 1.7;
    ph += (mix(146, 220, step(0, 1.4, t)) + 74 * step(1.4, 1.8, t) + 110 * step(8.1, 8.6, t)) / RATE;
    const hum = (sin(TAU * ph) + .5 * sin(TAU * ph * 1.5) + .3 * sin(TAU * ph * 2.003)) * (.13 * step(0, 1.2, t) * step(3.4, 2.4, t) + .05 * step(2.4, 3.4, t) * step(12, 9, t) + .10 * quiet + .10 * yank) * (1 + .35 * sin(TAU * mix(5, 11, step(0, 1.4, t)) * t));
    deep += (mix(62, 38, step(3, 7, t)) - 12 * step(8.4, 11, t)) / RATE;
    const drone = tanh(2.2 * (sin(TAU * deep) + .55 * sin(TAU * deep * 2.01) + .2 * sin(TAU * deep * 3.02))) * .30 * step(2.6, 4.8, t) * (1 - .85 * quiet) * step(12.8, 9.8, t);
    // Timber: slow slips of a dry bow, thickest when the hull is bent most.
    const strain = Math.min(1, step(1.8, 2.0, t) * step(3.2, 2.4, t) + .8 * step(3.4, 4.6, t) * step(6.8, 5.6, t) + .75 * quiet + .5 * yank);
    cr += (mix(17, 41, .5 + .5 * sin(t * 2.3)) + 9 * sin(t * 7.1)) / RATE; const slip = (cr % 1), creak = (exp(-slip * 11) * sin(TAU * 310 * slip * (1 + .2 * sin(t * 3)))) * .16 * strain;
    // The rush climbs into the last pull.
    wh += mix(90, 520, step(7.9, 8.6, t)) / RATE; const whoosh = sin(TAU * wh + 3 * l2) * .09 * step(8.0, 8.35, t) * step(10.2, 8.7, t);
    const boom = hit(t, 1.8, 74, 6, .55) + hit(t, 2.6, 66, 4.5, .85) + hit(t, 5.02, 52, 2.2, 1.0) + hit(t, 8.3, 44, 1.5, 1.15);
    // A heart of the deep in the silence.
    const pulse = (hit(t, 7.62, 48, 11, .4) + hit(t, 7.84, 44, 11, .28)) ;
    const both = hum + drone + creak + whoosh + boom + pulse;
    a[i] = tanh((l2 * water + both) * .9); b[i] = tanh((r2 * water + both) * .9);
  }
  const wa = cave(a, 0, false), wb = cave(b, .0013, false), end = i => step(T, T - 1.2, i / RATE);
  save("pearl_pull.wav", a.map((v, i) => (v + wa[i] * .26) * end(i)), b.map((v, i) => (v + wb[i] * .26) * end(i)), .92);
}
// A mine: the dry tick of its clockwork, and the thump of the water when it goes.
{
  const n = floor(.12 * RATE), a = new Float64Array(n);
  for (let i = 0; i < n; i++) { const t = i / RATE; a[i] = (sin(TAU * 1180 * t) + .4 * sin(TAU * 2790 * t)) * exp(-t * 48) * step(0, .002, t) + rnd() * .2 * exp(-t * 400); }
  save("mine_beep.wav", a, a, .6);
  const T = 2.6, m = floor(T * RATE), l = new Float64Array(m), r = new Float64Array(m); let p = 0, l1 = 0, l2 = 0, r1 = 0, r2 = 0;
  for (let i = 0; i < m; i++) {
    const t = i / RATE, k = mix(.03, .5, exp(-t * 9)); p += mix(30, 95, exp(-t * 7)) / RATE;
    l1 += (rnd() - l1) * k; l2 += (l1 - l2) * k; r1 += (rnd() - r1) * k; r2 += (r1 - r2) * k;
    const boom = tanh(2.4 * sin(TAU * p) * exp(-t * 2.4)) * .8 * step(0, .003, t), hiss = exp(-t * 2.8) * 1.3 / Math.sqrt(k * 6);
    l[i] = boom + l2 * hiss; r[i] = boom + r2 * hiss;
  }
  const wl = cave(l, 0, false), wr = cave(r, .0013, false);
  save("mine_blast.wav", l.map((v, i) => (v + wl[i] * .35) * step(T, T - .5, i / RATE)), r.map((v, i) => (v + wr[i] * .35) * step(T, T - .5, i / RATE)), .9);
}
