// The storyboard as one page that plays. A player at the top runs the
// whole film (play, pause, scrub, each shape), and a numbered panel a shot
// below shows its frame, plays the shot when clicked, and says what
// happens, the camera, the words, the voice, the sounds and how the scene
// ends, with a note. One button copies every note for the agent.
//
// The page plays the script itself (the board's `script`): the camera's
// keys and eases, moves into the screen, the phones' keys and presets, the
// parts that lift and move, the words and their reveals, the app's actions
// drawn on its screen, the joins, and the voice as captions. It is a
// sketch of the motion worked out simply in the browser, not the render.
// Each screen is drawn from the agent's sketch of it in
// `app_reels/screens.json` (its blocks, with their words and widget names)
// when there is one, else as a placeholder with its name.
// Pure Dart: the page is a string.
import 'dart:convert';

import 'board.dart';

/// [board] as a page, for the app [app], its screens drawn from
/// [screens] (`app_reels/screens.json`) when given. [root] is the way from
/// the page's folder to the app's (`../../../` for
/// `app_reels/out/board/`): the player plays the film's music from there.
///
/// [draft] (a `render --draft` of the film, or the film itself when
/// [isFinal]) and [stills] (its stills, each `{t: seconds, src}`), paths
/// from the page's folder, put the app's real frames on the board: the
/// player plays the video, and each panel shows the still nearest its
/// moment. Without them the board draws the film from the script, as
/// before.
String boardPage(
  Board board, {
  required String app,
  Map<String, Object?>? screens,
  String root = '../../../',
  String? draft,
  bool isFinal = false,
  List<Map<String, Object?>> stills = const [],
}) {
  String safe(Object? o) =>
      const JsonEncoder().convert(o).replaceAll('</', r'<\/');
  return _page
      .replaceAll('%TITLE%', _html('${_title(board.film)} storyboard'))
      .replaceAll('%APP%', _html(app))
      .replaceAll('%FILM%', _html(_title(board.film)))
      .replaceAll('%SCREENS%', safe(screens ?? const <String, Object?>{}))
      .replaceAll('%ROOT%', safe(root))
      .replaceAll(
        '%REAL%',
        safe({'draft': draft, 'isFinal': isFinal, 'stills': stills}),
      )
      .replaceAll('%DATA%', safe(board.toJson()));
}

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
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=JetBrains+Mono:wght@400;600&family=Plus+Jakarta+Sans:wght@400;500;600;700;800&display=swap">
<style>
:root{
  --bg:#111113; --panel:#18181B; --raise:#202024; --line:#2A2A2F;
  --fg:#ECECEE; --fg2:#9A9AA2; --fg3:#6E6E76; --accent:#FF6B00; --ok:#22C55E; --butter:#FFD97A;
  --sans:-apple-system,BlinkMacSystemFont,"SF Pro Text","Segoe UI",Roboto,system-ui,sans-serif;
  --mono:Menlo,ui-monospace,"JetBrains Mono",monospace;
  --film:'Plus Jakarta Sans',var(--sans);
  color-scheme:dark;
}
*{box-sizing:border-box}
[hidden]{display:none!important}
body{margin:0;background:var(--bg);color:var(--fg);font:400 14px/1.45 var(--sans)}
.page{max-width:1360px;margin:0 auto;padding:32px max(16px,env(safe-area-inset-right,0px)) 64px max(16px,env(safe-area-inset-left,0px));display:grid;grid-template-columns:minmax(0,1fr);gap:26px}
button{font:inherit;color:inherit;cursor:pointer}
:focus-visible{outline:2px solid var(--accent);outline-offset:2px}
.lab{font:400 11px/1.2 var(--mono);letter-spacing:.13em;text-transform:uppercase;color:var(--fg2)}
header{display:flex;flex-wrap:wrap;gap:20px;align-items:flex-end;justify-content:space-between}
header .tt{display:grid;gap:10px}
h1{font:800 clamp(30px,4.4vw,46px)/1 var(--sans);letter-spacing:-.03em;margin:0}
h1 i{color:var(--accent);font-style:normal}
.meta{display:flex;flex-wrap:wrap;gap:6px}
.meta span{font:400 12px/1 var(--mono);color:var(--fg2);background:var(--raise);border-radius:6px;padding:7px 9px}
.side{display:grid;gap:10px;justify-items:end}
.how{color:var(--fg2);max-width:52ch;margin:0}
.act{display:flex;gap:10px;align-items:center;flex-wrap:wrap;justify-content:flex-end}
.b{background:var(--accent);border:0;border-radius:8px;padding:10px 14px;font-weight:600;color:#fff}
.b:hover{background:#E06000}
.toast{font:400 12px var(--mono);color:var(--ok)}
.seg{display:flex;justify-self:start;background:var(--raise);border-radius:9px;padding:3px;gap:3px}
.seg button{border:0;background:transparent;border-radius:7px;padding:7px 12px;font:600 13px/1 var(--mono);color:var(--fg2)}
.seg button[aria-pressed="true"]{background:var(--accent);color:#fff}

/* the player */
.player{background:var(--panel);border:1px solid var(--line);border-radius:14px;padding:14px;display:grid;grid-template-columns:minmax(0,1fr);gap:12px}
.pv{display:flex;justify-content:center}
.pv .frame{flex:none;width:min(100%,calc(min(64vh,720px)*var(--ar,1.778)));border-radius:10px}
.ctl{display:flex;flex-wrap:wrap;gap:12px;align-items:center}
.tc{font:600 14px/1 var(--mono);font-variant-numeric:tabular-nums}
.nowshot{font:400 13px/1.3 var(--sans);color:var(--fg2)}
.tl{position:relative;height:30px;background:#0F0F11;border-radius:6px;cursor:pointer;overflow:hidden}
.tl .sb{position:absolute;top:3px;bottom:3px;border:1.5px solid var(--accent);background:#1f1409;border-radius:4px;font:600 11px/22px var(--sans);color:var(--fg2);padding:0 6px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.tl .ph-line{position:absolute;top:0;bottom:0;width:2px;background:var(--fg);pointer-events:none}

/* the panels */
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,300px),1fr));gap:14px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:14px;overflow:hidden;display:grid;align-content:start}
.card.on{border-color:var(--accent)}
.scn{display:flex;align-items:center;gap:8px;padding:10px 14px 0;font:400 11px/1.2 var(--mono);letter-spacing:.08em;text-transform:uppercase;color:var(--fg3)}
.scn b{font-weight:600;color:var(--fg2)}
.card.first .scn b{color:var(--accent)}
.scn .sw{margin-left:auto;display:inline-flex;gap:3px}
.scn .sw i{width:11px;height:11px;border-radius:3px;border:1px solid #333;display:block}
.fw{position:relative;padding:10px 10px 0}
.fw .frame{width:100%;border-radius:8px;cursor:pointer}
.badge{position:absolute;left:18px;top:18px;z-index:30;background:rgba(17,17,19,.86);color:#fff;font:600 12px/1 var(--mono);padding:6px 8px;border-radius:6px;pointer-events:none}
.playtag{position:absolute;right:18px;bottom:8px;z-index:30;background:rgba(17,17,19,.86);color:#fff;font:600 11px/1 var(--sans);padding:6px 8px;border-radius:6px;pointer-events:none}
.fw.playing .playtag{background:var(--accent)}
.body{padding:12px 14px 14px;display:grid;gap:9px}
.ht{display:flex;justify-content:space-between;align-items:baseline;gap:8px;flex-wrap:wrap}
.ht h3{font:700 16px/1.25 var(--sans);margin:0}
.tm{font:400 11.5px var(--mono);color:var(--fg2);font-variant-numeric:tabular-nums}
.f{display:grid;grid-template-columns:76px 1fr;gap:10px;font-size:13.5px;line-height:1.45}
.f>span{font:400 10px/1.9 var(--mono);letter-spacing:.12em;text-transform:uppercase;color:var(--fg3)}
.f p{margin:0;color:#d4d4d8}
.f ul{margin:0;padding-left:16px;color:#d4d4d8}
.f .vo{font-style:italic;color:var(--fg)}
.f .os{font-weight:600;color:var(--fg)}
.f .sd{font:400 12px var(--mono);color:var(--fg2)}
.f .jn{font:600 12px var(--mono);color:var(--accent)}
textarea{width:100%;min-height:38px;resize:vertical;background:var(--raise);border:1px solid transparent;border-radius:8px;color:var(--fg);font:400 13px/1.4 var(--sans);padding:8px 10px;margin-top:2px}
textarea:focus{outline:none;border-color:var(--accent)}
.note{color:var(--fg3);font-size:12px;margin:0;max-width:90ch}

/* a frame: the shape's frame, a layer a scene, the film's frame inside */
.frame{position:relative;overflow:hidden;background:#000;container-type:inline-size}
.frame>img.real,.frame>video.real{position:absolute;inset:0;width:100%;height:100%;object-fit:cover;z-index:5;display:block}
.frame .arrows{z-index:6}
.sv{position:absolute;inset:0;overflow:hidden}
.gnd{position:absolute;inset:0;overflow:hidden}
.gnd i{position:absolute;border-radius:50%;filter:blur(7cqw)}
.box{position:absolute;left:50%;top:50%;container-type:inline-size}
.stage{position:absolute;inset:0;perspective:220cqw}
.ph{position:absolute;transform-style:preserve-3d;filter:drop-shadow(0 2cqw 2.6cqw rgba(0,0,0,.24))}
.ph .bd{position:absolute;inset:0;border-radius:12% / 5.7%;background:#141417}
.ph .scr{position:absolute;left:2.9%;right:2.9%;top:1.38%;bottom:1.38%;border-radius:10% / 4.6%;overflow:hidden;container-type:inline-size}
.ph .lifts{position:absolute;left:2.9%;right:2.9%;top:1.38%;bottom:1.38%;container-type:inline-size;pointer-events:none}
.ph .isl{position:absolute;left:37%;right:37%;top:2.3%;height:2.5%;background:#000;border-radius:99px;z-index:3}
.ovl{position:absolute;inset:0;pointer-events:none;--p:calc(100cqw / 393)}
.lifts{--p:calc(100cqw / 393);font-family:var(--film);font-size:calc(var(--p)*15);line-height:1.3}
.wd{position:absolute;transform:translate(-50%,-50%);font-family:var(--film);letter-spacing:-.02em;line-height:1.05;text-align:center;white-space:normal}
.wd .u{display:inline-block;white-space:pre}
.wd .caret{display:inline-block;width:.06em;height:.9em;background:currentColor;margin-left:.04em;vertical-align:-.08em}
.logo{position:absolute;transform:translate(-50%,-50%);display:grid;place-items:center}
.logo svg{width:100%;height:100%}
.logo .mk{width:100%;height:100%;border-radius:22%;display:grid;place-items:center}
.logo .mk i{width:34%;height:52%;border-radius:99px;display:block}
.cap{position:absolute;left:50%;bottom:7%;transform:translateX(-50%);background:rgba(20,20,22,.86);color:#fff;font:600 3.2cqw/1.3 var(--film);padding:1.2cqw 2.2cqw;border-radius:1.4cqw;max-width:86%;width:max-content;text-align:center;z-index:20}
.arrows{position:absolute;inset:0;width:100%;height:100%;z-index:25;pointer-events:none;transition:opacity .2s}

/* a screen, drawn from its sketch: sizes in the screen's points */
.si{position:absolute;left:0;top:0;width:100%;--p:calc(100cqw / 393);min-height:100%;padding:calc(var(--p)*58) calc(var(--p)*16) calc(var(--p)*20);display:flex;flex-direction:column;gap:calc(var(--p)*12);font-family:var(--film);font-size:calc(var(--p)*15);line-height:1.3}
:is(.si,.lifts) .k{border-radius:calc(var(--p)*18);padding:calc(var(--p)*14) calc(var(--p)*16);display:grid;gap:calc(var(--p)*8)}
:is(.si,.lifts) .top{display:flex;align-items:center;justify-content:center;position:relative;min-height:calc(var(--p)*40);font-weight:800;font-size:calc(var(--p)*17)}
:is(.si,.lifts) .top .bk{position:absolute;left:0;width:calc(var(--p)*38);height:calc(var(--p)*38);border-radius:50%;display:grid;place-items:center;font-size:calc(var(--p)*16)}
:is(.si,.lifts) .ttl{font-weight:800;font-size:calc(var(--p)*30);letter-spacing:-.02em;line-height:1.05}
:is(.si,.lifts) .tx.small{font-size:calc(var(--p)*12.5)}
:is(.si,.lifts) .tx.title{font-size:calc(var(--p)*20);font-weight:700}
:is(.si,.lifts) .ct{font-size:calc(var(--p)*12);font-weight:700;letter-spacing:.06em;text-transform:uppercase}
:is(.si,.lifts) .rw{display:flex;justify-content:space-between;align-items:center;gap:calc(var(--p)*10)}
:is(.si,.lifts) .rw .l{display:flex;gap:calc(var(--p)*10);align-items:center;min-width:0}
:is(.si,.lifts) .rw .l>span:not(.av){display:grid}
:is(.si,.lifts) .rw small{font-size:calc(var(--p)*12)}
:is(.si,.lifts) .rw .v{font-weight:700;white-space:nowrap}
:is(.si,.lifts) .mt{height:calc(var(--p)*7);border-radius:99px;overflow:hidden;margin-top:calc(var(--p)*-2)}
:is(.si,.lifts) .mt b{display:block;height:100%;border-radius:99px}
:is(.si,.lifts) .amt{font-weight:800;font-size:calc(var(--p)*36);letter-spacing:-.02em;line-height:1}
:is(.si,.lifts) .btn{height:calc(var(--p)*50);border-radius:99px;display:grid;place-items:center;font-weight:700;font-size:calc(var(--p)*16)}
:is(.si,.lifts) .fld{min-height:calc(var(--p)*50);border-radius:calc(var(--p)*16);padding:calc(var(--p)*12) calc(var(--p)*14);display:flex;align-items:center}
:is(.si,.lifts) .chips{display:flex;gap:calc(var(--p)*8);flex-wrap:wrap}
:is(.si,.lifts) .chips span{border-radius:99px;padding:calc(var(--p)*7) calc(var(--p)*13);font-size:calc(var(--p)*13);font-weight:600}
:is(.si,.lifts) .img{border-radius:calc(var(--p)*16);display:grid;place-items:center;font-size:calc(var(--p)*12);font-weight:600;letter-spacing:.06em;text-transform:uppercase}
:is(.si,.lifts) .bar{margin-top:auto;display:flex;justify-content:space-around;border-radius:calc(var(--p)*28);padding:calc(var(--p)*14);font-size:calc(var(--p)*11);font-weight:600}
:is(.si,.lifts) .av{width:calc(var(--p)*34);height:calc(var(--p)*34);border-radius:50%;display:grid;place-items:center;font-size:calc(var(--p)*13);font-weight:700;flex:none}
:is(.si,.lifts) .ph-name{position:absolute;left:0;right:0;bottom:36%;text-align:center;font:600 calc(var(--p)*12) var(--mono);letter-spacing:.08em;text-transform:uppercase;opacity:.45}
/* marks drawn over a screen */
.mk-touch{position:absolute;border-radius:50%;border:calc(var(--p)*3) solid #fff;box-shadow:0 0 0 calc(var(--p)*2) rgba(0,0,0,.28);width:calc(var(--p)*46);height:calc(var(--p)*46)}
.mk-ring{position:absolute;border-radius:calc(var(--p)*18)}
.mk-pill{position:absolute;border-radius:99px;padding:calc(var(--p)*8) calc(var(--p)*14);font:700 calc(var(--p)*14)/1 var(--film);white-space:nowrap;z-index:4}
.mk-sweep{position:absolute;height:calc(var(--p)*4);border-radius:99px}
.mk-badge{position:absolute;transform:translate(-50%,-50%);border-radius:99px;min-width:calc(var(--p)*26);height:calc(var(--p)*26);display:grid;place-items:center;font:800 calc(var(--p)*12) var(--film);color:#fff;background:#EF4444;padding:0 calc(var(--p)*6)}
.mk-strip{position:absolute;left:calc(var(--p)*16);right:calc(var(--p)*16);top:calc(var(--p)*110);background:#1C1C1E;color:#fff;border-radius:calc(var(--p)*16);padding:calc(var(--p)*14);font:600 calc(var(--p)*15)/1.3 var(--film)}
.mk-clip{position:absolute;inset:0;background:rgba(10,10,12,.82);color:#fff;display:grid;place-items:center;font:700 calc(var(--p)*14) var(--film)}
.lifted{position:absolute;margin:0!important;transform-origin:center}
.ph.gone{filter:none}
.ph.gone .bd{background:transparent}
.ph.gone .scr,.ph.gone .isl{visibility:hidden}
</style>
</head>
<body>
<div class="page">
  <header>
    <div class="tt">
      <span class="lab">%APP% · storyboard</span>
      <h1>%FILM%<i>.</i></h1>
      <div class="meta" id="meta"></div>
      <div class="seg" role="group" aria-label="Shape" id="shapes" hidden></div>
    </div>
    <div class="side">
      <p class="how">The plan of the film, before anything renders. Play it, then leave a note on any shot and copy your notes to the agent.</p>
      <div class="act"><span class="toast" id="toast" aria-live="polite"></span><button class="b" id="copy">Copy notes</button></div>
    </div>
  </header>
  <section class="player" aria-label="Play the film">
    <div class="pv"><div class="frame" id="pf"></div></div>
    <div class="ctl"><button class="b" id="play">▶ Play</button><span class="tc" id="tc"></span><span class="nowshot" id="nowshot"></span></div>
    <div class="tl" id="tl"><div class="ph-line" id="phl"></div></div>
  </section>
  <main class="grid" id="board"></main>
  <p class="note" id="foot"></p>
  <textarea id="copyfall" hidden aria-label="Notes to copy"></textarea>
</div>
<script>
const B = %DATA%;
const S = %SCREENS%;
const ROOT = %ROOT%;
const REAL = %REAL%;
const $ = id => document.getElementById(id);
const fmt = t => `${Math.floor(t/60)}:${(t%60).toFixed(1).padStart(4,'0')}`;
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const clamp = (v, a = 0, b = 1) => Math.max(a, Math.min(b, v));
const lerp = (a, b, k) => a + (b - a) * k;
const win = (t, a, b) => b <= a ? (t >= a ? 1 : 0) : clamp((t - a) / (b - a));
const hex = v => typeof v === 'number' ? '#' + ((v >>> 0) & 0xFFFFFF).toString(16).padStart(6, '0') : (v || null);

// ── Eases, by the script's names ──────────────────────────────────────
const EASE = {
  linear: k => k,
  smooth: k => k * k * (3 - 2 * k),
  cinematic: k => k < .5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2,
  in: k => k * k * k,
  out: k => 1 - Math.pow(1 - k, 3),
  spring: k => k >= 1 ? 1 : 1 - Math.cos(k * Math.PI * 2.2) * Math.exp(-5.5 * k),
};
const ease = name => EASE[name] || EASE.smooth;

// ── The script, read ─────────────────────────────────────────────────
const SCRIPT = B.script;
const isFilm = SCRIPT.f === 'film';
const kids = (n, f) => ((n && n.c) || []).filter(x => x.f === f);
const kid = (n, f) => ((n && n.c) || []).find(x => x.f === f);
const V = (n, k, d) => (n && n.v && n.v[k] !== undefined && n.v[k] !== null) ? n.v[k] : d;
const W = B.width, H = B.height, AR = W / H, PW = W / 2, PH = H / 2;
const P = Object.assign({page:'#F4F4F6', card:'#FFFFFF', ink:'#1C1C1E', muted:'#6E6E76', accent:'#4F46E5', onAccent:'#FFFFFF', line:'#E3E3E8', dark:'#1C1C1E'}, S.palette || {});
const ACTIONS = new Set(['type','tap','touch','scroll','drag','point','count','badge','pill','tip','mark','scan','check','pulse','orbit','burst','clip','select','redact','wave','timer','hover','glow']);
const FIGURES = new Set(['icon','clock','curve','ribbon']);

function groundOf(n) {
  for (const c of (n.c || [])) {
    if (c.f.startsWith('ground') && c.f !== 'ground-image' && V(c, 'colours')) {
      return {colours: V(c, 'colours').map(hex), pattern: c.f.startsWith('ground-') ? c.f.slice(7) : '', at: V(c, 'at', null), len: V(c, 'for', .9)};
    }
  }
  return null;
}
const filmGround = groundOf(SCRIPT);
function presetsOf(n) {
  return (n.c || []).filter(c => c.f.startsWith('preset:')).map(c => ({name: c.f.slice(7), at: V(c, 'at', 0), len: V(c, 'for', .6)}));
}
function actionsOf(n, own) {
  return (n.c || []).filter(c => ACTIONS.has(c.f)).map(c => ({
    kind: c.f, at: V(c, 'at', 0), len: V(c, 'for', c.f === 'tap' || c.f === 'touch' ? .3 : 1),
    text: String(V(c, 'text', '')), target: V(c, 'target', V(c, 'on', V(c, 'widget', own))),
    into: V(c, 'into', 'speech'), by: V(c, 'by', 0), right: V(c, 'right', 0), down: V(c, 'down', 0),
    to: V(c, 'to', null), from: V(c, 'from', null), style: V(c, 'style', V(c, 'as', '')), place: V(c, 'place', 'above'),
  }));
}
function keysOf(n) {
  return kids(n, 'at').map(k => ({t: V(k, 't', 0), x: V(k, 'x', null), y: V(k, 'y', null), scale: V(k, 'scale', null), move: V(k, 'move', null), ease: V(k, 'ease', 'smooth')}));
}
function playOf(n, f) {
  const c = kid(n, f);
  return c ? {at: V(c, 'at', 0), len: V(c, 'for', 1), each: V(c, 'each', 0), turns: V(c, 'turns', 12)} : null;
}
function textOf(n) {
  const logo = n.f === 'logo' ? V(n, 'logo', 'mark') : null;
  const figure = FIGURES.has(n.f) ? n.f : null;
  const shows = kid(n, 'shows'), rev = kid(n, 'reveal'), app = kid(n, 'appear'), emp = kid(n, 'emphasis');
  const cnt = kid(n, 'count'), str = kid(n, 'stretch'), co = kid(n, 'callout');
  return {
    figure, icons: figure === 'icon' ? V(n, 'icons', []) : [], labels: figure === 'curve' ? String(V(n, 'labels', '')).split('|') : [],
    working: playOf(n, 'working'), light: playOf(n, 'light'), run: playOf(n, 'run'), draw: playOf(n, 'draw'),
    count: cnt ? {to: V(cnt, 'to', 0), from: V(cnt, 'from', 0), at: V(cnt, 'at', 0), len: V(cnt, 'for', 1), as: V(cnt, 'as', '')} : null,
    stretch: str ? {letter: String(V(str, 'letter', '')), to: V(str, 'to', 1), at: V(str, 'at', null), len: V(str, 'for', .8)} : null,
    callout: co ? {target: V(co, 'target', ''), at: V(co, 'at', 0), len: V(co, 'for', .5)} : null,
    into: kid(n, 'into') ? {at: V(kid(n, 'into'), 'at', 0), len: V(kid(n, 'into'), 'for', .8)} : null,
    dock: kid(n, 'dock') ? {at: V(kid(n, 'dock'), 'at', 0), len: V(kid(n, 'dock'), 'for', .8)} : null,
    logo, text: String(V(n, 'text', '')),
    size: V(kid(n, 'size'), 'size', logo ? 120 : 44), weight: V(kid(n, 'weight'), 'weight', 800),
    colour: hex(V(kid(n, 'colour'), 'colour', 0xFF111114)), accent: hex(V(kid(n, 'accent'), 'accent', null)) || P.accent,
    keys: keysOf(n), from: V(shows, 'from', 0), to: shows && V(shows, 'to', null) !== null ? V(shows, 'to') : Infinity,
    reveal: rev ? {kind: V(rev, 'reveal', 'none'), at: V(rev, 'at', V(shows, 'from', 0)), each: V(rev, 'each', null)} : null,
    appear: app ? {kind: V(app, 'appear', 'bloom'), at: V(app, 'at', V(shows, 'from', 0))} : null,
    emphasis: emp ? {kind: V(emp, 'emphasis', 'box'), at: V(emp, 'at', 0)} : null,
    swap: kid(n, 'swap') ? {each: V(kid(n, 'swap'), 'each', 1.2), at: V(kid(n, 'swap'), 'at', null), stay: V(kid(n, 'swap'), 'then', 'loop') === 'stay'} : null,
    presets: presetsOf(n),
  };
}
function cameraOf(n) {
  let last = {t: 0, yaw: 0, pitch: 0, distance: 23, fov: 35, aimX: 0, aimY: 0, ease: 'smooth'};
  const out = [];
  for (const k of kids(kid(n, 'camera'), 'at')) {
    last = {t: V(k, 't', 0), yaw: V(k, 'yaw', last.yaw), pitch: V(k, 'pitch', last.pitch), distance: V(k, 'distance', last.distance),
      fov: V(k, 'fov', last.fov), aimX: V(k, 'targetX', last.aimX), aimY: V(k, 'targetY', last.aimY), ease: V(k, 'ease', 'smooth')};
    out.push(last);
  }
  return out.sort((a, b) => a.t - b.t);
}
const sceneNodes = isFilm ? kids(SCRIPT, 'scene') : [SCRIPT];
const joinNodes = isFilm ? (SCRIPT.c || []).filter(x => x.f.startsWith('join:')) : [];
const SC = sceneNodes.map((n, i) => ({
  i, name: V(n, 'name', 'scene ' + (i + 1)), length: V(n, 'length', 6), start: B.starts[i] || 0,
  ground: groundOf(n) || filmGround || {colours: ['#EDEFF3', '#D5D9E1'], pattern: ''},
  cams: cameraOf(n),
  moves: ((kid(n, 'camera') || {}).c || []).filter(m => m.f === 'into' || m.f === 'dolly').map(m => ({kind: m.f, at: V(m, 'at', 0), len: V(m, 'for', 1), target: V(m, 'target', 'screen'), fit: V(m, 'to', 'fill'), fov: V(m, 'fov', 35)})),
  phones: kids(n, 'phone').map(p => ({
    screen: V(p, 'screen', ''), hidden: !!kid(p, 'hidden'), keys: keysOf(p), presets: presetsOf(p), actions: actionsOf(p, null),
    touchLabel: V(kid(p, 'touches'), 'label', null),
    wire: kid(p, 'wireframe') ? {at: V(kid(p, 'wireframe'), 'at', 0), len: V(kid(p, 'wireframe'), 'for', .8), until: V(kid(p, 'wireframe'), 'until', null)} : null,
    parts: kids(p, 'part').map(q => {
      const lift = kid(q, 'lift'), bec = kid(q, 'becomes');
      const lab = kid(q, 'label'), st = kid(q, 'step-in');
      return {type: V(q, 'type', ''), index: V(q, 'index', 0), lift: lift ? V(lift, 'lift', 0) : null,
        label: lab ? {text: String(V(lab, 'text', '')), at: V(lab, 'at', 0), place: V(lab, 'place', 'above')} : null,
        stepIn: st ? {from: V(st, 'from', 'top'), at: V(st, 'at', 0), len: V(st, 'for', .6), until: V(st, 'until', null)} : null,
        converge: kid(q, 'converge') ? {at: V(kid(q, 'converge'), 'at', 0), len: V(kid(q, 'converge'), 'for', .8)} : null,
        flowsInto: kid(q, 'flows-into') ? {at: V(kid(q, 'flows-into'), 'at', 0), len: V(kid(q, 'flows-into'), 'for', .8)} : null,
        flowsOut: kid(q, 'flows-out') ? {at: V(kid(q, 'flows-out'), 'at', 0), len: V(kid(q, 'flows-out'), 'for', .8)} : null,
        keys: keysOf(q).filter(k => k.move), actions: actionsOf(q, V(q, 'type', '')),
        becomes: bec ? {into: V(bec, 'into', ''), at: V(bec, 'at', 0), len: V(bec, 'for', .8)} : null};
    }),
  })),
  texts: (n.c || []).filter(c => c.f === 'text' || c.f === 'logo' || FIGURES.has(c.f)).map(textOf),
  voice: kids(n, 'voice').map(v => ({at: V(v, 'at', 0) + (B.starts[i] || 0), text: String(V(v, 'text', ''))})),
  join: joinNodes[i] ? {kind: joinNodes[i].f.slice(5), way: V(joinNodes[i], 'way', 'left'), len: V(joinNodes[i], 'for', 0), colours: (V(joinNodes[i], 'colours', []) || []).map(hex)} : null,
}));
const TITLES = isFilm ? kids(SCRIPT, 'title').map(textOf) : [];
// The film's music, played with the player: each track from its `from` to
// its `to` on the film's clock, trimmed, faded and set to its level.
const MUSIC = (isFilm ? kids(SCRIPT, 'music') : []).filter(m => V(m, 'file', '')).map(m => {
  const a = new Audio(ROOT + V(m, 'file', '')); a.preload = 'auto';
  return {a, from: V(m, 'from', 0), to: V(m, 'to', null), trim: V(kid(m, 'trim'), 'in', 0),
    fadeIn: V(kid(m, 'fade-in'), 'fade-in', .6), fadeOut: V(kid(m, 'fade-out'), 'fade-out', 2),
    level: Math.min(1, Math.pow(10, (V(kid(m, 'gain'), 'gain', -6) + 6) / 20))};
});
function syncMusic(T, on) {
  for (const m of MUSIC) {
    const end = m.to ?? B.duration, inside = on && T >= m.from && T < end;
    if (!inside) { if (!m.a.paused) m.a.pause(); continue; }
    const want = m.trim + (T - m.from);
    if (Math.abs(m.a.currentTime - want) > .25) { try { m.a.currentTime = want; } catch (_) {} }
    m.a.volume = clamp(m.level * Math.min(win(T, m.from, m.from + m.fadeIn), 1 - win(T, end - m.fadeOut, end)));
    if (m.a.paused) m.a.play().catch(() => {});
  }
}
const VOICE = [...(isFilm ? kids(SCRIPT, 'voice').map(v => ({at: V(v, 'at', 0), text: String(V(v, 'text', ''))})) : []), ...SC.flatMap(s => s.voice)];

// ── The camera and the phone, worked out simply ───────────────────────
function keyed(keys, t, fields) {
  if (!keys.length) return null;
  if (t <= keys[0].t) return keys[0];
  for (let i = 0; i + 1 < keys.length; i++) {
    const a = keys[i], b = keys[i + 1];
    if (t <= b.t) {
      const e = ease(b.ease)(win(t, a.t, b.t)), o = {...b};
      for (const f of fields) o[f] = lerp(a[f], b[f], e);
      return o;
    }
  }
  return keys[keys.length - 1];
}
function phonePose(ph, t) {
  let x = 0, y = 0, scale = 1, rotY = 0, rotX = 0, opacity = 1;
  for (const k of ph.keys) {
    if (k.t > t + 1e-6) break;
    if (k.x !== null) x = k.x;
    if (k.y !== null) y = k.y;
    if (k.scale !== null) scale = k.scale;
  }
  for (const p of ph.presets) {
    const k = win(t, p.at, p.at + p.len);
    if (t < p.at && /in$|^pop|^slide/.test(p.name)) { opacity = 0; continue; }
    const e = EASE.out(k), s = EASE.spring(k);
    switch (p.name) {
      case 'drop in': y += -1100 * (1 - s); rotX += 18 * (1 - s); break;
      case 'rise in': y += 90 * (1 - e); opacity *= e; break;
      case 'turn in': rotY += 70 * (1 - e); x += 90 * (1 - e); break;
      case 'fly in': x += 700 * (1 - e); break;
      case 'slide': x += 300 * (1 - e); break;
      case 'pop': scale *= .7 + .3 * s; opacity *= e; break;
      case 'blur in': scale *= 1.15 - .15 * e; opacity *= e; break;
      case 'fade out': case 'blur out': opacity *= 1 - k; break;
      case 'lift off': y -= 900 * EASE.in(k); break;
    }
  }
  return {x, y, scale, rotY, rotX, opacity};
}
function cameraAt(sc, t) {
  const c = {...(keyed(sc.cams, t, ['yaw', 'pitch', 'distance', 'fov', 'aimX', 'aimY']) || {yaw: 0, pitch: 0, distance: 23, fov: 35, aimX: 0, aimY: 0})};
  const lead = sc.phones.find(p => !p.hidden);
  for (const m of sc.moves) {
    if (t < m.at) continue;
    const k = EASE.cinematic(win(t, m.at, m.at + m.len));
    if (m.kind === 'dolly') {
      const d = c.distance * Math.tan(c.fov / 2 * Math.PI / 180) / Math.tan(m.fov / 2 * Math.PI / 180);
      c.fov = lerp(c.fov, m.fov, k); c.distance = lerp(c.distance, d, k);
    } else if (m.kind === 'into' && lead) {
      const pp = phonePose(lead, t), tanH = Math.tan(c.fov / 2 * Math.PI / 180);
      const view = (m.fit === 'fit' ? Math.max(8.52, 3.93 / AR) * 1.04 : Math.min(8.52, 3.93 / AR)) * pp.scale;
      const face = {yaw: 0, pitch: 0, aimX: pp.x / 100, aimY: -pp.y / 100, distance: view / 2 / tanH};
      for (const f of ['yaw', 'pitch', 'aimX', 'aimY', 'distance']) c[f] = lerp(c[f], face[f], k);
    }
  }
  return c;
}
// Where a phone is in the film's frame, as fractions of it.
function placePhone(ph, cam, t) {
  const pp = phonePose(ph, t);
  const view = 2 * cam.distance * Math.tan(cam.fov / 2 * Math.PI / 180);
  return {
    x: .5 + (pp.x / 100 - cam.aimX) / (view * AR), y: .5 + (pp.y / 100 + cam.aimY) / view,
    h: 8.76 * pp.scale / view, rotY: -cam.yaw + pp.rotY, rotX: -cam.pitch + pp.rotX, opacity: pp.opacity,
  };
}

// ── A screen, from its sketch ─────────────────────────────────────────
function blockHTML(b) {
  const id = b.id ? ` data-id="${esc(b.id)}"` : '';
  const t = s => ` data-t="${esc(String(s).toLowerCase())}"`;
  const seam = b.seam ? ` data-seam="${esc(b.seam)}"` : '';
  const dark = b.dark;
  const bg = dark ? P.dark : P.card, fg = dark ? '#fff' : P.ink, mu = dark ? 'rgba(255,255,255,.65)' : P.muted;
  const rows = r => (r || []).map(x => `<div class="rw"${t([x.label, x.title, x.subtitle, x.value].filter(Boolean).join(' '))}${x.id ? ` data-id="${esc(x.id)}"` : ''}>
      <div class="l">${x.avatar ? `<span class="av" style="background:${P.accent};color:${P.onAccent}">${esc(x.avatar)}</span>` : ''}<span><span>${esc(x.label || x.title || '')}</span>${x.subtitle ? `<small style="color:${mu}">${esc(x.subtitle)}</small>` : ''}</span></div>
      <span class="v val">${esc(x.value || '')}</span></div>${x.meter !== undefined ? `<div class="mt" style="background:${dark ? 'rgba(255,255,255,.15)' : P.line}"><b style="width:${clamp(x.meter) * 100}%;background:${x.colour || P.accent}"></b></div>` : ''}`).join('');
  switch (b.kind) {
    case 'top': return `<div class="top"${id}${t(b.title || '')} style="color:${P.ink}">${b.back !== false ? `<span class="bk" style="background:${P.card}">${b.close ? '✕' : '‹'}</span>` : ''}<span>${esc(b.title || '')}</span></div>`;
    case 'title': return `<div class="ttl"${id}${t(b.text || '')} style="color:${P.ink}">${esc(b.text || '')}${b.sub ? `<div class="tx small" style="color:${P.muted};font-weight:500;letter-spacing:0">${esc(b.sub)}</div>` : ''}</div>`;
    case 'text': return `<div class="tx ${b.size || ''}"${id}${t(b.text || '')} style="color:${b.muted ? P.muted : P.ink};text-align:${b.align || 'left'}">${esc(b.text || '')}</div>`;
    case 'amount': return `<div class="k"${id}${seam}${t([b.label, b.value].join(' '))} style="background:${bg};color:${fg}">${b.label ? `<span class="ct" style="color:${mu}">${esc(b.label)}</span>` : ''}<span class="amt val">${esc(b.value || '')}</span>${b.sub ? `<span class="tx small" style="color:${mu}">${esc(b.sub)}</span>` : ''}${rows(b.rows)}</div>`;
    case 'card': case 'list': return `<div class="k"${id}${seam}${t([b.title, b.text, b.value].filter(Boolean).join(' '))} style="background:${bg};color:${fg}">${b.title ? `<span class="ct" style="color:${mu}">${esc(b.title)}</span>` : ''}${b.text ? `<span class="val">${esc(b.text)}</span>` : ''}${b.value ? `<span class="amt val">${esc(b.value)}</span>` : ''}${rows(b.rows || b.items)}</div>`;
    case 'button': {
      const s = b.style || 'filled';
      const st = s === 'filled' ? `background:${P.accent};color:${P.onAccent}` : s === 'dark' ? `background:${P.dark};color:#fff` : s === 'outline' ? `border:1.5px solid ${P.line};color:${P.ink}` : `color:${P.ink}`;
      return `<div class="btn"${id}${t(b.text || '')} style="${st}"><span class="val">${esc(b.text || '')}</span></div>`;
    }
    case 'field': return `<div class="fld"${id}${seam}${t([b.label, b.placeholder, b.value].filter(Boolean).join(' '))} style="background:${dark ? P.dark : P.card};color:${dark ? '#fff' : P.ink}"><span class="val" style="opacity:${b.value ? 1 : .55}">${esc(b.value || b.placeholder || '')}</span></div>`;
    case 'chips': case 'tabs': return `<div class="chips"${id}${t((b.items || []).join(' '))}>${(b.items || []).map((x, j) => `<span${t(x)} style="${j === (b.selected || 0) ? `background:${b.kind === 'tabs' ? P.dark : P.accent};color:${b.kind === 'tabs' ? '#fff' : P.onAccent}` : `background:${P.card};color:${P.ink}`}">${esc(x)}</span>`).join('')}</div>`;
    case 'image': return `<div class="img"${id}${t(b.label || '')} style="height:calc(var(--p)*${b.height || 140});background:${b.dark ? P.dark : P.line};color:${b.dark ? '#fff' : P.muted}">${esc(b.label || '')}</div>`;
    case 'space': return `<div style="height:calc(var(--p)*${b.height || 24})"></div>`;
    case 'grow': return '<div style="flex:1"></div>';
    case 'bar': return `<div class="bar"${id} style="background:${P.dark};color:#fff">${(b.items || []).map(x => `<span${t(x)}>${esc(x)}</span>`).join('')}</div>`;
    default: return `<div class="k"${id}${t(b.text || b.title || '')} style="background:${bg};color:${fg}">${esc(b.text || b.title || b.kind || '')}</div>`;
  }
}
function screenHTML(id) {
  const sk = (S.screens || {})[id];
  if (!sk) {
    const blocks = [{kind: 'top', title: id.replace(/[-_]/g, ' ')}, {kind: 'card', title: ' ', rows: [{label: ' ', value: ' '}, {label: ' ', value: ' '}]}, {kind: 'card', rows: [{label: ' '}, {label: ' '}, {label: ' '}]}, {kind: 'button', text: ' ', style: 'outline'}];
    return `<div class="si" style="background:${P.page}">${blocks.map(blockHTML).join('')}<div class="ph-name" style="color:${P.ink}">${esc(id)}</div></div>`;
  }
  return `<div class="si" style="background:${sk.background || (sk.dark ? '#0E0E10' : P.page)}">${(sk.blocks || []).map(blockHTML).join('')}</div>`;
}
// The element a widget's name points at: its type (a block's id), then its
// exact words, then words that contain them; else null.
function findIn(root, name, nth = 0) {
  if (!root || !name) return null;
  const n = String(name).toLowerCase();
  const all = [...root.querySelectorAll('[data-t],[data-id]')];
  const byId = all.filter(e => (e.dataset.id || '').toLowerCase() === n);
  if (byId.length) return byId[Math.min(nth, byId.length - 1)];
  const exact = all.filter(e => e.dataset.t === n);
  if (exact.length) return exact[exact.length - 1];
  const has = all.filter(e => (e.dataset.t || '').includes(n));
  return has.length ? has[has.length - 1] : null;
}
function rectIn(el, root) {
  let x = 0, y = 0, e = el;
  while (e && e !== root) { x += e.offsetLeft; y += e.offsetTop; e = e.offsetParent; }
  return {x, y, w: el.offsetWidth, h: el.offsetHeight};
}

// ── The ground ────────────────────────────────────────────────────────
function groundCSS(g) {
  const c = g.colours.length ? g.colours : ['#EDEFF3', '#D5D9E1'];
  return `linear-gradient(180deg, ${c[0]}, ${c[1] || c[0]})`;
}
function groundBlobs(g) {
  // A bloom: one orb of its colours, small on the dark until it blooms.
  if (g.pattern === 'bloom') {
    const c = g.colours.slice(2);
    return `<b class="orb" style="position:absolute;left:50%;top:46%;width:24cqw;height:24cqw;border-radius:50%;transform:translate(-50%,-50%);background:radial-gradient(circle, ${c[0] || '#fff'} 0%, ${c[1] || c[0] || '#fff'} 45%, ${c[2] || c[1] || '#fff'} 82%, transparent 100%)"></b>`;
  }
  const extra = g.colours.slice(2);
  const blobs = extra.length ? extra : g.pattern ? [g.colours[1] || g.colours[0]] : [];
  return blobs.map(c => `<i style="background:${c};opacity:.75;width:60cqw;height:60cqw"></i>`).join('');
}
function drawGround(el, t, g, lt) {
  const orb = el.querySelector('.orb');
  if (orb && g) {
    const k = g.at === null || g.at === undefined ? 0 : EASE.smooth(win(lt, g.at, g.at + (g.len || .9)));
    orb.style.transform = `translate(-50%, -50%) scale(${1 + 9 * k})`;
  }
  el.querySelectorAll('i').forEach((b, i) => {
    const a = t * .35 + i * 2.1;
    b.style.left = `${(i % 2 ? 50 : 0) + Math.sin(a) * 12}%`;
    b.style.top = `${(i % 2 ? 48 : 6) + Math.cos(a * .8) * 10}%`;
  });
}

// ── A scene, drawn ───────────────────────────────────────────────────
function makeText(stage, t) {
  const el = document.createElement('div');
  if (t.figure) {
    el.className = 'logo';
    const sz = t.size / PW * 100;
    if (t.figure === 'icon') {
      // The app's icons are drawn in the render; here, a tile a name.
      el.style.display = 'flex'; el.style.gap = `${sz * .45}cqw`;
      el.innerHTML = t.icons.map(n => `<span class="ic" style="position:relative;width:${sz}cqw;height:${sz}cqw;border-radius:28%;border:.5cqw solid currentColor;display:grid;place-items:center;font:700 ${sz * .32}cqw var(--film)">${esc(n.slice(0, 3))}<i class="wk" style="position:absolute;inset:-22%;border-radius:50%;border:.7cqw solid transparent;border-top-color:${t.accent}"></i></span>`).join('');
      el.style.color = t.colour;
    } else if (t.figure === 'clock') {
      el.style.width = el.style.height = `${sz}cqw`;
      el.innerHTML = `<svg viewBox="-50 -50 100 100"><circle r="46" fill="none" stroke="${t.colour}" stroke-opacity=".15" stroke-width="5"/><circle class="rg" r="46" fill="none" stroke="${t.accent}" stroke-width="5" pathLength="1" stroke-dasharray="1" stroke-dashoffset="1" transform="rotate(-90)"/><circle r="38" fill="none" stroke="${t.colour}" stroke-width="3"/><line class="hh" y2="-18" stroke="${t.colour}" stroke-width="4" stroke-linecap="round"/><line class="mh" y2="-28" stroke="${t.colour}" stroke-width="3" stroke-linecap="round"/></svg>`;
    } else if (t.figure === 'ribbon') {
      el.style.width = '120cqw'; el.style.height = '40cqw';
      el.innerHTML = `<svg viewBox="0 0 120 40" style="overflow:visible"><path class="rb" fill="none" stroke="${t.accent}" stroke-width="${t.size / PW * 100 * .6}" stroke-linecap="round"/></svg>`;
    } else {
      el.style.width = `${(PW - 48) / PW * 100 * .86}cqw`; el.style.height = `${(PW - 48) / PW * 100 * .86 * .55}cqw`;
      const pts = t.labels.map((_, i) => t.labels.length === 1 ? .5 : .12 + .76 * i / (t.labels.length - 1));
      const at = k => [k * 100, 55 * (.82 - .64 * (k + .06 * Math.sin(k * Math.PI * 2)))];
      const d = Array.from({length: 33}, (_, i) => at(i / 32)).map((p, i) => `${i ? 'L' : 'M'}${p[0].toFixed(1)} ${p[1].toFixed(1)}`).join(' ');
      el.innerHTML = `<svg viewBox="0 0 100 55" style="overflow:visible"><path class="cv" d="${d}" fill="none" stroke="${t.accent}" stroke-width="2.2" stroke-linecap="round" pathLength="1" stroke-dasharray="1" stroke-dashoffset="1"/>${pts.map((k, i) => { const [x, y] = at(k); return `<g class="pt" data-k="${k}" style="transform-origin:${x}px ${y}px"><circle cx="${x}" cy="${y}" r="3" fill="#fff" stroke="${t.colour}" stroke-width="1.2"/><text x="${x}" y="${y - 6}" text-anchor="middle" font-size="${t.size / PW * 100 * .3}" font-weight="800" fill="${t.colour}" style="font-family:var(--film)">${esc(t.labels[i])}</text></g>`; }).join('')}</svg>`;
    }
    stage.append(el);
    return {t, el, units: []};
  }
  if (t.logo) {
    el.className = 'logo';
    const svg = (S.logos || {})[t.logo];
    el.innerHTML = svg ? svg : `<div class="mk" style="background:${t.colour}"><i style="background:${P.accent}"></i></div>`;
    el.style.width = el.style.height = `${t.size / PW * 100}cqw`;
    stage.append(el);
    return {t, el, units: []};
  }
  el.className = 'wd';
  el.style.width = `${(PW - 48) / PW * 100}%`;
  el.style.fontWeight = t.weight; el.style.color = t.colour; el.style.fontSize = `${t.size / PW * 100}cqw`;
  const kind = t.reveal ? t.reveal.kind : 'none';
  const byLetter = kind === 'letter' || kind === 'type' || kind === 'drop' || kind === 'loader';
  // A unit a word, or a letter a unit with each word's letters kept
  // together, so a line only ever breaks between words.
  // A swap slot, {A|B|C}, is one unit showing its first word; drawText
  // swaps it.
  const slots = [];
  const text = t.text.replace(/\{([^{}]*\|[^{}]*)\}/g, (_, s) => `\u0001${slots.push(s.split('|')) - 1}\u0001`);
  let accent = false, html = '', n = 0;
  text.split('\n').forEach((line, li) => {
    if (li) html += '<br>';
    line.split(/(\s+)/).forEach(raw => {
      if (raw === '') return;
      if (/^\s+$/.test(raw)) { html += ' '; return; }
      const sl = raw.match(/^\u0001(\d+)\u0001(.*)$/);
      if (sl) {
        html += `<span class="u" data-a="1" data-sw="${sl[1]}">${esc(slots[+sl[1]][0])}</span>`;
        if (sl[2]) html += `<span class="u" data-a="${accent ? 1 : 0}">${esc(sl[2].replace(/[{}]/g, ''))}</span>`;
        n += sl[2] ? 2 : 1;
        return;
      }
      let word = '';
      for (const ch of byLetter ? [...raw] : [raw]) {
        if (ch.includes('{')) accent = true;
        const w = ch.replace(/[{}]/g, '');
        if (w !== '') { word += `<span class="u" data-a="${accent ? 1 : 0}">${esc(w)}</span>`; n++; }
        if (ch.includes('}')) accent = false;
      }
      html += byLetter ? `<span style="white-space:nowrap">${word}</span>` : word;
    });
  });
  if (kind === 'type') html += '<span class="caret"></span>';
  el.innerHTML = html;
  stage.append(el);
  return {t, el, units: [...el.querySelectorAll('.u')], caret: el.querySelector('.caret'), slots};
}
function drawText(x, lt) {
  const t = x.t;
  const show = lt >= t.from - 1e-6 && lt < t.to + .35;
  x.el.hidden = !show;
  if (!show) return;
  const key = keyed(t.keys.map(k => ({...k, x: k.x ?? 0, y: k.y ?? 0, scale: k.scale ?? 1})), lt, ['x', 'y', 'scale']) || {x: 0, y: 0, scale: 1};
  let op = 1 - win(lt, t.to, t.to + .35), dy = 0, sc = key.scale;
  for (const p of t.presets) {
    const k = win(lt, p.at, p.at + p.len), e = EASE.out(k);
    if (p.name === 'rise in') { dy += 40 * (1 - e); op *= e; }
    else if (p.name === 'fade out' || p.name === 'blur out') op *= 1 - k;
    else if (p.name === 'pop') sc *= .7 + .3 * EASE.spring(k);
    else if (p.name === 'blur in') op *= e;
  }
  let extra = '';
  if (t.logo && t.dock) {
    const k = EASE.smooth(win(lt, t.dock.at, t.dock.at + t.dock.len));
    sc *= 1 - .7 * k; op *= 1 - win(k, .82, 1);
  }
  if (t.logo && t.appear) {
    const k = EASE.out(win(lt, t.appear.at, t.appear.at + 1.1));
    sc *= .85 + .15 * k; op *= k;
    x.el.style.filter = t.appear.kind === 'bloom' ? `drop-shadow(0 0 ${(1 - k) * 6 + 1.5}cqw ${P.accent})` : '';
  }
  if (t.reveal && t.reveal.kind === 'impact') {
    const k = win(lt, t.reveal.at, t.reveal.at + .45);
    sc *= 1 + .7 * (1 - EASE.spring(k)); op *= clamp(k * 4);
  }
  Object.assign(x.el.style, {left: `${50 + key.x / PW * 100}%`, top: `${50 + key.y / PH * 100}%`, opacity: op, transform: `translate(-50%, -50%) translateY(${dy / PW * 100}cqw) scale(${sc})${extra}`});
  if (t.figure) { drawFigure(x, lt); return; }
  if (t.logo) return;
  // A count on the words writes its figure as it counts; a stretch writes
  // its letter more times as it goes.
  if (!x.base) x.base = x.units.map(u => u.textContent);
  x.units.forEach((u, i) => { u.textContent = x.base[i]; });
  // A swap slot shows the word the render shows: the first, then each in
  // turn from its first swap (one `each` after the words are in, unless it
  // says when), round again or staying on the last.
  if (t.swap) {
    const start = t.swap.at !== null ? t.swap.at : (t.reveal ? t.reveal.at : t.from) + t.swap.each;
    for (const u of x.units) {
      if (u.dataset.sw === undefined) continue;
      const ch = x.slots[+u.dataset.sw], since = lt - start, k = Math.floor(since / t.swap.each);
      u.textContent = ch[since < 0 ? 0 : t.swap.stay && k >= ch.length - 1 ? ch.length - 1 : (k + 1) % ch.length];
    }
  }
  if (t.count) {
    const i = x.units.findIndex((u, j) => /\d/.test(x.base[j]) && (u.dataset.a === '1' || !x.units.some(v => v.dataset.a === '1')));
    if (i >= 0) {
      const m = (t.count.as || x.base[i]).replace(/#/g, '0').match(/^([^\d-]*)(-?[\d,. ]+)(.*)$/);
      const dec = m && m[2].includes('.') ? m[2].split('.').pop().length : 0;
      const v = lerp(t.count.from, t.count.to, EASE.out(win(lt, t.count.at, t.count.at + t.count.len)));
      const num = v.toLocaleString('en-US', {minimumFractionDigits: dec, maximumFractionDigits: dec});
      x.units[i].textContent = m ? `${m[1]}${num}${m[3]}` : num;
    }
  }
  if (t.stretch && t.stretch.letter) {
    const i = x.base.findIndex(w => w.includes(t.stretch.letter));
    if (i >= 0) {
      const at = t.stretch.at ?? ((t.reveal ? t.reveal.at : t.from) + .8);
      const n = 1 + Math.round((t.stretch.to - 1) * EASE.out(win(lt, at, at + t.stretch.len)));
      x.units[i].textContent = x.base[i].replace(t.stretch.letter, t.stretch.letter.repeat(n));
    }
  }
  const r = t.reveal, kind = r ? r.kind : 'none', n = x.units.length;
  const each = r && r.each !== null ? r.each : ({letter: .035, type: .075, drop: .045}[kind] || .12);
  const at = r ? r.at : t.from;
  const em = t.emphasis && lt >= t.emphasis.at;
  x.units.forEach((u, i) => {
    const p = clamp((lt - at - i * each) / .35);
    let s = '';
    switch (kind) {
      case 'word': case 'letter': s = `opacity:${p};transform:translateY(${(1 - EASE.out(p)) * .3}em);filter:blur(${(1 - p) * .08}em)`; break;
      case 'mask': s = `opacity:${p > 0 ? 1 : 0};clip-path:inset(0 0 ${(1 - EASE.out(p)) * 100}% 0);transform:translateY(${(1 - EASE.out(p)) * .6}em)`; break;
      case 'drop': s = `opacity:${clamp(p * 3)};transform:translateY(${-(1 - EASE.spring(p)) * .7}em)`; break;
      case 'turn': s = `opacity:${p};transform:perspective(4em) rotateX(${(1 - EASE.out(p)) * 85}deg)`; break;
      case 'type': s = `display:${lt >= at + i * each ? 'inline-block' : 'none'}`; break;
      case 'spoken': s = `opacity:${.28 + .72 * p}`; break;
      case 'cloud': {
        const q = (lt - at - i * (r.each ?? .45)) / 1.6, last = i === x.units.length - 1, qq = last ? Math.min(q, .5) : q;
        s = `opacity:${qq <= 0 || qq >= 1 ? 0 : Math.sin(Math.PI * Math.min(1, qq * 2) / 2) * (qq > .8 ? (1 - qq) / .2 : 1)};transform:scale(${Math.pow(4, qq - .5)});filter:blur(${Math.abs(qq - .5) * .12}em)`;
        break;
      }
      case 'loader': { const q = clamp((lt - at - .9 - i * .03) / .4); s = lt < at + .9 ? `opacity:${.5 + .5 * Math.abs(Math.sin(lt * 7 + i))};color:transparent;background:${t.accent};border-radius:.1em;transform:scale(.35)` : `opacity:${q};transform:scale(${.3 + .7 * q})`; break; }
      case 'light': { const mid = (x.units.length - 1) / 2, q = clamp((lt - at - .5 - .4 * Math.abs(i - mid) / Math.max(1, mid)) / .55); s = `opacity:${q};transform:scale(${.4 + .6 * q});filter:blur(${(1 - q) * .1}em)`; break; }
      case 'lead': {
        if (u.dataset.a === '1') {
          const k = EASE.smooth(win(lt, at + .8, at + 1.5));
          s = `opacity:${clamp((lt - at) / .4)};transform:scale(${2.6 - 1.6 * k});filter:blur(${(1 - k) * .06}em)`;
        } else { const q = clamp((lt - at - .8 - i * each) / .35); s = `opacity:${q};transform:translateY(${(1 - EASE.out(q)) * .3}em)`; }
        break;
      }
    }
    const a = u.dataset.a === '1';
    u.setAttribute('style', `${a ? `color:${t.accent};` : ''}${s}${a && em && t.emphasis.kind === 'box' ? `;background:${t.accent}2E;border-radius:.12em;box-shadow:0 0 0 .06em ${t.accent}2E` : ''}${a && em && t.emphasis.kind === 'underline' ? ';text-decoration:underline;text-decoration-thickness:.08em' : ''}${a && em && t.emphasis.kind === 'frame' ? `;outline:.05em solid ${t.accent};outline-offset:.12em;border-radius:.1em` : ''}`);
  });
  if (x.caret) x.caret.style.opacity = (lt - at) > n * each + .8 ? 0 : ((lt * 2) % 1 < .6 ? 1 : 0);
}

function drawFigure(x, lt) {
  const t = x.t;
  if (t.figure === 'icon') {
    x.el.querySelectorAll('.ic').forEach((ic, i) => {
      let lit = 0, dim = 0;
      if (t.light) { const a = t.light.at + i * t.light.each; dim = lt < a ? 1 : 0; lit = lt >= a && (i === t.icons.length - 1 || lt < a + t.light.each) ? 1 : 0; }
      ic.style.opacity = 1 - .68 * dim; ic.style.color = lit ? t.accent : '';
      const wk = ic.querySelector('.wk');
      const on = t.working && lt >= t.working.at && lt <= t.working.at + t.working.len;
      wk.style.opacity = on ? 1 : 0; if (on) wk.style.transform = `rotate(${(lt - t.working.at) * 504}deg)`;
    });
  } else if (t.figure === 'clock') {
    const k = t.run ? EASE.smooth(win(lt, t.run.at, t.run.at + t.run.len)) : 0;
    const turns = (t.run ? t.run.turns : 12) * k;
    x.el.querySelector('.rg').setAttribute('stroke-dashoffset', 1 - k);
    x.el.querySelector('.mh').setAttribute('transform', `rotate(${(2 / 12 + turns) * 360})`);
    x.el.querySelector('.hh').setAttribute('transform', `rotate(${(10 / 12 + turns / 12) * 360})`);
  } else if (t.figure === 'ribbon') {
    const k = t.into ? EASE.smooth(win(lt, t.into.at, t.into.at + t.into.len)) : 0;
    const amp = 12 * (1 - k);
    const d = Array.from({length: 41}, (_, i) => { const u = i / 40; return `${i ? 'L' : 'M'}${(-5 + 130 * u).toFixed(1)} ${(20 + amp * Math.sin(u * Math.PI * 2.2 + lt * 1.3)).toFixed(1)}`; }).join(' ');
    x.el.querySelector('.rb').setAttribute('d', d);
    x.el.style.opacity = String(1 - k);
  } else if (t.figure === 'curve') {
    const k = t.draw ? EASE.smooth(win(lt, t.draw.at, t.draw.at + t.draw.len)) : 1;
    x.el.querySelector('.cv').setAttribute('stroke-dashoffset', 1 - k);
    x.el.querySelectorAll('.pt').forEach(g => { const q = clamp((k - +g.dataset.k) / .12); g.style.transform = `scale(${EASE.spring(q)})`; g.style.opacity = q > 0 ? 1 : 0; });
  }
}
function drawCallouts(view, lt) {
  const svg = view.callouts;
  svg.innerHTML = '';
  const base = view.stage.getBoundingClientRect();
  if (!base.width) return;
  for (const x of view.texts) {
    const c = x.t.callout;
    if (!c || x.el.hidden || lt < c.at) continue;
    let target = null;
    for (const v of view.phones) {
      const q = v.p.parts.find((p, i) => `part-${view.sc.phones.flatMap(ph => ph.parts).indexOf(p)}` === c.target);
      if (q) target = v.clones.get(q) && !v.clones.get(q).hidden ? v.clones.get(q) : findIn(v.si, q.type, q.index);
      else if (c.target === 'phone') target = v.ph;
    }
    if (!target) continue;
    const a = x.el.getBoundingClientRect(), b = target.getBoundingClientRect();
    const k = EASE.out(win(lt, c.at, c.at + c.len));
    const s = [a.left + a.width / 2 - base.left, (b.top > a.bottom ? a.bottom : a.top) - base.top];
    const e = [b.left + b.width / 2 - base.left, (b.top > a.bottom ? b.top : b.bottom) - base.top];
    const px = v => v / base.width * 100;
    svg.insertAdjacentHTML('beforeend', `<line x1="${px(s[0])}" y1="${px(s[1])}" x2="${px(lerp(s[0], e[0], k))}" y2="${px(lerp(s[1], e[1], k))}" stroke="${x.t.accent}" stroke-width=".5" stroke-dasharray="1.6 1.2"/>${k > .85 ? `<circle cx="${px(e[0])}" cy="${px(e[1])}" r="1" fill="${x.t.accent}"/>` : ''}`);
  }
}

class SceneView {
  constructor(frame, sc, shape) {
    this.sc = sc;
    const el = this.el = document.createElement('div');
    el.className = 'sv';
    const out = shape.width / shape.height;
    const fw = AR >= out ? 1 : AR / out, fh = AR >= out ? out / AR : 1;
    const nudge = shape.nudges[sc.name] || {x: 0, y: 0, scale: 1};
    el.innerHTML = `<div class="gnd" style="background:${groundCSS(sc.ground)}">${groundBlobs(sc.ground)}</div>
      <div class="box" style="width:${fw * 100}%;height:${fh * 100}%;transform:translate(calc(-50% + ${nudge.x / PW * 100}%), calc(-50% + ${nudge.y / PH * 100}%)) scale(${nudge.scale})"><div class="stage"></div></div>`;
    frame.append(el);
    this.gnd = el.querySelector('.gnd');
    this.stage = el.querySelector('.stage');
    // A hidden phone draws nothing of itself, only its parts once they are
    // off the glass (held over another phone, stepping in, floating).
    this.phones = sc.phones.map(p => {
      const ph = document.createElement('div');
      ph.className = 'ph' + (p.hidden ? ' gone' : '');
      ph.innerHTML = `<div class="bd"><div class="scr">${screenHTML(p.screen)}<div class="ovl"></div></div><div class="lifts"></div><div class="isl"></div></div>`;
      this.stage.append(ph);
      return {p, ph, si: ph.querySelector('.si'), ovl: ph.querySelector('.ovl'), lifts: ph.querySelector('.lifts'), clones: new Map(), base: new Map()};
    });
    this.texts = sc.texts.map(t => makeText(this.stage, t));
    this.callouts = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    this.callouts.setAttribute('viewBox', `0 0 100 ${100 / AR}`);
    Object.assign(this.callouts.style, {position: 'absolute', inset: '0', width: '100%', height: '100%', pointerEvents: 'none', zIndex: 15, overflow: 'visible'});
    this.stage.append(this.callouts);
    this.cap = document.createElement('div'); this.cap.className = 'cap'; this.cap.hidden = true;
    this.stage.append(this.cap);
  }
  draw(lt) {
    const sc = this.sc, cam = cameraAt(sc, lt), T = sc.start + lt;
    drawGround(this.gnd, T, sc.ground, lt);
    for (const v of this.phones) this.drawPhone(v, cam, lt);
    for (const x of this.texts) drawText(x, lt);
    drawCallouts(this, lt);
    const vo = VOICE.find(v => T >= v.at && T < v.at + Math.max(1.6, v.text.split(/\s+/).length / 2.6));
    this.cap.hidden = !vo;
    if (vo) this.cap.textContent = vo.text;
  }
  drawPhone(v, cam, lt) {
    const g = placePhone(v.p, cam, lt);
    const hpc = g.h * 100, wpc = g.h * (417 / 876) / AR * 100;
    Object.assign(v.ph.style, {left: `${g.x * 100 - wpc / 2}%`, top: `${g.y * 100 - hpc / 2}%`, height: `${hpc}%`, width: `${wpc}%`,
      transform: `rotateY(${g.rotY}deg) rotateX(${g.rotX}deg)`, opacity: g.opacity});
    const acts = [...v.p.actions, ...v.p.parts.flatMap(q => q.actions)];
    // The screen's content, scrolled by every scroll so far (points).
    let scroll = 0;
    for (const a of acts) if (a.kind === 'scroll') scroll = Math.max(0, scroll + a.by * EASE.smooth(win(lt, a.at, a.at + a.len)));
    v.si.style.transform = `translateY(calc(var(--p) * ${-scroll}))`;
    v.ovl.style.transform = v.si.style.transform;
    v.ovl.innerHTML = '';
    // Each value as the sketch has it, then what the actions write on it.
    v.si.querySelectorAll('.val').forEach(e => {
      if (!v.base.has(e)) v.base.set(e, [e.innerHTML, e.style.opacity]);
      const [s, o] = v.base.get(e); e.innerHTML = s; e.style.opacity = o;
    });
    v.si.querySelectorAll('[style*="brightness"]').forEach(e => { e.style.filter = ''; });
    for (const a of acts) this.drawAction(v, a, lt);
    if (v.p.wire) {
      const w = v.p.wire, k = EASE.smooth(win(lt, w.at, w.at + w.len)) * (w.until === null ? 1 : 1 - EASE.smooth(win(lt, w.until, w.until + w.len)));
      v.si.style.filter = k > 0 ? `invert(${.92 * k}) hue-rotate(${180 * k}deg) saturate(${1 + k})` : '';
    }
    for (const q of v.p.parts) this.drawPart(v, q, lt, scroll);
  }
  drawAction(v, a, lt) {
    if (lt < a.at - 1e-6) return;
    const k = win(lt, a.at, a.at + a.len), done = lt >= a.at + a.len;
    const el = a.kind === 'type'
      ? (v.si.querySelector(`[data-seam="${CSS.escape(a.into)}"]`) || (a.target && findIn(v.si, a.target)) || null)
      : findIn(v.si, a.target);
    const r = el ? rectIn(el, v.si) : null;
    const pt = n => `calc(var(--p) * ${n})`, px = n => `${n}px`;
    const cx = r ? r.x + r.w / 2 : v.si.offsetWidth / 2, cy = r ? r.y + r.h / 2 : v.si.offsetHeight / 2;
    const add = (cls, style, html = '') => { const d = document.createElement('div'); d.className = cls; Object.assign(d.style, style); d.innerHTML = html; v.ovl.append(d); return d; };
    const accent = P.accent;
    switch (a.kind) {
      case 'type': {
        const n = Math.min(a.text.length, Math.floor(k * a.text.length) + (k > 0 ? 1 : 0));
        const val = el && el.querySelector('.val');
        const text = esc(a.text.slice(0, n)) + (done ? '' : '<span style="opacity:.75">|</span>');
        if (val) { val.innerHTML = text; val.style.opacity = 1; } else add('mk-strip', {}, text);
        break;
      }
      case 'tap': case 'touch': case 'drag': {
        const life = win(lt, a.at, a.at + a.len + .35);
        if (life >= 1) break;
        const dx = a.kind === 'drag' ? a.right * EASE.smooth(k) : 0, dy = a.kind === 'drag' ? a.down * EASE.smooth(k) : 0;
        add('mk-touch', {left: px(cx), top: px(cy), transform: `translate(calc(-50% + ${pt(dx)}), calc(-50% + ${pt(dy)})) scale(${.7 + .5 * life})`, opacity: 1 - life * life});
        if (v.p.touchLabel) add('mk-pill', {left: px(cx + 16), top: px(cy + 30), transform: 'none', background: accent, color: P.onAccent, padding: `${pt(4)} ${pt(9)}`, fontSize: pt(11)}, esc(v.p.touchLabel));
        if (el && a.kind === 'tap' && !done) el.style.filter = 'brightness(.88)';
        break;
      }
      case 'point': {
        if (!r) break;
        const life = win(lt, a.at, a.at + .4), out = win(lt, a.at + a.len - .3, a.at + a.len);
        if (out >= 1) break;
        if (a.style === 'spot') add('mk-ring', {left: px(r.x - 6), top: px(r.y - 6), width: px(r.w + 12), height: px(r.h + 12), boxShadow: `0 0 0 999px rgba(0,0,0,${.45 * life * (1 - out)})`});
        else add('mk-ring', {left: px(r.x - 6), top: px(r.y - 6), width: px(r.w + 12), height: px(r.h + 12), border: `${pt(3)} solid ${accent}`, opacity: life * (1 - out), transform: `scale(${1.12 - .12 * EASE.out(life)})`, boxShadow: `0 0 ${pt(14)} ${accent}`});
        break;
      }
      case 'count': case 'badge': {
        const from = a.from !== null ? a.from : (a.kind === 'badge' ? 1 : 0), to = a.to !== null ? a.to : 0;
        const n = lerp(from, to, EASE.out(k));
        if (a.kind === 'count' && el) {
          const val = el.querySelector('.val') || el;
          const base = (v.base.get(val) || [val.textContent])[0];
          const m = String(base).match(/^([^\d-]*)(-?[\d,. ]+)(.*)$/);
          const dec = m && m[2].includes('.') ? m[2].split('.').pop().length : 0;
          const num = n.toLocaleString('en-US', {minimumFractionDigits: dec, maximumFractionDigits: dec});
          val.textContent = m ? `${m[1]}${num}${m[3]}` : num;
        } else if (a.kind === 'badge' && r) add('mk-badge', {left: px(r.x + r.w - 4), top: px(r.y + 4)}, Math.round(n) > 99 ? '99+' : String(Math.round(n)));
        break;
      }
      case 'pill': case 'tip': {
        const life = EASE.spring(win(lt, a.at, a.at + .45));
        const x = r ? (a.place === 'left' ? r.x : a.place === 'right' ? r.x + r.w : cx) : cx;
        const y = r ? (a.place === 'below' ? r.y + r.h + 44 : r.y - 6) : cy;
        add('mk-pill', {left: px(x), top: px(y), transform: `translate(-50%, -100%) scale(${.6 + .4 * life})`, opacity: clamp(life * 2), background: a.kind === 'tip' ? '#fff' : '#1C1C1E', color: a.kind === 'tip' ? P.ink : '#fff'}, esc(a.text));
        break;
      }
      case 'mark': if (r) add('mk-ring', {left: px(r.x), top: px(r.y + r.h * .45), width: px(r.w * EASE.out(k)), height: px(r.h * .5), background: accent, opacity: .35}); break;
      case 'scan': {
        if (done) break;
        const box = r || {x: 0, y: 0, w: v.si.offsetWidth, h: v.si.offsetHeight};
        const y = box.y + box.h * EASE.smooth(k);
        add('mk-ring', {left: px(box.x), top: px(box.y), width: px(box.w), height: px(y - box.y), background: accent, opacity: .14, borderRadius: '0'});
        add('mk-sweep', {left: px(box.x), top: px(y), width: px(box.w), background: accent, boxShadow: `0 0 ${pt(16)} ${accent}`});
        break;
      }
      case 'check': if (r) add('mk-badge', {left: px(r.x + r.w - 20), top: px(cy), background: accent, transform: `translate(-50%,-50%) scale(${EASE.spring(k)})`}, '✓'); break;
      case 'pulse': if (r && !done) for (let i = 0; i < 3; i++) { const q = (k * 2 + i / 3) % 1; add('mk-ring', {left: px(r.x - q * 30), top: px(r.y - q * 30), width: px(r.w + q * 60), height: px(r.h + q * 60), border: `${pt(2)} solid ${accent}`, opacity: 1 - q}); } break;
      case 'orbit': if (r && !done) add('mk-ring', {left: px(r.x - 10), top: px(r.y - 10), width: px(r.w + 20), height: px(r.h + 20), border: `${pt(3)} solid ${accent}`, borderRadius: '50%', transform: `rotate(${k * 360}deg) scaleY(.5)`, opacity: Math.sin(k * Math.PI)}); break;
      case 'burst': if (!done) for (let i = 0; i < 16; i++) { const ang = i / 16 * Math.PI * 2, d = 120 * EASE.out(k); add('mk-badge', {left: px(cx + Math.cos(ang) * d), top: px(cy + Math.sin(ang) * d - 60 * k + 140 * k * k), minWidth: pt(9), height: pt(9), padding: '0', background: [accent, P.ink, '#fff'][i % 3], opacity: 1 - k}); } break;
      case 'clip': if (!done) add('mk-clip', {}, `▶ ${esc(a.text || 'recording')}`); break;
      case 'select': {
        const words = findIn(v.si, a.text), wr = words ? rectIn(words, v.si) : r;
        if (wr && lt < a.at + a.len + 1.2) add('mk-ring', {left: px(wr.x), top: px(wr.y), width: px(wr.w * EASE.smooth(k)), height: px(wr.h), background: accent, opacity: .3, borderRadius: '0'});
        break;
      }
      case 'redact': {
        if (done) break;
        const n = String(a.text).toLowerCase();
        [...v.si.querySelectorAll('[data-t]')].filter(e => e.dataset.t.includes(n) && !e.querySelector('[data-t]')).forEach((e, i) => {
          const b = rectIn(e, v.si), into = clamp((lt - a.at - i * .06) / .25), off = clamp((lt - (a.at + a.len - .3)) / .3);
          add('mk-ring', {left: px(b.x + b.w * off), top: px(b.y), width: px(b.w * (into - off)), height: px(b.h), background: P.ink, borderRadius: pt(4)});
        });
        break;
      }
      case 'wave': {
        if (lt > a.at + a.len + 1.2 || !r) break;
        const bars = Array.from({length: 18}, (_, i) => `<b style="display:inline-block;width:${pt(4)};margin:0 ${pt(1.5)};border-radius:9px;height:${pt(6 + 18 * Math.abs(Math.sin(i * 1.7 + lt * (done ? 0 : 9))))};background:${(i + .5) / 18 <= k ? accent : 'rgba(255,255,255,.35)'};vertical-align:middle"></b>`).join('');
        add('mk-pill', {left: px(cx), top: px(r.y - 8), transform: 'translate(-50%, -100%)', background: P.ink}, `<span style="color:${accent}">▶</span> ${bars}`);
        break;
      }
      case 'timer': {
        if (lt > a.at + a.len + 1.2 || !r) break;
        const t = Math.min(lt - a.at, a.len);
        add('mk-pill', {left: px(r.x + r.w - 4), top: px(r.y - 6), transform: 'translate(-100%, -100%)', background: accent, color: P.onAccent, fontVariantNumeric: 'tabular-nums'}, `● 0:${t.toFixed(1).padStart(4, '0')}`);
        break;
      }
      case 'hover': if (r && !done) add('mk-ring', {left: px(r.x), top: px(r.y), width: px(r.w), height: px(r.h), boxShadow: `0 ${pt(6)} ${pt(12)} rgba(0,0,0,.18)`, border: `${pt(1.5)} solid ${accent}`, transform: `translateY(${pt(-3 * Math.sin(Math.PI * k))})`}); break;
      case 'glow': if (r && !done) add('mk-ring', {left: px(r.x), top: px(r.y), width: px(r.w), height: px(r.h), background: `radial-gradient(circle, rgba(255,255,255,${.8 * (1 - k)}) ${k * 70}%, transparent ${k * 70 + 20}%)`}); break;
    }
  }
  drawPart(v, q, lt, scroll) {
    if (q.lift === null && !q.keys.length && !q.becomes && !q.stepIn && !q.label && !q.converge && !q.flowsInto && !q.flowsOut) return;
    const el = findIn(v.si, q.type, q.index);
    if (!el) return;
    const start = q.stepIn || q.converge || q.flowsOut ? 0 : q.label && q.lift === null && !q.keys.length ? q.label.at : q.lift !== null ? q.lift : (q.keys[0] ? q.keys[0].t : 0);
    let clone = v.clones.get(q);
    if (lt < start) { el.style.opacity = ''; el.style.filter = ''; if (clone) clone.hidden = true; return; }
    if (!clone) { clone = el.cloneNode(true); clone.classList.add('lifted'); v.lifts.append(clone); v.clones.set(q, clone); }
    clone.hidden = false;
    const r = rectIn(el, v.si);
    let m = [0, 0, 0];
    const keys = q.keys;
    if (keys.length) {
      m = keys[keys.length - 1].move;
      if (lt <= keys[0].t) m = keys[0].move;
      else for (let i = 0; i + 1 < keys.length; i++) {
        const a = keys[i], b = keys[i + 1];
        if (lt <= b.t) { const e = ease(b.ease)(win(lt, a.t, b.t)); m = [0, 1, 2].map(j => lerp(a.move[j], b.move[j], e)); break; }
      }
    } else m = [0, 0, q.stepIn || q.label ? 24 : 120 * EASE.out(win(lt, start, start + .5))];
    let fade = 1, shrink = 1;
    if (q.converge) {
      const k = EASE.smooth(win(lt, q.converge.at, q.converge.at + q.converge.len));
      const ang = (q.index * 2.39996) % (Math.PI * 2);
      m = [m[0] + Math.cos(ang) * 1200 * (1 - k), m[1] + Math.sin(ang) * 1200 * (1 - k), m[2]];
      shrink *= 1 - .45 * k;
    }
    for (const [fl, out] of [[q.flowsInto, false], [q.flowsOut, true]]) {
      if (!fl) continue;
      let k = EASE.smooth(win(lt, fl.at, fl.at + fl.len));
      if (out) k = 1 - k; else if (lt < fl.at) continue;
      shrink *= 1 - .85 * k; fade *= 1 - win(k, .8, 1);
    }
    if (q.stepIn) {
      const st = q.stepIn, k = EASE.cinematic(win(lt, st.at, st.at + st.len)) * (st.until === null ? 1 : 1 - EASE.cinematic(win(lt, st.until, st.until + st.len)));
      const off = (1 - k) * 1200, d = {top: [0, -1], bottom: [0, 1], left: [-1, 0], right: [1, 0]}[st.from] || [0, -1];
      m = [m[0] + d[0] * off, m[1] + d[1] * off, m[2]];
    }
    const [mx, my, mz] = m, s = 1 + mz / 520;
    Object.assign(clone.style, {left: `${r.x}px`, top: `${r.y}px`, width: `${r.w}px`, height: `${r.h}px`, opacity: 1,
      transform: `translate(calc(var(--p) * ${mx}), calc(var(--p) * ${my - scroll})) scale(${s * shrink})`,
      boxShadow: `0 calc(var(--p) * ${8 + mz / 6}) calc(var(--p) * ${16 + mz / 3}) rgba(0,0,0,${.12 + Math.min(mz, 240) / 900})`});
    clone.style.opacity = fade;
    if (q.stepIn || q.converge || q.flowsOut || q.flowsInto) { el.style.opacity = ''; el.style.filter = ''; } else { el.style.opacity = '.28'; el.style.filter = 'blur(2px)'; }
    let tag = clone.querySelector(':scope > .mk-lab');
    if (q.label && lt >= q.label.at) {
      if (!tag) { tag = document.createElement('div'); tag.className = 'mk-pill mk-lab'; clone.append(tag); }
      const life = EASE.spring(win(lt, q.label.at, q.label.at + .35));
      Object.assign(tag.style, {left: q.label.place === 'right' ? '100%' : '12px', top: q.label.place === 'below' ? '100%' : q.label.place === 'above' ? '0' : '50%', transform: `translate(${q.label.place === 'left' ? '-100%' : '0'}, -50%) scale(${.6 + .4 * life})`, background: P.ink, color: '#fff', fontSize: 'calc(var(--p)*12)'});
      tag.textContent = q.label.text;
    } else if (tag) tag.remove();
    if (q.becomes && lt >= q.becomes.at) {
      const to = findIn(v.si, q.becomes.into);
      const k = EASE.cinematic(win(lt, q.becomes.at, q.becomes.at + q.becomes.len));
      if (to) {
        const r2 = rectIn(to, v.si);
        Object.assign(clone.style, {left: `${lerp(r.x, r2.x, k)}px`, top: `${lerp(r.y, r2.y, k)}px`, width: `${lerp(r.w, r2.w, k)}px`, height: `${lerp(r.h, r2.h, k)}px`, opacity: 1 - k});
      }
    }
  }
}

// Film titles, drawn over every scene.
class TitleView {
  constructor(frame, shape) {
    const out = shape.width / shape.height;
    const fw = AR >= out ? 1 : AR / out, fh = AR >= out ? out / AR : 1;
    this.el = document.createElement('div'); this.el.className = 'sv'; this.el.style.zIndex = 5;
    this.el.innerHTML = `<div class="box" style="width:${fw * 100}%;height:${fh * 100}%;transform:translate(-50%,-50%)"><div class="stage"></div></div>`;
    frame.append(this.el);
    const stage = this.el.querySelector('.stage');
    this.texts = TITLES.map(t => makeText(stage, t));
  }
  draw(T) { for (const x of this.texts) drawText(x, T); }
}

// A frame in a shape, drawing the film at any moment, joins and all.
class Player {
  constructor(frame, shape) {
    this.frame = frame; this.shape = shape; this.views = new Map();
    frame.innerHTML = '';
    frame.style.aspectRatio = `${shape.width} / ${shape.height}`;
    frame.style.setProperty('--ar', shape.width / shape.height);
    this.titles = TITLES.length ? new TitleView(frame, shape) : null;
  }
  view(i) {
    let v = this.views.get(i);
    if (!v) { v = new SceneView(this.frame, SC[i], this.shape); this.views.set(i, v); }
    return v;
  }
  // The film at [T]: each scene on at T, at its own time, the incoming one
  // over the outgoing one through their join.
  drawFilm(T) {
    const pourBand = this.frame.querySelector(':scope > .pour');
    if (pourBand) pourBand.hidden = true;
    const on = SC.filter(s => T >= s.start - 1e-6 && T < s.start + s.length + 1e-6).map(s => s.i);
    const shown = new Set(on.length ? on : [SC.length - 1]);
    for (const [i, v] of this.views) v.el.hidden = !shown.has(i);
    for (const i of shown) {
      const v = this.view(i), sc = SC[i];
      v.el.hidden = false; v.el.style.cssText = '';
      v.draw(clamp(T - sc.start, 0, sc.length - 1e-3));
    }
    if (on.length === 2) {
      const [a, b] = on, j = SC[a].join || {kind: 'cut', len: 0};
      const p = clamp((T - SC[b].start) / Math.max(j.len, 1e-3)), e = EASE.smooth(p);
      const A = this.view(a).el, Bv = this.view(b).el;
      Bv.style.zIndex = 2;
      const dir = {left: [-1, 0], right: [1, 0], up: [0, -1], down: [0, 1]}[j.way] || [-1, 0];
      switch (j.kind) {
        case 'push': case 'whip': {
          A.style.transform = `translate(${dir[0] * e * 100}%, ${dir[1] * e * 100}%)`;
          Bv.style.transform = `translate(${-dir[0] * (1 - e) * 100}%, ${-dir[1] * (1 - e) * 100}%)`;
          if (j.kind === 'whip') { const bl = Math.sin(p * Math.PI) * 14; A.style.filter = Bv.style.filter = `blur(${bl}px)`; }
          break;
        }
        case 'zoom-through': A.style.transform = `scale(${1 + .7 * e})`; A.style.opacity = 1 - e; Bv.style.transform = `scale(${.75 + .25 * e})`; Bv.style.opacity = e; break;
        case 'wipe': case 'iris': Bv.style.clipPath = `circle(${e * 80}% at 50% 50%)`; break;
        case 'pour': {
          const behind = Math.max(0, (2.3 * p - 1.3) * 100), lead = Math.min(100, 2.3 * p * 100);
          const side = {left: 'right', right: 'left', up: 'bottom', down: 'top'}[j.way] || 'left';
          const inset = {left: `0 0 0 ${100 - behind}%`, right: `0 ${100 - behind}% 0 0`, up: `0 0 ${100 - behind}% 0`, down: `${100 - behind}% 0 0 0`}[j.way] || `0 ${100 - behind}% 0 0`;
          Bv.style.clipPath = `inset(${inset})`;
          const c = (j.colours && j.colours.length ? j.colours : [P.accent]);
          let band = this.frame.querySelector(':scope > .pour');
          if (!band) { band = document.createElement('div'); band.className = 'pour'; band.style.cssText = 'position:absolute;inset:0;z-index:4;pointer-events:none'; this.frame.append(band); }
          band.hidden = false;
          const from = Math.max(0, behind), to = lead;
          band.style.background = `linear-gradient(to ${({left: 'left', right: 'right', up: 'top', down: 'bottom'})[j.way] || 'right'}, transparent ${from}%, ${c[c.length - 1]} ${from}%, ${c[0]} ${to}%, transparent ${to}%)`;
          break;
        }
        case 'rings': {
          const dir = {left: -1, right: 1}[j.way] || -1;
          A.style.transform = `translateX(${dir * 35 * e}%)`; A.style.opacity = 1 - e;
          Bv.style.transform = `translateX(${-dir * 45 * (1 - e)}%) rotate(${-12 * (1 - e)}deg)`; Bv.style.opacity = Math.min(1, e * 2);
          break;
        }
        case 'blur': A.style.filter = `blur(${e * 16}px)`; Bv.style.opacity = e; Bv.style.filter = `blur(${(1 - e) * 16}px)`; break;
        default: Bv.style.opacity = e;
      }
    }
    if (this.titles) this.titles.draw(T);
  }
  // One scene alone at its own time [lt], as a panel shows it.
  drawScene(i, lt) {
    for (const [k, v] of this.views) v.el.hidden = k !== i;
    const v = this.view(i);
    v.el.hidden = false;
    v.draw(lt);
    if (this.titles) this.titles.draw(SC[i].start + lt);
  }
}

// The camera's move across a shot, as arrows on its panel.
function arrows(move, ratio) {
  const Hh = 160 / ratio, s = Math.min(1, Hh / 90);
  const corner = out => [[1,1],[-1,1],[1,-1],[-1,-1]].map(([sx, sy]) => {
    const x = sx > 0 ? 20 * s : 160 - 20 * s, y = sy > 0 ? 16 * s : Hh - 16 * s;
    const p = [x, y], q = [x + sx * 12 * s, y + sy * 7 * s];
    const [a, b] = out ? [q, p] : [p, q];
    return `M${a[0]} ${a[1]} L${b[0]} ${b[1]}`; });
  const top = 0.22 * Hh, low = 0.9 * Hh;
  const paths = {
    push: corner(false), into: corner(false), pull: corner(true),
    'turn-left': [`M${80 + 48 * s} ${top} Q80 ${top - 16 * s} 80 ${top - 4 * s}`],
    'turn-right': [`M${80 - 48 * s} ${top} Q80 ${top - 16 * s} 80 ${top - 4 * s}`],
    'pan-left': [`M${80 + 30 * s} ${low} L${80 - 20 * s} ${low}`], 'pan-right': [`M${80 - 30 * s} ${low} L${80 + 20 * s} ${low}`],
    'pan-up': [`M${160 - 10 * s} ${Hh / 2 + 15 * s} L${160 - 10 * s} ${Hh / 2 - 15 * s}`], 'pan-down': [`M${160 - 10 * s} ${Hh / 2 - 15 * s} L${160 - 10 * s} ${Hh / 2 + 15 * s}`],
  }[move];
  if (!paths) return '';
  return `<svg class="arrows" viewBox="0 0 160 ${Hh}" aria-hidden="true"><defs><marker id="ah" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="3.2" markerHeight="3.2" orient="auto"><path d="M0 0 L10 5 L0 10 z" fill="#FF6B00"/></marker></defs>
    ${paths.map(d => `<path d="${d}" fill="none" stroke="rgba(17,17,19,.5)" stroke-linecap="round" vector-effect="non-scaling-stroke" style="stroke-width:5px"/>`).join('')}
    ${paths.map(d => `<path d="${d}" fill="none" stroke="#FF6B00" stroke-linecap="round" marker-end="url(#ah)" vector-effect="non-scaling-stroke" style="stroke-width:2.6px"/>`).join('')}</svg>`;
}

// The moment a shot is best seen at, on its scene's clock: just after its
// last action or lift, else seven tenths of the way through.
function moment(s) {
  const sc = SC[s.scene], a = s.from - sc.start, b = s.to - sc.start;
  let last = null;
  for (const p of sc.phones) for (const x of [...p.actions, ...p.parts.flatMap(q => q.actions)]) {
    if (x.at >= a && x.at < b) last = Math.max(last ?? 0, x.at + Math.min(x.len, 1.2) * .85);
  }
  for (const p of sc.phones) for (const q of p.parts) if (q.lift !== null && q.lift >= a && q.lift < b) last = Math.max(last ?? 0, q.lift + .9);
  return clamp(last ?? a + (b - a) * .7, a + .05, b - .05);
}

// ── The page ─────────────────────────────────────────────────────────
const key = 'board:' + B.film;
let notes = {};
try { notes = JSON.parse(localStorage.getItem(key) || '{}'); } catch (e) {}
let shape = B.shapes[0];
const missing = [...new Set(SC.flatMap(s => s.phones.filter(p => !p.hidden).map(p => p.screen)))].filter(id => id && !(S.screens || {})[id]);
$('meta').innerHTML = [`${B.duration.toFixed(0)} s`, `${B.scenes.length} scene${B.scenes.length === 1 ? '' : 's'} · ${B.shots.length} shot${B.shots.length === 1 ? '' : 's'}`, B.shapes.map(s => s.name).join(' · ')].map(m => `<span>${esc(m)}</span>`).join('');
$('foot').textContent = REAL.draft
  ? (REAL.isFinal
    ? 'The film itself, as rendered: the app\'s real frames, full size.'
    : 'The app itself, from a draft of the film: half size, 15 frames a second, no motion blur. The final is full size and smooth.')
  : 'A sketch of the film, played from its script: the camera, the phones and the words move as written'
    + (missing.length ? `; screens are placeholders until the app's real frames are drawn` : ', the screens drawn from their sketches') + '.';

let main, playing = false, T = 0, last = 0;
// The draft, when there is one: the player plays the app's real frames.
const VID = REAL.draft && shape === B.shapes[0] ? (() => {
  const v = document.createElement('video');
  v.className = 'real'; v.src = REAL.draft; v.preload = 'auto'; v.playsInline = true;
  return v;
})() : null;
function buildMain() {
  main = new Player($('pf'), shape);
  if (VID && shape === B.shapes[0]) $('pf').append(VID);
  const tl = $('tl');
  tl.querySelectorAll('.sb').forEach(e => e.remove());
  B.shots.forEach((s, i) => {
    const d = document.createElement('div');
    d.className = 'sb';
    d.style.left = `${s.from / B.duration * 100}%`;
    d.style.width = `calc(${(s.to - s.from) / B.duration * 100}% - 2px)`;
    d.textContent = `${i + 1} ${s.sceneName}`;
    tl.insertBefore(d, $('phl'));
  });
  drawMain();
}
function drawMain() {
  main.drawFilm(T);
  $('tc').textContent = `${fmt(T)} / ${fmt(B.duration)}`;
  const i = B.shots.findIndex(s => T >= s.from && T < s.to);
  $('nowshot').textContent = i < 0 ? '' : `Shot ${i + 1} · ${B.shots[i].sceneName} · ${B.shots[i].camera}`;
  $('phl').style.left = `${T / B.duration * 100}%`;
  document.querySelectorAll('.card').forEach((c, j) => c.classList.toggle('on', playing && j === i));
}
function loop(now) {
  if (!playing) return;
  if (VID && shape === B.shapes[0]) T = VID.currentTime; else T += (now - last) / 1000;
  last = now;
  if (T >= B.duration) { T = B.duration - 1e-3; playing = false; $('play').textContent = '▶ Play'; }
  drawMain();
  if (!realOn()) syncMusic(T, playing);
  else if (!playing) VID.pause();
  if (playing) requestAnimationFrame(loop);
}
// The draft carries its own sound; the drawn film plays the music.
const realOn = () => !!VID && shape === B.shapes[0];
let stopAt = null;
function playFrom(t, until) {
  T = t; stopAt = until ?? null;
  if (realOn()) { VID.currentTime = t; VID.play().catch(() => {}); }
  playing = true; $('play').textContent = '❚❚ Pause';
  last = performance.now(); requestAnimationFrame(loop); if (!realOn()) syncMusic(T, true);
}
if (VID) VID.addEventListener('timeupdate', () => { if (stopAt != null && VID.currentTime >= stopAt) { stopAt = null; playing = false; VID.pause(); $('play').textContent = '▶ Play'; } });
$('play').addEventListener('click', () => {
  if (playing) { playing = false; $('play').textContent = '▶ Play'; if (realOn()) VID.pause(); else syncMusic(T, false); return; }
  playFrom(T >= B.duration - .01 ? 0 : T);
});
$('tl').addEventListener('click', e => { const r = $('tl').getBoundingClientRect(); T = clamp((e.clientX - r.left) / r.width) * B.duration * .9999; if (realOn()) VID.currentTime = T; drawMain(); if (!realOn()) syncMusic(T, playing); });

function field(label, html) { return `<div class="f"><span>${label}</span>${html}</div>`; }
// The still nearest a shot's moment [t], inside the shot when one is.
function stillFor(s, t) {
  const st = REAL.stills || [];
  const all = st.filter(x => x.t >= s.from && x.t < s.to);
  const inside = all.some(x => !x.join) ? all.filter(x => !x.join) : all;
  const pool = inside.length ? inside : st.filter(x => Math.abs(x.t - t) < 1);
  if (!pool.length) return null;
  return pool.reduce((a, b) => Math.abs(b.t - t) < Math.abs(a.t - t) ? b : a).src;
}
function renderPanels() {
  const notesKey = i => shape === B.shapes[0] ? String(i) : `${shape.name}|${i}`;
  $('board').innerHTML = '';
  B.shots.forEach((s, i) => {
    const first = i === 0 || B.shots[i - 1].scene !== s.scene;
    const card = document.createElement('article');
    card.className = 'card' + (first ? ' first' : '');
    card.id = `shot-${i + 1}`;
    const actions = s.actions.length === 1 ? `<p>${esc(s.actions[0])}</p>` : `<ul>${s.actions.map(a => `<li>${esc(a)}</li>`).join('')}</ul>`;
    card.innerHTML = `
      <div class="scn"><b>Scene ${s.scene + 1}</b> ${esc(s.sceneName)}<span class="sw">${s.ground.colours.map(c => `<i style="background:${c}"></i>`).join('')}</span></div>
      <div class="fw"><div class="frame" role="button" tabindex="0" aria-label="Play shot ${i + 1}"></div><span class="badge">${String(i + 1).padStart(2, '0')}</span><span class="playtag">▶ Play shot</span></div>
      <div class="body">
        <div class="ht"><h3>${esc(s.phones.map(p => p.screen).join(' + ') || s.sceneName)}</h3><span class="tm">${fmt(s.from)} – ${fmt(s.to)} · ${(s.to - s.from).toFixed(1)} s</span></div>
        ${s.actions.length ? field('App', actions) : ''}
        ${field('Camera', `<p>${esc(s.camera)}</p>`)}
        ${s.words.length ? field('On screen', `<p class="os">${s.words.map(esc).join('<br>')}</p>`) : ''}
        ${s.voice.length ? field('Voice', `<p class="vo">“${s.voice.map(esc).join(' ')}”</p>`) : ''}
        ${s.sounds.length ? field('Sound', `<p class="sd">${s.sounds.map(esc).join(' · ')}</p>`) : ''}
        ${s.then ? field('Then', `<p class="jn">${esc(s.then)} into scene ${s.scene + 2}</p>`) : ''}
        <textarea id="note-${i}" aria-label="Note on shot ${i + 1}" placeholder="Note on this shot${shape === B.shapes[0] ? '' : ' in ' + esc(shape.name)}">${esc(notes[notesKey(i)] || '')}</textarea>
      </div>`;
    $('board').append(card);
    const frame = card.querySelector('.frame'), fw = card.querySelector('.fw');
    const p = new Player(frame, shape);
    const sc = SC[s.scene], a = s.from - sc.start, b = s.to - sc.start, m = moment(s);
    p.drawScene(s.scene, m);
    const still = realOn() ? stillFor(s, sc.start + m) : null;
    if (still) frame.insertAdjacentHTML('beforeend', `<img class="real" alt="" src="${esc(still)}">`);
    frame.insertAdjacentHTML('beforeend', arrows(s.move, shape.width / shape.height));
    const play = () => {
      if (realOn()) { playFrom(s.from, s.to); $('pf').scrollIntoView({ block: 'nearest', behavior: 'smooth' }); return; }
      if (fw.classList.contains('playing')) return;
      fw.classList.add('playing');
      const t0 = performance.now(), svg = frame.querySelector('.arrows');
      if (svg) svg.style.opacity = 0;
      const f = now => {
        const lt = a + (now - t0) / 1000;
        p.drawScene(s.scene, Math.min(lt, b - 1e-3));
        if (lt < b) requestAnimationFrame(f);
        else setTimeout(() => { fw.classList.remove('playing'); p.drawScene(s.scene, m); if (svg) svg.style.opacity = 1; }, 700);
      };
      requestAnimationFrame(f);
    };
    frame.addEventListener('click', play);
    frame.addEventListener('keydown', e => { if (e.key === 'Enter' || e.key === ' ') { e.preventDefault(); play(); } });
    card.querySelector('textarea').addEventListener('input', e => { notes[notesKey(i)] = e.target.value; try { localStorage.setItem(key, JSON.stringify(notes)); } catch (_) {} });
  });
}

if (B.shapes.length > 1) {
  const seg = $('shapes');
  seg.hidden = false;
  seg.innerHTML = B.shapes.map((s, j) => `<button data-j="${j}" aria-pressed="${j === 0}">${esc(s.name)}</button>`).join('');
  seg.querySelectorAll('button').forEach(b => b.addEventListener('click', () => {
    shape = B.shapes[+b.dataset.j];
    seg.querySelectorAll('button').forEach(x => x.setAttribute('aria-pressed', String(x === b)));
    buildMain(); renderPanels();
  }));
}
T = B.shots.length ? SC[B.shots[0].scene].start + moment(B.shots[0]) : 0;
buildMain(); renderPanels();
// Draw again once the fonts and the screens have laid out: marks are
// placed from where the screens' blocks fall.
(document.fonts ? document.fonts.ready : Promise.resolve()).then(() => { drawMain(); renderPanels(); });

$('copy').addEventListener('click', () => {
  const line = (s, i, k, tag) => notes[k] && notes[k].trim() ? `Shot ${i + 1}${tag} (${fmt(s.from)}–${fmt(s.to)}, ${s.sceneName}): ${notes[k].trim()}` : null;
  const txt = B.shots.flatMap((s, i) => [line(s, i, String(i), ''), ...B.shapes.slice(1).map(sh => line(s, i, `${sh.name}|${i}`, ` in ${sh.name}`))]).filter(Boolean).join('\n')
    || 'No notes: make it as storyboarded.';
  const toast = $('toast');
  navigator.clipboard.writeText(txt).then(() => { toast.textContent = 'Copied'; })
    .catch(() => { const ta = $('copyfall'); ta.hidden = false; ta.value = txt; ta.select(); toast.textContent = 'Select and copy'; });
});
</script>
</body>
</html>
''';
