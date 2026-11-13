// The review page: a render of the film (its draft, or the film itself)
// played over one timeline, and notes pinned to moments on it, the way
// comments sit on a track's waveform. The person plays the film, stops
// where something is wrong, writes a line, and copies every note for the
// agent in one go: each note carries its time and the scene it falls in.
//
// The timeline draws the sound's waveform (peaks the command line read
// with FFmpeg), the scenes as named bands, and a pin for every note; a
// hover shows the time, the scene and the nearest still. Notes are kept in
// the browser, a list for each render of the film, so the last round's
// notes stay in sight to check against the new one.
//
// Pure Dart: the page is a string.
import 'dart:convert';

/// One scene on the review's timeline: its name and where it starts and
/// ends on the film's clock, in seconds.
typedef ReviewScene = ({String name, double from, double to});

/// The plan a script opens with (SKILL.md → step 5, item 4): what the film
/// says, what the first moment shows, what travels through it, and its
/// acts on the film's clock. Empty strings and no acts when it has none.
typedef ReviewPlan = ({
  String idea,
  String hook,
  String thread,
  List<ReviewScene> acts,
});

/// The plan in the remarks at the top of [source] (a `.reel`):
/// `// Idea: …`, `// Hook: …`, `// Thread: …` and `// Act 1 "name"
/// 0–15s: …`.
ReviewPlan reviewPlanOf(String source) {
  String remark(String name) =>
      RegExp(
        '^\\s*//\\s*$name\\s*:\\s*(.+)\$',
        multiLine: true,
      ).firstMatch(source)?.group(1)?.trim() ??
      '';
  final acts = [
    for (final m in RegExp(
      r'^\s*//\s*Act\b[^"\n]*"([^"]+)"\s*([\d.]+)\s*s?\s*[–-]\s*([\d.]+)\s*s',
      multiLine: true,
    ).allMatches(source))
      (
        name: m.group(1)!,
        from: double.parse(m.group(2)!),
        to: double.parse(m.group(3)!),
      ),
  ];
  return (
    idea: remark('Idea'),
    hook: remark('Hook'),
    thread: remark('Thread'),
    acts: acts,
  );
}

/// The review page of the film [film] of the app [app]: [video] (a path
/// from the page's folder to its MP4, or null when the film has no render
/// newer than its script) played over a timeline of [scenes], [duration]
/// seconds long, [width] by [height].
///
/// [isFinal] when the video is the film itself, not a draft. [version]
/// tells one render from the next (its file's time, in milliseconds): the
/// page keeps a list of notes for each. [made] says when it was rendered,
/// in words. [fps] is the video's rate, for stepping a frame at a time.
/// [stills] (each `{t: seconds, src}`, paths from the page's folder) show
/// the nearest frame while the pointer is over the timeline. [peaks] (each
/// 0 to 1, evenly spread over the film) draw the sound's waveform; empty
/// for a silent film or none read. [command] is the line that renders the
/// film's draft, shown when there is no video yet.
String reviewPage({
  required String film,
  required String app,
  required double duration,
  required int width,
  required int height,
  required List<ReviewScene> scenes,
  String? video,
  bool isFinal = false,
  int version = 0,
  String made = '',
  int fps = 15,
  List<Map<String, Object?>> stills = const [],
  List<double> peaks = const [],
  String command = '',
  ReviewPlan? plan,
}) {
  String safe(Object? o) =>
      const JsonEncoder().convert(o).replaceAll('</', r'<\/');
  final title = _title(film);
  final data = {
    'film': film,
    'title': title,
    'app': app,
    'duration': _r(duration),
    'width': width,
    'height': height,
    'scenes': [
      for (final s in scenes)
        {'name': s.name, 'from': _r(s.from), 'to': _r(s.to)},
    ],
    'video': video,
    'isFinal': isFinal,
    'version': '$version',
    'made': made,
    'fps': fps,
    'stills': stills,
    'peaks': [for (final p in peaks) (p * 1000).round() / 1000],
    'command': command,
    'plan': plan == null
        ? null
        : {
            'idea': plan.idea,
            'hook': plan.hook,
            'thread': plan.thread,
            'acts': [
              for (final a in plan.acts)
                {'name': a.name, 'from': _r(a.from), 'to': _r(a.to)},
            ],
          },
  };
  return _page
      .replaceAll('%TITLE%', _html('$title review'))
      .replaceAll('%APP%', _html(app))
      .replaceAll('%FILM%', _html(title))
      .replaceAll('%DATA%', safe(data));
}

/// The scenes of a film whose scenes [names] start at [starts] (seconds,
/// in order) and which runs [duration] seconds: each ends where the next
/// starts, the last at the film's end.
List<ReviewScene> reviewScenes(
  List<String> names,
  List<double> starts,
  double duration,
) => [
  for (var i = 0; i < names.length && i < starts.length; i++)
    (
      name: names[i],
      from: starts[i],
      to: i + 1 < starts.length ? starts[i + 1] : duration,
    ),
];

/// [count] peaks, each 0 to 1, of the mono 16-bit little-endian samples in
/// [samples] (what `ffmpeg -ac 1 -f s16le` writes): the loudest sample in
/// each of [count] even stretches, over the loudest in all. Empty when
/// there are no samples or all are silent.
List<double> waveformPeaks(List<int> samples, {int count = 360}) {
  final n = samples.length ~/ 2;
  if (n == 0 || count <= 0) return const [];
  final peaks = List<double>.filled(count, 0);
  for (var b = 0; b < count; b++) {
    final from = n * b ~/ count;
    final to = (n * (b + 1) ~/ count).clamp(from + 1, n);
    var top = 0;
    for (var i = from; i < to; i++) {
      var v = samples[2 * i] | (samples[2 * i + 1] << 8);
      if (v >= 0x8000) v -= 0x10000;
      final a = v.abs();
      if (a > top) top = a;
    }
    peaks[b] = top.toDouble();
  }
  final most = peaks.reduce((a, b) => a > b ? a : b);
  if (most == 0) return const [];
  return [for (final p in peaks) p / most];
}

double _r(double v) => (v * 1000).roundToDouble() / 1000;

String _title(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

String _html(String s) => s
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

const _page = r'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>%TITLE%</title>
<style>
:root{
  --bg:#111113; --panel:#18181B; --raise:#202024; --line:#2A2A2F;
  --fg:#ECECEE; --fg2:#9A9AA2; --fg3:#6E6E76; --accent:#FF6B00; --ok:#22C55E;
  --wave:#3A3A41;
  --sans:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,system-ui,sans-serif;
  --mono:Menlo,ui-monospace,"JetBrains Mono",monospace;
  color-scheme:dark;
}
*{box-sizing:border-box}
[hidden]{display:none!important}
html,body{margin:0;background:var(--bg);color:var(--fg);font:400 14px/1.45 var(--sans)}
button{font:inherit;color:inherit;cursor:pointer}
:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.page{max-width:1360px;margin:0 auto;padding:28px max(16px,env(safe-area-inset-right,0px)) 64px max(16px,env(safe-area-inset-left,0px));display:grid;grid-template-columns:minmax(0,1fr);gap:20px}
.lab{font:400 11px/1.2 var(--mono);letter-spacing:.13em;text-transform:uppercase;color:var(--fg2)}
header{display:flex;flex-wrap:wrap;gap:16px;align-items:flex-end;justify-content:space-between}
header .tt{display:grid;gap:8px}
h1{font:800 clamp(28px,4vw,42px)/1 var(--sans);letter-spacing:-.03em;margin:0}
h1 i{color:var(--accent);font-style:normal}
.meta{display:flex;flex-wrap:wrap;gap:6px}
.meta span{font:400 12px/1 var(--mono);color:var(--fg2);background:var(--raise);border-radius:6px;padding:7px 9px}
.meta span.kind{color:#fff;background:var(--accent)}
.meta span.kind.final{background:var(--ok);color:#06210f}
.act{display:flex;gap:10px;align-items:center;flex-wrap:wrap}
.b{background:var(--accent);border:0;border-radius:8px;padding:10px 14px;font-weight:600;color:#fff}
.b:hover{background:#E06000}
.b:disabled{opacity:.45;cursor:default}
.g{background:var(--raise);border:1px solid var(--line);border-radius:8px;padding:9px 12px;font-weight:600;color:var(--fg)}
.g:hover{border-color:var(--fg3)}
.toast{font:400 12px var(--mono);color:var(--ok)}

/* the film and its notes */
.stage{display:grid;grid-template-columns:minmax(0,1fr);grid-template-areas:"screen" "deck" "side";gap:16px;align-items:start}
.screen{grid-area:screen}.deck{grid-area:deck}.side{grid-area:side}
.screen{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:12px;display:flex;justify-content:center;position:relative}
.screen video{display:block;height:var(--vh);width:auto;max-width:100%;aspect-ratio:var(--ar);border-radius:8px;background:#000;cursor:pointer}
.screen .big{position:absolute;inset:0;margin:auto;width:64px;height:64px;border-radius:50%;border:0;background:rgba(17,17,19,.72);display:grid;place-items:center;pointer-events:none;transition:opacity .2s}
.screen .big svg{width:26px;height:26px;fill:#fff;margin-left:4px}
.screen.playing .big{opacity:0}
.empty{display:grid;gap:10px;place-items:center;text-align:center;height:var(--vh);max-width:100%;aspect-ratio:var(--ar);border-radius:8px;background:#0c0c0e;padding:24px;color:var(--fg2)}
.empty code{font:400 12px/1.5 var(--mono);color:var(--fg);background:var(--raise);padding:8px 10px;border-radius:6px;word-break:break-all}
.side{background:var(--panel);border:1px solid var(--line);border-radius:14px;display:grid;grid-template-rows:auto minmax(0,1fr) auto;min-height:0}
.side .hd{display:flex;justify-content:space-between;align-items:center;gap:8px;padding:14px 16px 10px;border-bottom:1px solid var(--line)}
.side .hd b{font:700 15px/1.2 var(--sans)}
.list{overflow:auto;padding:6px 8px;display:grid;align-content:start;gap:2px}
.none{color:var(--fg3);padding:18px 10px;font-size:13px;line-height:1.5}
.note{display:grid;grid-template-columns:auto minmax(0,1fr) auto;gap:4px 10px;align-items:start;padding:9px 8px;border-radius:9px}
.note:hover{background:var(--raise)}
.note.now{background:#2a1a0c}
.note .t{font:600 12px/1 var(--mono);color:var(--accent);background:#2a1a0c;border:0;border-radius:6px;padding:6px 7px;font-variant-numeric:tabular-nums}
.note.now .t{background:var(--accent);color:#fff}
.note .sc{font:400 11px/1.3 var(--mono);color:var(--fg3);letter-spacing:.04em}
.note .tx{grid-column:2;font-size:14px;line-height:1.45;color:var(--fg);white-space:pre-wrap;overflow-wrap:anywhere;outline:none;border-radius:4px}
.note .tx:focus{background:#0f0f11;box-shadow:0 0 0 1px var(--line)}
.note .x{grid-row:1/span 2;grid-column:3;border:0;background:transparent;color:var(--fg3);font-size:18px;line-height:1;padding:2px 6px;border-radius:6px}
.note .x:hover{color:var(--fg);background:var(--line)}
.last{border-top:1px solid var(--line);padding:10px 8px 4px}
.last summary{cursor:pointer;color:var(--fg2);font-size:12.5px;padding:2px 8px 8px;list-style-position:inside}
.last .note{opacity:.6}
.whole{border-top:1px solid var(--line);padding:12px 16px 14px;display:grid;gap:6px}
.whole textarea{width:100%;min-height:58px;resize:vertical;background:#0f0f11;border:1px solid var(--line);border-radius:8px;color:var(--fg);font:400 13.5px/1.45 var(--sans);padding:8px 10px}

/* the timeline */
.deck{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:12px 14px 14px;display:grid;gap:10px}
.ctl{display:flex;flex-wrap:wrap;gap:10px;align-items:center}
.pp{width:40px;height:40px;border-radius:50%;border:0;background:var(--accent);display:grid;place-items:center;flex:none}
.pp svg{width:16px;height:16px;fill:#fff}
.tc{font:600 14px/1 var(--mono);font-variant-numeric:tabular-nums}
.tc span{color:var(--fg3);font-weight:400}
.nowscene{font:400 13px/1.3 var(--sans);color:var(--fg2);min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;flex:1 1 120px}
.rate{font:600 12px/1 var(--mono);padding:8px 10px}
.tl{position:relative;touch-action:none;user-select:none;-webkit-user-select:none;cursor:pointer;padding-top:22px}
.tl canvas{display:block;width:100%;height:64px}
.tl .bands{position:relative;height:22px;margin-top:4px}
.tl .band{position:absolute;top:0;bottom:0;border-left:1px solid var(--line);padding:0 6px;font:600 11px/22px var(--sans);color:var(--fg3);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tl .band.on{color:var(--fg);background:#1d1d21}
.tl .acts{position:relative;height:18px;margin-top:2px}
.tl .act{position:absolute;top:0;bottom:0;border-radius:4px;background:#2a1a0c;color:var(--accent);font:600 10.5px/18px var(--sans);letter-spacing:.04em;text-transform:uppercase;padding:0 6px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;border-left:2px solid var(--accent)}
.plan{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:10px}
.plan div{background:var(--panel);border:1px solid var(--line);border-radius:12px;padding:12px 14px;display:grid;gap:4px;align-content:start}
.plan b{font:600 14.5px/1.4 var(--sans);color:var(--fg)}
@media (max-width:879px){.plan{grid-template-columns:minmax(0,1fr)}}
.tl .head{position:absolute;top:18px;bottom:26px;width:2px;margin-left:-1px;background:var(--fg);pointer-events:none}
.tl .pin{position:absolute;top:0;width:16px;height:16px;margin-left:-8px;border-radius:50% 50% 50% 0;transform:rotate(-45deg);background:var(--accent);border:2px solid var(--panel);cursor:pointer;padding:0}
.tl .pin.old{background:var(--fg3)}
.tl .pin.draft{background:#fff}
.tl .bubble{position:absolute;top:24px;background:#fff;color:#111;font:500 12.5px/1.35 var(--sans);padding:7px 10px;border-radius:8px;max-width:min(280px,80vw);width:max-content;pointer-events:none;box-shadow:0 6px 20px rgba(0,0,0,.4);z-index:5}
.tl .bubble b{font:600 11px/1 var(--mono);color:#b84a00;margin-right:6px}
.tl .hover{position:absolute;bottom:calc(100% - 14px);background:#000;border:1px solid var(--line);border-radius:8px;padding:4px;display:grid;gap:4px;justify-items:center;pointer-events:none;z-index:6}
.tl .hover img{display:block;width:var(--thw,96px);border-radius:5px}
.tl .hover span{font:600 11px/1.2 var(--mono);color:var(--fg);padding:0 4px 2px;white-space:nowrap}
.compose{display:flex;gap:8px;align-items:center}
.compose .at{font:600 12px/1 var(--mono);color:var(--accent);background:#2a1a0c;border-radius:6px;padding:9px 8px;white-space:nowrap;font-variant-numeric:tabular-nums}
.compose input{flex:1;min-width:0;background:#0f0f11;border:1px solid var(--line);border-radius:8px;color:var(--fg);font:400 14px/1.3 var(--sans);padding:10px 12px}
.compose input:focus{border-color:var(--accent);outline:none}
.keys{color:var(--fg3);font-size:12px}
.keys kbd{font:600 11px/1 var(--mono);background:var(--raise);border:1px solid var(--line);border-radius:4px;padding:2px 5px;color:var(--fg2)}
#copyfall{width:100%;min-height:120px;background:#0f0f11;color:var(--fg);border:1px solid var(--line);border-radius:8px;font:400 12px/1.5 var(--mono);padding:10px}

/* The film is as tall as leaves the timeline in sight under it. */
:root{--hw:1.778;--vh:min(70vh,calc((min(100vw,1360px) - 58px) * var(--hw)))}
@supports (height:1svh){:root{--vh:min(70svh,calc((min(100vw,1360px) - 58px) * var(--hw)))}}
body.landscape{--vh:min(calc(100vh - 460px),720px,calc((min(100vw,1360px) - 58px) * var(--hw)))}
@media (max-width:879px){
  .page{padding-top:20px;gap:14px}
  body.portrait{--vh:min(64svh,calc((100vw - 58px) * var(--hw)))}
  .side{max-height:none}
  .list{max-height:none}
  .keys{display:none}
}
@media (min-width:880px){
  body.portrait{--vh:clamp(360px,calc(100vh - 460px),860px)}
  body.portrait .stage{grid-template-columns:auto minmax(300px,1fr);grid-template-areas:"screen side" "deck deck"}
  body.portrait .side{height:calc(var(--vh) + 26px)}
}
body.landscape .side{max-height:none}
body.landscape .list{max-height:420px}
</style>
</head>
<body>
<main class="page">
  <header>
    <div class="tt">
      <span class="lab">%APP% · review</span>
      <h1>%FILM%<i>.</i></h1>
      <div class="meta" id="meta"></div>
    </div>
    <div class="act"><span class="toast" id="toast" aria-live="polite"></span><button class="b" id="copy">Copy notes</button></div>
  </header>

  <section class="plan" id="plan" hidden aria-label="The plan"></section>

  <section class="stage">
    <div class="screen" id="screen">
      <video id="v" playsinline preload="auto" hidden></video>
      <div class="big" id="big" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M6 4l14 8-14 8z"/></svg></div>
      <div class="empty" id="empty" hidden>
        <b>No render of this film yet</b>
        <span>Or the script changed since the last one. The agent draws a draft with:</span>
        <code id="cmd"></code>
      </div>
    </div>
    <div class="deck" aria-label="Timeline">
      <div class="ctl">
        <button class="pp" id="pp" aria-label="Play"><svg viewBox="0 0 24 24" id="ppi"><path d="M6 4l14 8-14 8z"/></svg></button>
        <span class="tc" id="tc">0:00.0 <span>/ 0:00.0</span></span>
        <span class="nowscene" id="nowscene"></span>
        <button class="g rate" id="rate" title="Playback speed">1×</button>
      </div>
      <div class="tl" id="tl" role="slider" aria-label="Timeline" tabindex="0" aria-valuemin="0">
        <canvas id="wave"></canvas>
        <div class="acts" id="acts" hidden></div>
      <div class="bands" id="bands"></div>
        <div class="head" id="head"></div>
      </div>
      <form class="compose" id="compose" autocomplete="off">
        <span class="at" id="at">0:00.0</span>
        <input id="say" maxlength="600" placeholder="Pause anywhere and write what to change here, then press Enter">
        <button class="b" id="add" type="submit">Add</button>
      </form>
      <div class="keys"><kbd>Space</kbd> play or pause · <kbd>←</kbd> <kbd>→</kbd> a frame · <kbd>Shift</kbd>+<kbd>←</kbd> <kbd>→</kbd> a second · <kbd>C</kbd> write a note</div>
      <textarea id="copyfall" hidden aria-label="Notes to copy"></textarea>
    </div>
    <aside class="side" aria-label="Notes">
      <div class="hd"><b id="count">Notes</b><button class="g" id="clear" hidden>Clear</button></div>
      <div class="list" id="list"></div>
      <div class="whole">
        <label class="lab" for="whole">About the whole film</label>
        <textarea id="whole" placeholder="Pace, music, mood, anything not at one moment"></textarea>
      </div>
    </aside>
  </section>

</main>
<script>
const D = %DATA%;
const $ = id => document.getElementById(id);
const v = $('v'), tl = $('tl'), wave = $('wave'), say = $('say');
const portrait = D.height > D.width;
document.body.classList.add(portrait ? 'portrait' : 'landscape');
document.documentElement.style.setProperty('--ar', D.width + ' / ' + D.height);
document.documentElement.style.setProperty('--hw', String(D.height / D.width));
document.documentElement.style.setProperty('--thw', portrait ? '84px' : '150px');

if (matchMedia('(max-width: 879px)').matches) say.placeholder = 'A note at this moment';
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const fmt = t => { t = Math.max(0, t); const m = Math.floor(t / 60), s = t - m * 60; return m + ':' + (s < 10 ? '0' : '') + s.toFixed(1); };
let length = D.duration || 1;
const sceneAt = t => { let s = null; for (const x of D.scenes) if (t >= x.from - 1e-6) s = x; return s; };
const where = t => { const s = sceneAt(t); return s ? `${s.name}, ${(t - s.from).toFixed(1)} s in` : ''; };

// ---- the header ----
const meta = [];
meta.push(`<span class="kind${D.isFinal ? ' final' : ''}">${D.video ? (D.isFinal ? 'the film' : 'draft') : 'no render yet'}</span>`);
meta.push(`<span>${fmt(D.duration)}</span>`);
meta.push(`<span>${D.width}×${D.height}</span>`);
if (D.scenes.length) meta.push(`<span>${D.scenes.length} scene${D.scenes.length == 1 ? '' : 's'}</span>`);
if (D.made) meta.push(`<span>rendered ${esc(D.made)}</span>`);
$('meta').innerHTML = meta.join('');

// ---- the plan the script opens with ----
const plan = D.plan;
if (plan && (plan.idea || plan.hook || plan.thread)) {
  $('plan').hidden = false;
  $('plan').innerHTML = [['The idea', plan.idea], ['The first moment', plan.hook], ['What travels through', plan.thread]]
    .filter(([, v]) => v).map(([k, v]) => `<div><span class="lab">${k}</span><b>${esc(v)}</b></div>`).join('');
}
function drawActs() {
  const acts = (plan && plan.acts) || [];
  $('acts').hidden = !acts.length;
  $('acts').innerHTML = acts.map(a => `<div class="act" style="left:${a.from / length * 100}%;width:${Math.max(0, Math.min(a.to, length) - a.from) / length * 100}%" title="${esc(a.name)} · ${fmt(a.from)}–${fmt(a.to)}">${esc(a.name)}</div>`).join('');
}

// ---- notes, kept in the browser: a list for each render ----
const key = 'blaqreel.review.' + D.app + '.' + D.film;
let store = { rounds: {} };
try { const s = JSON.parse(localStorage.getItem(key) || 'null'); if (s && s.rounds) store = s; } catch (e) {}
const round = store.rounds[D.version] || (store.rounds[D.version] = { made: D.made, at: Date.now(), notes: [], whole: '' });
const prev = Object.entries(store.rounds).filter(([k]) => k !== D.version).sort((a, b) => (b[1].at || 0) - (a[1].at || 0))[0];
function save() {
  const keep = Object.entries(store.rounds).sort((a, b) => (b[1].at || 0) - (a[1].at || 0)).slice(0, 6);
  store.rounds = Object.fromEntries(keep);
  if (!store.rounds[D.version]) store.rounds[D.version] = round;
  try { localStorage.setItem(key, JSON.stringify(store)); } catch (e) {}
}
$('whole').value = round.whole || '';
$('whole').addEventListener('input', e => { round.whole = e.target.value; save(); });

function noteRow(n, old) {
  const el = document.createElement('div');
  el.className = 'note';
  el.dataset.id = n.id;
  el.innerHTML = `<button class="t" title="Play from here">${fmt(n.t)}</button><span class="sc">${esc(where(n.t))}</span>` +
    `<div class="tx"${old ? '' : ' contenteditable="plaintext-only" spellcheck="true"'}>${esc(n.text)}</div>` +
    (old ? '' : '<button class="x" aria-label="Delete note" title="Delete">×</button>');
  el.querySelector('.t').addEventListener('click', () => seek(n.t, true));
  if (!old) {
    const tx = el.querySelector('.tx');
    tx.addEventListener('input', () => { n.text = tx.innerText.trim(); save(); drawPins(); });
    tx.addEventListener('keydown', e => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); tx.blur(); } });
    el.querySelector('.x').addEventListener('click', () => {
      round.notes = round.notes.filter(x => x !== n); save(); drawNotes();
    });
  }
  return el;
}
function drawNotes() {
  const list = $('list');
  list.innerHTML = '';
  const notes = [...round.notes].sort((a, b) => a.t - b.t);
  $('count').textContent = notes.length ? `${notes.length} note${notes.length == 1 ? '' : 's'}` : 'Notes';
  $('clear').hidden = !notes.length;
  if (!notes.length) {
    const p = document.createElement('div');
    p.className = 'none';
    p.innerHTML = D.video ? 'Play the film. Where something should change, pause and write it in the box under the timeline: the note is pinned to that moment.' : 'Notes open once there is a render to watch.';
    list.appendChild(p);
  }
  for (const n of notes) list.appendChild(noteRow(n, false));
  if (prev && prev[1].notes && prev[1].notes.length) {
    const d = document.createElement('details');
    d.className = 'last';
    d.innerHTML = `<summary>Last round's notes (${prev[1].notes.length}${prev[1].made ? ', render of ' + esc(prev[1].made) : ''})</summary>`;
    for (const n of [...prev[1].notes].sort((a, b) => a.t - b.t)) d.appendChild(noteRow(n, true));
    list.appendChild(d);
  }
  drawPins();
  lit();
}
$('clear').addEventListener('click', () => {
  if (!confirm('Delete every note on this render?')) return;
  round.notes = []; round.whole = ''; $('whole').value = ''; save(); drawNotes();
});

// ---- the player ----
const fps = D.fps || 30;
if (D.video) {
  v.hidden = false;
  v.src = D.video;
  v.addEventListener('loadedmetadata', () => { if (isFinite(v.duration) && v.duration > 0) length = v.duration; tick(); drawBands(); drawActs(); drawPins(); });
} else {
  $('empty').hidden = false;
  $('big').hidden = true;
  $('cmd').textContent = D.command;
  for (const id of ['pp', 'say', 'add', 'rate']) $(id).disabled = true;
}
const now = () => (D.video ? v.currentTime : 0);
function seek(t, play) {
  if (!D.video) return;
  v.currentTime = Math.min(Math.max(0, t), Math.max(0, length - 0.001));
  if (play) v.play();
  tick();
}
function toggle() { if (!D.video) return; v.paused ? v.play() : v.pause(); }
v.addEventListener('click', toggle);
$('pp').addEventListener('click', toggle);
const playIcon = '<path d="M6 4l14 8-14 8z"/>', pauseIcon = '<path d="M6 4h4v16H6zM14 4h4v16h-4z"/>';
v.addEventListener('play', () => { $('ppi').innerHTML = pauseIcon; $('pp').setAttribute('aria-label', 'Pause'); $('screen').classList.add('playing'); loop(); });
v.addEventListener('pause', () => { $('ppi').innerHTML = playIcon; $('pp').setAttribute('aria-label', 'Play'); $('screen').classList.remove('playing'); tick(); });
v.addEventListener('seeked', tick);
const rates = [1, 0.5, 0.25];
$('rate').addEventListener('click', () => {
  const r = rates[(rates.indexOf(v.playbackRate) + 1) % rates.length] || 1;
  v.playbackRate = r; $('rate').textContent = r + '×';
});
function loop() { tick(); if (!v.paused) requestAnimationFrame(loop); }

// ---- the timeline ----
const peaks = D.peaks && D.peaks.length ? D.peaks : null;
function drawWave() {
  const w = wave.clientWidth, h = wave.clientHeight, dpr = window.devicePixelRatio || 1;
  if (wave.width !== Math.round(w * dpr) || wave.height !== Math.round(h * dpr)) { wave.width = Math.round(w * dpr); wave.height = Math.round(h * dpr); }
  const c = wave.getContext('2d');
  c.setTransform(dpr, 0, 0, dpr, 0, 0);
  c.clearRect(0, 0, w, h);
  const played = (now() / length) * w;
  const bar = 2, gap = 1, n = Math.max(1, Math.floor(w / (bar + gap)));
  const cs = getComputedStyle(document.documentElement);
  const on = cs.getPropertyValue('--accent').trim(), off = cs.getPropertyValue('--wave').trim();
  for (let i = 0; i < n; i++) {
    const x = i * (bar + gap);
    const p = peaks ? peaks[Math.min(peaks.length - 1, Math.floor((i / n) * peaks.length))] : 0.35;
    const bh = Math.max(2, p * (h - 4));
    c.fillStyle = x + bar <= played ? on : off;
    c.fillRect(x, (h - bh) / 2, bar, bh);
  }
}
function drawBands() {
  const bands = $('bands');
  bands.innerHTML = '';
  for (const s of D.scenes) {
    const b = document.createElement('div');
    b.className = 'band';
    b.style.left = (s.from / length * 100) + '%';
    b.style.width = (Math.max(0, Math.min(s.to, length) - s.from) / length * 100) + '%';
    b.dataset.name = s.name;
    b.title = `${s.name} · ${fmt(s.from)}–${fmt(s.to)}`;
    bands.appendChild(b);
  }
  fitBands();
}
// A band shows its scene's name only where it has room for it.
function fitBands() {
  for (const b of $('bands').children) b.textContent = b.clientWidth >= 46 ? b.dataset.name : '';
}
let bubble = null, bubbleFor = null;
function drawPins() {
  for (const p of tl.querySelectorAll('.pin')) p.remove();
  const add = (n, cls) => {
    const p = document.createElement('button');
    p.className = 'pin' + (cls ? ' ' + cls : '');
    p.style.left = (n.t / length * 100) + '%';
    p.title = `${fmt(n.t)} ${n.text}`;
    p.setAttribute('aria-label', `Note at ${fmt(n.t)}: ${n.text}`);
    p.addEventListener('pointerdown', e => e.stopPropagation());
    p.addEventListener('click', e => { e.stopPropagation(); seek(n.t, false); showBubble(n); });
    p.addEventListener('pointerenter', () => showBubble(n));
    p.addEventListener('pointerleave', () => hideBubble(n));
    tl.appendChild(p);
  };
  if (prev && prev[1].notes) for (const n of prev[1].notes) add(n, 'old');
  for (const n of round.notes) add(n, '');
}
function place(el, t) {
  const w = tl.clientWidth, half = el.offsetWidth / 2;
  el.style.left = Math.min(Math.max(0, t / length * w - half), Math.max(0, w - 2 * half)) + 'px';
}
function showBubble(n) {
  hideBubble();
  bubble = document.createElement('div');
  bubble.className = 'bubble';
  bubble.innerHTML = `<b>${fmt(n.t)}</b>${esc(n.text)}`;
  tl.appendChild(bubble);
  place(bubble, n.t);
  bubbleFor = n;
}
function hideBubble(n) { if (bubble && (!n || bubbleFor === n)) { bubble.remove(); bubble = null; bubbleFor = null; } }

const timeAt = x => { const r = wave.getBoundingClientRect(); return Math.min(Math.max(0, (x - r.left) / r.width), 1) * length; };
let dragging = false, wasPlaying = false;
tl.addEventListener('pointerdown', e => {
  if (!D.video) return;
  dragging = true; wasPlaying = !v.paused; v.pause();
  tl.setPointerCapture(e.pointerId);
  seek(timeAt(e.clientX));
});
tl.addEventListener('pointermove', e => { if (dragging) seek(timeAt(e.clientX)); hover(e); });
tl.addEventListener('pointerup', () => { if (dragging) { dragging = false; if (wasPlaying) v.play(); } });
tl.addEventListener('pointerleave', () => { if (hov) { hov.remove(); hov = null; } });
tl.addEventListener('keydown', e => {
  if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { e.preventDefault(); e.stopPropagation(); step(e.key === 'ArrowRight' ? 1 : -1, e.shiftKey); }
});
let hov = null;
function hover(e) {
  if (e.pointerType === 'touch' || !D.video) return;
  if (e.target && e.target.classList && e.target.classList.contains('pin')) { if (hov) { hov.remove(); hov = null; } return; }
  const t = timeAt(e.clientX);
  if (!hov) { hov = document.createElement('div'); hov.className = 'hover'; tl.appendChild(hov); }
  let img = '';
  if (D.stills.length) {
    let best = D.stills[0];
    for (const s of D.stills) if (Math.abs(s.t - t) < Math.abs(best.t - t)) best = s;
    img = `<img src="${esc(best.src)}" alt="">`;
  }
  const s = sceneAt(t);
  hov.innerHTML = img + `<span>${fmt(t)}${s ? ' · ' + esc(s.name) : ''}</span>`;
  place(hov, t);
}

let lastNow = -1;
function tick() {
  const t = now();
  $('tc').innerHTML = `${fmt(t)} <span>/ ${fmt(length)}</span>`;
  $('head').style.left = (t / length * 100) + '%';
  tl.setAttribute('aria-valuemax', length.toFixed(1));
  tl.setAttribute('aria-valuenow', t.toFixed(1));
  tl.setAttribute('aria-valuetext', fmt(t));
  const s = sceneAt(t);
  $('nowscene').textContent = s ? `${s.name} · ${(t - s.from).toFixed(1)} s in` : '';
  for (const b of $('bands').children) b.classList.toggle('on', !!s && b.dataset.name === s.name && Math.abs(parseFloat(b.style.left) - s.from / length * 100) < 1e-6);
  if (document.activeElement !== say) $('at').textContent = fmt(t);
  drawWave();
  // A note comes up over the timeline as the film passes it.
  if (!v.paused && lastNow >= 0) {
    for (const n of round.notes) if (n.t > lastNow && n.t <= t) { showBubble(n); setTimeout(() => hideBubble(n), 2200); }
  }
  lastNow = t;
  lit();
}
function lit() {
  const t = now();
  for (const el of $('list').querySelectorAll('.note')) {
    const n = round.notes.find(x => String(x.id) === el.dataset.id);
    el.classList.toggle('now', !!n && Math.abs(n.t - t) < 0.75);
  }
}
function step(dir, second) {
  if (!D.video) return;
  v.pause();
  seek(now() + dir * (second ? 1 : 1 / fps));
}

// ---- writing a note: pinned where the film is when it is added ----
let resume = false;
say.addEventListener('focus', () => { resume = !v.paused; v.pause(); $('at').textContent = fmt(now()); });
say.addEventListener('blur', () => { $('at').textContent = fmt(now()); });
$('compose').addEventListener('submit', e => {
  e.preventDefault();
  const text = say.value.trim();
  if (!text || !D.video) return;
  round.notes.push({ id: Date.now() + Math.random(), t: Math.round(now() * 100) / 100, text });
  save();
  say.value = '';
  drawNotes();
  say.blur();
  if (resume) v.play();
});
say.addEventListener('keydown', e => { if (e.key === 'Escape') { say.value = ''; say.blur(); if (resume) v.play(); } });

document.addEventListener('keydown', e => {
  const typing = e.target.closest && e.target.closest('input,textarea,[contenteditable]');
  if (typing || e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.key === ' ' || e.key === 'k') { e.preventDefault(); toggle(); }
  else if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { e.preventDefault(); step(e.key === 'ArrowRight' ? 1 : -1, e.shiftKey); }
  else if (e.key === 'c' || e.key === 'Enter') { if (D.video) { e.preventDefault(); say.focus(); } }
});

// ---- copying every note for the agent ----
$('copy').addEventListener('click', () => {
  const notes = [...round.notes].sort((a, b) => a.t - b.t);
  const whole = (round.whole || '').trim();
  const head = `Notes on ${D.isFinal ? 'the render' : 'the draft'} of ${D.film}.reel` + (D.made ? ` (rendered ${D.made})` : '') + ':';
  const lines = notes.map(n => `- ${fmt(n.t)} (${where(n.t) || 'film'}): ${n.text}`);
  if (whole) lines.push(`- The whole film: ${whole}`);
  const txt = lines.length ? [head, ...lines].join('\n') : `No notes on ${D.film}.reel: it is right as it is.`;
  const toast = $('toast');
  const fall = () => { const ta = $('copyfall'); ta.hidden = false; ta.value = txt; ta.focus(); ta.select(); toast.textContent = 'Select and copy'; };
  if (navigator.clipboard && window.isSecureContext) {
    navigator.clipboard.writeText(txt).then(() => { toast.textContent = lines.length ? `Copied ${lines.length} note${lines.length == 1 ? '' : 's'}` : 'Copied'; }).catch(fall);
  } else fall();
  setTimeout(() => { toast.textContent = ''; }, 4000);
});

addEventListener('resize', () => { drawWave(); fitBands(); });
drawBands();
drawActs();
drawNotes();
tick();
</script>
</body>
</html>
''';
