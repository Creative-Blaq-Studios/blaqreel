// The review page: a render of the film (its draft, or the film itself)
// played on a stage over one timeline, and notes pinned to it, the way
// comments sit on a track's waveform. The person plays the film, stops
// where something is wrong, writes a line, and copies every note for the
// agent in one go: each note carries its time and the scene it falls in.
//
// The stage takes a shape (16:9 by default, so any film plays on it; 9:16,
// 4:5, 1:1), the film always whole inside it; a shape the film was
// exported in plays that export. A note can be pinned to a moment, to a
// spot or a box on the frame at a moment (comment on the frame), or to a
// stretch (clip a stretch, between a green and a red handle).
//
// The timeline draws a strip of the film's frames (cut by the command
// line with FFmpeg) in a clip for each scene, the sound's waveform under
// it, and a pin for every note; a hover shows the time, the scene and that
// frame. Notes are kept in the browser, a list for each render of the
// film, so the last round's notes stay in sight to check against the new
// one.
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
///
/// [strip] is the strip of small frames under the timeline: `src` (from
/// the page's folder), `count` frames, `cols` to a row, each `w` by `h`
/// pixels, one every `every` seconds from 0; null when there is none.
/// [shapes] maps a shape (`16:9`, `9:16`, `4:5`, `1:1`) to the film's
/// export in it, from the page's folder. [script] is the film's path from
/// the app's folder, for the line that draws each note's moment.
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
  Map<String, Object?>? strip,
  Map<String, String> shapes = const {},
  String script = '',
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
    'strip': strip,
    'shapes': shapes,
    'script': script,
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

/// A note copied from the review page: its number [n], its moment [from]
/// (and [to], for a stretch), the spot ([x], [y]) or the box ([x], [y] to
/// [x2], [y2]) on the frame it was made on, each a share of the frame from
/// its top left, and its words.
typedef ReviewNote = ({
  int n,
  double from,
  double? to,
  double? x,
  double? y,
  double? x2,
  double? y2,
  String text,
});

/// The numbered notes in [text], as Copy notes on the review page writes
/// them: `1. 0:15.5 (scene, 4.3 s in), on the frame at x 52% y 31%: …`,
/// `2. 0:12.0–0:18.4 (…): …`, `3. 0:31.2 (…), a box on the frame from x
/// 40% y 20% to x 80% y 35%: …`. Other lines are left out.
List<ReviewNote> reviewNotesOf(String text) {
  final head = RegExp(
    r'^\s*(\d+)\.\s+(\d+):(\d+(?:\.\d+)?)'
    r'(?:\s*[–-]\s*(\d+):(\d+(?:\.\d+)?))?',
  );
  const n = r'(\d+(?:\.\d+)?)';
  final spot = RegExp('on the frame at x $n% y $n%');
  final box = RegExp('a box on the frame from x $n% y $n% to x $n% y $n%');
  double sec(String m, String s) => int.parse(m) * 60 + double.parse(s);
  double share(String s) => double.parse(s) / 100;
  return [
    for (final line in text.split('\n'))
      if (head.firstMatch(line) case final m?)
        () {
          final b = box.firstMatch(line), p = spot.firstMatch(line);
          final place = b ?? p;
          final words = place != null
              ? line.substring(place.end).replaceFirst(RegExp(r'^:\s*'), '')
              : line.contains('): ')
              ? line.substring(line.indexOf('): ') + 3)
              : '';
          return (
            n: int.parse(m[1]!),
            from: sec(m[2]!, m[3]!),
            to: m[4] == null ? null : sec(m[4]!, m[5]!),
            x: place == null ? null : share(place[1]!),
            y: place == null ? null : share(place[2]!),
            x2: b == null ? null : share(b[3]!),
            y2: b == null ? null : share(b[4]!),
            text: words.trim(),
          );
        }(),
  ];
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
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>%TITLE%</title>
<style>
:root{
  --bg:#F3F2ED; --panel:#FFFFFF; --raise:#EFEEE8; --line:#E3E1D9; --fg:#1A1A1A; --fg2:#66655F; --fg3:#9A9992;
  --accent:#E06000; --accent2:#F26E0A; --soft:#FCE9DA; --ok:#16A34A; --wave:#D3D1C8; --stage:#0D0D0F;
  --shadow:0 1px 2px rgba(30,25,10,.05),0 10px 30px rgba(30,25,10,.06);
  --sans:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,system-ui,sans-serif;
  --mono:ui-monospace,Menlo,"JetBrains Mono",monospace;
  color-scheme:light;
}
@media (prefers-color-scheme:dark){:root:not([data-theme="light"]){
  --bg:#0F0F11; --panel:#18181B; --raise:#232327; --line:#2B2B30; --fg:#ECECEE; --fg2:#A1A1A9; --fg3:#6E6E76;
  --accent:#FF6B00; --accent2:#FF8126; --soft:#2C1B0D; --ok:#22C55E; --wave:#3A3A41; --stage:#060607; --shadow:none; color-scheme:dark}}
:root[data-theme="dark"]{
  --bg:#0F0F11; --panel:#18181B; --raise:#232327; --line:#2B2B30; --fg:#ECECEE; --fg2:#A1A1A9; --fg3:#6E6E76;
  --accent:#FF6B00; --accent2:#FF8126; --soft:#2C1B0D; --ok:#22C55E; --wave:#3A3A41; --stage:#060607; --shadow:none; color-scheme:dark}
*{box-sizing:border-box}
[hidden]{display:none!important}
html,body{margin:0;background:var(--bg);color:var(--fg);font:400 14px/1.45 var(--sans);-webkit-text-size-adjust:100%}
button{font:inherit;color:inherit;cursor:pointer}
button:disabled,input:disabled{opacity:.4;cursor:default}
:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.page{max-width:1480px;margin:0 auto;padding:16px max(16px,env(safe-area-inset-right,0px)) 36px max(16px,env(safe-area-inset-left,0px));display:grid;grid-template-columns:minmax(0,1fr);gap:14px}
.lab{font:600 11px/1.2 var(--sans);letter-spacing:.08em;text-transform:uppercase;color:var(--fg3)}

/* the top bar */
header{display:flex;flex-wrap:wrap;gap:10px 16px;align-items:center;justify-content:space-between}
.tt{display:flex;flex-wrap:wrap;align-items:center;gap:8px 16px;min-width:0}
.nm{display:grid;gap:3px}
h1{font:800 26px/1 var(--sans);letter-spacing:-.025em;margin:0}
h1 i{color:var(--accent);font-style:normal}
.meta{display:flex;flex-wrap:wrap;gap:6px}
.meta span{font:500 12px/1 var(--sans);color:var(--fg2);background:var(--panel);border:1px solid var(--line);border-radius:999px;padding:6px 10px;font-variant-numeric:tabular-nums}
.meta span.kind{color:#fff;background:var(--accent);border-color:transparent}
.meta span.kind.final{background:var(--ok)}
.act{display:flex;gap:8px;align-items:center}
.b{background:var(--accent);border:0;border-radius:999px;padding:10px 18px;font-weight:600;color:#fff}
.b:hover{background:var(--accent2)}
.g{background:var(--panel);border:1px solid var(--line);border-radius:999px;padding:8px 13px;font-weight:600;color:var(--fg)}
.g:hover{border-color:var(--fg3)}
.sm{padding:6px 12px;font-size:12.5px}
.ic{width:38px;height:38px;padding:0;display:grid;place-items:center;flex:none}
.ic svg,.tools svg,.round svg{width:18px;height:18px;fill:none;stroke:currentColor;stroke-width:2;stroke-linecap:round;stroke-linejoin:round}
.toast{font:500 12px var(--sans);color:var(--ok)}
.sheet{position:fixed;inset:0;z-index:50;display:grid;place-items:center;padding:16px;background:rgba(10,10,12,.45);-webkit-backdrop-filter:blur(4px);backdrop-filter:blur(4px)}
.sheet .card{width:min(600px,100%);max-height:calc(100vh - 32px);display:grid;grid-template-rows:auto auto minmax(0,1fr) auto;gap:10px;padding:16px;background:var(--panel);color:var(--fg);border:1px solid var(--line);border-radius:18px;box-shadow:0 24px 60px rgba(0,0,0,.35)}
.sheet .sheethd{display:flex;justify-content:space-between;align-items:center;gap:10px}
.sheet .sheethd b{font:700 16px/1.2 var(--sans)}
.sheet p{margin:0;color:var(--fg2);font-size:13px;line-height:1.45}
#copyfall{width:100%;min-height:200px;resize:vertical;background:var(--raise);color:var(--fg);border:1px solid transparent;border-radius:12px;font:400 12px/1.5 var(--mono);padding:10px}
.sheet .sheetft{display:flex;justify-content:flex-end;gap:8px}

/* the film, on a stage of the chosen shape */
.work{display:grid;grid-template-columns:minmax(0,1fr);grid-template-areas:"view" "deck" "side";gap:14px;--sh:72vh}
.view{grid-area:view}.deck{grid-area:deck}.side{grid-area:side}
@supports (height:1svh){.work{--sh:72svh}}
.view{display:flex;align-items:center;justify-content:center;min-width:0}
.stage{--sw:16;--shh:9;position:relative;width:min(100%,calc(var(--sh) * var(--sw) / var(--shh)));aspect-ratio:var(--sw) / var(--shh);border-radius:18px;overflow:hidden;background:var(--stage);box-shadow:var(--shadow);isolation:isolate;-webkit-user-select:none;user-select:none}
.amb{position:absolute;left:-8%;top:-8%;width:116%;height:116%;filter:blur(26px) saturate(1.1) brightness(.85);opacity:.9;pointer-events:none}
.stage.fills .amb{display:none}
.film{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);z-index:1}
.film video{display:block;width:100%;height:100%;object-fit:contain;background:#000}
.stage:not(.fills) .film{box-shadow:0 0 0 1px rgba(255,255,255,.22),0 14px 44px rgba(0,0,0,.45)}
.stage.pinning .film{cursor:crosshair}
.marks{position:absolute;inset:0;pointer-events:none}
.mark{position:absolute;pointer-events:auto}
.mark.pt{width:0;height:0}
.mark .mk{position:absolute;left:0;bottom:0;min-width:26px;height:26px;padding:0 7px;border-radius:13px 13px 13px 0;background:var(--accent);color:#fff;font:700 12px/26px var(--sans);text-align:center;box-shadow:0 0 0 2px #fff,0 4px 14px rgba(0,0,0,.35);cursor:pointer;white-space:nowrap}
.mark.bx{border:2px solid var(--accent);background:rgba(255,107,0,.13);border-radius:6px;box-shadow:0 0 0 1px rgba(255,255,255,.55)}
.mark.bx .mk{left:-2px;bottom:calc(100% + 5px)}
.mark.draft .mk{background:#fff;color:#111}
.mark.bx.draft{border-style:dashed;background:rgba(255,255,255,.1)}
.big{position:absolute;left:50%;top:50%;width:68px;height:68px;margin:-34px 0 0 -34px;border-radius:50%;background:rgba(16,16,18,.62);-webkit-backdrop-filter:blur(10px);backdrop-filter:blur(10px);display:grid;place-items:center;pointer-events:none;transition:opacity .2s;z-index:2}
.big svg{width:26px;height:26px;fill:#fff;margin-left:4px}
.stage.started .big,.stage.pinning .big{opacity:0}
.empty{position:absolute;inset:0;display:grid;place-content:center;gap:10px;text-align:center;padding:24px;color:#B9B9C0;z-index:2}
.empty b{color:#fff;font-size:16px}
.empty code{font:400 12px/1.5 var(--mono);color:#fff;background:#1E1E22;padding:8px 10px;border-radius:8px;word-break:break-all}
.ov{z-index:4;transition:opacity .25s}
.stage.idle .ov{opacity:0;pointer-events:none}
.stage.idle{cursor:none}
.glass{background:rgba(16,16,18,.58);-webkit-backdrop-filter:blur(14px);backdrop-filter:blur(14px);color:#fff}
.shapes{position:absolute;top:12px;left:12px;display:flex;gap:2px;padding:3px;border-radius:999px}
.shapes button{border:0;background:transparent;color:rgba(255,255,255,.82);font:600 12px/1 var(--sans);padding:7px 10px;border-radius:999px;font-variant-numeric:tabular-nums;position:relative}
.shapes button[aria-pressed="true"]{background:#fff;color:#111}
.shapes button i{position:absolute;top:4px;right:4px;width:5px;height:5px;border-radius:50%;background:var(--accent)}
.tools{position:absolute;left:12px;top:50%;transform:translateY(-50%);display:grid;gap:4px;padding:4px;border-radius:999px}
.tools button{width:36px;height:36px;border-radius:50%;border:0;background:transparent;color:rgba(255,255,255,.86);display:grid;place-items:center}
.tools button:hover{background:rgba(255,255,255,.12)}
.tools button[aria-pressed="true"]{background:var(--accent);color:#fff}
.round{position:absolute;width:38px;height:38px;border-radius:50%;border:0;display:grid;place-items:center}
.full{top:12px;right:12px}
.tag{position:absolute;left:12px;bottom:12px;font:500 11.5px/1.2 var(--sans);padding:7px 11px;border-radius:999px;max-width:calc(100% - 24px);white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.hint{position:absolute;left:50%;bottom:12px;transform:translateX(-50%);font:600 12px/1.3 var(--sans);padding:8px 14px;border-radius:999px;background:var(--accent);color:#fff;max-width:calc(100% - 24px);text-align:center;z-index:5}
.pop{position:absolute;z-index:6;width:280px;background:var(--panel);color:var(--fg);border:1px solid var(--line);border-radius:14px;box-shadow:0 18px 50px rgba(0,0,0,.35);padding:10px;display:grid;gap:8px}
.pophd{display:flex;gap:8px;align-items:baseline;font-size:12px;color:var(--fg2)}
.pophd b{font:600 12px/1 var(--mono);color:var(--accent)}
.pop textarea{width:100%;resize:none;background:var(--raise);color:var(--fg);border:1px solid transparent;border-radius:10px;font:400 14px/1.4 var(--sans);padding:8px 10px}
.pop textarea:focus{outline:none;border-color:var(--accent)}
.popft{display:flex;justify-content:flex-end;gap:6px}
.obar{position:absolute;left:0;right:0;bottom:0;padding:18px 22px calc(18px + env(safe-area-inset-bottom,0px));display:none;align-items:center;gap:14px;background:linear-gradient(transparent,rgba(0,0,0,.65));color:#fff}
.stage.fs .obar{display:flex}
.stage.fs .tag{bottom:76px}
.stage.fs .hint{bottom:80px}
.obar .round{position:static;background:rgba(255,255,255,.16)}
.obar .round svg{fill:#fff;stroke:none}
.oprog{flex:1;height:6px;border-radius:3px;background:rgba(255,255,255,.25);position:relative;cursor:pointer}
.oprog div{position:absolute;left:0;top:0;bottom:0;border-radius:3px;background:var(--accent)}
.otc{font:600 13px/1 var(--mono);font-variant-numeric:tabular-nums}
.stage.fs{border-radius:0}

/* notes and the plan beside the film */
.side{background:var(--panel);border:1px solid var(--line);border-radius:18px;display:grid;grid-template-rows:auto minmax(0,1fr);min-height:0;box-shadow:var(--shadow);overflow:hidden}
.tabs{display:flex;gap:4px;align-items:center;padding:10px 10px 8px;border-bottom:1px solid var(--line)}
.tab{border:0;background:transparent;border-radius:999px;padding:7px 12px;font:600 13px/1 var(--sans);color:var(--fg2);display:flex;gap:6px;align-items:center}
.tab[aria-selected="true"]{background:var(--raise);color:var(--fg)}
.tab b{font:700 10.5px/1 var(--sans);background:var(--accent);color:#fff;border-radius:999px;padding:3px 6px}
.sp{flex:1}
.pane{display:grid;grid-template-rows:minmax(0,1fr) auto;min-height:0}
.list{overflow:auto;padding:6px 8px;display:grid;align-content:start;gap:2px}
.none{color:var(--fg3);padding:16px 10px;font-size:13px;line-height:1.55}
.none b{color:var(--fg2)}
.note{display:grid;grid-template-columns:auto auto minmax(0,1fr) auto;gap:5px 8px;align-items:center;padding:9px 8px;border-radius:12px;transition:background .3s}
.note:hover{background:var(--raise)}
.note.now,.note.flash{background:var(--soft)}
.note .no{grid-row:1/span 2;align-self:start;width:22px;height:22px;border-radius:11px 11px 11px 0;background:var(--accent);color:#fff;font:700 11px/22px var(--sans);text-align:center}
.note .t{font:600 12px/1 var(--mono);color:var(--accent);background:var(--soft);border:0;border-radius:999px;padding:5px 8px;font-variant-numeric:tabular-nums;white-space:nowrap}
.note.now .t{background:var(--accent);color:#fff}
.note .sc{font:500 11.5px/1.3 var(--sans);color:var(--fg3);min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap}
.note .tx{grid-column:2/span 2;font-size:14px;line-height:1.45;color:var(--fg);white-space:pre-wrap;overflow-wrap:anywhere;outline:none;border-radius:6px;padding:1px 2px}
.note .tx:focus{background:var(--raise)}
.note .x{grid-row:1/span 2;grid-column:4;align-self:start;border:0;background:transparent;color:var(--fg3);font-size:18px;line-height:1;padding:2px 6px;border-radius:8px}
.note .x:hover{color:var(--fg);background:var(--line)}
.last{border-top:1px solid var(--line);margin-top:6px;padding:8px 0 4px}
.last summary{cursor:pointer;color:var(--fg2);font-size:12.5px;padding:2px 8px 8px;list-style-position:inside}
.last .note{opacity:.6}
.last .note .no{background:var(--fg3)}
.whole{border-top:1px solid var(--line);padding:12px 14px 14px;display:grid;gap:6px}
.whole .wrow{display:flex;gap:8px;align-items:flex-end}
.whole textarea{flex:1;min-width:0;min-height:40px;max-height:140px;resize:none;background:var(--raise);border:1px solid transparent;border-radius:12px;color:var(--fg);font:400 13.5px/1.45 var(--sans);padding:9px 12px}
.whole .b{padding:10px 14px}
.note .no.all{width:auto;padding:0 7px;border-radius:11px;background:var(--fg2);color:var(--panel);font-size:10px;letter-spacing:.02em}
.note .sc.wide{grid-column:2/span 2}
.whole textarea:focus{outline:none;border-color:var(--accent)}
.plan{overflow:auto;padding:14px 16px;display:grid;align-content:start;gap:16px}
.plan p{margin:4px 0 0;font:500 14px/1.45 var(--sans);color:var(--fg)}
.arow{display:flex;width:100%;justify-content:space-between;gap:10px;align-items:center;border:0;background:var(--raise);border-radius:10px;padding:9px 11px;margin-top:6px;text-align:left}
.arow b{font:600 13px/1.2 var(--sans)}
.arow small{font:500 11.5px/1 var(--mono);color:var(--fg3)}
.arow.on{background:var(--soft)}
.arow.on small{color:var(--accent)}

/* the timeline */
.deck{background:var(--panel);border:1px solid var(--line);border-radius:18px;padding:12px 14px;display:grid;gap:10px;box-shadow:var(--shadow)}
.ctl{display:flex;flex-wrap:wrap;gap:10px;align-items:center}
.pp{width:40px;height:40px;border-radius:50%;border:0;background:var(--accent);display:grid;place-items:center;flex:none}
.pp svg{width:16px;height:16px;fill:#fff}
.tc{font:600 14px/1 var(--mono);font-variant-numeric:tabular-nums}
.tc span{color:var(--fg3);font-weight:400}
.nowscene{font:500 13px/1.3 var(--sans);color:var(--fg2);min-width:0;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;flex:1 1 120px}
.sound{display:flex;align-items:center;gap:6px}
.sound input{width:92px;accent-color:var(--accent);cursor:pointer}
.rate{font:600 12px/1 var(--mono);padding:10px 12px}
.tl{position:relative;touch-action:none;-webkit-user-select:none;user-select:none;cursor:pointer;padding-top:22px}
.strip{position:relative;height:58px}
.strip canvas{display:block;width:100%;height:100%}
.clips{position:absolute;inset:0;pointer-events:none}
.clip{position:absolute;top:0;bottom:0;border-radius:9px}
.clip.on{box-shadow:inset 0 0 0 2px var(--accent)}
.clip span{position:absolute;left:5px;bottom:5px;max-width:calc(100% - 10px);font:600 10.5px/1 var(--sans);color:#fff;background:rgba(0,0,0,.55);padding:4px 7px;border-radius:999px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.wave{display:block;width:100%;height:18px;margin-top:6px}
.head{position:absolute;top:16px;bottom:0;width:2px;margin-left:-1px;background:var(--accent);pointer-events:none;z-index:3}
.head::before{content:"";position:absolute;top:-1px;left:-5px;width:12px;height:12px;border-radius:50%;background:var(--accent);box-shadow:0 0 0 3px var(--panel)}
.tl .pin{position:absolute;top:0;width:18px;height:18px;border-radius:9px 9px 9px 0;background:var(--accent);border:0;box-shadow:0 0 0 2px var(--panel);color:#fff;font:700 9.5px/18px var(--sans);text-align:center;padding:0;cursor:pointer;z-index:4}
.tl .pin.old{background:var(--fg3)}
.tl .rng{position:absolute;top:8px;height:6px;border-radius:3px;background:var(--accent);opacity:.4;pointer-events:none}
.sel{position:absolute;inset:0;pointer-events:none;z-index:2}
.dim{position:absolute;top:0;bottom:0;background:rgba(0,0,0,.5)}
.dim.l{left:0;border-radius:9px 0 0 9px}
.dim.r{right:0;border-radius:0 9px 9px 0}
.win{position:absolute;top:-3px;bottom:-3px;border:2px solid var(--fg);border-radius:6px}
.hd{position:absolute;top:-2px;bottom:-2px;width:16px;display:grid;place-items:center;pointer-events:auto;cursor:ew-resize;touch-action:none}
.hd::after{content:"";width:2px;height:18px;border-radius:2px;background:rgba(255,255,255,.9)}
.hd.s{left:-16px;background:#16A34A;border-radius:8px 0 0 8px}
.hd.e{right:-16px;background:#E5484D;border-radius:0 8px 8px 0}
.tl .bubble{position:absolute;top:24px;background:var(--fg);color:var(--bg);font:500 12.5px/1.35 var(--sans);padding:7px 10px;border-radius:10px;max-width:min(280px,80vw);width:max-content;pointer-events:none;box-shadow:0 8px 24px rgba(0,0,0,.3);z-index:6}
.tl .bubble b{font:600 11px/1 var(--mono);opacity:.6;margin-right:6px}
.tl .hover{position:absolute;bottom:calc(100% - 18px);background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:4px;display:grid;gap:4px;justify-items:center;pointer-events:none;z-index:7;box-shadow:0 8px 24px rgba(0,0,0,.18)}
.tl .hover img{display:block;width:var(--thw,96px);border-radius:6px}
.tl .hover .sp{border-radius:6px;background-repeat:no-repeat}
.tl .hover span{font:600 11px/1.2 var(--mono);color:var(--fg);padding:0 4px 2px;white-space:nowrap}
.chips{display:flex;gap:6px;overflow-x:auto;scrollbar-width:none;padding:1px}
.chips::-webkit-scrollbar{display:none}
.chip{flex:none;border:1px solid var(--line);background:var(--panel);border-radius:999px;padding:7px 12px;font:600 12px/1 var(--sans);color:var(--fg2);display:flex;gap:7px;align-items:center}
.chip small{font:500 11px/1 var(--mono);color:var(--fg3)}
.chip.on{background:var(--accent);border-color:var(--accent);color:#fff}
.chip.on small{color:rgba(255,255,255,.85)}
.compose{display:flex;gap:8px;align-items:center}
.compose .at{font:600 12px/1 var(--mono);color:var(--accent);background:var(--soft);border-radius:999px;padding:10px 11px;white-space:nowrap;font-variant-numeric:tabular-nums}
.compose .at .s{color:#16A34A}
.compose .at .e{color:#E5484D}
.compose input{flex:1;min-width:0;background:var(--raise);border:1px solid transparent;border-radius:999px;color:var(--fg);font:400 14px/1.3 var(--sans);padding:10px 16px}
.compose input:focus{border-color:var(--accent);outline:none}
.keys{color:var(--fg3);font-size:12px;line-height:1.9}
.keys kbd{font:600 11px/1 var(--mono);background:var(--raise);border:1px solid var(--line);border-radius:5px;padding:2px 5px;color:var(--fg2)}

@media (min-width:1000px){
  .work{grid-template-columns:minmax(0,1fr) 340px;grid-template-areas:"view side" "deck deck";--sh:clamp(300px,calc(100vh - 420px),900px)}
  .view{height:var(--sh)}
  .side{height:var(--sh)}
}
@supports (height:1svh){@media (min-width:1000px){.work{--sh:clamp(300px,calc(100svh - 420px),900px)}}}
@media (max-width:999px){
  .list{max-height:none}
  .side{max-height:none}
}
@media (max-width:699px){
  .keys{display:none}
  .sound input{display:none}
  h1{font-size:22px}
}
</style>
</head>
<body>
<main class="page">
  <header>
    <div class="tt">
      <div class="nm"><span class="lab">%APP% · review</span><h1>%FILM%<i>.</i></h1></div>
      <div class="meta" id="meta"></div>
    </div>
    <div class="act">
      <span class="toast" id="toast" aria-live="polite"></span>
      <button class="g ic" id="theme" aria-label="Dark page" title="Light or dark page"><svg viewBox="0 0 24 24" id="themei"></svg></button>
      <button class="b" id="copy">Copy notes</button>
    </div>
  </header>
  <div class="sheet" id="copybox" hidden role="dialog" aria-modal="true" aria-labelledby="copyhd">
    <div class="card">
      <div class="sheethd"><b id="copyhd">Your notes</b><button class="g ic" id="copyx" aria-label="Close" title="Close (Esc)"><svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg></button></div>
      <p>This browser would not copy them by itself. Select all, copy, and paste them to the agent.</p>
      <textarea id="copyfall" readonly aria-label="Notes to copy"></textarea>
      <div class="sheetft"><button class="g" id="copyclose">Close</button><button class="b" id="copyagain">Copy</button></div>
    </div>
  </div>

  <section class="work">
    <div class="view">
      <div class="stage" id="stage">
        <canvas class="amb" id="amb" width="48" height="27" aria-hidden="true"></canvas>
        <div class="film" id="film">
          <video id="v" playsinline preload="auto" hidden></video>
          <div class="marks" id="marks"></div>
        </div>
        <div class="big" id="big" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M7 4.5l13 7.5-13 7.5z"/></svg></div>
        <div class="empty" id="empty" hidden>
          <b>No render of this film yet</b>
          <span>Or the script changed since the last one. The agent draws a draft with:</span>
          <code id="cmd"></code>
        </div>
        <div class="shapes glass ov" id="shapes" role="group" aria-label="The frame's shape"></div>
        <div class="tools glass ov" id="tools" role="group" aria-label="Tools">
          <button id="tWatch" aria-pressed="true" aria-label="Watch" title="Watch (V)"><svg viewBox="0 0 24 24"><path d="M5 3l14 8-6.5 1.8L9.5 20z"/></svg></button>
          <button id="tPin" aria-pressed="false" aria-label="Comment on the frame" title="Comment on the frame: click a spot or drag a box (C)"><svg viewBox="0 0 24 24"><path d="M4 4h16v12H10l-6 4z"/><path d="M12 7.5v5M9.5 10h5"/></svg></button>
          <button id="tClip" aria-pressed="false" aria-label="Clip a stretch" title="Clip a stretch of the film for a note (R)"><svg viewBox="0 0 24 24"><path d="M8 4H5v16h3M16 4h3v16h-3"/><path d="M10.5 9.5l4 2.5-4 2.5z"/></svg></button>
        </div>
        <button class="round glass ov full" id="full" aria-label="Full screen" title="Full screen (F)"><svg viewBox="0 0 24 24"><path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/></svg></button>
        <span class="tag glass ov" id="tag" hidden></span>
        <span class="hint ov" id="hint" hidden></span>
        <div class="pop" id="pop" hidden>
          <div class="pophd"><b id="popat"></b><span id="popwhat"></span></div>
          <textarea id="poptx" rows="3" maxlength="600" placeholder="What should change here?"></textarea>
          <div class="popft"><button class="g sm" id="popno" type="button">Cancel</button><button class="b sm" id="popok" type="button">Add</button></div>
        </div>
        <div class="obar ov" id="obar">
          <button class="round" id="opp" aria-label="Play"><svg viewBox="0 0 24 24" id="oppi"><path d="M7 4.5l13 7.5-13 7.5z"/></svg></button>
          <div class="oprog" id="oprog"><div id="ofill"></div></div>
          <span class="otc" id="otc"></span>
        </div>
      </div>
    </div>
    <aside class="side" aria-label="Notes and the plan">
      <div class="tabs" role="tablist">
        <button class="tab" role="tab" id="tabNotes" aria-selected="true">Notes <b id="count" hidden></b></button>
        <button class="tab" role="tab" id="tabPlan" aria-selected="false" hidden>Plan</button>
        <span class="sp"></span>
        <button class="g sm" id="clear" hidden>Clear</button>
      </div>
      <div class="pane" id="paneNotes">
        <div class="list" id="list"></div>
        <form class="whole" id="wholeform" autocomplete="off">
          <label class="lab" for="whole">About the whole film</label>
          <div class="wrow"><textarea id="whole" rows="1" placeholder="Pace, music, mood: Enter adds it"></textarea><button class="b sm" type="submit">Add</button></div>
        </form>
      </div>
      <div class="pane plan" id="panePlan" hidden></div>
    </aside>
    <section class="deck" aria-label="Timeline">
      <div class="ctl">
        <button class="pp" id="pp" aria-label="Play"><svg viewBox="0 0 24 24" id="ppi"><path d="M7 4.5l13 7.5-13 7.5z"/></svg></button>
        <span class="tc" id="tc">0:00.0 <span>/ 0:00.0</span></span>
        <span class="nowscene" id="nowscene"></span>
        <span class="sound"><button class="g ic" id="mute" aria-label="Mute" aria-pressed="false" title="Sound (M)"><svg viewBox="0 0 24 24" id="mutei"></svg></button><input type="range" id="vol" min="0" max="1" step="0.05" value="1" aria-label="Volume"></span>
        <button class="g rate" id="rate" title="Playback speed">1×</button>
      </div>
      <div class="tl" id="tl" role="slider" aria-label="Timeline" tabindex="0" aria-valuemin="0">
        <div class="strip" id="strip">
          <canvas id="stripc"></canvas>
          <div class="clips" id="clips"></div>
          <div class="sel" id="sel" hidden><div class="dim l" id="dimL"></div><div class="dim r" id="dimR"></div><div class="win" id="win"><span class="hd s" id="hS" title="Start"></span><span class="hd e" id="hE" title="End"></span></div></div>
        </div>
        <canvas class="wave" id="wave"></canvas>
        <div class="head" id="head"></div>
      </div>
      <div class="chips" id="chips" hidden></div>
      <form class="compose" id="compose" autocomplete="off">
        <span class="at" id="at">0:00.0</span>
        <input id="say" maxlength="600" placeholder="Pause anywhere and write what to change here, then press Enter">
        <button class="b" id="add" type="submit">Add</button>
      </form>
      <div class="keys"><kbd>Space</kbd> play · <kbd>←</kbd> <kbd>→</kbd> a frame (<kbd>Shift</kbd> a second) · <kbd>Enter</kbd> a note here · <kbd>C</kbd> comment on the frame · <kbd>R</kbd> clip a stretch · <kbd>M</kbd> sound · <kbd>F</kbd> full screen</div>
    </section>
  </section>

</main>
<script>
const D = %DATA%;
const $ = id => document.getElementById(id);
const root = document.documentElement;
const v = $('v'), stage = $('stage'), film = $('film'), amb = $('amb'), tl = $('tl'), wave = $('wave'), stripc = $('stripc'), say = $('say');
root.style.setProperty('--thw', D.height > D.width ? '84px' : '150px');
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const fmt = t => { t = Math.max(0, t); const m = Math.floor(t / 60), s = t - m * 60; return m + ':' + (s < 10 ? '0' : '') + s.toFixed(1); };
const clamp = (x, a, b) => Math.min(Math.max(x, a), b);
const r4 = x => Math.round(x * 10000) / 10000;
let length = D.duration || 1;
const sceneAt = t => { let s = null; for (const x of D.scenes) if (t >= x.from - 1e-6) s = x; return s; };
const where = t => { const s = sceneAt(t); return s ? `${s.name}, ${(t - s.from).toFixed(1)} s in` : ''; };
const sayHint = matchMedia('(max-width: 699px)').matches ? 'A note at this moment' : say.placeholder;
say.placeholder = sayHint;

// ---- light or dark: the system's, unless the person picks ----
try { const th = localStorage.getItem('blaqreel-review-theme'); if (th === 'light' || th === 'dark') root.dataset.theme = th; } catch (e) {}
const darkMq = matchMedia('(prefers-color-scheme: dark)');
const isDark = () => root.dataset.theme ? root.dataset.theme === 'dark' : darkMq.matches;
const sun = '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>';
const moon = '<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/>';
function drawTheme() { $('themei').innerHTML = isDark() ? sun : moon; $('theme').setAttribute('aria-label', isDark() ? 'Light page' : 'Dark page'); }
function repaint() { drawTheme(); drawStrip(); drawWave(); }
$('theme').addEventListener('click', () => {
  root.dataset.theme = isDark() ? 'light' : 'dark';
  try { localStorage.setItem('blaqreel-review-theme', root.dataset.theme); } catch (e) {}
  repaint();
});
if (darkMq.addEventListener) darkMq.addEventListener('change', repaint);

const meta = [];
meta.push(`<span class="kind${D.isFinal ? ' final' : ''}">${D.video ? (D.isFinal ? 'the film' : 'draft') : 'no render yet'}</span>`);
meta.push(`<span>${fmt(D.duration)}</span>`);
meta.push(`<span>${D.width}×${D.height}</span>`);
if (D.scenes.length) meta.push(`<span>${D.scenes.length} scene${D.scenes.length == 1 ? '' : 's'}</span>`);
if (D.made) meta.push(`<span>rendered ${esc(D.made)}</span>`);
$('meta').innerHTML = meta.join('');

// ---- the plan the script opens with ----
const plan = D.plan;
const acts = (plan && plan.acts) || [];
const hasPlan = !!(plan && (plan.idea || plan.hook || plan.thread || acts.length));
$('tabPlan').hidden = !hasPlan;
if (hasPlan) {
  $('panePlan').innerHTML = [['The idea', plan.idea], ['The first moment', plan.hook], ['What travels through', plan.thread]]
    .filter(([, x]) => x).map(([k, x]) => `<div><span class="lab">${k}</span><p>${esc(x)}</p></div>`).join('') +
    (acts.length ? `<div><span class="lab">The acts</span>${acts.map((a, i) => `<button class="arow" data-i="${i}"><b>${esc(a.name)}</b><small>${fmt(a.from)}–${fmt(a.to)}</small></button>`).join('')}</div>` : '');
  for (const b of $('panePlan').querySelectorAll('.arow')) b.addEventListener('click', () => seek(acts[+b.dataset.i].from, false));
}
function tab(which) {
  const notes = which === 'notes';
  $('tabNotes').setAttribute('aria-selected', String(notes));
  $('tabPlan').setAttribute('aria-selected', String(!notes));
  $('paneNotes').hidden = !notes;
  $('panePlan').hidden = notes;
}
$('tabNotes').addEventListener('click', () => tab('notes'));
$('tabPlan').addEventListener('click', () => tab('plan'));
function drawActs() {
  $('chips').hidden = !acts.length;
  $('chips').innerHTML = acts.map((a, i) => `<button class="chip" data-i="${i}">${esc(a.name)} <small>${fmt(a.from)}–${fmt(Math.min(a.to, length))}</small></button>`).join('');
  for (const b of $('chips').children) b.addEventListener('click', () => seek(acts[+b.dataset.i].from, false));
}

// ---- notes, kept in the browser: a list for each render ----
const key = 'blaqreel.review.' + D.app + '.' + D.film;
let store = { rounds: {} };
try { const s = JSON.parse(localStorage.getItem(key) || 'null'); if (s && s.rounds) store = s; } catch (e) {}
const round = store.rounds[D.version] || (store.rounds[D.version] = { made: D.made, at: Date.now(), notes: [], wholes: [] });
// Notes about the whole film, each added with Enter (a page from before
// kept them as one text).
const wholesOf = r => r.wholes || (r.whole && r.whole.trim() ? [{ id: 'w0', text: r.whole.trim() }] : []);
round.wholes = wholesOf(round);
delete round.whole;
const prev = Object.entries(store.rounds).filter(([k]) => k !== D.version).sort((a, b) => (b[1].at || 0) - (a[1].at || 0))[0];
function save() {
  const keep = Object.entries(store.rounds).sort((a, b) => (b[1].at || 0) - (a[1].at || 0)).slice(0, 6);
  store.rounds = Object.fromEntries(keep);
  if (!store.rounds[D.version]) store.rounds[D.version] = round;
  try { localStorage.setItem(key, JSON.stringify(store)); } catch (e) {}
}
const wholeBox = $('whole');
const fitWhole = () => { wholeBox.style.height = 'auto'; wholeBox.style.height = Math.min(140, wholeBox.scrollHeight + 2) + 'px'; };
wholeBox.value = round.wholeDraft || '';
fitWhole();
wholeBox.addEventListener('input', () => { round.wholeDraft = wholeBox.value; save(); fitWhole(); });
wholeBox.addEventListener('keydown', e => {
  if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) { e.preventDefault(); addWhole(); }
});
$('wholeform').addEventListener('submit', e => { e.preventDefault(); addWhole(); });
function addWhole() {
  const text = wholeBox.value.trim();
  if (!text) return false;
  round.wholes.push({ id: 'w' + Date.now() + Math.random(), text });
  wholeBox.value = '';
  round.wholeDraft = '';
  save();
  fitWhole();
  drawNotes();
  return true;
}
function wholeRow(w, old) {
  const el = document.createElement('div');
  el.className = 'note';
  el.dataset.id = w.id;
  el.innerHTML = `<span class="no all">Film</span><span class="sc wide">About the whole film</span>` +
    `<div class="tx"${old ? '' : ' contenteditable="plaintext-only" spellcheck="true"'}>${esc(w.text)}</div>` +
    (old ? '' : '<button class="x" aria-label="Delete note" title="Delete">×</button>');
  if (!old) {
    const tx = el.querySelector('.tx');
    tx.addEventListener('input', () => { w.text = tx.innerText.trim(); save(); });
    tx.addEventListener('keydown', e => { if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); tx.blur(); } });
    el.querySelector('.x').addEventListener('click', () => {
      round.wholes = round.wholes.filter(x => x !== w); save(); drawNotes();
    });
  }
  return el;
}
const sorted = () => [...round.notes].sort((a, b) => a.t - b.t);
const when = n => n.end ? `${fmt(n.t)}–${fmt(n.end)}` : fmt(n.t);

function noteRow(n, i, old) {
  const el = document.createElement('div');
  el.className = 'note';
  el.dataset.id = n.id;
  const place = n.x == null ? '' : (n.w ? ' · a box on the frame' : ' · on the frame');
  el.innerHTML = `<span class="no">${old ? '' : i}</span><button class="t" title="Go to it">${when(n)}</button><span class="sc">${esc(where(n.t))}${place}</span>` +
    `<div class="tx"${old ? '' : ' contenteditable="plaintext-only" spellcheck="true"'}>${esc(n.text)}</div>` +
    (old ? '' : '<button class="x" aria-label="Delete note" title="Delete">×</button>');
  el.querySelector('.t').addEventListener('click', () => seek(n.t, n.x == null));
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
  const notes = sorted(), all = notes.length + round.wholes.length;
  $('count').hidden = !all;
  $('count').textContent = all;
  $('clear').hidden = !all;
  if (!all) {
    const p = document.createElement('div');
    p.className = 'none';
    p.innerHTML = D.video
      ? 'Play the film. Where something should change, pause and write it in the box under the timeline: the note is pinned to that moment.<br><br><b>Comment on the frame</b> (the speech bubble, or C): click a spot or drag a box over what you mean.<br><b>Clip a stretch</b> (the brackets, or R): drag the green and red handles on the strip for a note about a stretch.'
      : 'Notes open once there is a render to watch.';
    list.appendChild(p);
  }
  notes.forEach((n, i) => list.appendChild(noteRow(n, i + 1, false)));
  for (const w of round.wholes) list.appendChild(wholeRow(w, false));
  const before = prev ? [...(prev[1].notes || [])].sort((a, b) => a.t - b.t) : [], beforeWholes = prev ? wholesOf(prev[1]) : [];
  if (before.length + beforeWholes.length) {
    const d = document.createElement('details');
    d.className = 'last';
    d.innerHTML = `<summary>Last round's notes (${before.length + beforeWholes.length}${prev[1].made ? ', render of ' + esc(prev[1].made) : ''})</summary>`;
    for (const n of before) d.appendChild(noteRow(n, 0, true));
    for (const w of beforeWholes) d.appendChild(wholeRow(w, true));
    list.appendChild(d);
  }
  drawPins();
  drawMarks(true);
  lit();
}
function focusNote(n) {
  tab('notes');
  const el = $('list').querySelector(`.note[data-id="${n.id}"]`);
  if (!el) return;
  el.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
  el.classList.add('flash');
  setTimeout(() => el.classList.remove('flash'), 1400);
}
$('clear').addEventListener('click', () => {
  if (!confirm('Delete every note on this render?')) return;
  round.notes = []; round.wholes = []; round.wholeDraft = ''; wholeBox.value = ''; fitWhole(); save(); drawNotes();
});

// ---- the player ----
const fps = D.fps || 30;
let current = D.video;
if (D.video) {
  v.hidden = false;
  v.src = D.video;
  v.addEventListener('loadedmetadata', () => { if (isFinite(v.duration) && v.duration > 0) length = v.duration; layout(); tick(); drawBands(); drawActs(); drawPins(); drawStrip(); });
  v.addEventListener('loadeddata', paintAmb);
} else {
  $('empty').hidden = false;
  for (const id of ['big', 'shapes', 'tools', 'full', 'film']) $(id).hidden = true;
  $('cmd').textContent = D.command;
  for (const id of ['pp', 'say', 'add', 'rate', 'mute', 'vol']) $(id).disabled = true;
}
const now = () => (D.video ? v.currentTime : 0);
function seek(t, play) {
  if (!D.video) return;
  v.currentTime = Math.min(Math.max(0, t), Math.max(0, length - 0.001));
  if (play) v.play();
  tick();
}
function toggle() {
  if (!D.video) return;
  if (v.paused && mode === 'clip' && range && (now() < range.a || now() >= range.b - 0.05)) v.currentTime = range.a;
  v.paused ? v.play() : v.pause();
}
stage.addEventListener('click', e => {
  if (mode === 'pin' || e.target.closest('.ov,.pop,.mark')) return;
  toggle();
});
$('pp').addEventListener('click', toggle);
$('opp').addEventListener('click', e => { e.stopPropagation(); toggle(); });
const playIcon = '<path d="M7 4.5l13 7.5-13 7.5z"/>', pauseIcon = '<path d="M6 4h4v16H6zM14 4h4v16h-4z"/>';
v.addEventListener('play', () => {
  $('ppi').innerHTML = $('oppi').innerHTML = pauseIcon; $('pp').setAttribute('aria-label', 'Pause');
  stage.classList.add('playing', 'started'); wake(); loop();
});
v.addEventListener('pause', () => {
  $('ppi').innerHTML = $('oppi').innerHTML = playIcon; $('pp').setAttribute('aria-label', 'Play');
  stage.classList.remove('playing'); wake(); tick();
});
v.addEventListener('seeked', () => { tick(); paintAmb(); });
const rates = [1, 0.5, 0.25];
$('rate').addEventListener('click', () => {
  const r = rates[(rates.indexOf(v.playbackRate) + 1) % rates.length] || 1;
  v.playbackRate = r; $('rate').textContent = r + '×';
});
function loop() { tick(); if (!v.paused) requestAnimationFrame(loop); }
// Controls over the film fade while it plays and the pointer rests.
let idleT = 0;
function wake() {
  stage.classList.remove('idle');
  clearTimeout(idleT);
  idleT = setTimeout(() => { if (!v.paused && mode !== 'pin' && $('pop').hidden) stage.classList.add('idle'); }, 2200);
}
stage.addEventListener('pointermove', wake);
stage.addEventListener('pointerdown', wake);

// ---- the stage's shape: the film kept whole inside it ----
const SHAPES = [['16:9', 16, 9], ['9:16', 9, 16], ['4:5', 4, 5], ['1:1', 1, 1]];
let own = SHAPES.find(([, w, h]) => Math.abs(w / h - D.width / D.height) < 0.01);
const shapes = own ? SHAPES : [...SHAPES, [`${D.width}:${D.height}`, D.width, D.height]];
own = own || shapes[shapes.length - 1];
const exportsOf = D.shapes || {};
let shape = null;
try { const s = localStorage.getItem('blaqreel-review-shape'); shape = shapes.find(x => x[0] === s) || null; } catch (e) {}
// A wide page opens on 16:9, where a film of any shape plays; a narrow
// one, where the film sits over the notes, on the film's own shape.
if (!shape || !D.video) shape = !D.video || innerWidth < 1000 ? own : shapes[0];
$('shapes').innerHTML = shapes.map(([k]) => {
  const tip = k === own[0] ? "The film's own shape" : exportsOf[k] ? `The film's ${k} export` : `The film kept whole in a ${k} frame`;
  return `<button data-k="${k}" aria-pressed="false" title="${tip}">${k}${k === own[0] || exportsOf[k] ? '<i></i>' : ''}</button>`;
}).join('');
const filmAspect = () => (v.videoWidth && v.videoHeight ? v.videoWidth / v.videoHeight : D.width / D.height);
function useSrc(src) {
  if (!D.video || !src || src === current) return;
  const t = v.currentTime, playing = !v.paused, rate = v.playbackRate;
  current = src;
  v.src = src;
  v.addEventListener('loadedmetadata', () => { v.currentTime = Math.min(t, v.duration || t); v.playbackRate = rate; if (playing) v.play(); layout(); }, { once: true });
}
function setShape(k, keep) {
  shape = shapes.find(x => x[0] === k) || shape;
  stage.style.setProperty('--sw', shape[1]);
  stage.style.setProperty('--shh', shape[2]);
  for (const b of $('shapes').children) b.setAttribute('aria-pressed', String(b.dataset.k === shape[0]));
  const ex = shape !== own && exportsOf[shape[0]];
  useSrc(ex || D.video);
  const tag = $('tag');
  tag.textContent = ex ? `The ${shape[0]} export` : shape === own ? '' : `${own[0]} film in a ${shape[0]} frame`;
  tag.title = ex ? '' : 'An export in this shape keeps the whole film and grows its ground round it; the blur stands in for that ground.';
  tag.hidden = !tag.textContent;
  if (keep) try { localStorage.setItem('blaqreel-review-shape', shape[0]); } catch (e) {}
  layout();
}
for (const b of $('shapes').children) b.addEventListener('click', e => { e.stopPropagation(); setShape(b.dataset.k, true); });
function layout() {
  const W = stage.clientWidth, H = stage.clientHeight;
  if (!W || !H) return;
  const a = filmAspect();
  let w = W, h = W / a;
  if (h > H) { h = H; w = H * a; }
  film.style.width = w + 'px';
  film.style.height = h + 'px';
  stage.classList.toggle('fills', W - w < 2 && H - h < 2);
  const ah = Math.max(8, Math.round(48 * H / W));
  if (amb.height !== ah) amb.height = ah;
  paintAmb();
}
// The space round the film: its own picture, blurred, standing in for the
// ground an export grows round it.
function paintAmb() {
  if (!D.video || stage.classList.contains('fills') || v.readyState < 2 || !v.videoWidth) return;
  const c = amb.getContext('2d'), cw = amb.width, ch = amb.height, vw = v.videoWidth, vh = v.videoHeight;
  const cover = Math.max(cw / vw, ch / vh), fit = Math.min(cw / vw, ch / vh);
  try {
    c.drawImage(v, (cw - vw * cover) / 2, (ch - vh * cover) / 2, vw * cover, vh * cover);
    c.drawImage(v, (cw - vw * fit) / 2, (ch - vh * fit) / 2, vw * fit, vh * fit);
  } catch (e) {}
}
if (window.ResizeObserver) new ResizeObserver(layout).observe(stage);

// ---- the sound and the full screen ----
// The level is kept for every review page in this browser. iPhones and
// iPads leave the level to their own buttons, so only mute shows there.
const vol = $('vol'), mute = $('mute');
const speaker = '<path d="M3 9h4l5-4v14l-5-4H3z"/>';
const soundOn = '<path d="M15.5 8.5a5 5 0 0 1 0 7M18 6a8.5 8.5 0 0 1 0 12"/>';
const soundOff = '<path d="M16 9.5l5 5M21 9.5l-5 5"/>';
const levels = (() => { try { v.volume = 0.5; const ok = Math.abs(v.volume - 0.5) < 0.01; v.volume = 1; return ok; } catch (e) { return false; } })();
if (!levels) vol.hidden = true;
try {
  const kept = JSON.parse(localStorage.getItem('blaqreel-review-sound') || 'null');
  if (kept) { if (levels && kept.volume >= 0 && kept.volume <= 1) v.volume = kept.volume; v.muted = !!kept.muted; }
} catch (e) {}
const silent = () => v.muted || v.volume === 0;
function drawSound() {
  $('mutei').innerHTML = speaker + (silent() ? soundOff : soundOn);
  mute.setAttribute('aria-label', silent() ? 'Sound on' : 'Mute');
  mute.setAttribute('aria-pressed', String(silent()));
  vol.value = String(v.muted ? 0 : v.volume);
}
function muteToggle() {
  if (!D.video) return;
  if (silent()) { v.muted = false; if (v.volume === 0) v.volume = 1; } else v.muted = true;
}
mute.addEventListener('click', muteToggle);
vol.addEventListener('input', () => { v.volume = Number(vol.value); v.muted = v.volume === 0; });
v.addEventListener('volumechange', () => {
  drawSound();
  try { localStorage.setItem('blaqreel-review-sound', JSON.stringify({ volume: v.volume, muted: v.muted })); } catch (e) {}
});
drawSound();
const fsEl = () => document.fullscreenElement || document.webkitFullscreenElement;
function fullToggle() {
  if (!D.video) return;
  if (fsEl()) (document.exitFullscreen || document.webkitExitFullscreen).call(document);
  else if (stage.requestFullscreen) stage.requestFullscreen();
  else if (stage.webkitRequestFullscreen) stage.webkitRequestFullscreen();
  else if (v.webkitEnterFullscreen) v.webkitEnterFullscreen();
}
const fsChange = () => { stage.classList.toggle('fs', fsEl() === stage); layout(); };
document.addEventListener('fullscreenchange', fsChange);
document.addEventListener('webkitfullscreenchange', fsChange);
$('full').addEventListener('click', e => { e.stopPropagation(); fullToggle(); });
$('oprog').addEventListener('click', e => { e.stopPropagation(); const r = $('oprog').getBoundingClientRect(); seek(clamp((e.clientX - r.left) / r.width, 0, 1) * length); });

// ---- tools: watch, comment on the frame, clip a stretch ----
let mode = 'watch', range = null, pending = null, drag = null;
function setMode(m) {
  if (!D.video) return;
  if (m === mode && m !== 'watch') m = 'watch';
  mode = m;
  for (const [id, k] of [['tWatch', 'watch'], ['tPin', 'pin'], ['tClip', 'clip']]) $(id).setAttribute('aria-pressed', String(k === mode));
  stage.classList.toggle('pinning', mode === 'pin');
  closePop();
  const hint = $('hint');
  hint.hidden = mode !== 'pin';
  hint.textContent = 'Click the spot you mean, or drag a box round it · Esc to stop';
  if (mode === 'pin') { v.pause(); wake(); }
  if (mode === 'clip') {
    const t = now();
    range = { a: clamp(t, 0, Math.max(0, length - 0.3)), b: Math.min(length, t + 3) };
    if (range.b - range.a < 0.3) range.a = Math.max(0, range.b - 3);
    say.placeholder = 'What should change in this stretch?';
  } else {
    range = null;
    say.placeholder = sayHint;
  }
  drawSel();
  updateAt();
}
$('tWatch').addEventListener('click', e => { e.stopPropagation(); setMode('watch'); });
$('tPin').addEventListener('click', e => { e.stopPropagation(); setMode('pin'); });
$('tClip').addEventListener('click', e => { e.stopPropagation(); setMode('clip'); });

const frac = e => { const r = film.getBoundingClientRect(); return { x: clamp((e.clientX - r.left) / r.width, 0, 1), y: clamp((e.clientY - r.top) / r.height, 0, 1) }; };
film.addEventListener('pointerdown', e => {
  if (mode !== 'pin' || !D.video || e.target.closest('.mark:not(.draft)')) return;
  e.preventDefault();
  e.stopPropagation();
  $('pop').hidden = true;
  film.setPointerCapture(e.pointerId);
  const p = frac(e);
  drag = { from: p, to: p };
  pending = { x: p.x, y: p.y };
  drawDraft();
});
film.addEventListener('pointermove', e => {
  if (!drag) return;
  drag.to = frac(e);
  const r = film.getBoundingClientRect(), { from, to } = drag;
  const box = Math.abs(to.x - from.x) * r.width > 12 || Math.abs(to.y - from.y) * r.height > 12;
  pending = box ? { x: Math.min(from.x, to.x), y: Math.min(from.y, to.y), w: Math.abs(to.x - from.x), h: Math.abs(to.y - from.y) } : { x: from.x, y: from.y };
  drawDraft();
});
const endDrag = () => { if (!drag) return; drag = null; openPop(); };
film.addEventListener('pointerup', endDrag);
film.addEventListener('pointercancel', endDrag);
function drawDraft() {
  for (const el of $('marks').querySelectorAll('.draft')) el.remove();
  if (pending) $('marks').appendChild(markEl(pending, '+', true));
}
function openPop() {
  if (!pending) return;
  const pop = $('pop');
  pop.hidden = false;
  $('popat').textContent = fmt(now());
  $('popwhat').textContent = pending.w ? 'a box on the frame' : 'a spot on the frame';
  const sr = stage.getBoundingClientRect(), fr = film.getBoundingClientRect();
  const pw = Math.min(280, sr.width - 24);
  pop.style.width = pw + 'px';
  const right = fr.left - sr.left + (pending.x + (pending.w || 0)) * fr.width + (pending.w ? 14 : 40);
  const left = fr.left - sr.left + pending.x * fr.width - pw - 14;
  const x = right + pw <= sr.width - 12 ? right : left >= 12 ? left : (sr.width - pw) / 2;
  const y = fr.top - sr.top + pending.y * fr.height - 20;
  pop.style.left = x + 'px';
  pop.style.top = clamp(y, 12, Math.max(12, sr.height - pop.offsetHeight - 12)) + 'px';
  $('poptx').value = '';
  setTimeout(() => $('poptx').focus(), 0);
}
function closePop() { $('pop').hidden = true; pending = null; drag = null; drawDraft(); }
function addPinNote() {
  const text = $('poptx').value.trim();
  if (!text || !pending) return;
  const n = { id: Date.now() + Math.random(), t: Math.round(now() * 100) / 100, text, x: r4(pending.x), y: r4(pending.y) };
  if (pending.w) { n.w = r4(pending.w); n.h = r4(pending.h); }
  round.notes.push(n);
  save();
  setMode('watch');
  drawNotes();
}
$('popno').addEventListener('click', e => { e.stopPropagation(); setMode('watch'); });
$('popok').addEventListener('click', e => { e.stopPropagation(); addPinNote(); });
$('pop').addEventListener('click', e => e.stopPropagation());
$('pop').addEventListener('pointerdown', e => e.stopPropagation());
$('poptx').addEventListener('keydown', e => {
  e.stopPropagation();
  if (e.key === 'Enter' && !e.shiftKey) { e.preventDefault(); addPinNote(); }
  else if (e.key === 'Escape') { e.preventDefault(); setMode('watch'); }
});
function markEl(n, label, draft) {
  const el = document.createElement('div');
  el.className = 'mark ' + (n.w ? 'bx' : 'pt') + (draft ? ' draft' : '');
  el.style.left = n.x * 100 + '%';
  el.style.top = n.y * 100 + '%';
  if (n.w) { el.style.width = n.w * 100 + '%'; el.style.height = n.h * 100 + '%'; }
  el.innerHTML = `<span class="mk">${label}</span>`;
  if (!draft) {
    el.title = n.text;
    el.addEventListener('click', e => { e.stopPropagation(); focusNote(n); });
  }
  return el;
}
// A note made on the frame shows there while the film is at its moment.
let markKey = null;
function drawMarks(force) {
  const t = now();
  const show = sorted().map((n, i) => [n, i + 1]).filter(([n]) => n.x != null && (n.end ? t >= n.t - 0.05 && t <= n.end + 0.05 : Math.abs(t - n.t) < 0.6));
  const k = show.map(([n, i]) => n.id + ':' + i).join(',');
  if (!force && k === markKey) return;
  markKey = k;
  for (const el of $('marks').querySelectorAll('.mark:not(.draft)')) el.remove();
  for (const [n, i] of show) $('marks').appendChild(markEl(n, i, false));
}

// The stretch a clip note covers: green at its start, red at its end.
function drawSel() {
  $('sel').hidden = !range;
  if (!range) return;
  const a = range.a / length * 100, b = range.b / length * 100;
  $('dimL').style.width = a + '%';
  $('dimR').style.left = b + '%';
  $('win').style.left = a + '%';
  $('win').style.width = (b - a) + '%';
  updateAt();
}
for (const [id, end] of [['hS', 'a'], ['hE', 'b']]) {
  const h = $(id);
  h.addEventListener('pointerdown', e => {
    e.stopPropagation();
    e.preventDefault();
    h.setPointerCapture(e.pointerId);
    v.pause();
    const move = ev => {
      const t = timeAt(ev.clientX);
      if (end === 'a') range.a = clamp(t, 0, range.b - 0.3);
      else range.b = clamp(t, range.a + 0.3, length);
      drawSel();
      seek(range[end]);
    };
    const up = () => { h.removeEventListener('pointermove', move); h.removeEventListener('pointerup', up); h.removeEventListener('pointercancel', up); };
    h.addEventListener('pointermove', move);
    h.addEventListener('pointerup', up);
    h.addEventListener('pointercancel', up);
  });
}
function updateAt() {
  if (document.activeElement === say && mode !== 'clip') return;
  $('at').innerHTML = mode === 'clip' && range ? `<span class="s">${fmt(range.a)}</span>–<span class="e">${fmt(range.b)}</span>` : fmt(now());
}

// ---- the timeline: the film's strip, its scenes, the sound, the notes ----
const peaks = D.peaks && D.peaks.length ? D.peaks : null;
const css = name => getComputedStyle(root).getPropertyValue(name).trim();
function fitCanvas(cv) {
  const w = cv.clientWidth, h = cv.clientHeight, dpr = window.devicePixelRatio || 1;
  if (cv.width !== Math.round(w * dpr) || cv.height !== Math.round(h * dpr)) { cv.width = Math.round(w * dpr); cv.height = Math.round(h * dpr); }
  const c = cv.getContext('2d');
  c.setTransform(dpr, 0, 0, dpr, 0, 0);
  c.clearRect(0, 0, w, h);
  return [c, w, h];
}
function drawWave() {
  const [c, w, h] = fitCanvas(wave);
  const played = (now() / length) * w;
  const bar = 2, gap = 1, n = Math.max(1, Math.floor(w / (bar + gap)));
  const on = css('--accent'), off = css('--wave');
  for (let i = 0; i < n; i++) {
    const x = i * (bar + gap);
    const p = peaks ? peaks[Math.min(peaks.length - 1, Math.floor((i / n) * peaks.length))] : 0.3;
    const bh = Math.max(2, p * (h - 2));
    c.fillStyle = x + bar <= played ? on : off;
    c.fillRect(x, (h - bh) / 2, bar, bh);
  }
}
const S = D.strip;
let sprite = null;
if (D.video && S) { sprite = new Image(); sprite.onload = drawStrip; sprite.src = S.src; }
const frameOf = t => clamp(Math.round(t / S.every), 0, S.count - 1);
function roundRect(c, x, y, w, h, r) {
  r = Math.min(r, w / 2, h / 2);
  c.beginPath();
  c.moveTo(x + r, y);
  c.arcTo(x + w, y, x + w, y + h, r);
  c.arcTo(x + w, y + h, x, y + h, r);
  c.arcTo(x, y + h, x, y, r);
  c.arcTo(x, y, x + w, y, r);
  c.closePath();
}
const parts = () => (D.scenes.length ? D.scenes : [{ name: '', from: 0, to: length }]);
function drawStrip() {
  const [c, w, h] = fitCanvas(stripc);
  if (!w) return;
  const ps = parts(), gap = 3, tw = h * D.width / D.height, fill = css('--raise');
  const ready = sprite && sprite.complete && sprite.naturalWidth;
  ps.forEach((s, i) => {
    const x0 = s.from / length * w + (i ? gap / 2 : 0);
    const x1 = Math.min(s.to, length) / length * w - (i < ps.length - 1 ? gap / 2 : 0);
    if (x1 - x0 < 1) return;
    c.save();
    roundRect(c, x0, 0, x1 - x0, h, 9);
    c.fillStyle = fill;
    c.fill();
    c.clip();
    if (ready) {
      for (let x = x0; x < x1; x += tw) {
        const k = frameOf(clamp((x + tw / 2) / w * length, 0, length));
        c.drawImage(sprite, (k % S.cols) * S.w, Math.floor(k / S.cols) * S.h, S.w, S.h, x, 0, tw, h);
      }
    }
    c.restore();
  });
}
function drawBands() {
  const clips = $('clips');
  clips.innerHTML = '';
  parts().forEach((s, i) => {
    if (!s.name) return;
    const b = document.createElement('div');
    b.className = 'clip';
    b.dataset.i = i;
    b.style.left = `calc(${s.from / length * 100}% + ${i ? 1.5 : 0}px)`;
    b.style.width = `calc(${Math.max(0, Math.min(s.to, length) - s.from) / length * 100}% - 3px)`;
    b.title = `${s.name} · ${fmt(s.from)}–${fmt(s.to)}`;
    b.innerHTML = `<span>${esc(s.name)}</span>`;
    clips.appendChild(b);
  });
  fitBands();
}
// A clip shows its scene's name only where it has room for it.
function fitBands() { for (const b of $('clips').children) b.firstChild.hidden = b.clientWidth < 54; }
let bubble = null, bubbleFor = null;
function drawPins() {
  for (const p of tl.querySelectorAll('.pin,.rng')) p.remove();
  const add = (n, cls, label) => {
    if (n.end) {
      const r = document.createElement('div');
      r.className = 'rng';
      r.style.left = (n.t / length * 100) + '%';
      r.style.width = (Math.max(0, n.end - n.t) / length * 100) + '%';
      tl.appendChild(r);
    }
    const p = document.createElement('button');
    p.className = 'pin' + (cls ? ' ' + cls : '');
    p.style.left = (n.t / length * 100) + '%';
    p.textContent = label;
    p.title = `${when(n)} ${n.text}`;
    p.setAttribute('aria-label', `Note at ${when(n)}: ${n.text}`);
    p.addEventListener('pointerdown', e => e.stopPropagation());
    p.addEventListener('click', e => { e.stopPropagation(); seek(n.t, false); showBubble(n); if (!cls) focusNote(n); });
    p.addEventListener('pointerenter', () => showBubble(n));
    p.addEventListener('pointerleave', () => hideBubble(n));
    tl.appendChild(p);
  };
  if (prev && prev[1].notes) for (const n of prev[1].notes) add(n, 'old', '');
  sorted().forEach((n, i) => add(n, '', i + 1));
}
function place(el, t) {
  const w = tl.clientWidth, half = el.offsetWidth / 2;
  el.style.left = Math.min(Math.max(0, t / length * w - half), Math.max(0, w - 2 * half)) + 'px';
}
function showBubble(n) {
  hideBubble();
  bubble = document.createElement('div');
  bubble.className = 'bubble';
  bubble.innerHTML = `<b>${when(n)}</b>${esc(n.text)}`;
  tl.appendChild(bubble);
  place(bubble, n.t);
  bubbleFor = n;
}
function hideBubble(n) { if (bubble && (!n || bubbleFor === n)) { bubble.remove(); bubble = null; bubbleFor = null; } }

const timeAt = x => { const r = stripc.getBoundingClientRect(); return clamp((x - r.left) / r.width, 0, 1) * length; };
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
  if (e.target && e.target.closest && e.target.closest('.pin,.hd')) { if (hov) { hov.remove(); hov = null; } return; }
  const t = timeAt(e.clientX);
  if (!hov) { hov = document.createElement('div'); hov.className = 'hover'; tl.appendChild(hov); }
  let img = '';
  if (D.stills.length) {
    let best = D.stills[0];
    for (const s of D.stills) if (Math.abs(s.t - t) < Math.abs(best.t - t)) best = s;
    img = `<img src="${esc(best.src)}" alt="">`;
  } else if (sprite && sprite.naturalWidth) {
    const k = frameOf(t), dh = Math.min(150, S.h), sc = dh / S.h;
    img = `<div class="sp" style="width:${S.w * sc}px;height:${dh}px;background-image:url('${esc(S.src)}');background-size:${S.cols * S.w * sc}px auto;background-position:-${(k % S.cols) * S.w * sc}px -${Math.floor(k / S.cols) * S.h * sc}px"></div>`;
  }
  const s = sceneAt(t);
  hov.innerHTML = img + `<span>${fmt(t)}${s ? ' · ' + esc(s.name) : ''}</span>`;
  place(hov, t);
}

let lastNow = -1;
function tick() {
  let t = now();
  if (mode === 'clip' && range && !v.paused && t >= range.b) { v.currentTime = range.a; t = range.a; }
  $('tc').innerHTML = `${fmt(t)} <span>/ ${fmt(length)}</span>`;
  const pct = t / length * 100;
  $('head').style.left = pct + '%';
  $('ofill').style.width = pct + '%';
  $('otc').textContent = `${fmt(t)} / ${fmt(length)}`;
  tl.setAttribute('aria-valuemax', length.toFixed(1));
  tl.setAttribute('aria-valuenow', t.toFixed(1));
  tl.setAttribute('aria-valuetext', fmt(t));
  const s = sceneAt(t), si = D.scenes.indexOf(s);
  $('nowscene').textContent = s ? `${s.name} · ${(t - s.from).toFixed(1)} s in` : '';
  for (const b of $('clips').children) b.classList.toggle('on', +b.dataset.i === si);
  let ai = -1;
  acts.forEach((a, i) => { if (t >= a.from - 1e-6) ai = i; });
  for (const b of $('chips').children) b.classList.toggle('on', +b.dataset.i === ai);
  for (const b of $('panePlan').querySelectorAll('.arow')) b.classList.toggle('on', +b.dataset.i === ai);
  updateAt();
  drawWave();
  paintAmb();
  drawMarks(false);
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
    el.classList.toggle('now', !!n && (n.end ? t >= n.t && t <= n.end : Math.abs(n.t - t) < 0.75));
  }
}
function step(dir, second) {
  if (!D.video) return;
  v.pause();
  seek(now() + dir * (second ? 1 : 1 / fps));
}

// ---- writing a note under the timeline: at the moment, or the stretch ----
let resume = false;
say.addEventListener('focus', () => { resume = !v.paused; v.pause(); $('at').textContent = fmt(now()); updateAt(); });
say.addEventListener('blur', updateAt);
$('compose').addEventListener('submit', e => {
  e.preventDefault();
  if (addSay()) { say.blur(); if (resume) v.play(); }
});
function addSay() {
  const text = say.value.trim();
  if (!text || !D.video) return false;
  const n = { id: Date.now() + Math.random(), t: Math.round(now() * 100) / 100, text };
  if (mode === 'clip' && range) { n.t = Math.round(range.a * 100) / 100; n.end = Math.round(range.b * 100) / 100; }
  round.notes.push(n);
  save();
  say.value = '';
  if (mode === 'clip') setMode('watch');
  drawNotes();
  return true;
}
say.addEventListener('keydown', e => { if (e.key === 'Escape') { say.value = ''; say.blur(); if (resume) v.play(); } });

document.addEventListener('keydown', e => {
  const typing = e.target.closest && e.target.closest('input,textarea,[contenteditable]');
  if (typing || e.metaKey || e.ctrlKey || e.altKey) return;
  if (e.key === ' ' || e.key === 'k') { e.preventDefault(); toggle(); }
  else if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { e.preventDefault(); step(e.key === 'ArrowRight' ? 1 : -1, e.shiftKey); }
  else if (e.key === 'Enter') { if (D.video) { e.preventDefault(); say.focus(); } }
  else if (e.key === 'c') setMode('pin');
  else if (e.key === 'r') setMode('clip');
  else if (e.key === 'v' || e.key === 'Escape') setMode('watch');
  else if (e.key === 'm') muteToggle();
  else if (e.key === 'f') fullToggle();
});

// ---- copying every note for the agent ----
const pc = x => Math.round(x * 100);
function placeOf(n) {
  if (n.x == null) return '';
  return n.w
    ? `, a box on the frame from x ${pc(n.x)}% y ${pc(n.y)}% to x ${pc(n.x + n.w)}% y ${pc(n.y + n.h)}%`
    : `, on the frame at x ${pc(n.x)}% y ${pc(n.y)}%`;
}
const oneLine = t => String(t).replace(/\s*\n\s*/g, ' / ');
$('copy').addEventListener('click', () => {
  // Words still in either box go in too: nothing typed is left behind.
  addSay();
  addWhole();
  const notes = sorted(), wholes = round.wholes.filter(w => w.text.trim());
  const head = `Notes on ${D.isFinal ? 'the render' : 'the draft'} of ${D.film}.reel` + (D.made ? ` (rendered ${D.made})` : '') +
    (notes.some(n => n.x != null) ? `; places are shares of the ${D.width}×${D.height} frame from its top left` : '') + ':';
  const lines = notes.map((n, i) => `${i + 1}. ${when(n)} (${where(n.t) || 'film'}${n.end ? ' to ' + (where(n.end) || 'film') : ''})${placeOf(n)}: ${oneLine(n.text)}`);
  for (const w of wholes) lines.push(`- The whole film: ${oneLine(w.text)}`);
  if (notes.length && D.script) lines.push(`To see each moment as it was marked, save these notes to a file and run: dart run blaq_reel review ${D.script} --notes <file>`);
  const txt = lines.length ? [head, ...lines].join('\n') : `No notes on ${D.film}.reel: it is right as it is.`;
  const parts = [];
  if (notes.length) parts.push(`${notes.length} note${notes.length == 1 ? '' : 's'}`);
  if (wholes.length) parts.push(`${wholes.length} on the whole film`);
  const done = parts.length ? `Copied ${parts.join(' + ')}` : 'Copied: no notes';
  const settle = ok => (ok ? tell(done) : openCopy(txt, done));
  // A page served over plain http (another device, over the network) has
  // no clipboard API; the older copy works there from a click.
  if (navigator.clipboard && window.isSecureContext) navigator.clipboard.writeText(txt).then(() => settle(true), () => settle(oldCopy(txt)));
  else settle(oldCopy(txt));
});
function tell(words) {
  const toast = $('toast');
  toast.textContent = words;
  clearTimeout(tell.t);
  tell.t = setTimeout(() => { toast.textContent = ''; }, 3000);
}
// The text sits in a real, full-size box off the screen while it is
// copied: Safari copies nothing from an invisible one-pixel box, yet says
// it did. (The way clipboard.js copies.)
function oldCopy(txt) {
  const ta = document.createElement('textarea');
  ta.value = txt;
  ta.setAttribute('readonly', '');
  ta.style.cssText = 'position:absolute;left:-9999px;top:' + (window.pageYOffset || document.documentElement.scrollTop || 0) + 'px;font-size:12pt;border:0;padding:0;margin:0';
  document.body.appendChild(ta);
  ta.select();
  ta.setSelectionRange(0, ta.value.length);
  let ok = false;
  try { ok = document.execCommand('copy'); } catch (e) {}
  ta.remove();
  try { window.getSelection().removeAllRanges(); } catch (e) {}
  return ok;
}
// When no way of copying works, the notes open in a box to copy by hand,
// closed with its ×, Close, Esc or a click outside it.
let copyDone = '';
function openCopy(txt, done) {
  copyDone = done;
  $('copybox').hidden = false;
  const ta = $('copyfall');
  ta.value = txt;
  ta.focus();
  ta.select();
}
function closeCopy() {
  if ($('copybox').hidden) return;
  $('copybox').hidden = true;
  $('copy').focus();
}
$('copyx').addEventListener('click', closeCopy);
$('copyclose').addEventListener('click', closeCopy);
$('copybox').addEventListener('click', e => { if (e.target === $('copybox')) closeCopy(); });
$('copybox').addEventListener('keydown', e => { if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); closeCopy(); } });
$('copyagain').addEventListener('click', () => {
  const ta = $('copyfall');
  ta.focus();
  ta.select();
  ta.setSelectionRange(0, ta.value.length);
  let ok = false;
  try { ok = document.execCommand('copy'); } catch (e) {}
  if (ok) { closeCopy(); tell(copyDone); } else $('copyhd').textContent = 'Select all and copy';
});

addEventListener('resize', () => { drawWave(); drawStrip(); fitBands(); });
drawTheme();
setShape(shape[0], false);
drawBands();
drawActs();
drawNotes();
drawStrip();
tick();
</script>
</body>
</html>
''';
