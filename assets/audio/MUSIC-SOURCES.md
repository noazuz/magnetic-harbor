# Harbor background music

## Former title-screen track (removed in R63; attribution retained)

“Gymnopédie No. 1” by Erik Satie, recording by Teknopazzo.
[Recording and rights information](https://commons.wikimedia.org/wiki/File:Gymnopedie_No._1..ogg) · [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/) · [Ogg Vorbis download](https://upload.wikimedia.org/wikipedia/commons/transcoded/b/b7/Gymnopedie_No._1..ogg/Gymnopedie_No._1..ogg.ogg).

Earlier revisions looped the Wikimedia Commons Vorbis file as `menu_gymnopedie.ogg`; the unused file was archived in R63. Current title music: Gnossienne No. 1 (attribution below).

## Brasswater Harbor and Cave

"Eyes of the Ocean" (original artist-supplied loop version), Tsorthan Grove.

[Artist upload, track notes and CC0 license](https://opengameart.org/content/eyes-of-the-ocean) / [original FLAC loop](https://opengameart.org/sites/default/files/eyes_of_the_ocean_loop.flac) / [CC0 1.0 dedication](https://creativecommons.org/publicdomain/zero/1.0/). Commercial use and edits permitted.

Godot-ready PCM, 76.400 s / 24000 Hz / stereo 16-bit. Source PCM MD5 validated: 7eeb3b1923d037d10cc65c3e2d52e20b. Trimmed 0.000 s at head and 0.000 s at tail below -53 dBFS. A 400 ms tail/head overlap is followed at wrap by consecutive original samples. Max L/R sample step at the wrap: 165/32768 (identical to natural adjacent input); 20 ms RMS before / after wrap: -20.5 / -21.1 dBFS. Peak amplitude 0.616. WAV stores PCM; set AudioStreamWAV.loop_mode=LOOP_FORWARD, loop_begin=0, loop_end=1833588 or use Godot import loop.

Play quietly and continuously across casting, inventory, and returning to the pier. Do not restart playback when a UI panel opens. Suggested gain: -16 dB, adjust against sound effects.

## Wreckwater and Ironjaw

Original instrumental music and warning effect generated for Magnetic Harbor with OpenAI Sound. The source recordings were rendered separately.

- `wreckwater_loop.ogg` is the 96-second exploration theme. The sustained tail overlaps the first 1.8 seconds of the loop.
- `ironjaw_loop.ogg` is the 64-second battle theme. The final 230 ms of overlap preserve the opening downbeat.
- `dive_danger.wav` is the short double bell for low time or line integrity. Its lower tones were brought forward to stay audible through the underwater filter.

Both tracks use 48 kHz stereo Ogg Vorbis with looping enabled on import. The bell uses 48 kHz mono PCM and plays through the effects control.

## Open Sea

Original music and weather sounds written and synthesised for Magnetic Harbor by `tools/open_sea_score.mjs`; no samples or outside recordings are used.

- `open_sea_calm.wav` and `open_sea_storm.wav`: 83.2-second loops with one harmony and one length, 24 kHz stereo PCM. They play in step and crossfade with the weather.
- `open_sea_wind.wav`: 18-second wind and rain loop. `thunder.wav`: a single stroke.

## The last sea

Original music written and synthesised for Magnetic Harbor by `tools/abyss_score.mjs`; no samples or outside recordings are used. Its theme is the mermaid's song from `tools/mermaid_song.mjs`. 24 kHz stereo PCM.

- `abyss_depths.wav` (72 s), `abyss_eel.wav` (48 s), `abyss_battle.wav` and `abyss_fury.wav` (72 s each, one length and harmony; fury fades in over the battle): loops.
- `abyss_wonder.wav` (the islet wakes), `abyss_chase.wav` (the pearl pulls), `abyss_victory.wav`, `abyss_farewell.wav` (the father, 91 s, ends over the quiet sea): heard once, timed to `abyss_scene.gd` and `abyss_finale.gd`.

## Current title music

Erik Satie, Gnossienne No. 1. Piano recording by La Pianista, distributed unmodified under CC BY-SA 3.0. Source: https://commons.wikimedia.org/wiki/File:Satie_-_Gnossienne_1.ogg . License: https://creativecommons.org/licenses/by-sa/3.0/
