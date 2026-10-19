// What a narrated spec can say, as the editor names it: the action kinds,
// what a camera, lens or part move changes, the eases and the reel's
// settings. The contract is `docs/narration.md`.

/** Every action a word can carry: its name and what it does. */
export const KINDS: Record<string, [string, string]> = {
  tap: ['Tap', 'A fingertip presses at the word, with a ripple'],
  type: ['Type', 'Words appear in a field or a box as they are said'],
  hear: ['Hear', 'The app hears the words as they are said; its own code makes what follows'],
  focus: ['Focus', 'The camera closes in; a spotlight marks the part'],
  lift: ['Lift', 'The part lifts toward the camera'],
  go: ['Go to screen', 'The next screen arrives'],
  scroll: ['Scroll', "The screen's list scrolls"],
  hero: ['3D hero clip', 'A rendered hero clip plays from the word'],
  diagram: ['Product diagram', "A collapse, flow, total or before and after beside the phone, made of the app's own parts"],
  clip: ['Device clip', 'A recording of the real app plays in the phone from the word'],
  camera: ['Camera move', 'The camera zooms, turns, tilts or travels from the word, holds, and comes back'],
  lens: ['Lens', 'What is sharp changes from the word: a depth in focus, the rest softer, a focus pull'],
  move: ['Move a part', 'A part moves in 3D from the word: toward the camera, across, turning, and back'],
};

/** The kinds that aim at a place on the screen: a box, a point or a part. */
export const PLACED = new Set(['tap', 'focus', 'lift', 'type', 'move']);

export type MotionKind = 'camera' | 'lens' | 'move';

/** What a motion action changes: key, label, unit, its value at rest. */
export const MOTION: Record<MotionKind, [string, string, string, number][]> = {
  camera: [
    ['zoom', 'Zoom', '×', 1],
    ['turn', 'Turn', '°', 0],
    ['tilt', 'Tilt', '°', 0],
    ['roll', 'Roll', '°', 0],
    ['x', 'Across', '%', 0],
    ['y', 'Down', '%', 0],
  ],
  lens: [
    ['focus', 'Sharp at depth', '', 0],
    ['aperture', 'Softness', '', 0],
    ['blur', 'Blur everything', '', 0],
  ],
  move: [
    ['z', 'Toward the camera', '', 0],
    ['x', 'Across', '', 0],
    ['y', 'Down', '', 0],
    ['turn', 'Turn', '°', 0],
    ['tilt', 'Tilt', '°', 0],
    ['roll', 'Roll', '°', 0],
    ['scale', 'Size', '×', 1],
    ['opacity', 'Opacity', '', 1],
  ],
};

/** The range each motion value's slider covers (a value beyond it widens it): min, max, step. */
export const MOTION_RANGE: Record<MotionKind, Record<string, [number, number, number]>> = {
  camera: { zoom: [0.5, 2, 0.01], turn: [-45, 45, 1], tilt: [-45, 45, 1], roll: [-30, 30, 1], x: [-50, 50, 1], y: [-50, 50, 1] },
  lens: { focus: [0, 300, 5], aperture: [0, 10, 0.1], blur: [0, 20, 0.1] },
  move: {
    z: [-200, 400, 5],
    x: [-300, 300, 5],
    y: [-600, 600, 5],
    turn: [-60, 60, 1],
    tilt: [-60, 60, 1],
    roll: [-60, 60, 1],
    scale: [0.3, 2.5, 0.01],
    opacity: [0, 1, 0.01],
  },
};

export const isMotion = (k: string): k is MotionKind => k in MOTION;

export const EASES: [string, string][] = [
  ['cinematic', 'Cinematic'],
  ['smooth', 'Smooth'],
  ['out', 'Out'],
  ['in', 'In'],
  ['arrive', 'Arrive'],
  ['drift', 'Drift'],
  ['pop', 'Pop'],
  ['linear', 'Linear'],
];

/** A lift's own motion over the look's: key, label, min, max, step, shown default, unit. */
export const LIFT_FIELDS: [string, string, number, number, number, number, string][] = [
  ['z', 'Height', 0, 400, 5, 150, ''],
  ['scale', 'Size', 0.6, 2, 0.02, 1.1, '×'],
  ['tilt', 'Tilt', -45, 45, 1, 0, '°'],
  ['turn', 'Turn', -45, 45, 1, 0, '°'],
  ['roll', 'Roll', -45, 45, 1, 0, '°'],
  ['delay', 'Starts after its word', 0, 3, 0.05, 0, ' s'],
  ['rise', 'Rises over', 0.1, 2, 0.05, 0.45, ' s'],
  ['hold', 'Stays up', 0.3, 8, 0.1, 2, ' s'],
];

/** A move's own settings that survive a new target: a focus's style, a tap's real press, a lift's or a move's motion. */
export const OWN_KEYS: Record<string, string[]> = {
  lift: ['z', 'scale', 'tilt', 'turn', 'roll', 'delay', 'rise', 'hold'],
  focus: ['style'],
  tap: ['press'],
  move: ['x', 'y', 'z', 'turn', 'tilt', 'roll', 'scale', 'opacity', 'for', 'ease', 'delay', 'hold', 'back', 'stay'],
};

export const DIAGRAMS: [string, string][] = [
  ['collapse', 'Collapse'],
  ['flow', 'Flow'],
  ['total', 'Total'],
  ['compare', 'Before / after'],
];

export function diagramDefault(form: string, here?: string | null): unknown {
  return {
    collapse: { from: 8, to: 3, label: '8 → 3' },
    flow: ['Add it', 'Check it', 'Save it'],
    total: { rows: [{ text: 'Rent', amount: 4200 }, { text: 'Power', amount: 610 }], label: 'Total' },
    compare: { before: { screen: here || 'home' }, after: { screen: here || 'home' } },
  }[form];
}

export const ARCS: [string, string][] = [
  ['walkthrough', 'Walkthrough'],
  ['tutorial', 'Tutorial'],
  ['explainer', 'Explainer'],
  ['feature', 'Feature drop'],
  ['launch', 'Launch film'],
];
export const TIMINGS: [string, string][] = [
  ['voice', 'Voice-led'],
  ['audio', 'Your audio'],
  ['read', 'No voice'],
  ['music', 'Music-led'],
];
export const SOUNDS: [string, string][] = [
  ['all', 'Music & effects'],
  ['effects', 'Effects only'],
  ['silent', 'Silent'],
];

export const PROVIDERS: { p: string; n: string; d: string; voices: string[]; warn?: boolean }[] = [
  { p: 'kokoro', n: 'Kokoro', d: 'Free, runs on this computer, fine to publish', voices: ['af_heart', 'af_bella', 'af_nicole', 'am_michael', 'bf_emma', 'bm_george'] },
  {
    p: 'openai',
    n: 'OpenAI',
    d: 'Needs OPENAI_API_KEY; billed to your OpenAI account, fine to publish under its terms',
    voices: ['alloy', 'ash', 'coral', 'echo', 'fable', 'nova', 'onyx', 'sage', 'shimmer', 'ballad', 'verse', 'marin', 'cedar'],
  },
  {
    p: 'azure',
    n: 'Azure Speech',
    d: 'Needs AZURE_SPEECH_KEY and AZURE_SPEECH_REGION; billed to your Azure account, fine to publish under its terms',
    voices: [
      'en-US-AvaMultilingualNeural',
      'en-US-AndrewMultilingualNeural',
      'en-US-EmmaMultilingualNeural',
      'en-US-BrianMultilingualNeural',
      'en-US-JennyNeural',
      'en-GB-SoniaNeural',
      'en-GB-RyanNeural',
      'en-ZA-LeahNeural',
      'en-ZA-LukeNeural',
    ],
  },
  { p: 'elevenlabs', n: 'ElevenLabs', d: 'Needs ELEVENLABS_API_KEY; its free plan is not for commercial use', voices: [] },
  { p: 'file', n: 'Your recording', d: 'A file you bring; BlaqReel times the video to it', voices: [] },
  { p: 'say', n: 'Apple voices', d: "Drafts only: Apple's licence is personal, non-commercial", voices: ['Tessa', 'Samantha', 'Daniel'], warn: true },
];
