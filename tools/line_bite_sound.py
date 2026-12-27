"""Original synthesized cue: a jaw snap on a taut wet line (no samples)."""
import wave
import numpy as np

RATE = 44100
t = np.arange(int(RATE * .46)) / RATE
rng = np.random.default_rng(4711)
noise = rng.normal(size=t.size)
soft = np.convolve(noise, np.ones(18) / 18, 'same')
snap = soft * np.exp(-t * 95) * 1.5 + np.roll(soft, int(.028 * RATE)) * np.exp(-np.abs(t - .028) * 120) * .9
thud = np.sin(2 * np.pi * (92 * t + 5.5 * (1 - np.exp(-t * 26)))) * np.exp(-t * 17) * .75
wobble = 1 + .018 * np.sin(2 * np.pi * 13 * t)
string = sum(np.sin(2 * np.pi * f * t * wobble + p) * np.exp(-t * d) * a
             for f, p, d, a in ((196, 0, 8, .30), (393, .8, 12, .17), (593, .3, 17, .09)))
mix = (snap + thud + string) * np.minimum(1, t / .002) * np.minimum(1, (t[-1] - t) / .05)
mix = mix / np.abs(mix).max() * .72
with wave.open('assets/audio/line_bite.wav', 'wb') as f:
    f.setnchannels(1); f.setsampwidth(2); f.setframerate(RATE)
    f.writeframes((mix * 32767).astype('<i2').tobytes())
