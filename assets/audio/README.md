# Bundled soundtrack loops

These six instrumental loops are original to Mestiora. They are synthesized
entirely by `tool/generate_soundtrack.ts` (oscillators, deterministic noise,
and circular delays), then encoded to 96 kbps MP3 with ffmpeg/libmp3lame. No
third-party recordings or samples are used.

| File | Track | Mood |
| --- | --- | --- |
| `fog_over_the_moors.mp3` | Fog over the Moors | Eerie, ominous |
| `lantern_in_the_rain.mp3` | Lantern in the Rain | Tender, melancholy |
| `the_long_road.mp3` | The Long Road | Wondrous, adventurous |
| `paper_moons.mp3` | Paper Moons | Whimsical, playful |
| `embers_and_ash.mp3` | Embers and Ash | Tense, dangerous |
| `still_water.mp3` | Still Water | Reflective, peaceful |

Each loop is built from whole bars and wrapped at the loop boundary so it can
repeat under a chapter section without a hard cut. Regenerate everything with:

```sh
bun tool/generate_soundtrack.ts
```
