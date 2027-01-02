# Magnetic Harbor: sound sources

All five files are original, unmodified Ogg Vorbis one-shots, renamed for gameplay. Do not loop them. Both creators released the packs under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/); commercial game use is allowed.

|Game asset|Original archive member|Author|Length|Suggested player volume|
|---|---|---|---:|---:|
|water_entry.ogg|splash_01.ogg|rubberduck|0.739 s|-13 dB|
|pickup.ogg|OGG/metalClick.ogg|Kenney Vleugels|0.446 s|-17 dB|
|bank.ogg|OGG/handleCoins2.ogg|Kenney Vleugels|0.338 s|-12 dB|
|reel.ogg|OGG/creak3.ogg|Kenney Vleugels|0.338 s|-17 dB|
|snap.ogg|OGG/beltHandle1.ogg|Kenney Vleugels|0.277 s|-11 dB|

## Primary sources

* rubberduck: [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx). [Original archive](https://opengameart.org/sites/default/files/100-CC0-SFX_0.zip).
* Kenney Vleugels: [RPG Audio](https://kenney.nl/assets/rpg-audio). [Original archive](https://opengameart.org/sites/default/files/RPGsounds_Kenney.zip).

Kenney also published the RPG sounds at https://opengameart.org/content/50-rpg-sound-effects. Its archive includes the creator's CC0 notice. Credits are recorded here for provenance; they are not required under CC0.

## Playback notes

* **water_entry**: Water entry; no playback on targeting.
* **pickup**: Magnet catches one find: light click; use a small pitch spread.
* **bank**: Successful dock sale: a single quiet coin clatter. Returning with scrap does not play it.
* **reel**: One short wooden winch creak on starting a safe return.
* **snap**: Line fails: one dry, small mechanical flick.

## Surface return and cargo deposit

Two additional one-shot voices reuse the licensed originals already shipped; no new audio files or licenses:
- **water_exit**: rubberduck's splash_01.ogg (water_entry.ogg), higher pitch 1.23 and quiet -17 dB. Plays at the actual upward crossing of the waterline during the continuous held shore reel, independent of later inventory deposit.
- **deposit**: Kenney Vleugels' OGG/handleSmallLeather.ogg (shop_open.ogg), lower pitch 0.80 and quiet -19 dB. A soft bag rustle, once after a positive inventory quantity change at the dock. No cue on an empty return, break, or failed deposit. Sale remains the existing coin-only sound.

## Fishing reel recording
- **reel_winding.wav**: edited from "FishingReel.wav" by Harrisando (April 12, 2019), Freesound sound 466205. https://freesound.org/people/Harrisando/sounds/466205/
- License: Creative Commons Zero 1.0 Universal (CC0), https://creativecommons.org/publicdomain/zero/1.0/ . Commercial use, modification and redistribution are permitted; attribution given voluntarily.
- Source: public high-quality MP3 preview, https://cdn.freesound.org/previews/466/466205_9855691-hq.mp3 . SHA-256: f7a826766a2b309f1bd5bc8d785b604071ad62ca88dbbb366da2c5db229c874c.
- Adaptation: mono 44.1 kHz 16-bit PCM; gentle high-pass/treble attenuation, clean steady winding region 0.22–4.18 s, 160 ms smooth circular crossfade, peak normalization with headroom. No synthesized rhythm, motor, or pitch shift. Playback starts/stops smoothly in the existing gameplay mixer. Generator: tools/reel_winding.py.

## Line hunter bite
- **line_bite.wav**: original synthesized jaw snap and taut-line ring, rendered by tools/line_bite_sound.py. No samples.

## Pasha fictional voice
Five original synthesized short formant syllables (assets/audio/dialogue/pasha_1.wav through pasha_5.wav), rendered by tools/pasha_voice.py. They contain no intelligible words, external samples, or imitation of a real person. Playback tied to dialogue glyph cadence, with character variation and punctuation pauses.


## The last sea
Everything printed by `node tools/abyss_sound.mjs` (shark_*, eel_*, chain_*, whale_*, rock_*, pin_grind, shackle_break, pearl_rise, islet_wakes, lighthouse_clang, kraken_groan, deep_groan, abyss_pull, abyss_jerk, abyss_ambience, abyss_finale): original synthesis by that script. No samples. Music: MUSIC-SOURCES.md.
