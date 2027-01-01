/**
 * Curated downloadable soundtrack catalog.
 *
 * Every source is a recording on Wikimedia Commons whose recording license is
 * public domain, CC0, or CC BY (never share-alike, non-commercial, or
 * no-derivatives). At least half the entries are public-domain classical works;
 * the rest are CC0/CC BY instrumental and ambient pieces by Kevin MacLeod.
 *
 * `tool/build_soundtrack_catalog.ts` downloads each source, cuts a looped
 * excerpt, normalizes loudness, encodes the MP3, and writes the manifest with
 * checksums. `tool/upload_soundtrack_catalog.ts` uploads the built MP3s to the
 * GitHub release named by `SOUNDTRACK_CATALOG_RELEASE_TAG`.
 */

export type SoundtrackMoodGroup =
  | "eerie"
  | "tender"
  | "wondrous"
  | "whimsical"
  | "tense"
  | "reflective";

export type SoundtrackCatalogSpecTrack = {
  id: string;
  moodGroup: SoundtrackMoodGroup;
  kind: "classical" | "ambient";
  title: string;
  composer: string;
  year: string;
  performer: string;
  mood: string;
  description: string;
  traits: string[];
  instrumentation: string;
  useFor: string;
  avoidFor: string;
  energy: number;
  warmth: number;
  defaultVolume: number;
  cueReason: string;
  sourceTitle: string;
  sourceName: string;
  license: string;
  licenseUrl: string;
  loopSeconds?: number;
  fadeSeconds?: number;
  startSeconds?: number;
};

export const SOUNDTRACK_CATALOG_RELEASE_TAG = "soundtrack-catalog-v1";
export const SOUNDTRACK_CATALOG_RELEASE_URL =
  `https://github.com/ardevdevts/ascbook/releases/download/${SOUNDTRACK_CATALOG_RELEASE_TAG}`;
export const SOUNDTRACK_CATALOG_MANIFEST_URL =
  `https://github.com/ardevdevts/ascbook/releases/download/${SOUNDTRACK_CATALOG_RELEASE_TAG}/catalog.json`;

export const SOUNDTRACK_MOOD_LABELS: Record<SoundtrackMoodGroup, string> = {
  eerie: "Eerie · ominous",
  tender: "Tender · melancholy",
  wondrous: "Wondrous · hopeful",
  whimsical: "Whimsical · playful",
  tense: "Tense · dangerous",
  reflective: "Reflective · peaceful",
};

const PD_MUSOPEN = "Public domain (Musopen)";
const PD_URL = "https://creativecommons.org/publicdomain/mark/1.0/";
const CC0 = "CC0 1.0";
const CC0_URL = "https://creativecommons.org/publicdomain/zero/1.0/";
const CC_BY_3 = "CC BY 3.0";
const CC_BY_3_URL = "https://creativecommons.org/licenses/by/3.0/";
const CC_BY_3_US = "CC BY 3.0 US";
const CC_BY_3_US_URL = "https://creativecommons.org/licenses/by/3.0/us/";
const CC_BY_4 = "CC BY 4.0";
const CC_BY_4_URL = "https://creativecommons.org/licenses/by/4.0/";

const COMMONS = "Wikimedia Commons";

type TrackInput = Omit<
  SoundtrackCatalogSpecTrack,
  "sourceName" | "mood"
> & { sourceName?: string; mood?: string };

function track(input: TrackInput): SoundtrackCatalogSpecTrack {
  return {
    ...input,
    mood: input.mood ?? SOUNDTRACK_MOOD_LABELS[input.moodGroup],
    sourceName: input.sourceName ?? COMMONS,
  };
}

const classical = (
  input: Omit<TrackInput, "kind" | "sourceName" | "mood"> & {
    sourceName?: string;
    mood?: string;
  },
) => track({ ...input, kind: "classical" });

const ambient = (
  input: Omit<TrackInput, "kind" | "sourceName" | "mood" | "performer" | "year"> & {
    sourceName?: string;
    mood?: string;
    performer?: string;
    year?: string;
  },
) =>
  track({
    ...input,
    kind: "ambient",
    performer: input.performer ?? "Kevin MacLeod",
    year: input.year ?? "2014",
  });

const kevinClassical = (
  input: Omit<TrackInput, "kind" | "sourceName" | "mood"> & {
    sourceName?: string;
    mood?: string;
  },
) => track({ ...input, kind: "classical", sourceName: input.sourceName ?? COMMONS });

export const SOUNDTRACK_CATALOG_SPEC: SoundtrackCatalogSpecTrack[] = [
  // ---------------------------------------------------------------------
  // Eerie · ominous
  // ---------------------------------------------------------------------
  kevinClassical({
    id: "bach-toccata-fugue",
    moodGroup: "eerie",
    title: "Toccata and Fugue in D Minor, BWV 565",
    composer: "Johann Sebastian Bach",
    year: "c. 1704",
    performer: "Kevin MacLeod",
    description:
      "A towering organ prelude and fugue: dramatic, Gothic, and unmistakably ominous, with a famous opening that feels like a door creaking open.",
    traits: ["eerie", "ominous", "gothic", "dramatic", "organ", "dread", "theatrical", "classical"],
    instrumentation: "pipe organ",
    useFor:
      "haunted houses, gothic settings, ominous discoveries, dramatic reveals, old secrets, and supernatural dread",
    avoidFor: "light romance, comedy, calm reflection, or cheerful scenes",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "A Gothic, ominous flourish.",
    sourceTitle: "File:Kevin MacLeod - J S Bach Toccata and Fugue in D Minor.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  classical({
    id: "mozart-dissonance-quartet",
    moodGroup: "eerie",
    title: "String Quartet No. 19 in C Major, K. 465 'Dissonance' — I. Adagio – Allegro",
    composer: "Wolfgang Amadeus Mozart",
    year: "1785",
    performer: "Musopen String Quartet",
    description:
      "A strange, shadowy slow introduction that slips into restless motion: uncanny and suspenseful, like a polite room with something wrong beneath it.",
    traits: ["eerie", "unsettling", "mysterious", "dissonant", "classical", "chamber", "suspenseful", "tense"],
    instrumentation: "string quartet",
    useFor:
      "uneasy conversations, strange houses, secrets, subtle dread, and moments when something feels slightly off",
    avoidFor: "action, triumph, cheerfulness, or straightforward romance",
    energy: 3,
    warmth: 2,
    defaultVolume: 0.5,
    cueReason: "Something feels slightly off.",
    sourceTitle:
      "File:Mozart - String Quartet No. 19 in C major, K465 'Dissonance' - I. Adagio - Allegro (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "beethoven-malinconia",
    moodGroup: "eerie",
    title: "String Quartet No. 6 in B-flat Major, Op. 18 No. 6 — IV. La malinconia",
    composer: "Ludwig van Beethoven",
    year: "1800",
    performer: "Musopen String Quartet",
    description:
      "A brooding, halting slow movement that feels like a heavy thought you cannot put down, with sudden shadows and a haunted hush.",
    traits: ["eerie", "melancholy", "brooding", "unsettling", "slow", "classical", "chamber", "ominous"],
    instrumentation: "string quartet",
    useFor:
      "grief that will not lift, eerie quiet, old memories, lonely rooms, and a creeping sense of unease",
    avoidFor: "bright adventure, comedy, action, or comfort",
    energy: 1,
    warmth: 2,
    defaultVolume: 0.52,
    cueReason: "A brooding, haunted pause.",
    sourceTitle:
      "File:Beethoven - String Quartet No. 6 in B flat major, Op. 18 No. 6 - IV. La malinconia (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "mendelssohn-hebrides",
    moodGroup: "eerie",
    title: "The Hebrides Overture, Op. 26 ('Fingal's Cave')",
    composer: "Felix Mendelssohn",
    year: "1830",
    performer: "Musopen Symphony Orchestra",
    description:
      "Dark, rolling strings and distant brass evoke a cold sea and a sea cave: mysterious, majestic, and quietly threatening.",
    traits: ["eerie", "mysterious", "brooding", "seascape", "orchestral", "dramatic", "classical", "ominous"],
    instrumentation: "orchestra, strings, woodwinds, brass",
    useFor:
      "stormy coasts, forbidding landscapes, ancient places, ominous journeys, and supernatural weather",
    avoidFor: "cozy interiors, comedy, light romance, or playful scenes",
    energy: 3,
    warmth: 2,
    defaultVolume: 0.46,
    cueReason: "A dark, mysterious landscape.",
    sourceTitle: "File:Mendelssohn - Hebrides Overture, Op. 26 (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "tchaikovsky-pathetique-first",
    moodGroup: "eerie",
    title: "Symphony No. 6 in B Minor, Op. 74 'Pathétique' — I. Adagio – Allegro non troppo",
    composer: "Pyotr Ilyich Tchaikovsky",
    year: "1893",
    performer: "Musopen Symphony Orchestra",
    description:
      "A dark, fateful opening that gathers into restless, anguished motion: ominous and grand, with a sense of approaching tragedy.",
    traits: ["eerie", "ominous", "tragic", "dramatic", "dark", "orchestral", "classical", "suspenseful"],
    instrumentation: "orchestra, low strings, woodwinds, brass",
    useFor: "foreboding, doomed plans, dramatic confrontations, dark revelations, and impending loss",
    avoidFor: "light comedy, peaceful rest, playful scenes, or happy celebrations",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "A dark, fateful turn.",
    sourceTitle:
      "File:Tchaikovsky - Symphony No. 6 in B minor, Op. 74 'Pathétique' - I. Adagio - Allegro non troppo (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  ambient({
    id: "km-horroriffic",
    moodGroup: "eerie",
    title: "Horroriffic",
    composer: "Kevin MacLeod",
    year: "2018",
    description:
      "A creeping, dissonant horror bed: tense, shadowy, and unsettling, with a sly edge of black humor.",
    traits: ["eerie", "ominous", "horror", "dissonant", "suspenseful", "dark", "instrumental", "uneasy"],
    instrumentation: "synthesizer, percussion, effects",
    useFor:
      "haunted places, creeping dread, strange noises, gothic tension, and a sinister reveal",
    avoidFor: "tender moments, calm reflection, comedy, or cheerful scenes",
    energy: 3,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "A creeping, uneasy shadow.",
    sourceTitle: "File:Kevin MacLeod - Horroriffic.ogg",
    license: CC0,
    licenseUrl: CC0_URL,
  }),
  ambient({
    id: "km-alien-spaceship-atmosphere",
    moodGroup: "eerie",
    title: "Alien Spaceship Atmosphere",
    composer: "Kevin MacLeod",
    year: "2016",
    description:
      "A humming, otherworldly drone: cold, strange, and quietly ominous, like standing inside something that should not exist.",
    traits: ["eerie", "ominous", "sci-fi", "atmospheric", "drone", "strange", "instrumental", "mysterious"],
    instrumentation: "synthesizer, drones, effects",
    useFor:
      "strange machines, alien places, eerie quiet, science-fiction dread, and uncanny discoveries",
    avoidFor: "warm human scenes, comedy, action, or cheerful moments",
    energy: 1,
    warmth: 1,
    defaultVolume: 0.48,
    cueReason: "Something strange is humming.",
    sourceTitle: "File:Kevin MacLeod - Alien Spaceship Atmosphere (cc0).ogg",
    license: CC0,
    licenseUrl: CC0_URL,
  }),
  ambient({
    id: "km-ouroboros",
    moodGroup: "eerie",
    title: "Ouroboros (Full Mix)",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A dark, circling cinematic bed with ritual weight: ominous, patient, and uneasy, like a ritual gathering in the dark.",
    traits: ["eerie", "ominous", "ritual", "dark", "cinematic", "suspenseful", "instrumental", "dramatic"],
    instrumentation: "synthesizer, strings, percussion",
    useFor: "rituals, conspiracies, ancient places, slow-building dread, and sinister ceremonies",
    avoidFor: "light comedy, cozy scenes, cheerful moments, or fast action",
    energy: 3,
    warmth: 1,
    defaultVolume: 0.46,
    cueReason: "A dark ritual gathers.",
    sourceTitle: "File:Kevin MacLeod - Ouroboros - Full Mix.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),

  // ---------------------------------------------------------------------
  // Tender · melancholy
  // ---------------------------------------------------------------------
  classical({
    id: "grieg-death-of-aase",
    moodGroup: "tender",
    title: "Peer Gynt Suite No. 1, Op. 46 — II. The Death of Åse",
    composer: "Edvard Grieg",
    year: "1875",
    performer: "Musopen Symphony Orchestra",
    description:
      "A slow, aching string lament: tender, resigned, and deeply sad, like sitting beside someone at the end.",
    traits: ["tender", "melancholy", "mournful", "quiet", "strings", "classical", "sorrowful", "intimate"],
    instrumentation: "strings, orchestra",
    useFor: "farewells, deathbeds, grief, quiet mourning, and the aftermath of loss",
    avoidFor: "action, comedy, celebration, or tense confrontation",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A quiet, mournful farewell.",
    sourceTitle:
      "File:Grieg - Peer Gynt Suite No. 1, Op. 46 - II. The Death of Aase (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "beethoven-erocia-funeral",
    moodGroup: "tender",
    title: "Symphony No. 3 in E-flat Major, Op. 55 'Eroica' — II. Marcia funebre: Adagio assai",
    composer: "Ludwig van Beethoven",
    year: "1804",
    performer: "Musopen Symphony Orchestra",
    description:
      "A solemn funeral march that swells from quiet sorrow into noble grief: heavy, tender, and deeply human.",
    traits: ["tender", "melancholy", "funeral", "solemn", "orchestral", "classical", "grief", "slow"],
    instrumentation: "orchestra, strings, woodwinds, horns",
    useFor: "funerals, remembrance, loss, solemn reflection, and the weight of a difficult choice",
    avoidFor: "fast action, comedy, light romance, or cheerful scenes",
    energy: 2,
    warmth: 3,
    defaultVolume: 0.5,
    cueReason: "A solemn moment of grief.",
    sourceTitle:
      "File:Beethoven - Symphony No. 3 in E flat major, Op. 55 'Eroica' - II. Marcia funebre. Adagio assai (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "borodin-notturno",
    moodGroup: "tender",
    title: "String Quartet No. 2 in D Major — III. Notturno: Andante",
    composer: "Alexander Borodin",
    year: "1881",
    performer: "Musopen String Quartet",
    description:
      "A warm, singing cello melody wrapped in strings: tender, romantic, and quietly wistful, like a memory held close.",
    traits: ["tender", "melancholy", "romantic", "warm", "intimate", "strings", "classical", "lyrical"],
    instrumentation: "string quartet, cello, violin",
    useFor: "quiet intimacy, memories, gentle romance, reconciliation, and tender goodbyes",
    avoidFor: "danger, comedy, fast action, or celebration",
    energy: 2,
    warmth: 5,
    defaultVolume: 0.56,
    cueReason: "A tender, wistful memory.",
    sourceTitle:
      "File:Borodin - String Quartet No. 2 in D major - III. Notturno. Andante (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "dvorak-american-lento",
    moodGroup: "tender",
    title: "String Quartet No. 12 in F Major, Op. 96 'American' — II. Lento",
    composer: "Antonín Dvořák",
    year: "1893",
    performer: "Musopen String Quartet",
    description:
      "A homesick, hymn-like slow movement: gentle, spacious, and tinged with longing for somewhere far away.",
    traits: ["tender", "melancholy", "nostalgic", "warm", "quiet", "strings", "classical", "yearning"],
    instrumentation: "string quartet",
    useFor: "longing, homesickness, quiet evenings, letters, memories, and gentle sadness",
    avoidFor: "danger, action, comedy, or triumphant scenes",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A quiet ache of longing.",
    sourceTitle:
      "File:Dvořák - String Quartet No. 12 in F major, Op. 96 'American' - II. Lento (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "tchaikovsky-pathetique-finale",
    moodGroup: "tender",
    title: "Symphony No. 6 in B Minor, Op. 74 'Pathétique' — IV. Finale: Adagio lamentoso",
    composer: "Pyotr Ilyich Tchaikovsky",
    year: "1893",
    performer: "Musopen Symphony Orchestra",
    description:
      "A slow, sinking lament that seems to fade into silence: heartbreaking, tender, and final.",
    traits: ["tender", "melancholy", "tragic", "sorrowful", "orchestral", "classical", "slow", "farewell"],
    instrumentation: "orchestra, strings, woodwinds, horns",
    useFor: "loss, endings, tragic aftermath, deep sorrow, and quiet despair",
    avoidFor: "hope, action, comedy, or new beginnings",
    energy: 1,
    warmth: 3,
    defaultVolume: 0.52,
    cueReason: "A sorrowful, fading farewell.",
    sourceTitle:
      "File:Tchaikovsky - Symphony No. 6 in B minor, Op. 74 'Pathétique' - IV. Finale – Adagio lamentoso (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  ambient({
    id: "km-mourning-song",
    moodGroup: "tender",
    title: "Mourning Song",
    composer: "Kevin MacLeod",
    year: "2011",
    description:
      "A small, quiet lament: tender, sad, and restrained, like a held breath after bad news.",
    traits: ["tender", "melancholy", "mournful", "quiet", "slow", "instrumental", "sorrowful", "intimate"],
    instrumentation: "synthesizer, strings, piano",
    useFor: "grief, quiet goodbyes, loneliness, and the aftermath of loss",
    avoidFor: "action, comedy, celebration, or tension",
    energy: 1,
    warmth: 3,
    defaultVolume: 0.52,
    cueReason: "A quiet lament.",
    sourceTitle: "File:Kevin MacLeod - Mourning Song.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  ambient({
    id: "km-clean-soul",
    moodGroup: "tender",
    title: "Clean Soul",
    composer: "Kevin MacLeod",
    year: "2013",
    description:
      "A warm, gentle ambient piece: tender and consoling, with a soft ache underneath.",
    traits: ["tender", "melancholy", "warm", "gentle", "reflective", "instrumental", "consoling", "intimate"],
    instrumentation: "piano, synthesizer, strings",
    useFor: "gentle intimacy, recovery, memories, quiet companionship, and tender pauses",
    avoidFor: "danger, fast action, comedy, or tension",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A gentle, tender pause.",
    sourceTitle: "File:Kevin MacLeod - Clean Soul.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  ambient({
    id: "km-peaceful-desolation",
    moodGroup: "tender",
    title: "Peaceful Desolation",
    composer: "Kevin MacLeod",
    year: "2012",
    description:
      "Slow, parallel chords over a sparse bed: lonely but calm, like an empty room at dusk.",
    traits: ["tender", "melancholy", "sparse", "quiet", "atmospheric", "instrumental", "wistful", "lonely"],
    instrumentation: "synthesizer, pads",
    useFor: "loneliness, quiet aftermath, empty places, reflection, and gentle sadness",
    avoidFor: "action, comedy, celebration, or fast scenes",
    energy: 1,
    warmth: 2,
    defaultVolume: 0.5,
    cueReason: "A quiet, lonely space.",
    sourceTitle: "File:Peaceful Desolation (Kevin MacLeod) (ISRC USUAN1200017).oga",
    license: CC_BY_3_US,
    licenseUrl: CC_BY_3_US_URL,
  }),

  // ---------------------------------------------------------------------
  // Wondrous · hopeful
  // ---------------------------------------------------------------------
  classical({
    id: "beethoven-erocia-first",
    moodGroup: "wondrous",
    title: "Symphony No. 3 in E-flat Major, Op. 55 'Eroica' — I. Allegro con brio",
    composer: "Ludwig van Beethoven",
    year: "1804",
    performer: "Musopen Symphony Orchestra",
    description:
      "Bold, surging orchestral energy: heroic, optimistic, and full of forward motion, like a horizon opening up.",
    traits: ["wondrous", "heroic", "hopeful", "energetic", "orchestral", "classical", "triumphant", "daring"],
    instrumentation: "orchestra, strings, brass, timpani",
    useFor: "new beginnings, heroic choices, dawn, discovery, and determined hope",
    avoidFor: "grief, quiet reflection, eerie scenes, or light comedy",
    energy: 5,
    warmth: 3,
    defaultVolume: 0.46,
    cueReason: "A bold, hopeful surge.",
    sourceTitle:
      "File:Beethoven - Symphony No. 3 in E flat major, Op. 55 'Eroica' - I. Allegro con brio (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "mendelssohn-italian-first",
    moodGroup: "wondrous",
    title: "Symphony No. 4 in A Major, Op. 90 'Italian' — I. Allegro vivace",
    composer: "Felix Mendelssohn",
    year: "1833",
    performer: "Musopen Symphony Orchestra",
    description:
      "Sunlit, dancing orchestral motion: bright, joyful, and full of wonder, like a spring morning in a new city.",
    traits: ["wondrous", "hopeful", "bright", "joyful", "orchestral", "classical", "sunny", "lively"],
    instrumentation: "orchestra, strings, woodwinds, brass",
    useFor: "arrivals, celebrations, bright mornings, travel, and joyful discovery",
    avoidFor: "grief, danger, darkness, or quiet tension",
    energy: 5,
    warmth: 4,
    defaultVolume: 0.46,
    cueReason: "A bright, wondering arrival.",
    sourceTitle:
      "File:Mendelssohn - Symphony No. 4 in A major, Op. 90 'Italian' - I. Allegro vivace (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "dvorak-american-first",
    moodGroup: "wondrous",
    title: "String Quartet No. 12 in F Major, Op. 96 'American' — I. Allegro ma non troppo",
    composer: "Antonín Dvořák",
    year: "1893",
    performer: "Musopen String Quartet",
    description:
      "Open, rolling strings with a folk-like lilt: fresh, hopeful, and quietly expansive, like wide countryside after rain.",
    traits: ["wondrous", "hopeful", "open", "pastoral", "strings", "classical", "warm", "folk-like"],
    instrumentation: "string quartet",
    useFor: "journeys, fresh starts, open landscapes, recovery, and quiet optimism",
    avoidFor: "danger, grief, irony, or fast action",
    energy: 3,
    warmth: 4,
    defaultVolume: 0.5,
    cueReason: "A fresh, open horizon.",
    sourceTitle:
      "File:Dvořák - String Quartet No. 12 in F major, Op. 96 'American' - I. Allegro ma non troppo (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "smetana-vltava",
    moodGroup: "wondrous",
    title: "Má Vlast — Vltava (The Moldau)",
    composer: "Bedřich Smetana",
    year: "1874",
    performer: "Musopen Symphony Orchestra",
    description:
      "A river's journey in music: flowing, luminous, and majestic, broadening from a gentle spring into a wide, hopeful current.",
    traits: ["wondrous", "hopeful", "flowing", "majestic", "orchestral", "classical", "pastoral", "lyrical"],
    instrumentation: "orchestra, strings, flutes, harp, horns",
    useFor: "wide landscapes, journeys, wonder, renewal, and a sweeping sense of scale",
    avoidFor: "claustrophobic dread, comedy, or intimate interior scenes",
    energy: 3,
    warmth: 4,
    defaultVolume: 0.48,
    cueReason: "A sweeping, hopeful wonder.",
    sourceTitle: "File:Smetana - Má Vlast - Vltava (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "mozart-zauberflote-overture",
    moodGroup: "wondrous",
    title: "Die Zauberflöte, K. 620 — Overture",
    composer: "Wolfgang Amadeus Mozart",
    year: "1791",
    performer: "Musopen Symphony Orchestra",
    description:
      "Solemn chords open into a bright, noble allegro: magical, ceremonial, and full of promise, like a curtain rising on a wonder.",
    traits: ["wondrous", "hopeful", "noble", "magical", "orchestral", "classical", "bright", "ceremonial"],
    instrumentation: "orchestra, strings, woodwinds, brass, timpani",
    useFor: "magical discoveries, noble quests, ceremonies, and hopeful turning points",
    avoidFor: "gritty danger, quiet grief, or mundane comedy",
    energy: 3,
    warmth: 3,
    defaultVolume: 0.48,
    cueReason: "A noble, magical turning point.",
    sourceTitle: "File:Mozart - Die Zauberflöte, K620 - Overture (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  ambient({
    id: "km-healing",
    moodGroup: "wondrous",
    title: "Healing",
    composer: "Kevin MacLeod",
    year: "2012",
    description:
      "A calming, pentatonic ambient piece: warm, mystical, and quietly hopeful, like a slow return to strength.",
    traits: ["wondrous", "hopeful", "calming", "mystical", "gentle", "instrumental", "warm", "restorative"],
    instrumentation: "synthesizer, pads, bells",
    useFor: "recovery, hope, quiet wonder, healing after difficulty, and peaceful renewal",
    avoidFor: "danger, action, comedy, or dark tension",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A quiet return of hope.",
    sourceTitle: "File:Healing (Kevin MacLeod) (ISRC USUAN1200048).oga",
    license: CC_BY_3_US,
    licenseUrl: CC_BY_3_US_URL,
  }),
  ambient({
    id: "km-silver-blue-light",
    moodGroup: "wondrous",
    title: "Silver Blue Light",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A luminous, drifting ambient piece: dreamy, gentle, and full of quiet wonder, like light through water.",
    traits: ["wondrous", "hopeful", "luminous", "dreamy", "gentle", "instrumental", "atmospheric", "magical"],
    instrumentation: "piano, synthesizer, strings",
    useFor: "magical moments, quiet wonder, dream sequences, and hopeful discovery",
    avoidFor: "danger, fast action, comedy, or harsh confrontation",
    energy: 2,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A luminous moment of wonder.",
    sourceTitle: "File:Kevin MacLeod - Silver Blue Light.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  ambient({
    id: "km-reaching-out",
    moodGroup: "wondrous",
    title: "Reaching Out",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A gentle, rising ambient piece: earnest, hopeful, and quietly determined, like reaching toward something better.",
    traits: ["wondrous", "hopeful", "earnest", "gentle", "rising", "instrumental", "warm", "optimistic"],
    instrumentation: "piano, strings, synthesizer",
    useFor: "new beginnings, quiet determination, hope after difficulty, and heartfelt turning points",
    avoidFor: "danger, comedy, grief, or tense confrontation",
    energy: 2,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A hopeful reach forward.",
    sourceTitle: "File:Kevin MacLeod - Reaching Out.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),

  // ---------------------------------------------------------------------
  // Whimsical · playful
  // ---------------------------------------------------------------------
  classical({
    id: "mozart-figaro-overture",
    moodGroup: "whimsical",
    title: "Le nozze di Figaro, K. 492 — Overture",
    composer: "Wolfgang Amadeus Mozart",
    year: "1786",
    performer: "Musopen Symphony Orchestra",
    description:
      "A brisk, conspiratorial overture full of sly turns: playful, clever, and a little mischievous, like a scheme coming together.",
    traits: ["whimsical", "playful", "mischievous", "brisk", "orchestral", "classical", "comic", "light"],
    instrumentation: "orchestra, strings, woodwinds, horns",
    useFor: "comic timing, clever schemes, light mischief, busy households, and playful reveals",
    avoidFor: "danger, grief, solemnity, or intense romance",
    energy: 4,
    warmth: 3,
    defaultVolume: 0.5,
    cueReason: "A playful scheme in motion.",
    sourceTitle: "File:Mozart - Le nozze di Figaro, K492 - Overture (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "mozart-k330-third",
    moodGroup: "whimsical",
    title: "Piano Sonata No. 10 in C Major, K. 330 — III. Allegretto",
    composer: "Wolfgang Amadeus Mozart",
    year: "1783",
    performer: "Vadim Chaimovich",
    description:
      "A light, graceful piano rondo: cheerful, delicate, and playful, with a smile tucked into every phrase.",
    traits: ["whimsical", "playful", "light", "graceful", "piano", "classical", "cheerful", "delicate"],
    instrumentation: "solo piano",
    useFor: "light comedy, domestic scenes, gentle mischief, charming moments, and playful dialogue",
    avoidFor: "danger, grief, darkness, or epic confrontation",
    energy: 2,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A light, playful smile.",
    sourceTitle:
      "File:Mozart, Wolfgang Amadeus — Piano Sonata No. 10 in C major, K. 330, 3rd movement — Vadim Chaimovich — Musopen -8825.mp3",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "grieg-anitras-dance",
    moodGroup: "whimsical",
    title: "Peer Gynt Suite No. 1, Op. 46 — III. Anitra's Dance",
    composer: "Edvard Grieg",
    year: "1875",
    performer: "Musopen Symphony Orchestra",
    description:
      "A delicate, tip-toeing dance with a mysterious shimmer: playful and exotic, like a strange figure moving across a moonlit room.",
    traits: ["whimsical", "playful", "exotic", "delicate", "dance", "orchestral", "classical", "mysterious"],
    instrumentation: "orchestra, strings, flute, triangle",
    useFor: "odd discoveries, charming tricksters, fairy-tale travel, and playful mystery",
    avoidFor: "realistic danger, raw grief, or solemn confrontation",
    energy: 2,
    warmth: 3,
    defaultVolume: 0.5,
    cueReason: "A delicate, whimsical dance.",
    sourceTitle:
      "File:Grieg - Peer Gynt Suite No. 1, Op. 46 - III. Anitra's Dance (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "dvorak-american-molto-vivace",
    moodGroup: "whimsical",
    title: "String Quartet No. 12 in F Major, Op. 96 'American' — III. Molto vivace",
    composer: "Antonín Dvořák",
    year: "1893",
    performer: "Musopen String Quartet",
    description:
      "A springy, folk-flavored scherzo: lively, playful, and full of good humor, like a dance breaking out in a kitchen.",
    traits: ["whimsical", "playful", "lively", "folk-like", "strings", "classical", "dance", "bright"],
    instrumentation: "string quartet",
    useFor: "comic relief, lively gatherings, playful chases, and cheerful village scenes",
    avoidFor: "grief, horror, solemnity, or slow reflection",
    energy: 4,
    warmth: 4,
    defaultVolume: 0.48,
    cueReason: "A lively, playful scherzo.",
    sourceTitle:
      "File:Dvořák - String Quartet No. 12 in F major, Op. 96 'American' - III. Molto vivace (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "haydn-lark-finale",
    moodGroup: "whimsical",
    title: "String Quartet in D Major, Op. 64 No. 5 'The Lark' — IV. Finale: Vivace",
    composer: "Joseph Haydn",
    year: "1790",
    performer: "Musopen String Quartet",
    description:
      "A quick, quicksilver finale: light on its feet, playful, and full of clever little turns.",
    traits: ["whimsical", "playful", "quick", "light", "strings", "classical", "graceful", "comic"],
    instrumentation: "string quartet",
    useFor: "light comedy, clever plans, quick repartee, and cheerful escapades",
    avoidFor: "danger, grief, solemnity, or deep romance",
    energy: 4,
    warmth: 4,
    defaultVolume: 0.5,
    cueReason: "A quick, playful flourish.",
    sourceTitle:
      "File:Haydn - String Quartet, Op. 64 No. 5 in D major 'The Lark' - IV. Finale. Vivace (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  ambient({
    id: "km-monkeys-spinning-monkeys",
    moodGroup: "whimsical",
    title: "Monkeys Spinning Monkeys",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A light, bouncy piece with bright flutes and pizzicato strings: playful, silly, and impossible not to smile at.",
    traits: ["whimsical", "playful", "light", "comic", "bright", "instrumental", "mischievous", "bouncy"],
    instrumentation: "flute, pizzicato strings, percussion",
    useFor: "comic relief, playful chaos, silly mishaps, and light-hearted scenes",
    avoidFor: "grief, danger, solemnity, or serious confrontation",
    energy: 3,
    warmth: 4,
    defaultVolume: 0.48,
    cueReason: "A playful bit of mischief.",
    sourceTitle: "File:Kevin MacLeod - Monkeys Spinning Monkeys.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  ambient({
    id: "km-scheming-weasel",
    moodGroup: "whimsical",
    title: "Scheming Weasel (Faster Version)",
    composer: "Kevin MacLeod",
    year: "2006",
    description:
      "A cartoonish, tiptoeing scheme: sneaky, playful, and a little dark around the edges, like a plan going sideways.",
    traits: ["whimsical", "playful", "sneaky", "mischievous", "cartoonish", "instrumental", "bouncy", "clever"],
    instrumentation: "synthesizer, pizzicato, percussion",
    useFor: "clever schemes, sneaking around, comic tension, and mischievous sidekicks",
    avoidFor: "sincere grief, romance, or serious danger",
    energy: 3,
    warmth: 3,
    defaultVolume: 0.48,
    cueReason: "A sneaky little scheme.",
    sourceTitle: "File:Scheming Weasel faster version (Kevin MacLeod) (ISRC USUAN1100085).oga",
    license: CC_BY_3_US,
    licenseUrl: CC_BY_3_US_URL,
  }),
  ambient({
    id: "km-pixel-peeker-polka",
    moodGroup: "whimsical",
    title: "Pixel Peeker Polka (Faster Version)",
    composer: "Kevin MacLeod",
    year: "2011",
    description:
      "An 8-bit-flavored electronic polka: quirky, bouncy, and cheerfully retro, like a game character causing trouble.",
    traits: ["whimsical", "playful", "quirky", "retro", "chiptune", "instrumental", "energetic", "comic"],
    instrumentation: "synthesizer, chiptune, percussion",
    useFor: "quirky comedy, retro adventures, playful chaos, and odd little discoveries",
    avoidFor: "grief, horror, solemnity, or slow reflection",
    energy: 4,
    warmth: 3,
    defaultVolume: 0.46,
    cueReason: "A quirky, playful polka.",
    sourceTitle: "File:Kevin MacLeod - Pixel Peeker Polka - faster.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),

  // ---------------------------------------------------------------------
  // Tense · dangerous
  // ---------------------------------------------------------------------
  classical({
    id: "beethoven-coriolan",
    moodGroup: "tense",
    title: "Coriolan Overture, Op. 62",
    composer: "Ludwig van Beethoven",
    year: "1807",
    performer: "Musopen Symphony Orchestra",
    description:
      "Sharp, driving orchestral conflict: tense, proud, and dangerous, like a confrontation that cannot be walked away from.",
    traits: ["tense", "dangerous", "dramatic", "urgent", "orchestral", "classical", "confrontational", "driving"],
    instrumentation: "orchestra, strings, brass, timpani",
    useFor: "confrontations, standoffs, dangerous decisions, and escalating conflict",
    avoidFor: "calm reflection, comedy, romance, or gentle wonder",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "A confrontation is building.",
    sourceTitle: "File:Beethoven - Coriolan Overture, Op. 62 (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "beethoven-egmont",
    moodGroup: "tense",
    title: "Egmont Overture, Op. 84",
    composer: "Ludwig van Beethoven",
    year: "1810",
    performer: "Musopen Symphony Orchestra",
    description:
      "Dark, urgent strings gather into a defiant orchestral surge: tense and dangerous, with courage under pressure.",
    traits: ["tense", "dangerous", "heroic", "dramatic", "orchestral", "classical", "urgent", "defiant"],
    instrumentation: "orchestra, strings, woodwinds, brass, timpani",
    useFor: "resistance, desperate stands, pursuit, and dangerous turning points",
    avoidFor: "peaceful rest, comedy, or light romance",
    energy: 4,
    warmth: 2,
    defaultVolume: 0.44,
    cueReason: "The pressure is mounting.",
    sourceTitle: "File:Beethoven - Egmont Overture, Op. 84 (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "mozart-symphony40-first",
    moodGroup: "tense",
    title: "Symphony No. 40 in G Minor, K. 550 — I. Molto allegro",
    composer: "Wolfgang Amadeus Mozart",
    year: "1788",
    performer: "Musopen Symphony Orchestra",
    description:
      "A restless, urgent theme that keeps pressing forward: anxious and tense, like trouble that will not wait.",
    traits: ["tense", "urgent", "restless", "anxious", "orchestral", "classical", "dramatic", "driving"],
    instrumentation: "orchestra, strings, woodwinds",
    useFor: "rising anxiety, pursuit, difficult choices, and trouble closing in",
    avoidFor: "peaceful rest, comedy, celebration, or gentle romance",
    energy: 4,
    warmth: 2,
    defaultVolume: 0.46,
    cueReason: "A restless sense of trouble.",
    sourceTitle: "File:Mozart - Symphony No. 40 in G minor, K550 - I. Molto allegro (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "brahms-tragic-overture",
    moodGroup: "tense",
    title: "Tragic Overture, Op. 81",
    composer: "Johannes Brahms",
    year: "1880",
    performer: "Musopen Symphony Orchestra",
    description:
      "Heavy, forceful orchestral drama: dark, tragic, and tense, with a sense of consequences closing in.",
    traits: ["tense", "dangerous", "tragic", "dramatic", "orchestral", "classical", "dark", "forceful"],
    instrumentation: "orchestra, strings, brass, timpani",
    useFor: "dangerous stakes, tragic turns, confrontation, and looming disaster",
    avoidFor: "comedy, light romance, calm reflection, or cheerful scenes",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "Consequences are closing in.",
    sourceTitle: "File:Brahms - Tragic Overture, Op. 81 (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "mendelssohn-saltarello",
    moodGroup: "tense",
    title: "Symphony No. 4 in A Major, Op. 90 'Italian' — IV. Saltarello: Presto",
    composer: "Felix Mendelssohn",
    year: "1833",
    performer: "Musopen Symphony Orchestra",
    description:
      "A whirling, headlong dance that spins faster and faster: urgent, frenzied, and dangerous, like a chase through a crowd.",
    traits: ["tense", "dangerous", "fast", "frenzied", "orchestral", "classical", "pursuit", "dramatic"],
    instrumentation: "orchestra, strings, woodwinds, brass, percussion",
    useFor: "chases, escapes, escalating peril, frantic action, and out-of-control celebrations",
    avoidFor: "calm reflection, gentle romance, or quiet grief",
    energy: 5,
    warmth: 2,
    defaultVolume: 0.42,
    cueReason: "A headlong, dangerous rush.",
    sourceTitle:
      "File:Mendelssohn - Symphony No. 4 in A major, Op. 90 'Italian' - IV. Saltarello. Presto (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  ambient({
    id: "km-devastation-and-revenge",
    moodGroup: "tense",
    title: "Devastation and Revenge",
    composer: "Kevin MacLeod",
    year: "2011",
    description:
      "A dark, driving cinematic cue: threatening, dramatic, and full of dangerous momentum.",
    traits: ["tense", "dangerous", "dramatic", "epic", "dark", "instrumental", "driving", "threatening"],
    instrumentation: "orchestra, percussion, choir-like synth, brass",
    useFor: "confrontations, pursuit, dangerous stakes, and looming threat",
    avoidFor: "calm reflection, comedy, tender moments, or light romance",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "Danger is closing in.",
    sourceTitle: "File:Kevin MacLeod - Devastation and Revenge.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  ambient({
    id: "km-strength-of-the-titans",
    moodGroup: "tense",
    title: "Strength of the Titans",
    composer: "Kevin MacLeod",
    year: "2020",
    description:
      "A short, massive orchestral burst: powerful, intense, and dangerous, like something enormous waking up.",
    traits: ["tense", "dangerous", "epic", "powerful", "dramatic", "instrumental", "heroic", "intense"],
    instrumentation: "orchestra, brass, percussion, choir-like synth",
    useFor: "epic confrontations, giant threats, dangerous arrivals, and high-stakes clashes",
    avoidFor: "quiet reflection, comedy, tenderness, or light scenes",
    energy: 5,
    warmth: 1,
    defaultVolume: 0.42,
    cueReason: "Something enormous is coming.",
    sourceTitle: "File:Strength Of The Titans by Kevin MacLeod.ogg",
    license: CC_BY_4,
    licenseUrl: CC_BY_4_URL,
    fadeSeconds: 1.6,
  }),
  ambient({
    id: "km-master-of-the-feast",
    moodGroup: "tense",
    title: "Master of the Feast",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A dark, stately, menacing piece: grand and threatening, like a dangerous host presiding over a feast.",
    traits: ["tense", "dangerous", "sinister", "dramatic", "dark", "instrumental", "majestic", "menacing"],
    instrumentation: "synthesizer, strings, percussion",
    useFor: "sinister villains, dangerous gatherings, dark ceremonies, and menacing reveals",
    avoidFor: "light comedy, cozy scenes, or gentle romance",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "A menacing presence takes the room.",
    sourceTitle: "File:Kevin MacLeod - Master of the Feast.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),

  // ---------------------------------------------------------------------
  // Reflective · peaceful
  // ---------------------------------------------------------------------
  classical({
    id: "bach-goldberg-aria",
    moodGroup: "reflective",
    title: "Goldberg Variations, BWV 988 — Aria",
    composer: "Johann Sebastian Bach",
    year: "1741",
    performer: "Musopen collection recording",
    description:
      "A calm, noble aria: spacious, reflective, and quietly consoling, like a deep breath in a quiet room.",
    traits: ["reflective", "peaceful", "serene", "gentle", "piano", "classical", "contemplative", "slow"],
    instrumentation: "solo piano",
    useFor: "quiet reflection, reading pauses, gentle resolution, safety, and calm afterglow",
    avoidFor: "danger, action, comedy, or tense confrontation",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.56,
    cueReason: "A calm, reflective pause.",
    sourceTitle: "File:Bach, Goldberg Variations, Aria (Musopen version).ogg",
    license: CC0,
    licenseUrl: CC0_URL,
  }),
  kevinClassical({
    id: "bach-sheep-may-safely-graze",
    moodGroup: "reflective",
    title: "Sheep May Safely Graze, BWV 208",
    composer: "Johann Sebastian Bach",
    year: "1713",
    performer: "Kevin MacLeod",
    description:
      "A tender pastoral melody: safe, warm, and unhurried, like sunlight falling on a quiet field.",
    traits: ["reflective", "peaceful", "pastoral", "serene", "gentle", "classical", "warm", "consoling"],
    instrumentation: "piano, strings, flute",
    useFor: "safety, homecoming, gentle recovery, peaceful companionship, and calm reflection",
    avoidFor: "danger, tension, grief, or fast action",
    energy: 1,
    warmth: 5,
    defaultVolume: 0.54,
    cueReason: "A safe, gentle calm.",
    sourceTitle: "File:Kevin MacLeod - J S Bach Sheep May Safely Graze - BWV 208.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  classical({
    id: "haydn-lark-adagio",
    moodGroup: "reflective",
    title: "String Quartet in D Major, Op. 64 No. 5 'The Lark' — II. Adagio: Cantabile",
    composer: "Joseph Haydn",
    year: "1790",
    performer: "Musopen String Quartet",
    description:
      "A singing, unhurried slow movement: graceful, peaceful, and clear-eyed, with a soft glow.",
    traits: ["reflective", "peaceful", "lyrical", "gentle", "strings", "classical", "serene", "singing"],
    instrumentation: "string quartet, violin",
    useFor: "quiet afterglow, reflection, gentle companionship, and a calm pause between events",
    avoidFor: "danger, tension, comedy, or fast adventure",
    energy: 1,
    warmth: 5,
    defaultVolume: 0.54,
    cueReason: "A calm, singing pause.",
    sourceTitle:
      "File:Haydn - String Quartet, Op. 64 No. 5 in D major 'The Lark' - II. Adagio. Cantabile (Musopen String Quartet).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "borodin-steppes",
    moodGroup: "reflective",
    title: "In the Steppes of Central Asia",
    composer: "Alexander Borodin",
    year: "1880",
    performer: "Musopen Symphony Orchestra",
    description:
      "A wide, still orchestral landscape: spacious, reflective, and peaceful, like distance opening out before you.",
    traits: ["reflective", "peaceful", "vast", "pastoral", "orchestral", "classical", "serene", "contemplative"],
    instrumentation: "orchestra, strings, woodwinds, horn",
    useFor: "wide landscapes, long journeys, reflection, quiet wonder, and calm solitude",
    avoidFor: "fast action, danger, comedy, or tense confrontation",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A wide, peaceful stillness.",
    sourceTitle: "File:Borodin - In the Steppes of Central Asia (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  classical({
    id: "brahms-symphony3-andante",
    moodGroup: "reflective",
    title: "Symphony No. 3 in F Major, Op. 90 — II. Andante",
    composer: "Johannes Brahms",
    year: "1883",
    performer: "Musopen Symphony Orchestra",
    description:
      "A warm, unhurried orchestral Andante: thoughtful, gentle, and quietly consoling.",
    traits: ["reflective", "peaceful", "warm", "gentle", "orchestral", "classical", "serene", "thoughtful"],
    instrumentation: "orchestra, strings, woodwinds",
    useFor: "reflection, calm companionship, quiet resolution, and a peaceful pause",
    avoidFor: "danger, action, comedy, or tense confrontation",
    energy: 2,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A warm, thoughtful pause.",
    sourceTitle: "File:Brahms - Symphony No. 3 in F major, Op. 90 - II. Andante (Musopen Symphony).flac",
    license: PD_MUSOPEN,
    licenseUrl: PD_URL,
  }),
  ambient({
    id: "km-on-the-passing-of-time",
    moodGroup: "reflective",
    title: "On the Passing of Time",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A gentle, unhurried reflection on time: nostalgic, peaceful, and quietly bittersweet.",
    traits: ["reflective", "peaceful", "nostalgic", "gentle", "slow", "instrumental", "contemplative", "warm"],
    instrumentation: "piano, synthesizer, strings",
    useFor: "memories, passing seasons, quiet reflection, and calm afterglow",
    avoidFor: "danger, fast action, comedy, or tense confrontation",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A quiet reflection on time.",
    sourceTitle: "File:Kevin MacLeod - On the Passing of Time.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
  ambient({
    id: "km-limit-70",
    moodGroup: "reflective",
    title: "Limit 70",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A mellow Moog-and-ukulele groove: warm, laid-back, and peacefully reflective, like a slow drive home.",
    traits: ["reflective", "peaceful", "mellow", "warm", "laid-back", "instrumental", "nostalgic", "gentle"],
    instrumentation: "Moog synthesizer, ukulele, drum machine",
    useFor: "calm drives, warm afternoons, quiet reflection, and easy companionship",
    avoidFor: "danger, fast action, comedy, or tension",
    energy: 2,
    warmth: 5,
    defaultVolume: 0.5,
    cueReason: "A mellow, easy pause.",
    sourceTitle: "File:Kevin MacLeod - Limit 70.ogg",
    license: CC0,
    licenseUrl: CC0_URL,
  }),
  ambient({
    id: "km-dream-culture",
    moodGroup: "reflective",
    title: "Dream Culture",
    composer: "Kevin MacLeod",
    year: "2014",
    description:
      "A floating, dreamy ambient bed: peaceful, spacious, and gently reflective, like drifting between sleep and thought.",
    traits: ["reflective", "peaceful", "dreamy", "ambient", "gentle", "instrumental", "floating", "contemplative"],
    instrumentation: "synthesizer, pads, piano",
    useFor: "dream sequences, quiet reflection, calm transitions, and peaceful pauses",
    avoidFor: "danger, fast action, comedy, or harsh confrontation",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A floating, peaceful pause.",
    sourceTitle: "File:Kevin MacLeod - Dream Culture.ogg",
    license: CC_BY_3,
    licenseUrl: CC_BY_3_URL,
  }),
];

export function attributionFor(track: SoundtrackCatalogSpecTrack): string {
  const composer =
    track.composer === track.performer
      ? `"${track.title}" by ${track.composer}`
      : `"${track.title}" by ${track.composer}, performed by ${track.performer}`;
  const edited =
    "Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized.";
  if (track.license.startsWith("CC BY")) {
    const by = track.performer.includes("Kevin MacLeod")
      ? " Kevin MacLeod does not endorse this app."
      : "";
    return `${composer}. Licensed under ${track.license}. ${edited}${by}`;
  }
  if (track.license.startsWith("CC0")) {
    return `${composer}. Recording released under CC0 1.0. ${edited}`;
  }
  if (track.license.startsWith("Public domain")) {
    const note = track.performer.includes("Musopen")
      ? "Musopen released this recording into the public domain."
      : "This recording is in the public domain.";
    return `${composer}. ${note} ${edited}`;
  }
  return `${composer}. ${track.license}. ${edited}`;
}

export function sourcePageUrl(track: SoundtrackCatalogSpecTrack): string {
  return `https://commons.wikimedia.org/wiki/${encodeURIComponent(
    track.sourceTitle.replace(/ /g, "_"),
  )}`;
}
