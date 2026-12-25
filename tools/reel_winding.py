"""Prepare the real CC0 fishing reel recording for use as a seamless loop.

Source: 'FishingReel.wav' by Harrisando, Freesound 466205 (CC0 1.0).
Use public HQ preview MP3 or local downloaded preview:
  python tools/reel_winding.py path/to/466205.mp3 output.wav
Install miniaudio in an isolated Python environment to decode the source.
"""
from pathlib import Path
import math
import struct
import sys
import wave

import miniaudio

RATE = 44100
source = Path(sys.argv[1])
output = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(__file__).resolve().parents[1] / "assets/audio/reel_winding.wav"
audio = miniaudio.decode_file(str(source), output_format=miniaudio.SampleFormat.SIGNED16, nchannels=1, sample_rate=RATE)
samples = [x / 32768 for x in audio.samples]


def lowpass(data, hz):
    a = 1 - math.exp(-math.tau * hz / RATE)
    state = 0.0
    result = []
    for sample in data:
        state += a * (sample - state)
        result.append(state)
    return result


# Gentle EQ removes handling/subsonic rumble and harsh upper treble; the
# original hand-driven clicking and mechanical swish remain unaltered in time.
low = lowpass(samples, 110)
high = lowpass(samples, 5800)
filtered = [h - l for h, l in zip(high, low)]
# The source's last ~2.5 seconds are silent. Use only the clean, continuous
# winding section, excluding initial movement and the ending dropout.
clip = filtered[round(.22 * RATE):round(4.18 * RATE)]
overlap = round(.16 * RATE)
loop = clip[overlap:-overlap]
for i in range(overlap):
    t = i / (overlap - 1)
    blend = .5 - .5 * math.cos(math.pi * t)
    loop.append(clip[-overlap + i] * (1 - blend) + clip[i] * blend)
# Normalize with ample peak headroom. No clipping, synthesizer or effects that
# alter the original tempo. The live AudioStreamPlayer controls the final mix.
peak = max(abs(x) for x in loop)
gain = .70 / peak
with wave.open(str(output), "wb") as w:
    w.setnchannels(1)
    w.setsampwidth(2)
    w.setframerate(RATE)
    w.writeframes(b"".join(struct.pack("<h", round(x * gain * 32767)) for x in loop))
