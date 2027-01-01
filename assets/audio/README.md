# Bundled soundtrack loops

These six instrumental excerpts are built from publicly available recordings of
well-known public-domain classical works. Each excerpt is cut, looped with a
short crossfade, loudness-normalized, and encoded to 112 kbps MP3 by
`tool/build_soundtrack.ts`. The files are committed with the app, so playback
never needs the network.

| File | Work | Composer | Recording / performer | Source license |
| --- | --- | --- | --- | --- |
| `danse_macabre.mp3` | Danse Macabre, Op. 40 | Camille Saint-Saëns (1874) | Philadelphia Symphony Orchestra, Leopold Stokowski (1925) | Public domain (U.S. recording copyright expired) |
| `gymnopedie_no_1.mp3` | Gymnopédie No. 1 | Erik Satie (1888) | Teknopazzo | CC0 1.0 |
| `morning_mood.mp3` | Morning Mood, Peer Gynt Suite No. 1, Op. 46 | Edvard Grieg (1875) | Musopen Symphony Orchestra (Czech National Symphony Orchestra) | Public domain (Musopen release) |
| `sugar_plum_fairy.mp3` | Dance of the Sugar Plum Fairy, The Nutcracker | Pyotr Ilyich Tchaikovsky (1892) | Kevin MacLeod (incompetech.com) | CC BY 3.0 |
| `mountain_king.mp3` | In the Hall of the Mountain King, Peer Gynt Suite No. 1, Op. 46 | Edvard Grieg (1875) | Musopen Symphony Orchestra (Czech National Symphony Orchestra) | Public domain (Musopen release) |
| `canon_in_d.mp3` | Canon in D | Johann Pachelbel (c. 1680) | The United States Air Force Band, Strolling Strings (arr. Frank Hudson, 2004) | Public domain (U.S. Air Force Band) |

## Source pages and attribution

- **Danse Macabre** — Wikimedia Commons:
  <https://commons.wikimedia.org/wiki/File:PhiladelphiaSymphonyOrchestra-DanseMacabre.ogg>
  (from the Internet Archive recording of Victor 6505, 1925).
- **Gymnopédie No. 1** — Wikimedia Commons:
  <https://commons.wikimedia.org/wiki/File:Gymnopedie_No._1..ogg>, dedicated to
  the public domain under CC0 1.0 by Teknopazzo.
- **Morning Mood** — Wikimedia Commons:
  <https://commons.wikimedia.org/wiki/File:Musopen_-_Morning.ogg>. Musopen
  released the recording into the public domain; the composition is public
  domain.
- **Dance of the Sugar Plum Fairy** — Wikimedia Commons:
  <https://commons.wikimedia.org/wiki/File:Dance_of_the_Sugar_Plum_Fairy_(ISRC_USUAN1100625).mp3>.
  "Dance of the Sugar Plum Fairy" by Kevin MacLeod (incompetech.com), licensed
  under Creative Commons Attribution 3.0
  (<https://creativecommons.org/licenses/by/3.0/>). This app uses an edited
  excerpt: trimmed, crossfaded for looping, and loudness-normalized. Kevin
  MacLeod does not endorse this app.
- **In the Hall of the Mountain King** — Wikimedia Commons:
  <https://commons.wikimedia.org/wiki/File:Grieg_-_Peer_Gynt_Suite_No._1,_Op._46_-_IV._In_the_Hall_of_the_Mountain_King_(Musopen_Symphony).flac>.
  Musopen released the recording into the public domain; the composition is
  public domain.
- **Canon in D** — Wikimedia Commons:
  <https://commons.wikimedia.org/wiki/File:Canon_(2004)_-_Strolling_Strings_-_United_States_Air_Force_Band.mp3>.
  Composition by Johann Pachelbel, arrangement by Frank Hudson, performance by
  The United States Air Force Band, Strolling Strings; U.S. government work in
  the public domain.

All six compositions are public domain. The recordings are either public
domain, CC0, or CC BY 3.0; no share-alike or non-commercial recordings are
bundled. The CC BY 3.0 attribution for Kevin MacLeod is also shown in the
app's Soundtrack settings next to the track.

Regenerate the committed files with:

```sh
bun tool/build_soundtrack.ts
```
