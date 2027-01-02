# Downloadable soundtrack catalog

This directory holds the manifest for the optional downloadable music
catalog. The MP3 loops are **not bundled in the app binary**; the app
downloads them on demand from the GitHub release below and verifies each
file's size and SHA-256 before installing it.

- Release tag: `soundtrack-catalog-v1`
- Release URL: <https://github.com/ardevdevts/ascbook/releases/download/soundtrack-catalog-v1>
- Manifest: [`catalog.json`](catalog.json)
- Build tool: `tool/build_soundtrack_catalog.ts`
- Upload tool: `tool/upload_soundtrack_catalog.ts`
- GitHub Actions workflow: `.github/workflows/soundtrack-catalog.yml`

The curated source list in `tool/soundtrack_catalog_spec.ts` contains 30 tracks:
five in each of the six mood groups (eerie, tender, wondrous, whimsical,
tense, reflective). All are instrumental tracks with one or two instruments,
mostly sparse or lo-fi in character (solo piano, acoustic guitar, ukulele,
music box, kalimba, soft synth pad or drone, or a lo-fi beat plus one
instrument). The manifest contains only tracks that have been built; a
partial build such as `--only creepy-doll` writes a partial manifest until
the full build is run without `--only`.

Every recording is public domain, CC0 1.0, or CC BY (2.5, 3.0, 3.0 US, or
4.0) from Wikimedia Commons, ccMixter, Jamendo, or a similar free-culture
archive. No share-alike, non-commercial, or no-derivatives recording is
used. Each loop is an edited excerpt: trimmed, crossfaded for seamless
looping, loudness-normalized, and encoded at 112 kbps MP3. Loop lengths vary
from 50 to 195 seconds; `catalog.json` records each track's exact
`loopSeconds`.

## Tracks and attribution

| Id | Title | Artist | Mood | Instruments | Loop | License | Source |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `creepy-doll` | Creepy Doll | Alexander Blu | Eerie · ominous | music box, soft synth pulse | 55s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1476517) |
| `specus` | Specus | Z Asmut | Eerie · ominous | dark ambient synth pad | 78s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1192225) |
| `dark-piano-requiem` | Dark Piano Requiem | Lilith Nyx | Eerie · ominous | solo piano | 122s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/2326921) |
| `ghost-in-the-music-box` | Ghost in the Music Box | Steven Booth | Eerie · ominous | music box, atmospheric synthesizer | 140s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1715262) |
| `dreamdance-35` | DreamDance 35 [ambient] | Hardcore Scm | Eerie · ominous | dark ambient synthesizer | 195s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1196241) |
| `ethereal` | Ethereal | Zep Hurme | Tender · melancholy | acoustic guitar | 58s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/zep_hurme/33288) |
| `piece-of-quiet` | Piece of Quiet | geoffpeters | Tender · melancholy | solo piano | 90s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/geoffpeters/31391) |
| `echoes-of-fall` | Echoes of Fall | Razvan Veina | Tender · melancholy | solo piano | 132s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1275144) |
| `ark` | ARK | zikweb | Tender · melancholy | piano, lo-fi ambient texture | 140s | CC BY 2.5 | [ccMixter](https://ccmixter.org/files/zikweb/70150) |
| `snowdrop` | Snowdrop | Kevin MacLeod | Tender · melancholy | solo piano | 195s | CC BY 3.0 US | [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:MacLeod,_Kevin_-_Snowdrop.ogg) |
| `soul-ice-theme` | Soul Ice Theme | geoffpeters | Wondrous · hopeful | solo piano | 55s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/geoffpeters/31392) |
| `peace-within` | Peace Within | Peter Rudenko | Wondrous · hopeful | solo piano | 95s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1265014) |
| `rio-sleeping` | Rio sleeping (Instrumental) | Wired Ant | Wondrous · hopeful | soft synth pad, light percussion | 132s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/Wired_Ant/38273) |
| `a-new-world` | A new world | zero-project | Wondrous · hopeful | piano, soft synthesizer | 190s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/2185505) |
| `nightwalk` | nightWalk | airtone | Wondrous · hopeful | soft synthesizer pad | 185s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/airtone/56520) |
| `raindrops-ragtime` | Raindrops Ragtime | Lena Orsa | Whimsical · playful | solo piano | 55s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/lena_orsa/57017) |
| `island-shop` | Island Shop | captainstupidity | Whimsical · playful | kalimba, marimba | 90s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/captainstupidity/26978) |
| `uke-be-groovy` | Uke Be Groovy | Kara Square | Whimsical · playful | ukulele | 95s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/mindmapthat/56184) |
| `hidden-blues` | Hidden Blues | Pitx | Whimsical · playful | acoustic guitar, taiko | 130s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/Pitx/27007) |
| `uke-18-playful` | Uke 18 Playful Uke / Frere Jacque | debbizo | Whimsical · playful | ukulele | 180s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/debbizo/32592) |
| `suspense-and-tension-stem-6` | Suspense and Tension-stem-6-1min | 3minutetunes | Tense · dangerous | synthesizer pulse | 50s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1172854) |
| `return-of-the-gucci-ghost` | Return of the Gucci Ghost | Donnie Ozone | Tense · dangerous | lo-fi drums, bass | 80s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/donnieozone/56686) |
| `fast-suspenseful-piano` | fast, suspenseful piano progression with arp | Nickleus | Tense · dangerous | piano, synthesizer arpeggio | 95s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/nickleus/38583) |
| `tabla-rasa` | Tabla Rasa | geoffpeters | Tense · dangerous | synthesizer, tabla | 135s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/geoffpeters/59774) |
| `the-dance-of-the-shadows` | The dance of the shadows | zero-project | Tense · dangerous | piano, dark synthesizer | 195s | CC BY 3.0 | [Jamendo](https://www.jamendo.com/track/1640779) |
| `prayer` | Prayer | Emm Rodriguez | Reflective · peaceful | acoustic guitar | 55s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/emmrodriguez/49416) |
| `mellow-piano` | Mellow Piano | Doxent Zsigmond | Reflective · peaceful | solo piano | 95s | CC BY 3.0 | [ccMixter](https://ccmixter.org/files/doxent/39616) |
| `photo-theme-window-like` | Photo theme: Window like | Antony Raijekov | Reflective · peaceful | solo piano | 140s | CC BY 2.5 | [ccMixter](https://ccmixter.org/files/zeos/2905) |
| `acoustic` | acoustic | delmo | Reflective · peaceful | 12-string acoustic guitar, soft electronic rhythm | 195s | CC BY 2.5 | [ccMixter](https://ccmixter.org/files/delmo/21752) |
| `solo-acoustic-guitar` | SOLO ACOUSTIC GUITAR | Jason Shaw | Reflective · peaceful | acoustic guitar | 180s | CC BY 3.0 US | [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Jason_Shaw_-_SOLO_ACOUSTIC_GUITAR.ogg) |

## Full attribution notices

- **creepy-doll** — "Creepy Doll" by Alexander Blu (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1476517>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **specus** — "Specus" by Z Asmut (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1192225>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **dark-piano-requiem** — "Dark Piano Requiem" by Lilith Nyx (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/2326921>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **ghost-in-the-music-box** — "Ghost in the Music Box" by Steven Booth (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1715262>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **dreamdance-35** — "DreamDance 35 [ambient]" by Hardcore Scm (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1196241>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **ethereal** — "Ethereal" by Zep Hurme (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/zep_hurme/33288>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **piece-of-quiet** — "Piece of Quiet" by geoffpeters (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/geoffpeters/31391>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **echoes-of-fall** — "Echoes of Fall" by Razvan Veina (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1275144>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **ark** — "ARK" by zikweb (ccMixter). Licensed under CC BY 2.5. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/zikweb/70150>. License: CC BY 2.5 <https://creativecommons.org/licenses/by/2.5/>.
- **snowdrop** — "Snowdrop" by Kevin MacLeod (Wikimedia Commons). Licensed under CC BY 3.0 US. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Kevin MacLeod does not endorse this app. Source: <https://commons.wikimedia.org/wiki/File:MacLeod,_Kevin_-_Snowdrop.ogg>. License: CC BY 3.0 US <https://creativecommons.org/licenses/by/3.0/us/>.
- **soul-ice-theme** — "Soul Ice Theme" by geoffpeters (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/geoffpeters/31392>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **peace-within** — "Peace Within" by Peter Rudenko (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1265014>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **rio-sleeping** — "Rio sleeping (Instrumental)" by Wired Ant (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/Wired_Ant/38273>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **a-new-world** — "A new world" by zero-project (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/2185505>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **nightwalk** — "nightWalk" by airtone (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/airtone/56520>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **raindrops-ragtime** — "Raindrops Ragtime" by Lena Orsa (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/lena_orsa/57017>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **island-shop** — "Island Shop" by captainstupidity (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/captainstupidity/26978>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **uke-be-groovy** — "Uke Be Groovy" by Kara Square (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/mindmapthat/56184>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **hidden-blues** — "Hidden Blues" by Pitx (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/Pitx/27007>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **uke-18-playful** — "Uke 18 Playful Uke / Frere Jacque" by debbizo (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/debbizo/32592>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **suspense-and-tension-stem-6** — "Suspense and Tension-stem-6-1min" by 3minutetunes (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1172854>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **return-of-the-gucci-ghost** — "Return of the Gucci Ghost" by Donnie Ozone (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/donnieozone/56686>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **fast-suspenseful-piano** — "fast, suspenseful piano progression with arp" by Nickleus (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/nickleus/38583>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **tabla-rasa** — "Tabla Rasa" by geoffpeters (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/geoffpeters/59774>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **the-dance-of-the-shadows** — "The dance of the shadows" by zero-project (Jamendo). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://www.jamendo.com/track/1640779>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **prayer** — "Prayer" by Emm Rodriguez (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/emmrodriguez/49416>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **mellow-piano** — "Mellow Piano" by Doxent Zsigmond (ccMixter). Licensed under CC BY 3.0. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/doxent/39616>. License: CC BY 3.0 <https://creativecommons.org/licenses/by/3.0/>.
- **photo-theme-window-like** — "Photo theme: Window like" by Antony Raijekov (ccMixter). Licensed under CC BY 2.5. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/zeos/2905>. License: CC BY 2.5 <https://creativecommons.org/licenses/by/2.5/>.
- **acoustic** — "acoustic" by delmo (ccMixter). Licensed under CC BY 2.5. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://ccmixter.org/files/delmo/21752>. License: CC BY 2.5 <https://creativecommons.org/licenses/by/2.5/>.
- **solo-acoustic-guitar** — "SOLO ACOUSTIC GUITAR" by Jason Shaw (Wikimedia Commons). Licensed under CC BY 3.0 US. Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized. Source: <https://commons.wikimedia.org/wiki/File:Jason_Shaw_-_SOLO_ACOUSTIC_GUITAR.ogg>. License: CC BY 3.0 US <https://creativecommons.org/licenses/by/3.0/us/>.

## Rebuilding and publishing

Run the **Soundtrack catalog** workflow manually from the repository's
**Actions** tab (**Run workflow**). The workflow downloads the sources,
builds all 30 looped MP3s, uploads them to the GitHub release, and commits
the refreshed `catalog.json` and README back to the branch. It uses
GitHub-hosted runner bandwidth instead of local data.

To build locally instead:

```sh
bun tool/build_soundtrack_catalog.ts
bun tool/upload_soundtrack_catalog.ts
```

The build writes MP3s to `build/soundtrack_catalog/audio/` and updates
`assets/soundtrack/catalog.json`. It downloads the source recordings from
Wikimedia Commons and the direct source URLs pinned in the spec (ccMixter,
Jamendo, and similar archives), so use the workflow if you want to avoid
that local data use. The upload tool verifies every built file against the
manifest (`--dry-run` works offline) and creates or updates the GitHub
release with every MP3 plus `catalog.json` and removes stale release assets.
The app loads the manifest packaged with it and never depends on a
third-party music API at runtime.
