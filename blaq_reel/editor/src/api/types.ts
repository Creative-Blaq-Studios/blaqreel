// The shapes the studio's endpoints answer with (`lib/cli/studio.dart`) and
// the plan the engine works out (`docs/narration.md` → The plan). Only what
// the editor reads is typed; the rest passes through as it came.

/** A reel's spec: JSON in `app_reels/specs/<reel>.json` (`docs/narration.md`). */
export type Spec = Record<string, unknown> & {
  format?: Format;
  look?: string;
  timing?: string;
  lines?: SpecLine[];
};

/** A line of a narrated spec. */
export type SpecLine = Record<string, unknown> & {
  screen?: string;
  say?: string;
  chapter?: string;
  hold?: number;
  do?: Record<string, Record<string, unknown>>;
};

export type Format = 'wide' | 'vertical' | 'square' | 'portrait';
export const FORMATS: Format[] = ['wide', 'vertical', 'square', 'portrait'];
export const FORMAT_NAME: Record<Format, string> = { wide: '16:9', vertical: '9:16', square: '1:1', portrait: '4:5' };
export const FORMAT_RATIO: Record<Format, number> = { wide: 16 / 9, vertical: 9 / 16, square: 1, portrait: 4 / 5 };

/** `GET /api/specs`: every reel, the most recently changed first. */
export type SpecEntry = { name: string; spec: Spec | null };

/** The live preview's build, in `GET /api/state`. */
export type LiveBuildState = {
  state: 'off' | 'building' | 'ready' | 'failed' | string;
  ready: boolean;
  build: number;
  error: string | null;
  seconds: number | null;
  root: string;
};

/** `GET /api/state`: what the studio is doing. */
export type StudioState = {
  version: number;
  library: number;
  job: string | null;
  progress: number | null;
  jobStarted: string | null;
  status: string;
  renderedAt: string | null;
  log: string[];
  reel: string;
  format: Format;
  renderer: boolean;
  frames: boolean;
  live: LiveBuildState | null;
  agent: Agent | null;
};

export type PlanWord = { w: string; s: number; e: number; anchor: string | null };
export type PlanAnchor = { label: string; s: number; e: number };

export type PlanLine = {
  i: number;
  s: number;
  e: number;
  show?: { s: number; e: number };
  screen: string;
  say: string;
  text: string;
  hold: number;
  chapter: string | null;
  reveal?: string;
  words: PlanWord[];
  anchors: PlanAnchor[];
};

export type PlanScene = { i: number; s: number; e: number; screen: string; label: string; via?: string };

export type PlanAction = Record<string, unknown> & {
  t: number;
  e?: number;
  kind: string;
  line: number;
  anchor: string;
  /** Which of several of its kind on its word, when the spec writes them as a list. */
  n?: number;
};

export type PlanLook = { s: number; e: number; look: string; part: string; borrow?: Record<string, string> };

/** `GET /api/n/plan`: every moment the engine draws, on the video's clock. */
export type Plan = {
  format: Format;
  length: number;
  intro: number;
  lines: PlanLine[];
  scenes: PlanScene[];
  actions: PlanAction[];
  looks: PlanLook[];
  sfx: { t: number; sound: string }[];
  chapters: { t: number; n: number; name: string }[];
  timing: { source?: string; stale?: boolean; matched?: number; total?: number };
  /** The intro's pieces: its lines and its logo, and when each shows. */
  introParts?: { kind: 'line' | 'logo'; text: string; i?: number; s: number; e: number }[];
  /** When the reel snaps to the music's beats: where the music starts in its file. */
  beats?: { offset?: number; within?: number; moved?: number };
  studio?: {
    reel: string;
    format: Format;
    voiceAt: number;
    take: { exists: boolean; url: string | null; length: number | null; stale: boolean };
    preview?: { exists: boolean; url: string | null; stale: boolean; rendering: boolean };
    unknownLooks: string[];
  };
};

/** A named widget of a staged screen, from the catalogue. */
export type CataloguePart = {
  name: string;
  text?: string;
  /** Its box in the screen's points: [x, y, w, h]. */
  rect: [number, number, number, number];
  pick?: string | Record<string, unknown>;
};

/** A staged screen, drawn by the studio with its parts. */
export type CatalogueScreen = {
  id: string;
  label?: string;
  image: string;
  kind?: string;
  width?: number;
  height?: number;
  parts?: CataloguePart[];
};

/** `GET /api/catalogue`: the screens the kit offers, and the app's logos. */
export type Catalogue = { screens: CatalogueScreen[]; logos?: Record<string, unknown> };

/** A look from `GET /api/n/looks`. */
export type Look = {
  id: string;
  name: string;
  about: string;
  origin?: string;
  suits?: string[];
  preview?: { ground?: string; ink?: string; accent?: string; dark?: boolean };
  moves?: Record<string, string>;
};

export type Looks = { default: string; looks: Look[]; slots: string[]; parts: string[]; moves: Record<string, string[]> };

/** `GET /api/n/peaks`: the take's waveform, 0 to 1 per stretch. */
export type Peaks = { length: number; sampleRate: number; peaks: number[] };

/** `GET /api/n/beats`: the music's beats, when it can tell. */
export type Beats = {
  available: boolean;
  reason?: string;
  bpm?: number;
  beats?: number[];
  downbeats?: number[];
  beatsPerBar?: number;
};

/** A language of a reel, from `GET /api/n/variants`. */
export type Variant = { id: string; lang: string; own: string; name?: string; take?: boolean; current?: boolean; problems?: unknown[]; appHasIt?: boolean };
/** A hook of a reel: another opening line. */
export type Hook = { id: string; n: number; say: string };
/** `GET /api/n/variants`: the reel's languages and hooks, and the languages to offer. */
export type Variants = {
  reel: string;
  own: string;
  ownName: string;
  languages: Variant[];
  hooks: Hook[];
  suggest: { lang: string; name: string; kokoro: boolean; appHasIt: boolean }[];
};

/** A job the studio runs for the editor: voicing, aligning, drafting, translating. */
export type Job = {
  id: string;
  kind: string;
  reel: string;
  line?: number;
  state: 'queued' | 'running' | 'done' | 'failed';
  log: string[];
  result?: Record<string, unknown>;
  error?: string;
  unimplemented?: boolean;
};

/** A file beside a render, from `GET /api/n/outputs`. */
export type Output = { file: string; url: string; bytes: number; modified: string };
/** A finished video, from `GET /api/library`. */
export type Video = { file: string; path: string; reel: string; format: string; bytes: number; duration: number; modified: string };
/** What cleaning up would remove, from `GET /api/clean`. */
export type CleanPlan = { items: { path: string; bytes: number; why: string }[]; total: number };

/** `GET /api/brand`: the app's colours, and the palette worked out from them. */
export type Brand = {
  ink?: string;
  accent?: string;
  paper?: string;
  palette?: {
    source?: Record<string, string>;
    light?: Record<string, Record<string, string>>;
    dark?: Record<string, Record<string, string>>;
  };
};

/** A logo or picture in the media bin, from `GET /api/media`. */
export type BinItem = { id?: string; name: string; tone?: string; url: string; path?: string; w?: number; h?: number };
export type Bin = { logos: BinItem[]; files: BinItem[] };

/** A 3D hero scene and its clip, from `GET /api/hero`. */
export type HeroScene = { name: string; mood?: string; format?: string; status?: string; video?: string; draftVideo?: string };
/** A device clip and its recording, from `GET /api/clips`. */
export type DeviceClip = { name: string; recorded?: boolean; length?: number; device?: string; state?: string; video?: string; source?: string; command?: string };
export type ClipJob = { state: string; done?: number; total?: number; error?: string; log?: string };

/** Something in the app worth showing, from `app_reels/inventory.json`. */
export type InventoryItem = { name: string; kind?: string; description?: string; route?: string; file?: string; staged?: boolean };
export type Inventory = { taken: string | null; items: InventoryItem[]; added?: InventoryItem[] };

/** What Claude Code is doing for the studio, in `GET /api/state`. */
export type Agent = { task?: string; steps?: { text: string; kind?: string }[]; files?: string[]; done?: boolean; ok?: boolean; result?: string; error?: string; resume?: string };

/** A note from the drafter's rules on a line (or the whole script when [line] is null). */
export type Problem = { line: number | null; message: string };
