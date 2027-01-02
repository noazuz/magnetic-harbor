// Voices of the last sea. All synthesized, no samples.
//   node tools/abyss_sound.mjs  -> assets/audio/abyss_ambience.wav and every name below: {shark_roar,chain_hit,eel_hiss,islet_wakes,whale_call,abyss_pull,abyss_finale}.wav
import { writeFileSync } from "node:fs";
const RATE = 24000, { sin, cos, exp, PI, max, min, floor, tanh, abs } = Math, TAU = 2 * PI;
let seed = 91; const rnd = () => (seed = seed * 16807 % 2147483647) / 2147483647 * 2 - 1;
const mix = (a, b, t) => a + (b - a) * t, step = (a, b, x) => { const t = min(1, max(0, (x - a) / (b - a))); return t * t * (3 - 2 * t); };
const pow3 = x => x * x * x;
function save(name, seconds, peak, make, wet = .3, closes = true) {
  const n = floor(seconds * RATE), dry = new Float64Array(n); for (let i = 0; i < n; i++) dry[i] = make(i / RATE, i);
  const side = [0, 1].map(k => { const out = new Float64Array(n); for (const [t, g] of [[.0297, .80], [.0371, .79], [.0437, .78], [.0613, .77], [.0891, .74]]) { const d = floor((t + k * .0017) * RATE), b = new Float64Array(n); let low = 0; for (let i = 0; i < n; i++) { const back = i >= d ? b[i - d] : 0; low += (back - low) * .38; b[i] = dry[i] + low * g; } for (let i = 0; i < n; i++) out[i] += b[i] * .2; } return out.map((v, i) => tanh((v * wet * 2 + dry[i] * (1 - wet)) * 1.0) * (closes ? step(seconds, seconds - .15, i / RATE) : 1)); });
  const most = side.reduce((m, c) => c.reduce((a, v) => max(a, abs(v)), m), 0), o = Buffer.alloc(44 + n * 4);
  o.write("RIFF", 0); o.writeUInt32LE(36 + n * 4, 4); o.write("WAVEfmt ", 8); o.writeUInt32LE(16, 16); o.writeUInt16LE(1, 20); o.writeUInt16LE(2, 22); o.writeUInt32LE(RATE, 24); o.writeUInt32LE(RATE * 4, 28); o.writeUInt16LE(4, 32); o.writeUInt16LE(16, 34); o.write("data", 36); o.writeUInt32LE(n * 4, 40);
  for (let i = 0; i < n; i++) for (let k = 0; k < 2; k++) o.writeInt16LE(Math.round(side[k][i] / most * peak * 32767), 44 + i * 4 + k * 2);
  writeFileSync(new URL("../assets/audio/" + name + ".wav", import.meta.url), o); console.log(name, seconds);
}
/** Noise through a movable low-pass of two poles. */
const wind = () => { let a = 0, b = 0; return k => { a += (rnd() - a) * k; b += (a - b) * k; return b / Math.sqrt(k); }; };
const tone = () => { let p = 0; return f => { p += f / RATE; p -= floor(p); return sin(TAU * p); }; };
const hit = (t, at, f, d, g) => t > at ? sin(TAU * f * (t - at) * (1 + .6 * exp(-(t - at) * 22))) * exp(-(t - at) * d) * g : 0;
const iron = (t, at, g) => t > at ? [173, 411, 687, 1120, 1733, 2410].reduce((s, f, i) => s + sin(TAU * f * (t - at) + i) * exp(-(t - at) * (5 + i * 4)) / (1 + i * .7), 0) * g : 0;
{ const a = tone(), b = tone(), w = wind(); save("shark_roar", 2.4, .9, t => { const e = step(0, .22, t) * step(2.3, .7, t), f = mix(58, 37, t / 2.4) * (1 + .05 * sin(TAU * 17 * t)); return tanh(3.2 * (a(f) + .6 * b(f * 1.51) + .9 * w(.05) * (1 + .7 * sin(TAU * 23 * t)))) * e * .8; }, .45); }
save("chain_hit", 1.6, .85, t => iron(t, 0, .6) + iron(t, .07, .4) + iron(t, .19, .28) + iron(t, .31, .17) + hit(t, 0, 62, 7, .9) + rnd() * exp(-t * 38) * .4, .4);
{ const w = wind(), a = tone(); save("eel_hiss", 1.5, .6, t => (w(.5) * (.6 + .4 * sin(TAU * 31 * t)) * step(0, .12, t) * step(1.4, .3, t) * .8 + tanh(2 * a(mix(96, 54, t))) * .35 * step(0, .2, t) * step(1.4, .5, t)), .35); }
{ const a = tone(), w = wind(); save("islet_wakes", 8, .9, t => tanh(2 * (a(31 + 5 * sin(t * 2.1)) + w(.03) * 1.4)) * .7 * step(0, 1.1, t) * (1 - .6 * step(1.6, 2.6, t)) * step(8, 6, t) + [0, .22, .5, .72, 1.05, 1.3].reduce((s, q, i) => s + iron(t, q, .16 + .03 * i), 0), .4); }
{ const a = tone(), b = tone(), c = tone(); save("whale_call", 7.5, .85, t => { const f = t < 3.2 ? mix(92, 236, step(.2, 2.6, t)) : mix(210, 74, step(3.5, 6.6, t)), e = step(0, .6, t) * step(3.25, 2.7, t) + step(3.45, 4.1, t) * step(7.2, 5.6, t), v = f * (1 + .014 * sin(TAU * 4.3 * t)); return (a(v) + .42 * b(v * 2.01) + .18 * c(v * 3.02)) * e * .5; }, .75); }
// Jerk after jerk, as in abyss_scene.gd: the first at .75, then every 1.3 s.
{ const w = wind(), a = tone(), h = tone(); save("abyss_pull", 10.5, .95, t => { const q = t < .75 ? 0 : (t - .75) % 1.3, on = step(.6, .8, t) * step(10.4, 8.8, t), jerk = t < .75 ? 0 : exp(-q * 2.3); return tanh((w(.06 + .22 * jerk) * (.25 + 1.3 * jerk) * on + a(mix(40, 31, t / 10)) * .55 * on + h(mix(300, 620, step(0, .75, t)) + 90 * sin(t * 7)) * .10 * (step(0, .6, t) * step(1.5, .8, t) + .4 * on) + (t > .75 ? hit(q, 0, 54, 4.5, 1.1) + iron(q, .02, .22) : 0)) * .95) * step(0, .1, t); }, .35); }
// The guard: it growls before a charge, cuts the water, bites, rams the rock, loses a chain, goes.
const body = (name, sec, peak, wet, make) => save(name, sec, peak, make(wind(), tone(), tone(), wind()), wet);
body("shark_growl", 1.1, .8, .3, (w, a, b) => t => { const f = mix(44, 71, t) * (1 + .09 * sin(TAU * 27 * t)); return tanh(3.4 * (a(f) + .7 * b(f * 2.02) + w(.09) * 1.1)) * step(0, .18, t) * step(1.05, .6, t) * (.7 + .3 * sin(TAU * 27 * t)); });
body("shark_rush", 1.3, .75, .25, (w, a) => t => { const e = step(0, .28, t) * step(1.25, .4, t); return w(mix(.05, .42, step(0, .3, t)) * mix(1, .3, step(.35, 1.2, t))) * e * 1.7 + a(mix(92, 38, t / 1.3)) * e * .5; });
body("shark_bite", 1.2, .9, .3, (w, a) => t => hit(t, 0, 58, 6, 1.1) + [0, .035, .08, .15].reduce((s, q, i) => s + (t > q ? w(.55) * exp(-(t - q) * 42) * (1.9 - i * .35) + hit(t, q, 210 + i * 90, 34, .5) : 0), 0) + tanh(3 * a(mix(66, 40, t))) * .35 * step(0, .05, t) * step(1.1, .3, t));
body("rock_slam", 1.9, .95, .35, (w, a, b, x) => t => hit(t, 0, 41, 4, 1.4) + hit(t, .02, 88, 11, .7) + w(.25) * exp(-t * 7) * 2 + x(.5) * step(.08, .2, t) * exp(-t * 2.6) * (sin(t * 91) * sin(t * 37) > .25 ? .9 : .12));
save("chain_snap", 2.6, .9, t => hit(t, 0, 74, 9, 1.0) + rnd() * exp(-t * 55) * .8 + iron(t, 0, .9) + [.16, .25, .33, .43, .55, .70, .88, 1.1, 1.36].reduce((s, q, i) => s + iron(t, q, .34 - i * .03), 0), .4);
save("chain_drag", 2.4, .6, t => [0, .14, .31, .44, .63, .79, 1.02, 1.17, 1.41, 1.66].reduce((s, q, i) => s + iron(t, q, .14 + .09 * abs(sin(i * 2.3))), 0) * .8, .55);
body("shark_dies", 5.5, .9, .55, (w, a, b) => t => { const f = mix(74, 27, step(.3, 4.8, t)) * (1 + .07 * sin(TAU * mix(13, 5, t / 5) * t)); return tanh(2.6 * (a(f) + .6 * b(f * 1.5) + .8 * w(.05))) * step(0, .35, t) * step(5.3, 2.4, t) * .8 + w(.12) * .5 * step(.4, 1.5, t) * step(5, 2, t); });
// The eels.
body("eel_lunge", .8, .7, .25, (w, a) => t => w(mix(.12, .6, step(0, .2, t))) * step(0, .1, t) * step(.75, .2, t) * 1.7 + a(mix(150, 62, t / .6)) * step(0, .06, t) * step(.6, .2, t) * .45);
body("eel_bite", .8, .85, .3, (w, a) => t => hit(t, 0, 82, 11, 1) + [0, .05].reduce((s, q) => s + (t > q ? w(.6) * exp(-(t - q) * 50) * 1.8 + hit(t, q, 330, 40, .5) : 0), 0) + w(.4) * step(.05, .15, t) * step(.75, .3, t) * (.5 + .5 * sin(TAU * 29 * t)) * .6);
body("eel_dies", 2.8, .8, .5, (w, a, b) => t => { const f = mix(190, 48, step(.1, 2.2, t)) * (1 + .1 * sin(TAU * 11 * t)); return (tanh(2.2 * (a(f) + .5 * b(f * 2.7))) * .5 + w(.35) * (.6 + .4 * sin(TAU * 24 * t))) * step(0, .1, t) * step(2.7, .9, t); });
// The pins, the chains, the rubble.
body("pin_grind", .6, .6, .3, (w, a, b) => t => { const f = 118 + 26 * sin(t * 31); return (tanh(5 * a(f)) * .3 * b(f * 5.3) + w(.5) * (.5 + .5 * sin(TAU * 46 * t)) * .5) * step(0, .05, t) * step(.58, .3, t) * 1.6 + iron(t, .03, .2); });
save("shackle_break", 4, .95, t => hit(t, 0, 47, 3.4, 1.3) + rnd() * exp(-t * 30) * .7 + iron(t, 0, 1) + Array.from({ length: 15 }, (_, i) => .3 + i * .17 + .02 * sin(i * 5)).reduce((s, q, i) => s + iron(t, q, .36 * exp(-i * .13)), 0), .45);
body("rock_break", 3.6, .95, .4, (w, a, b, x) => t => hit(t, 0, 36, 2.2, 1.4) + w(.2) * exp(-t * 2.1) * 1.8 + x(.45) * exp(-t * 1.1) * (sin(t * 77) * sin(t * 29 + 1) * sin(t * 13) > .12 ? 1 : .1) + [.3, .62, .9, 1.4].reduce((s, q, i) => s + hit(t, q, 62 + i * 9, 9, .6), 0));
body("pearl_rise", 3.8, .6, .8, (w, a, b) => t => { const e = pow3(t / 3.4) * step(3.75, 3.4, t); return [1, 1.5, 2.01, 2.99, 4.02].reduce((s, k, i) => s + sin(TAU * mix(146, 293, step(.5, 3.4, t) * .0 + .5) * k * t + sin(t * (3 + i)) * 1.5) / (1 + i), 0) * e * .5 + a(mix(36, 58, t / 3.6)) * e * .8 + w(.1) * e; });
body("abyss_jerk", 1.3, .95, .3, (w, a) => t => hit(t, 0, 52, 4.5, 1.2) + iron(t, .02, .3) + w(.06 + .3 * exp(-t * 3)) * step(0, .05, t) * exp(-t * 2.2) * 1.9 + a(mix(84, 34, t)) * exp(-t * 3) * .5);
save("lighthouse_clang", 5, .9, t => hit(t, 0, 49, 2.6, 1.2) + [98, 151, 233, 312, 471, 690].reduce((s, f, i) => s + sin(TAU * f * t + i) * exp(-t * (.7 + i * .55)) / (1 + i * .6), 0) * .55 * step(0, .01, t) + iron(t, .05, .4), .6);
body("kraken_groan", 6, .9, .6, (w, a, b) => t => { const f = 29 + 9 * sin(t * 1.3) + 4 * sin(t * 3.7); return tanh(2.8 * (a(f) + .7 * b(f * 1.49) + .6 * w(.03))) * step(0, 1.6, t) * step(5.9, 3.6, t) * .8 + w(.3) * .3 * (sin(t * 23) * sin(t * 9) > .3 ? 1 : 0) * step(.8, 2, t) * step(5.6, 4, t); });
body("whale_leaves", 7, .9, .5, (w, a, b) => t => w(.05 + .18 * exp(-(pow3((t - 1.2) / 1.6) ** 2))) * step(0, 1, t) * step(6.9, 2.5, t) * 1.8 + hit(t, .5, 33, 1.3, 1) + [1.6, 3.4].reduce((s, q) => s + hit(t, q, 40, 2, .6), 0) + a(mix(118, 196, step(3, 4.4, t)) * (1 + .013 * sin(TAU * 4 * t))) * step(2.9, 3.5, t) * step(6.6, 4.8, t) * .4);
// Far away, now and then: the iron of the structures and something alive.
body("deep_groan", 6, .7, .85, (w, a, b) => t => (a(mix(61, 44, step(.5, 4, t)) * (1 + .02 * sin(t * 9))) + .4 * b(mix(183, 139, step(.8, 3.6, t)))) * step(.2, 1.6, t) * step(5.6, 3, t) * .6 + iron(t, 1.9, .05));
// The water of the chasm: 24 s, its end flows into its beginning.
{ const T = 24, O = 2, n = (T + O) * RATE, w = wind(), x = wind(), a = tone(), d = Array.from({ length: n }, (_, i) => { const t = i / RATE; return w(.018 + .008 * sin(TAU * t / 8)) * 1.1 + x(.10) * .22 * (.5 + .5 * sin(TAU * t / 6 + 1)) + a(34) * .20 * (.6 + .4 * sin(TAU * t / 12)); }); save("abyss_ambience", T, .6, (t, i) => i < O * RATE ? d[i] * Math.sqrt(t / O) + d[i + T * RATE] * Math.sqrt(1 - t / O) : d[i], 0, false); }
// The other side: beats of abyss_finale.gd. He takes hold 15.5, the pull 17, below it stirs 24, he lets go 40, the light again 48.5.
{ const T = 58, w = wind(), x = wind(), deep = tone(), groan = tone(), cr = { p: 0 };
  save("abyss_finale", T, .8, t => {
    const calm = step(0, 3, t) * step(41, 40, t) + .0;
    const air = w(.02) * .5 * (calm + .35) * (.7 + .3 * sin(t * .6)), low = tanh(2.4 * deep(mix(44, 33, step(17, 38, t)))) * .42 * step(18, 30, t) * step(40.2, 39.9, t) * (.75 + .25 * sin(TAU * .5 * t));
    cr.p += (mix(14, 46, .5 + .5 * sin(t * 2.1)) + 8 * sin(t * 6.3)) / RATE; const s = cr.p % 1, creak = exp(-s * 11) * sin(TAU * 290 * s) * .17 * step(17, 20, t) * step(40, 39.6, t) * (1 + step(33, 39, t));
    const fall = x(.12) * .55 * step(40.1, 41.6, t) * step(46, 43, t), again = hit(t, 48.5, 74, .9, .35), below = tanh(3 * groan(31 + 7 * sin(t * 1.4))) * .5 * (step(24, 26, t) * step(30, 27, t) + step(33, 35, t) * step(40, 39, t));
    return below + air + low + creak + fall + again + iron(t, 15.5, .22) + hit(t, 17, 52, 2.5, .8) + iron(t, 40, .30) + hit(t, 40, 45, 1.6, .9);
  }, .5); }
