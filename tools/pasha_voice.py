"""Original fictional Pasha voice: short soft formant syllables, no words or samples."""
from pathlib import Path
import math
import random
import struct
import wave

RATE=44100
# F1, F2, F3 and base pitch loosely model dark /ba/, /be/, /ro/, /re/, /bu/.
VOICES=[(630,1130,2450,136), (440,1510,2350,142), (420,860,2310,133), (520,1390,2500,148), (330,930,2180,130)]


def render(index, values):
    rng=random.Random(9347+index*137)
    a,b,c,pitch=values
    duration=(.134,.142,.148,.127,.143)[index]
    n=round(duration*RATE)
    phase=0.0; low_noise=0.0; samples=[]
    for i in range(n):
        t=i/RATE
        u=t/duration
        # Small natural pitch contour; no fixed electronic beeping.
        f0=pitch*(1+.055*math.sin(math.pi*u)-.075*u+.013*math.sin(2*math.pi*13*t))
        phase+=math.tau*f0/RATE
        # A soft consonant-to-vowel opening and dark vocal tract resonances.
        onset=min(1.,u/.20)
        f1=a*(.7+.3*onset)
        f2=b*(.82+.18*onset)
        voice=0.0
        for h in range(1,26):
            hz=h*f0
            formant=(.34*math.exp(-.5*((hz-f1)/130)**2)+.22*math.exp(-.5*((hz-f2)/220)**2)+.055*math.exp(-.5*((hz-c)/330)**2))
            voice+=(.028+formant)*math.sin(h*phase+(h%3)*.3)/(h**.47)
        low_noise+=.095*(rng.uniform(-1,1)-low_noise)
        breath=.025*low_noise
        attack=min(1,t/.018)
        release=min(1,(duration-t)/.030)
        envelope=math.sin(math.pi*.5*max(0.,min(attack,release)))**2*(.76+.24*math.sin(math.pi*u))
        samples.append((voice+breath)*envelope)
    peak=max(abs(v) for v in samples)
    return [s*.53/peak for s in samples]


if __name__=="__main__":
    out=Path(__file__).resolve().parents[1]/"assets/audio/dialogue"
    out.mkdir(parents=True,exist_ok=True)
    for i,v in enumerate(VOICES):
        samples=render(i,v)
        with wave.open(str(out/f"pasha_{i+1}.wav"),"wb") as f:
            f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE)
            f.writeframes(b"".join(struct.pack("<h",round(x*32767)) for x in samples))
