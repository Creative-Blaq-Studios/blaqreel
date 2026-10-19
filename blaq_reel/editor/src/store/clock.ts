import { create } from 'zustand';

/**
 * The editor's clock: the page keeps time, and the take, the live preview
 * and the playhead follow it. While the take is playing, the clock follows
 * the take instead, so the words never drift from the voice.
 */
type ClockState = {
  /** Seconds on the video's clock. */
  t: number;
  playing: boolean;
  /** The reel's length, seconds. */
  length: number;
  /** Whether play loops the scene it started in. */
  loop: boolean;
  /** Whether the take is heard. */
  sound: boolean;
};

export const useClock = create<ClockState>(() => ({ t: 0, playing: false, length: 1, loop: false, sound: true }));

const clamp = (x: number, a: number, b: number) => Math.max(a, Math.min(b, x));

let base = 0;
let started = 0;
let raf = 0;
/** Where play stops on its own: the end of a span being previewed. */
let stopAt: number | null = null;
/** The stretch play loops when [loop] is on. */
let loopSpan: { s: number; e: number } | null = null;
/** Where scenes start, for looping the one play started in. */
let sceneStarts: { s: number; e: number }[] = [];

/** The take: the voice, which starts at [voiceAt] on the video's clock. */
const audio = typeof Audio === 'undefined' ? null : new Audio();
if (audio) audio.preload = 'auto';
let voiceAt = 0;
let takeUrl: string | null = null;

const now = () => {
  const s = useClock.getState();
  return s.playing ? clamp(base + (performance.now() - started) / 1000, 0, s.length) : s.t;
};

function syncAudio(force: boolean) {
  if (!audio || !takeUrl) return;
  const s = useClock.getState();
  const want = now() - voiceAt;
  const on = s.playing && want >= 0 && (!audio.duration || want < audio.duration);
  audio.muted = !s.sound;
  if (on) {
    if (force || Math.abs(audio.currentTime - want) > 0.15) {
      try {
        audio.currentTime = want;
      } catch {
        // Not seekable yet; it catches up on the next frame.
      }
    }
    if (audio.paused) audio.play().catch(() => {});
  } else if (!audio.paused) audio.pause();
}

function tick() {
  const s = useClock.getState();
  if (!s.playing) return;
  // The voice keeps time while it plays: the clock follows it.
  if (audio && takeUrl && !audio.paused && !audio.seeking && audio.readyState > 2) {
    const at = audio.currentTime + voiceAt;
    if (Math.abs(at - now()) < 0.5) {
      base = at;
      started = performance.now();
    }
  }
  let t = now();
  if (stopAt != null && t >= stopAt) {
    const end = stopAt;
    stopAt = null;
    clock.pause();
    clock.seek(end);
    return;
  }
  if (s.loop && loopSpan && t >= loopSpan.e) {
    clock.seek(loopSpan.s);
    t = loopSpan.s;
  }
  if (t >= s.length - 1e-3 && !s.loop) {
    clock.pause();
    clock.seek(s.length);
    return;
  }
  useClock.setState({ t });
  syncAudio(false);
  raf = requestAnimationFrame(tick);
}

/** The clock's controls, usable outside React. */
export const clock = {
  now,
  play() {
    const s = useClock.getState();
    if (s.playing) return;
    let t = s.t;
    if (t >= s.length - 0.05) t = 0;
    loopSpan = [...sceneStarts].reverse().find((x) => t >= x.s - 1e-3) ?? null;
    base = t;
    started = performance.now();
    useClock.setState({ playing: true, t });
    syncAudio(true);
    raf = requestAnimationFrame(tick);
  },
  pause() {
    if (!useClock.getState().playing) return;
    const t = now();
    cancelAnimationFrame(raf);
    useClock.setState({ playing: false, t });
    audio?.pause();
  },
  toggle() {
    if (useClock.getState().playing) clock.pause();
    else clock.play();
  },
  seek(t: number) {
    const s = useClock.getState();
    const at = clamp(t, 0, s.length);
    if (s.playing) {
      base = at;
      started = performance.now();
    }
    useClock.setState({ t: at });
    syncAudio(true);
  },
  /** Plays from [a] to [b] and stops there. */
  playSpan(a: number, b: number) {
    clock.pause();
    clock.seek(a);
    stopAt = Math.min(useClock.getState().length, b);
    clock.play();
  },
  /** To the start of the scene before the one at the playhead (or its own start). */
  prevScene() {
    const t = now();
    const s = [...sceneStarts].reverse().find((x) => x.s < t - 0.3);
    clock.seek(s ? s.s : 0);
  },
  /** To the start of the next scene, or the end. */
  nextScene() {
    const t = now();
    const s = sceneStarts.find((x) => x.s > t + 0.05);
    clock.seek(s ? s.s : useClock.getState().length);
  },
  setLength(length: number) {
    useClock.setState((s) => ({ length: Math.max(0.01, length), t: Math.min(s.t, Math.max(0.01, length)) }));
  },
  setScenes(scenes: { s: number; e: number }[]) {
    sceneStarts = scenes;
  },
  setLoop(loop: boolean) {
    loopSpan = [...sceneStarts].reverse().find((x) => now() >= x.s - 1e-3) ?? null;
    useClock.setState({ loop });
  },
  setSound(sound: boolean) {
    useClock.setState({ sound });
    syncAudio(false);
  },
  /** The take to play under the reel, from [at] seconds; null for none. */
  setTake(url: string | null, at: number) {
    voiceAt = at;
    if (url === takeUrl || !audio) return;
    takeUrl = url;
    if (url) audio.src = url;
    else audio.removeAttribute('src');
  },
};

/** `mm:ss.t`, as the transport shows time. */
export function timecode(t: number): string {
  const x = Math.max(0, t || 0);
  const m = Math.floor(x / 60);
  return `${String(m).padStart(2, '0')}:${(x - m * 60).toFixed(1).padStart(4, '0')}`;
}
