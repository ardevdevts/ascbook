/**
 * Curated downloadable soundtrack catalog.
 *
 * Every source is a recording whose license is public domain, CC0, or CC BY
 * (never share-alike, non-commercial, or no-derivatives). The catalog contains
 * 30 sparse instrumental tracks with one or two instruments — five in each of
 * the six mood groups — sourced from Wikimedia Commons, ccMixter, and Jamendo.
 *
 * `tool/build_soundtrack_catalog.ts` resolves each source, downloads it, cuts
 * the pinned `startSeconds` excerpt for `loopSeconds`, crossfades the excerpt
 * into a seamless loop, normalizes loudness, encodes the MP3, and writes the
 * manifest with checksums. `tool/upload_soundtrack_catalog.ts` uploads the
 * built MP3s to the GitHub release named by `SOUNDTRACK_CATALOG_RELEASE_TAG`.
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
  kind: "instrumental";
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
  sourceKind: "commons" | "direct";
  sourceTitle?: string;
  sourceName: string;
  sourceUrl: string;
  downloadUrl?: string;
  referer?: string;
  license: string;
  licenseUrl: string;
  loopSeconds: number;
  fadeSeconds: number;
  startSeconds: number;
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

const CC_BY_25 = "CC BY 2.5";
const CC_BY_25_URL = "https://creativecommons.org/licenses/by/2.5/";
const CC_BY_3 = "CC BY 3.0";
const CC_BY_3_URL = "https://creativecommons.org/licenses/by/3.0/";
const CC_BY_3_US = "CC BY 3.0 US";
const CC_BY_3_US_URL = "https://creativecommons.org/licenses/by/3.0/us/";

type TrackInput = Omit<
  SoundtrackCatalogSpecTrack,
  "mood" | "kind" | "fadeSeconds"
> & { mood?: string; fadeSeconds?: number };

function track(input: TrackInput): SoundtrackCatalogSpecTrack {
  return {
    ...input,
    kind: "instrumental",
    mood: input.mood ?? SOUNDTRACK_MOOD_LABELS[input.moodGroup],
    fadeSeconds: input.fadeSeconds ?? 2.4,
  };
}

const ccMixter = (
  input: Omit<
    TrackInput,
    "sourceKind" | "sourceName" | "license" | "licenseUrl" | "referer"
  > & { license?: string; licenseUrl?: string },
) =>
  track({
    ...input,
    sourceKind: "direct",
    sourceName: "ccMixter",
    referer: input.sourceUrl,
    license: input.license ?? CC_BY_3,
    licenseUrl: input.licenseUrl ?? CC_BY_3_URL,
  });

const jamendo = (
  input: Omit<
    TrackInput,
    "sourceKind" | "sourceName" | "license" | "licenseUrl"
  > & { license?: string; licenseUrl?: string },
) =>
  track({
    ...input,
    sourceKind: "direct",
    sourceName: "Jamendo",
    license: input.license ?? CC_BY_3,
    licenseUrl: input.licenseUrl ?? CC_BY_3_URL,
  });

const commons = (
  input: Omit<TrackInput, "sourceKind" | "sourceName" | "license" | "licenseUrl"> & {
    license?: string;
    licenseUrl?: string;
  },
) =>
  track({
    ...input,
    sourceKind: "commons",
    sourceName: "Wikimedia Commons",
    license: input.license ?? CC_BY_3_US,
    licenseUrl: input.licenseUrl ?? CC_BY_3_US_URL,
  });

export const SOUNDTRACK_CATALOG_SPEC: SoundtrackCatalogSpecTrack[] = [
  // ---------------------------------------------------------------------
  // Eerie · ominous
  // ---------------------------------------------------------------------
  jamendo({
    id: "creepy-doll",
    moodGroup: "eerie",
    title: "Creepy Doll",
    composer: "Alexander Blu",
    year: "2017",
    performer: "Alexander Blu",
    description:
      "A music-box melody winds over a soft, pulsing synth bed: creepy, lo-fi, and quietly threatening, like a toy playing in an empty room.",
    traits: [
      "eerie",
      "creepy",
      "ominous",
      "music box",
      "lo-fi",
      "nocturnal",
      "sparse",
      "suspenseful",
    ],
    instrumentation: "music box, soft synth pulse",
    useFor:
      "haunted rooms, uncanny discoveries, strange toys, creeping dread, and moments when something feels wrong",
    avoidFor: "tender romance, comedy, calm reflection, or bright adventure",
    energy: 2,
    warmth: 1,
    defaultVolume: 0.46,
    cueReason: "A creepy, music-box unease.",
    sourceUrl: "https://www.jamendo.com/track/1476517",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1476517&format=mp32",
    loopSeconds: 55,
    startSeconds: 53,
  }),
  jamendo({
    id: "specus",
    moodGroup: "eerie",
    title: "Specus",
    composer: "Z Asmut",
    year: "n.d.",
    performer: "Z Asmut",
    description:
      "A low, pulsing dark-ambient synth pad with a lo-fi edge: shadowy, patient, and uneasy, like a dim corridor that keeps going.",
    traits: [
      "eerie",
      "ominous",
      "dark ambient",
      "drone",
      "lo-fi",
      "atmospheric",
      "sparse",
      "nocturnal",
    ],
    instrumentation: "dark ambient synth pad",
    useFor:
      "dark corridors, uneasy waits, strange houses, supernatural hints, and quiet dread",
    avoidFor: "action, comedy, warmth, or cheerful scenes",
    energy: 2,
    warmth: 1,
    defaultVolume: 0.46,
    cueReason: "A shadowy, pulsing unease.",
    sourceUrl: "https://www.jamendo.com/track/1192225",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1192225&format=mp32",
    loopSeconds: 78,
    startSeconds: 0.5,
  }),
  jamendo({
    id: "dark-piano-requiem",
    moodGroup: "eerie",
    title: "Dark Piano Requiem",
    composer: "Lilith Nyx",
    year: "2026",
    performer: "Lilith Nyx",
    description:
      "Sparse, reverb-soaked piano notes fall slowly into the dark: mournful and uncanny, like a quiet requiem for a place that should be empty.",
    traits: [
      "eerie",
      "ominous",
      "solo piano",
      "slow",
      "sparse",
      "somber",
      "haunting",
      "dark",
    ],
    instrumentation: "solo piano",
    useFor:
      "haunted memories, lonely vigils, gothic interiors, solemn discoveries, and creeping sadness",
    avoidFor: "action, comedy, bright wonder, or fast-moving scenes",
    energy: 1,
    warmth: 2,
    defaultVolume: 0.48,
    cueReason: "A slow, haunted piano hush.",
    sourceUrl: "https://www.jamendo.com/track/2326921",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=2326921&format=mp32",
    loopSeconds: 122,
    startSeconds: 1,
  }),
  jamendo({
    id: "ghost-in-the-music-box",
    moodGroup: "eerie",
    title: "Ghost in the Music Box",
    composer: "Steven Booth",
    year: "2019",
    performer: "Steven Booth",
    description:
      "A ghostly music-box motif drifts through a soft, lo-fi synth haze: fragile, strange, and melancholy, like a memory trying to play itself.",
    traits: [
      "eerie",
      "ominous",
      "music box",
      "atmospheric",
      "lo-fi",
      "haunting",
      "sparse",
      "mysterious",
    ],
    instrumentation: "music box, atmospheric synthesizer",
    useFor:
      "haunted houses, old keepsakes, ghost stories, strange lullabies, and quiet supernatural moments",
    avoidFor: "action, comedy, bright celebration, or grounded realism",
    energy: 2,
    warmth: 2,
    defaultVolume: 0.48,
    cueReason: "A ghostly music-box memory.",
    sourceUrl: "https://www.jamendo.com/track/1715262",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1715262&format=mp32",
    loopSeconds: 140,
    startSeconds: 10.5,
  }),
  jamendo({
    id: "dreamdance-35",
    moodGroup: "eerie",
    title: "DreamDance 35 [ambient]",
    composer: "Hardcore Scm",
    year: "2014",
    performer: "Hardcore Scm",
    description:
      "A long, slow dark-ambient synth drift with muted pulses and low haze: brooding, spacious, and subtly threatening.",
    traits: [
      "eerie",
      "ominous",
      "dark ambient",
      "synth pad",
      "drone",
      "lo-fi",
      "atmospheric",
      "slow",
    ],
    instrumentation: "dark ambient synthesizer",
    useFor:
      "long eerie passages, uneasy exploration, dark dreams, and sustained ominous atmosphere",
    avoidFor: "bright scenes, comedy, romance, or fast action",
    energy: 1,
    warmth: 1,
    defaultVolume: 0.46,
    cueReason: "A long, brooding dark drift.",
    sourceUrl: "https://www.jamendo.com/track/1196241",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1196241&format=mp32",
    loopSeconds: 195,
    startSeconds: 106,
  }),

  // ---------------------------------------------------------------------
  // Tender · melancholy
  // ---------------------------------------------------------------------
  ccMixter({
    id: "ethereal",
    moodGroup: "tender",
    title: "Ethereal",
    composer: "Zep Hurme",
    year: "2011",
    performer: "Zep Hurme",
    description:
      "A soft, unhurried acoustic-guitar figure with a slight lo-fi warmth: tender, wistful, and close, like a quiet thought at dusk.",
    traits: [
      "tender",
      "melancholy",
      "acoustic guitar",
      "sparse",
      "lo-fi",
      "gentle",
      "intimate",
      "wistful",
    ],
    instrumentation: "acoustic guitar",
    useFor:
      "goodbyes, gentle memories, lonely evenings, intimate conversations, and tender pauses",
    avoidFor: "danger, action, comedy, or loud celebration",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A soft, wistful guitar moment.",
    sourceUrl: "https://ccmixter.org/files/zep_hurme/33288",
    downloadUrl:
      "https://ccmixter.org/content/zep_hurme/zep_hurme_-_Ethereal.mp3",
    loopSeconds: 58,
    startSeconds: 8.5,
  }),
  ccMixter({
    id: "piece-of-quiet",
    moodGroup: "tender",
    title: "Piece of Quiet",
    composer: "geoffpeters",
    year: "2011",
    performer: "geoffpeters",
    description:
      "A slow, rubato solo-piano piece: emotional, delicate, and haunting, with space around every phrase.",
    traits: [
      "tender",
      "melancholy",
      "solo piano",
      "emotional",
      "rubato",
      "sparse",
      "intimate",
      "sad",
    ],
    instrumentation: "solo piano",
    useFor:
      "farewells, grief, tender revelations, quiet intimacy, and emotional turning points",
    avoidFor: "danger, fast action, comedy, or cheerful adventure",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.55,
    cueReason: "A quiet, emotional piano beat.",
    sourceUrl: "https://ccmixter.org/files/geoffpeters/31391",
    downloadUrl:
      "https://ccmixter.org/content/geoffpeters/geoffpeters_-_Piece_of_Quiet.mp3",
    loopSeconds: 90,
    startSeconds: 3.5,
  }),
  jamendo({
    id: "echoes-of-fall",
    moodGroup: "tender",
    title: "Echoes of Fall",
    composer: "Razvan Veina",
    year: "n.d.",
    performer: "Razvan Veina",
    description:
      "Gentle solo piano with long, echoing phrases: sad, warm, and reflective, like autumn light fading from a room.",
    traits: [
      "tender",
      "melancholy",
      "solo piano",
      "sad",
      "sparse",
      "slow",
      "intimate",
      "autumnal",
    ],
    instrumentation: "solo piano",
    useFor:
      "memories, gentle grief, quiet partings, nostalgia, and tender reflection",
    avoidFor: "danger, action, comedy, or bright energetic scenes",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.55,
    cueReason: "A tender, autumnal piano memory.",
    sourceUrl: "https://www.jamendo.com/track/1275144",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1275144&format=mp32",
    loopSeconds: 132,
    startSeconds: 16,
  }),
  ccMixter({
    id: "ark",
    moodGroup: "tender",
    title: "ARK",
    composer: "zikweb",
    year: "2025",
    performer: "zikweb",
    description:
      "A melancholic piano melody wrapped in a soft lo-fi ambient texture: lonely, warm, and quietly hopeful.",
    traits: [
      "tender",
      "melancholy",
      "piano",
      "lo-fi",
      "ambient",
      "sparse",
      "wistful",
      "intimate",
    ],
    instrumentation: "piano, lo-fi ambient texture",
    useFor:
      "quiet longing, late-night reflection, tender memories, and emotional aftermath",
    avoidFor: "danger, action, comedy, or busy scenes",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A lonely, lo-fi piano glow.",
    sourceUrl: "https://ccmixter.org/files/zikweb/70150",
    downloadUrl: "https://ccmixter.org/content/zikweb/zikweb_-_ARK.mp3",
    license: CC_BY_25,
    licenseUrl: CC_BY_25_URL,
    loopSeconds: 140,
    startSeconds: 4.5,
  }),
  commons({
    id: "snowdrop",
    moodGroup: "tender",
    title: "Snowdrop",
    composer: "Kevin MacLeod",
    year: "2009",
    performer: "Kevin MacLeod",
    description:
      "A somber solo-piano improvisation built on a repeated melodic tone and shifting bass arpeggios: delicate, wintry, and quietly consoling.",
    traits: [
      "tender",
      "melancholy",
      "solo piano",
      "somber",
      "sparse",
      "slow",
      "reflective",
      "delicate",
    ],
    instrumentation: "solo piano",
    useFor:
      "quiet grief, wintry scenes, gentle reflection, tender pauses, and slow healing",
    avoidFor: "danger, fast action, comedy, or loud triumph",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.55,
    cueReason: "A somber, wintry piano hush.",
    sourceTitle: "File:MacLeod, Kevin - Snowdrop.ogg",
    sourceUrl:
      "https://commons.wikimedia.org/wiki/File:MacLeod,_Kevin_-_Snowdrop.ogg",
    license: CC_BY_3_US,
    licenseUrl: CC_BY_3_US_URL,
    loopSeconds: 195,
    startSeconds: 67.5,
  }),

  // ---------------------------------------------------------------------
  // Wondrous · hopeful
  // ---------------------------------------------------------------------
  ccMixter({
    id: "soul-ice-theme",
    moodGroup: "wondrous",
    title: "Soul Ice Theme",
    composer: "geoffpeters",
    year: "2011",
    performer: "geoffpeters",
    description:
      "An upbeat, bright solo-piano theme: warm, hopeful, and gently sparkling, like a small burst of good news.",
    traits: [
      "wondrous",
      "hopeful",
      "solo piano",
      "bright",
      "uplifting",
      "warm",
      "sparse",
      "gentle",
    ],
    instrumentation: "solo piano",
    useFor:
      "hopeful turns, small victories, bright mornings, friendly reunions, and quiet wonder",
    avoidFor: "danger, grief, horror, or tense confrontation",
    energy: 3,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A bright, hopeful piano lift.",
    sourceUrl: "https://ccmixter.org/files/geoffpeters/31392",
    downloadUrl:
      "https://ccmixter.org/content/geoffpeters/geoffpeters_-_Soul_Ice_Theme.mp3",
    loopSeconds: 55,
    startSeconds: 31,
  }),
  jamendo({
    id: "peace-within",
    moodGroup: "wondrous",
    title: "Peace Within",
    composer: "Peter Rudenko",
    year: "2015",
    performer: "Peter Rudenko",
    description:
      "A minimal solo-piano meditation: gentle, spacious, and quietly hopeful, with simple phrases that breathe.",
    traits: [
      "wondrous",
      "hopeful",
      "solo piano",
      "minimal",
      "gentle",
      "serene",
      "sparse",
      "warm",
    ],
    instrumentation: "solo piano",
    useFor: "quiet hope, peaceful discovery, gentle renewal, and calm wonder",
    avoidFor: "danger, action, comedy, or harsh tension",
    energy: 1,
    warmth: 5,
    defaultVolume: 0.54,
    cueReason: "A gentle, hopeful piano breath.",
    sourceUrl: "https://www.jamendo.com/track/1265014",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1265014&format=mp32",
    loopSeconds: 95,
    startSeconds: 49.5,
  }),
  ccMixter({
    id: "rio-sleeping",
    moodGroup: "wondrous",
    title: "Rio sleeping (Instrumental)",
    composer: "Wired Ant",
    year: "2012",
    performer: "Wired Ant",
    description:
      "A warm synth pad floats over soft, distant percussion: dreamy, gentle, and quietly luminous, like drifting through a hazy sunset.",
    traits: [
      "wondrous",
      "hopeful",
      "synth pad",
      "dreamy",
      "ambient",
      "lo-fi",
      "gentle",
      "floating",
    ],
    instrumentation: "soft synth pad, light percussion",
    useFor:
      "dream sequences, quiet wonder, hopeful transitions, and floating nighttime scenes",
    avoidFor: "danger, fast action, comedy, or stark tension",
    energy: 2,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A dreamy, floating pad.",
    sourceUrl: "https://ccmixter.org/files/Wired_Ant/38273",
    downloadUrl:
      "https://ccmixter.org/content/Wired_Ant/Wired_Ant_-_Rio_sleeping_(Instrumental).mp3",
    loopSeconds: 132,
    startSeconds: 6.5,
  }),
  jamendo({
    id: "a-new-world",
    moodGroup: "wondrous",
    title: "A new world",
    composer: "zero-project",
    year: "2021",
    performer: "zero-project",
    description:
      "Gentle piano phrases ride over a warm, spacious synth bed: hopeful, open, and quietly uplifting, like a new horizon.",
    traits: [
      "wondrous",
      "hopeful",
      "piano",
      "synthesizer",
      "calm",
      "spacious",
      "warm",
      "cinematic",
    ],
    instrumentation: "piano, soft synthesizer",
    useFor:
      "new beginnings, wide horizons, hopeful discovery, and calm renewal",
    avoidFor: "danger, tension, comedy, or dark horror",
    energy: 2,
    warmth: 5,
    defaultVolume: 0.52,
    cueReason: "A wide, hopeful horizon.",
    sourceUrl: "https://www.jamendo.com/track/2185505",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=2185505&format=mp32",
    loopSeconds: 190,
    startSeconds: 22.5,
  }),
  ccMixter({
    id: "nightwalk",
    moodGroup: "wondrous",
    title: "nightWalk",
    composer: "airtone",
    year: "2017",
    performer: "airtone",
    description:
      "A soft, slow synth-pad drift with gentle swells: dreamy, spacious, and quietly wondrous, like a calm walk under night lights.",
    traits: [
      "wondrous",
      "hopeful",
      "synthesizer",
      "ambient",
      "chill",
      "sparse",
      "dreamy",
      "nocturnal",
    ],
    instrumentation: "soft synthesizer pad",
    useFor:
      "night walks, quiet wonder, dreamy transitions, and reflective calm",
    avoidFor: "danger, fast action, comedy, or harsh confrontation",
    energy: 2,
    warmth: 4,
    defaultVolume: 0.52,
    cueReason: "A soft, wandering synth glow.",
    sourceUrl: "https://ccmixter.org/files/airtone/56520",
    downloadUrl: "https://ccmixter.org/content/airtone/airtone_-_nightWalk.mp3",
    loopSeconds: 185,
    startSeconds: 50.5,
  }),

  // ---------------------------------------------------------------------
  // Whimsical · playful
  // ---------------------------------------------------------------------
  ccMixter({
    id: "raindrops-ragtime",
    moodGroup: "whimsical",
    title: "Raindrops Ragtime",
    composer: "Lena Orsa",
    year: "2017",
    performer: "Lena Orsa",
    description:
      "A light, bouncy solo-piano ragtime: playful, charming, and a little mischievous, like a smile breaking into a skip.",
    traits: [
      "whimsical",
      "playful",
      "solo piano",
      "ragtime",
      "light",
      "happy",
      "bouncy",
      "charming",
    ],
    instrumentation: "solo piano",
    useFor:
      "light comedy, playful discoveries, charming mishaps, and cheerful domestic scenes",
    avoidFor: "danger, grief, horror, or solemn confrontation",
    energy: 3,
    warmth: 4,
    defaultVolume: 0.5,
    cueReason: "A playful ragtime skip.",
    sourceUrl: "https://ccmixter.org/files/lena_orsa/57017",
    downloadUrl:
      "https://ccmixter.org/content/lena_orsa/lena_orsa_-_Raindrops_Ragtime.mp3",
    loopSeconds: 55,
    startSeconds: 18,
  }),
  ccMixter({
    id: "island-shop",
    moodGroup: "whimsical",
    title: "Island Shop",
    composer: "captainstupidity",
    year: "2010",
    performer: "captainstupidity",
    description:
      "A simple, bouncing kalimba-and-marimba melody: tropical, playful, and bright, like a tiny market stall in the sun.",
    traits: [
      "whimsical",
      "playful",
      "kalimba",
      "marimba",
      "tropical",
      "light",
      "bouncy",
      "instrumental",
    ],
    instrumentation: "kalimba, marimba",
    useFor:
      "playful travel, comic scenes, sunny interludes, curious little discoveries, and light mischief",
    avoidFor: "danger, grief, horror, or serious confrontation",
    energy: 3,
    warmth: 4,
    defaultVolume: 0.5,
    cueReason: "A sunny, bouncing kalimba tune.",
    sourceUrl: "https://ccmixter.org/files/captainstupidity/26978",
    downloadUrl:
      "https://ccmixter.org/content/captainstupidity/captainstupidity_-_Island_Shop.mp3",
    loopSeconds: 90,
    startSeconds: 0.5,
  }),
  ccMixter({
    id: "uke-be-groovy",
    moodGroup: "whimsical",
    title: "Uke Be Groovy",
    composer: "Kara Square",
    year: "2017",
    performer: "Kara Square",
    description:
      "A solo ukulele strum with a relaxed groove: cheerful, bouncy, and effortlessly playful.",
    traits: [
      "whimsical",
      "playful",
      "ukulele",
      "groovy",
      "light",
      "happy",
      "acoustic",
      "charming",
    ],
    instrumentation: "ukulele",
    useFor:
      "light comedy, cheerful chores, playful sidekicks, and sunny everyday moments",
    avoidFor: "danger, grief, horror, or tense drama",
    energy: 3,
    warmth: 4,
    defaultVolume: 0.5,
    cueReason: "A cheerful ukulele groove.",
    sourceUrl: "https://ccmixter.org/files/mindmapthat/56184",
    downloadUrl:
      "https://ccmixter.org/content/mindmapthat/mindmapthat_-_Uke_Be_Groovy.mp3",
    loopSeconds: 95,
    startSeconds: 4,
  }),
  ccMixter({
    id: "hidden-blues",
    moodGroup: "whimsical",
    title: "Hidden Blues",
    composer: "Pitx",
    year: "2010",
    performer: "Pitx",
    description:
      "A loose, lo-fi acoustic-guitar improvisation with playful taiko thumps: quirky, bluesy, and casually mischievous.",
    traits: [
      "whimsical",
      "playful",
      "acoustic guitar",
      "taiko",
      "lo-fi",
      "bluesy",
      "quirky",
      "improvised",
    ],
    instrumentation: "acoustic guitar, taiko",
    useFor:
      "quirky comedy, tinkering, playful detours, odd little discoveries, and light mischief",
    avoidFor: "danger, grief, horror, or formal solemnity",
    energy: 3,
    warmth: 3,
    defaultVolume: 0.48,
    cueReason: "A quirky, lo-fi guitar ramble.",
    sourceUrl: "https://ccmixter.org/files/Pitx/27007",
    downloadUrl: "https://ccmixter.org/content/Pitx/Pitx_-_Hidden_Blues.mp3",
    loopSeconds: 130,
    startSeconds: 4,
  }),
  ccMixter({
    id: "uke-18-playful",
    moodGroup: "whimsical",
    title: "Uke 18 Playful Uke / Frere Jacque",
    composer: "debbizo",
    year: "2011",
    performer: "debbizo",
    description:
      "Bright, nonstop solo-ukulele strumming: playful, bouncy, and cheerfully lo-fi, with a familiar nursery tune tucked inside.",
    traits: [
      "whimsical",
      "playful",
      "ukulele",
      "solo",
      "bouncy",
      "light",
      "cheerful",
      "lo-fi",
    ],
    instrumentation: "ukulele",
    useFor:
      "playful montages, light comedy, children's moments, sunny interludes, and extended whimsical passages",
    avoidFor: "danger, grief, horror, or solemn drama",
    energy: 4,
    warmth: 4,
    defaultVolume: 0.48,
    cueReason: "A long, playful ukulele romp.",
    sourceUrl: "https://ccmixter.org/files/debbizo/32592",
    downloadUrl:
      "https://ccmixter.org/content/debbizo/debbizo_-_Uke_18_Playful_Uke_Frere_Jacque.mp3",
    loopSeconds: 180,
    startSeconds: 49.5,
  }),

  // ---------------------------------------------------------------------
  // Tense · dangerous
  // ---------------------------------------------------------------------
  jamendo({
    id: "suspense-and-tension-stem-6",
    moodGroup: "tense",
    title: "Suspense and Tension-stem-6-1min",
    composer: "3minutetunes",
    year: "n.d.",
    performer: "3minutetunes",
    description:
      "A minimal, pulsing synth stem with a nervous upward pull: tense, sparse, and quietly urgent, like a clock running out.",
    traits: [
      "tense",
      "dangerous",
      "suspenseful",
      "synth pulse",
      "minimal",
      "lo-fi",
      "urgent",
      "short",
    ],
    instrumentation: "synthesizer pulse",
    useFor:
      "short suspense beats, waiting for a trap, uneasy decisions, and mounting pressure",
    avoidFor: "calm reflection, comedy, romance, or gentle wonder",
    energy: 3,
    warmth: 1,
    defaultVolume: 0.46,
    cueReason: "A nervous, ticking synth pulse.",
    sourceUrl: "https://www.jamendo.com/track/1172854",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1172854&format=mp32",
    loopSeconds: 50,
    fadeSeconds: 2,
    startSeconds: 8.5,
  }),
  ccMixter({
    id: "return-of-the-gucci-ghost",
    moodGroup: "tense",
    title: "Return of the Gucci Ghost",
    composer: "Donnie Ozone",
    year: "2017",
    performer: "Donnie Ozone",
    description:
      "A short, creepy lo-fi beat with a prowling bass line: tense, sly, and a little spooky, like footsteps in a dark hallway.",
    traits: [
      "tense",
      "dangerous",
      "lo-fi beat",
      "bass",
      "creepy",
      "hip-hop",
      "instrumental",
      "suspenseful",
    ],
    instrumentation: "lo-fi drums, bass",
    useFor:
      "sneaking, pursuit, eerie confrontations, dangerous arrivals, and tense urban scenes",
    avoidFor: "calm reflection, comedy, tender romance, or bright wonder",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "A creepy, prowling lo-fi beat.",
    sourceUrl: "https://ccmixter.org/files/donnieozone/56686",
    downloadUrl:
      "https://ccmixter.org/content/donnieozone/donnieozone_-_Return_of_the_Gucci_Ghost.mp3",
    loopSeconds: 80,
    startSeconds: 5.5,
  }),
  ccMixter({
    id: "fast-suspenseful-piano",
    moodGroup: "tense",
    title: "fast, suspenseful piano progression with arp",
    composer: "Nickleus",
    year: "2012",
    performer: "Nickleus",
    description:
      "A raw, fast piano progression driven by a restless synth arpeggio: urgent, repetitive, and stressful, like trouble closing in.",
    traits: [
      "tense",
      "dangerous",
      "piano",
      "arpeggio",
      "suspenseful",
      "urgent",
      "lo-fi",
      "driving",
    ],
    instrumentation: "piano, synthesizer arpeggio",
    useFor:
      "chases, escalating panic, dangerous deadlines, confrontations, and rising pressure",
    avoidFor: "calm reflection, comedy, gentle romance, or peaceful scenes",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "A restless, driving piano rush.",
    sourceUrl: "https://ccmixter.org/files/nickleus/38583",
    downloadUrl:
      "https://ccmixter.org/content/nickleus/nickleus_-_fast_suspenseful_piano_progression_with_arp.mp3",
    loopSeconds: 95,
    startSeconds: 15,
  }),
  ccMixter({
    id: "tabla-rasa",
    moodGroup: "tense",
    title: "Tabla Rasa",
    composer: "geoffpeters",
    year: "2019",
    performer: "geoffpeters",
    description:
      "A hypnotic tabla groove under dark, John Carpenter-style synth pulses: tense, stealthy, and steadily threatening.",
    traits: [
      "tense",
      "dangerous",
      "synthesizer",
      "tabla",
      "hypnotic",
      "cinematic",
      "dark",
      "pulsing",
    ],
    instrumentation: "synthesizer, tabla",
    useFor:
      "stealth, standoffs, sinister investigations, lurking danger, and slow-burn tension",
    avoidFor:
      "light comedy, tender romance, cheerful scenes, or calm reflection",
    energy: 3,
    warmth: 1,
    defaultVolume: 0.46,
    cueReason: "A stealthy, pulsing synth groove.",
    sourceUrl: "https://ccmixter.org/files/geoffpeters/59774",
    downloadUrl:
      "https://ccmixter.org/content/geoffpeters/geoffpeters_-_Tabla_Rasa_(free_music_for_film_or_meditation_yoga_influenced_by_John_Carpenter_and_Bollywood_music)_1.mp3",
    loopSeconds: 135,
    startSeconds: 2.5,
  }),
  jamendo({
    id: "the-dance-of-the-shadows",
    moodGroup: "tense",
    title: "The dance of the shadows",
    composer: "zero-project",
    year: "n.d.",
    performer: "zero-project",
    description:
      "A dark piano-and-synth pulse that keeps circling: tense, cinematic, and ominous, like shadows gathering at the edge of a room.",
    traits: [
      "tense",
      "dangerous",
      "piano",
      "synthesizer",
      "dark",
      "cinematic",
      "pulsing",
      "dramatic",
    ],
    instrumentation: "piano, dark synthesizer",
    useFor:
      "long suspense passages, dangerous rituals, looming threats, and dramatic confrontations",
    avoidFor: "comedy, tender romance, bright wonder, or calm reflection",
    energy: 4,
    warmth: 1,
    defaultVolume: 0.44,
    cueReason: "Shadows gathering in a dark pulse.",
    sourceUrl: "https://www.jamendo.com/track/1640779",
    downloadUrl:
      "https://prod-1.storage.jamendo.com/?trackid=1640779&format=mp32",
    loopSeconds: 195,
    startSeconds: 52,
  }),

  // ---------------------------------------------------------------------
  // Reflective · peaceful
  // ---------------------------------------------------------------------
  ccMixter({
    id: "prayer",
    moodGroup: "reflective",
    title: "Prayer",
    composer: "Emm Rodriguez",
    year: "2015",
    performer: "Emm Rodriguez",
    description:
      "A gentle, repeating acoustic-guitar figure: quiet, spacious, and meditative, like a slow breath in a peaceful room.",
    traits: [
      "reflective",
      "peaceful",
      "acoustic guitar",
      "gentle",
      "sparse",
      "ambient",
      "calm",
      "meditative",
    ],
    instrumentation: "acoustic guitar",
    useFor:
      "quiet reflection, reading pauses, gentle recovery, calm transitions, and peaceful solitude",
    avoidFor: "danger, action, comedy, or tense confrontation",
    energy: 1,
    warmth: 5,
    defaultVolume: 0.54,
    cueReason: "A quiet, meditative guitar loop.",
    sourceUrl: "https://ccmixter.org/files/emmrodriguez/49416",
    downloadUrl:
      "https://ccmixter.org/content/emmrodriguez/emmrodriguez_-_Prayer.mp3",
    loopSeconds: 55,
    startSeconds: 42.5,
  }),
  ccMixter({
    id: "mellow-piano",
    moodGroup: "reflective",
    title: "Mellow Piano",
    composer: "Doxent Zsigmond",
    year: "2012",
    performer: "Doxent Zsigmond",
    description:
      "Mellow, unhurried solo piano with plenty of air: calm, warm, and softly contemplative.",
    traits: [
      "reflective",
      "peaceful",
      "solo piano",
      "mellow",
      "calm",
      "ambient",
      "warm",
      "sparse",
    ],
    instrumentation: "solo piano",
    useFor:
      "quiet afterglow, peaceful reading, gentle reflection, and calm pauses between events",
    avoidFor: "danger, action, comedy, or sharp tension",
    energy: 1,
    warmth: 5,
    defaultVolume: 0.55,
    cueReason: "A mellow, peaceful piano pause.",
    sourceUrl: "https://ccmixter.org/files/doxent/39616",
    downloadUrl:
      "https://ccmixter.org/content/doxent/doxent_-_Mellow_Piano.mp3",
    loopSeconds: 95,
    startSeconds: 45,
  }),
  ccMixter({
    id: "photo-theme-window-like",
    moodGroup: "reflective",
    title: "Photo theme: Window like",
    composer: "Antony Raijekov",
    year: "2005",
    performer: "Antony Raijekov",
    description:
      "Clean, mellow solo piano with a gentle blue tint: reflective, unhurried, and quietly consoling.",
    traits: [
      "reflective",
      "peaceful",
      "solo piano",
      "clean",
      "mellow",
      "blue",
      "ambient",
      "contemplative",
    ],
    instrumentation: "solo piano",
    useFor:
      "calm reflection, quiet companionship, gentle resolution, and peaceful pauses",
    avoidFor: "danger, fast action, comedy, or harsh tension",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.55,
    cueReason: "A clean, blue-tinted piano pause.",
    sourceUrl: "https://ccmixter.org/files/zeos/2905",
    downloadUrl:
      "https://ccmixter.org/content/zeos/zeos_-_Photo_theme_Window_like.mp3",
    license: CC_BY_25,
    licenseUrl: CC_BY_25_URL,
    loopSeconds: 140,
    startSeconds: 35,
  }),
  ccMixter({
    id: "acoustic",
    moodGroup: "reflective",
    title: "acoustic",
    composer: "delmo",
    year: "2009",
    performer: "delmo",
    description:
      "Fragments of 12-string acoustic guitar drift over a soft electronic pulse: ambient, lo-fi, and gently hypnotic.",
    traits: [
      "reflective",
      "peaceful",
      "12-string guitar",
      "ambient",
      "electronic",
      "lo-fi",
      "sparse",
      "floating",
    ],
    instrumentation: "12-string acoustic guitar, soft electronic rhythm",
    useFor:
      "long calm passages, quiet reflection, drifting thoughts, and peaceful background beds",
    avoidFor: "danger, action, comedy, or tense confrontation",
    energy: 1,
    warmth: 4,
    defaultVolume: 0.54,
    cueReason: "A drifting, ambient guitar bed.",
    sourceUrl: "https://ccmixter.org/files/delmo/21752",
    downloadUrl: "https://ccmixter.org/content/delmo/delmo_-_acoustic.mp3",
    license: CC_BY_25,
    licenseUrl: CC_BY_25_URL,
    loopSeconds: 195,
    startSeconds: 22,
  }),
  commons({
    id: "solo-acoustic-guitar",
    moodGroup: "reflective",
    title: "SOLO ACOUSTIC GUITAR",
    composer: "Jason Shaw",
    year: "2011",
    performer: "Jason Shaw",
    description:
      "Warm, unhurried solo acoustic guitar: folksy, gentle, and steady, like an easy afternoon with nowhere to be.",
    traits: [
      "reflective",
      "peaceful",
      "acoustic guitar",
      "solo",
      "warm",
      "unhurried",
      "gentle",
      "folksy",
    ],
    instrumentation: "acoustic guitar",
    useFor:
      "calm afterglow, reading pauses, gentle companionship, peaceful routines, and quiet reflection",
    avoidFor: "danger, action, comedy, or tense confrontation",
    energy: 2,
    warmth: 5,
    defaultVolume: 0.54,
    cueReason: "A warm, steady acoustic-guitar calm.",
    sourceTitle: "File:Jason Shaw - SOLO ACOUSTIC GUITAR.ogg",
    sourceUrl:
      "https://commons.wikimedia.org/wiki/File:Jason_Shaw_-_SOLO_ACOUSTIC_GUITAR.ogg",
    license: CC_BY_3_US,
    licenseUrl: CC_BY_3_US_URL,
    loopSeconds: 180,
    startSeconds: 3,
  }),
];

export function attributionFor(track: SoundtrackCatalogSpecTrack): string {
  const by = `"${track.title}" by ${track.composer}`;
  const edited =
    "Edited excerpt: trimmed, crossfaded for looping, and loudness-normalized.";
  if (track.license.startsWith("CC BY")) {
    const note = track.composer.includes("Kevin MacLeod")
      ? " Kevin MacLeod does not endorse this app."
      : "";
    return `${by} (${track.sourceName}). Licensed under ${track.license}. ${edited}${note}`;
  }
  if (track.license.startsWith("CC0")) {
    return `${by} (${track.sourceName}). Released under CC0 1.0. ${edited}`;
  }
  if (track.license.startsWith("Public domain")) {
    return `${by} (${track.sourceName}). ${track.license}. ${edited}`;
  }
  return `${by} (${track.sourceName}). ${track.license}. ${edited}`;
}

export function sourcePageUrl(track: SoundtrackCatalogSpecTrack): string {
  if (track.sourceUrl) return track.sourceUrl;
  if (track.sourceTitle) {
    return `https://commons.wikimedia.org/wiki/${encodeURIComponent(
      track.sourceTitle.replace(/ /g, "_"),
    )}`;
  }
  return "";
}
