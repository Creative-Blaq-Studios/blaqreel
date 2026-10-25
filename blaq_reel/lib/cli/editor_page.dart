/// The studio's editor: the page `blaq_reel studio` serves at `/`.
///
/// The script is the timeline. A rail and a library on the left (screens,
/// script, looks, motion, text styles, voices, audio, media, AI), the
/// preview in the middle (a live sketch drawn from the plan, or the rendered
/// preview video, in four formats), an inspector on the right that edits the
/// spec, and the timeline across the foot with the tracks Look, Scenes,
/// Voice, Words, Actions, Music and Effects. It reads the narration plan from
/// `GET /api/n/plan` and saves with `PUT /api/spec`; see `docs/narration.md`.
///
/// `/?fixture=1` opens it on [editorFixturePlan] and [editorFixtureSpec] with
/// placeholder screens, so the page can be worked on with no app.
library;

import 'dart:convert';

import '../src/looks/catalogue.dart';
import 'pages.dart' show scrollbarCss;

/// The editor's page, with the slim scroll bars, the fixture and the looks
/// (`lookCatalogue`, refreshed from `/api/n/looks` once it loads) spliced
/// in.
final editorPage = _editorBase
    .replaceFirst('/*SCROLLBARS*/', scrollbarCss)
    .replaceFirst(
      '/*FIXTURE*/',
      '{"plan":$editorFixturePlan,"spec":$editorFixtureSpec,'
          '"draft":$editorFixtureDraft,'
          '"beats":$_fixtureBeats}',
    )
    .replaceFirst(
      '/*LOOKS*/',
      jsonEncode([for (final l in lookCatalogue) l.toJson()]),
    );

/// The beats the fixture's music has, as `GET /api/n/beats` answers: 120 BPM
/// from 0.3 s, a bar every fourth beat.
final _fixtureBeats = () {
  final beats = [for (var i = 0; i < 60; i++) 0.3 + i * 0.5];
  final bars = [for (var i = 0; i < beats.length; i += 4) beats[i]];
  return '{"available":true,"bpm":120.0,"confidence":0.9,"beatsPerBar":4,'
      '"barConfidence":0.8,"beats":$beats,"downbeats":$bars}';
}();

const _editorBase = r'''<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>BlaqReel Studio</title>
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="preconnect" href="https://fonts.gstatic.com" crossorigin>
<link href="https://fonts.googleapis.com/css2?family=Outfit:wght@400;500;600;700;800;900&family=JetBrains+Mono:wght@400;600&display=swap" rel="stylesheet">
<style>
/*SCROLLBARS*/
/* An editor shell: rail and library left, preview centre, inspector right,
   the timeline across the foot. Soft rounded panels on near-black. */
:root {
  color-scheme: dark;
  --app: #0c0c0e; --panel: #161619; --panel2: #1e1e22; --panel3: #26262b; --line: #2b2b31; --line2: #35353d;
  --text: #f3f3f5; --text2: #a3a3ad; --text3: #8a8a94;
  --accent: #FF6B00; --accent2: #ff8a3d;
  --ok: #22C55E; --warn: #FBBF24; --bad: #EF4444;
  --c-look: #c9c9d1; --c-scene: #8b5cf6; --c-voice: #3b9eff; --c-words: #1fb6c9; --c-act: #FF6B00; --c-music: #e8457c; --c-sfx: #f5b83d; --c-media: #22C55E; --c-motion: #A3E635;
  --r-lg: 18px; --r-md: 12px; --r-sm: 8px;
  --ui: 'Outfit', 'Helvetica Neue', Arial, sans-serif; --mono: 'JetBrains Mono', ui-monospace, Menlo, monospace;
  --k-ink: #17181A; --k-paper: #F1F1F3; --k-hl: #FFD97A;
  --k-display: 'Outfit', sans-serif; --k-text: 'Outfit', sans-serif; --display: 'Outfit', sans-serif;
}
* { box-sizing: border-box; }
[hidden] { display: none !important; }
html, body { height: 100%; }
body { margin: 0; background: var(--app); color: var(--text); font: 400 14px/1.45 var(--ui); -webkit-font-smoothing: antialiased; overflow: hidden; }
button { font: inherit; color: inherit; cursor: pointer; background: none; border: 0; }
button:disabled { cursor: default; opacity: .45; }
input, select, textarea { font: inherit; color: inherit; }
a { color: inherit; }
:focus-visible { outline: 2px solid var(--accent); outline-offset: 2px; }
.mono { font-family: var(--mono); }
.shell { height: 100%; display: grid; grid-template-columns: minmax(0, 1fr); grid-template-rows: 54px minmax(0, 1fr) minmax(170px, var(--tlH, 39%)); gap: 10px; padding: 10px; }
.panel { background: var(--panel); border-radius: var(--r-lg); border: 1px solid var(--line); min-width: 0; min-height: 0; }

/* Top bar */
.top { display: flex; align-items: center; gap: 12px; padding: 0 12px; }
.logo { display: flex; align-items: center; gap: 9px; font: 800 15px/1 var(--ui); letter-spacing: -.01em; white-space: nowrap; }
.logo i { width: 26px; height: 26px; border-radius: 8px; background: conic-gradient(from 210deg, #FF6B00, #ff9a3d, #8b5cf6, #3b9eff, #FF6B00); display: grid; place-items: center; flex: none; }
.logo i::after { content: ""; width: 10px; height: 10px; border-radius: 50%; background: var(--app); }
.logo span { color: var(--accent); }
.logo small { display: block; font: 500 11px/1.2 var(--ui); color: var(--text3); letter-spacing: 0; margin-top: 2px; }
.project { margin: 0 auto; display: flex; align-items: center; gap: 8px; padding: 7px 12px; border-radius: 10px; background: var(--panel2); color: var(--text2); font-size: 13px; white-space: nowrap; min-width: 0; max-width: 40%; }
.project b { color: var(--text); font-weight: 600; overflow: hidden; text-overflow: ellipsis; }
.chip { display: inline-flex; align-items: center; gap: 7px; padding: 7px 11px; border-radius: 10px; background: var(--panel2); color: var(--text2); font-size: 12.5px; white-space: nowrap; text-decoration: none; min-width: 0; }
.chip:hover { color: var(--text); }
.chip .dot { width: 7px; height: 7px; border-radius: 50%; background: var(--ok); box-shadow: 0 0 8px var(--ok); flex: none; }
.chip .dot.busy { background: var(--warn); box-shadow: 0 0 8px var(--warn); animation: pulse 1s infinite; }
.chip .dot.bad { background: var(--bad); box-shadow: 0 0 8px var(--bad); }
.chip.status { max-width: 300px; }
.chip.status span:last-child { overflow: hidden; text-overflow: ellipsis; }
@keyframes pulse { 50% { opacity: .35; } }
.btn-export { display: inline-flex; align-items: center; gap: 8px; padding: 9px 16px; border-radius: 11px; background: #fff; color: #0c0c0e; font-weight: 700; font-size: 13.5px; white-space: nowrap; }
.btn-export:hover { background: #ffe9db; }
.btn-export svg { width: 15px; height: 15px; }
.jobbar { position: fixed; left: 0; right: 0; top: 0; height: 3px; z-index: 90; background: rgba(255,107,0,.15); }
.jobbar i { display: block; height: 100%; width: 0; background: var(--accent); transition: width .4s; }
.jobbar.wait i { width: 100%; animation: pulse 1.2s ease-in-out infinite; }

/* Reel menu */
.menu { position: fixed; z-index: 65; background: #1c1c20; border: 1px solid var(--line2); border-radius: 14px; padding: 8px; width: min(360px, calc(100vw - 32px)); max-height: 70vh; overflow: auto; box-shadow: 0 16px 40px rgba(0,0,0,.5); }
.menu h4 { margin: 6px 8px; font: 600 11px/1 var(--mono); letter-spacing: .1em; text-transform: uppercase; color: var(--text3); }
.menu button, .menu a { display: flex; justify-content: space-between; gap: 10px; width: 100%; padding: 8px 10px; border-radius: 8px; font-size: 13px; text-align: left; text-decoration: none; }
.menu button:hover, .menu a:hover { background: var(--panel3); }
.menu .on { color: var(--accent2); }
.menu span { color: var(--text3); font: 400 11px var(--mono); }
.menu span.warn { color: var(--warn); }
.chip.variant b { color: var(--text); font: 600 11px var(--mono); letter-spacing: .06em; text-transform: uppercase; }
.vlangs { display: grid; grid-template-columns: repeat(auto-fill, minmax(150px, 1fr)); gap: 6px; }

/* Middle row */
.mid { --railW: 58px; --libW: 300px; --inspW: 300px; display: grid; grid-template-columns: var(--railW) var(--libW) minmax(0, 1fr) var(--inspW); gap: 10px; min-height: 0; position: relative; }
/* Drag the gaps to size the library, the inspector and the timeline */
.rz { position: absolute; top: 0; bottom: 0; width: 10px; cursor: col-resize; z-index: 6; touch-action: none; }
.rz-lib { left: calc(var(--railW) + 10px + var(--libW)); }
.rz-insp { right: var(--inspW); }
.rz-tl { position: absolute; left: 0; right: 0; top: 0; height: 7px; cursor: row-resize; z-index: 9; touch-action: none; }
.rz::after, .rz-tl::after { content: ""; position: absolute; border-radius: 2px; background: var(--accent); opacity: 0; transition: opacity .12s; }
.rz::after { left: 4px; width: 2px; top: 18px; bottom: 18px; }
.rz-tl::after { top: 1px; height: 2px; left: 24px; right: 24px; }
.rz:hover::after, .rz:focus-visible::after, .rz.on::after, .rz-tl:hover::after, .rz-tl:focus-visible::after, .rz-tl.on::after { opacity: .9; }
.rz:focus-visible, .rz-tl:focus-visible { outline: none; }
body.sizing, body.sizing * { user-select: none !important; }
/* Dragging on the preview or the timeline never selects page text */
.pv-stage, .tl, .marks, .parts, #lanes, .act, .clip { -webkit-user-select: none; user-select: none; }
/* A piece being dragged carries its own pixels; where it was is veiled until the next frame */
.marks .mk.carry { background-repeat: no-repeat; box-shadow: 0 10px 30px rgba(0,0,0,.45); }
.marks .hole { position: absolute; pointer-events: none; background: rgba(120,120,120,.35); backdrop-filter: blur(8px); -webkit-backdrop-filter: blur(8px); border-radius: 4px; }
.pv-frame.old { filter: none; }
/* The intro's pieces on the Words track */
.clip.words.intro { background: rgba(255,107,0,.16); border-color: rgba(255,107,0,.55); }
.clip.words.intro .ti { background: var(--accent); color: #111; }
.parts .pt.hl { background: rgba(255,107,0,.25); border-color: var(--accent); z-index: 4; }
.parts .pt.hl b { opacity: 1; }
.prow { display: grid; gap: 6px; padding: 9px 10px; border-radius: 10px; background: var(--panel2); border: 1px solid transparent; }
.prow:hover { border-color: var(--line2); }
.prow .ph { display: flex; gap: 8px; align-items: baseline; justify-content: space-between; min-width: 0; }
.prow .ph b { font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.prow .ph small { color: var(--text3); font: 500 10.5px var(--mono); white-space: nowrap; }
.prow .pm { display: flex; gap: 5px; flex-wrap: wrap; }
.prow .pm button { font: 600 10.5px/1 var(--mono); letter-spacing: .04em; padding: 5px 7px; border-radius: 6px; background: rgba(255,107,0,.16); color: var(--accent2); }
.prow .pm button.add { background: var(--panel3); color: var(--text2); }
body.sizing.cols, body.sizing.cols * { cursor: col-resize !important; }
body.sizing.rows, body.sizing.rows * { cursor: row-resize !important; }
.rail { display: flex; flex-direction: column; align-items: center; gap: 4px; padding: 10px 0; }
.rail button { width: 42px; height: 42px; border-radius: 12px; display: grid; place-items: center; color: var(--text3); position: relative; }
.rail button:hover { color: var(--text); background: var(--panel2); }
.rail button.on { color: var(--text); background: var(--panel3); }
.rail button.on::before { content: ""; position: absolute; left: -9px; top: 10px; bottom: 10px; width: 3px; border-radius: 2px; background: var(--accent); }
.rail svg { width: 19px; height: 19px; }
.rail .tipl { position: absolute; left: 50px; top: 50%; transform: translateY(-50%); background: #000; color: var(--text); font-size: 12px; padding: 4px 8px; border-radius: 6px; white-space: nowrap; pointer-events: none; opacity: 0; transition: opacity .12s; z-index: 20; }
.rail button:hover .tipl, .rail button:focus-visible .tipl { opacity: 1; }
.lib { display: flex; flex-direction: column; overflow: hidden; min-width: 0; }
.lib-h { padding: 14px 14px 10px; display: grid; gap: 10px; }
.lib-h h2 { margin: 0; font: 700 15px/1.2 var(--ui); display: flex; justify-content: space-between; align-items: center; }
.lib-h h2 small { font: 400 12px var(--ui); color: var(--text3); }
.search { display: flex; align-items: center; gap: 8px; background: var(--panel2); border-radius: 10px; padding: 0 10px; color: var(--text3); font-size: 13px; }
.search svg { width: 14px; height: 14px; flex: none; }
.search input { flex: 1; min-width: 0; background: transparent; border: 0; outline: 0; padding: 8px 0; color: var(--text); }
.lib-tabs { display: flex; gap: 4px; flex-wrap: wrap; }
.lib-tabs button { padding: 5px 10px; border-radius: 8px; font-size: 12px; color: var(--text2); background: var(--panel2); }
.lib-tabs button.on { background: var(--panel3); color: var(--text); box-shadow: inset 0 0 0 1px var(--line2); }
.lib-body { flex: 1; overflow: auto; padding: 4px 14px 14px; }
.grid2 { display: grid; grid-template-columns: repeat(auto-fill, minmax(124px, 1fr)); gap: 10px; }
.asset { border-radius: var(--r-md); background: var(--panel2); overflow: hidden; text-align: left; display: grid; border: 1px solid transparent; }
.asset:hover { border-color: var(--line2); }
.asset.on { border-color: var(--accent); box-shadow: 0 0 0 1px var(--accent); }
.asset .thumb { aspect-ratio: 4 / 5; background: #0b0b0d; display: grid; place-items: center; overflow: hidden; position: relative; }
.asset .thumb img { height: 92%; width: auto; max-width: 92%; object-fit: contain; border-radius: 8px; box-shadow: 0 6px 16px rgba(0,0,0,.4); }
.asset .thumb.wide { aspect-ratio: 16 / 9; }
.asset .cap { padding: 7px 9px 8px; font-size: 12px; color: var(--text2); display: flex; justify-content: space-between; gap: 6px; align-items: center; min-width: 0; }
.asset .cap b { color: var(--text); font-weight: 600; font-size: 12.5px; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.badge { font: 600 9.5px/1 var(--mono); letter-spacing: .06em; text-transform: uppercase; padding: 3px 5px; border-radius: 5px; background: var(--panel3); color: var(--text2); white-space: nowrap; }
.badge.new { background: rgba(255,107,0,.18); color: var(--accent2); }
.badge.warn { background: rgba(251,191,36,.16); color: var(--warn); }
.badge.ok { background: rgba(34,197,94,.14); color: var(--ok); }
.lib-cta { margin-top: 12px; width: 100%; padding: 10px; border-radius: 10px; border: 1px dashed var(--line2); color: var(--text2); font-size: 13px; display: flex; align-items: center; justify-content: center; gap: 8px; }
.lib-cta:hover { color: var(--text); border-color: var(--text3); }
.row-item { display: grid; grid-template-columns: 34px minmax(0, 1fr) auto; gap: 10px; align-items: center; padding: 9px; border-radius: 10px; background: var(--panel2); margin-bottom: 8px; text-align: left; width: 100%; border: 1px solid transparent; }
.row-item:hover { border-color: var(--line2); }
.row-item.on { border-color: var(--accent); }
.row-item .ic { width: 34px; height: 34px; border-radius: 9px; background: var(--panel3); display: grid; place-items: center; color: var(--text2); }
.row-item .ic svg { width: 16px; height: 16px; }
.row-item b { display: block; font-weight: 600; font-size: 13px; }
.row-item small { color: var(--text3); font-size: 11.5px; display: block; }
.sec-t { font: 600 11px/1 var(--mono); letter-spacing: .1em; text-transform: uppercase; color: var(--text3); margin: 14px 0 9px; }
.script-line { padding: 10px 11px; border-radius: 10px; background: var(--panel2); margin-bottom: 8px; font-size: 13px; line-height: 1.5; border: 1px solid transparent; cursor: pointer; text-align: left; width: 100%; display: block; }
.script-line:hover { border-color: var(--line2); }
.script-line.cur { border-color: var(--c-words); }
.script-line.on { border-color: var(--accent); }
.script-line.flag { border-color: rgba(251,191,36,.4); }
.script-line .why { display: block; margin-top: 6px; font-size: 11.5px; line-height: 1.4; color: var(--warn); }
.script-line .why:first-of-type { padding-top: 6px; border-top: 1px dashed var(--line2); }
.drafted { padding: 10px 11px; border-radius: 10px; background: rgba(251,191,36,.08); border: 1px solid rgba(251,191,36,.3); font-size: 12px; line-height: 1.45; color: var(--text2); margin-bottom: 10px; display: grid; gap: 4px; }
.drafted b { color: var(--text); }
.dlog { margin: 0; padding-left: 18px; color: var(--text2); display: grid; gap: 3px; font-size: 12px; max-height: 22vh; overflow: auto; }
.chk { display: flex; align-items: center; gap: 8px; font-size: 12.5px; color: var(--text2); }
.chk input { accent-color: var(--accent); }
.script-line .meta { justify-content: space-between; gap: 8px; font: 400 10.5px var(--mono); color: var(--text3); margin-bottom: 4px; }
mark { background: rgba(255,107,0,.18); color: var(--text); border-bottom: 1px solid var(--accent); padding: 0 2px; border-radius: 3px; }

/* Preview */
.preview { display: grid; grid-template-columns: minmax(0, 1fr); grid-template-rows: auto auto minmax(0, 1fr) auto; overflow: hidden; }
.pv-h { display: flex; align-items: center; gap: 8px; padding: 10px 12px; flex-wrap: wrap; }
.seg { display: flex; background: var(--panel2); border-radius: 10px; padding: 3px; gap: 2px; }
.seg button { padding: 5px 10px; border-radius: 8px; font-size: 12px; color: var(--text2); white-space: nowrap; }
.seg button.on { background: var(--panel3); color: var(--text); box-shadow: inset 0 0 0 1px var(--line2); }
.sp { flex: 1; }
.toggle { display: inline-flex; align-items: center; gap: 7px; font-size: 12px; color: var(--text2); white-space: nowrap; }
.sw { width: 30px; height: 18px; border-radius: 9px; background: var(--panel3); position: relative; transition: background .15s; flex: none; }
.sw::after { content: ""; position: absolute; left: 2px; top: 2px; width: 14px; height: 14px; border-radius: 50%; background: #d4d4d8; transition: transform .15s; }
.toggle.on .sw { background: var(--accent); }
.toggle.on .sw::after { transform: translateX(12px); background: #fff; }
.pv-stage { min-height: 0; display: grid; place-items: center; padding: 6px 16px; position: relative; overflow: hidden; }
.pv-foot { display: flex; align-items: center; gap: 10px; padding: 10px 14px; border-top: 1px solid var(--line); }
.time { font: 600 13px var(--mono); color: var(--text); font-variant-numeric: tabular-nums; padding: 6px 10px; border-radius: 9px; background: var(--panel2); white-space: nowrap; }
.time span { color: var(--text3); }
.tbtn { width: 34px; height: 34px; border-radius: 50%; display: grid; place-items: center; background: var(--panel2); color: var(--text2); flex: none; }
.tbtn:hover { color: var(--text); background: var(--panel3); }
.tbtn.on { color: var(--accent); }
.tbtn svg { width: 15px; height: 15px; }
.tbtn.play { width: 42px; height: 42px; background: #fff; color: #0c0c0e; }
.tbtn.play:hover { background: #ffe9db; }
.tbtn.play svg { width: 16px; height: 16px; }
.transport { display: flex; gap: 8px; align-items: center; margin: 0 auto; }
.pv-status { display: flex; align-items: center; gap: 8px; height: 32px; padding: 0 12px 0 14px; border-top: 1px solid var(--line); border-bottom: 1px solid var(--line); font-size: 12px; color: var(--text3); min-width: 0; }
.pv-status .pvd { width: 7px; height: 7px; border-radius: 50%; background: var(--line2); flex: none; }
.pv-status #staleText { flex: 1 1 auto; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.pv-status b { color: var(--text2); font-weight: 600; }
.pv-status[data-tone="ok"] .pvd { background: var(--ok); }
.pv-status[data-tone="ok"] b { color: var(--ok); }
.pv-status[data-tone="busy"] .pvd { background: var(--accent); animation: pvd 1s ease-in-out infinite; }
.pv-status[data-tone="busy"] b { color: var(--accent2); }
.pv-status[data-tone="warn"] .pvd { background: var(--warn); }
.pv-status[data-tone="warn"] b { color: var(--warn); }
.pv-status[data-tone="bad"] .pvd { background: var(--bad); }
.pv-status[data-tone="bad"] b { color: var(--bad); }
.pv-status .btn2.sm { flex: none; padding: 3px 9px; font-size: 11.5px; }
@keyframes pvd { 50% { opacity: .35; } }

/* The stage: a live sketch of the reel, or the rendered preview video */
.stage { position: relative; width: 100%; aspect-ratio: 16 / 9; container-type: inline-size; overflow: hidden; background: var(--k-paper); --pw: 22.26cqw; --ph: 48.4cqw; border-radius: 10px; box-shadow: 0 20px 50px rgba(0,0,0,.45); }
.stage.v { aspect-ratio: 9 / 16; --pw: 50.6cqw; --ph: 110cqw; }
.stage.sq { aspect-ratio: 1 / 1; --pw: 34cqw; --ph: 74cqw; }
.stage.pt { aspect-ratio: 4 / 5; --pw: 38cqw; --ph: 82.6cqw; }
.stage video { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: contain; background: #000; z-index: 4; }
.stage.stale video { filter: saturate(.55) brightness(.8); }
.k-ground { position: absolute; inset: 0; transition: background .4s; }
.k-copy { position: absolute; left: 6.5cqw; top: 0; bottom: 0; width: 41cqw; display: flex; flex-direction: column; justify-content: center; gap: 1.6cqw; color: var(--k-ink); z-index: 2; }
.k-chap { font: 700 1.25cqw/1 var(--k-text); letter-spacing: .14em; text-transform: uppercase; display: flex; gap: .8cqw; align-items: center; min-height: 1.3cqw; }
.k-chap b { background: var(--chip-bg, #17181A); color: var(--chip-fg, #FFD97A); padding: .45cqw .6cqw; font-weight: 700; }
.k-line { font: 700 3.5cqw/1.13 var(--k-display); letter-spacing: -.01em; min-height: 8cqw; }
.k-line .w { opacity: .2; transition: opacity .12s linear; }
.k-line .w.on { opacity: 1; }
.k-line .w.anc.on { background: linear-gradient(transparent 64%, var(--hl, #FFD97A) 64%); }
.rig { position: absolute; left: 56cqw; top: calc((56.25cqw - var(--ph)) / 2); width: var(--pw); height: var(--ph); transform-origin: 50% 50%; will-change: transform; z-index: 1; }
.phone { position: absolute; inset: 0; border-radius: calc(var(--pw) * .13); overflow: hidden; background: #fff; box-shadow: 0 0 0 calc(var(--pw) * .022) var(--k-ink), 0 2.4cqw 5cqw rgba(23,24,26,.28); }
.phone.picking { cursor: crosshair; box-shadow: 0 0 0 calc(var(--pw) * .022) var(--accent), 0 2.4cqw 5cqw rgba(23,24,26,.28); }
.scr { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; object-position: top; opacity: 0; pointer-events: none; }
.typed { position: absolute; background: var(--k-ink); color: #fff; font: 600 calc(var(--pw) * .041)/1.28 var(--k-text); display: none; overflow: hidden; padding: .3em .5em; border-radius: calc(var(--pw) * .02); }
.typed i { display: inline-block; width: .08em; height: 1em; background: var(--k-hl); vertical-align: -.12em; margin-left: .06em; animation: blink 1s steps(1) infinite; }
@keyframes blink { 50% { opacity: 0; } }
.heard { position: absolute; left: 6%; right: 6%; bottom: 13%; display: none; padding: .45em .6em; border-radius: calc(var(--pw) * .03); border: 1.5px dashed var(--accent); background: rgba(12,12,14,.82); color: #fff; font: 600 calc(var(--pw) * .038)/1.3 var(--k-text); pointer-events: none; z-index: 2; }
.heard b { display: block; font: 700 calc(var(--pw) * .026)/1.2 var(--mono, monospace); letter-spacing: .08em; text-transform: uppercase; color: var(--accent); margin-bottom: .2em; }
.heard i { display: inline-block; width: .08em; height: 1em; background: var(--accent); vertical-align: -.12em; margin-left: .06em; animation: blink 1s steps(1) infinite; }
.suggest { border: 1px dashed var(--accent); border-radius: 8px; padding: 8px 10px; }
.spot { position: absolute; border-radius: calc(var(--pw) * .03); box-shadow: 0 0 0 calc(var(--pw) * .012) var(--k-ink), 0 0 0 200cqw rgba(23,24,26,.26); opacity: 0; pointer-events: none; }
.liftc { position: absolute; border-radius: calc(var(--pw) * .035); background-repeat: no-repeat; opacity: 0; box-shadow: 0 1.6cqw 3cqw rgba(23,24,26,.35); pointer-events: none; }
.dim { position: absolute; inset: 0; background: rgba(23,24,26,.32); opacity: 0; pointer-events: none; }
.tap, .ring { position: absolute; width: calc(var(--pw) * .16); height: calc(var(--pw) * .16); margin: calc(var(--pw) * -.08) 0 0 calc(var(--pw) * -.08); border-radius: 50%; opacity: 0; pointer-events: none; }
.tap { background: rgba(23,24,26,.28); border: calc(var(--pw) * .012) solid rgba(255,255,255,.95); }
.ring { border: calc(var(--pw) * .01) solid var(--k-ink); }
.k-end { position: absolute; inset: 0; display: flex; flex-direction: column; align-items: center; justify-content: center; gap: 1.4cqw; opacity: 0; pointer-events: none; z-index: 3; color: var(--k-ink); text-align: center; padding: 0 8cqw; }
.k-end .mk { font: 800 6cqw/1 var(--k-display); letter-spacing: -.02em; }
.k-end p { font: 700 2.6cqw/1.1 var(--k-display); margin: 0; }
.stage.v .k-copy { left: 6cqw; right: 6cqw; width: auto; top: 0; bottom: 5cqw; justify-content: flex-end; }
.stage.v .k-chap { position: absolute; top: 6cqw; left: 0; font-size: 2.9cqw; }
.stage.v .k-line { font-size: 5.6cqw; min-height: 0; background: rgba(241,241,243,.94); color: #17181A; padding: 2.6cqw 3.4cqw; border-radius: 2cqw; }
.stage.v .k-line:empty { display: none; }
.stage.v .rig { left: calc((100cqw - var(--pw)) / 2); top: 16cqw; }
.stage.sq .k-copy, .stage.pt .k-copy { left: 5cqw; width: 44cqw; }
.stage.sq .k-line, .stage.pt .k-line { font-size: 4.6cqw; }
.stage.sq .rig { left: 56cqw; top: calc((100cqw - var(--ph)) / 2); }
.stage.pt .rig { left: 56cqw; top: calc((125cqw - var(--ph)) / 2); }
.stage.v .k-end .mk { font-size: 12cqw; }
.stage.v .k-end p { font-size: 6cqw; }
.safe { position: absolute; inset: 5% 6%; border: 1px dashed rgba(255,107,0,.8); border-radius: 4px; pointer-events: none; z-index: 6; }
.safe::after { content: "SAFE ZONE"; position: absolute; top: 4px; left: 6px; font: 600 9px var(--mono); color: var(--accent); letter-spacing: .1em; }
.stage.v .safe { inset: 8% 6% 20% 6%; }
.stage.pt .safe { inset: 6%; }
.sel-box { position: absolute; border: 1.5px solid var(--accent); box-shadow: 0 0 0 1px rgba(0,0,0,.25); pointer-events: none; z-index: 7; display: none; }
.sel-box i { position: absolute; width: 8px; height: 8px; background: #fff; border: 1.5px solid var(--accent); border-radius: 2px; }
.sel-box i:nth-child(1) { left: -4px; top: -4px; } .sel-box i:nth-child(2) { right: -4px; top: -4px; } .sel-box i:nth-child(3) { left: -4px; bottom: -4px; } .sel-box i:nth-child(4) { right: -4px; bottom: -4px; }
.sel-box.pt { width: 14px !important; height: 14px !important; margin: -7px 0 0 -7px; border-radius: 50%; }
.sel-box.pt i { display: none; }
.empty { display: grid; place-items: center; text-align: center; gap: 10px; color: var(--text2); padding: 24px; max-width: 460px; }
.empty h3 { margin: 0; font: 700 18px var(--ui); color: var(--text); }

/* Inspector */
.insp { display: flex; flex-direction: column; overflow: hidden; }
.insp-h { padding: 14px 16px 10px; display: flex; align-items: center; gap: 10px; border-bottom: 1px solid var(--line); min-width: 0; }
.insp-h .sw2 { width: 10px; height: 10px; border-radius: 3px; flex: none; }
.insp-h h2 { margin: 0; font: 700 15px/1.2 var(--ui); flex: 1 0 auto; max-width: 70%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.insp-h small { color: var(--text3); font: 400 11px var(--mono); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; min-width: 0; }
.insp-body { flex: 1; overflow: auto; padding: 6px 16px 16px; }
.field { padding: 12px 0; border-bottom: 1px solid var(--line); display: grid; gap: 8px; min-width: 0; }
.crow2 { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; }
.gwrap { display: grid; grid-template-columns: 34px minmax(0, 1fr); gap: 10px; align-items: start; }
.gthumb { width: 34px; height: 60px; border-radius: 7px; box-shadow: inset 0 0 0 1px rgba(255,255,255,.18); }
.gthumb.unset, .gbar.unset { background: repeating-conic-gradient(#3a3a42 0% 25%, #26262b 0% 50%) 50% / 10px 10px; }
.gbox { position: relative; padding-bottom: 22px; }
.gbar { height: 30px; border-radius: 8px; box-shadow: inset 0 0 0 1px rgba(255,255,255,.18); cursor: copy; }
.gstops { position: absolute; left: 0; right: 0; top: 24px; height: 22px; }
.gstop { position: absolute; top: 0; width: 16px; height: 20px; margin-left: -8px; border-radius: 4px 4px 6px 6px; background: var(--c); box-shadow: 0 0 0 2px var(--panel), 0 0 0 3px rgba(255,255,255,.5); cursor: ew-resize; touch-action: none; }
.gstop::before { content: ''; position: absolute; left: 50%; top: -6px; transform: translateX(-50%); border: 4px solid transparent; border-bottom-color: rgba(255,255,255,.7); }
.gstop.on { box-shadow: 0 0 0 2px var(--panel), 0 0 0 4px var(--accent); }
.gstop.on::before { border-bottom-color: var(--accent); }
.gstop.gone { opacity: .35; transform: translateY(8px); }
.gpresets { display: flex; flex-wrap: wrap; gap: 6px; align-items: center; }
.gpre { width: 34px; height: 24px; border-radius: 6px; box-shadow: inset 0 0 0 1px rgba(255,255,255,.2); }
.gpre:hover { box-shadow: 0 0 0 2px var(--accent); }
.garrow { width: 28px; height: 28px; border-radius: 7px; background: var(--panel2); color: var(--text2); font-size: 14px; border: 1px solid transparent; }
.garrow:hover { color: var(--text); }
.garrow.on { border-color: var(--accent); color: var(--text); }
.cpick { width: 30px; height: 30px; border-radius: 8px; flex: none; background: var(--c); box-shadow: inset 0 0 0 1px rgba(255,255,255,.2); position: relative; cursor: pointer; }
.cpick.unset { background: repeating-conic-gradient(#3a3a42 0% 25%, #26262b 0% 50%) 50% / 10px 10px; }
.cpick input { position: absolute; inset: 0; width: 100%; height: 100%; opacity: 0; cursor: pointer; }
.cdot { width: 20px; height: 20px; border-radius: 50%; box-shadow: inset 0 0 0 1px rgba(255,255,255,.28); flex: none; }
.cdot:hover { transform: scale(1.12); }
.cdot.on { box-shadow: 0 0 0 2px var(--panel), 0 0 0 3.5px var(--accent); }
.chip-t { font-size: 11px; padding: 4px 9px; border-radius: 7px; background: var(--panel2); color: var(--text2); border: 1px solid transparent; }
.chip-t.on { border-color: var(--accent); color: var(--text); }
.field:last-child { border-bottom: 0; }
.field > label, .field > .lab { font: 600 12px var(--ui); color: var(--text2); display: flex; justify-content: space-between; gap: 8px; }
.field > label span, .field > .lab span { color: var(--text); font-family: var(--mono); font-weight: 400; font-size: 11.5px; text-align: right; }
.inp { display: flex; align-items: center; gap: 8px; background: var(--panel2); border-radius: 9px; padding: 8px 10px; font-size: 13px; border: 1px solid transparent; min-width: 0; }
.inp:hover, .inp:focus-within { border-color: var(--line2); }
.inp select, .inp input { background: transparent; border: 0; flex: 1; min-width: 0; outline: 0; color: var(--text); width: 100%; }
.inp select option { background: #1e1e22; }
.inp em { font: 400 11px var(--mono); color: var(--text3); font-style: normal; }
.two { display: grid; grid-template-columns: 1fr 1fr; gap: 8px; }
.four { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 6px; }
.rng { -webkit-appearance: none; appearance: none; width: 100%; height: 4px; border-radius: 2px; background: var(--panel3); outline: 0; }
.rng::-webkit-slider-thumb { -webkit-appearance: none; width: 14px; height: 14px; border-radius: 50%; background: #fff; box-shadow: 0 0 0 3px rgba(255,107,0,.35); cursor: pointer; }
.rng::-moz-range-thumb { width: 14px; height: 14px; border-radius: 50%; background: #fff; border: 0; }
/* A slider row: the label on the left, the value on the right, filled to the value; drag anywhere on it. */
.field.scrubbed > label { display: none; }
.field.scrubbed > input.rng { display: none; }
.scrub { position: relative; display: flex; align-items: center; gap: 10px; height: 40px; padding: 0 14px; border-radius: 12px; background: var(--panel2); border: 1px solid var(--line); cursor: ew-resize; user-select: none; touch-action: none; overflow: hidden; outline: 0; }
.scrub:hover { border-color: var(--line2); }
.scrub:focus-visible { border-color: var(--accent); }
.scrub .sfill { position: absolute; top: 0; bottom: 0; background: var(--panel3); border-radius: 11px; transition: background .15s; }
.scrub.unset .sfill { background: transparent; }
.scrub .sgrip { position: absolute; top: 11px; bottom: 11px; width: 2px; margin-left: -9px; border-radius: 1px; background: rgba(255,255,255,.45); }
.scrub.drag .sgrip, .scrub:hover .sgrip { background: #fff; }
.scrub.unset .sgrip { opacity: 0; }
.scrub .szero { position: absolute; top: 12px; bottom: 12px; width: 1px; background: var(--line2); }
.scrub .slab { position: relative; font: 500 13px var(--ui, inherit); color: var(--text2); white-space: nowrap; }
.scrub .sdots { position: relative; flex: 1; height: 4px; background: radial-gradient(circle, var(--text3) 1.2px, transparent 1.7px) center / 22px 4px repeat-x; opacity: .45; }
.scrub .sval { position: relative; font: 600 13px var(--mono); color: var(--text); font-variant-numeric: tabular-nums; white-space: nowrap; }
.scrub.unset .sval { color: var(--text3); font-weight: 500; }
.scrub input.sedit { position: relative; width: 120px; text-align: right; background: transparent; border: 0; outline: 0; color: var(--text); font: 600 13px var(--mono); }
.opts { display: flex; flex-wrap: wrap; gap: 6px; }
.opts button { padding: 6px 10px; border-radius: 8px; background: var(--panel2); font-size: 12px; color: var(--text2); border: 1px solid transparent; }
.opts button.on { color: var(--text); border-color: var(--accent); background: rgba(255,107,0,.1); }
.btn2 { padding: 9px 12px; border-radius: 10px; background: var(--panel3); font-size: 12.5px; font-weight: 600; display: inline-flex; align-items: center; gap: 7px; justify-content: center; white-space: nowrap; }
.btn2:hover:not(:disabled) { background: #303037; }
.btn2.pri { background: var(--accent); color: #0c0c0e; }
.btn2.pri:hover:not(:disabled) { background: var(--accent2); }
.btn2.sm { padding: 5px 9px; font-size: 11.5px; border-radius: 8px; }
.btn2.danger { color: #f87171; }
.note { font-size: 12px; color: var(--text3); line-height: 1.45; }
.note.warn { color: var(--warn); }
.note.bad { color: #f87171; }
.note b { color: var(--text); font-weight: 600; }
textarea.textarea { background: var(--panel2); border-radius: 9px; padding: 9px 10px; font-size: 13px; line-height: 1.5; min-height: 72px; outline: 0; border: 1px solid transparent; resize: vertical; width: 100%; }
textarea.textarea:focus { border-color: var(--line2); }
.marked { font-size: 12.5px; line-height: 1.5; color: var(--text2); }
.mini-wrap { border-radius: 10px; overflow: hidden; position: relative; aspect-ratio: 16 / 9; }
.anc-row { display: grid; grid-template-columns: minmax(0, 1fr); gap: 6px; padding: 8px 9px; border-radius: 9px; background: var(--panel2); }
.anc-row b { font-size: 12.5px; font-weight: 600; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.anc-row .acts { display: flex; gap: 4px; flex-wrap: wrap; align-items: center; }
.addAct { background: var(--panel3); border: 0; border-radius: 6px; color: var(--text2); font-size: 11px; padding: 3px 4px; }
.pill { font: 600 10px/1 var(--mono); text-transform: uppercase; letter-spacing: .05em; padding: 4px 6px; border-radius: 6px; background: rgba(255,107,0,.16); color: var(--accent2); }
button.pill:hover { background: rgba(255,107,0,.3); }
.logbox { font: 400 11px/1.45 var(--mono); color: var(--text2); background: var(--panel2); border-radius: 9px; padding: 8px 10px; max-height: 140px; overflow: auto; white-space: pre-wrap; word-break: break-word; }

/* Timeline */
.tl { display: grid; grid-template-columns: minmax(0, 1fr); grid-template-rows: auto minmax(0, 1fr); overflow: hidden; position: relative; }
.tl-bar { display: flex; align-items: center; gap: 8px; padding: 9px 12px; border-bottom: 1px solid var(--line); flex-wrap: wrap; }
.tl-bar .grp { display: flex; gap: 4px; padding-right: 8px; border-right: 1px solid var(--line); align-items: center; }
.ibtn { width: 30px; height: 30px; border-radius: 8px; display: grid; place-items: center; color: var(--text2); }
.ibtn:hover:not(:disabled) { background: var(--panel3); color: var(--text); }
.ibtn.on { color: var(--accent); }
.ibtn svg { width: 15px; height: 15px; }
.tl-bar .note { min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; flex: 0 1 auto; }
.zoom { display: flex; align-items: center; gap: 8px; color: var(--text3); }
.zoom .rng { width: 120px; }
.tl-main { display: grid; grid-template-columns: 150px minmax(0, 1fr); min-height: 0; overflow: hidden; }
.heads { border-right: 1px solid var(--line); overflow: hidden; }
.heads .rh { height: 38px; border-bottom: 1px solid var(--line); }
.th { height: var(--h, 46px); display: flex; align-items: center; gap: 8px; padding: 0 10px 0 12px; border-bottom: 1px solid var(--line); }
.th b { font: 600 11px/1 var(--mono); letter-spacing: .08em; text-transform: uppercase; flex: 1; display: flex; align-items: center; gap: 7px; }
.th b i { width: 8px; height: 8px; border-radius: 2px; }
.th button { width: 22px; height: 22px; border-radius: 6px; color: var(--text3); display: grid; place-items: center; }
.th button:hover { color: var(--text); background: var(--panel3); }
.th button.off { color: #555; }
.th svg { width: 13px; height: 13px; }
.lanes-wrap { overflow: auto; position: relative; }
.lanes { position: relative; min-height: 100%; }
.ruler { height: 38px; border-bottom: 1px solid var(--line); position: sticky; top: 0; background: var(--panel); z-index: 5; cursor: pointer; }
.ruler .tk { position: absolute; bottom: 0; height: 7px; border-left: 1px solid var(--line2); }
.ruler .tk.maj { height: 12px; border-color: var(--text3); }
.ruler .tk span { position: absolute; left: 4px; bottom: 23px; font: 400 10px var(--mono); color: var(--text3); white-space: nowrap; }
.ruler .chap { position: absolute; top: 16px; background: var(--panel); padding-right: 4px; font: 600 9.5px/1 var(--mono); color: var(--c-words); white-space: nowrap; padding-left: 4px; border-left: 2px solid var(--c-words); pointer-events: none; }
.lane { height: var(--h, 46px); border-bottom: 1px solid var(--line); position: relative; }
/* The groups: Video, Layers, Audio. */
.heads .tg, .lanes .lg { height: 20px; border-bottom: 1px solid var(--line); background: var(--app); }
.heads .tg { font: 600 9.5px/20px var(--mono); letter-spacing: .14em; text-transform: uppercase; color: var(--text3); padding-left: 12px; }
.clip.media { background: rgba(34,197,94,.16); border-color: rgba(34,197,94,.55); color: #c8f7d8; cursor: grab; }
.clip.media img { height: 22px; width: auto; max-width: 40px; object-fit: contain; flex: none; border-radius: 3px; background: rgba(255,255,255,.08); }
.clip.media .mh { position: absolute; top: 0; bottom: 0; width: 7px; cursor: ew-resize; z-index: 2; }
.clip.media .mh.l { left: 0; } .clip.media .mh.r { right: 0; }
.bin { display: grid; grid-template-columns: repeat(auto-fill, minmax(86px, 1fr)); gap: 8px; }
.bin-it { display: grid; gap: 6px; padding: 6px; border-radius: 10px; background: var(--panel2); border: 1px solid transparent; text-align: left; font-size: 11px; color: var(--text2); cursor: grab; min-width: 0; }
.bin-it span:last-child { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.bin-it:hover { border-color: var(--line2); color: var(--text); }
.bin-th { height: 54px; border-radius: 7px; background: repeating-conic-gradient(#e9e9ee 0% 25%, #f7f7f9 0% 50%) 50% / 12px 12px; display: grid; place-items: center; overflow: hidden; }
.bin-th img { max-width: 86%; max-height: 80%; object-fit: contain; }
.bin-it.light .bin-th { background: repeating-conic-gradient(#2a2a30 0% 25%, #222227 0% 50%) 50% / 12px 12px; }
.bin-it.add .bin-th { background: var(--panel3); color: var(--text2); font-size: 22px; }
.bin-it.add { cursor: pointer; }
.media-pv { height: 90px; border-radius: 10px; background: repeating-conic-gradient(#e9e9ee 0% 25%, #f7f7f9 0% 50%) 50% / 14px 14px; display: grid; place-items: center; overflow: hidden; }
.media-pv.light { background: repeating-conic-gradient(#2a2a30 0% 25%, #222227 0% 50%) 50% / 14px 14px; }
.media-pv img { max-width: 80%; max-height: 80%; object-fit: contain; }
.stage.drop::after { content: 'Drop it here'; position: absolute; inset: 8px; border: 2px dashed var(--accent); border-radius: 10px; z-index: 20; display: grid; place-items: end center; padding-bottom: 12px; font: 600 11px var(--mono); color: #fff; text-shadow: 0 1px 4px #000; pointer-events: none; }
.lane-note { position: absolute; left: 10px; top: 50%; transform: translateY(-50%); white-space: nowrap; }
/* Scenes: the look as a strip over them, and a chip at each change. */
.clip.look.strip { top: 3px; bottom: auto; height: 17px; border-radius: 6px; font-size: 10px; padding: 0 6px; gap: 5px; }
.clip.look.strip .lk { width: 20px; height: 11px; border-radius: 3px; }
.lane[data-k="scene"] .clip.scene { top: 24px; bottom: 4px; }
.lane[data-k="scene"] .clip.scene.after span { padding-left: 26px; }
.lane[data-k="scene"] .clip.scene.after img + span { padding-left: 0; }
.lane[data-k="scene"] .clip.scene.after img { margin-left: 26px; }
.txc { position: absolute; top: 25px; transform: translate(-50%, -50%); z-index: 3; background: #0c0c0e; border: 1px solid rgba(255,255,255,.3); color: var(--text2); font: 600 9px/1 var(--mono); letter-spacing: .08em; text-transform: uppercase; padding: 5px 7px; border-radius: 99px; white-space: nowrap; }
.txc:hover { border-color: #fff; color: #fff; }
.txc.own { color: #fff; border-color: rgba(255,255,255,.7); }
.txc.sel { background: #fff; color: #000; border-color: #fff; }
/* Actions: bars from start to letting go, with grips at the ends that can move. */
.abar { position: absolute; height: 17px; border-radius: 5px; background: color-mix(in srgb, var(--k) 26%, var(--panel2)); border: 1px solid color-mix(in srgb, var(--k) 72%, transparent); color: #fff; font: 600 9.5px/15px var(--mono); padding: 0 7px; display: flex; align-items: center; cursor: grab; user-select: none; overflow: hidden; z-index: 2; --k: var(--c-act); }
.abar span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; min-width: 0; }
.abar b { text-transform: uppercase; letter-spacing: .06em; color: color-mix(in srgb, var(--k) 70%, #fff); font-weight: 700; }
.abar:hover { filter: brightness(1.15); }
.abar.sel { outline: 2px solid #fff; outline-offset: -1px; z-index: 3; }
.abar.dragging { opacity: .45; }
.abar.onbeat { box-shadow: inset 0 -2px 0 var(--c-music); }
.abar .hl, .abar .hr { position: absolute; top: 0; bottom: 0; width: 7px; cursor: ew-resize; z-index: 1; }
.abar .hl { left: 0; border-left: 2px solid color-mix(in srgb, var(--k) 80%, #fff); }
.abar .hr { right: 0; border-right: 2px solid color-mix(in srgb, var(--k) 80%, #fff); }
.abar.k-focus { --k: #FBBF24; } .abar.k-tap { --k: #e9e9ee; } .abar.k-type, .abar.k-hear { --k: var(--c-voice); }
.abar.k-pill, .abar.k-tip, .abar.k-count { --k: var(--c-words); } .abar.k-orbit, .abar.k-diagram, .abar.k-hero, .abar.k-clip { --k: var(--c-scene); }
/* Motion: a bar from its word to its rest, a diamond at each keyframe. */
.abar.k-camera, .abar.k-move { --k: var(--c-motion); } .abar.k-lens { --k: #5EEAD4; }
.abar.mbar { height: 22px; padding-left: 9px; align-items: flex-start; line-height: 14px; }
.abar.mbar.stays { border-right-style: dashed; }
.abar .kf { position: absolute; bottom: 2px; width: 5px; height: 5px; margin-left: -2.5px; background: color-mix(in srgb, var(--k) 55%, #fff); transform: rotate(45deg); pointer-events: none; z-index: 1; }
.abar .kl { position: absolute; bottom: 4px; height: 1px; background: color-mix(in srgb, var(--k) 55%, #fff); opacity: .7; pointer-events: none; }
/* The transition picker. */
.txpop { position: fixed; z-index: 90; width: 300px; background: #1c1c20; border: 1px solid var(--line2); border-radius: 14px; padding: 12px; display: grid; gap: 10px; box-shadow: 0 18px 50px rgba(0,0,0,.55); }
.txh { display: flex; align-items: center; gap: 8px; font-weight: 700; font-size: 13px; }
.txh em { font-style: normal; color: var(--accent); }
.txh button { margin-left: auto; color: var(--text3); width: 24px; height: 24px; border-radius: 6px; }
.txg { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 6px; }
.txo { display: grid; gap: 5px; justify-items: center; padding: 8px 4px 6px; border-radius: 9px; background: var(--panel2); border: 1px solid transparent; font-size: 11.5px; color: var(--text2); }
.txo:hover { color: var(--text); border-color: var(--line2); }
.txo.on, .txdef.on { border-color: var(--accent); color: var(--text); }
.txdef { padding: 7px 10px; border-radius: 9px; background: var(--panel2); border: 1px solid transparent; font-size: 12px; color: var(--text2); text-align: left; }
.txm { position: relative; width: 46px; height: 30px; border-radius: 5px; overflow: hidden; background: #0c0c0e; perspective: 120px; }
.txm i { position: absolute; inset: 4px 10px; border-radius: 3px; }
.txm .a { background: var(--c-scene); } .txm .b { background: var(--k-hl, #FFD97A); }
.tm-cut .a { animation: mxCutA 2.2s infinite steps(1); } .tm-cut .b { animation: mxCutB 2.2s infinite steps(1); }
@keyframes mxCutA { 0% { opacity: 1 } 50% { opacity: 0 } } @keyframes mxCutB { 0% { opacity: 0 } 50% { opacity: 1 } }
.tm-fade .a { animation: mxFA 2.2s infinite; } .tm-fade .b { animation: mxFB 2.2s infinite; }
@keyframes mxFA { 0%, 25% { opacity: 1 } 75%, 100% { opacity: 0 } } @keyframes mxFB { 0%, 25% { opacity: 0 } 75%, 100% { opacity: 1 } }
.tm-push .a { animation: mxPA 2.2s infinite ease-in-out; } .tm-push .b { animation: mxPB 2.2s infinite ease-in-out; }
@keyframes mxPA { 0%, 25% { transform: translateX(0) } 75%, 100% { transform: translateX(-170%) } } @keyframes mxPB { 0%, 25% { transform: translateX(170%) } 75%, 100% { transform: translateX(0) } }
.tm-morph .a { animation: mxMA 2.2s infinite ease-in-out; } .tm-morph .b { animation: mxMB 2.2s infinite ease-in-out; }
@keyframes mxMA { 0%, 25% { transform: scale(1); border-radius: 3px; opacity: 1 } 50% { transform: scale(.35); border-radius: 50%; opacity: 1 } 50.1%, 100% { opacity: 0 } }
@keyframes mxMB { 0%, 49.9% { opacity: 0 } 50% { transform: scale(.35); border-radius: 50%; opacity: 1 } 75%, 100% { transform: scale(1); border-radius: 3px; opacity: 1 } }
.tm-zoom .a { animation: mxZA 2.2s infinite ease-in; } .tm-zoom .b { animation: mxZB 2.2s infinite ease-out; }
@keyframes mxZA { 0%, 25% { transform: scale(1); opacity: 1 } 75%, 100% { transform: scale(3); opacity: 0 } } @keyframes mxZB { 0%, 25% { transform: scale(.5); opacity: 0 } 75%, 100% { transform: scale(1); opacity: 1 } }
.tm-fly .a { animation: mxYA 2.2s infinite ease-in-out; } .tm-fly .b { animation: mxYB 2.2s infinite ease-in-out; }
@keyframes mxYA { 0%, 25% { transform: translate(0, 0) scale(1); opacity: 1 } 75%, 100% { transform: translate(-120%, -80%) scale(.4); opacity: 0 } }
@keyframes mxYB { 0%, 25% { transform: translate(120%, 80%) scale(.4); opacity: 0 } 75%, 100% { transform: translate(0, 0) scale(1); opacity: 1 } }
@media (prefers-reduced-motion: reduce) { .txm i { animation: none !important; } }
.lane.off .clip, .lane.off .act { opacity: .3; }
.clip { position: absolute; top: 4px; bottom: 4px; border-radius: 9px; overflow: hidden; cursor: pointer; display: flex; align-items: center; gap: 6px; padding: 0 8px; font-size: 11.5px; font-weight: 600; white-space: nowrap; color: #fff; border: 1.5px solid transparent; user-select: none; }
.clip:hover { filter: brightness(1.12); }
.clip.sel { border-color: #fff; box-shadow: 0 0 0 2px rgba(255,255,255,.18); }
.clip.sel::before, .clip.sel::after { content: ""; position: absolute; top: 50%; width: 4px; height: 50%; transform: translateY(-50%); background: #fff; border-radius: 2px; }
.clip.sel::before { left: 2px; } .clip.sel::after { right: 2px; }
.clip.scene { background: linear-gradient(180deg, #9d74ff, #7c4ded); }
/* A scene's right edge: drag it to hold the screen longer or shorter. */
.clip.scene .st { position: absolute; top: 0; bottom: 0; right: 0; width: 9px; cursor: ew-resize; z-index: 2; border-right: 3px solid rgba(255,255,255,.55); border-radius: 0 6px 6px 0; }
.clip.scene .st:hover, .clip.scene.trimming .st { border-right-color: #fff; background: linear-gradient(90deg, transparent, rgba(255,255,255,.18)); }
.clip.scene img { height: 34px; width: auto; flex: none; border-radius: 4px; box-shadow: 0 0 0 1px rgba(0,0,0,.3); }
.clip.look { background: rgba(201,201,209,.12); color: var(--text); border: 1px solid var(--line2); font-weight: 500; }
.clip.look.live { border-color: var(--accent); background: rgba(255,107,0,.12); }
.clip.look .lk { width: 30px; height: 18px; border-radius: 4px; overflow: hidden; position: relative; flex: none; }
.clip.voice { background: rgba(59,158,255,.18); border-color: rgba(59,158,255,.5); color: #cfe6ff; }
.clip.voice.stale { background: repeating-linear-gradient(135deg, rgba(59,158,255,.14) 0 8px, rgba(59,158,255,.06) 8px 16px); border-style: dashed; }
.clip.voice canvas { position: absolute; inset: 0; width: 100%; height: 100%; }
.clip.voice span { position: relative; z-index: 1; background: rgba(12,12,14,.55); padding: 1px 5px; border-radius: 4px; font-size: 10.5px; }
.clip.words { background: linear-gradient(180deg, #2bc6d8, #1a9fb0); }
.clip.words .ti { width: 16px; height: 16px; border-radius: 4px; background: rgba(255,255,255,.25); display: grid; place-items: center; font: 800 10px var(--ui); flex: none; }
.clip.music { background: rgba(232,69,124,.16); border-color: rgba(232,69,124,.45); color: #ffd1e1; }
.clip.music svg.wave { position: absolute; inset: 0; width: 100%; height: 100%; }
.clip.music span { position: relative; z-index: 1; }
.clip.music svg line.bt { stroke: rgba(255,255,255,.38); stroke-width: 1; vector-effect: non-scaling-stroke; }
.clip.music svg line.bar { stroke: rgba(255,255,255,.92); stroke-width: 1.6; vector-effect: non-scaling-stroke; }
.act.onbeat i { box-shadow: 0 0 0 2px var(--panel), 0 0 0 4px var(--c-music); }
.clip.sfx { background: rgba(245,184,61,.18); border-color: rgba(245,184,61,.55); color: #ffe4ad; padding: 0 5px; font-size: 9.5px; justify-content: flex-start; border-radius: 5px; }
.clip.sfx.r1 { top: 2px; bottom: 52%; } .clip.sfx.r2 { top: 52%; bottom: 2px; }
.act { position: absolute; top: 50%; transform: translate(-50%, -50%); display: flex; flex-direction: column; align-items: center; gap: 3px; cursor: pointer; z-index: 2; }
.act i { width: 12px; height: 12px; background: var(--c-act); transform: rotate(45deg); border-radius: 2px; box-shadow: 0 0 0 2px var(--panel); }
.act span { font: 600 9px/1 var(--mono); color: var(--accent2); letter-spacing: .04em; text-transform: uppercase; white-space: nowrap; background: var(--panel); padding: 1px 3px; border-radius: 3px; }
.act.l2 span { order: -1; }
.act.sel i { background: #fff; }
.act:hover i { transform: rotate(45deg) scale(1.2); }
.head { position: absolute; top: 0; bottom: 0; width: 2px; background: var(--accent); z-index: 6; pointer-events: none; left: 0; }
.head::before { content: ""; position: absolute; top: 0; left: -6px; width: 14px; height: 16px; background: var(--accent); border-radius: 4px 4px 7px 7px; pointer-events: auto; cursor: ew-resize; }
.tl-msg { position: absolute; left: calc(50% + 75px); top: 89px; transform: translateX(-50%); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; padding: 5px 12px !important; font-size: 12px !important; z-index: 8; background: rgba(12,12,14,.92); border: 1px solid var(--line2); border-radius: 12px; padding: 10px 14px; font-size: 12.5px; color: var(--text2); max-width: min(560px, 90%); text-align: center; }
.tl-msg b { color: var(--warn); }

/* Context menu, modal, Claude Code, toasts */
.ctx { position: fixed; z-index: 60; background: #1c1c20; border: 1px solid var(--line2); border-radius: 12px; padding: 6px; min-width: 210px; box-shadow: 0 16px 40px rgba(0,0,0,.5); }
.ctx button { display: flex; justify-content: space-between; gap: 14px; width: 100%; padding: 7px 10px; border-radius: 7px; font-size: 13px; color: var(--text); text-align: left; }
.ctx button:hover:not(:disabled) { background: var(--panel3); }
.ctx button span { color: var(--text3); font: 400 11px var(--mono); }
.ctx hr { border: 0; border-top: 1px solid var(--line); margin: 5px 4px; }
.ctx .danger { color: #f87171; }
.modal-bg { position: fixed; inset: 0; background: rgba(0,0,0,.6); backdrop-filter: blur(6px); z-index: 70; display: grid; place-items: center; padding: 20px; }
.modal { width: min(580px, 100%); background: #18181b; border: 1px solid var(--line2); border-radius: 20px; padding: 22px; display: grid; gap: 16px; box-shadow: 0 30px 80px rgba(0,0,0,.6); max-height: 100%; overflow: auto; }
.modal h3 { margin: 0; font: 700 18px var(--ui); display: flex; justify-content: space-between; align-items: center; gap: 12px; }
.modal .field { padding: 0; border-bottom: 0; }
.modal pre { margin: 0; font: 400 12px/1.5 var(--mono); background: var(--panel2); border-radius: 10px; padding: 12px; max-height: 48vh; overflow: auto; white-space: pre-wrap; }
.fmts { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px; }
.fmt { border-radius: 12px; background: var(--panel2); padding: 12px 8px; display: grid; justify-items: center; gap: 8px; border: 1px solid transparent; font-size: 12px; color: var(--text2); }
.fmt.on { border-color: var(--accent); color: var(--text); }
.fmt i { border: 1.5px solid currentColor; border-radius: 3px; display: block; }
.outs { display: grid; gap: 6px; }
.out { display: grid; grid-template-columns: minmax(0, 1fr) auto; gap: 10px; align-items: center; font-size: 13px; padding: 8px 10px; border-radius: 9px; background: var(--panel2); }
.out > span { overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.out .bts { display: flex; gap: 4px; }
.out em { font: 400 11px var(--mono); color: var(--text3); font-style: normal; }
.out img { height: 26px; width: 46px; object-fit: cover; border-radius: 5px; vertical-align: middle; margin-right: 8px; }
.dopts { display: grid; gap: 6px; }
.dopts .irow { cursor: pointer; }
.dopts input[type=checkbox] { accent-color: var(--accent); width: 16px; height: 16px; margin: 0; }
.drange { display: flex; flex-wrap: wrap; gap: 8px; align-items: center; padding: 0 2px 0 28px; }
.drange .inp { width: 124px; }
.pbar { height: 5px; border-radius: 3px; background: var(--panel3); overflow: hidden; }
.pbar i { display: block; height: 100%; width: 0; background: var(--accent); border-radius: 3px; transition: width .3s linear; }
.irow { display: grid; grid-template-columns: auto minmax(0, 1fr) auto; gap: 10px; align-items: center; padding: 8px 10px; border-radius: 9px; background: var(--panel2); font-size: 13px; }
.irow small { display: block; color: var(--text3); font-size: 11.5px; }
.irow.staged { opacity: .55; }
.ilist { display: grid; gap: 6px; max-height: 40vh; overflow: auto; }
.ilist.inv { max-height: none; overflow: visible; }
.ilist.inv .irow { cursor: pointer; }
.busy-note { display: flex; gap: 8px; align-items: center; justify-content: space-between; color: var(--accent2); }
.vlist { display: grid; gap: 8px; max-height: 60vh; overflow: auto; margin: 6px 0 12px; }
.vrow { display: grid; grid-template-columns: 96px minmax(0, 1fr) auto; gap: 12px; align-items: center; padding: 8px; border-radius: 10px; background: var(--panel2); font-size: 13px; }
.vrow small { display: block; color: var(--text3); font-size: 11.5px; margin-top: 3px; }
.vrow .bts { display: flex; gap: 6px; flex-wrap: wrap; justify-content: flex-end; }
.vthumb { display: block; padding: 0; border: 0; cursor: pointer; width: 96px; height: 54px; border-radius: 6px; overflow: hidden; background: var(--panel3); }
.vthumb img { width: 100%; height: 100%; object-fit: cover; display: block; }
/* The real preview: a frame from the renderer, and what the preview shows */
.pv-frame { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: contain; z-index: 4; }
.pv-live { position: absolute; inset: 0; width: 100%; height: 100%; border: 0; display: block; z-index: 4; pointer-events: none; background: #0c0c0e; }
.pv-frame.old { filter: saturate(.55) brightness(.75); }
/* Marks: the intro, end card and spoken words, picked and moved on the real frame */
.marks { position: absolute; inset: 0; z-index: 6; pointer-events: none; }
.marks .mk { position: absolute; pointer-events: auto; cursor: move; border: 1px dashed transparent; border-radius: 4px; touch-action: none; }
.marks .mk:hover { border-color: rgba(95,176,255,.95); background: rgba(95,176,255,.07); }
.marks .mk.on, .marks .mk.moving { border: 1.5px solid var(--accent); background: rgba(255,107,0,.07); }
.marks .mk b { position: absolute; left: -1px; bottom: 100%; font: 600 9.5px/1.35 var(--mono); padding: 1px 5px; border-radius: 3px 3px 0 0; background: rgba(28,72,130,.95); color: #fff; white-space: nowrap; opacity: 0; pointer-events: none; }
.marks .mk:hover b, .marks .mk.on b { opacity: 1; }
.marks .mk.on b { background: var(--accent); color: #111; }
.marks .mk i { position: absolute; right: -6px; bottom: -6px; width: 12px; height: 12px; border-radius: 3px; background: var(--accent); border: 2px solid #111; cursor: nwse-resize; display: none; }
.marks .mk:hover i, .marks .mk.on i { display: block; }
.xy { display: grid; grid-template-columns: 1fr 1fr auto; gap: 6px; align-items: center; }
.xy input { width: 100%; }
.swatch { display: flex; gap: 6px; align-items: center; }
.swatch input[type=color] { width: 34px; height: 26px; padding: 0; border: 1px solid var(--line2); border-radius: 6px; background: none; }
/* Parts: every named part of the screen, over the flat phone */
.parts { position: absolute; inset: 0; z-index: 5; }
.parts.live { z-index: 7; }
.parts .pt { position: absolute; border: 1px solid rgba(95,176,255,.9); border-radius: 3px; background: rgba(95,176,255,.06); cursor: pointer; padding: 0; }
.parts .pt:hover, .parts .pt:focus-visible { background: rgba(95,176,255,.22); outline: none; z-index: 3; }
.parts .pt.used { border: 1.5px solid var(--accent); background: rgba(255,107,0,.12); z-index: 2; }
.parts .pt b { position: absolute; left: -1px; bottom: 100%; font: 600 max(7px, 1.05cqw)/1.3 var(--mono); color: #fff; background: rgba(28,72,130,.95); padding: 1px 4px; border-radius: 3px 3px 0 0; white-space: nowrap; pointer-events: none; opacity: 0; }
.parts .pt:hover b, .parts .pt:focus-visible b, .parts .pt.used b { opacity: 1; }
.parts .pt.used b { background: var(--accent); color: #111; }
/* Timeline editing: a line's pause, words in place, moves dragged to a word */
.clip .tail { position: absolute; top: 0; bottom: 0; right: 0; background: repeating-linear-gradient(135deg, rgba(255,255,255,.14) 0 3px, transparent 3px 7px); border-left: 1px dashed rgba(255,255,255,.35); pointer-events: none; }
.clip .grip { position: absolute; top: 0; bottom: 0; right: 0; width: 10px; cursor: ew-resize; z-index: 3; }
.clip .grip::after { content: ""; position: absolute; right: 3px; top: 22%; bottom: 22%; width: 2px; border-radius: 1px; background: rgba(255,255,255,.7); opacity: 0; transition: opacity .12s; }
.clip:hover .grip::after, .clip.sel .grip::after { opacity: 1; }
.tl-tip { position: fixed; z-index: 80; pointer-events: none; font: 600 11px/1 var(--mono); padding: 6px 8px; border-radius: 7px; background: #000; color: var(--text); border: 1px solid var(--line2); white-space: nowrap; }
.wedit { position: fixed; z-index: 80; height: 30px; font: 500 13px var(--ui); background: var(--panel); color: var(--text); border: 1px solid var(--accent); border-radius: 8px; padding: 0 9px; box-shadow: 0 10px 30px rgba(0,0,0,.5); }
.act.ghost { pointer-events: none; z-index: 5; }
.actspan { position: absolute; top: 50%; height: 6px; margin-top: -3px; background: rgba(255,107,0,.22); border-radius: 3px; pointer-events: none; }
.actspan.focus { background: rgba(95,176,255,.2); }
.act.ghost i { background: var(--accent); }
.act.dragging { opacity: .3; }
.pick { position: fixed; z-index: 75; width: 330px; max-height: min(72vh, 580px); overflow: auto; background: var(--panel); border: 1px solid var(--line2); border-radius: 12px; padding: 10px 12px 12px; box-shadow: 0 20px 50px rgba(0,0,0,.55); }
.pick h4 { margin: 2px 2px 10px; font: 600 11px/1 var(--mono); letter-spacing: .1em; text-transform: uppercase; color: var(--text3); }
.claude-log { position: fixed; right: 16px; top: 72px; width: 340px; max-width: calc(100vw - 32px); max-height: calc(100vh - 100px); overflow: auto; z-index: 50; background: #141417; border: 1px solid var(--line2); border-radius: 14px; padding: 14px; box-shadow: 0 16px 40px rgba(0,0,0,.5); display: grid; gap: 8px; font-size: 12.5px; }
.claude-log h4 { margin: 0; font: 700 13px var(--ui); display: flex; justify-content: space-between; gap: 8px; }
.claude-log ol { margin: 0; padding-left: 18px; color: var(--text2); display: grid; gap: 4px; }
.claude-log code { font: 400 11px var(--mono); background: var(--panel2); padding: 6px 8px; border-radius: 7px; color: var(--text2); display: block; word-break: break-all; }
.toast { position: fixed; left: 50%; bottom: 24px; transform: translateX(-50%); background: #fff; color: #0c0c0e; padding: 9px 14px; border-radius: 10px; font-weight: 600; font-size: 13px; z-index: 80; box-shadow: 0 10px 30px rgba(0,0,0,.4); max-width: calc(100vw - 32px); }

/* Look minis */
.mf { position: absolute; inset: 0; }
.mf .ph { position: absolute; border-radius: 9%/4.5%; background: #fff; box-shadow: 0 0 0 2px #17181A; }
.mf .ph::before { content: ""; position: absolute; left: 10%; right: 10%; top: 9%; height: 14%; border-radius: 4px; background: #17181A; }
.mf .ph::after { content: ""; position: absolute; left: 10%; right: 10%; top: 28%; height: 40%; background: repeating-linear-gradient(#e4e4e8 0 14%, transparent 14% 25%); }
.mf .tx { position: absolute; font-family: var(--k-display); font-weight: 800; color: #17181A; line-height: 1; }
.mf .card { position: absolute; border-radius: 6px; background: rgba(255,255,255,.85); box-shadow: 0 6px 14px rgba(0,0,0,.18); }
.lk .mf .tx, .lk .mf .pill, .lk .mf .tip, .lk .mf .call, .lk .mf .sign, .lk .mf svg { display: none; }
/* Look previews: each loops its signature move while on screen; still under reduced motion. */
.mini * { animation-duration: 5s; animation-iteration-count: infinite; animation-timing-function: cubic-bezier(.45,0,.25,1); animation-play-state: paused; }
.play .mini * { animation-play-state: running; }
[data-k="glass"] .a { animation-name: lk-glass-ph; } [data-k="glass"] .b { animation-name: lk-glass-card; } [data-k="glass"] .c { animation-name: lk-fade-in; }
@keyframes lk-glass-ph { 0%, 100% { transform: perspective(200px) rotateY(-22deg); } 50% { transform: perspective(200px) rotateY(-8deg); } }
@keyframes lk-glass-card { 0%, 15% { transform: translate(14%, 10%) scale(.9); box-shadow: 0 2px 4px rgba(0,0,0,.08); } 45%, 80% { transform: translate(-12%, -40%) scale(1.15); box-shadow: 0 14px 22px rgba(0,0,0,.22); } 100% { transform: translate(14%, 10%) scale(.9); } }
@keyframes lk-fade-in { 0%, 20% { opacity: 0; transform: translateY(18%); } 35%, 85% { opacity: 1; transform: none; } 100% { opacity: 0; } }
[data-k="kinetic"] .w { display: inline-block; animation-name: lk-word; } [data-k="kinetic"] .w2 { animation-delay: .35s; } [data-k="kinetic"] .w3 { animation-delay: .7s; } [data-k="kinetic"] .a { animation-name: lk-sweep; }
@keyframes lk-word { 0%, 8% { opacity: 0; transform: translateY(60%); } 18%, 85% { opacity: 1; transform: none; } 95%, 100% { opacity: 0; } }
@keyframes lk-sweep { 0% { transform: translateX(120%) rotate(18deg); } 25%, 85% { transform: rotate(8deg); } 100% { transform: translateX(120%) rotate(18deg); } }
[data-k="glow"] .a { animation-name: lk-pan; } [data-k="glow"] .c { animation-name: lk-fade-in; }
@keyframes lk-pan { 0%, 10% { transform: none; } 55%, 65% { transform: translateX(-50%); } 100% { transform: none; } }
[data-k="story"] .type, [data-k="violet"] .type { display: inline-block; overflow: hidden; white-space: nowrap; vertical-align: bottom; animation-name: lk-type; animation-timing-function: steps(24, end); }
[data-k="story"] .caret, [data-k="violet"] .caret { animation-name: lk-blink; animation-duration: 1s; animation-timing-function: steps(1); }
@keyframes lk-type { 0% { max-width: 0; } 55%, 90% { max-width: 16em; } 100% { max-width: 0; } }
@keyframes lk-blink { 50% { opacity: 0; } }
[data-k="clean"] .a { animation-name: lk-cropzoom; } [data-k="clean"] .b { animation-name: lk-tap; } [data-k="clean"] .c { animation-name: lk-fade-in; }
@keyframes lk-cropzoom { 0%, 30% { transform: none; } 50%, 80% { transform: scale(1.7); } 100% { transform: none; } }
@keyframes lk-tap { 0%, 30% { opacity: 0; transform: scale(1.4); } 40% { opacity: 1; transform: scale(.8); } 55% { opacity: 1; transform: scale(1); box-shadow: 0 0 0 6px rgba(23,24,26,.15); } 70%, 100% { opacity: 0; } }
[data-k="steps"] .c { animation-name: lk-step; } [data-k="steps"] .a { animation-name: lk-bob; }
@keyframes lk-step { 0% { opacity: 0; transform: translateY(30%); } 15%, 80% { opacity: 1; transform: none; } 95%, 100% { opacity: 0; transform: translateY(-30%); } }
@keyframes lk-bob { 0%, 100% { transform: translateY(4%); } 50% { transform: translateY(-3%); } }
[data-k="type"] .b { animation-name: lk-pop; } [data-k="type"] .draw { animation-name: lk-draw; }
@keyframes lk-pop { 0%, 30% { transform: scale(0); } 40% { transform: scale(1.5); } 50%, 90% { transform: scale(1); } 100% { transform: scale(0); } }
@keyframes lk-draw { 0%, 40% { stroke-dashoffset: 100; } 70%, 90% { stroke-dashoffset: 0; } 100% { stroke-dashoffset: 100; } }
[data-k="bleed"] .b { animation-name: lk-cut; animation-timing-function: steps(1); } [data-k="bleed"] .c { animation-name: lk-punch; }
@keyframes lk-cut { 0% { inset: 8% 30%; } 25% { inset: 0 0; border-radius: 0; } 50% { inset: 8% 30%; } 75% { inset: 4% 20%; } }
@keyframes lk-punch { 0%, 100% { transform: scale(1); } 5% { transform: scale(1.25); } 25% { transform: scale(1); } 30% { transform: scale(1.2); } 50% { transform: scale(1); } 55% { transform: scale(1.25); } 75% { transform: scale(1); } 80% { transform: scale(1.2); } }
[data-k="saas"] .a { animation-name: lk-drift; } [data-k="saas"] .b { animation-name: lk-float; } [data-k="saas"] .cur { animation-name: lk-cursor; } [data-k="saas"] .btn { animation-name: lk-press; } [data-k="saas"] .pill { animation-name: lk-glowpill; }
@keyframes lk-drift { 0%, 100% { transform: perspective(300px) rotateY(18deg) rotateX(8deg) translateY(4%); } 50% { transform: perspective(300px) rotateY(8deg) rotateX(3deg) translateY(-4%); } }
@keyframes lk-float { 0%, 100% { transform: translateY(6%); } 50% { transform: translateY(-6%); } }
@keyframes lk-cursor { 0% { transform: translate(120%, 160%); } 35%, 45% { transform: translate(-40%, 40%); } 48% { transform: translate(-40%, 40%) scale(.85); } 52%, 70% { transform: translate(-40%, 40%); } 100% { transform: translate(120%, 160%); } }
@keyframes lk-press { 0%, 46% { filter: none; transform: none; } 48% { transform: scale(.9); filter: brightness(1.3); } 55%, 100% { transform: none; filter: none; } }
@keyframes lk-glowpill { 0%, 60% { opacity: 0; transform: translateY(40%); box-shadow: none; } 70%, 92% { opacity: 1; transform: none; box-shadow: 0 0 10px #8b6bff; } 100% { opacity: 0; } }
[data-k="violet"] .pill { animation-name: lk-violetpill; }
@keyframes lk-violetpill { 0%, 55% { opacity: 0; transform: scale(.8); } 65% { opacity: 1; transform: scale(1.05); box-shadow: 0 0 24px #b38bff; } 75%, 92% { opacity: 1; transform: none; box-shadow: 0 0 12px #a06bff; } 100% { opacity: 0; } }
[data-k="blocks"] .blob1 { animation-name: lk-blob; } [data-k="blocks"] .blob2 { animation-name: lk-blob; animation-direction: reverse; } [data-k="blocks"] .c { animation-name: lk-fade-in; } [data-k="blocks"] .a { animation-name: lk-rise; }
@keyframes lk-blob { 0%, 100% { border-radius: 50% 50% 50% 50%; transform: rotate(0); } 33% { border-radius: 62% 38% 55% 45%; transform: rotate(12deg) scale(1.06); } 66% { border-radius: 40% 60% 42% 58%; transform: rotate(-8deg); } }
@keyframes lk-rise { 0% { transform: translateY(120%); } 25%, 85% { transform: none; } 100% { transform: translateY(120%); } }
[data-k="wall"] .scroll { animation-name: lk-scroll; animation-timing-function: linear; } [data-k="wall"] .swap { animation-name: lk-swap; } [data-k="wall"] .a { animation-name: lk-bob; }
@keyframes lk-scroll { from { transform: translateX(0); } to { transform: translateX(-38%); } }
@keyframes lk-swap { 0% { clip-path: inset(0 0 100% 0); color: #b8fff0; } 15% { clip-path: inset(0 0 0 0); } 45% { color: #b8fff0; } 50%, 80% { color: #ffffff; clip-path: inset(0 0 0 0); } 100% { clip-path: inset(100% 0 0 0); color: #fff; } }
[data-k="spot"] .dim { animation-name: lk-dim; } [data-k="spot"] .tip { animation-name: lk-tip; }
@keyframes lk-dim { 0%, 15% { opacity: 0; } 30%, 85% { opacity: 1; } 100% { opacity: 0; } }
@keyframes lk-tip { 0%, 30% { opacity: 0; transform: translateX(20%); } 42%, 85% { opacity: 1; transform: none; } 100% { opacity: 0; } }
[data-k="tilt"] .a { animation-name: lk-tilt; } [data-k="tilt"] .b { animation-name: lk-prop; } [data-k="tilt"] .c { animation-name: lk-step; }
@keyframes lk-tilt { 0%, 100% { transform: perspective(250px) rotateY(-30deg) rotateZ(6deg); } 50% { transform: perspective(250px) rotateY(-8deg) rotateZ(0deg); } }
@keyframes lk-prop { 0%, 100% { transform: rotate(-12deg) translateY(0); } 50% { transform: rotate(-26deg) translate(-20%, -30%); } }
[data-k="pills"] .a { animation-name: lk-slide; } [data-k="pills"] .p1 { animation-name: lk-p1; } [data-k="pills"] .p2 { animation-name: lk-p2; }
@keyframes lk-slide { 0%, 45% { transform: none; } 55%, 95% { transform: translateX(-12%); } 100% { transform: none; } }
@keyframes lk-p1 { 0%, 5% { opacity: 0; transform: translateY(30%); } 12%, 42% { opacity: 1; transform: none; } 50%, 100% { opacity: 0; } }
@keyframes lk-p2 { 0%, 50% { opacity: 0; transform: translateY(30%); } 58%, 92% { opacity: 1; transform: none; } 100% { opacity: 0; } }
[data-k="macro"] .a { animation-name: lk-skim; animation-timing-function: linear; } [data-k="macro"] .c { animation-name: lk-fade-in; }
@keyframes lk-skim { 0% { transform: perspective(220px) rotateX(38deg) rotateZ(-14deg) translateX(18%); filter: blur(1.5px); } 50% { filter: blur(0); } 100% { transform: perspective(220px) rotateX(38deg) rotateZ(-14deg) translateX(-18%); filter: blur(1.5px); } }
[data-k="words"] .b { animation-name: lk-wordcard; animation-timing-function: steps(1); } [data-k="words"] .a { animation-name: lk-wordph; animation-timing-function: steps(1); }
@keyframes lk-wordcard { 0% { opacity: 1; } 40% { opacity: 0; } 80% { opacity: 1; } }
@keyframes lk-wordph { 0% { opacity: .25; transform: rotate(-14deg); } 40% { opacity: 1; transform: rotate(-14deg) translateX(-140%) scale(1.15); } 80% { opacity: .25; transform: rotate(-14deg); } }
[data-k="shapes"] .dots { animation-name: lk-dots; } [data-k="shapes"] .dots2 { animation-name: lk-dots2; } [data-k="shapes"] .c { animation-name: lk-pop; }
@keyframes lk-dots { 0%, 100% { transform: none; } 50% { transform: translate(10px, 6px); } }
@keyframes lk-dots2 { 0%, 100% { transform: none; } 50% { transform: translate(-10px, -6px); } }
[data-k="neon"] .ring { animation-name: lk-ring; } [data-k="neon"] .gem { animation-name: lk-gem; }
@keyframes lk-ring { 0%, 100% { transform: scale(.92); opacity: .7; } 50% { transform: scale(1.08); opacity: 1; } }
@keyframes lk-gem { from { transform: rotate(45deg); } to { transform: rotate(405deg); } }
[data-k="data"] .bars rect { transform-box: fill-box; transform-origin: bottom; animation-name: lk-bar; } [data-k="data"] .bars rect:nth-child(2) { animation-delay: .1s; } [data-k="data"] .bars rect:nth-child(3) { animation-delay: .2s; } [data-k="data"] .bars rect:nth-child(4) { animation-delay: .3s; } [data-k="data"] .bars rect:nth-child(5) { animation-delay: .4s; } [data-k="data"] .call { animation-name: lk-call; }
@keyframes lk-bar { 0%, 10% { transform: scaleY(0); } 35%, 85% { transform: scaleY(1); } 100% { transform: scaleY(0); } }
@keyframes lk-call { 0%, 40% { opacity: 0; transform: translate(-60%, 60%) scale(.6); } 52%, 85% { opacity: 1; transform: none; } 100% { opacity: 0; } }
[data-k="tunnel"] .a { animation-name: lk-fly; animation-timing-function: linear; } [data-k="tunnel"] .c { animation-name: lk-grow; }
@keyframes lk-fly { from { transform: scale(1); opacity: 1; } 80% { transform: scale(2.2); opacity: .3; } to { transform: scale(2.6); opacity: 0; } }
@keyframes lk-grow { 0% { transform: scale(.6); opacity: 0; } 30%, 80% { transform: scale(1); opacity: 1; } 100% { transform: scale(1.6); opacity: 0; } }
[data-k="drawn"] .clouds { animation-name: lk-clouds; animation-timing-function: linear; } [data-k="drawn"] .a { animation-name: lk-wobble; } [data-k="drawn"] .sign { animation-name: lk-sign; }
@keyframes lk-clouds { from { transform: translateX(6%); } to { transform: translateX(-6%); } }
@keyframes lk-wobble { 0%, 100% { transform: rotate(-6deg); } 50% { transform: rotate(-1deg) translateY(-3%); } }
@keyframes lk-sign { 0%, 100% { transform: rotate(8deg); } 25% { transform: rotate(-4deg) scale(1.1); } 50% { transform: rotate(10deg); } }
[data-k="orbit"] .ring { animation-name: lk-orbitring; } [data-k="orbit"] .coin { animation-name: lk-coin; }
@keyframes lk-orbitring { 0%, 100% { transform: rotate(-12deg); box-shadow: 0 0 6px rgba(199,240,74,.4); } 50% { transform: rotate(-4deg); box-shadow: 0 0 16px rgba(199,240,74,.9); } }
@keyframes lk-coin { 0% { transform: translate(0, 0) scale(1); } 50% { transform: translate(560%, 120%) scale(.7); } 100% { transform: translate(0, 0) scale(1); } }
[data-k="hero"] .a { animation-name: lk-heroph; } [data-k="hero"] .b { animation-name: lk-herocard; } [data-k="hero"] .cube { animation-name: lk-cube; }
@keyframes lk-heroph { 0%, 100% { transform: perspective(260px) rotateY(24deg); } 50% { transform: perspective(260px) rotateY(10deg); } }
@keyframes lk-herocard { 0%, 100% { transform: perspective(260px) rotateY(18deg) translate(-30%, 10%); box-shadow: 2px 2px 0 #4a3bb0, 3px 4px 8px rgba(0,0,0,.2); } 50% { transform: perspective(260px) rotateY(6deg) translate(4%, -16%); box-shadow: 4px 5px 0 #4a3bb0, 10px 14px 22px rgba(0,0,0,.28); } }
@keyframes lk-cube { 0%, 100% { transform: rotate(18deg) translateY(0); } 50% { transform: rotate(60deg) translateY(-30%); } }
@media (prefers-reduced-motion: reduce) { * { animation: none !important; transition: none !important; } }

/* Narrower: the inspector and library slim down; then everything stacks */
@media (max-width: 1280px) {
  .mid { --libW: 250px; --inspW: 270px; }
  .project { max-width: 28%; }
  .chip.status { max-width: 190px; }
}
@media (max-width: 1100px) {
  .mid { --railW: 52px; --libW: 220px; --inspW: 250px; }
  .chip.claude span:last-child, .chip.renders span:last-child { display: none; }
  .tl-bar .note { display: none; }
}
@media (max-width: 860px) {
  body { overflow: auto; overflow-x: hidden; }
  .shell { height: auto; grid-template-rows: auto auto auto; padding: 10px 16px; }
  .top { flex-wrap: wrap; padding: 10px 12px; }
  .project { order: 5; max-width: 100%; width: 100%; margin: 0; }
  .chip.status { max-width: 100%; }
  .mid { grid-template-columns: minmax(0, 1fr); }
  .rz, .rz-tl { display: none; }
  .rail { flex-direction: row; justify-content: center; flex-wrap: wrap; padding: 6px; }
  .rail button.on::before, .rail .tipl { display: none; }
  .lib { max-height: 380px; }
  .pv-stage { min-height: 260px; }
  .pv-foot { flex-wrap: wrap; justify-content: space-between; }
  .transport { order: 3; width: 100%; justify-content: center; }
  .insp { max-height: 560px; }
  .tl { height: 440px; }
  .tl-main { grid-template-columns: 96px minmax(0, 1fr); }
  .th button { display: none; }
  .zoom .rng { width: 80px; }
}
</style>
</head>
<body>
<div class="jobbar" id="jobBar" hidden><i></i></div>
<div class="shell">
  <header class="panel top">
    <div class="logo"><i></i><div>Blaq<span>Reel</span> Studio<small id="appName">app_reels</small></div></div>
    <button class="project" id="projBtn" title="Every reel" aria-haspopup="menu"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="4" width="18" height="16" rx="3"/><path d="M3 9h18"/></svg><span>Reel /</span><b id="reelName">…</b><svg width="12" height="12" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><path d="M6 9l6 6 6-6"/></svg></button>
    <button class="chip variant" id="varBtn" title="Languages and hooks" aria-haspopup="menu" hidden><svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c2.5 2.6 3.8 5.6 3.8 9s-1.3 6.4-3.8 9c-2.5-2.6-3.8-5.6-3.8-9S9.5 5.6 12 3z"/></svg><b id="varText">EN</b></button>
    <span class="chip status" id="statusChip" title="What the studio is doing"><span class="dot" id="statusDot"></span><span id="statusText">Starting</span></span>
    <button class="chip claude" id="claudeBtn" title="The Claude Code panel"><span class="dot" id="claudeDot"></span><span id="claudeText">Claude Code</span></button>
    <button class="chip renders" id="rendersBtn" title="Every rendered video of this app"><svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M10 9.5v5l4.5-2.5z" fill="currentColor"/></svg><span>Renders</span></button>
    <button class="btn-export" id="exportBtn"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 15V3M7 8l5-5 5 5M5 15v4a2 2 0 002 2h10a2 2 0 002-2v-4"/></svg>Render</button>
  </header>

  <div class="mid">
    <nav class="panel rail" id="rail" aria-label="Library sections"></nav>
    <aside class="panel lib" aria-label="Library"><div class="lib-h" id="libH"></div><div class="lib-body" id="libBody"></div></aside>
    <section class="panel preview" aria-label="Preview">
      <div class="pv-h">
        <div class="seg" id="fmtSeg" role="group" aria-label="Format"><button data-f="wide">16:9</button><button data-f="vertical">9:16</button><button data-f="square">1:1</button><button data-f="portrait">4:5</button></div>
        <div class="seg" id="modeSeg" role="group" aria-label="What the preview shows"><button data-m="live" title="The real reel, drawn live in the page as you play and edit">Live</button><button data-m="sketch" title="A quick sketch from the plan: flat, without the look">Sketch</button><button data-m="render" title="The renderer's own frames: a check that the file matches the preview">Render</button></div>
        <span class="sp"></span>
        <button class="toggle" id="partsT" title="Every part of the screen, named: click one to give it a move (P)"><span class="sw"></span>Parts</button>
        <button class="toggle" id="safeT"><span class="sw"></span>Safe zone</button>
        <button class="toggle on" id="soundT"><span class="sw"></span>Sound</button>
      </div>
      <div class="pv-status" id="staleBar" role="status" aria-live="polite"><span class="pvd" aria-hidden="true"></span><span id="staleText"></span><button class="btn2 sm" id="renderLineB" title="Render the line at the playhead, moving (R)">Render line</button><button class="btn2 pri sm" id="renderPvB" title="Render the whole preview (Shift R)">Render all</button></div>
      <div class="pv-stage" id="pvStage">
        <div class="stage" id="stage">
          <div class="k-ground" id="kGround"></div>
          <div class="k-copy" id="kCopy"><div class="k-chap" id="kChap"></div><div class="k-line" id="kLine"></div></div>
          <div class="rig" id="rig"><div class="phone" id="phone">
            <div id="scrs"></div>
            <div class="typed" id="typed"></div><div class="heard" id="heard"></div><div class="dim" id="dim"></div><div class="liftc" id="liftc"></div><div class="spot" id="spot"></div><div class="ring" id="ring"></div><div class="tap" id="tap"></div><div class="parts" id="partsLayer" hidden></div>
          </div></div>
          <div class="k-end" id="kEnd"><div class="mk" id="kEndMark"></div><p id="kEndLine"></p></div>
          <video id="pvVideo" playsinline preload="auto" hidden></video>
          <img class="pv-frame" id="pvFrame" alt="The real frame at the playhead" hidden>
          <iframe class="pv-live" id="pvLive" title="The live preview" tabindex="-1" hidden></iframe>
          <div class="marks" id="marksLayer"></div>
          <div class="parts live" id="livePartsLayer" hidden></div>
          <div class="safe" id="safe" hidden></div>
          <div class="sel-box" id="selBox"><i></i><i></i><i></i><i></i></div>
        </div>
        <div class="empty" id="emptyStage" hidden></div>
      </div>
      <div class="pv-foot">
        <span class="time" id="time">00:00.0 <span>/ 00:00.0</span></span>
        <div class="transport">
          <button class="tbtn" id="undoB" title="Undo (⌘Z)" aria-label="Undo"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M9 14L4 9l5-5"/><path d="M4 9h10a6 6 0 010 12h-3"/></svg></button>
          <button class="tbtn" id="prevB" title="Previous scene ([)" aria-label="Previous scene"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M11 18V6l-8.5 6zM21 18V6l-8.5 6z"/></svg></button>
          <button class="tbtn play" id="playB" title="Play (Space)" aria-label="Play"><svg id="playIco" viewBox="0 0 24 24" fill="currentColor"><path d="M7 5v14l12-7z"/></svg></button>
          <button class="tbtn" id="nextB" title="Next scene (])" aria-label="Next scene"><svg viewBox="0 0 24 24" fill="currentColor"><path d="M13 6v12l8.5-6zM3 6v12l8.5-6z"/></svg></button>
          <button class="tbtn" id="loopB" title="Loop the scene (L)" aria-label="Loop the scene"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M17 2l4 4-4 4"/><path d="M3 11V9a3 3 0 013-3h15M7 22l-4-4 4-4"/><path d="M21 13v2a3 3 0 01-3 3H3"/></svg></button>
        </div>
        <button class="btn2" id="stillB" title="Render a full-size still at the playhead (S)"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><rect x="3" y="5" width="18" height="14" rx="3"/><circle cx="12" cy="12" r="3"/></svg>Still</button>
      </div>
    </section>
    <aside class="panel insp" aria-label="Inspector"><div class="insp-h" id="inspH"></div><div class="insp-body" id="inspBody"></div></aside>
    <div class="rz rz-lib" data-rz="lib" role="separator" aria-orientation="vertical" aria-label="Library width: drag, or use the arrow keys; double-click to reset" tabindex="0" title="Drag to resize · double-click to reset"></div>
    <div class="rz rz-insp" data-rz="insp" role="separator" aria-orientation="vertical" aria-label="Inspector width: drag, or use the arrow keys; double-click to reset" tabindex="0" title="Drag to resize · double-click to reset"></div>
  </div>

  <section class="panel tl" aria-label="Timeline">
    <div class="rz-tl" data-rz="tl" role="separator" aria-orientation="horizontal" aria-label="Timeline height: drag, or use the arrow keys; double-click to reset" tabindex="0" title="Drag to resize · double-click to reset"></div>
    <div class="tl-bar">
      <div class="grp">
        <button class="ibtn" title="Add a line after the playhead's" id="addLineB" aria-label="Add a line"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg></button>
        <button class="ibtn" title="Delete the selected action or line (⌫)" id="delB" aria-label="Delete"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13"/></svg></button>
      </div>
      <div class="grp">
        <button class="ibtn" title="Re-voice the selected line" id="revoiceB" aria-label="Re-voice the selected line"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0014 0M12 18v3"/></svg></button>
        <button class="ibtn on" title="In Real: render the line you are on after each edit" id="watchB" aria-label="Render the line after each edit" hidden><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg></button>
        <button class="ibtn" title="Copy the playhead's time (C)" id="copyB" aria-label="Copy the time"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="8" y="8" width="12" height="12" rx="2"/><path d="M4 16V6a2 2 0 012-2h10"/></svg></button>
      </div>
      <span class="note" id="tlHint">Click a clip to edit it. Right-click for more. Drag the ruler to scrub.</span>
      <span class="sp"></span>
      <div class="zoom"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="7"/><path d="M8 11h6M20 20l-4-4"/></svg><input class="rng" type="range" min="12" max="140" value="44" id="zoomR" aria-label="Timeline zoom"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="7"/><path d="M8 11h6M11 8v6M20 20l-4-4"/></svg></div>
    </div>
    <div class="tl-main">
      <div class="heads" id="heads"></div>
      <div class="lanes-wrap" id="lanesWrap"><div class="lanes" id="lanes"></div></div>
    </div>
    <div class="tl-msg" id="tlMsg" hidden></div>
  </section>
</div>
<script>
const FIXTURE = /*FIXTURE*/;
const CUR = `<svg viewBox="0 0 10 14"><path d="M0 0 L0 11 L3 8 L5 13 L7 12 L5 7 L9 7 Z" fill="#17181A" stroke="#fff" stroke-width=".8"/></svg>`;
// Thumbnails for looks, by id: the looks the studio can draw come from
// /api/n/looks (LOOKS); one with no thumbnail here gets one from its colours.
const PREVIEWS = [
  { k: 'glass', n: 'Glass Layers', have: true, d: 'Cards lift off the screen as glass layers; focus follows them.', mini: `<div class="mf" style="background:linear-gradient(135deg,#F5ECD9,#E8E2F4)"><div class="ph a" style="left:52%;top:12%;width:18%;height:78%;transform:perspective(200px) rotateY(-14deg)"></div><div class="card b" style="left:44%;top:30%;width:26%;height:16%"></div><div class="tx c" style="left:9%;top:40%;font-size:22px">Share.</div></div>` },
  { k: 'kinetic', n: 'Kinetic Launch', have: true, d: 'Lines arrive word by word with the key part in the accent.', mini: `<div class="mf" style="background:#F1F1F3"><div class="tx" style="left:8%;top:30%;font-size:15px;width:46%;line-height:1.1"><span class="w w1">Spend,</span> <span class="w w2" style="background:#FFD97A">say it,</span> <span class="w w3">done.</span></div><div class="ph a" style="left:62%;top:14%;width:18%;height:76%;transform:rotate(8deg)"></div></div>` },
  { k: 'glow', n: 'Dark Glow', have: true, d: 'One unbroken camera past glowing screens on a dark ground.', mini: `<div class="mf" style="background:radial-gradient(60% 80% at 60% 50%,#3a2a10,#0b0b0b)"><div class="a" style="position:absolute;inset:0"><div class="ph" style="left:62%;top:12%;width:18%;height:78%;box-shadow:0 0 30px rgba(255,217,122,.6),0 0 0 2px #17181A"></div><div class="ph" style="left:112%;top:12%;width:18%;height:78%;box-shadow:0 0 30px rgba(255,217,122,.6),0 0 0 2px #17181A"></div></div><div class="tx c" style="left:8%;top:40%;font-size:13px;color:#fff">Shared money</div></div>` },
  { k: 'story', n: 'Story Ad', have: true, d: 'A typed hook on a dark ground, then glass beats.', mini: `<div class="mf" style="background:#17181A"><div class="tx" style="left:10%;top:42%;font-size:12px;color:#fff;width:84%"><span class="type">Who still owes for the fibre?</span><span class="caret" style="display:inline-block;width:2px;height:14px;background:#FFD97A;margin-left:3px"></span></div></div>` },
  { k: 'clean', n: 'Clean Studio', d: 'A flat device on white, one action per shot, a crop-zoom onto the row being tapped.', mini: `<div class="mf" style="background:#fff"><div class="a" style="position:absolute;inset:0;transform-origin:69% 62%"><div class="ph" style="left:60%;top:9%;width:18%;height:82%;box-shadow:0 0 0 2px #17181A,0 10px 20px rgba(0,0,0,.12)"></div><div class="b" style="position:absolute;left:69%;top:62%;width:14px;height:14px;margin:-7px;border-radius:50%;border:2px solid #fff;background:rgba(23,24,26,.35)"></div></div><div class="tx c" style="left:7%;top:44%;font:700 8px var(--k-text);letter-spacing:.1em">STEP 02</div><div class="tx c" style="left:7%;top:54%;font-size:12px">Tap the mic</div></div>` },
  { k: 'steps', n: 'Step Cards', d: 'Big numbered steps beside the phone, the control named in bold.', mini: `<div class="mf" style="background:#F7F5EF"><div class="c" style="position:absolute;left:8%;top:24%;width:46%"><div class="tx" style="position:static;font:700 9px var(--k-text);color:#2a6be0">STEP 3</div><div class="tx" style="position:static;margin-top:5px;font-size:12px;line-height:1.15">Enter the amount and tap <span style="color:#2a6be0">Save</span>.</div></div><div class="ph a" style="left:62%;top:10%;width:18%;height:80%"></div></div>` },
  { k: 'type', n: 'Type-led', d: 'Text carries the idea; a diagram or a lifted card comes in as proof.', mini: `<div class="mf" style="background:#F4F4F6"><div class="tx" style="left:8%;top:22%;font-size:13px;width:52%;line-height:1.15">8 payments become <span class="b" style="display:inline-block;color:#d07a00">3</span>.</div><svg style="position:absolute;left:64%;top:22%;width:26%;height:56%" viewBox="0 0 60 60"><g fill="#17181A"><circle cx="10" cy="10" r="6"/><circle cx="50" cy="12" r="6"/><circle cx="30" cy="50" r="6"/></g><path class="draw" d="M16 11 L44 12 M47 17 L33 45" stroke="#d07a00" stroke-width="2.5" fill="none" pathLength="100" stroke-dasharray="100"/></svg></div>` },
  { k: 'bleed', n: 'Full-bleed UI', d: 'The screen fills the frame and cuts hard to music, one big phrase over each result.', mini: `<div class="mf a" style="background:linear-gradient(160deg,#6a5cff,#ff6fae)"><div class="b" style="position:absolute;inset:8% 30%;background:#fff;border-radius:6px"></div><div class="tx c" style="left:0;right:0;top:40%;text-align:center;font-size:20px;color:#fff;text-shadow:0 2px 10px rgba(0,0,0,.4)">Pinch to plan</div></div>` },
  { k: 'saas', n: 'SaaS Motion', d: 'Airy gradients, panels floating in slight 3D, a cursor doing the work, partner logos orbiting the app, a CTA pill to end.', mini: `<div class="mf" style="background:radial-gradient(50% 60% at 25% 30%,#dfe8ff,transparent 70%),radial-gradient(50% 60% at 80% 70%,#efe2ff,transparent 70%),#fbfbff"><div class="card a" style="left:12%;top:20%;width:46%;height:48%;transform:perspective(300px) rotateY(14deg) rotateX(6deg)"></div><div class="card b" style="left:52%;top:40%;width:30%;height:28%"><div class="btn" style="position:absolute;left:18%;bottom:16%;width:50%;height:18%;border-radius:6px;background:#6b4cff"></div></div><div class="cur" style="position:absolute;left:60%;top:54%;width:7%">${CUR}</div><div class="pill" style="position:absolute;left:16%;top:76%;padding:2px 7px;border-radius:9px;background:#6b4cff;color:#fff;font:700 8px var(--k-text)">Try it today</div></div>` },
  { k: 'violet', n: 'Night Glow', d: 'The app’s palette taken deep with a low glow of its accent, typed headlines with a caret, glowing pills, a tick, a star that morphs; switching to white for the payoff.', mini: `<div class="mf" style="background:radial-gradient(70% 60% at 50% 110%,#8a6a1c,transparent 70%),#0f1113"><div class="tx" style="left:10%;top:30%;font:500 13px var(--k-text);color:#fff"><span class="type">Still manually enter</span><span class="caret" style="display:inline-block;width:1.5px;height:12px;background:#fff;margin-left:2px;vertical-align:-2px"></span></div><div class="pill" style="position:absolute;left:28%;top:62%;padding:4px 10px;border-radius:12px;background:linear-gradient(90deg,#c9a84a,#ffd97a);box-shadow:0 0 14px #e7c266;color:#fff;font:600 8px var(--k-text)">Payment approved</div></div>` },
  { k: 'blocks', n: 'Colour Blocks', d: 'Phones on bold flat colour with organic blobs and chunky condensed type. Made for mobile apps.', mini: `<div class="mf" style="background:#f4ecdf"><div class="blob1" style="position:absolute;left:-8%;top:50%;width:40%;height:70%;border-radius:50%;background:#e2245f"></div><div class="blob2" style="position:absolute;right:6%;top:6%;width:18%;height:28%;border-radius:50%;background:#f5a524"></div><div class="tx c" style="left:8%;top:18%;font:900 18px/.9 var(--display);color:#c81e55;text-transform:uppercase">With a<br>seamless</div><div class="ph a" style="left:60%;top:12%;width:17%;height:78%"></div></div>` },
  { k: 'wall', n: 'Type Wall', d: 'Walls of repeated type, words revealed through masks and swapping colour, a grid of phones.', mini: `<div class="mf" style="background:#1d39ff;overflow:hidden"><div class="tx scroll" style="left:-4%;top:6%;font:900 15px/.95 var(--display);color:rgba(255,255,255,.18);text-transform:uppercase;white-space:nowrap">Choose your plan choose your plan choose<br>your plan choose your plan choose your<br>plan choose your plan choose your plan</div><div class="tx swap mask" style="left:10%;top:56%;font:900 22px/.9 var(--display);color:#b8fff0">$30/<br>MONTH</div><div class="ph a" style="left:64%;top:14%;width:16%;height:74%;box-shadow:0 0 0 2px #0a1aa0"></div></div>` },
  { k: 'spot', n: 'Spotlight Guide', d: 'Everything dims but the phone, and a tooltip names each tap. A calm how-to.', mini: `<div class="mf" style="background:#9aa3a3"><div class="ph" style="left:41%;top:9%;width:18%;height:82%"></div><div class="dim" style="position:absolute;left:41%;top:9%;width:18%;height:82%;border-radius:9%/4.5%;box-shadow:0 0 0 200px rgba(20,24,30,.38)"></div><div class="tip" style="position:absolute;left:63%;top:40%;width:26%;padding:4px 6px;background:#fff;border-radius:4px;font:600 7px/1.3 var(--k-text);color:#17181A"><span style="color:#1652f0">Step 2</span><br>Enter the amount</div></div>` },
  { k: 'tilt', n: 'Brand Tilt', d: 'The phone tilting in 3D on a flat brand colour, numbered steps beside it, small props between steps.', mini: `<div class="mf" style="background:#34d07a"><div class="tx c" style="left:8%;top:36%;font:700 10px/1.2 var(--k-text);color:#fff">1. Log into<br>your account</div><div class="ph a" style="left:58%;top:12%;width:17%;height:76%;transform:perspective(250px) rotateY(-22deg) rotateZ(4deg)"></div><div class="b" style="position:absolute;left:38%;top:64%;width:16%;height:18%;border-radius:4px;background:#f2f2f2;transform:rotate(-12deg);box-shadow:0 4px 10px rgba(0,0,0,.2)"></div></div>` },
  { k: 'pills', n: 'Caption Pills', d: 'Screens slide over a soft gradient; a coloured pill carries each line of the voice.', mini: `<div class="mf" style="background:linear-gradient(160deg,#ffe3df,#fff7f5 60%)"><div class="ph a" style="left:40%;top:6%;width:20%;height:76%"></div><div class="pill p1" style="position:absolute;left:20%;right:20%;top:76%;padding:3px 6px;border-radius:6px;background:#e44332;color:#fff;font:700 7.5px/1.25 var(--k-text);text-align:center">Take a photo and hit scan</div><div class="pill p2" style="position:absolute;left:20%;right:20%;top:76%;padding:3px 6px;border-radius:6px;background:#e44332;color:#fff;font:700 7.5px/1.25 var(--k-text);text-align:center;opacity:0">A task for each action</div></div>` },
  { k: 'macro', n: 'Macro Dark', d: 'A close camera skims tilted panels in the dark with deep focus blur; one line of type, no cuts.', mini: `<div class="mf" style="background:#08090a"><div class="a" style="position:absolute;left:12%;top:16%;width:80%;height:70%;border-radius:6px;background:#16181c;transform:perspective(220px) rotateX(38deg) rotateZ(-14deg);box-shadow:0 0 0 1px #2a2d33"><div style="margin:10% 8% 5%;height:4px;width:60%;background:#2f3440"></div><div style="margin:0 8% 5%;height:4px;width:40%;background:#2f3440"></div><div style="margin:0 8%;height:4px;width:70%;background:#5e6ad2"></div></div><div class="tx c" style="left:0;right:0;bottom:8%;text-align:center;font:500 7px var(--k-text);color:#8a8f98">Experience the diff</div></div>` },
  { k: 'words', n: 'Word Cards', d: 'Big word cards cut between tilted devices on white; a title card names each feature.', mini: `<div class="mf" style="background:#fff"><div class="b" style="position:absolute;left:6%;top:24%;width:44%;height:52%;background:#111;display:grid;place-items:center;color:#fff;font:800 12px var(--k-display)">all-new design</div><div class="ph a" style="left:62%;top:10%;width:17%;height:80%;transform:rotate(-14deg)"></div></div>` },
  { k: 'shapes', n: 'Shape System', d: 'Dots and simple shapes move with a witty voice; the product appears only at the payoff.', mini: `<div class="mf" style="background:#fbf6e9"><svg style="position:absolute;inset:0;width:100%;height:100%" viewBox="0 0 160 90"><g class="dots"><circle cx="20" cy="18" r="6" fill="#1a2b6d"/><circle cx="44" cy="30" r="6" fill="#f2c230"/><circle cx="116" cy="16" r="6" fill="#2f6ff0"/><circle cx="140" cy="40" r="6" fill="#1a2b6d"/></g><g class="dots2"><circle cx="28" cy="70" r="6" fill="#d7263d"/><circle cx="130" cy="74" r="6" fill="#f2c230"/><circle cx="64" cy="78" r="6" fill="#1a2b6d"/></g></svg><div class="tx c" style="left:0;right:0;top:38%;text-align:center;font:700 16px var(--k-display);color:#2f6ff0">owes.</div></div>` },
  { k: 'neon', n: 'Neon Tech', d: 'The app’s neutrals at night, rings and icons glowing in its accent, dense dashboards lit from within.', mini: `<div class="mf" style="background:radial-gradient(60% 70% at 50% 50%,#3d2e04,#030406)"><div class="ring" style="position:absolute;left:31%;top:16%;width:38%;aspect-ratio:1;border-radius:50%;box-shadow:0 0 0 2px #e7c266,0 0 18px #e7c266,inset 0 0 14px rgba(231,194,102,.5)"></div><div class="gem" style="position:absolute;left:44%;top:39%;width:12%;aspect-ratio:1;transform:rotate(45deg);background:#e7c266;box-shadow:0 0 12px #e7c266"></div></div>` },
  { k: 'data', n: 'Data Panels', d: 'Dashboards float and stack on alternating dark and light grounds; data callouts fly out on the words.', mini: `<div class="mf" style="background:linear-gradient(90deg,#17323a 50%,#f4f7f5 50%)"><div class="card" style="left:18%;top:20%;width:56%;height:56%;background:#fff"><svg style="position:absolute;left:10%;bottom:12%;width:80%;height:50%" viewBox="0 0 40 20"><g class="bars"><rect x="2" y="10" width="4" height="10" fill="#7bd389"/><rect x="9" y="6" width="4" height="14" fill="#7bd389"/><rect x="16" y="12" width="4" height="8" fill="#e76f51"/><rect x="23" y="3" width="4" height="17" fill="#7bd389"/><rect x="30" y="8" width="4" height="12" fill="#7bd389"/></g></svg></div><div class="call" style="position:absolute;left:66%;top:16%;padding:3px 6px;background:#7bd389;border-radius:3px;font:700 7px var(--k-text);color:#123">+ R1,200</div></div>` },
  { k: 'tunnel', n: 'UI Tunnel', d: 'One continuous camera flies down a corridor of screens to the next scene.', mini: `<div class="mf" style="background:#f5f7ff;perspective:120px"><div class="a" style="position:absolute;inset:0"><div style="position:absolute;left:4%;top:12%;width:30%;height:76%;background:#fff;box-shadow:0 0 0 1px #d8def5;transform:rotateY(55deg);transform-origin:left"></div><div style="position:absolute;right:4%;top:12%;width:30%;height:76%;background:#fff;box-shadow:0 0 0 1px #d8def5;transform:rotateY(-55deg);transform-origin:right"></div></div><div class="tx c" style="left:0;right:0;top:44%;text-align:center;font:600 9px var(--k-text);color:#3b5bfd">All in one platform</div></div>` },
  { k: 'drawn', n: 'Drawn World', d: 'The real app inside an illustrated scene, cut to music. Personality without people.', mini: `<div class="mf" style="background:#f2765f"><svg class="clouds" style="position:absolute;inset:0;width:100%;height:100%" viewBox="0 0 160 90"><g fill="none" stroke="#3b1f2b" stroke-width="1.4"><path d="M10 30 q6 -8 14 -2 q6 -6 12 2 q6 0 4 6 h-30 q-4 -4 0 -6z"/><path d="M110 18 q6 -8 14 -2 q6 -6 12 2 q6 0 4 6 h-30 q-4 -4 0 -6z"/></g></svg><div class="ph a" style="left:42%;top:14%;width:17%;height:76%;transform:rotate(-6deg)"></div><div class="sign" style="position:absolute;left:66%;top:56%;padding:2px 5px;background:#ffd23f;border:1.5px solid #3b1f2b;font:900 8px var(--display);color:#3b1f2b;transform:rotate(8deg)">NO FEES</div></div>` },
  { k: 'orbit', n: 'Orbit Rings', d: 'Cards fanned beside a dark phone, glowing rings orbiting, a coin or two. Money-app hero shots.', mini: `<div class="mf" style="background:radial-gradient(60% 70% at 50% 50%,#1f2a12,#0a0c08)"><div class="ring" style="position:absolute;left:12%;top:37%;width:76%;height:30%;transform:rotate(-12deg);border-radius:50%;border:1.5px solid #c7f04a;box-shadow:0 0 10px rgba(199,240,74,.6)"></div><div class="ph" style="left:44%;top:12%;width:16%;height:76%"></div><div class="coin" style="position:absolute;left:24%;top:30%;width:9%;aspect-ratio:1;border-radius:50%;background:radial-gradient(circle at 35% 35%,#e8ff8a,#7f9a1a)"></div></div>` },
  { k: 'hero', n: '3D Hero', d: 'Thick, bevelled cards under real light, soft shadows, shallow focus, translucent props.', mini: `<div class="mf" style="background:radial-gradient(60% 70% at 40% 40%,#e9ffd6,#bff27a)"><div class="ph a" style="left:30%;top:10%;width:18%;height:80%;transform:perspective(260px) rotateY(18deg)"></div><div class="b" style="position:absolute;left:44%;top:34%;width:30%;height:20%;border-radius:6px;background:linear-gradient(135deg,#7b61ff,#3ec6ff);box-shadow:3px 3px 0 #4a3bb0,6px 8px 14px rgba(0,0,0,.25)"></div><div class="cube" style="position:absolute;left:72%;top:58%;width:14%;aspect-ratio:1;border-radius:4px;background:rgba(120,255,90,.55);box-shadow:inset 0 0 0 1px rgba(255,255,255,.6);transform:rotate(18deg)"></div></div>` },
];
let DARK = [];
// The looks this BlaqReel draws, as the catalogue lists them (the page is
// served with it; /api/n/looks refreshes it).
let LOOKS = [];
function miniOf(l) {
  const p = PREVIEWS.find((x) => x.k === l.id); if (p) return p.mini;
  const v = l.preview || {};
  return `<div class="mf" style="background:${v.ground || '#F1F1F3'}"><div class="ph" style="left:58%;top:12%;width:18%;height:78%"></div><div class="tx" style="left:8%;top:38%;font-size:12px;width:44%;color:${v.ink || '#17181A'}">${String(l.name || '').replace(/[<>&]/g, '')}</div></div>`;
}
function setLooks(list) {
  LOOKS = (list || []).map((l) => ({ k: l.id, n: l.name, d: l.about, have: l.origin === 'pack', suits: l.suits || [], moves: l.moves || {}, preview: l.preview || {}, dark: !!(l.preview || {}).dark, mini: miniOf(l) }));
  DARK = LOOKS.filter((l) => l.dark).map((l) => l.k);
  CAMERAS = [['', 'Its own'], ...LOOKS.map((l) => [l.k, `${l.n}'s camera`])];
  TRANSITIONS = [['', 'Its own'], ...LOOKS.map((l) => [l.k, `${l.n}: ${MOVE_NAMES[l.moves.transition] || l.moves.transition}`])];
  TYPES = [['', 'Its own'], ...LOOKS.map((l) => [l.k, `${l.n} type`])];
  STYLES = LOOKS.map((l) => TEXT_STYLES.find((t) => t[0] === l.k) || [l.k, l.n, `${MOVE_NAMES[l.moves.captions] || ''}, ${MOVE_NAMES[l.moves.reveal] || ''}`, `background:${((l.preview || {}).ground) || '#F1F1F3'};color:${((l.preview || {}).ink) || '#17181A'}`, esc(l.n)]);
  REVEALS = [['', 'Its own'], ...STYLES.map(([k, n]) => [k, n])];
}
const MOVE_NAMES = { push: 'push', morph: 'morph', zoomThrough: 'zoom through', cut: 'cut', fly: 'fly through', spoken: 'words light as said', type: 'typed', mask: 'masked', swap: 'colour swap', beside: 'line beside the phone', plate: 'line on a plate', pill: 'caption pill', cards: 'word cards', ring: 'ring', brackets: 'brackets', spot: 'spotlight', finger: 'fingertip', cursor: 'cursor' };
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const clamp = (x, a = 0, b = 1) => Math.max(a, Math.min(b, x));
const ease = (x) => { x = clamp(x); return x < .5 ? 4 * x * x * x : 1 - Math.pow(-2 * x + 2, 3) / 2; };
const esc = (s) => String(s ?? '').replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
const tc = (t) => { t = Math.max(0, t || 0); const m = Math.floor(t / 60); return `${String(m).padStart(2, '0')}:${(t - m * 60).toFixed(1).padStart(4, '0')}`; };
const marked = (say) => esc(say).replace(/\[([^\]]+)\]/g, '<mark>$1</mark>');
const clone = (x) => JSON.parse(JSON.stringify(x));
const ICON = {
  screens: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="6" y="2.5" width="12" height="19" rx="3"/><path d="M10 18.5h4"/></svg>',
  script: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M5 5h14M5 10h14M5 15h9"/><path d="M17 15l2 2 3-4"/></svg>',
  looks: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="3" width="8" height="8" rx="2"/><rect x="13" y="3" width="8" height="8" rx="2"/><rect x="3" y="13" width="8" height="8" rx="2"/><rect x="13" y="13" width="8" height="8" rx="4"/></svg>',
  motion: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M4 18c4 0 4-12 8-12s4 12 8 12"/><circle cx="12" cy="6" r="1.5" fill="currentColor"/></svg>',
  text: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M5 6V4h14v2M12 4v16M9 20h6"/></svg>',
  voice: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0014 0M12 18v3"/></svg>',
  audio: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M9 18V5l11-2v13"/><circle cx="6.5" cy="18" r="2.5"/><circle cx="17.5" cy="16" r="2.5"/></svg>',
  media: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="4" width="18" height="16" rx="3"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-9 9"/></svg>',
  ai: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"><path d="M12 3l1.8 5.2L19 10l-5.2 1.8L12 17l-1.8-5.2L5 10l5.2-1.8z"/></svg>',
  eye: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><path d="M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>',
  lock: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 018 0v3"/></svg>',
  plus: '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>',
  search: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2"><circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/></svg>',
  play: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M7 5v14l12-7z"/></svg>',
  pause: '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 5h4v14H6zM14 5h4v14h-4z"/></svg>',
  trans: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8"><rect x="3" y="6" width="8" height="12" rx="2"/><rect x="13" y="6" width="8" height="12" rx="2" opacity=".5"/></svg>',
};
const small = (svg) => svg.replace('<svg', '<svg width="14" height="14"');

const Q = new URLSearchParams(location.search);
const FIX = Q.has('fixture');
const FORMATS = ['wide', 'vertical', 'square', 'portrait'];
const FMT_CLASS = { wide: '', vertical: 'v', square: 'sq', portrait: 'pt' };
const FMT_NAME = { wide: '16:9', vertical: '9:16', square: '1:1', portrait: '4:5' };
const FMT_BOX = { wide: [32, 18], vertical: [18, 32], square: [26, 26], portrait: [24, 30] };
const KINDS = {
  tap: ['Tap', 'A fingertip presses at the word, with a ripple'],
  type: ['Type', 'Words appear in a field or a box as they are said'],
  hear: ['Hear', "The app hears the words as they are said; its own code makes what follows"],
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
// Motion: what each kind changes (key, label, unit, its value at rest), and the eases.
const MOTION = {
  camera: [['zoom', 'Zoom', '×', 1], ['turn', 'Turn', '°', 0], ['tilt', 'Tilt', '°', 0], ['roll', 'Roll', '°', 0], ['x', 'Across', '%', 0], ['y', 'Down', '%', 0]],
  lens: [['focus', 'Sharp at depth', '', 0], ['aperture', 'Softness', '', 0], ['blur', 'Blur everything', '', 0]],
  move: [['z', 'Toward the camera', '', 0], ['x', 'Across', '', 0], ['y', 'Down', '', 0], ['turn', 'Turn', '°', 0], ['tilt', 'Tilt', '°', 0], ['roll', 'Roll', '°', 0], ['scale', 'Size', '×', 1], ['opacity', 'Opacity', '', 1]],
};
const EASES = [['cinematic', 'Cinematic'], ['smooth', 'Smooth'], ['out', 'Out'], ['in', 'In'], ['arrive', 'Arrive'], ['drift', 'Drift'], ['pop', 'Pop'], ['linear', 'Linear']];
const MOTION_TIMING = ['for', 'ease', 'delay', 'hold', 'back', 'stay'];
const isMotion = (k) => Object.prototype.hasOwnProperty.call(MOTION, k);
// What a motion action changes, in a few words: "zoom 1.3 · turn −8°".
function motionSummary(a) {
  const fmt = (v) => Array.isArray(v) ? v.map((x) => +(+x).toFixed(2)).join('→') : +(+v).toFixed(2);
  return (MOTION[a.kind] || []).filter(([k]) => a[k] != null).map(([k, , u]) => `${k} ${fmt(a[k])}${u === '%' ? '%' : u}`).join(' · ');
}
// Which row of the Motion track an action is on: the camera, the lens, or the part it moves.
function motionRow(a) { return a.kind === 'move' ? 'move:' + JSON.stringify(a.part || a.box || '') : a.kind; }
function motionName(a) { return a.kind === 'camera' ? 'Camera' : a.kind === 'lens' ? 'Lens' : a.part ? String(a.part.text || a.part.label || a.part.type) : 'A box'; }
// A product diagram's forms, and what each starts as when chosen.
const DIAGRAMS = [['collapse', 'Collapse'], ['flow', 'Flow'], ['total', 'Total'], ['compare', 'Before / after']];
function diagramDefault(form, here) {
  return {
    collapse: { from: 8, to: 3, label: '8 → 3' },
    flow: ['Add it', 'Check it', 'Save it'],
    total: { rows: [{ text: 'Rent', amount: 4200 }, { text: 'Power', amount: 610 }], label: 'Total' },
    compare: { before: { screen: here || 'home' }, after: { screen: here || 'home' } },
  }[form];
}
const ARCS = [['walkthrough', 'Walkthrough'], ['tutorial', 'Tutorial'], ['explainer', 'Explainer'], ['feature', 'Feature drop'], ['launch', 'Launch film']];
const TIMINGS = [['voice', 'Voice-led'], ['audio', 'Your audio'], ['read', 'No voice'], ['music', 'Music-led']];
const SOUNDS = [['all', 'Music & effects'], ['effects', 'Effects only'], ['silent', 'Silent']];
const PROVIDERS = [
  { p: 'kokoro', n: 'Kokoro', d: 'Free, runs on this computer, fine to publish', voices: ['af_heart', 'af_bella', 'af_nicole', 'am_michael', 'bf_emma', 'bm_george'] },
  { p: 'openai', n: 'OpenAI', d: 'Needs OPENAI_API_KEY; billed to your OpenAI account, fine to publish under its terms', voices: ['alloy', 'ash', 'coral', 'echo', 'fable', 'nova', 'onyx', 'sage', 'shimmer', 'ballad', 'verse', 'marin', 'cedar'] },
  { p: 'azure', n: 'Azure Speech', d: 'Needs AZURE_SPEECH_KEY and AZURE_SPEECH_REGION; billed to your Azure account, fine to publish under its terms', voices: ['en-US-AvaMultilingualNeural', 'en-US-AndrewMultilingualNeural', 'en-US-EmmaMultilingualNeural', 'en-US-BrianMultilingualNeural', 'en-US-JennyNeural', 'en-GB-SoniaNeural', 'en-GB-RyanNeural', 'en-ZA-LeahNeural', 'en-ZA-LukeNeural'] },
  { p: 'elevenlabs', n: 'ElevenLabs', d: 'Needs ELEVENLABS_API_KEY; its free plan is not for commercial use', voices: [] },
  { p: 'file', n: 'Your recording', d: 'A file you bring; BlaqReel times the video to it', voices: [] },
  { p: 'say', n: 'Apple voices', d: "Drafts only: Apple's licence is personal, non-commercial", voices: ['Tessa', 'Samantha', 'Daniel'], warn: true },
];
// Text styles are the ways looks bring words in; choosing one borrows that look's reveal.
const TEXT_STYLES = [
  ['clean', 'Karaoke line', 'The spoken line, its words lighting as they are said', 'background:#F1F1F3;color:#17181A', '<b style="opacity:.3">Tap</b> <b>the mic</b>'],
  ['pills', 'Caption pill', 'A coloured pill for each line of the voice', 'background:#fff5f3', '<span style="background:#e44332;color:#fff;padding:3px 8px;border-radius:8px;font-size:11px">Take a photo</span>'],
  ['steps', 'Step card', 'The step number and the instruction', 'background:#F7F5EF;color:#17181A', '<span style="font-size:9px;color:#2a6be0">STEP 3</span><br>Tap <span style="color:#2a6be0">Save</span>'],
  ['kinetic', 'Kinetic', 'Word by word, the key one in the accent', 'background:#F1F1F3;color:#17181A', 'Spend, <span style="background:#FFD97A">say it</span>'],
  ['wall', 'Type wall', 'Big repeated type, masked reveals', 'background:#1d39ff;color:#b8fff0', 'TYPE/<br>WALL'],
  ['violet', 'Typed headline', 'Typed with a caret, then glowing pills', 'background:#0e0718;color:#fff', 'Still typing<span style="color:#c084fc">|</span>'],
];
// Camera habits and transitions, borrowed from a look for the whole reel.
// Borrowable moves: each is a look's (borrow.<slot> names the look). Set by
// setLooks from the looks this BlaqReel draws.
let CAMERAS = [], TRANSITIONS = [], REVEALS = [], TYPES = [], STYLES = [];
// The timeline's tracks, in three groups: the screens and how each arrives
// (the look over them as a strip), what is laid over them, and the sound.
const TRACKS = [
  { k: 'scene', n: 'Scenes', g: 'Video', c: 'var(--c-scene)', h: 66 },
  { k: 'words', n: 'Captions', g: 'Layers', c: 'var(--c-words)', h: 36 },
  { k: 'media', n: 'Media', g: 'Layers', c: 'var(--c-media)', h: 36 },
  { k: 'act', n: 'Actions', g: 'Layers', c: 'var(--c-act)', h: 44 },
  { k: 'motion', n: 'Motion', g: 'Layers', c: 'var(--c-motion)', h: 32 },
  { k: 'voice', n: 'Voice', g: 'Audio', c: 'var(--c-voice)', h: 44 },
  { k: 'music', n: 'Music', g: 'Audio', c: 'var(--c-music)', h: 36 },
  { k: 'sfx', n: 'Sound', g: 'Audio', c: 'var(--c-sfx)', h: 32 },
];
const TRACK = Object.fromEntries(TRACKS.map((t) => [t.k, t]));
const TABS = [
  { k: 'screens', n: 'Screens' }, { k: 'script', n: 'Script' }, { k: 'looks', n: 'Looks' }, { k: 'motion', n: 'Motion' },
  { k: 'text', n: 'Text styles' }, { k: 'voice', n: 'Voices' }, { k: 'audio', n: 'Audio' }, { k: 'media', n: 'Media' }, { k: 'ai', n: 'AI' },
];
const lookOf = (k) => LOOKS.find((l) => l.k === k) || { k: k || '', n: k ? k : 'Default', d: k ? 'Not a look this BlaqReel draws: the render will refuse it. Pick one from the library.' : 'Clean Studio, the default.', mini: '<div class="mf" style="background:#F1F1F3"><div class="ph" style="left:58%;top:12%;width:18%;height:78%"></div></div>' };
const lookBg = (k) => { const m = lookOf(k).mini.match(/class="mf[^"]*" style="background:([^"]+)"/); return m ? m[1] : '#F1F1F3'; };

/* ---------- State ---------- */
const S = {
  reel: null, spec: null, plan: null, rough: false, planNote: '', catalogue: null, brand: null, appName: '',
  inv: null, invKind: 'all', invPick: new Set(), invBusy: '', invAuto: false,
  ver: 0, frames: new Map(), ranges: [], parts: false, modeChosen: false, pendingAct: null,
  format: 'wide', mode: 'sketch', peaks: null, take: null, voiceAt: 0, preview: null,
  sel: null, tab: 'script', lookFilter: 'All', search: '', undo: [], state: null, specs: [], videos: [],
  watch: true, loop: false, soundOn: true, safe: false, jobs: {}, pick: null,
  problems: [], draftTarget: null, draftAt: 0,
};
let D = null; // what the plan works out to: taps, focus, lifts, typing, camera
const L = () => (S.plan && S.plan.length) || 1;
const lines = () => (S.plan && S.plan.lines) || [];
const specLine = (i) => ((S.spec && S.spec.lines) || [])[i];

/* ---------- The plan, worked out for drawing ---------- */
function screenOf(id) { return S.catalogue && (S.catalogue.screens || []).find((s) => s.id === id); }
function screenImg(id) {
  if (FIX) return placeholder(id);
  const s = screenOf(id);
  return s ? `/catalogue/${s.image}` : placeholder(id);
}
function screenLabel(id) {
  if (id === 'end') return 'End card';
  const s = screenOf(id); if (s) return s.label || id;
  const sc = ((S.plan && S.plan.scenes) || []).find((x) => x.screen === id);
  return (sc && sc.label) || id;
}
function placeholder(id) {
  const label = screenLabel(id), h = [...String(id)].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7);
  const rows = Array.from({ length: 7 }, (_, i) => `<rect x="18" y="${230 + i * 74}" width="357" height="58" rx="14" fill="${i === h % 7 ? '#FFD97A' : '#EEEEF1'}"/><rect x="34" y="${252 + i * 74}" width="${120 + ((h >> i) % 5) * 30}" height="12" rx="6" fill="#17181A" opacity=".55"/>`).join('');
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 393 852"><rect width="393" height="852" fill="#FFFFFF"/><rect x="18" y="64" width="357" height="140" rx="22" fill="#17181A"/><text x="36" y="118" font-family="Outfit, Arial, sans-serif" font-size="30" font-weight="800" fill="#FFFFFF">${esc(label)}</text><text x="36" y="160" font-family="Outfit, Arial, sans-serif" font-size="17" fill="#FFD97A">Placeholder screen</text>${rows}<rect x="18" y="770" width="357" height="56" rx="28" fill="#17181A"/></svg>`;
  return 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(svg);
}
// A catalogue part as a spec names it: {type, text, nth}, nth from its pick's .nth(N).
function partKey(p) {
  if (p.pick && typeof p.pick === 'object') return { ...p.pick };
  const m = /\.nth\((\d+)\)/.exec(String(p.pick || ''));
  return { type: p.name, ...(p.text != null ? { text: p.text } : {}), ...(m ? { nth: +m[1] } : {}) };
}
const partLabel = (p) => `${p.name}${p.text ? ' “' + String(p.text).slice(0, 28) + '”' : ''}`;
// Whether catalogue part p is the one a spec's part names.
function partIs(p, part) {
  const k = partKey(p);
  return (k.type === part.type || p.name === part.type) && (part.text == null || k.text === part.text || p.text === part.text);
}
// A catalogue part's place, in fractions of its screen.
function partRect(s, p) { const W = s.width || 393, H = s.height || 852, r = p.rect; return [r[0] / W, r[1] / H, r[2] / W, r[3] / H]; }
// A part, as a spec names it, to a box in fractions of its screen.
function partBox(screenId, part) {
  const s = screenOf(screenId); if (!s || !part) return null;
  const match = (s.parts || []).filter((p) => partIs(p, part));
  const p = match.find((x) => (partKey(x).nth || 0) === (part.nth || 0)) || match[part.nth || 0] || match[0]; if (!p) return null;
  return partRect(s, p);
}
// The part a box or point was drawn on, as the check's partUnder finds it: for a box, the tightest
// part covering 80% of it at no more than three times its size; for a point, the smallest part
// holding it near its middle (where a finger on the part would land), if that is no more than a
// sixth of the screen.
function partUnder(screenId, box) {
  const s = screenOf(screenId); if (!s || !box) return null;
  let best = null, bestA = Infinity;
  for (const p of s.parts || []) {
    const b = partRect(s, p), a = b[2] * b[3];
    if (box.length === 2) {
      if (Math.abs(box[0] - (b[0] + b[2] / 2)) > b[2] / 4 || Math.abs(box[1] - (b[1] + b[3] / 2)) > b[3] / 4 || a > 1 / 6) continue;
    } else {
      const w = Math.min(box[0] + box[2], b[0] + b[2]) - Math.max(box[0], b[0]), h = Math.min(box[1] + box[3], b[1] + b[3]) - Math.max(box[1], b[1]), ba = box[2] * box[3];
      if (w <= 0 || h <= 0 || w * h < ba * .8 - 1e-9 || a > ba * 3) continue;
    }
    if (a < bestA) { best = p; bestA = a; }
  }
  return best;
}
// A hear's value in the spec: its text alone for the default cue.
const hearValue = (text, cue) => (!cue || cue === 'speech' ? text : { text, cue });
function derive(p) {
  const ls = p.lines || [], acts = p.actions || [], scenes = p.scenes || [], len = p.length || 0;
  const sceneAt = (t) => scenes.reduce((a, s) => (t >= s.s - 1e-3 ? s : a), scenes[0] || { screen: '' });
  const nextScene = (t) => (scenes.find((s) => s.s > t + .01) || { s: len }).s;
  const boxOf = (a, scr) => a.box || partBox(scr, a.part) || null;
  const out = { taps: [], focus: [], lifts: [], typed: [], heard: [], words: [] };
  ls.forEach((ln, li) => (ln.words || []).forEach((w) => out.words.push({ ...w, li })));
  acts.forEach((a, i) => {
    const scr = sceneAt(a.t + .01).screen, b = boxOf(a, scr);
    if (a.kind === 'tap' && b) out.taps.push({ t: a.t, x: b.length === 4 ? b[0] + b[2] / 2 : b[0], y: b.length === 4 ? b[1] + b[3] / 2 : b[1], i });
    if (a.kind === 'focus' && b && b.length === 4) out.focus.push({ s: a.t, rect: b, li: a.line, z: 1.55, i });
    if (a.kind === 'lift' && b && b.length === 4) out.lifts.push({ s: a.t, rect: b, li: a.line, z: 1.28, i, screen: scr });
    if (a.kind === 'type') {
      const ln = ls[a.line] || {}, an = (ln.anchors || []).find((x) => x.label === a.anchor) || { s: a.t, e: a.t + 2 };
      const ws = String(a.text || '').split(/\s+/).filter(Boolean), into = a.into || partBox(scr, a.part) || [0.066, 0.124, 0.868, 0.072];
      out.typed.push({ s: an.s, e: an.e, words: ws.map((w, k) => ({ w, t: an.s + (an.e - an.s) * k / Math.max(1, ws.length) - .04 })), rect: into, screen: scr, i });
    }
    if (a.kind === 'hear') {
      // The plan says when the app hears each written word; without it, spread over the anchor.
      const ln = ls[a.line] || {}, an = (ln.anchors || []).find((x) => x.label === a.anchor) || { s: a.t, e: a.t + 2 };
      const ws = (a.words && a.words.length) ? a.words : String(a.text || '').split(/\s+/).filter(Boolean).map((w, k, all) => ({ w, t: an.s + .45 + (an.e - an.s) * k / Math.max(1, all.length) }));
      out.heard.push({ s: ws.length ? ws[0].t : a.t, e: Math.max(ln.e || 0, ws.length ? ws[ws.length - 1].t : a.t) + .8, words: ws, cue: a.cue || 'speech', screen: scr, i });
    }
  });
  out.focus.forEach((f, k) => { const nx = out.focus[k + 1]; const ln = ls[f.li] || { e: f.s + 2 }; f.e = Math.min(nx && nx.li === f.li ? nx.s : ln.e + .7, nextScene(f.s)); });
  out.lifts.forEach((f) => { const ln = ls[f.li] || { e: f.s + 2 }; f.e = Math.min(ln.e + 1, nextScene(f.s)); });
  out.cam = [...out.focus, ...out.lifts].sort((a, b) => a.s - b.s).map((f) => ({ s: f.s, e: f.e, v: { z: f.z, x: f.rect[0] + f.rect[2] / 2, y: f.rect[1] + f.rect[3] / 2 } }));
  return out;
}
// Before the narration plan exists (the server answers 501), a rough one from
// the script and its times: lines, words and scenes, enough to edit by.
function roughPlan(spec, timing) {
  const ws = (timing && timing.words) || [], sl = spec.lines || [];
  const out = { reel: S.reel, format: S.format, length: (timing && timing.length) || 0, timing: { source: timing && timing.source, stale: false }, lines: [], scenes: [], actions: [], looks: [], captions: [], speech: [], sfx: [], chapters: [] };
  let ch = 0;
  sl.forEach((l, i) => {
    const w = ws.filter((x) => x.l === i), s = w.length ? w[0].s : 0, e = w.length ? w[w.length - 1].e : s;
    const plain = String(l.say || '').replace(/[[\]]/g, '');
    // Which words sit inside [brackets]: the anchors, marked as they are said.
    let inside = null; const marks = String(l.say || '').split(/\s+/).filter(Boolean).map((tok) => { if (tok.includes('[')) inside = tok; const m = inside; if (tok.includes(']')) inside = null; return m; });
    out.lines.push({ i, s, e, screen: l.screen, say: l.say, text: plain, hold: l.hold || 0, chapter: l.chapter || null, words: w.map((x, k) => ({ w: x.w, s: x.s, e: x.e, anchor: marks[k] ? 'anchor' : null })), anchors: [] });
    if (l.chapter) out.chapters.push({ t: s - .25, n: ++ch, name: l.chapter });
    const last = out.scenes[out.scenes.length - 1];
    if (!last || last.screen !== l.screen) { if (last) last.e = s; out.scenes.push({ i: out.scenes.length, s, e: out.length, screen: l.screen, label: l.screen === 'end' ? 'End card' : l.screen }); }
  });
  return out;
}

/* ---------- Loading ---------- */
async function getJson(url, opts) {
  const r = await fetch(url, opts);
  let body = null; try { body = await r.json(); } catch (e) { body = null; }
  return { ok: r.ok, status: r.status, body };
}
async function init() {
  setLooks(/*LOOKS*/);
  drawRail();
  if (FIX) {
    S.spec = clone(FIXTURE.spec); S.reel = FIXTURE.plan.reel || 'fixture'; S.appName = 'fixture';
    S.format = FIXTURE.plan.format || S.spec.format || 'wide';
    setPlan(clone(FIXTURE.plan));
    S.peaks = { peaks: FIXTURE.plan.peaks || [], length: FIXTURE.plan.length };
    S.beats = FIXTURE.beats || null;
    S.catalogue = { screens: [] };
    setStatus('Fixture: the Say it test plan, placeholder screens');
    $('#appName').textContent = 'fixture · docs/narration-plan.example.json';
    afterLoad();
    seek(Q.has('t') ? +Q.get('t') : 14.6);
    if (Q.has('sel')) { const [ty, ix] = Q.get('sel').split(':'); select(ty, +ix || 0); }
    openFromUrl();
    return;
  }
  const [brand, specs, state, cat] = await Promise.all([
    getJson('/api/brand'), getJson('/api/specs'), getJson('/api/state'), getJson('/api/catalogue'),
  ]);
  S.brand = brand.body; S.specs = specs.body || []; S.state = state.body; S.catalogue = cat.body;
  const looks = await getJson('/api/n/looks');
  if (looks.ok && looks.body && Array.isArray(looks.body.looks)) setLooks(looks.body.looks);
  applyBrand();
  const narrated = S.specs.filter((x) => x.spec && Array.isArray(x.spec.lines) && x.spec.lines.length);
  let want = Q.get('reel');
  try { want = want || localStorage.getItem('blaqreel-editor-reel'); } catch (e) {}
  const pick = narrated.find((x) => x.name === want) || narrated.find((x) => S.state && x.name === S.state.reel) || narrated[0];
  pollState();
  if (!pick) { showEmpty(); openFromUrl(); return; }
  // A language or a hook of a reel (promo.fr, promo.hook2) opens as itself.
  if (want && want.includes('.') && narrated.some((x) => x.name === want.split('.')[0])) { await loadReel(want); openFromUrl(); return; }
  await loadReel(pick.name);
  openFromUrl();
}
// ?tab=<screens|script|…> opens a library tab; ?draft=1 opens the script drafter, ?draft=run also asks it for a draft (try it with ?fixture=1).
function openFromUrl() {
  if (Q.has('tab')) setTab(Q.get('tab'));
  if (!Q.has('draft')) return;
  draftDialog();
  if (Q.get('draft') === 'run') { $('#dBrief').value = 'Show saying a purchase to housemates.'; $('#dGo').click(); }
}
function applyBrand() {
  const b = S.brand || {}, root = document.documentElement.style;
  if (b.ink) root.setProperty('--k-ink', b.ink);
  if (b.paper) root.setProperty('--k-paper', b.paper);
  if (b.accent) root.setProperty('--k-hl', b.accent);
}
async function loadReel(name) {
  stop();
  S.reel = name; S.sel = null; S.undo = []; S.peaks = null; S.take = null; S.problems = []; S.draftTarget = null;
  try { localStorage.setItem('blaqreel-editor-reel', name); } catch (e) {}
  history.replaceState(null, '', '?reel=' + encodeURIComponent(name));
  const r = await getJson('/api/spec?name=' + encodeURIComponent(name));
  if (!r.ok || !r.body) { toast('Could not read ' + name); return; }
  S.spec = r.body; delete S.spec.name;
  S.format = FORMATS.includes(S.spec.format) ? S.spec.format : 'wide';
  $('#appName').textContent = 'app_reels/specs/' + name + '.json';
  if (!FIX) loadVariants();
  await loadPlan();
  afterLoad();
  seek(0);
}
async function loadPlan() {
  if (FIX) return;
  const r = await getJson(`/api/n/plan?reel=${encodeURIComponent(S.reel)}&format=${S.format}`);
  S.planNote = '';
  if (r.ok) { S.rough = false; setPlan(r.body); }
  else if (r.status === 501 && r.body) {
    S.rough = true; S.planNote = r.body.error || 'The narration plan is not built yet.';
    const p = roughPlan(S.spec, r.body.timing); p.studio = r.body.studio; setPlan(p);
  } else { toast((r.body && r.body.error) || 'Could not read the plan'); return; }
  const st = S.plan.studio || {};
  S.voiceAt = st.voiceAt || 0; S.preview = st.preview || null;
  // A look the render would refuse: say which, and where the spec names it.
  if ((st.unknownLooks || []).length) toast(`Not a look: ${st.unknownLooks.join(', ')}. Pick one from Looks.`);
  const take = st.take || {};
  if (take.exists && take.url) {
    if (!S.take || S.take.url !== take.url) {
      S.take = { ...take }; audio.src = take.url;
      const pk = await getJson(`/api/n/peaks?reel=${encodeURIComponent(S.reel)}`);
      S.peaks = pk.ok ? pk.body : null;
    } else S.take = { ...S.take, ...take };
  } else { S.take = null; S.peaks = null; audio.removeAttribute('src'); }
  await loadBeats();
}
function setPlan(p) { S.plan = p; D = derive(p); shownLine = -1; shownLook = null; }
function afterLoad() {
  $('#reelName').textContent = S.reel || '…';
  drawVariantChip();
  $$('#fmtSeg button').forEach((b) => b.classList.toggle('on', b.dataset.f === S.format));
  $('#emptyStage').hidden = true; $('#stage').hidden = false;
  // The preview is the live reel, drawn in the page; until it is built, the
  // renderer's own frame at the playhead.
  if (!S.modeChosen) S.mode = FIX ? 'sketch' : liveAvailable() ? 'live' : 'render';
  S.frames.clear(); S.ranges = [];
  buildScreens(); setFormat(S.format, false); setTab(S.tab); drawTimeline(); drawInspector(); drawPreviewState();
  liveLoad(true);
}
function showEmpty() {
  $('#stage').hidden = true;
  const e = $('#emptyStage'); e.hidden = false;
  e.innerHTML = `<h3>No reel yet</h3><p class="note">A reel is a script of <b>lines</b>: what is said or shown, on which screen, with actions on the words in [brackets]. Start one here; the Screens panel lists everything in the app to put it on.</p><div style="display:flex;gap:8px;justify-content:center"><button class="btn2 pri" id="newReelB">New reel</button></div>`;
  $('#newReelB').onclick = newReel;
  $('#reelName').textContent = 'none';
  setTab('script'); drawInspector();
}
async function newReel() {
  const taken = S.specs.map((x) => x.name); let n = 1; while (taken.includes('narrated-' + n)) n++;
  const name = prompt('Name the reel (lowercase letters, digits, - and _):', 'narrated-' + n);
  if (!name) return;
  const first = S.catalogue && (S.catalogue.screens || []).find((s) => (s.kind || 'screen') === 'screen');
  const spec = { arc: 'walkthrough', format: 'wide', timing: 'voice', voice: { provider: 'kokoro', voice: 'af_heart', pace: 150 }, lines: [{ screen: first ? first.id : 'home', say: 'Here is what it does.', hold: 0.3 }], end: { line: '' } };
  const r = await fetch('/api/spec?name=' + encodeURIComponent(name), { method: 'PUT', body: JSON.stringify(spec) });
  if (!r.ok) { toast('Could not make it: ' + (await r.text())); return; }
  S.specs = (await getJson('/api/specs')).body || [];
  await loadReel(name);
}

/* ---------- Saving and undo ---------- */
let saveTimer = null, fixtureNoted = false;
function edit(fn, opts = {}) {
  if (!S.spec) return;
  clearTimeout(autoTimer);
  S.undo.push(JSON.stringify(S.spec)); if (S.undo.length > 60) S.undo.shift();
  fn(S.spec);
  if (opts.redraw !== false) drawInspector();
  scheduleSave();
}
function undo() {
  const prev = S.undo.pop(); if (!prev) { toast('Nothing to undo'); return; }
  if (S.draftTarget && S.undo.length < S.draftAt) S.draftTarget = null; // back before the draft: its length no longer applies
  S.spec = JSON.parse(prev); drawInspector(); scheduleSave(); toast('Undone');
}
function scheduleSave() {
  liveSpecChanged();
  if (S.preview) S.preview.stale = !!S.preview.exists;
  drawPreviewState();
  if (FIX) {
    if (!fixtureNoted) toast('Fixture: edits stay in this page; the plan is the saved example');
    fixtureNoted = true; return;
  }
  if (/\.hook\d+$/.test(S.reel || '')) { toast('A hook is previewed here, not saved: change it in the reel’s hooks'); return; }
  clearTimeout(saveTimer); S.dirty = true;
  saveTimer = setTimeout(save, 450);
}
async function save() {
  setStatus('Saving', true); S.dirty = false;
  const r = await fetch('/api/spec?name=' + encodeURIComponent(S.reel), { method: 'PUT', body: JSON.stringify(S.spec) });
  if (!r.ok) { toast('Could not save: ' + (await r.text())); setStatus('Save failed', false, true); return; }
  const t = now();
  await loadPlan();
  drawTimeline(); drawLib(); renderAt(t); drawPreviewState();
  if (S.sel) { S.sel = fixSel(S.sel); drawInspector(); } else drawInspector();
  if (S.pendingAct) { const k = S.pendingAct, ai = (S.plan.actions || []).findIndex((a) => a.line === k.line && a.anchor === k.anchor && a.kind === k.kind); S.pendingAct = null; if (ai >= 0) select('act', ai, { seek: false }); }
  S.ver++;
  setStatus('Saved');
  if (S.problems.length) recheck();
  // In Real: the frame at the playhead with the edit in, then (with the eye on) the line moving.
  if (S.mode === 'render') wantFrame(true);
}
// After the plan changes, keep the selection on the same thing where it can.
function fixSel(sel) {
  if (!sel) return null;
  if (sel.type === 'act' && sel.key) {
    const i = (S.plan.actions || []).findIndex((a) => a.line === sel.key.line && a.anchor === sel.key.anchor && a.kind === sel.key.kind);
    return i < 0 ? null : { ...sel, i };
  }
  const n = { look: (S.plan.looks || []).length, scene: (S.plan.scenes || []).length, voice: lines().length, words: lines().length, sfx: (S.plan.sfx || []).length, music: 1, intro: 1, mark: 1, parts: 1 }[sel.type];
  return sel.i < n ? sel : null;
}

/* ---------- The preview: a live sketch from the plan, or the rendered video ---------- */
const stage = $('#stage'), rig = $('#rig'), phone = $('#phone'), typedEl = $('#typed'), heardEl = $('#heard'), spot = $('#spot'), liftc = $('#liftc'), dimEl = $('#dim'), tapEl = $('#tap'), ring = $('#ring'), kEnd = $('#kEnd'), kLine = $('#kLine'), kChap = $('#kChap'), kGround = $('#kGround');
const video = $('#pvVideo'), audio = new Audio(); audio.preload = 'auto';
const NONE = { z: 1, x: .5, y: .5 };
const lerpV = (a, b, k) => ({ z: a.z + (b.z - a.z) * k, x: a.x + (b.x - a.x) * k, y: a.y + (b.y - a.y) * k });
function buildScreens() {
  const ids = [...new Set(((S.plan && S.plan.scenes) || []).map((s) => s.screen).filter((s) => s !== 'end'))];
  $('#scrs').innerHTML = ids.map((id) => `<img class="scr" data-s="${esc(id)}" src="${screenImg(id)}" alt="${esc(screenLabel(id))}">`).join('');
  const end = (S.spec && S.spec.end) || {};
  const logo = end.logo && S.catalogue && S.catalogue.logos && S.catalogue.logos[end.logo];
  $('#kEndMark').innerHTML = logo ? `<img data-logo="${esc(end.logo)}" alt="" style="width:${Math.min(60, (logo.width || 220) / 9)}cqw">` : esc(S.appName || S.reel || '');
  $('#kEndLine').textContent = end.line || '';
  shownLine = -1; shownLook = null;
}
function camAt(t) {
  let cur = null, prev = null, ci = -1;
  D.cam.forEach((c, i) => { if (t >= c.s) { if (t < c.e) { cur = c; ci = i; } else prev = c; } });
  if (cur) { const b = D.cam[ci - 1]; return lerpV(b && cur.s - b.e < .3 ? b.v : NONE, cur.v, ease((t - cur.s) / .42)); }
  if (prev) return lerpV(prev.v, NONE, ease((t - prev.e) / .45));
  return NONE;
}
let shownLine = -1, shownLook = null;
function bandAt(t) { const bs = (S.plan && S.plan.looks) || []; return bs.find((m) => t >= m.s && t < m.e) || bs[bs.length - 1] || { look: (S.spec && S.spec.look) || '' }; }
function lineAt(t) { let li = 0; lines().forEach((ln, i) => { if (t >= ln.s - .3) li = i; }); return li; }
function sceneIndexAt(t) { let gi = 0; ((S.plan && S.plan.scenes) || []).forEach((g, i) => { if (t >= g.s - 1e-3) gi = i; }); return gi; }
function renderSketch(t) {
  if (!S.plan || !D) return;
  const band = bandAt(t);
  if (band.look !== shownLook) {
    // The sketch never wears the look: it would look like the video and not be it. Real shows the look.
    shownLook = band.look; const dark = false;
    kGround.style.background = 'var(--k-paper)';
    stage.style.setProperty('--k-ink', dark ? '#ffffff' : '');
    $('#kCopy').style.color = dark ? '#fff' : '';
    stage.style.setProperty('--hl', dark ? 'rgba(255,255,255,.28)' : 'var(--k-hl)');
    stage.style.setProperty('--chip-bg', dark ? '#ffffff' : '#17181A'); stage.style.setProperty('--chip-fg', dark ? '#17181A' : '#FFD97A');
    kEnd.style.color = dark ? '#fff' : '';
    const img = $('#kEndMark img'); if (img) img.src = `/catalogue/logo-${img.dataset.logo}-${dark ? 'paper' : 'ink'}.png`;
  }
  const scenes = S.plan.scenes || [];
  const gi = sceneIndexAt(t), cur = scenes[gi] || { screen: '' }, prev = scenes[gi - 1];
  const p = gi ? ease((t - cur.s) / .42) : 1, endOn = cur.screen === 'end';
  $$('.scr', phone).forEach((img) => {
    const s = img.dataset.s;
    if (endOn) { img.style.opacity = s === (prev && prev.screen) ? 1 : 0; img.style.transform = ''; return; }
    if (s === cur.screen) { img.style.opacity = p; img.style.transform = `translateX(${(1 - p) * 9}%)`; }
    else if (prev && s === prev.screen && p < 1) { img.style.opacity = 1; img.style.transform = `translateX(${-p * 6}%)`; }
    else img.style.opacity = 0;
  });
  rig.style.opacity = endOn ? 1 - p : 1;
  kEnd.style.opacity = endOn ? p : 0;
  const v = { ...camAt(t) }, W = rig.offsetWidth, H = rig.offsetHeight;
  if (S.format === 'vertical') v.z = 1 + (v.z - 1) * .45;
  const k = clamp((v.z - 1) / .55) * .72, dx = (v.x - .5) * W, dy = (v.y - .5) * H;
  rig.style.transform = `translate(${-dx * v.z * k}px, ${-dy * v.z * k}px) scale(${v.z * (endOn ? 1 - .06 * p : 1)})`;
  const ty = D.typed.find((x) => t >= x.s - .1 && (x.screen === cur.screen || (prev && x.screen === prev.screen && p < 1)));
  if (ty && !endOn) {
    const tw = ty.words.filter((x) => t >= x.t), r = ty.rect;
    Object.assign(typedEl.style, { display: tw.length ? 'block' : 'none', left: r[0] * 100 + '%', top: r[1] * 100 + '%', width: r[2] * 100 + '%', minHeight: r[3] * 100 + '%' });
    typedEl.innerHTML = esc(tw.map((x) => x.w).join(' ')) + (tw.length === ty.words.length ? '' : '<i></i>');
  } else typedEl.style.display = 'none';
  // What the app hears: marked in the sketch only. In the video the app's own screen answers it.
  const hd = D.heard.find((x) => t >= x.s - .1 && t < x.e && x.screen === cur.screen);
  if (hd && !endOn) {
    const hw = hd.words.filter((x) => t >= x.t);
    heardEl.style.display = 'block';
    heardEl.innerHTML = `<b>The app hears · ${esc(hd.cue)}</b>${esc(hw.map((x) => x.w).join(' '))}${hw.length === hd.words.length ? '' : '<i></i>'}`;
  } else heardEl.style.display = 'none';
  const f = D.focus.find((x) => t >= x.s && t < x.e + .2);
  if (f) { const r = f.rect; Object.assign(spot.style, { left: r[0] * 100 + '%', top: r[1] * 100 + '%', width: r[2] * 100 + '%', height: r[3] * 100 + '%' }); spot.style.opacity = Math.min(ease((t - f.s) / .2), 1 - ease((t - f.e) / .2)); } else spot.style.opacity = 0;
  const l = D.lifts.find((x) => t >= x.s && t < x.e + .3);
  if (l) {
    const r = l.rect, q = Math.min(ease((t - l.s) / .45), 1 - ease((t - l.e) / .3));
    Object.assign(liftc.style, { left: r[0] * 100 + '%', top: r[1] * 100 + '%', width: r[2] * 100 + '%', height: r[3] * 100 + '%', backgroundImage: `url("${screenImg(l.screen)}")`, backgroundSize: `${100 / r[2]}% ${100 / r[3]}%`, backgroundPosition: `${r[0] / Math.max(.001, 1 - r[2]) * 100}% ${r[1] / Math.max(.001, 1 - r[3]) * 100}%`, opacity: q > 0 ? 1 : 0, transform: `translateY(${-q * 22}%) scale(${1 + .07 * q})` });
    dimEl.style.opacity = q;
  } else { liftc.style.opacity = 0; dimEl.style.opacity = 0; }
  const tp = D.taps.find((x) => t >= x.t - .38 && t < x.t + .65);
  if (tp) {
    const d = t - tp.t; tapEl.style.left = ring.style.left = tp.x * 100 + '%'; tapEl.style.top = ring.style.top = tp.y * 100 + '%';
    tapEl.style.opacity = d < 0 ? ease((d + .38) / .2) : 1 - ease((d - .3) / .3);
    tapEl.style.transform = `scale(${d < 0 ? 1 : d < .14 ? .82 : .82 + .18 * ease((d - .14) / .2)})`;
    ring.style.opacity = d < 0 ? 0 : 1 - ease(d / .6); ring.style.transform = `scale(${d < 0 ? 1 : 1 + 1.6 * ease(d / .6)})`;
  } else { tapEl.style.opacity = 0; ring.style.opacity = 0; }
  const li = lineAt(t), ln = lines()[li];
  if (li !== shownLine) {
    shownLine = li;
    kLine.innerHTML = ln ? (ln.words || []).map((w) => `<span class="w${w.anchor ? ' anc' : ''}">${esc(w.w)}</span>`).join(' ') : '';
  }
  const lw = ln ? ln.words || [] : [];
  $$('.w', kLine).forEach((el, i) => el.classList.toggle('on', !!lw[i] && t >= lw[i].s - .03));
  kLine.style.opacity = endOn ? 1 - p : 1;
  let chp = null; ((S.plan && S.plan.chapters) || []).forEach((c) => { if (t >= c.t) chp = c; });
  kChap.innerHTML = chp && !endOn ? `<b>Step ${String(chp.n).padStart(2, '0')}</b><span>${esc(chp.name)}</span>` : '';
}
function renderAt(t) {
  const show = drawReal(t);
  if (S.mode === 'sketch' || show === 'sketch') renderSketch(t);
  drawParts();
  $('#time').innerHTML = `${tc(t)} <span>/ ${tc(L())}</span>`;
  head.style.left = (t * PX) + 'px';
  const li = lineAt(t);
  $$('#libBody .script-line').forEach((el) => el.classList.toggle('cur', +el.dataset.i === li));
  const band = bandAt(t);
  $$('#lanes .clip.look').forEach((c) => c.classList.toggle('live', +c.dataset.i === ((S.plan && S.plan.looks) || []).indexOf(band)));
  drawSelBox();
}
function setFormat(f, reload = true) {
  S.format = f;
  $$('#fmtSeg button').forEach((x) => x.classList.toggle('on', x.dataset.f === f));
  stage.className = 'stage ' + FMT_CLASS[f] + (S.mode === 'render' && S.preview && S.preview.stale ? ' stale' : '');
  fitStage(); shownLine = -1; liveLoad(false);
  if (reload && !FIX) loadPlan().then(() => { buildScreens(); drawTimeline(); drawPreviewState(); renderAt(now()); });
  else renderAt(now());
}
function fitStage() {
  // Stacked on a narrow window the stage sets its own height: keep it on screen.
  const box = $('#pvStage'), w = box.clientWidth - 32, h = innerWidth <= 860 ? Math.min(innerHeight * .6, 560) : box.clientHeight - 12;
  const ar = { wide: 16 / 9, vertical: 9 / 16, square: 1, portrait: 4 / 5 }[S.format] || 16 / 9;
  stage.style.width = Math.max(120, Math.min(w, h * ar)) + 'px';
}
function previewFresh() { return !!(S.preview && S.preview.exists && !S.preview.stale); }
function drawPreviewState() {
  const pv = S.preview, bar = $('#staleBar'), render = S.mode === 'render';
  $$('#modeSeg button').forEach((b) => b.classList.toggle('on', b.dataset.m === S.mode));
  const rendering = !!(pv && pv.rendering) || renderingPreview, t = now();
  let text = '', tone = '', lineB = false, allB = false;
  if (S.mode === 'live' && !FIX && S.parts && liveShown()) { const pid = partsScreen(), psc = pid && screenOf(pid); text = psc ? `<b>Parts</b> of the ${esc(psc.label || pid)} screen, live: click one to give it a move` : '<b>Parts</b>: move the playhead onto a screen'; tone = 'ok'; }
  else if (S.mode === 'live' && !FIX) ({ text, tone, lineB, allB } = liveNow());
  else if (FIX) text = render ? '<b>Fixture</b>: real frames are drawn in the studio' : 'Sketch: flat, without the look';
  else if (rangeBusy) { tone = 'busy'; text = `<b>Rendering line ${rangeBusy.i + 1}</b> moving…`; }
  else if (rendering) { tone = 'busy'; text = '<b>Rendering the whole preview…</b>'; }
  else if (!render) text = 'Sketch: flat, without the look. <b>Live</b> shows the reel as it will be.';
  else if (S.parts) { const pid = partsScreen(), psc = pid && screenOf(pid); text = psc ? `<b>Parts</b> of the ${esc(psc.label || pid)} screen, from the app's own widgets: click one to edit its move or give it one` : '<b>Parts</b>: move the playhead onto a screen'; }
  else if (frameBusy) { tone = 'busy'; text = S.state && S.state.renderer === false && S.state.frames === false ? '<b>Starting the renderer</b>: the first frame after the studio starts waits for the app to build, about half a minute' : `<b>Drawing the real frame</b> at ${t.toFixed(2)} s…`; }
  else ({ text, tone, lineB, allB } = realNow);
  bar.dataset.tone = tone;
  $('#staleText').innerHTML = text;
  $('#staleText').title = $('#staleText').textContent;
  $('#renderLineB').hidden = FIX || !lineB || !!rangeBusy;
  $('#renderPvB').hidden = FIX || !allB || rendering;
}
let renderingPreview = false;
async function renderPreview(quiet) {
  if (FIX) { toast('Fixture: nothing to render'); return; }
  renderingPreview = true; drawPreviewState();
  const r = await getJson('/api/n/preview', { method: 'POST', body: JSON.stringify({ reel: S.reel, format: S.format }) });
  if (!r.ok) { renderingPreview = false; drawPreviewState(); toast((r.body && r.body.error) || 'Could not render the preview'); return; }
  if (!quiet) toast('Rendering the preview');
}

/* ---------- The clock: the page keeps time; the take and the video follow ---------- */
let playing = false, clockT = 0, base = 0, t0 = 0, loopScene = null;
const now = () => (playing ? clamp(base + (performance.now() - t0) / 1000, 0, L()) : clockT);
function soundSource() {
  if (S.mode === 'render' && previewFresh() && !video.hidden && vidOff === 0) return video;
  return S.take && audio.src ? audio : null;
}
function syncMedia(force) {
  const t = now(), src = soundSource(), vidOn = S.mode === 'render' && !video.hidden;
  if (vidOn && video.readyState > 0) {
    const vt = t - vidOff;
    if (force || Math.abs(video.currentTime - vt) > .2) { try { video.currentTime = clamp(vt, 0, (video.duration || vt + 1) - .01); } catch (e) {} }
    video.muted = src !== video || !S.soundOn;
    if (playing && video.paused) video.play().catch(() => {}); else if (!playing && !video.paused) video.pause();
  }
  if (S.take && audio.src) {
    const want = t - S.voiceAt, on = src === audio && playing && want >= 0 && (!audio.duration || want < audio.duration);
    audio.muted = !S.soundOn;
    if (on) {
      if (force || Math.abs(audio.currentTime - want) > .15) { try { audio.currentTime = want; } catch (e) {} }
      if (audio.paused) audio.play().catch(() => toast('Press play again to start the sound'));
    } else if (!audio.paused) audio.pause();
  }
}
function frame() {
  if (!playing) return;
  // The sound keeps the time when it is playing: the page's clock follows it.
  const src = soundSource();
  if (src && !src.paused && !src.seeking && src.readyState > 2) {
    const mt = src === audio ? audio.currentTime + S.voiceAt : video.currentTime + vidOff;
    if (Math.abs(mt - now()) < .5) { base = mt; t0 = performance.now(); }
  }
  let t = now();
  if (stopAtT != null && t >= stopAtT) { const end = stopAtT; stopAtT = null; stop(); seek(end); return; }
  if (S.loop && loopScene && t >= loopScene.e) { seek(loopScene.s); t = loopScene.s; }
  if (t >= L() - 1e-3 && !S.loop) { stop(); seek(L()); return; }
  renderAt(t); syncMedia(false);
  requestAnimationFrame(frame);
}
function play() {
  if (!S.plan) return;
  liveUrl = null; liveFps = 0;
  if (clockT >= L() - .05) clockT = 0;
  const scenes = S.plan.scenes || []; loopScene = scenes[sceneIndexAt(clockT)] || null;
  base = clockT; t0 = performance.now(); playing = true;
  $('#playIco').outerHTML = ICON.pause.replace('<svg', '<svg id="playIco"');
  syncMedia(true); requestAnimationFrame(frame);
  livePlay();
}
function stop() {
  if (playing) clockT = now();
  playing = false; audio.pause(); video.pause(); wantFrame(); liveTime(clockT);
  const ico = $('#playIco'); if (ico) ico.outerHTML = ICON.play.replace('<svg', '<svg id="playIco"');
}
function seek(t) {
  clockT = clamp(t, 0, L());
  if (playing) { base = clockT; t0 = performance.now(); }
  syncMedia(true); renderAt(clockT);
  if (!playing) wantFrame();
}
const scenesList = () => (S.plan && S.plan.scenes) || [];
$('#playB').addEventListener('click', () => (playing ? stop() : play()));
$('#prevB').addEventListener('click', () => { const t = now(); const s = [...scenesList()].reverse().find((x) => x.s < t - .3); seek(s ? s.s : 0); });
$('#nextB').addEventListener('click', () => { const t = now(); const s = scenesList().find((x) => x.s > t + .05); seek(s ? s.s : L()); });
$('#loopB').addEventListener('click', (e) => { S.loop = !S.loop; loopScene = scenesList()[sceneIndexAt(now())] || null; e.currentTarget.classList.toggle('on', S.loop); toast(S.loop ? 'Looping the scene' : 'Loop off'); });
$('#soundT').addEventListener('click', (e) => { S.soundOn = !S.soundOn; e.currentTarget.classList.toggle('on', S.soundOn); syncMedia(false); });
$('#safeT').addEventListener('click', (e) => { S.safe = !S.safe; e.currentTarget.classList.toggle('on', S.safe); $('#safe').hidden = !S.safe; });
$('#fmtSeg').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b && b.dataset.f !== S.format) setFormat(b.dataset.f); });
$('#modeSeg').addEventListener('click', (e) => {
  const b = e.target.closest('button'); if (!b) return;
  S.mode = b.dataset.m; S.modeChosen = true; drawPreviewState(); setFormat(S.format, false); syncMedia(true); renderAt(now()); wantFrame();
});
$('#renderPvB').addEventListener('click', () => renderPreview(false));
$('#renderLineB').addEventListener('click', () => renderLine(lineAt(now()), false));
$('#stillB').addEventListener('click', still);
$('#undoB').addEventListener('click', undo);
video.addEventListener('loadedmetadata', () => syncMedia(true));
async function still() {
  if (FIX) { toast(`Fixture: a still at ${now().toFixed(2)} s renders in the studio`); return; }
  const t = now(); toast(`Rendering a still at ${t.toFixed(2)} s`);
  const r = await getJson(`/api/still?t=${t.toFixed(2)}&reel=${encodeURIComponent(S.reel)}&format=${S.format}`, { method: 'POST' });
  if (r.ok && r.body && r.body.ok) { toast('Still saved: ' + r.body.path.split('/').slice(-3).join('/')); window.open(r.body.url, '_blank'); }
  else toast('The still failed: see the log');
}
function copyTime() {
  const t = tc(now()) + ` (${now().toFixed(2)} s)`;
  (navigator.clipboard ? navigator.clipboard.writeText(t) : Promise.reject()).then(() => toast('Copied ' + t), () => toast(t));
}
$('#copyB').addEventListener('click', copyTime);

/* ---------- Placing a tap or a box on the screen ---------- */
// With an action selected, press on the phone to place a point or drag a box.
let drag = null;
phone.addEventListener('pointerdown', (e) => {
  const a = selAction(); if (!a || S.mode !== 'sketch' || !['tap', 'focus', 'lift', 'type', 'move'].includes(a.kind)) return;
  e.preventDefault(); phone.setPointerCapture(e.pointerId);
  const r = phone.getBoundingClientRect(), at = (ev) => [clamp((ev.clientX - r.left) / r.width), clamp((ev.clientY - r.top) / r.height)];
  drag = { a, from: at(e), to: at(e), at };
});
phone.addEventListener('pointermove', (e) => {
  if (!drag) return; drag.to = drag.at(e);
  const [x0, y0] = drag.from, [x1, y1] = drag.to, box = $('#selBox'), pr = phone.getBoundingClientRect(), sr = stage.getBoundingClientRect();
  if (drag.a.kind !== 'tap') Object.assign(box.style, { display: 'block', left: pr.left - sr.left + Math.min(x0, x1) * pr.width + 'px', top: pr.top - sr.top + Math.min(y0, y1) * pr.height + 'px', width: Math.abs(x1 - x0) * pr.width + 'px', height: Math.abs(y1 - y0) * pr.height + 'px' });
});
phone.addEventListener('pointerup', () => {
  if (!drag) return; const { a, from, to } = drag; drag = null;
  const r3 = (v) => Math.round(v * 1000) / 1000;
  let box;
  if (a.kind === 'tap') box = [r3(to[0]), r3(to[1])];
  else {
    const w = Math.abs(to[0] - from[0]), h = Math.abs(to[1] - from[1]);
    // A press without a drag moves the box, keeping its size.
    const old = (a.kind === 'type' ? a.into : a.box) || [0, 0, .9, .06];
    box = w < .02 && h < .01 ? [r3(clamp(to[0] - old[2] / 2, 0, 1 - old[2])), r3(clamp(to[1] - old[3] / 2, 0, 1 - old[3])), old[2], old[3]] : [r3(Math.min(from[0], to[0])), r3(Math.min(from[1], to[1])), r3(w), r3(h)];
  }
  setActionTarget(a, box);
  // A box drawn on a part the catalogue names becomes that part: it fits and follows the app's layout.
  if (box.length === 4 && a.kind !== 'type') {
    const scr = (scenesList()[sceneIndexAt(a.t + .01)] || {}).screen, p = partUnder(scr, box);
    if (p) { setActionValue(a, partKey(p)); toast(`On ${partLabel(p)}: the part is used. ⌘Z keeps the box you drew`); }
  }
});

/* ---------- The timeline ---------- */
let PX = 44;
const hidden = new Set(), locked = new Set();
$('#heads').innerHTML = '<div class="rh"></div>' + TRACKS.map((tr, i) => `${i === 0 || TRACKS[i - 1].g !== tr.g ? `<div class="tg">${tr.g}</div>` : ''}<div class="th" style="--h:${tr.h}px" data-k="${tr.k}"><b><i style="background:${tr.c}"></i>${tr.n}</b><button title="Show or hide" data-act="eye" aria-label="Show or hide ${tr.n}">${ICON.eye}</button><button title="Lock: clicks pass through" data-act="lock" aria-label="Lock ${tr.n}">${ICON.lock}</button></div>`).join('');
const head = document.createElement('div'); head.className = 'head';
// The music's file, whether the spec writes `music` as a path or a map.
function musicFile() { const m = (S.spec || {}).music; return m && typeof m === 'object' ? (m.file || '') : (m && m !== 'none' ? m : ''); }
function setMusicFile(v) { edit((s) => { const m = s.music; if (m && typeof m === 'object') { if (v) m.file = v; else delete m.file; } else if (v) s.music = v; else delete s.music; }); }
// Where the plan starts the music into its file (the offset it chose, or the spec's).
function musicOffset() { const b = S.plan && S.plan.beats; if (b && typeof b.offset === 'number') return b.offset; const m = (S.spec || {}).music; return m && typeof m.offset === 'number' ? m.offset : 0; }
// The beats under the music, listened to once by the studio.
async function loadBeats() {
  if (FIX) return;
  if (!musicOn()) { S.beats = null; S.beatsKey = null; return; }
  const key = S.reel + '|' + JSON.stringify((S.spec || {}).music || null);
  if (S.beatsKey === key && S.beats) return;
  S.beatsKey = key; S.beats = null;
  const r = await getJson(`/api/n/beats?reel=${encodeURIComponent(S.reel)}`);
  S.beats = r.ok ? r.body : null;
}
// Beat and bar ticks for the music clip, on the video's clock; with the beats
// too close to tell apart, the bars alone.
function beatTicks(len, x) {
  const b = S.beats; if (!b || !b.available || !(b.beats || []).length) return '';
  const off = musicOffset(), bars = new Set((b.downbeats || []).map((t) => t.toFixed(3))), dense = x(60 / b.bpm) < 7;
  let out = '';
  for (const t of b.beats) {
    const v = t - off; if (v < 0) continue; if (v > len) break;
    const bar = bars.has(t.toFixed(3));
    if (!bar && dense) continue;
    out += `<line class="${bar ? 'bar' : 'bt'}" x1="${x(v)}" x2="${x(v)}" y1="${bar ? 12 : 24}" y2="34"/>`;
  }
  return out;
}
function musicOn() { const s = S.spec || {}; return s.music !== 'none' && s.sound !== 'effects' && s.sound !== 'silent'; }
function drawTimeline() {
  const lanes = $('#lanes'), p = S.plan;
  if (!p) { lanes.innerHTML = ''; return; }
  const len = L(), W = Math.ceil((len + 3) * PX);
  lanes.style.width = W + 'px';
  const step = PX < 20 ? 5 : 1;
  let r = '<div class="ruler" id="ruler">';
  for (let s = 0; s <= len + 3; s += step) r += `<div class="tk${s % 5 === 0 ? ' maj' : ''}" style="left:${s * PX}px">${s % 5 === 0 ? `<span>${tc(s).slice(0, 5)}</span>` : ''}</div>`;
  (p.chapters || []).forEach((c) => { r += `<div class="chap" style="left:${Math.max(0, c.t) * PX}px">${String(c.n).padStart(2, '0')} ${esc(c.name)}</div>`; });
  r += '</div>';
  const x = (t) => t * PX;
  const clip = (cls, s, e, inner, data, st = '') => `<div class="clip ${cls}" style="left:${x(s)}px;width:${Math.max(6, x(e - s) - 3)}px;${st}" ${data}>${inner}</div>`;
  let lastG = null;
  const lane = (tr, html) => { const g = tr.g !== lastG ? '<div class="lg"></div>' : ''; lastG = tr.g; return `${g}<div class="lane${hidden.has(tr.k) ? ' off' : ''}" style="--h:${tr.h}px" data-k="${tr.k}">${html}</div>`; };
  const out = [];
  // Scenes: the look as a strip over them, and between each two, how the next arrives.
  const looks = (p.looks || []).map((m, i) => { const lk = lookOf(m.look); return clip('look strip', m.s, m.e, `<span class="lk"><div class="mini" data-k="${esc(m.look)}" style="position:absolute;inset:0">${lk.mini}</div></span>${esc(lk.n)}${m.part ? ' · ' + esc(m.part) : ''}`, `data-type="look" data-i="${i}" title="The look here: click to change it"`); }).join('');
  const scenes = (p.intro > 0 ? clip('scene intro', 0, p.intro, '<span>Intro</span>', 'data-type="intro" data-i="0" title="The intro: its lines and logo. Click to edit"') : '') + (p.scenes || []).map((s, i) => clip('scene' + (i ? ' after' : ''), s.s, s.e, (s.screen === 'end' ? '<span>End card</span>' : `<img src="${screenImg(s.screen)}" alt=""><span>${esc(s.label || screenLabel(s.screen))}</span>`) + `<i class="st" data-scenetrim="${i}" title="Drag: how long ${esc(s.screen === 'end' ? 'the end card' : s.label || screenLabel(s.screen))} stays on screen"></i>`, `data-type="scene" data-i="${i}"`)).join('');
  const chips = (p.scenes || []).map((sc, i) => (i === 0 ? '' : `<button class="txc${viaOwn(i) ? ' own' : ''}${txOpen === i ? ' sel' : ''}" data-tx="${i}" style="left:${x(sc.s)}px" title="How ${esc(sc.label || 'the next scene')} arrives: click to change it">${esc(viaName(sc))}</button>`)).join('');
  out.push(lane(TRACK.scene, looks + scenes + chips));
  const stale = !S.take || (S.take && S.take.stale), reading = isReading();
  // Each line runs to the end of its pause: the hatched tail, dragged by its grip.
  const tail = (h) => (h > 0 ? `<b class="tail" style="width:${h * PX}px"></b>` : '');
  const grip = (i) => `<i class="grip" data-grip="${i}" title="Drag: the pause after line ${i + 1}"></i>`;
  const introPieces = (p.introParts || []).map((q) => clip('words intro', q.s, Math.max(q.e, q.s + .3), q.kind === 'logo' ? '<span class="ti">◆</span>Intro logo' : `<span class="ti">T</span>${esc(q.text.replace(/[{}]/g, ''))}`, `data-type="intro" data-i="0" data-mark="${q.kind === 'logo' ? 'open.logo' : 'open.lines'}" data-seek="${((q.s + Math.max(q.e, q.s + .3)) / 2).toFixed(2)}" ${q.kind === 'line' ? `data-introline="${q.i}"` : ''} title="${q.kind === 'logo' ? "The intro's logo: click to show and edit it" : "One of the intro's lines (its own, not a spoken line): click to show and edit it, double-click to change its words"}"`)).join('');
  out.push(lane(TRACK.words, introPieces + lines().map((ln, i) => { const e = Math.max(ln.e, ln.s + .2), h = holdOf(i); return clip('words', ln.s, e + h, `<span class="ti">T</span>${esc(ln.text)}${tail(h)}${grip(i)}`, `data-type="words" data-i="${i}" title="Double-click to edit the words; drag the right edge for the pause after them"`); }).join('')));
  // Media: the pictures and logos over the reel, each from when it comes to when it goes.
  const mEnds = [], mClips = specMedia().map(({ m, i }) => {
    const s0 = +m.at || 0, e0 = Math.max(m.until != null ? +m.until : len, s0 + .3);
    let r = mEnds.findIndex((end) => end <= s0 - .02); if (r < 0) { r = mEnds.length; mEnds.push(e0); } else mEnds[r] = e0;
    return clip('media', s0, e0, `<i class="mh l"></i>${mediaThumb(m) ? `<img src="${esc(mediaThumb(m))}" alt="">` : ''}<span>${esc(mediaName(m))}</span><i class="mh r"></i>`, `data-type="media" data-i="${i}" title="${esc(mediaName(m))}: drag to move it in time, its ends to trim; drag it on the frame to place it"`, `top:${4 + r * 26}px;bottom:auto;height:22px`);
  });
  const mediaH = Math.max(TRACK.media.h, mEnds.length * 26 + 8);
  out.push(lane({ ...TRACK.media, h: mediaH }, mClips.join('') || `<span class="note lane-note">Drag a logo or a picture from Media onto the frame.</span>`));
  const mh = $('#heads .th[data-k="media"]'); if (mh) mh.style.setProperty('--h', mediaH + 'px');
  // Actions: each a bar from when it starts to when it lets go, packed into rows.
  // Screen changes are the chips on Scenes, not bars here.
  const ends = [], bars = (p.actions || []).map((a, i) => ({ a, i })).filter(({ a }) => a.kind !== 'go' && !isMotion(a.kind)).map(({ a, i }) => {
    const s0 = a.t, e0 = Math.max(a.e != null ? a.e : a.t + .7, s0 + .35);
    let r = ends.findIndex((end) => end <= s0 - .02); if (r < 0) { r = ends.length; ends.push(e0); } else ends[r] = e0;
    return { a, i, s0, e0, r };
  });
  const actH = Math.max(TRACK.act.h, ends.length * 20 + 8);
  out.push(lane({ ...TRACK.act, h: actH }, bars.map(({ a, i, s0, e0, r }) => `<div class="abar k-${esc(a.kind)}${a.beat ? ' onbeat' : ''}" style="left:${x(s0)}px;width:${Math.max(16, x(e0 - s0) - 2)}px;top:${4 + r * 20}px" data-type="act" data-i="${i}" title="${esc(a.kind)} on “${esc(a.anchor)}”${actAim(a) ? ', at ' + esc(actAim(a)) : ''}. Drag it onto another phrase${TRIM.has(a.kind) ? '; drag its end for how long it holds' : ''}${a.kind === 'lift' ? ', its start for how long it waits' : ''}">${a.kind === 'lift' ? '<i class="hl"></i>' : ''}<span><b>${esc(a.kind)}</b>${actAim(a) ? ' → ' + esc(actAim(a)) : ''}</span>${TRIM.has(a.kind) ? '<i class="hr"></i>' : ''}</div>`).join('')));
  const ah = $('#heads .th[data-k="act"]'); if (ah) ah.style.setProperty('--h', actH + 'px');
  // Motion: a row for the camera, the lens and each part moved; each move a bar from its word
  // to its rest, a diamond where it sets off, arrives, lets go and is back.
  const mRows = [], mBars = (p.actions || []).map((a, i) => ({ a, i })).filter(({ a }) => isMotion(a.kind));
  mBars.forEach(({ a }) => { const k = motionRow(a); if (!mRows.includes(k)) mRows.push(k); });
  mRows.sort((u, v) => (u === 'camera' ? 0 : u === 'lens' ? 1 : 2) - (v === 'camera' ? 0 : v === 'lens' ? 1 : 2));
  const motionH = Math.max(TRACK.motion.h, mRows.length * 26 + 8);
  out.push(lane({ ...TRACK.motion, h: motionH }, mBars.length ? mBars.map(({ a, i }) => {
    const go = +a.for || 1, back = +a.back || go, rest = a.stay ? a.e : a.e + back, w = Math.max(.35, rest - a.t), r = mRows.indexOf(motionRow(a));
    const kf = (t) => `<i class="kf" style="left:${((t - a.t) * PX).toFixed(1)}px"></i>`;
    const kl = (t0, t1) => `<i class="kl" style="left:${((t0 - a.t) * PX).toFixed(1)}px;width:${Math.max(0, (t1 - t0) * PX).toFixed(1)}px"></i>`;
    const held = Math.max(a.e, a.t + go), keys = [a.t, a.t + go].concat(a.stay ? [] : [held, held + back]);
    return `<div class="abar mbar k-${esc(a.kind)}${a.stay ? ' stays' : ''}" style="left:${x(a.t)}px;width:${Math.max(16, x(w) - 2)}px;top:${4 + r * 26}px" data-type="act" data-i="${i}" title="${esc(motionName(a))}: ${esc(motionSummary(a) || 'nothing yet')}, on “${esc(a.anchor)}”, over ${go.toFixed(2)} s${a.stay ? ', and it stays' : `, back over ${back.toFixed(2)} s`}. Drag it onto another phrase; drag its start for how long it waits, its end for how long it holds">${kl(a.t, a.t + go)}${a.stay ? '' : kl(held, held + back)}${keys.map(kf).join('')}<i class="hl"></i><span><b>${esc(motionName(a))}</b> ${esc(motionSummary(a))}</span>${a.stay ? '' : '<i class="hr"></i>'}</div>`;
  }).join('') : `<span class="note lane-note">Camera moves, lens changes and parts moving in 3D, on their words: add one from a line's anchors, or a part's menu.</span>`));
  const mth = $('#heads .th[data-k="motion"]'); if (mth) mth.style.setProperty('--h', motionH + 'px');
  // Voice: the take in each line; with no voice, the captions keep the pace.
  out.push(lane(TRACK.voice, reading ? `<span class="note lane-note">No voice: the captions are paced for reading. Choose a voice in the Reel panel to voice them.</span>` : lines().map((ln, i) => { const e = Math.max(ln.e, ln.s + .2), h = holdOf(i); return clip('voice' + (stale ? ' stale' : ''), ln.s, e + h, `<canvas data-i="${i}"></canvas><span>Line ${i + 1}</span>${tail(h)}${grip(i)}`, `data-type="voice" data-i="${i}" title="${stale ? 'Not voiced yet, or the words changed: re-voice it' : 'Line ' + (i + 1)}"`); }).join('')));
  if (musicOn()) {
    const duck = (reading ? [] : p.speech || []).map((sp) => `L${x(sp.s - .2)},24 L${x(sp.s)},31 L${x(sp.e)},31 L${x(sp.e + .6)},24`).join(' ');
    const name = musicFile() ? musicFile().split('/').pop() : "The app's music", bpm = S.beats && S.beats.available && S.beats.bpm ? ` · ${S.beats.bpm.toFixed(0)} BPM` : '';
    out.push(lane(TRACK.music, clip('music', 0, len, `<svg class="wave" preserveAspectRatio="none" viewBox="0 0 ${x(len)} 34">${Array.from({ length: Math.floor(x(len) / 4) }, (_, j) => { const h = 4 + 9 * Math.abs(Math.sin(j * .37) * Math.cos(j * .11)); return `<rect x="${j * 4}" y="${17 - h / 2}" width="2" height="${h}" fill="rgba(232,69,124,.55)"/>`; }).join('')}${beatTicks(len, x)}<path d="M0,24 ${duck} L${x(len)},24" fill="none" stroke="#fff" stroke-width="1.2" stroke-opacity=".7" vector-effect="non-scaling-stroke"/></svg><span>${esc(name)}${bpm}${reading ? '' : ' · ducks under the voice'}</span>`, 'data-type="music" data-i="0"')));
  } else out.push(lane(TRACK.music, `<span class="note" style="position:absolute;left:10px;top:50%;transform:translateY(-50%)">No music${S.spec && S.spec.sound === 'silent' ? ': silent' : ''}</span>`));
  out.push(lane(TRACK.sfx, S.spec && S.spec.sound === 'silent' ? '' : (p.sfx || []).map((f, i) => clip(`sfx ${f.sound === 'tap' ? 'r1' : 'r2'}`, f.t, f.t + .9, esc(f.sound), `data-type="sfx" data-i="${i}" title="${esc(f.sound)}"`)).join('')));
  lanes.innerHTML = r + out.join('');
  lanes.appendChild(head);
  // The take's waveform inside each line; before a take, where its words fall.
  $$('#lanes .clip.voice canvas').forEach((cv) => {
    const ln = lines()[+cv.dataset.i], w = cv.clientWidth, h = cv.clientHeight, dpr = devicePixelRatio || 1;
    cv.width = w * dpr; cv.height = h * dpr; const g = cv.getContext('2d'); g.scale(dpr, dpr); g.fillStyle = '#5fb0ff';
    const pk = S.peaks && S.peaks.peaks, n = pk ? pk.length : 0, tlen = (S.peaks && S.peaks.length) || len;
    // Drawn to the loudest peak, so a quiet take still shows its shape.
    const top = n ? Math.max(.05, ...pk) : 1;
    for (let px = 0; px < w; px += 3) {
      const t = ln.s + px / PX;
      let a;
      if (n && !(S.take && S.take.stale)) a = (pk[Math.min(n - 1, Math.max(0, Math.floor((t - S.voiceAt) / tlen * n)))] || 0) / top * .95;
      else { const wd = (ln.words || []).find((q) => t >= q.s && t < q.e); a = wd ? .18 + .2 * Math.abs(Math.sin(px * .7)) : 0; }
      const hh = Math.max(1, a * (h - 6)); g.fillRect(px, (h - hh) / 2, 2, hh);
    }
  });
  // Looks play their mini while on screen.
  $$('#lanes .clip.look .lk').forEach((el) => el.classList.add('play'));
  markSel(); renderAt(now());
  $('#tlMsg').hidden = !S.rough;
  if (S.rough) { $('#tlMsg').innerHTML = FIX ? `<b>Rough timeline:</b> the draft’s lines at the estimated pace. The studio works out the actions and looks.` : `<b>Rough timeline:</b> no narration plan yet (501). Lines use estimated times; actions and looks come with the plan.`; $('#tlMsg').title = S.planNote; }
}
$('#zoomR').addEventListener('input', (e) => { PX = +e.target.value; drawTimeline(); });
const lanesWrap = $('#lanesWrap');
lanesWrap.addEventListener('scroll', () => { $('#heads').scrollTop = lanesWrap.scrollTop; });
function tFromEvent(e) { const r = $('#lanes').getBoundingClientRect(); return clamp((e.clientX - r.left) / PX, 0, L()); }
let scrub = false;
lanesWrap.addEventListener('pointerdown', (e) => {
  if (e.button !== 0) return;
  if (e.target.closest('.ruler') || e.target.closest('.head')) { scrub = true; seek(tFromEvent(e)); return; }
  const g = e.target.closest('.grip'), gl = g && g.closest('.lane');
  if (g && !locked.has(gl.dataset.k)) { startHoldDrag(e, +g.dataset.grip); return; }
  const ip = e.target.closest('[data-mark]');
  if (ip && !locked.has('words')) { seek(+ip.dataset.seek); selectMark(ip.dataset.mark); wantFrame(); return; }
  const stt = e.target.closest('[data-scenetrim]');
  if (stt && !locked.has('scene')) { startSceneTrim(e, +stt.dataset.scenetrim); return; }
  const tx = e.target.closest('.txc');
  if (tx && !locked.has('scene')) { openTxPop(+tx.dataset.tx, tx); return; }
  const mc = e.target.closest('.clip.media[data-type]');
  if (mc && !locked.has('media')) {
    const i = +mc.dataset.i, side = e.target.classList.contains('r') && e.target.classList.contains('mh') ? 'r' : e.target.classList.contains('l') && e.target.classList.contains('mh') ? 'l' : 'm';
    select('media', i, { seek: false }); startMediaDrag(e, i, side); return;
  }
  const ab = e.target.closest('.abar[data-type]');
  if (ab && !locked.has(ab.closest('.lane').dataset.k)) {
    const i = +ab.dataset.i, side = e.target.classList.contains('hr') ? 'r' : e.target.classList.contains('hl') ? 'l' : null;
    select('act', i, { seek: !side });
    if (side) startActTrim(e, i, side); else startActDrag(e, i);
    return;
  }
  const c = e.target.closest('[data-type]'), laneEl = e.target.closest('.lane');
  if (c && laneEl && !locked.has(laneEl.dataset.k)) select(c.dataset.type, +c.dataset.i);
  else if (laneEl) { select(null); seek(tFromEvent(e)); }
});
addEventListener('pointermove', (e) => { if (scrub) seek(tFromEvent(e)); });
addEventListener('pointerup', () => { scrub = false; });
lanesWrap.addEventListener('dblclick', (e) => {
  const il = e.target.closest('[data-introline]'); if (il) { editIntroLineInPlace(il, +il.dataset.introline); return; }
  const c = e.target.closest('.clip.words, .clip.voice'); if (c && !e.target.closest('.grip') && !c.dataset.mark) editWordsInPlace(+c.dataset.i);
});
$('#heads').addEventListener('click', (e) => {
  const b = e.target.closest('button'); if (!b) return;
  const k = b.closest('.th').dataset.k, set = b.dataset.act === 'eye' ? hidden : locked;
  if (set.has(k)) set.delete(k); else set.add(k);
  b.classList.toggle('off', set.has(k));
  if (b.dataset.act === 'eye') $(`#lanes .lane[data-k="${k}"]`).classList.toggle('off', hidden.has(k));
  toast(`${b.dataset.act === 'eye' ? (hidden.has(k) ? 'Dimmed' : 'Shown') : (locked.has(k) ? 'Locked' : 'Unlocked')}: ${TRACKS.find((x) => x.k === k).n}`);
});

/* ---------- Selection ---------- */
function selAction() { const s = S.sel; return s && s.type === 'act' ? (S.plan.actions || [])[s.i] : null; }
function selTime(type, i) {
  const p = S.plan;
  return { media: () => (((S.spec || {}).media || [])[i] || {}).at || 0, act: () => p.actions[i].t, look: () => p.looks[i].s, scene: () => p.scenes[i].s, sfx: () => p.sfx[i].t, voice: () => lines()[i].s, words: () => lines()[i].s }[type];
}
function select(type, i, opts = {}) {
  S.sel = type ? { type, i } : null;
  if (type === 'act') { const a = S.plan.actions[i]; S.sel.key = { line: a.line, anchor: a.anchor, kind: a.kind }; }
  markSel();
  if (S.sel && type !== 'music' && opts.seek !== false) { const f = selTime(type, i); if (f) seek(f() + .02); }
  drawInspector(); drawSelBox();
  if (['looks', 'script', 'screens'].includes(S.tab)) drawLib();
}
function markSel() {
  $$('#lanes .sel').forEach((x) => x.classList.remove('sel'));
  if (S.sel) { const el = $(`#lanes [data-type="${S.sel.type}"][data-i="${S.sel.i}"]`); if (el) el.classList.add('sel'); }
  phone.classList.toggle('picking', !!selAction() && S.mode === 'sketch' && ['tap', 'focus', 'lift', 'type', 'move'].includes(selAction().kind));
}
function drawSelBox() {
  const box = $('#selBox');
  box.classList.remove('pt');
  if (drag || S.mode !== 'sketch' || !S.sel) { if (!drag) box.style.display = 'none'; return; }
  const sr = stage.getBoundingClientRect();
  if (S.sel.type === 'words') {
    const r = kLine.getBoundingClientRect();
    Object.assign(box.style, { display: 'block', left: (r.left - sr.left - 6) + 'px', top: (r.top - sr.top - 6) + 'px', width: (r.width + 12) + 'px', height: (r.height + 12) + 'px' });
    return;
  }
  const a = selAction();
  if (a) {
    const scr = scenesList()[sceneIndexAt(a.t + .01)], rr = (a.kind === 'type' ? a.into : a.box) || partBox(scr && scr.screen, a.part);
    if (rr) {
      const pr = phone.getBoundingClientRect();
      if (rr.length === 2) { box.classList.add('pt'); Object.assign(box.style, { display: 'block', left: (pr.left - sr.left + rr[0] * pr.width) + 'px', top: (pr.top - sr.top + rr[1] * pr.height) + 'px' }); }
      else Object.assign(box.style, { display: 'block', left: (pr.left - sr.left + rr[0] * pr.width) + 'px', top: (pr.top - sr.top + rr[1] * pr.height) + 'px', width: rr[2] * pr.width + 'px', height: rr[3] * pr.height + 'px' });
      return;
    }
  }
  box.style.display = 'none';
}

/* ---------- Right-click menus ---------- */
const ctx = document.createElement('div'); ctx.className = 'ctx'; ctx.hidden = true; ctx.setAttribute('role', 'menu'); document.body.appendChild(ctx);
let ctxItems = [];
function openMenu(e, items) {
  e.preventDefault(); ctxItems = items;
  ctx.innerHTML = items.map(([n, k, cls, fn], j) => (n === 'hr' ? '<hr>' : `<button role="menuitem" class="${cls || ''}" data-j="${j}" ${fn ? '' : 'disabled'}>${esc(n)}<span>${esc(k || '')}</span></button>`)).join('');
  ctx.hidden = false;
  ctx.style.left = Math.min(innerWidth - 230, e.clientX) + 'px';
  ctx.style.top = Math.max(8, Math.min(innerHeight - ctx.offsetHeight - 10, e.clientY)) + 'px';
}
ctx.addEventListener('click', (e) => { const b = e.target.closest('button'); if (!b) return; ctx.hidden = true; const it = ctxItems[+b.dataset.j]; if (it && it[3]) it[3](); });
addEventListener('pointerdown', (e) => { if (!e.target.closest('.ctx')) ctx.hidden = true; if (!e.target.closest('.menu') && !e.target.closest('#projBtn')) closeReelMenu(); });
lanesWrap.addEventListener('contextmenu', (e) => {
  const c = e.target.closest('[data-type]');
  const at = { x: e.clientX, y: e.clientY };
  if (!c) { const t = tFromEvent(e); openMenu(e, [['Move the playhead here', '', '', () => seek(t)], ['Add a line here', '', '', () => addLine(lineAt(t))], ['Add a move here…', '', '', () => pickMove(at, lineAt(t))], ['hr'], ['Copy the time', 'C', '', copyTime], ['Render a still', 'S', '', still]]); return; }
  const type = c.dataset.type, i = +c.dataset.i; select(type, i);
  if (type === 'intro') { openMenu(e, [['Edit the intro', '', '', () => select('intro', 0)], ['Look for the intro…', '', '', () => pickLook(at, { intro: true })], ['Write it with Claude…', '', '', () => aiAction('intro')], ['hr'], ['Remove the intro', '', 'danger', S.spec.open ? () => edit((s) => { delete s.open; }) : null]]); return; }
  const T = { voice: 1, words: 1 };
  const items = T[type] ? [
    ['Re-voice line', '', '', () => revoice(i)],
    ['Edit the words', 'double-click', '', () => editWordsInPlace(i)],
    ['Add a move…', '', '', () => pickMove(at, i)],
    ['Pick a part on the screen', 'P', '', () => { select('voice', i, { seek: false }); setParts(true); }],
    ['Look from this line…', '', '', () => pickLook(at, { line: i })],
    ['Text style…', '', '', () => pickBorrow(at, { line: i }, 'reveal')],
    ['Render this line', 'R', '', () => { S.mode = 'render'; drawPreviewState(); renderLine(i, false); }],
    ['hr'],
    ['Add a line after', '', '', () => addLine(i)],
    ['Move up', '', '', i > 0 ? () => moveLine(i, -1) : null],
    ['Move down', '', '', i < lines().length - 1 ? () => moveLine(i, 1) : null],
    ['hr'],
    ['Copy the text', '', '', () => navigator.clipboard && navigator.clipboard.writeText(lines()[i].text).then(() => toast('Copied'))],
    ['Delete line', '⌫', 'danger', lines().length > 1 ? () => deleteLine(i) : null],
  ] : type === 'look' ? [
    ['Change look…', '', '', () => pickLook(at, { band: i })],
    ['New look from the line at the playhead', '', '', () => splitLook()],
    ['Apply to the whole reel', '', '', () => wholeReelLook(i)],
    ['hr'],
    ['Remove this change of look', '', 'danger', lookTarget(i).line != null ? () => edit((s) => { delete s.lines[lookTarget(i).line].look; }) : null],
  ] : type === 'act' ? [
    ['Move to another word…', '', '', () => { const el = $('#ancS'); if (el) el.focus(); }],
    ['Change the move…', '', '', () => pickKind(at, i)],
    ['Pick its part on the screen', 'P', '', ['tap', 'focus', 'lift', 'move'].includes(S.plan.actions[i].kind) ? () => setParts(true) : null],
    ['hr'],
    ['Delete', '⌫', 'danger', () => deleteAction(i)],
  ] : type === 'scene' ? [
    ['Go to its start', '', '', () => seek(S.plan.scenes[i].s + .02)],
    ['Use another screen…', '', '', () => setTab('screens')],
    ['Look for this scene…', '', '', () => pickLook(at, { scene: i })],
    ['Camera…', '', '', () => pickBorrow(at, { scene: i }, 'camera')],
    ['Transition into it…', '', '', () => pickBorrow(at, { scene: i }, 'transition')],
    ['Render a still here', 'S', '', still],
  ] : [['Copy the time', 'C', '', copyTime], ['Render a still', 'S', '', still]];
  openMenu(e, items);
});

/* ---------- Editing the spec ---------- */
const anchorsOf = (say) => [...String(say || '').matchAll(/\[([^\]]+)\]/g)].map((m) => m[1]);
const r3 = (v) => Math.round(v * 1000) / 1000;
function doOf(s, line, anchor) { const l = s.lines[line]; l.do = l.do || {}; l.do[anchor] = l.do[anchor] || {}; return l.do[anchor]; }
function tidyDo(l) { if (!l.do) return; for (const k of Object.keys(l.do)) if (!Object.keys(l.do[k]).length) delete l.do[k]; if (!Object.keys(l.do).length) delete l.do; }
function setSay(i, say) {
  const keep = anchorsOf(say); let dropped = 0;
  edit((s) => {
    const l = s.lines[i]; l.say = say;
    if (l.do) for (const k of Object.keys(l.do)) if (!keep.includes(k)) { dropped += Object.keys(l.do[k]).length; delete l.do[k]; }
    tidyDo(l);
  });
  if (dropped) toast(`${dropped} action${dropped === 1 ? '' : 's'} went with ${dropped === 1 ? 'its' : 'their'} anchor`);
}
function setLine(i, key, value) { edit((s) => { const l = s.lines[i]; if (value === '' || value == null) delete l[key]; else l[key] = value; }); }
// The fixture's plan is fixed: adding or moving lines would leave it describing other lines.
function fixedPlan() { if (FIX) toast('Fixture: lines are added, moved and deleted in the studio, where the plan is worked out again'); return FIX; }
function addLine(after) {
  if (fixedPlan()) return;
  const base = specLine(after) || specLine(lines().length - 1) || { screen: 'home' };
  edit((s) => { s.lines.splice(after + 1, 0, { screen: base.screen === 'end' ? (s.lines[0] || {}).screen || 'home' : base.screen, say: 'A new line, with an [anchor].', hold: 0.3 }); });
  S.sel = { type: 'voice', i: after + 1 }; drawInspector(); toast('Line added: write what it says');
}
function moveLine(i, by) { if (fixedPlan()) return; edit((s) => { const [l] = s.lines.splice(i, 1); s.lines.splice(i + by, 0, l); }); S.sel = { type: 'voice', i: i + by }; drawInspector(); }
function deleteLine(i) { if (fixedPlan()) return; edit((s) => { s.lines.splice(i, 1); }); S.sel = null; drawInspector(); toast('Line deleted (⌘Z undoes)'); }
function defaultFor(kind, a, anchor) {
  const old = a ? (a.kind === 'type' ? a.into : a.box) : null;
  const centre = old ? (old.length === 4 ? [r3(old[0] + old[2] / 2), r3(old[1] + old[3] / 2)] : old) : [0.5, 0.5];
  const box = old && old.length === 4 ? old : [0.05, 0.4, 0.9, 0.08];
  const here = a ? (scenesList()[sceneIndexAt(a.t + .01)] || {}).screen : null;
  const ids = ((S.catalogue && S.catalogue.screens) || []).map((x) => x.id).concat(scenesList().map((x) => x.screen));
  return { tap: centre, focus: box, lift: box, type: { text: a ? a.anchor : '', into: old && old.length === 4 ? old : [0.05, 0.1, 0.9, 0.1] }, go: ids.find((x) => x && x !== here && x !== 'end') || 'end', scroll: 240, hero: ((S.heroes && S.heroes.scenes[0]) || { name: 'orbit' }).name, clip: ((S.clips && S.clips.clips[0]) || { name: 'share' }).name , diagram: { flow: diagramDefault('flow') }, hear: a ? (a.kind === 'type' && a.text ? a.text : a.anchor) : (anchor || ''), camera: { zoom: 1.2, for: 1 }, lens: { blur: 3, for: 0.6 }, move: a && a.part ? { ...a.part, z: 80, for: 0.8 } : { box, z: 80, for: 0.8 } }[kind];
}
function setActionKind(a, kind) {
  if (kind === a.kind) return;
  const line = specLine(a.line), d = line && line.do && line.do[a.anchor];
  if (d && d[kind] !== undefined) { toast(`“${a.anchor}” already has a ${kind}`); return; }
  edit((s) => { const dd = doOf(s, a.line, a.anchor); delete dd[a.kind]; dd[kind] = defaultFor(kind, a); });
  S.sel.key = { line: a.line, anchor: a.anchor, kind };
}
function setActionAnchor(a, anchor) {
  const line = specLine(a.line), there = line && line.do && line.do[anchor];
  if (there && there[a.kind] !== undefined) { toast(`“${anchor}” already has a ${a.kind}`); return; }
  edit((s) => { const from = doOf(s, a.line, a.anchor), v = from[a.kind]; delete from[a.kind]; doOf(s, a.line, anchor)[a.kind] = v; tidyDo(s.lines[a.line]); });
  S.sel.key = { line: a.line, anchor, kind: a.kind };
}
function setActionValue(a, value) { edit((s) => { const d = doOf(s, a.line, a.anchor); d[a.kind] = keepOwn(a.kind, d[a.kind], value); }); }
// A move's own settings survive a new target: a focus's style, a tap's real press, a lift's motion.
var OWN_KEYS = { lift: ['z', 'scale', 'tilt', 'turn', 'roll', 'delay', 'rise', 'hold'], focus: ['style'], tap: ['press'], move: ['x', 'y', 'z', 'turn', 'tilt', 'roll', 'scale', 'opacity', 'for', 'ease', 'delay', 'hold', 'back', 'stay'] };
function keepOwn(kind, old, nw) {
  const keys = OWN_KEYS[kind]; if (!keys || !old || Array.isArray(old) || typeof old !== 'object') return nw;
  const extra = {}; keys.forEach((k) => { if (old[k] != null && !(nw && typeof nw === 'object' && !Array.isArray(nw) && k in nw)) extra[k] = old[k]; });
  if (!Object.keys(extra).length) return nw;
  return Array.isArray(nw) ? (kind === 'lift' || kind === 'move' ? { box: nw, ...extra } : nw) : { ...nw, ...extra };
}
function setActionTarget(a, box) {
  const d = ((specLine(a.line) || {}).do || {})[a.anchor] || {};
  if (a.kind === 'type') { const v = d.type; setActionValue(a, { text: typeof v === 'string' ? v : (v && v.text) || '', into: box }); }
  else setActionValue(a, box);
  toast(box.length === 2 ? `Placed at ${(box[0] * 100).toFixed(1)}%, ${(box[1] * 100).toFixed(1)}%` : 'Box placed');
}
function addAction(line, anchor, kind) {
  const d = ((specLine(line) || {}).do || {})[anchor] || {};
  if (d[kind] !== undefined) { toast(`“${anchor}” already has a ${kind}`); return; }
  edit((s) => { doOf(s, line, anchor)[kind] = defaultFor(kind, null, anchor); });
  S.sel = { type: 'voice', i: line }; drawInspector();
  toast(`${KINDS[kind][0]} added on “${anchor}”: select it on the Actions track to place it`);
}
function deleteAction(i) {
  const a = S.plan.actions[i]; if (!a) return;
  edit((s) => { const l = s.lines[a.line]; if (l && l.do && l.do[a.anchor]) { delete l.do[a.anchor][a.kind]; tidyDo(l); } });
  S.sel = null; drawInspector(); toast('Action deleted (⌘Z undoes)');
}
// Where a band on the Look track comes from: a line's look, the end card's, or the reel's.
function lookTarget(i) {
  const b = (S.plan.looks || [])[i]; if (!b) return { reel: true };
  if (b.part === 'Intro' && b.s < .01) return { intro: true };
  const bands = S.plan.looks || [];
  if (S.spec.end && S.spec.end.look === b.look && i === bands.length - 1 && i > 0) return { end: true };
  const k = lines().findIndex((ln) => Math.abs(ln.s - b.s) < .06);
  if (k >= 0 && specLine(k) && specLine(k).look === b.look) return { line: k };
  if (k > 0) { const j = lines().findIndex((ln, n) => n <= k && specLine(n) && specLine(n).look === b.look); if (j >= 0) return { line: j }; }
  return { reel: true };
}
function targetName(tg) { return tg.intro ? 'the intro' : tg.end ? 'the end card' : tg.line != null ? `line ${tg.line + 1} onward` : 'the whole reel'; }
function applyLook(k) {
  let tg;
  if (S.sel && S.sel.type === 'look') tg = lookTarget(S.sel.i);
  else if (S.sel && (S.sel.type === 'voice' || S.sel.type === 'words')) tg = { line: S.sel.i };
  else { const bi = (S.plan.looks || []).indexOf(bandAt(now())); tg = bi >= 0 ? lookTarget(bi) : { reel: true }; }
  edit((s) => {
    if (tg.end) { s.end = s.end || {}; s.end.look = k; }
    else if (tg.intro) { s.chapters = s.chapters || {}; s.chapters.intro = { ...(s.chapters.intro || {}), look: k }; }
    else if (tg.line != null) s.lines[tg.line].look = k;
    else s.look = k;
  });
  toast(`${lookOf(k).n}: ${targetName(tg)}`);
}
function splitLook() {
  const li = lineAt(now()), cur = bandAt(now());
  edit((s) => { s.lines[li].look = cur.look || s.look || 'clean'; });
  S.sel = { type: 'voice', i: li }; drawInspector(); toast(`Line ${li + 1} starts a look: pick one in the library`); setTab('looks');
}
function wholeReelLook(i) {
  const b = S.plan.looks[i];
  edit((s) => { s.look = b.look; s.lines.forEach((l) => delete l.look); });
  toast(`${lookOf(b.look).n} for the whole reel (the end card keeps its own)`);
}
function setBorrow(key, v) { edit((s) => { s.borrow = s.borrow || {}; if (v) s.borrow[key] = v; else delete s.borrow[key]; if (!Object.keys(s.borrow).length) delete s.borrow; }); }
// Where a choice from the library goes: the lines of the selected scene, or
// the selected line; null for the whole reel.
function scope() {
  const sel = S.sel;
  if (sel && sel.type === 'scene') {
    const sc = S.plan.scenes[sel.i], ks = sc && sc.screen !== 'end' ? linesOfScene(sc) : [];
    if (ks.length) return { first: ks[0], last: ks[ks.length - 1], name: `scene ${sel.i + 1}` };
  }
  if (sel && (sel.type === 'voice' || sel.type === 'words')) return { first: sel.i, last: sel.i, name: `line ${sel.i + 1}` };
  return null;
}
function linesOfScene(sc) { return lines().map((ln, k) => [ln, k]).filter(([ln]) => ln.s >= sc.s - .05 && ln.s < sc.e - .05).map(([, k]) => k); }
// The line that is speaking as scene [sc] arrives: its look (and borrows)
// decide how the screen comes in.
function lineAtCut(sc) { let at = 0; lines().forEach((ln, k) => { const t = (ln.show && ln.show.s != null) ? ln.show.s : ln.s; if (t <= sc.s + .01) at = k; }); return at; }
// The borrow a line carries from the lines before it in its chapter: a
// line's `borrow` holds until the next line's, or the next chapter.
function lineBorrowAt(s, k) {
  for (let j = k; j >= 0; j--) { const l = s.lines[j] || {}; if (l.borrow) return { ...l.borrow }; if (j === 0 || l.chapter) return {}; }
  return {};
}
const sameBorrow = (a, b) => JSON.stringify(Object.keys(a).sort().map((k) => [k, a[k]])) === JSON.stringify(Object.keys(b).sort().map((k) => [k, b[k]]));
// borrow.<key> = v on lines first..last only: each gets its own borrow, the
// line after keeps what it had, and borrows that repeat what is carried are
// left out.
function setLinesBorrow(first, last, key, v) {
  edit((s) => {
    const n = s.lines.length, after = last + 1;
    const keep = after < n && !s.lines[after].borrow && !s.lines[after].chapter ? lineBorrowAt(s, after) : null;
    const was = []; for (let k = first; k <= last; k++) was.push(lineBorrowAt(s, k));
    was.forEach((b, x) => { if (v) b[key] = v; else delete b[key]; s.lines[first + x].borrow = b; });
    if (keep) s.lines[after].borrow = keep;
    for (let k = n - 1; k >= 0; k--) {
      const l = s.lines[k]; if (!l.borrow) continue;
      if (sameBorrow(l.borrow, k === 0 || l.chapter ? {} : lineBorrowAt(s, k - 1))) delete l.borrow;
    }
  });
}
// The look from line first to last only: the line after goes back to the
// look it showed before.
function setLinesLook(first, last, v) {
  const next = lines()[last + 1], back = next ? bandAt(((next.show && next.show.s != null) ? next.show.s : next.s) + .001) : null;
  edit((s) => {
    if (v) s.lines[first].look = v; else delete s.lines[first].look;
    for (let k = first + 1; k <= last; k++) delete s.lines[k].look;
    const a = s.lines[last + 1];
    if (a && !a.look && !a.chapter && back && back.look) a.look = back.look;
  });
}
// A borrow from the library: on the scope (scene or line) if one is
// selected, else for the whole reel.
function borrowHere(key, v) {
  const sc = scope();
  if (!sc) { setBorrow(key, v); return 'the whole reel'; }
  const at = key === 'transition' && S.sel.type === 'scene' ? lineAtCut(S.plan.scenes[S.sel.i]) : null;
  if (at != null) setLinesBorrow(at, at, key, v); else setLinesBorrow(sc.first, sc.last, key, v);
  return sc.name;
}
function borrowNow(key) { const sc = scope(); return sc ? lineBorrowAt(S.spec, key === 'transition' && S.sel.type === 'scene' ? lineAtCut(S.plan.scenes[S.sel.i]) : sc.first)[key] || '' : (S.spec.borrow || {})[key] || ''; }
function setReel(key, v) { edit((s) => { if (v === '' || v == null) delete s[key]; else s[key] = v; }); }
function setVoice(key, v) { edit((s) => { s.voice = s.voice || {}; if (v === '' || v == null) delete s.voice[key]; else s.voice[key] = v; }); }
function setFormatLook(f, v) { edit((s) => { s.formats = s.formats || {}; if (v) s.formats[f] = { ...(s.formats[f] || {}), look: v }; else if (s.formats[f]) { delete s.formats[f].look; if (!Object.keys(s.formats[f]).length) delete s.formats[f]; } if (!Object.keys(s.formats).length) delete s.formats; }); }
function setSceneScreen(i, id) {
  const sc = S.plan.scenes[i], old = sc.screen;
  edit((s) => {
    lines().forEach((ln, k) => { if (ln.s >= sc.s - .05 && ln.s < sc.e - .05 && s.lines[k].screen === old) s.lines[k].screen = id; });
    (S.plan.actions || []).forEach((a) => { if (a.kind === 'go' && a.screen === old && Math.abs(a.t - sc.s) < .5) { const d = doOf(s, a.line, a.anchor); d.go = id; } });
  });
  toast(`Scene ${i + 1}: ${screenLabel(id)}`);
}

/* ---------- Voicing ---------- */
async function startJob(kind, body) {
  if (FIX) { toast(`Fixture: ${kind === 'voice' ? 'voicing' : 'aligning'} runs in the studio`); return; }
  const r = await getJson('/api/n/' + kind, { method: 'POST', body: JSON.stringify({ reel: S.reel, ...body }) });
  const key = kind + (body.line != null ? ':' + body.line : '');
  if (r.status === 501) { S.jobs[key] = { state: 'failed', error: (r.body && r.body.error) || 'Not built yet', unimplemented: true }; drawInspector(); toast((r.body && r.body.error) || 'Not built yet'); return; }
  if (!r.ok) { toast((r.body && r.body.error) || 'It did not start'); return; }
  S.jobs[key] = { state: r.body.state, id: r.body.id, log: [] }; drawInspector();
  toast(kind === 'voice' ? (body.line != null ? `Voicing line ${body.line + 1} again` : 'Voicing the reel') : 'Aligning the recording');
  const poll = async () => {
    const j = await getJson('/api/n/job?id=' + encodeURIComponent(r.body.id));
    if (!j.ok) return;
    S.jobs[key] = j.body; if (S.sel == null || (S.sel.type === 'voice' && body.line === S.sel.i)) drawInspector();
    if (j.body.state === 'done') { toast(kind === 'voice' ? 'Voiced: the timeline follows the take' : 'Aligned: every word has its time'); await loadPlan(); drawTimeline(); S.ver++; drawPreviewState(); if (S.mode === 'render') wantFrame(); }
    else if (j.body.state === 'failed') toast(j.body.error || 'It failed');
    else setTimeout(poll, 900);
  };
  setTimeout(poll, 500);
}
function revoice(i) { const v = (S.spec && S.spec.voice) || {}; startJob('voice', { line: i, provider: v.provider, voice: v.voice, speed: v.speed }); }
function jobNote(key) {
  const j = S.jobs[key]; if (!j) return '';
  const tail = (j.log || []).slice(-6).join('\n');
  return `<div class="field"><div class="lab">${esc(key.startsWith('voice') ? 'Voicing' : 'Aligning')} <span>${esc(j.state)}</span></div>${j.error ? `<span class="note ${j.unimplemented ? 'warn' : 'bad'}">${esc(j.error)}</span>` : ''}${tail ? `<div class="logbox">${esc(tail)}</div>` : ''}</div>`;
}

/* ---------- The inspector ---------- */
const opt = (v, n, cur) => `<option value="${esc(v)}"${String(v) === String(cur ?? '') ? ' selected' : ''}>${esc(n)}</option>`;
const sel1 = (id, opts, cur, label) => `<div class="inp"><select id="${id}" aria-label="${esc(label || id)}">${opts.map(([v, n]) => opt(v, n, cur)).join('')}</select></div>`;
const optsRow = (id, opts, cur) => `<div class="opts" id="${id}">${opts.map(([v, n]) => `<button data-v="${esc(v)}" class="${String(v) === String(cur ?? '') ? 'on' : ''}">${esc(n)}</button>`).join('')}</div>`;
const rangeF = (id, lab, val, unit, min, max, step = 1) => `<div class="field"><label for="${id}">${lab} <span data-unit="${esc(unit)}">${val}${unit}</span></label><input class="rng" id="${id}" type="range" min="${min}" max="${max}" step="${step}" value="${val}"></div>`;
const textF = (id, lab, val, ph = '') => `<div class="field"><label for="${id}">${lab}</label><div class="inp"><input type="text" id="${id}" value="${esc(val ?? '')}" placeholder="${esc(ph)}"></div></div>`;
const lookOpts = (blank) => [['', blank], ...LOOKS.map((l) => [l.k, l.n])];
const screenOpts = (withEnd) => {
  const ids = new Map(); ((S.catalogue && S.catalogue.screens) || []).forEach((s) => ids.set(s.id, s.label || s.id));
  scenesList().forEach((s) => { if (s.screen !== 'end' && !ids.has(s.screen)) ids.set(s.screen, s.label || s.screen); });
  return [...ids.entries()].concat(withEnd ? [['end', 'End card']] : []);
};
function hdr(color, title, sub) { $('#inspH').innerHTML = `<span class="sw2" style="background:${color}"></span><h2>${esc(title)}</h2><small>${esc(sub || '')}</small>`; }
const on = (id, ev, fn) => { const el = document.getElementById(id); if (el) el.addEventListener(ev, fn); };
const onOpts = (id, fn) => { const el = document.getElementById(id); if (el) el.addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) fn(b.dataset.v); }); };
function drawInspector() {
  const b = $('#inspBody');
  if (!S.spec) { hdr('var(--accent)', 'Reel', ''); b.innerHTML = '<p class="note" style="margin-top:12px">Open or start a narrated reel to edit it.</p>'; return; }
  if (!S.sel) return S.parts ? partsInspector(b) : reelInspector(b);
  const { type, i } = S.sel;
  if (type === 'voice') return lineInspector(b, i);
  if (type === 'words') return wordsInspector(b, i);
  if (type === 'act') return actionInspector(b, i);
  if (type === 'scene') return sceneInspector(b, i);
  if (type === 'look') return lookInspector(b, i);
  if (type === 'music') return musicInspector(b);
  if (type === 'sfx') return sfxInspector(b, i);
  if (type === 'intro') return introInspector(b);
  if (type === 'parts') return partsInspector(b);
  if (type === 'mark') return /^media\.\d+$/.test(S.sel.id) ? mediaInspector(b, +S.sel.id.split('.')[1]) : markInspector(b, S.sel.id);
  if (type === 'media') return mediaInspector(b, i);
}
function reelInspector(b) {
  reelInspectorBase(b);
  // A gradient of the reel's own is drawn as it is: the moving pattern is for the look's.
  b.insertAdjacentHTML('beforeend', backgroundField() + (groundGet() ? '' : groundFields()));
  wireBackground(b);
  wireGround();
}
function reelInspectorBase(b) {
  const s = S.spec, v = s.voice || {}, tk = S.take, tm = (S.plan && S.plan.timing) || {};
  hdr('var(--accent)', 'Reel', S.reel);
  const prov = v.provider || (v.audio ? 'file' : 'kokoro'), P = PROVIDERS.find((x) => x.p === prov) || PROVIDERS[0];
  b.innerHTML = `${drNotes(null)}<div class="field"><div class="lab">Arc</div>${sel1('arcS', ARCS, s.arc || 'walkthrough', 'Arc')}</div>
    <div class="field"><div class="lab">Timing <span>${esc(tm.source || '')}</span></div>${optsRow('timingO', TIMINGS, s.timing || 'voice')}</div>
    <div class="two"><div class="field"><div class="lab">Length${s.timing === 'read' ? ` <span>${s.length ? 'fitted' : 'by its pace'}</span>` : ''}</div>${s.timing === 'read' ? `<div class="inp mono"><input type="number" id="lenI" min="5" max="600" step="0.5" value="${s.length || L().toFixed(1)}" aria-label="Length in seconds"><em>s</em></div>` : `<div class="inp mono">${L().toFixed(1)} s</div>`}</div><div class="field"><div class="lab">Lines</div><div class="inp mono">${(s.lines || []).length}</div></div></div>
    ${s.timing === 'read' ? `<div class="field"><span class="note">${s.length ? `Fitted to ${s.length} s: the words read at ${S.plan && S.plan.fit ? S.plan.fit.pace : '…'} wpm, whatever you change. Now ${L().toFixed(1)} s.` : 'Type a length to fit the reel to it: the reading pace follows. The intro and end card are in it.'}</span>${s.length ? '<button class="btn2 sm" id="lenOffB">Let the pace set it</button>' : ''}</div>` : ''}
    <div class="field"><div class="lab">Voice</div>${sel1('provS', PROVIDERS.map((x) => [x.p, x.n + (x.warn ? ' · drafts only' : '')]), prov, 'Voice provider')}
      <div class="inp"><input type="text" id="voiceI" list="voiceL" value="${esc(v.voice || '')}" placeholder="${esc(P.voices[0] || 'voice id')}" aria-label="Voice"><datalist id="voiceL">${P.voices.map((x) => `<option value="${esc(x)}">`).join('')}</datalist><em>voice</em></div>
      ${prov === 'file' || s.timing === 'audio' ? `<div class="inp"><input type="text" id="audioI" value="${esc(v.audio || '')}" placeholder="app_reels/voice/recording.wav" aria-label="Recording"><em>file</em></div>` : ''}
      <span class="note${P.warn ? ' warn' : ''}">${esc(P.d)}</span></div>
    ${s.timing === 'read' && s.length ? '' : rangeF('paceR', 'Pace', v.pace || 150, ' wpm', s.timing === 'read' ? 60 : 100, s.timing === 'read' ? 400 : 210, 5)}
    ${rangeF('speedR', 'Speed', v.speed || 1, '×', .7, 1.4, .05)}
    ${textF('toneI', 'Tone', v.tone, 'warm, unhurried')}
    <div class="field"><div class="lab">Take <span>${tk ? esc(tk.source || 'take') : 'none yet'}</span></div>
      ${tk && tk.stale ? '<span class="note warn">The words changed since this take: the plan uses estimated times until it is voiced again.</span>' : ''}
      ${tm.matched != null ? `<span class="note">Heard ${tm.matched} of ${tm.total} words.</span>` : ''}
      <div class="two"><button class="btn2 pri" id="voiceAllB">${tk ? 'Voice it again' : 'Voice the reel'}</button><button class="btn2" id="alignB">Align a recording</button></div>
      <button class="btn2" id="scriptB">Write the voice script</button></div>
    ${jobNote('voice')}${jobNote('align')}
    <div class="field"><div class="lab">Look</div>${sel1('lookS', lookOpts('Default'), s.look || '', 'Look')}<span class="note">Lines can change look from where they start; pick a band on the Look track.</span></div>
    <div class="field"><div class="lab">A look per format</div>${FORMATS.map((f) => `<div class="inp"><em style="width:34px">${FMT_NAME[f]}</em><select data-f="${f}" class="fmtLook" aria-label="Look for ${FMT_NAME[f]}">${lookOpts('Same as the reel').map(([k, n]) => opt(k, n, ((s.formats || {})[f] || {}).look || '')).join('')}</select></div>`).join('')}</div>
    <div class="field"><div class="lab">Format</div>${optsRow('formatO', FORMATS.map((f) => [f, FMT_NAME[f]]), s.format || 'wide')}</div>
    <div class="field"><div class="lab">Sound</div>${optsRow('soundO', SOUNDS, s.sound || 'all')}</div>`;
  on('arcS', 'change', (e) => setReel('arc', e.target.value));
  onOpts('timingO', (x) => setReel('timing', x));
  // A voice belongs to its provider: switching drops it (and the model), so
  // the new provider's default reads until one is chosen.
  on('provS', 'change', (e) => edit((s) => { s.voice = s.voice || {}; s.voice.provider = e.target.value; delete s.voice.voice; delete s.voice.model; }));
  on('voiceI', 'change', (e) => setVoice('voice', e.target.value.trim()));
  on('audioI', 'change', (e) => setVoice('audio', e.target.value.trim()));
  on('toneI', 'change', (e) => setVoice('tone', e.target.value.trim()));
  rangeLive('paceR', (x) => setVoice('pace', +x));
  on('lenI', 'change', (e) => { const v = Math.round(+e.target.value * 10) / 10; if (v >= 5) { setReel('length', v); toast(`Fitting the reel to ${v} s`); } });
  on('lenOffB', 'click', () => setReel('length', null));
  rangeLive('speedR', (x) => setVoice('speed', +x === 1 ? null : +x));
  on('voiceAllB', 'click', () => startJob('voice', { provider: (S.spec.voice || {}).provider, voice: (S.spec.voice || {}).voice, speed: (S.spec.voice || {}).speed }));
  on('alignB', 'click', () => { const a = prompt('The recording to time, relative to the app (empty: the take already there):', (S.spec.voice || {}).audio || ''); if (a !== null) startJob('align', a.trim() ? { audio: a.trim() } : {}); });
  on('scriptB', 'click', writeScript);
  on('lookS', 'change', (e) => setReel('look', e.target.value));
  $$('.fmtLook', b).forEach((el) => el.addEventListener('change', () => setFormatLook(el.dataset.f, el.value)));
  onOpts('formatO', (x) => { setReel('format', x); setFormat(x); });
  onOpts('soundO', (x) => { setReel('sound', x === 'all' ? null : x); drawTimeline(); });
}
// Sliders: every range in a field becomes a slider row (label, dots, value), the range kept as the
// source of truth so its own listeners still hear 'input' while dragging and 'change' on release.
// Drag anywhere to move it (Shift for fine steps), arrows to step, double-click to type a value. A
// range with data-unset shows that text until it is moved; one with data-text hands typed text to
// a 'scrubtext' event (a list of keyframes, or empty to clear it).
function scrubify(root) {
  $$('.field > input.rng', root).forEach((inp) => {
    const field = inp.parentElement; if (field.classList.contains('scrubbed')) return;
    const lab = field.querySelector(':scope > label'), unitEl = lab && lab.querySelector('span[data-unit]');
    const name = lab ? [...lab.childNodes].filter((n) => n.nodeType === 3).map((n) => n.textContent).join('').trim() : inp.id;
    const unit = unitEl ? unitEl.dataset.unit : (inp.dataset.unit || '');
    const min = +inp.min, max = +inp.max, step = +inp.step || 1, dec = ((String(inp.step).split('.')[1]) || '').length;
    const zero = min < 0 && max > 0 ? 0 : min;
    const box = document.createElement('div');
    box.className = 'scrub'; box.tabIndex = 0; box.setAttribute('role', 'slider'); box.setAttribute('aria-label', name);
    box.innerHTML = `<div class="sfill"></div>${min < 0 && max > 0 ? '<i class="szero"></i>' : ''}<i class="sgrip"></i><span class="slab"></span><span class="sdots"></span><span class="sval"></span>`;
    box.querySelector('.slab').textContent = name;
    field.classList.add('scrubbed'); field.insertBefore(box, inp);
    let unset = inp.dataset.unset != null;
    const pct = (v) => (v - min) / (max - min) * 100;
    const show = () => {
      const v = +inp.value, a = pct(Math.min(v, zero)), b = pct(Math.max(v, zero));
      const f = box.querySelector('.sfill'); f.style.left = a + '%'; f.style.width = (b - a) + '%';
      box.querySelector('.sgrip').style.left = `calc(${pct(v)}% + ${v > zero || zero === min ? 0 : 18}px)`;
      const z = box.querySelector('.szero'); if (z) z.style.left = pct(zero) + '%';
      box.classList.toggle('unset', unset);
      box.querySelector('.sval').textContent = unset ? inp.dataset.unset : (inp.dataset.list ? inp.dataset.list.replace(/[^,]+$/, '') + ' ' : '') + v.toFixed(dec) + unit;
      box.setAttribute('aria-valuenow', v);
    };
    const set = (v, fire) => {
      v = Math.round(clamp(v, min, max) / step) * step; v = +v.toFixed(Math.max(dec, 0));
      if (+inp.value === v && !unset) return;
      unset = false; inp.value = v; show();
      inp.dispatchEvent(new Event('input', { bubbles: true }));
      if (fire) inp.dispatchEvent(new Event('change', { bubbles: true }));
    };
    box.addEventListener('pointerdown', (e) => {
      if (e.button !== 0 || e.target.closest('.sedit')) return;
      e.preventDefault(); box.focus(); box.setPointerCapture(e.pointerId);
      const x0 = e.clientX, v0 = +inp.value, w = box.clientWidth; let moved = false;
      const mv = (ev) => {
        const dx = ev.clientX - x0; if (!moved && Math.abs(dx) < 3) return;
        moved = true; box.classList.add('drag');
        set(v0 + dx / w * (max - min) * (ev.shiftKey ? .2 : 1), false);
      };
      const up = () => {
        box.removeEventListener('pointermove', mv); box.removeEventListener('pointerup', up); box.classList.remove('drag');
        if (moved) inp.dispatchEvent(new Event('change', { bubbles: true }));
      };
      box.addEventListener('pointermove', mv); box.addEventListener('pointerup', up);
    });
    box.addEventListener('keydown', (e) => {
      const k = { ArrowRight: 1, ArrowUp: 1, ArrowLeft: -1, ArrowDown: -1 }[e.key];
      if (k) { e.preventDefault(); set(+inp.value + k * step * (e.shiftKey ? 10 : 1), true); }
      if (e.key === 'Enter') { e.preventDefault(); edit1(); }
    });
    const edit1 = () => {
      const val = box.querySelector('.sval'); if (box.querySelector('.sedit')) return;
      const ed = document.createElement('input'); ed.className = 'sedit';
      ed.value = unset ? '' : (inp.dataset.list || inp.value); ed.placeholder = inp.dataset.unset || '';
      val.replaceWith(ed); ed.focus(); ed.select();
      let done = false;
      const end = (keep) => {
        if (done) return; done = true; ed.replaceWith(val);
        if (!keep) return show();
        const t = ed.value.trim();
        if (inp.dataset.text != null) { inp.dispatchEvent(new CustomEvent('scrubtext', { detail: t, bubbles: true })); return; }
        if (t === '' || !isFinite(+t)) return show();
        set(+t, true);
      };
      ed.addEventListener('keydown', (e) => { if (e.key === 'Enter') end(true); if (e.key === 'Escape') end(false); e.stopPropagation(); });
      ed.addEventListener('blur', () => end(true));
    };
    box.addEventListener('dblclick', edit1);
    show();
  });
}
new MutationObserver(() => scrubify(document)).observe(document.body, { childList: true, subtree: true });
function rangeLive(id, commit) {
  const el = document.getElementById(id); if (!el) return;
  el.addEventListener('input', () => { const s = el.parentElement.querySelector('label span'); if (s) s.textContent = el.value + s.dataset.unit; });
  el.addEventListener('change', () => commit(el.value));
}
function lineInspector(b, i) {
  const ln = lines()[i] || { s: 0, e: 0 }, sl = specLine(i);
  if (!sl) { S.sel = null; return drawInspector(); }
  hdr('var(--c-voice)', `Line ${i + 1}`, `${tc(ln.s)}–${tc(ln.e)} · ${(ln.e - ln.s).toFixed(1)} s`);
  const anchors = anchorsOf(sl.say), acts = S.plan.actions || [];
  b.innerHTML = `<div class="field"><label for="sayT">What it says</label><textarea class="textarea" id="sayT" spellcheck="true">${esc(sl.say)}</textarea><div class="marked">${marked(sl.say)}</div><span class="note">Words in [brackets] are anchors: actions fire on them, ${Math.round(80)} ms before the word.</span></div>
    ${drNotes(i)}
    <div class="field"><div class="lab">Anchors <span>${anchors.length}</span></div>${anchors.length ? anchors.map((a) => {
      const mine = acts.map((x, k) => [x, k]).filter(([x]) => x.line === i && x.anchor === a);
      return `<div class="anc-row"><b title="${esc(a)}">${esc(a)}</b><span class="acts">${mine.map(([x, k]) => `<button class="pill" data-act="${k}">${esc(x.kind === 'go' ? 'go ' + x.screen : x.kind)}</button>`).join('')}<select class="addAct" data-anchor="${esc(a)}" aria-label="Add an action on ${esc(a)}"><option value="">＋</option>${Object.entries(KINDS).map(([k, [n]]) => `<option value="${k}">${n}</option>`).join('')}</select></span></div>`;
    }).join('') : '<span class="note">None yet: put [brackets] round the words an action should land on.</span>'}</div>
    <div class="field"><div class="lab">Screen</div>${sel1('scrS', screenOpts(true), sl.screen, 'Screen')}</div>
    ${rangeF('holdR', 'Pause after', sl.hold || 0, ' s', 0, 8, .1)}
    ${textF('chapI', 'Chapter', sl.chapter, 'starts a step: “Check it”')}
    <div class="field"><div class="lab">Look from this line</div>${sel1('lnLookS', lookOpts('Keep the look before'), sl.look || '', 'Look')}</div>
    <div class="field"><div class="lab">Voice</div><button class="btn2 pri" id="revB">Re-voice this line</button><span class="note">With ${esc(((S.spec.voice || {}).provider) || 'kokoro')}${(S.spec.voice || {}).voice ? ' · ' + esc(S.spec.voice.voice) : ''}; the rest of the take is kept.</span></div>
    ${jobNote('voice:' + i)}
    <div class="field"><div class="lab">Line</div><div class="two"><button class="btn2" id="addAfterB">Add a line after</button><button class="btn2 danger" id="delLineB" ${lines().length > 1 ? '' : 'disabled'}>Delete line</button></div><div class="two"><button class="btn2" id="upB" ${i ? '' : 'disabled'}>Move up</button><button class="btn2" id="downB" ${i < (S.spec.lines.length - 1) ? '' : 'disabled'}>Move down</button></div></div>`;
  on('sayT', 'change', (e) => setSay(i, e.target.value));
  on('sayT', 'input', (e) => { $('.marked', b).innerHTML = marked(e.target.value); });
  $$('[data-act]', b).forEach((el) => el.addEventListener('click', () => select('act', +el.dataset.act)));
  $$('.addAct', b).forEach((el) => el.addEventListener('change', () => { if (el.value) addAction(i, el.dataset.anchor, el.value); }));
  on('scrS', 'change', (e) => setLine(i, 'screen', e.target.value));
  rangeLive('holdR', (x) => setLine(i, 'hold', +x || null));
  on('chapI', 'change', (e) => setLine(i, 'chapter', e.target.value.trim()));
  on('lnLookS', 'change', (e) => setLine(i, 'look', e.target.value));
  on('revB', 'click', () => revoice(i));
  on('addAfterB', 'click', () => addLine(i));
  on('delLineB', 'click', () => deleteLine(i));
  on('upB', 'click', () => moveLine(i, -1));
  on('downB', 'click', () => moveLine(i, 1));
}
function wordsInspector(b, i) {
  wordsInspectorBase(b, i);
  b.insertAdjacentHTML('beforeend', `<div class="sec-t">Spoken words · whole reel, ${esc(S.format)}</div>${spokenFields()}`);
  wireSpoken();
}
function wordsInspectorBase(b, i) {
  const ln = lines()[i] || {}, sl = specLine(i) || {}, bo = S.spec.borrow || {}, lb = lineBorrowAt(S.spec, i);
  hdr('var(--c-words)', 'Words', `line ${i + 1}`);
  b.innerHTML = `<div class="field"><div class="lab">Line ${i + 1}</div><div class="marked">${marked(sl.say)}</div><button class="btn2" id="editLineB">Edit the line</button></div>
    <div class="field"><div class="lab">Text style <span>this line</span></div>${optsRow('revealO', REVEALS, lb.reveal || '')}<span class="note">How the words arrive and sit is the look's; this borrows another look's for this line (<b>lines[${i}].borrow.reveal</b>, and <b>captions</b>)${bo.reveal ? `; the whole reel borrows ${esc(lookOf(bo.reveal).n)}'s` : ''}.</span></div>
    <div class="field"><div class="lab">Type <span>this line</span></div>${sel1('typeS', TYPES, lb.type || '', 'Type')}</div>
    ${textF('chapI', 'Step label (chapter)', sl.chapter, 'none')}
    <div class="field"><div class="lab">Words <span>${(ln.words || []).length}</span></div><span class="note">${(ln.words || []).slice(0, 40).map((w) => `${w.anchor ? '<b>' : ''}${esc(w.w)}${w.anchor ? '</b>' : ''} <span class="mono" style="opacity:.6">${w.s.toFixed(2)}</span>`).join(' · ')}</span></div>`;
  on('editLineB', 'click', () => select('voice', i, { seek: false }));
  onOpts('revealO', (x) => { setLinesBorrow(i, i, 'reveal', x); setLinesBorrow(i, i, 'captions', x); });
  on('typeS', 'change', (e) => setLinesBorrow(i, i, 'type', e.target.value));
  on('chapI', 'change', (e) => setLine(i, 'chapter', e.target.value.trim()));
}
function actionInspector(b, i) {
  actionInspectorBase(b, i);
  const a = (S.plan.actions || [])[i];
  if (a && a.kind === 'lift' && S.sel && S.sel.type === 'act') { b.insertAdjacentHTML('beforeend', liftFields(a)); wireLift(a); }
  if (a && isMotion(a.kind) && S.sel && S.sel.type === 'act') { $('#delActB').closest('.field').insertAdjacentHTML('beforebegin', motionFields(a)); wireMotion(a); }
}
// A motion action's values (one, or a list it passes through) and its timing.
function motionFields(a) {
  const own = (((specLine(a.line) || {}).do || {})[a.anchor] || {})[a.kind] || {};
  const val = (v) => (v == null ? '' : Array.isArray(v) ? v.join(', ') : String(v));
  return `<div class="sec-t">What it changes <span style="opacity:.6">· from where it is</span></div>` +
    MOTION[a.kind].map(([k, n, u, rest]) => {
      const [lo, hi, st] = MOTION_RANGE[a.kind][k], v = own[k], last = Array.isArray(v) ? v[v.length - 1] : v;
      return `<div class="field"><label for="mv-${k}">${n} <span data-unit="${u === '%' ? '%' : u}"></span></label><input class="rng mvR" id="mv-${k}" data-k="${k}" data-text type="range" min="${Math.min(lo, last ?? rest)}" max="${Math.max(hi, last ?? rest)}" step="${st}" value="${last ?? rest}"${v == null ? ` data-unset="${rest}${u === '%' ? '%' : u} · at rest"` : ''}${Array.isArray(v) ? ` data-list="${esc(v.join(', '))}"` : ''}></div>`;
    }).join('') +
    `<span class="note">Drag a row to set where it goes (Shift for fine steps). Double-click to type: a list (<span class="mono">0, 120, 80</span>) is every keyframe it passes through, the first where it starts; empty puts it back at rest. ${a.kind === 'camera' ? 'On top of the look’s own camera.' : a.kind === 'lens' ? 'Depth in the screen’s points: a part moved to z 120 is sharp at 120.' : 'In the screen’s points, from where the part sits.'}</span>
    <div class="sec-t">Timing</div>
    <div class="field"><div class="lab">Ease</div>${optsRow('mvEase', EASES, own.ease || 'cinematic')}<span class="note">Cinematic sets off and stops without a jolt.</span></div>
    ${timeF('for', 'Takes', own.for, 1, '1 s', .1, 5)}
    ${timeF('delay', 'Starts after its word', own.delay, 0, '0 s', 0, 5)}
    <div class="field"><label class="toggle${own.stay ? ' on' : ''}" id="mvStay"><span class="sw"></span>Stays there (until another move takes over)</label></div>
    ${own.stay ? '' : timeF('hold', 'Holds once there', own.hold, a.e != null ? Math.max(0, a.e - a.t - (+a.for || 1)) : 1, "to its line's end", 0, 10) + timeF('back', 'Goes back over', own.back, +a.back || 1, 'as long as it took', .1, 5)}`;
}
// The range each motion value's slider covers (a value beyond it widens it): min, max, step.
const MOTION_RANGE = {
  camera: { zoom: [.5, 2, .01], turn: [-45, 45, 1], tilt: [-45, 45, 1], roll: [-30, 30, 1], x: [-50, 50, 1], y: [-50, 50, 1] },
  lens: { focus: [0, 300, 5], aperture: [0, 10, .1], blur: [0, 20, .1] },
  move: { z: [-200, 400, 5], x: [-300, 300, 5], y: [-600, 600, 5], turn: [-60, 60, 1], tilt: [-60, 60, 1], roll: [-60, 60, 1], scale: [.3, 2.5, .01], opacity: [0, 1, .01] },
};
// A timing slider: seconds, showing what it does when unset.
function timeF(k, n, own, shown, unset, lo, hi) {
  const v = own != null ? +own : shown;
  return `<div class="field"><label for="mv-${k}">${n} <span data-unit=" s"></span></label><input class="rng mvT" id="mv-${k}" data-k="${k}" data-text type="range" min="${Math.min(lo, v)}" max="${Math.max(hi, v)}" step=".05" value="${v}"${own == null ? ` data-unset="${esc(unset)}"` : ''}></div>`;
}
function setMotion(a, key, v) {
  edit((s) => {
    const o = actOpts(s, a);
    if (v == null || v === '' || (Array.isArray(v) && !v.length)) delete o[key]; else o[key] = v;
  });
  S.pendingAct = { line: a.line, anchor: a.anchor, kind: a.kind };
}
function wireMotion(a) {
  const nums = (t) => String(t).split(/[,\s]+/).filter(Boolean).map(Number);
  $$('.mvR').forEach((el) => {
    // Dragged: a list keeps its keyframes, the last one moving.
    el.addEventListener('change', () => {
      const list = el.dataset.list ? nums(el.dataset.list) : null;
      setMotion(a, el.dataset.k, list && list.length > 1 ? [...list.slice(0, -1), +el.value] : +el.value);
    });
    el.addEventListener('scrubtext', (e) => {
      const vs = nums(e.detail);
      if (vs.some((v) => !isFinite(v))) { toast('Write a number, or numbers with commas'); return; }
      setMotion(a, el.dataset.k, !vs.length ? null : vs.length === 1 ? vs[0] : vs);
    });
  });
  $$('.mvT').forEach((el) => {
    el.addEventListener('change', () => setMotion(a, el.dataset.k, +el.value));
    el.addEventListener('scrubtext', (e) => {
      const t = e.detail; if (t !== '' && !(isFinite(+t) && +t >= 0)) { toast('Seconds: a number from 0'); return; }
      setMotion(a, el.dataset.k, t === '' ? null : +t);
    });
  });
  onOpts('mvEase', (v) => setMotion(a, 'ease', v === 'cinematic' ? null : v));
  on('mvStay', 'click', () => setMotion(a, 'stay', a.stay ? null : true));
}
// A lift's own motion over the look's, as Classic's part inspector set it.
var LIFT_FIELDS = [['z', 'Height', 0, 400, 5, 150, ''], ['scale', 'Size', .6, 2, .02, 1.1, '×'], ['tilt', 'Tilt', -45, 45, 1, 0, '°'], ['turn', 'Turn', -45, 45, 1, 0, '°'], ['roll', 'Roll', -45, 45, 1, 0, '°'], ['delay', 'Starts after its word', 0, 3, .05, 0, ' s'], ['rise', 'Rises over', .1, 2, .05, .45, ' s'], ['hold', 'Stays up', .3, 8, .1, 2, ' s']];
function liftFields(a) {
  const own = LIFT_FIELDS.some(([k]) => a[k] != null);
  return `<div class="sec-t">Its motion and timing <span style="opacity:.6">· ${own ? 'its own' : "the look's"}</span></div>` + LIFT_FIELDS.map(([k, n, lo, hi, st, d, u]) => `<div class="field"><label for="lf-${k}">${n} <span data-unit="${u}">${a[k] != null ? a[k] + u : "the look's"}</span></label><input class="rng" id="lf-${k}" type="range" min="${lo}" max="${hi}" step="${st}" value="${a[k] != null ? a[k] : d}"></div>`).join('') +
    `<div class="field"><button class="btn2 sm" id="lfReset"${own ? '' : ' disabled'}>Use the look's motion</button><span class="note">How high it rises (the screen's units), its size and angles while it is up, and when: after its word, how long it takes to rise, how long it stays up. The look's where not set; the Actions track shows its time.</span></div>`;
}
function setLiftMotion(a, key, v) {
  edit((s) => {
    const d = doOf(s, a.line, a.anchor), old = d.lift;
    const o = Array.isArray(old) ? { box: old } : { ...(old || {}) };
    if (key === '*') LIFT_FIELDS.forEach(([k]) => delete o[k]); else if (v == null) delete o[key]; else o[key] = v;
    d.lift = !LIFT_FIELDS.some(([k]) => o[k] != null) && o.box && Object.keys(o).length === 1 ? o.box : o;
  });
}
function wireLift(a) {
  LIFT_FIELDS.forEach(([k]) => rangeLive(`lf-${k}`, (v) => setLiftMotion(a, k, +v)));
  on('lfReset', 'click', () => setLiftMotion(a, '*'));
}
function actionInspectorBase(b, i) {
  const a = (S.plan.actions || [])[i]; if (!a) { S.sel = null; return drawInspector(); }
  const sl = specLine(a.line) || {}, scr = (scenesList()[sceneIndexAt(a.t + .01)] || {}).screen;
  hdr('var(--c-act)', a.kind === 'go' ? `Go to ${screenLabel(a.screen)}` : KINDS[a.kind] ? KINDS[a.kind][0] : a.kind, `on “${a.anchor.length > 22 ? a.anchor.slice(0, 20) + '…' : a.anchor}” · ${a.t.toFixed(2)} s`);
  const target = a.kind === 'type' ? a.into : a.box, part = a.kind === 'type' && !a.into ? a.part : a.part;
  const parts = ((screenOf(scr) || {}).parts || []).map((p, k) => [k, `${p.name}${p.text ? ' · ' + String(p.text).slice(0, 28) : ''}`]);
  const curParts = (screenOf(scr) || {}).parts || [];
  const curPart = part ? (() => { const m = curParts.map((p, k) => [p, k]).filter(([p]) => partIs(p, part)); const hit = m.find(([p]) => (partKey(p).nth || 0) === (part.nth || 0)) || m[0]; return hit ? hit[1] : -1; })() : -1;
  // A box or a point on a part the catalogue names: offer the part.
  const under = target ? partUnder(scr, target) : null;
  const cues = (S.plan.studio || {}).cues, cueKnown = Array.isArray(cues);
  const boxIn = (vals) => `<div class="${vals.length === 2 ? 'two' : 'four'}">${vals.map((v, k) => `<div class="inp mono"><input type="text" class="boxI" data-k="${k}" value="${(v * 100).toFixed(1)}" aria-label="${['x', 'y', 'w', 'h'][k] || ''}"><em>${vals.length === 2 ? ['x', 'y'][k] : ['l', 't', 'w', 'h'][k]}%</em></div>`).join('')}</div>`;
  const where = ['tap', 'focus', 'lift', 'type', 'move'].includes(a.kind) ? `<div class="field"><div class="lab">${a.kind === 'type' ? 'Into' : 'Where'} <span>${target ? (target.length === 2 ? 'a point' : 'a box') : part ? 'a part' : 'not set'}</span></div>
      ${target ? boxIn(target) : ''}
      ${parts.length ? `<div class="inp"><select id="partS" aria-label="Part"><option value="">${target ? 'A place on the screen' : 'Choose a part'}</option>${parts.map(([k, n]) => opt(k, n, curPart)).join('')}</select><em>part</em></div>` : part ? `<div class="inp">${esc(part.type)}${part.text ? ' · ' + esc(part.text) : ''}</div>` : ''}
      <span class="note">${S.mode === 'sketch' ? 'Press on the phone in the preview to place it' + (a.kind === 'tap' ? '.' : '; drag to draw the box (on a part, the part is used).') : 'Switch the preview to Sketch to place it by hand.'} Fractions of the screen.</span></div>
      ${under ? `<div class="field suggest"><div class="lab">A part sits here</div><button class="btn2 sm" id="usePartB">Use ${esc(partLabel(under))}</button><span class="note">A part fits what it names and follows the app’s layout; a ${target.length === 2 ? 'point' : 'box'} stays where it was measured.${a.kind === 'type' ? ' Typing into a part types into the real field.' : ''}</span></div>` : ''}` : '';
  b.innerHTML = `<div class="field"><div class="lab">Action</div>${optsRow('kindOpts', Object.entries(KINDS).map(([k, [n]]) => [k, n]), a.kind)}<span class="note">${esc((KINDS[a.kind] || ['', ''])[1])}</span></div>
    <div class="field"><div class="lab">Anchor word</div>${sel1('ancS', anchorsOf(sl.say).map((x) => [x, x]), a.anchor, 'Anchor')}<span class="note">It moves with this word whenever the voice changes; it fires 80 ms before it.</span></div>
    ${where}
    ${a.kind === 'tap' && part ? `<div class="field"><label class="toggle${a.press ? ' on' : ''}" id="pressT"><span class="sw"></span>The app really receives the tap</label></div>` : ''}
    ${a.kind === 'type' ? textF('typeI', 'What appears', a.text, 'R760') : ''}
    ${a.kind === 'hear' ? `${textF('hearI', 'What the app hears', a.text, '842 at Fynbos Market')}
      <div class="field"><label for="cueI">Cue</label><div class="inp"><input type="text" id="cueI" list="cueL" value="${esc(a.cue || 'speech')}" placeholder="speech"><datalist id="cueL">${(cueKnown ? cues : ['speech']).map((c) => `<option value="${esc(c)}">`).join('')}</datalist><em>host</em></div>
      ${cueKnown && !cues.includes(a.cue || 'speech') ? `<p class="note warn">${cues.length ? `The host offers ${cues.map((c) => '“' + esc(c) + '”').join(', ')}, not “${esc(a.cue || 'speech')}”.` : 'The host offers no cues: add one to <span class="mono">ReelHost(cues: …)</span> in app_reels/host.dart, or type the words instead.'}</p>` : ''}
      <span class="note">Written as the phone’s recogniser writes it (“842”, not “eight forty-two”), in the order the app reads it. The app hears each word 0.45 s after it is said and its own code makes what follows; the sketch marks what it hears in a dashed strip.</span></div>` : ''}
    ${a.kind === 'go' ? `<div class="field"><div class="lab">Next screen</div>${sel1('goS', screenOpts(true), a.screen, 'Next screen')}<span class="note">After a tap on the same word it arrives 0.34 s later.</span></div>` : ''}
    ${a.kind === 'scroll' ? textF('toI', 'Scroll to (logical pixels)', a.to ?? 240) : ''}
    ${a.kind === 'diagram' ? `<div class="field"><div class="lab">Form</div>${optsRow('dFormO', DIAGRAMS, a.form)}</div>
      <div class="field"><label for="dSetT">Settings</label><textarea class="textarea mono" id="dSetT" spellcheck="false" style="min-height:140px">${esc(JSON.stringify(((((specLine(a.line) || {}).do || {})[a.anchor] || {}).diagram || {})[a.form] ?? {}, null, 2))}</textarea>
      <span class="note">Pieces: <b>"home/PaymentRow"</b> (every match on a screen), <b>{"part": "home/PaymentRow", "nth": 2}</b>, <b>{"screen": "check"}</b> (the whole screen) or words for a chip. Add <b>"label"</b> under a piece, <b>"amount"</b> to a total's row. Every form takes <b>"hold"</b> (seconds).</span></div>` : ''}
    <div class="field"><button class="btn2 danger" id="delActB">Delete action</button></div>`;
  onOpts('kindOpts', (k) => setActionKind(a, k));
  on('ancS', 'change', (e) => setActionAnchor(a, e.target.value));
  $$('.boxI', b).forEach((el) => el.addEventListener('change', () => {
    const vals = $$('.boxI', b).map((x) => r3(clamp((parseFloat(x.value) || 0) / 100)));
    setActionTarget(a, vals);
  }));
  on('partS', 'change', (e) => {
    const p = ((screenOf(scr) || {}).parts || [])[+e.target.value]; if (!p) return;
    const k = partKey(p);
    if (a.kind === 'type') setActionValue(a, { text: a.text || '', into: k });
    else setActionValue(a, a.press ? { ...k, press: true } : k);
  });
  on('usePartB', 'click', () => {
    const k = partKey(under);
    if (a.kind === 'type') setActionValue(a, { text: a.text || '', into: k });
    else setActionValue(a, k);
    toast(`On ${partLabel(under)} now`);
  });
  on('hearI', 'change', (e) => setActionValue(a, hearValue(e.target.value, $('#cueI').value.trim())));
  on('cueI', 'change', (e) => setActionValue(a, hearValue($('#hearI').value, e.target.value.trim())));
  on('pressT', 'click', () => { const d = (specLine(a.line).do || {})[a.anchor] || {}; const v = d.tap; if (v && !Array.isArray(v) && typeof v === 'object') setActionValue(a, { ...v, press: !v.press }); });
  on('typeI', 'change', (e) => { const d = (specLine(a.line).do || {})[a.anchor] || {}, v = d.type; setActionValue(a, v && typeof v === 'object' ? { ...v, text: e.target.value } : e.target.value); });
  on('goS', 'change', (e) => setActionValue(a, e.target.value));
  on('toI', 'change', (e) => setActionValue(a, +e.target.value || 0));
  onOpts('dFormO', (f) => { if (f !== a.form) setActionValue(a, { [f]: diagramDefault(f, scr) }); });
  on('dSetT', 'change', (e) => {
    let v;
    try { v = JSON.parse(e.target.value); } catch (_) { toast('Settings: not JSON yet'); return; }
    setActionValue(a, { [a.form]: v });
  });
  on('delActB', 'click', () => deleteAction(i));
}
function sceneInspector(b, i) {
  const sc = S.plan.scenes[i], bo = S.spec.borrow || {};
  hdr('var(--c-scene)', sc.screen === 'end' ? 'End card' : sc.label || screenLabel(sc.screen), `${tc(sc.s)}–${tc(sc.e)}`);
  const inScene = lines().map((ln, k) => [ln, k]).filter(([ln]) => ln.s >= sc.s - .05 && ln.s < sc.e - .05);
  const ks = sc.screen === 'end' ? [] : inScene.map(([, k]) => k), cut = lineAtCut(sc);
  const end = S.spec.end || {}, logos = Object.keys((S.catalogue && S.catalogue.logos) || {});
  if (sc.screen === 'end') return endInspector(b, null);
  b.innerHTML = (sc.screen === 'end' ? `${textF('endLineI', 'Closing line', end.line, 'Spend, say it, done.')}
      <div class="field"><div class="lab">Logo</div>${sel1('endLogoS', [['', 'None'], ...logos.map((x) => [x, x])].concat(end.logo && !logos.includes(end.logo) ? [[end.logo, end.logo]] : []), end.logo || '', 'Logo')}</div>
      ${textF('endUrlI', 'Address', end.url, 'your site')}
      <div class="field"><div class="lab">Look</div>${sel1('endLookS', lookOpts('Keep the look before'), end.look || '', 'End card look')}<span class="note">A <b>go: "end"</b> action on the last line brings it in.</span></div>` : `<div class="field"><img src="${screenImg(sc.screen)}" alt="" style="width:46%;justify-self:center;border-radius:12px"></div>
      <div class="field"><div class="lab">Screen</div>${sel1('scS', screenOpts(false), sc.screen, 'Screen')}<span class="note">Changes the lines on this scene and the go that brings it in.</span></div>`) + `
    <div class="field"><div class="lab">Lines <span>${inScene.length}</span></div>${inScene.map(([ln, k]) => `<button class="script-line" data-line="${k}"><div class="meta"><span>${String(k + 1).padStart(2, '0')}</span><span>${tc(ln.s)}</span></div>${marked(ln.say || ln.text)}</button>`).join('')}</div>
    ${ks.length ? `<div class="field"><div class="lab">Look <span>this scene</span></div>${sel1('scLookS', lookOpts('Keep the look before'), (specLine(ks[0]) || {}).look || '', 'Look')}<span class="note">Set on line ${ks[0] + 1}; the line after the scene keeps the look it had.</span></div>
    <div class="field"><div class="lab">Camera <span>this scene</span></div>${sel1('camS', CAMERAS, lineBorrowAt(S.spec, ks[0]).camera || '', 'Camera')}</div>
    <div class="field"><div class="lab">Transition in <span>this scene</span></div>${sel1('trS', TRANSITIONS, lineBorrowAt(S.spec, cut).transition || '', 'Transition')}<span class="note">The look moves the camera and brings the screen in; these borrow another look's, here only (<b>lines[…].borrow</b>)${bo.camera || bo.transition ? '. The whole reel borrows too: see a band on the Look track' : ''}.</span></div>` : ''}`;
  on('scS', 'change', (e) => setSceneScreen(i, e.target.value));
  on('endLineI', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}), line: e.target.value }; }));
  on('endUrlI', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}) }; if (e.target.value.trim()) s.end.url = e.target.value.trim(); else delete s.end.url; }));
  on('endLogoS', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}) }; if (e.target.value) s.end.logo = e.target.value; else delete s.end.logo; }));
  on('endLookS', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}) }; if (e.target.value) s.end.look = e.target.value; else delete s.end.look; }));
  $$('[data-line]', b).forEach((el) => el.addEventListener('click', () => select('voice', +el.dataset.line)));
  on('scLookS', 'change', (e) => setLinesLook(ks[0], ks[ks.length - 1], e.target.value));
  on('camS', 'change', (e) => setLinesBorrow(ks[0], ks[ks.length - 1], 'camera', e.target.value));
  on('trS', 'change', (e) => setLinesBorrow(cut, cut, 'transition', e.target.value));
}
function lookInspector(b, i) {
  const m = S.plan.looks[i], lk = lookOf(m.look), tg = lookTarget(i), bo = S.spec.borrow || {};
  hdr('var(--c-look)', lk.n, `${m.part || ''} · ${(m.e - m.s).toFixed(1)} s`);
  b.innerHTML = `<div class="field"><div class="mini-wrap play"><div class="mini" data-k="${esc(m.look)}" style="position:absolute;inset:0">${lk.mini}</div></div><span class="note">${esc(lk.d)}</span></div>
    <div class="field"><div class="lab">Set on <span>${tg.end ? 'end.look' : tg.line != null ? `lines[${tg.line}].look` : 'look'}</span></div><span class="note">This band comes from ${tg.end ? "the end card's look" : tg.line != null ? `line ${tg.line + 1}'s look` : "the reel's look"}. Pick any look in the library to change it.</span><button class="btn2" id="openLooksB">${small(ICON.looks)}Open looks</button></div>
    <div class="field"><div class="lab">Borrow a move <span>whole reel</span></div>${sel1('bCam', CAMERAS.map(([k, n]) => [k, 'Camera: ' + n]), bo.camera || '', 'Camera')}${sel1('bRev', REVEALS.map(([k, n]) => [k, 'Words: ' + n]), bo.reveal || '', 'Reveal')}${sel1('bTy', TYPES.map(([k, n]) => [k, 'Type: ' + n]), bo.type || '', 'Type')}${sel1('bTr', TRANSITIONS.map(([k, n]) => [k, 'Transition: ' + n]), bo.transition || '', 'Transition')}</div>
    <div class="field"><div class="two"><button class="btn2" id="splitB">New look at the playhead</button><button class="btn2" id="wholeB">Whole reel</button></div>${tg.line != null ? '<button class="btn2 danger" id="rmLookB">Remove this change of look</button>' : ''}</div>`;
  b.insertAdjacentHTML('beforeend', backgroundField());
  wireBackground(b);
  on('openLooksB', 'click', () => setTab('looks'));
  on('bCam', 'change', (e) => setBorrow('camera', e.target.value));
  on('bRev', 'change', (e) => setBorrow('reveal', e.target.value));
  on('bTy', 'change', (e) => setBorrow('type', e.target.value));
  on('bTr', 'change', (e) => setBorrow('transition', e.target.value));
  on('splitB', 'click', splitLook);
  on('wholeB', 'click', () => wholeReelLook(i));
  on('rmLookB', 'click', () => edit((s) => { delete s.lines[tg.line].look; }));
}
function musicInspector(b) {
  const s = S.spec;
  hdr('var(--c-music)', 'Music', 'whole reel');
  const mm = s.music && typeof s.music === 'object' ? s.music : {}, bt = S.beats, pb = S.plan && S.plan.beats;
  const heard = !bt ? '' : bt.available ? `${bt.bpm.toFixed(1)} BPM, ${bt.beatsPerBar}/4: tempo ${bt.confidence >= .5 ? 'sure' : 'unsure'}, bars ${bt.barConfidence >= .35 ? 'sure' : 'a guess'}${pb ? `; ${pb.moved} moved, music starts ${pb.offset.toFixed(2)} s in` : ''}` : (bt.reason || 'No beats to show.');
  b.innerHTML = `${textF('musicI', 'Track', musicFile(), "the app's music (reel.yaml)")}
    <div class="field"><div class="lab">Sound</div>${optsRow('soundO', SOUNDS, s.sound || 'all')}</div>
    <div class="field"><div class="lab">Beats</div>
      <button class="toggle${s.beats ? ' on' : ''}" id="snapT"><span class="sw"></span>Snap screen changes to the beat</button>
      <button class="toggle${mm.endOnBeat ? ' on' : ''}" id="endBeatT" style="margin-top:6px"><span class="sw"></span>A bar lands on the end card</button>
      <span class="note">${heard ? `<b>${esc(heard)}</b><br>` : ''}Screen changes, look changes and the end card move onto a beat when one is within ${(pb && pb.within) || 0.12} s and the move keeps every tap before its word; the spoken words never move. A moved action wears a ring on the Actions track. A bar on the end card starts the music a little into the track instead.</span></div>
    <div class="field"><button class="btn2" id="noMusicB">No music</button><span class="note">It ducks under exactly the stretches someone is speaking (the plan's <b>speech</b>), drawn on the track with its beats and bars.</span></div>`;
  on('musicI', 'change', (e) => { setMusicFile(e.target.value.trim()); drawTimeline(); });
  on('snapT', 'click', () => setReel('beats', s.beats ? null : true));
  on('endBeatT', 'click', () => edit((sp) => { const m = sp.music && typeof sp.music === 'object' ? sp.music : { ...(sp.music && sp.music !== 'none' ? { file: sp.music } : {}) }; if (m.endOnBeat) delete m.endOnBeat; else m.endOnBeat = true; if (Object.keys(m).length) sp.music = m; else delete sp.music; }));
  onOpts('soundO', (x) => { setReel('sound', x === 'all' ? null : x); drawTimeline(); });
  on('noMusicB', 'click', () => { setReel('music', 'none'); S.sel = null; drawTimeline(); drawInspector(); });
}
function sfxInspector(b, i) {
  const f = S.plan.sfx[i];
  hdr('var(--c-sfx)', 'Effect', f.sound);
  b.innerHTML = `<div class="field"><div class="lab">Sound <span>${esc(f.sound)}</span></div><div class="inp mono">at ${f.t.toFixed(2)} s</div><span class="note">Effects come from the actions: a tap on every tap, a whoosh on every change of screen, a chime on the end card. Move the action and its sound follows.</span></div>
    <div class="field"><div class="lab">Sound</div>${optsRow('soundO', SOUNDS, S.spec.sound || 'all')}</div>`;
  onOpts('soundO', (x) => { setReel('sound', x === 'all' ? null : x); drawTimeline(); });
}
async function writeScript() {
  if (FIX) { toast('Fixture: the voice script is written in the studio'); return; }
  const r = await getJson('/api/n/script', { method: 'POST', body: JSON.stringify({ reel: S.reel }) });
  if (!r.ok) { toast((r.body && r.body.error) || 'Could not write it'); return; }
  modal(`<h3>The voice script<button aria-label="Close" data-x style="color:var(--text3)">✕</button></h3><span class="note">Written to ${r.body.files.map(esc).join(', ')}.</span><pre>${esc(r.body.script)}</pre><div class="sec-t" style="margin:0">For a voice tool</div><pre>${esc(r.body.tts)}</pre><div style="display:flex;gap:8px;justify-content:flex-end"><button class="btn2" id="copyScriptB">Copy the script</button><button class="btn2 pri" data-x>Done</button></div>`, (bg) => { $('#copyScriptB', bg).onclick = () => navigator.clipboard.writeText(r.body.script).then(() => toast('Copied')); });
}

/* ---------- The library ---------- */
function drawRail() {
  $('#rail').innerHTML = TABS.map((t) => `<button data-k="${t.k}" aria-label="${t.n}">${ICON[t.k]}<span class="tipl">${t.n}</span></button>`).join('');
}
$('#rail').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) setTab(b.dataset.k); });
function setTab(k) { S.tab = k; S.search = ''; $$('#rail button').forEach((b) => b.classList.toggle('on', b.dataset.k === k)); drawLib(); }
function drawLib() {
  const k = S.tab, t = TABS.find((x) => x.k === k), H = $('#libH'), B = $('#libBody');
  const screens = (S.catalogue && S.catalogue.screens) || [];
  const counts = { screens: FIX ? 'placeholders' : `${screens.length} staged${S.inv && S.inv.items.length ? ` · ${S.inv.items.length} in the app` : ''}`, looks: `${LOOKS.length}`, motion: `${Object.keys(KINDS).length} actions`, text: `${STYLES.length}`, voice: `${PROVIDERS.length} providers`, audio: '', media: '', script: `${((S.spec && S.spec.lines) || []).length} lines`, ai: 'Claude Code' };
  const searchable = ['screens', 'looks'].includes(k);
  H.innerHTML = `<h2>${t.n}<small>${counts[k]}</small></h2>${searchable ? `<label class="search">${ICON.search}<input type="search" id="libSearch" placeholder="Search ${t.n.toLowerCase()}" value="${esc(S.search)}" aria-label="Search ${t.n.toLowerCase()}"></label>` : ''}${k === 'screens' ? `<div class="lib-tabs" id="invKinds">${INV_KINDS.map(([v, n]) => `<button data-v="${v}" class="${v === S.invKind ? 'on' : ''}">${n}</button>`).join('')}</div>` : ''}${k === 'looks' ? `<div class="lib-tabs" id="lookTabs">${['All', 'Packs', 'New', 'Light', 'Dark'].map((f) => `<button class="${f === S.lookFilter ? 'on' : ''}">${f}</button>`).join('')}</div>` : ''}`;
  const sq = S.search.toLowerCase();
  if (k === 'screens') {
    const ids = FIX ? [...new Set(scenesList().map((s) => s.screen).filter((x) => x !== 'end'))].map((id) => ({ id, label: screenLabel(id), kind: 'screen' })) : screens;
    const kind = S.invKind, comp = (s) => (s.kind || 'screen') === 'component';
    const list = ids.filter((s) => (kind === 'all' || (kind === 'component' ? comp(s) : !comp(s))) && (!sq || `${s.id} ${s.label}`.toLowerCase().includes(sq)));
    const used = new Set(scenesList().map((s) => s.screen));
    const cur = S.sel && S.sel.type === 'scene' ? S.plan.scenes[S.sel.i].screen : S.sel && (S.sel.type === 'voice' || S.sel.type === 'words') ? (specLine(S.sel.i) || {}).screen : null;
    const tile = (s) => `<button class="asset${cur === s.id ? ' on' : ''}" data-s="${esc(s.id)}" title="${used.has(s.id) ? 'In the reel: click to jump to it' : 'Click to use it for the selected line'}"><div class="thumb"><img src="${screenImg(s.id)}" alt="" loading="lazy"></div><div class="cap"><b>${esc(s.label || s.id)}</b>${comp(s) ? '<span class="badge">part</span>' : used.has(s.id) ? '<span class="badge ok">in reel</span>' : ''}</div></button>`;
    const groups = [['Screens', list.filter((s) => !comp(s))], ['Components', list.filter(comp)]].filter(([, l]) => l.length);
    const staged = list.length ? groups.map(([n, l]) => `<div class="sec-t" style="margin-top:4px">${n} in the studio · ${l.length}</div><div class="grid2">${l.map(tile).join('')}</div>`).join('') : `<p class="note">${!S.catalogue ? 'Drawing the app’s screens… this takes a minute the first time.' : screens.length ? 'None in the studio match.' : 'Nothing staged yet: pick from the app below and Claude stages it.'}</p>`;
    B.innerHTML = staged + (FIX ? '' : invPanel(sq));
    if (!FIX && !S.inv) loadInventory();
  } else if (k === 'script') {
    const sl = (S.spec && S.spec.lines) || [];
    B.innerHTML = (S.problems.length ? `<div class="drafted"><span><b>${S.problems.length} to put right</b> from the drafter. Each sits on its line and clears when you fix it.</span>${probs(null).map((x) => `<span>${esc(x.message)}</span>`).join('')}</div>` : '') + sl.map((ln, i) => { const p = lines()[i], ps = probs(i); return `<button class="script-line${S.sel && (S.sel.type === 'voice' || S.sel.type === 'words') && S.sel.i === i ? ' on' : ''}${ps.length ? ' flag' : ''}" data-i="${i}"><div class="meta"><span>${String(i + 1).padStart(2, '0')} · ${esc(ln.screen)}${ln.chapter ? ' · ' + esc(ln.chapter) : ''}</span><span>${p ? tc(p.s) : ''}</span></div>${marked(ln.say)}${ps.map((x) => `<span class="why">${esc(x.message)}</span>`).join('')}</button>`; }).join('') +
      `<button class="lib-cta" id="addLineL">${ICON.plus}Add a line</button><button class="lib-cta" id="scriptL">${small(ICON.script)}Write the voice script</button>`;
  } else if (k === 'looks') {
    const list = LOOKS.filter((l) => (S.lookFilter === 'All' || (S.lookFilter === 'Packs' && l.have) || (S.lookFilter === 'New' && !l.have) || (S.lookFilter === 'Dark' && DARK.includes(l.k)) || (S.lookFilter === 'Light' && !DARK.includes(l.k))) && (!sq || `${l.n} ${l.d}`.toLowerCase().includes(sq)));
    const band = S.sel && S.sel.type === 'look' ? S.plan.looks[S.sel.i] : null, tg = band ? lookTarget(S.sel.i) : null;
    const lineSel = S.sel && (S.sel.type === 'voice' || S.sel.type === 'words') ? S.sel.i : null;
    const cur = band ? band.look : lineSel != null ? (specLine(lineSel) || {}).look : null;
    B.innerHTML = `<p class="note" style="margin:0 0 10px">${band ? `Applies to <b>${esc(targetName(tg))}</b> (${esc(band.part || '')}).` : lineSel != null ? `Applies from <b>line ${lineSel + 1}</b> on.` : 'Select a band on the Look track (or a line) to choose where a look goes; otherwise it goes on the band at the playhead.'}</p><div class="grid2">${list.map((l) => `<button class="asset look${cur === l.k ? ' on' : ''}" data-look="${l.k}" title="${esc(l.d)}"><div class="thumb wide"><div class="mini" data-k="${l.k}" style="position:absolute;inset:0">${l.mini}</div></div><div class="cap"><b>${esc(l.n)}</b>${l.have ? '' : '<span class="badge new">new</span>'}</div></button>`).join('')}</div><p class="note" style="margin-top:10px">Looks mix: a line's look holds until its chapter ends; a scene's look and borrows are set on its lines. Chapters, formats and borrows are in the reel's inspector and docs/narration.md.</p>`;
    observeMinis();
  } else if (k === 'motion') {
    B.innerHTML = `<div class="sec-t" style="margin-top:4px">Actions on a word</div>${Object.entries(KINDS).map(([kk, [n, d]]) => `<button class="row-item" data-kind="${kk}"><span class="ic">${ICON.motion}</span><span><b>${n}</b><small>${d}</small></span><span class="badge">add</span></button>`).join('')}
      <p class="note">With a line selected, adds the action on the anchor at the playhead (or its first). Then place it on the phone.</p>
      <div class="sec-t">Camera, from a look <span style="opacity:.6">· ${esc(scope() ? scope().name : 'whole reel')}</span></div>${CAMERAS.slice(1).map(([kk, n]) => `<button class="row-item${S.spec && borrowNow('camera') === kk ? ' on' : ''}" data-cam="${kk}"><span class="ic">${ICON.motion}</span><span><b>${n}</b><small>borrow.camera</small></span><span></span></button>`).join('')}
      <div class="sec-t">Transitions, from a look</div>${TRANSITIONS.slice(1).map(([kk, n]) => `<button class="row-item${S.spec && borrowNow('transition') === kk ? ' on' : ''}" data-tr="${kk}"><span class="ic">${ICON.trans}</span><span><b>${n}</b><small>between scenes · borrow.transition</small></span><span></span></button>`).join('')}
      <p class="note">Select a scene or a line to borrow for it alone; with nothing selected it is for the whole reel.</p>`;
  } else if (k === 'text') {
    const cur = S.spec ? borrowNow('reveal') : '';
    B.innerHTML = STYLES.map(([kk, n, d, bg, s]) => `<button class="row-item${cur === kk ? ' on' : ''}" data-reveal="${kk}" style="grid-template-columns:86px minmax(0,1fr)"><span style="${bg};height:54px;border-radius:8px;display:grid;place-items:center;font:700 13px/1.2 var(--k-display);text-align:center;padding:4px">${s}</span><span><b>${n}</b><small>${d}</small></span></button>`).join('') + `<p class="note">Borrows that look's way of bringing words in and setting them, for ${esc(scope() ? scope().name : 'the whole reel')}. ${cur ? '<button class="btn2 sm" id="noRevealB">Use the look\'s own</button>' : ''}</p>`;
  } else if (k === 'voice') {
    const v = (S.spec && S.spec.voice) || {}, cur = v.provider || (v.audio ? 'file' : 'kokoro');
    B.innerHTML = PROVIDERS.map((x) => `<div class="row-item${cur === x.p ? ' on' : ''}"><span class="ic">${ICON.voice}</span><span><b>${x.n}</b><small${x.warn ? ' style="color:var(--warn)"' : ''}>${x.d}</small></span><button class="btn2 sm" data-prov="${x.p}">${cur === x.p ? 'In use' : 'Use'}</button></div>`).join('') +
      `<div class="sec-t">Pace</div><input class="rng" type="range" id="paceL" min="100" max="210" step="5" value="${v.pace || 150}" aria-label="Pace"><p class="note"><span id="paceN">${v.pace || 150}</span> words a minute: the estimate before a voice, and the target in the voice script.</p>
      ${S.take ? `<div class="sec-t">The take</div><button class="btn2" id="playTakeB">Play the take</button><p class="note">${esc(S.take.source || '')}${S.take.length ? ' · ' + S.take.length.toFixed(1) + ' s' : ''}${S.take.stale ? ' · <span style="color:var(--warn)">stale</span>' : ''}</p>` : '<p class="note">No take yet: voice the reel from the inspector (nothing selected).</p>'}`;
  } else if (k === 'audio') {
    const s = S.spec || {};
    B.innerHTML = `<div class="sec-t" style="margin-top:4px">Music</div>${[['', "The app's music", 'From reel.yaml'], ['none', 'No music', 'Voice and effects only']].map(([v, n, d]) => `<button class="row-item${(s.music === 'none' ? 'none' : musicFile()) === v ? ' on' : ''}" data-music="${v}"><span class="ic">${ICON.audio}</span><span><b>${n}</b><small>${d}</small></span><span></span></button>`).join('')}${musicFile() ? `<div class="row-item on"><span class="ic">${ICON.audio}</span><span><b>${esc(String(musicFile()).split('/').pop())}</b><small>${esc(musicFile())}</small></span><span></span></div>` : ''}
      <button class="lib-cta" id="musicFileB">${ICON.plus}Use a track file</button>
      <div class="sec-t">Sound</div>${optsRow('soundL', SOUNDS, s.sound || 'all')}
      <div class="sec-t">Effects</div><div class="lib-tabs">${['tap', 'whoosh', 'chime'].map((x) => `<button>${x}</button>`).join('')}</div><p class="note">They follow the actions: taps, screen changes and the end card.</p>`;
  } else if (k === 'media') {
    const s = S.spec || {}, bin = S.bin || { logos: [], files: [] };
    const tile = (it, kind) => `<button class="bin-it${it.tone === 'light' ? ' light' : ''}" draggable="true" data-bin="${kind}" data-id="${esc(kind === 'logo' ? it.id : it.path)}" title="Drag onto the frame, or click to add it at the playhead"><span class="bin-th"><img src="${esc(it.url)}" alt="" loading="lazy"></span><span>${esc(kind === 'logo' ? `${it.name} · ${it.tone}` : it.name)}</span></button>`;
    B.innerHTML = `<p class="note" style="margin:2px 0 10px">Drag one onto the frame: it lands where you drop it, at the playhead, and its clip shows on the Media track.</p>
      <div class="sec-t" style="margin-top:4px">Brand</div>${bin.logos.length ? `<div class="bin">${bin.logos.map((l) => tile(l, 'logo')).join('')}</div>` : `<p class="note">${S.bin ? 'The catalogue has drawn no logos: add them to the kit, then draw the screens again.' : 'Reading…'}</p>`}
      <div class="sec-t">Pictures</div><div class="bin">${bin.files.map((f) => tile(f, 'file')).join('')}<button class="bin-it add" id="binAddB" title="Add a picture from your computer"><span class="bin-th">+</span><span>Add a picture</span></button></div>
      <input type="file" id="binFile" accept="image/png,image/jpeg,image/webp" multiple hidden>
      <p class="note">Or drop pictures from your computer onto the frame. They are kept in <span class="mono">app_reels/media/</span>.</p>
      <div class="sec-t">Over the reel</div>${specMedia().length ? specMedia().map(({ m, i }) => `<button class="row-item" data-media="${i}"><span class="ic">${mediaThumb(m) ? `<img src="${esc(mediaThumb(m))}" alt="" style="max-width:26px;max-height:26px">` : ICON.media}</span><span><b>${esc(mediaName(m))}</b><small>${(m.at || 0).toFixed(1)}–${m.until != null ? (+m.until).toFixed(1) + ' s' : 'the end'}${m.behind ? ' · behind' : ''}</small></span><span></span></button>`).join('') : '<p class="note">No pictures or clips over the reel yet.</p>'}
      <div class="sec-t">Hand</div><p class="note">${s.hand ? esc(JSON.stringify(s.hand)) : 'A fingertip draws the taps.'}</p>
      <p class="note">Pictures and clips over the reel go in the spec's <span class="mono">"media"</span> (docs/guide/specs.md → Media).</p>
      <div class="sec-t">3D hero clips</div><div id="heroList"><p class="note">${FIX ? 'Hero scenes are listed in the studio.' : 'Reading app_reels/hero/…'}</p></div>
      <p class="note">Rendered in Chrome from <span class="mono">app_reels/hero/</span>; a draft takes seconds. Place one with <span class="mono">"open": {"hero": …}</span> or the <b>3D hero clip</b> action on a word.</p>`;
    B.innerHTML += `<div class="sec-t">Device clips</div><div id="clipList"><p class="note">${FIX ? 'Device clips are listed in the studio.' : 'Reading app_reels/clips/…'}</p></div>
      <p class="note">The real app, recorded on a simulator from a Maestro flow in <span class="mono">app_reels/clips/</span>, for what widgets can’t draw. Place one with the <b>Device clip</b> action on a word.</p>`;
    if (!FIX) { loadHeroes(); loadClips(); if (!S.bin) loadBin(); }
    const add = $('#binAddB'), fi = $('#binFile');
    if (add) add.onclick = () => fi.click();
    if (fi) fi.onchange = async () => { for (const f of fi.files) await uploadPicture(f); fi.value = ''; };
    $$('.bin-it[data-bin]', B).forEach((t) => {
      t.addEventListener('dragstart', (e) => { e.dataTransfer.setData('application/x-blaq-media', JSON.stringify({ kind: t.dataset.bin, id: t.dataset.id })); e.dataTransfer.effectAllowed = 'copy'; });
      t.addEventListener('click', () => addMediaAt({ kind: t.dataset.bin, id: t.dataset.id }, .5, .3));
    });
    $$('[data-media]', B).forEach((r) => r.addEventListener('click', () => select('media', +r.dataset.media)));
  } else if (k === 'ai') {
    B.innerHTML = [['intro', 'Write the intro', 'Up to three hook lines before the voice'], ['find', 'Find a screen in the app', 'Describe it; Claude looks and adds it to the inventory'], ['scan', 'Read the app again', 'List every screen, sheet and dialog'], ['draft', 'Draft the script', 'Lines, screens and actions from a brief']].map(([kk, n, d]) => `<button class="row-item" data-ai="${kk}"><span class="ic">${ICON.ai}</span><span><b>${n}</b><small>${d}</small></span><span></span></button>`).join('') + `<p class="note" style="margin-top:6px">Runs on your own Claude Code in the app’s folder; each step shows live in the Claude Code panel.</p>`;
  }
  const si = $('#libSearch'); if (si) si.addEventListener('input', () => { S.search = si.value; const pos = si.selectionStart; drawLib(); const n = $('#libSearch'); n.focus(); n.setSelectionRange(pos, pos); });
  renderAt(now());
}
$('#libH').addEventListener('click', (e) => { const b = e.target.closest('#lookTabs button'); if (b) { S.lookFilter = b.textContent; drawLib(); } const v = e.target.closest('#invKinds button'); if (v) { S.invKind = v.dataset.v; drawLib(); } });
$('#libBody').addEventListener('click', (e) => {
  const el = (sel) => e.target.closest(sel);
  if (el('[data-look]')) { applyLook(el('[data-look]').dataset.look); drawLib(); return; }
  if (el('[data-s]')) {
    const id = el('[data-s]').dataset.s, sc = scenesList().find((x) => x.screen === id);
    if (S.sel && (S.sel.type === 'voice' || S.sel.type === 'words') && specLine(S.sel.i) && specLine(S.sel.i).screen !== id) { setLine(S.sel.i, 'screen', id); toast(`Line ${S.sel.i + 1}: ${screenLabel(id)}`); }
    else if (S.sel && S.sel.type === 'scene' && S.plan.scenes[S.sel.i].screen !== 'end' && !sc) setSceneScreen(S.sel.i, id);
    else if (sc) seek(sc.s + .05);
    else toast('Select a line or a scene to put it on this screen');
    return;
  }
  if (el('#invStageB')) { stageScreens(); return; }
  if (el('#invScanB')) { scanInventory(); return; }
  if (el('#invFindB')) { findInApp(); return; }
  if (el('#invDrawB')) { drawScreensAgain(); return; }
  if (el('#invWatchB')) { openClaude(); return; }
  if (el('.script-line')) { select('voice', +el('.script-line').dataset.i); return; }
  if (el('#addLineL')) { addLine((S.spec.lines || []).length - 1); drawLib(); return; }
  if (el('#scriptL')) { writeScript(); return; }
  if (el('[data-kind]')) {
    const kind = el('[data-kind]').dataset.kind, li = S.sel && (S.sel.type === 'voice' || S.sel.type === 'words') ? S.sel.i : S.sel && S.sel.type === 'act' ? S.plan.actions[S.sel.i].line : null;
    if (li == null) { toast('Select a line first'); return; }
    const an = anchorsOf(specLine(li).say); if (!an.length) { toast('That line has no [anchor] yet'); return; }
    const pl = lines()[li], at = (pl && (pl.anchors || []).find((x) => now() >= x.s - .1 && now() <= x.e + .1)) || null;
    addAction(li, at ? at.label : an[0], kind); return;
  }
  if (el('[data-cam]')) { const v = el('[data-cam]').dataset.cam; const w = borrowHere('camera', borrowNow('camera') === v ? '' : v); toast(`Camera: ${w}`); drawLib(); return; }
  if (el('[data-tr]')) { const v = el('[data-tr]').dataset.tr; const w = borrowHere('transition', borrowNow('transition') === v ? '' : v); toast(`Transition: ${w}`); drawLib(); return; }
  if (el('[data-reveal]')) { const v = el('[data-reveal]').dataset.reveal; borrowHere('reveal', v); borrowHere('type', v); const w = borrowHere('captions', v); toast(`Words: ${(STYLES.find((x) => x[0] === v) || [, v])[1]} (${w})`); drawLib(); return; }
  if (el('#noRevealB')) { borrowHere('reveal', ''); borrowHere('type', ''); borrowHere('captions', ''); drawLib(); return; }
  if (el('[data-prov]')) { const p = el('[data-prov]').dataset.prov; edit((s) => { s.voice = { ...(s.voice || {}), provider: p }; const P = PROVIDERS.find((x) => x.p === p); if (P.voices.length && !P.voices.includes(s.voice.voice)) s.voice.voice = P.voices[0]; if (!P.voices.length && p !== 'elevenlabs') delete s.voice.voice; }); drawLib(); return; }
  if (el('#playTakeB')) { if (audio.paused) { audio.currentTime = 0; audio.muted = false; audio.play(); } else audio.pause(); return; }
  if (el('[data-music]')) { const v = el('[data-music]').dataset.music; if (v === 'none') setReel('music', 'none'); else setMusicFile(''); drawTimeline(); drawLib(); return; }
  if (el('#musicFileB')) { const f = prompt('The track, relative to the app (an MP3 or WAV):', musicFile() || 'app_reels/music/'); if (f) { setMusicFile(f.trim()); drawTimeline(); drawLib(); } return; }
  if (el('[data-ai]')) { aiAction(el('[data-ai]').dataset.ai); return; }
});
$('#libBody').addEventListener('click', (e) => { const b = e.target.closest('#soundL button'); if (b) { setReel('sound', b.dataset.v === 'all' ? null : b.dataset.v); drawTimeline(); drawLib(); } });
$('#libBody').addEventListener('change', (e) => {
  if (e.target.id === 'paceL') setVoice('pace', +e.target.value);
  if (e.target.dataset.inv != null) { const n = e.target.dataset.inv; if (e.target.checked) S.invPick.add(n); else S.invPick.delete(n); const b = $('#invStageB'); if (b) { b.disabled = !S.invPick.size || !!S.invBusy; b.textContent = stageLabel(); } }
});
$('#libBody').addEventListener('keydown', (e) => { if (e.target.id === 'invFindI' && e.key === 'Enter') findInApp(); });
$('#libBody').addEventListener('input', (e) => { if (e.target.id === 'paceL') $('#paceN').textContent = e.target.value; });
const mio = new IntersectionObserver((es) => es.forEach((e) => e.target.classList.toggle('play', e.isIntersecting)), { rootMargin: '40px' });
function observeMinis() { $$('#libBody .asset.look').forEach((el) => mio.observe(el)); }

/* ---------- Hero clips ---------- */
let heroT = null;
async function loadHeroes() {
  const r = await getJson(`/api/hero?format=${encodeURIComponent(S.format)}`);
  S.heroes = (r.ok && r.body) || { scenes: [], jobs: {} };
  drawHeroes();
}
function drawHeroes() {
  const el = $('#heroList'), h = S.heroes || { scenes: [], jobs: {} };
  if (!el) return;
  el.innerHTML = h.scenes.length ? h.scenes.map((x) => {
    const j = h.jobs[x.name], busy = j && j.state === 'rendering', clip = x.video || x.draftVideo;
    const note = busy ? `drawing ${j.done || 0}/${j.total || '…'}` : j && j.state === 'failed' ? j.error : x.status;
    return `<div class="row-item"><span class="ic">${ICON.media}</span><span><b>${esc(x.name)}</b><small${j && j.state === 'failed' ? ' style="color:var(--bad)"' : ''}>${esc(x.mood || '')} · ${esc(x.format)} · ${esc(note || '')}</small></span><span style="display:flex;gap:6px">${clip ? `<button class="btn2 sm" data-hplay="${esc(clip)}">Play</button>` : ''}<button class="btn2 sm" data-hdraft="${esc(x.name)}"${busy ? ' disabled' : ''}>Draft</button></span></div>`;
  }).join('') : '<p class="note">No hero scenes yet: <span class="mono">dart run blaq_reel hero new orbit --mood orbit</span></p>';
}
function pollHeroes() {
  clearTimeout(heroT);
  heroT = setTimeout(async () => { await loadHeroes(); if (Object.values((S.heroes || {}).jobs || {}).some((j) => j.state === 'rendering')) pollHeroes(); }, 1200);
}
$('#libBody').addEventListener('click', async (e) => {
  const d = e.target.closest('[data-hdraft]'), p = e.target.closest('[data-hplay]');
  if (d) {
    const r = await getJson('/api/hero/render', { method: 'POST', body: JSON.stringify({ name: d.dataset.hdraft, format: S.format, draft: true }) });
    if (!r.ok) toast((r.body && r.body.error) || 'Could not start it');
    pollHeroes();
  } else if (p) {
    modal(`<h3>${esc(p.dataset.hplay.split('/').pop())}<button aria-label="Close" data-x style="color:var(--text3)">✕</button></h3><video src="/out/${esc(p.dataset.hplay)}" controls autoplay loop muted playsinline style="width:100%;border-radius:var(--r-md);background:#000"></video>`);
  }
});

/* ---------- Device clips ---------- */
let clipT = null;
async function loadClips() {
  const r = await getJson('/api/clips');
  S.clips = (r.ok && r.body) || { clips: [], jobs: {} };
  drawClips();
}
function drawClips() {
  const el = $('#clipList'), c = S.clips || { clips: [], jobs: {} };
  if (!el) return;
  el.innerHTML = c.clips.length ? c.clips.map((x) => {
    const j = c.jobs[x.name], busy = j && j.state === 'recording', failed = j && j.state === 'failed';
    const note = busy ? (j.log || 'recording') : failed ? j.error : x.recorded ? `${x.length} s · ${x.device}` : x.state;
    return `<div class="row-item"><span class="ic">${ICON.media}</span><span><b>${esc(x.name)}</b><small${failed ? ' style="color:var(--bad)"' : ''}>${esc(note || '')}</small>${x.recorded || busy ? '' : `<small class="mono">${esc(x.command)}</small>`}</span><span style="display:flex;gap:6px">${x.video ? `<button class="btn2 sm" data-hplay="${esc(x.video)}">Play</button>` : ''}${x.source === 'flow' ? `<button class="btn2 sm" data-crec="${esc(x.name)}"${busy ? ' disabled' : ''}>${x.recorded ? 'Record again' : 'Record'}</button>` : ''}</span></div>`;
  }).join('') : '<p class="note">No device clips yet: <span class="mono">dart run blaq_reel clip new share --from &lt;reel&gt; --line 2</span></p>';
}
function pollClips() {
  clearTimeout(clipT);
  clipT = setTimeout(async () => { await loadClips(); if (Object.values((S.clips || {}).jobs || {}).some((j) => j.state === 'recording')) pollClips(); else loadPlan(); }, 1500);
}
$('#libBody').addEventListener('click', async (e) => {
  const b = e.target.closest('[data-crec]');
  if (!b) return;
  const r = await getJson('/api/clips/record', { method: 'POST', body: JSON.stringify({ name: b.dataset.crec }) });
  if (!r.ok) toast((r.body && r.body.error) || 'Could not start it');
  else toast('Recording on the simulator; it shuts down when done');
  pollClips();
});

/* ---------- Screens from the app ---------- */
// Everything in the app worth showing, from app_reels/inventory.json: what the
// kit stages already sits in the grid above; the rest is listed here to stage.
const INV_KINDS = [['all', 'All'], ['screen', 'Screens'], ['sheet', 'Sheets'], ['dialog', 'Dialogs'], ['component', 'Components']];
const INV_BUSY = { scan: 'Claude is reading the app for its screens, sheets, dialogs and components…', find: 'Claude is looking for it…', stage: 'Claude is staging them, then the screens are drawn again: a few minutes.', draw: 'Drawing the screens again…' };
function stageLabel() { return S.invBusy === 'stage' ? 'Staging…' : S.invPick.size ? `Stage ${S.invPick.size} with Claude` : 'Stage with Claude'; }
function invPanel(sq) {
  const inv = S.inv, kind = S.invKind;
  const rest = inv ? inv.items.filter((i) => !i.staged && (kind === 'all' || (i.kind || 'screen') === kind) && (!sq || [i.name, i.description, i.route, i.file].some((v) => String(v || '').toLowerCase().includes(sq)))) : [];
  const waiting = !inv ? 'Reading the inventory…' : !inv.taken && !S.invBusy ? 'No inventory yet.' : '';
  return `<div class="sec-t">In the app · not staged${inv ? ` · ${rest.length}` : ''}</div>
    ${S.invBusy ? `<p class="note busy-note">${INV_BUSY[S.invBusy]} <button class="btn2 sm" id="invWatchB">Watch</button></p>` : ''}
    ${waiting ? `<p class="note">${waiting}</p>` : `<div class="ilist inv">${rest.map((i) => `<label class="irow"><input type="checkbox" data-inv="${esc(i.name)}" ${S.invPick.has(i.name) ? 'checked' : ''}><span><b>${esc(i.name)}</b><small>${esc(i.description || i.route || i.file || '')}</small></span><span class="badge">${esc(i.kind || 'screen')}</span></label>`).join('') || `<p class="note">${sq || kind !== 'all' ? 'Nothing here matches.' : 'Everything the app has is staged.'}</p>`}</div>`}
    <button class="btn2 pri" id="invStageB" style="width:100%;margin-top:10px" ${!S.invPick.size || S.invBusy ? 'disabled' : ''}>${stageLabel()}</button>
    <div class="inp" style="margin-top:10px"><input type="text" id="invFindI" placeholder="Not listed? Describe it: the sheet that confirms a payment" aria-label="Describe something in the app"></div>
    <div style="display:flex;gap:6px;flex-wrap:wrap;margin-top:6px"><button class="btn2 sm" id="invFindB" ${S.invBusy ? 'disabled' : ''}>Ask Claude to find it</button><button class="btn2 sm" id="invScanB" ${S.invBusy ? 'disabled' : ''}>Read the app again</button><button class="btn2 sm" id="invDrawB" ${S.invBusy ? 'disabled' : ''}>Draw the screens again</button></div>
    <p class="note" style="margin-top:10px">${inv && inv.taken ? `${inv.items.length} places, read ${new Date(inv.taken).toLocaleString()}. ` : ''}Staging puts a screen in the kit with the demo state it needs; then it is drawn from its live widgets, and a line can go on it.</p>`;
}
async function loadInventory() {
  if (S.invLoading) return; S.invLoading = true;
  const r = await getJson('/api/inventory'); S.invLoading = false;
  S.inv = (r.body && r.body.items) ? r.body : { items: [], taken: null };
  // A new project: read the app once, by itself, so the panel lists it.
  if (!S.inv.taken && !S.invAuto) { S.invAuto = true; scanInventory(); return; }
  if (S.tab === 'screens') drawLib();
}
async function invJob(kind, run) {
  if (S.invBusy) return; S.invBusy = kind; if (S.tab === 'screens') drawLib();
  try { await run(); } finally { S.invBusy = ''; if (S.tab === 'screens') drawLib(); }
}
function scanInventory() {
  if (FIX) { toast('Fixture: the app is read in the studio'); return; }
  return invJob('scan', async () => {
    openClaude();
    const r = await getJson('/api/inventory/scan', { method: 'POST' });
    if (r.body && r.body.items) S.inv = r.body; else { toast('Could not read the app: see the log'); S.inv = (await getJson('/api/inventory')).body; }
    toast(`${(S.inv.items || []).length} places in the app`);
  });
}
function findInApp() {
  const box = $('#invFindI'), d = box ? box.value.trim() : '';
  if (!d) { toast('Describe what to look for'); if (box) box.focus(); return; }
  return invJob('find', async () => {
    openClaude();
    const r = await getJson('/api/inventory/find', { method: 'POST', body: JSON.stringify({ description: d }) });
    if (r.body && r.body.items) S.inv = r.body;
    const added = (r.body && r.body.added) || [];
    added.forEach((i) => S.invPick.add(i.name)); S.invKind = 'all'; S.search = '';
    toast(added.length ? 'Found: ' + added.map((i) => i.name).join(', ') + ' (ticked, ready to stage)' : 'Nothing matched that');
  });
}
function stageScreens() {
  const items = ((S.inv && S.inv.items) || []).filter((i) => S.invPick.has(i.name) && !i.staged);
  if (!items.length) return;
  return invJob('stage', async () => {
    toast(`Claude is staging ${items.length}; a few minutes`); openClaude();
    const r = await getJson('/api/screens/stage', { method: 'POST', body: JSON.stringify({ items }) });
    if (r.ok && r.body.ok) {
      S.invPick.clear();
      S.catalogue = (await getJson('/api/catalogue')).body; S.inv = (await getJson('/api/inventory')).body;
      toast('Staged: ' + String(r.body.summary || '').split('\n')[0]);
    } else toast('Could not stage them: ' + ((r.body && r.body.error) || 'see the log'));
  });
}
function drawScreensAgain() {
  return invJob('draw', async () => {
    await getJson('/api/catalogue', { method: 'POST' });
    // The drawing is a job of the studio's: wait for it, then read it.
    for (let n = 0; n < 240; n++) { await new Promise((r) => setTimeout(r, 1500)); const st = (await getJson('/api/state')).body || {}; if (st.job !== 'Drawing the screens') break; }
    S.catalogue = (await getJson('/api/catalogue')).body; toast('Screens drawn again');
  });
}

/* ---------- Every render ---------- */
async function rendersDialog() {
  if (FIX) { toast('Fixture: renders are listed in the studio'); return; }
  const size = (b) => b < 1048576 ? Math.max(1, Math.round(b / 1024)) + ' KB' : (b / 1048576).toFixed(1) + ' MB';
  const bg = modal(`<h3>Every render<button aria-label="Close" data-x style="color:var(--text3)">✕</button></h3><div id="vPlay" hidden style="margin:6px 0 10px"><video controls playsinline style="width:100%;max-height:46vh;border-radius:10px;background:#000"></video><span class="note"></span></div><div id="vList" class="vlist"><p class="note">Reading app_reels/out/…</p></div><div style="display:flex;gap:8px;justify-content:space-between;align-items:center;flex-wrap:wrap"><span class="note" id="cleanNote"></span><label class="note" style="display:flex;gap:6px;align-items:center"><input type="checkbox" id="cleanF"> Older finals too</label><button class="btn2" id="cleanB">Clean up…</button></div>`);
  const draw = async () => {
    const vs = ((await getJson('/api/library')).body || {}).videos || [];
    $('#vList', bg).innerHTML = vs.length ? vs.map((v) => `<div class="vrow"><button class="vthumb" data-play="${esc(v.file)}" title="Play it here"><img src="/thumbs/${encodeURIComponent(v.file.replace(/\.mp4$/, '.jpg'))}" alt="" loading="lazy"></button><span><b>${esc(v.file)}</b><small>${esc(v.reel)} · ${esc(v.format)}${v.duration ? ' · ' + v.duration.toFixed(1) + ' s' : ''} · ${size(v.bytes)} · ${new Date(v.modified).toLocaleString()}</small></span><span class="bts"><button class="btn2 sm" data-play="${esc(v.file)}">Watch</button><button class="btn2 sm" data-open="${esc(v.file)}">Open</button><button class="btn2 sm" data-reveal="${esc(v.file)}">Reveal</button></span></div>`).join('') : '<p class="note">Nothing rendered yet.</p>';
    $$('[data-open]', bg).forEach((b) => (b.onclick = () => fetch('/api/openfile?file=' + encodeURIComponent(b.dataset.open), { method: 'POST' })));
    $$('[data-reveal]', bg).forEach((b) => (b.onclick = () => fetch('/api/reveal?file=' + encodeURIComponent(b.dataset.reveal), { method: 'POST' })));
    $$('[data-play]', bg).forEach((b) => (b.onclick = () => { const pl = $('#vPlay', bg); pl.hidden = false; const v = pl.querySelector('video'); v.src = '/out/' + encodeURIComponent(b.dataset.play); v.play().catch(() => {}); pl.querySelector('span').textContent = b.dataset.play; }));
  };
  $('#cleanB', bg).onclick = async () => {
    const finals = $('#cleanF', bg).checked;
    const plan = (await getJson('/api/clean' + (finals ? '?finals=1' : ''))).body || { items: [], total: 0 };
    if (!plan.items.length) { $('#cleanNote', bg).textContent = 'Nothing to clean up: drafts, previews and stills are already gone.'; return; }
    if (!confirm(`Remove ${plan.items.length} files (${size(plan.total)})? ${finals ? 'Older finals go too; the newest of each stays.' : 'Finished videos stay.'}`)) return;
    const r = await getJson('/api/clean' + (finals ? '?finals=1' : ''), { method: 'POST' });
    $('#cleanNote', bg).textContent = r.ok ? `Freed ${size(r.body.freed || 0)}.` : 'Could not clean up: see the log';
    draw();
  };
  draw();
}
$('#rendersBtn').addEventListener('click', rendersDialog);

/* ---------- AI ---------- */
async function aiAction(kind) {
  if (kind === 'draft') { draftDialog(); return; }
  if (FIX) { toast('Fixture: Claude Code runs in the studio'); return; }
  if (kind === 'find') { setTab('screens'); setTimeout(() => { const b = $('#invFindI'); if (b) b.focus(); }, 50); return; }
  if (kind === 'scan') { setTab('screens'); scanInventory(); return; }
  if (kind === 'intro') {
    const asks = prompt('What should the intro do? (empty: a strong opening)', '');
    if (asks === null) return;
    openClaude(); toast('Claude is writing the intro');
    const r = await getJson('/api/ai/intro', { method: 'POST', body: JSON.stringify({ spec: S.spec, asks }) });
    if (!r.ok || !r.body || !r.body.ok) { toast('It did not work: ' + ((r.body && r.body.error) || 'no answer')); return; }
    const d = r.body.intro || {};
    edit((s) => {
      const o = typeof s.open === 'object' && s.open ? { ...s.open } : {};
      o.lines = (d.lines || []).map((x) => `${x}`.trim()).filter(Boolean); if (!o.lines.length) delete o.lines;
      if (d.logo === null || d.logo === 'none') o.logo = null; else if (d.logo) o.logo = d.logo;
      if (typeof d.length === 'number') o.length = Math.round(Math.max(1.2, Math.min(10, d.length)) * 10) / 10;
      if (d.reveal) o.reveal = d.reveal === 'type' ? 'typewriter' : d.reveal;
      delete o.off; s.open = o;
    });
    toast(d.note || 'Intro written: the voice starts after it');
  }
}
let claudeEl = null, claudeWanted = false;
function openClaude() { claudeWanted = true; drawClaude(); }
function drawClaude() {
  const a = S.state && S.state.agent;
  if (!claudeWanted) { if (claudeEl) { claudeEl.remove(); claudeEl = null; } return; }
  if (!claudeEl) { claudeEl = document.createElement('div'); claudeEl.className = 'claude-log'; claudeEl.setAttribute('role', 'log'); document.body.appendChild(claudeEl); }
  const steps = a ? (a.steps || []).slice(-12) : [];
  claudeEl.innerHTML = `<h4>Claude Code · ${esc(a ? a.task : 'ready')}<button aria-label="Close" style="color:var(--text3)">✕</button></h4>
    ${a ? `<ol>${steps.map((s) => `<li>${esc(s.text)}</li>`).join('') || '<li>Starting…</li>'}</ol>${(a.files || []).length ? `<div class="note">Changed: ${a.files.map(esc).join(', ')}</div>` : ''}${a.done ? `<div class="note ${a.ok ? '' : 'bad'}">${esc(a.ok ? (a.result || 'Done') : (a.error || 'It stopped'))}</div>` : ''}${a.resume ? `<code title="Copy to reopen it in a terminal">${esc(a.resume)}</code>` : ''}` : '<p class="note">Nothing has run yet. Ask from the AI tab: it runs on your own Claude Code in the app’s folder.</p>'}`;
  claudeEl.querySelector('button').onclick = () => { claudeWanted = false; drawClaude(); };
  const code = claudeEl.querySelector('code'); if (code) code.onclick = () => navigator.clipboard.writeText(a.resume).then(() => toast('Copied'));
}
$('#claudeBtn').addEventListener('click', () => { claudeWanted = !claudeWanted; drawClaude(); });

/* ---------- The script drafter ---------- */
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const DRAFT_ARCS = [['walkthrough', 'Walkthrough'], ['explainer', 'Explainer']];
const probs = (line) => S.problems.filter((p) => p.line === line);
// The drafter's notes on a line (null: on the whole script). The box is always there, so a check can fill it in.
function drNotes(line) {
  const ps = probs(line);
  return `<div class="field" id="drNotes" data-line="${line == null ? '' : line}"${ps.length ? '' : ' hidden'}><div class="lab">The drafter’s notes <span>${ps.length}</span></div>${ps.map((p) => `<p class="note warn">${esc(p.message)}</p>`).join('')}</div>`;
}
// After a save the notes are worked out again, so they clear as the script is put right.
async function recheck() {
  if (FIX || !S.reel) return;
  const reel = S.reel;
  const r = await getJson('/api/n/check', { method: 'POST', body: JSON.stringify({ reel, ...(S.draftTarget || {}) }) });
  if (reel !== S.reel || !r.ok || !r.body || !r.body.problems) return;
  S.problems = r.body.problems;
  if (S.tab === 'script') drawLib();
  const box = $('#drNotes'); if (box) box.outerHTML = drNotes(box.dataset.line === '' ? null : +box.dataset.line);
}
// The estimated pace of a spec, as narration's estimateTiming works it out, to draw a draft in the fixture.
function estimateWords(spec, wpm = 150) {
  const cps = wpm * 6.8 / 60, words = []; let t = .4;
  (spec.lines || []).forEach((l, i) => {
    String(l.say || '').replace(/[[\]]/g, '').split(/\s+/).filter(Boolean).forEach((w, k) => {
      const d = (w.length + 1) / cps; words.push({ w, l: i, i: k, s: t, e: t + d }); t += d;
      const c = w[w.length - 1]; if (',:;'.includes(c)) t += .25; if ('.?!'.includes(c)) t += .45;
    });
    t += l.hold || 0;
  });
  return { source: 'estimate', length: t + .6, words };
}
let drafting = false;
function draftDialog() {
  if (drafting) { toast('A script is already being drafted'); return; }
  const sp = S.spec, v = (sp && sp.voice) || {}, pace = v.pace || 150, fresh = !sp;
  const taken = S.specs.map((x) => x.name); let n = 1; while (taken.includes('draft-' + n)) n++;
  let arc = sp && DRAFT_ARCS.some((a) => a[0] === sp.arc) ? sp.arc : 'walkthrough';
  const bg = modal(`<h3>Draft the script<button aria-label="Close" data-x style="color:var(--text3)">✕</button></h3>
    <span class="note">Claude Code writes the lines, the screen each one plays on and the actions on their words, from your brief. ${fresh ? 'It makes a new reel.' : 'It replaces this reel’s script; ⌘Z brings the old one back.'}</span>
    <div class="field"><label for="dBrief">The brief</label><textarea class="textarea" id="dBrief" placeholder="What the reel shows, who it is for, and the one thing to remember."></textarea></div>
    ${fresh ? textF('dName', 'Reel name', 'draft-' + n) : ''}
    <div class="field"><div class="lab">Arc</div>${optsRow('dArc', DRAFT_ARCS, arc)}</div>
    ${rangeF('dLen', 'Length', 30, ' s', 10, 90, 5)}
    <span class="note" id="dWords"></span>
    ${textF('dTone', 'Tone', v.tone, 'warm, plain, unhurried, like showing a friend')}
    ${!fresh && (sp.lines || []).length > 1 ? '<label class="chk"><input type="checkbox" id="dRevise">Start from the current script and revise it</label>' : ''}
    <div id="dRun" hidden><div class="lab note" id="dStatus"></div><div class="pbar" style="margin:8px 0"><i style="width:100%;animation:pulse 1.2s ease-in-out infinite"></i></div><ol class="dlog" id="dLog"></ol></div>
    <div style="display:flex;gap:8px;justify-content:flex-end"><button class="btn2" data-x id="dCancel">Cancel</button><button class="btn2 pri" id="dGo">Draft the script</button></div>`);
  const words = () => { const sec = +$('#dLen', bg).value, w = sec * pace / 60; $('#dWords', bg).textContent = `About ${Math.round(w)} words at ${pace} a minute (${Math.ceil(w * .9)} to ${Math.floor(w * 1.1)}), in ${Math.max(3, Math.round(sec / 12))} to ${Math.max(7, Math.round(sec / 6))} lines.`; };
  words(); rangeLive('dLen', () => {}); $('#dLen', bg).addEventListener('input', words);
  $('#dArc', bg).addEventListener('click', (e) => { const b = e.target.closest('button'); if (!b) return; arc = b.dataset.v; $$('#dArc button', bg).forEach((x) => x.classList.toggle('on', x === b)); });
  $('#dBrief', bg).focus();
  const go = $('#dGo', bg), locks = () => $$('input, textarea, #dArc button', bg);
  go.onclick = async () => {
    const brief = $('#dBrief', bg).value.trim();
    if (!brief) { toast('Say what the reel shows'); $('#dBrief', bg).focus(); return; }
    const name = fresh ? $('#dName', bg).value.trim() : S.reel;
    if (fresh && !/^[a-z0-9][a-z0-9_-]{0,60}$/.test(name)) { toast('A reel name is lowercase letters, digits, - and _'); return; }
    const rev = $('#dRevise', bg);
    const ask = { reel: name, brief, arc, seconds: +$('#dLen', bg).value, pace, tone: $('#dTone', bg).value.trim(), format: S.format, revise: !!(rev && rev.checked) };
    drafting = true; go.disabled = true; go.textContent = 'Drafting…'; $('#dCancel', bg).textContent = 'Hide';
    locks().forEach((x) => { x.disabled = true; }); $('#dRun', bg).hidden = false; $('#dStatus', bg).classList.remove('bad');
    try {
      const res = await runDraft(ask, bg);
      await applyDraft(res, name);
      if (bg.isConnected) bg.remove();
    } catch (e) {
      if (bg.isConnected) { $('#dStatus', bg).textContent = e.message; $('#dStatus', bg).classList.add('bad'); locks().forEach((x) => { x.disabled = false; }); go.disabled = false; go.textContent = 'Try again'; $('#dCancel', bg).textContent = 'Close'; }
      else toast('The draft did not work: ' + e.message);
    } finally { drafting = false; }
  };
}
// Asks the studio for a draft and waits for the job; the dialog shows what Claude Code is doing.
async function runDraft(ask, bg) {
  const show = (status, log) => { if (!bg.isConnected) return; $('#dStatus', bg).textContent = status; $('#dLog', bg).innerHTML = (log || []).slice(-8).map((x) => `<li>${esc(x)}</li>`).join(''); };
  show('Asking Claude Code…');
  if (FIX) {
    await sleep(900);
    show('Fixture: a canned draft stands in for Claude Code', ['Drafting from 4 screens', '1 problem in the first draft; sending it back', 'The second draft keeps 1 problem for you']);
    await sleep(800);
    return clone(FIXTURE.draft);
  }
  const r = await getJson('/api/n/draft', { method: 'POST', body: JSON.stringify(ask) });
  if (!r.ok || !r.body || !r.body.id) throw new Error((r.body && r.body.error) || 'The studio could not start the draft');
  openClaude();
  for (;;) {
    await sleep(1000);
    const j = await getJson('/api/n/job?id=' + encodeURIComponent(r.body.id));
    if (!j.ok || !j.body) throw new Error('The studio lost the draft');
    const a = S.state && S.state.agent, step = a && !a.done && (a.steps || []).slice(-1)[0];
    show(step && step.kind === 'read' ? step.text : 'Claude Code is writing the script…', j.body.log);
    if (j.body.state === 'done') return j.body.result;
    if (j.body.state === 'failed') throw new Error(j.body.error || 'The draft failed');
  }
}
// Puts a draft in the reel as one change that ⌘Z undoes (a new reel is saved as it is).
async function applyDraft(res, name) {
  const spec = clone(res.spec), n = (spec.lines || []).length;
  S.problems = [];
  if (!S.spec) {
    const r = await fetch('/api/spec?name=' + encodeURIComponent(name), { method: 'PUT', body: JSON.stringify(spec) });
    if (!r.ok) throw new Error('Could not save the draft: ' + (await r.text()));
    S.specs = (await getJson('/api/specs')).body || [];
    await loadReel(name);
  } else {
    edit((s) => { Object.keys(s).forEach((k) => delete s[k]); Object.assign(s, spec); });
    S.draftAt = S.undo.length; S.sel = null;
    clearTimeout(saveTimer);
    if (FIX) { S.rough = true; setPlan(roughPlan(S.spec, estimateWords(S.spec))); } else await save();
    afterLoad(); seek(0);
  }
  S.problems = res.problems || [];
  S.draftTarget = res.target ? { seconds: res.target.seconds, pace: res.target.pace } : null;
  setTab('script'); drawInspector();
  const left = S.problems.length;
  toast(`Drafted ${n} lines, ${res.words} words, about ${Math.round(res.seconds)} s${left ? ` · ${left} to put right, shown on their lines` : ''}${S.undo.length ? ' (⌘Z undoes)' : ''}`);
}

/* ---------- The studio's state: jobs, renders, Claude ---------- */
function setStatus(text, busy, bad) { $('#statusText').textContent = text; $('#statusDot').className = 'dot' + (busy ? ' busy' : bad ? ' bad' : ''); }
let lastVersion = null;
async function pollState() {
  if (FIX) return;
  try {
    const r = await getJson('/api/state');
    if (r.ok) {
      const st = r.body, was = S.state; S.state = st;
      liveBoot();
      if (S.mode === 'live' && JSON.stringify((was && was.live) || null) !== JSON.stringify(st.live || null)) { realNow = liveNow(); drawPreviewState(); }
      setStatus(st.job ? st.job + (st.progress != null ? ` · ${Math.round(st.progress * 100)}%` : '') : st.status, !!st.job, /fail/i.test(st.status || ''));
      const bar = $('#jobBar'); bar.hidden = !st.job; bar.classList.toggle('wait', !!st.job && st.progress == null); bar.querySelector('i').style.width = st.progress != null ? st.progress * 100 + '%' : '';
      const a = st.agent; $('#claudeDot').className = 'dot' + (a && !a.done ? ' busy' : a && a.done && !a.ok ? ' bad' : '');
      $('#claudeText').textContent = a && !a.done ? 'Claude Code · working' : 'Claude Code';
      if (claudeWanted) drawClaude();
      if (renderDialog) renderDialog.update(st);
      // A render finished or failed: the preview and the plan may be new.
      if (S.reel && lastVersion != null && (st.version !== lastVersion || (was && was.job && !st.job))) {
        const pv = await getJson(`/api/n/preview?reel=${encodeURIComponent(S.reel)}&format=${S.format}`);
        if (pv.ok) { const fresh = pv.body.exists && !pv.body.stale && !(S.preview && S.preview.url === pv.body.url); S.preview = pv.body; renderingPreview = false; if (fresh && S.mode === 'sketch') toast('Preview rendered: switch to Render to watch it'); drawPreviewState(); syncMedia(true); }
      }
      if (was && was.job === 'Rendering the preview' && !st.job) renderingPreview = false;
      lastVersion = st.version;
    }
  } catch (e) { setStatus('The studio is not answering', false, true); }
  setTimeout(pollState, 1500);
}

/* ---------- The reel menu ---------- */
let reelMenu = null;
function closeReelMenu() { if (reelMenu) { reelMenu.remove(); reelMenu = null; } }
$('#projBtn').addEventListener('click', async () => {
  if (reelMenu) return closeReelMenu();
  if (!FIX) S.specs = (await getJson('/api/specs')).body || S.specs;
  const nar = S.specs.filter((x) => x.spec && Array.isArray(x.spec.lines) && x.spec.lines.length), other = S.specs.filter((x) => !nar.includes(x));
  reelMenu = document.createElement('div'); reelMenu.className = 'menu'; reelMenu.setAttribute('role', 'menu');
  reelMenu.innerHTML = `<h4>Narrated reels</h4>${FIX ? `<button class="on">${esc(S.reel)}<span>fixture</span></button>` : nar.map((x) => `<button data-reel="${esc(x.name)}" class="${x.name === S.reel ? 'on' : ''}">${esc(x.name)}<span>${x.spec.lines.length} lines</span></button>`).join('') || '<p class="note" style="margin:4px 10px">None yet.</p>'}
    ${FIX ? '' : `<button data-new>＋ New narrated reel<span></span></button><button data-rename>Rename this reel…<span>${esc(S.reel || '')}</span></button>`}
    ${other.length ? `<h4>Beats reels · render from the terminal</h4>${other.map((x) => `<p class="note" style="margin:4px 10px" title="dart run blaq_reel render ${esc(x.name)}">${esc(x.name)} <span class="mono">${esc((x.spec && x.spec.pack) || 'beats')}</span></p>`).join('')}` : ''}
    <h4>Finished videos</h4><button data-renders>Every render<span>${FIX ? 'fixture' : 'watch, reveal, clean up'}</span></button>`;
  document.body.appendChild(reelMenu);
  const r = $('#projBtn').getBoundingClientRect(); reelMenu.style.left = Math.max(8, Math.min(innerWidth - reelMenu.offsetWidth - 8, r.left)) + 'px'; reelMenu.style.top = r.bottom + 6 + 'px';
  reelMenu.addEventListener('click', (e) => { const b = e.target.closest('[data-reel]'); if (b) { closeReelMenu(); loadReel(b.dataset.reel); } if (e.target.closest('[data-new]')) { closeReelMenu(); newReel(); } if (e.target.closest('[data-renders]')) { closeReelMenu(); rendersDialog(); } if (e.target.closest('[data-rename]')) { closeReelMenu(); renameReel(); } });
});

/* ---------- Languages and hooks ---------- */
// The reel's own language, its translations (app_reels/specs/<reel>.<lang>.json) and its hooks, from GET /api/n/variants. Choosing one opens it as a reel of its own: promo.fr, promo.hook2.
let varMenu = null;
const reelOf = (id) => String(id || '').split('.')[0];
const langOf = (id) => { const p = String(id || '').split('.'); return p.length > 1 && !/^hook\d+$/.test(p[1]) ? p[1] : null; };
const hookOf = (id) => { const m = /\.hook(\d+)$/.exec(String(id || '')); return m ? +m[1] : null; };
function closeVarMenu() { if (varMenu) { varMenu.remove(); varMenu = null; } }
function drawVariantChip() {
  const b = $('#varBtn'); b.hidden = FIX || !S.reel;
  const l = langOf(S.reel), h = hookOf(S.reel);
  $('#varText').textContent = (l || (S.variants && S.variants.own) || 'en') + (h ? ' · hook ' + h : '');
}
async function loadVariants() {
  const r = await getJson('/api/n/variants?reel=' + encodeURIComponent(S.reel));
  S.variants = r.ok ? r.body : { languages: [], hooks: [] };
  drawVariantChip();
  return S.variants;
}
$('#varBtn').addEventListener('click', async () => {
  if (varMenu) return closeVarMenu();
  const v = await loadVariants(), base = reelOf(S.reel), lang = langOf(S.reel), hook = hookOf(S.reel);
  const at = lang ? base + '.' + lang : base;
  varMenu = document.createElement('div'); varMenu.className = 'menu'; varMenu.setAttribute('role', 'menu');
  const tag = (x) => [x.take ? 'voiced' : 'not voiced', x.current ? '' : '<span class="warn">reel changed</span>', (x.problems || []).length ? `<span class="warn">${x.problems.length} to fix</span>` : '', x.appHasIt ? '' : 'screens stay ' + esc(v.own || 'en')].filter(Boolean).join(' · ');
  varMenu.innerHTML = `<h4>Language</h4>
    <button data-v="${esc(base)}" class="${!lang ? 'on' : ''}">${esc(v.ownName || 'English')}<span>the reel’s own</span></button>
    ${(v.languages || []).map((x) => `<button data-v="${esc(x.id)}" class="${x.lang === lang ? 'on' : ''}">${esc(x.own)} <small style="color:var(--text3)">${esc(x.lang)}</small><span>${tag(x)}</span></button>`).join('')}
    <button data-tr>Translate…<span>with Claude Code</span></button>
    <h4>Opening</h4>
    <button data-v="${esc(at)}" class="${!hook ? 'on' : ''}">As written<span>line 1</span></button>
    ${(v.hooks || []).map((x) => `<button data-v="${esc(x.id)}" class="${x.n === hook ? 'on' : ''}" title="${esc(x.say)}">Hook ${x.n}<span>${esc(x.say.length > 34 ? x.say.slice(0, 33) + '…' : x.say)}</span></button>`).join('') || '<p class="note" style="margin:4px 10px">No hooks: add "hooks" to the spec, or draft them (draft --hooks 3).</p>'}
    <p class="note" style="margin:6px 10px 2px">A hook is previewed, not edited; render them all with <code>render ${esc(base)} --hooks</code>.</p>`;
  document.body.appendChild(varMenu);
  const r = $('#varBtn').getBoundingClientRect(); varMenu.style.left = Math.max(8, Math.min(innerWidth - varMenu.offsetWidth - 8, r.left)) + 'px'; varMenu.style.top = r.bottom + 6 + 'px';
  varMenu.addEventListener('click', (e) => {
    const b = e.target.closest('[data-v]'); if (b) { closeVarMenu(); if (b.dataset.v !== S.reel) loadReel(b.dataset.v); }
    if (e.target.closest('[data-tr]')) { closeVarMenu(); translateDialog(); }
  });
});
addEventListener('pointerdown', (e) => { if (!e.target.closest('.menu') && !e.target.closest('#varBtn')) closeVarMenu(); });
let translating = false;
function translateDialog() {
  if (translating) { toast('Claude Code is already translating'); return; }
  const v = S.variants || {}, base = reelOf(S.reel), have = new Set((v.languages || []).map((x) => x.lang));
  const bg = modal(`<h3>Translate ${esc(base)}<button aria-label="Close" data-x style="color:var(--text3)">✕</button></h3>
    <span class="note">Claude Code translates each line for speech and moves every anchor onto the words its action lands on in that language; the text the screens show is put as the app shows it there. Each language is a file beside the reel: app_reels/specs/${esc(base)}.&lt;lang&gt;.json.</span>
    <div class="vlangs">${(v.suggest || []).map((x) => `<label class="chk" title="${x.kokoro ? 'Kokoro voices it, free' : 'Kokoro cannot voice it: Azure does (a key)'}"><input type="checkbox" value="${esc(x.lang)}"${have.has(x.lang) ? ' data-have' : ''}>${esc(x.name)}${x.kokoro ? '' : ' <small style="color:var(--warn)">Azure</small>'}${have.has(x.lang) ? ' <small style="color:var(--text3)">has it</small>' : ''}</label>`).join('')}</div>
    ${textF('tOther', 'Other languages', '', 'tags, comma between: ko, sv')}
    <label class="chk"><input type="checkbox" id="tForce">Translate again the languages it already has</label>
    <div id="tRun" hidden><div class="lab note" id="tStatus"></div><div class="pbar" style="margin:8px 0"><i style="width:100%;animation:pulse 1.2s ease-in-out infinite"></i></div><ol class="dlog" id="tLog"></ol></div>
    <div style="display:flex;gap:8px;justify-content:flex-end"><button class="btn2" data-x id="tCancel">Cancel</button><button class="btn2 pri" id="tGo">Translate</button></div>`);
  const go = $('#tGo', bg);
  go.onclick = async () => {
    const to = [...$$('.vlangs input:checked', bg).map((x) => x.value), ...$('#tOther', bg).value.split(',').map((x) => x.trim().toLowerCase()).filter(Boolean)];
    if (!to.length) { toast('Pick a language'); return; }
    translating = true; go.disabled = true; go.textContent = 'Translating…'; $('#tCancel', bg).textContent = 'Hide'; $('#tRun', bg).hidden = false;
    const show = (t, log) => { if (!bg.isConnected) return; $('#tStatus', bg).textContent = t; $('#tLog', bg).innerHTML = (log || []).slice(-8).map((x) => `<li>${esc(x)}</li>`).join(''); };
    try {
      const r = await getJson('/api/n/translate', { method: 'POST', body: JSON.stringify({ reel: base, to, force: $('#tForce', bg).checked }) });
      if (!r.ok || !r.body || !r.body.id) throw new Error((r.body && r.body.error) || 'The studio could not start the translation');
      openClaude(); show('Asking Claude Code…');
      let res = null;
      for (;;) {
        await sleep(1000);
        const j = await getJson('/api/n/job?id=' + encodeURIComponent(r.body.id));
        if (!j.ok || !j.body) throw new Error('The studio lost the translation');
        show('Claude Code is translating…', j.body.log);
        if (j.body.state === 'done') { res = j.body.result; break; }
        if (j.body.state === 'failed') throw new Error(j.body.error || 'The translation failed');
      }
      const made = (res.translations || []).filter((x) => !x.skipped);
      const fix = made.reduce((n, x) => n + (x.problems || []).length, 0);
      await loadVariants();
      toast(made.length ? `Translated into ${made.map((x) => x.name).join(', ')}${fix ? ` · ${fix} to fix` : ''}` : 'Nothing new to translate');
      if (bg.isConnected) bg.remove();
      if (made.length) loadReel(base + '.' + made[0].lang);
    } catch (e) {
      if (bg.isConnected) { $('#tStatus', bg).textContent = e.message; go.disabled = false; go.textContent = 'Try again'; $('#tCancel', bg).textContent = 'Close'; }
      else toast('The translation did not work: ' + e.message);
    } finally { translating = false; }
  };
}

/* ---------- The render dialog ---------- */
function modal(html, after) {
  const bg = document.createElement('div'); bg.className = 'modal-bg';
  bg.innerHTML = `<div class="modal" role="dialog" aria-modal="true">${html}</div>`;
  document.body.appendChild(bg);
  bg.addEventListener('click', (e) => { if (e.target === bg || e.target.closest('[data-x]')) { bg.remove(); if (bg.onclose) bg.onclose(); } });
  if (after) after(bg);
  const f = bg.querySelector('button, input, select'); if (f) f.focus();
  return bg;
}
let renderDialog = null;
$('#exportBtn').addEventListener('click', openRender);
function openRender() {
  if (!S.reel) return;
  const chosen = new Set([S.format]); let quality = 'full', level = 'standard';
  const bg = modal(`<h3>Render ${esc(S.reel)}<button aria-label="Close" data-x style="color:var(--text3)">✕</button></h3>
    <div class="fmts">${FORMATS.map((f) => `<button class="fmt${chosen.has(f) ? ' on' : ''}" data-f="${f}" aria-pressed="${chosen.has(f)}"><i style="width:${FMT_BOX[f][0]}px;height:${FMT_BOX[f][1]}px"></i>${FMT_NAME[f]}</button>`).join('')}</div>
    <div class="seg" id="qSeg" style="justify-self:start"><button data-q="quick">Quick</button><button class="on" data-q="full">Full 1080p</button><button data-q="4k" title="3840×2160 on the long side: about 3× the time, 4× the file">4K</button></div>
    <div class="seg" id="lSeg" style="justify-self:start" aria-label="Loudness"><button class="on" data-l="standard" title="-16 LUFS: full on a phone">Standard −16</button><button data-l="social" title="-14 LUFS: where YouTube, Instagram and TikTok play">Social −14</button></div>
    <div class="dopts" id="dOpts" aria-label="Beside each video">
      <label class="irow"><input type="checkbox" id="dChap" checked><span><b>Chapters</b><small>a 0:00 list for YouTube, and in the MP4 for players</small></span></label>
      <label class="irow"><input type="checkbox" id="dThumb" checked><span><b>Poster image</b><small>a sharp JPG from the thumbnail frame, 1280×720 for wide</small></span></label>
      <label class="irow"><input type="checkbox" id="dLoop"><span><b>Loop</b><small>a short silent clip that repeats: WebP, GIF and MP4</small></span></label>
      <div class="drange" id="dRange" hidden>
        <span class="inp"><span class="note">From</span><input type="number" id="dFrom" min="0" step="0.1" aria-label="Loop from, in seconds"><em>s</em></span>
        <span class="inp"><span class="note">to</span><input type="number" id="dTo" min="0" step="0.1" aria-label="Loop to, in seconds"><em>s</em></span>
        <button class="btn2 sm" data-span="sel">Selection</button><button class="btn2 sm" data-span="chapter">First chapter</button>
        <span class="note" id="dMsg"></span>
      </div>
    </div>
    <div><div class="lab note" id="rStatus">${FIX ? 'Fixture: renders run in the studio.' : 'Each format is a job on the render worker, one after another.'}</div><div class="pbar" style="margin-top:8px"><i id="rBar"></i></div></div>
    <div class="sec-t" style="margin:0">Files</div><div class="outs" id="rOuts"><p class="note">Loading…</p></div>
    <div style="display:flex;gap:8px;justify-content:flex-end"><button class="btn2" data-x>Close</button><button class="btn2 pri" id="rGo" ${FIX ? 'disabled' : ''}>Render 1 video</button></div>
    <p class="note">A narrated reel also writes captions (.srt and .vtt) beside each video, and with the boxes above its chapters (.chapters.txt, and in the MP4), a poster image (.jpg) and a loop (-loop.webp, .gif and .mp4). A 4K render is named <code>-4k</code>, beside the 1080p one.</p>`);
  const go = $('#rGo', bg);
  const loopSpan = () => ({ from: parseFloat($('#dFrom', bg).value), to: parseFloat($('#dTo', bg).value) });
  const loopBad = () => {
    if (!$('#dLoop', bg).checked) return '';
    const { from, to } = loopSpan();
    if (!(from >= 0) || !(to > from)) return 'Give a start and an end in seconds';
    if (to - from < 1) return 'A loop needs at least 1 s';
    if (to > L() + 0.001) return `The video is ${L().toFixed(1)} s long`;
    return '';
  };
  const label = () => {
    go.textContent = `Render ${chosen.size} video${chosen.size === 1 ? '' : 's'}`;
    const bad = loopBad(); $('#dMsg', bg).textContent = bad; $('#dMsg', bg).classList.toggle('bad', !!bad);
    go.disabled = FIX || !chosen.size || !!bad;
  };
  // The loop's range starts as the spec's, else the selection, else the first chapter.
  const roundTenth = (x) => Math.round(x * 10) / 10;
  const setSpan = (a, b) => {
    let from = Math.max(0, roundTenth(a)), to = Math.min(L(), roundTenth(b));
    if (to - from < 1) { to = Math.min(L(), from + 1); from = Math.max(0, to - 1); }
    $('#dFrom', bg).value = from; $('#dTo', bg).value = to; label();
  };
  const selectionSpan = () => {
    const s = S.sel, p = S.plan || {};
    if (!s) return null;
    const o = { voice: () => lines()[s.i], words: () => lines()[s.i], scene: () => scenesList()[s.i], look: () => (p.looks || [])[s.i] }[s.type];
    const item = o && o();
    if (item) return [item.s, item.e];
    const a = s.type === 'act' ? (p.actions || [])[s.i] : null;
    return a ? [a.t, a.e || a.t + 3] : null;
  };
  const chapterSpan = () => { const ch = (S.plan && S.plan.chapters) || []; return [0, ch.length > 1 ? ch[1].t : Math.min(L(), 5)]; };
  const specLoop = S.spec && S.spec.loop && typeof S.spec.loop === 'object' ? S.spec.loop : null;
  if (specLoop) { $('#dLoop', bg).checked = true; $('#dRange', bg).hidden = false; setSpan(+specLoop.from, +specLoop.to); }
  else setSpan(...(selectionSpan() || chapterSpan()));
  bg.addEventListener('click', (e) => {
    const f = e.target.closest('.fmt'); if (f) { const k = f.dataset.f; if (chosen.has(k)) chosen.delete(k); else chosen.add(k); f.classList.toggle('on', chosen.has(k)); f.setAttribute('aria-pressed', chosen.has(k)); label(); }
    const q = e.target.closest('#qSeg button'); if (q && !q.disabled) { quality = q.dataset.q; $$('#qSeg button', bg).forEach((x) => x.classList.toggle('on', x === q)); }
    const l = e.target.closest('#lSeg button'); if (l) { level = l.dataset.l; $$('#lSeg button', bg).forEach((x) => x.classList.toggle('on', x === l)); }
    const sp = e.target.closest('[data-span]'); if (sp) { setSpan(...((sp.dataset.span === 'sel' && selectionSpan()) || chapterSpan())); if (sp.dataset.span === 'sel' && !selectionSpan()) toast('Nothing is selected: the first chapter is used'); }
  });
  $('#dLoop', bg).addEventListener('change', () => { $('#dRange', bg).hidden = !$('#dLoop', bg).checked; label(); });
  ['dFrom', 'dTo'].forEach((id) => $('#' + id, bg).addEventListener('input', label));
  const outs = async () => {
    if (FIX) { $('#rOuts', bg).innerHTML = ['say-it-wide.mp4', 'say-it-wide.srt', 'say-it-wide.vtt', 'say-it-wide.chapters.txt', 'say-it-wide.jpg', 'say-it-wide-loop.gif'].map((n) => `<div class="out"><span>${n}</span><em>in the studio</em></div>`).join(''); return; }
    const r = await getJson('/api/n/outputs?reel=' + encodeURIComponent(S.reel));
    const list = (r.body || []);
    $('#rOuts', bg).innerHTML = list.length ? list.map((o) => `<div class="out"><span title="${esc(o.file)}">${/\.jpg$/.test(o.file) ? `<img src="${o.url}?v=${encodeURIComponent(o.modified)}" alt="">` : ''}${esc(o.file)} <em>${o.bytes < 1048576 ? Math.max(1, Math.round(o.bytes / 1024)) + ' KB' : (o.bytes / 1048576).toFixed(1) + ' MB'} · ${new Date(o.modified).toLocaleString()}</em></span><span class="bts"><a class="btn2 sm" href="${o.url}" target="_blank" rel="noopener">View</a><button class="btn2 sm" data-open="${esc(o.file)}">Open</button><button class="btn2 sm" data-reveal="${esc(o.file)}">Reveal</button></span></div>`).join('') : '<p class="note">Nothing rendered yet.</p>';
    $$('[data-open]', bg).forEach((b) => (b.onclick = () => fetch('/api/openfile?file=' + encodeURIComponent(b.dataset.open), { method: 'POST' })));
    $$('[data-reveal]', bg).forEach((b) => (b.onclick = () => fetch('/api/reveal?file=' + encodeURIComponent(b.dataset.reveal), { method: 'POST' })));
  };
  outs();
  let started = false;
  go.onclick = async () => {
    started = true;
    const beside = `&chapters=${$('#dChap', bg).checked ? 1 : 0}&thumbnail=${$('#dThumb', bg).checked ? 1 : 0}&loop=${$('#dLoop', bg).checked ? loopSpan().from + '-' + loopSpan().to : 'off'}`;
    const res = await fetch(`/api/final?reel=${encodeURIComponent(S.reel)}&formats=${[...chosen].join(',')}&quality=${quality}&loudness=${level}${beside}`, { method: 'POST' });
    if (!res.ok) { started = false; const why = await res.json().catch(() => ({})); $('#rStatus', bg).textContent = why.error || 'The studio refused the render'; return; }
    $('#rStatus', bg).textContent = `Queued ${chosen.size} render${chosen.size === 1 ? '' : 's'}`; toast('Rendering: you can close this');
  };
  renderDialog = { update(st) { if (!bg.isConnected) { renderDialog = null; return; } if (!started) return; $('#rStatus', bg).textContent = st.job || st.status; $('#rBar', bg).style.width = st.job ? ((st.progress || 0) * 100) + '%' : '100%'; if (!st.job) { started = false; outs(); } } };
  bg.onclose = () => { renderDialog = null; };
}

/* ---------- Toasts, keys, start ---------- */
let toastT;
function toast(msg) { let t = $('.toast'); if (!t) { t = document.createElement('div'); t.className = 'toast'; t.setAttribute('role', 'status'); document.body.appendChild(t); } t.textContent = msg; t.hidden = false; clearTimeout(toastT); toastT = setTimeout(() => { t.hidden = true; }, 2400); }
$('#addLineB').addEventListener('click', () => S.spec && addLine(lineAt(now())));
$('#delB').addEventListener('click', delSelected);
$('#revoiceB').addEventListener('click', () => { const i = S.sel && (S.sel.type === 'voice' || S.sel.type === 'words') ? S.sel.i : lineAt(now()); revoice(i); });
$('#watchB').addEventListener('click', (e) => { S.watch = !S.watch; e.currentTarget.classList.toggle('on', S.watch); toast(S.watch ? 'In Real, the line you are on renders after each edit' : 'Render lines by hand (R)'); });
function delSelected() {
  if (!S.sel) { toast('Select an action or a line first'); return; }
  if (S.sel.type === 'act') deleteAction(S.sel.i);
  else if ((S.sel.type === 'voice' || S.sel.type === 'words') && lines().length > 1) deleteLine(S.sel.i);
  else toast('That is worked out from the script: change the line or action it comes from');
}
addEventListener('keydown', (e) => {
  if (e.target && e.target.closest && e.target.closest('input, textarea, select, [contenteditable="true"]')) return;
  if (document.querySelector('.modal-bg')) { if (e.key === 'Escape') document.querySelector('.modal-bg').remove(); return; }
  const k = e.key, meta = e.metaKey || e.ctrlKey;
  if (meta && (k === 'z' || k === 'Z')) { e.preventDefault(); undo(); return; }
  if (meta) return;
  if (e.code === 'Space') { e.preventDefault(); playing ? stop() : play(); }
  else if (k === 'ArrowRight') { e.preventDefault(); seek(now() + (e.shiftKey ? 1 : 1 / 30)); }
  else if (k === 'ArrowLeft') { e.preventDefault(); seek(now() - (e.shiftKey ? 1 : 1 / 30)); }
  else if (k === ']') $('#nextB').click();
  else if (k === '[') $('#prevB').click();
  else if (k === 'l' || k === 'L') $('#loopB').click();
  else if (k === 's' || k === 'S') still();
  else if (k === 'c' || k === 'C') copyTime();
  else if (k === 'r' || k === 'R') $('#exportBtn').click();
  else if (k === 'p' || k === 'P') setParts(!S.parts);
  else if (k === 'Backspace' || k === 'Delete') { e.preventDefault(); delSelected(); }
  else if (k === 'Escape') { select(null); ctx.hidden = true; closeReelMenu(); }
});
/* ---------- Real: the renderer's frames and rendered lines ---------- */
// Paused, the preview is the renderer's frame at the playhead, drawn with every saved edit (about a
// second, half size). Playing, it is a rendered line where one is fresh, else the whole preview, else
// the sketch. Frames and lines belong to a version of the spec (S.ver, one per save).
var realNow = { text: '', tone: '', lineB: false, allB: false };
var vidOff = 0, frameTimer = null, frameAsk = 0, frameBusy = false, rangeBusy = null, rangeNext = null, autoLine = false, lastShow = '';
function fkey(t) { return `${S.ver}|${S.format}|${(Math.round(t * 30) / 30).toFixed(3)}`; }
function realSrc(t) {
  const r = S.ranges.find((x) => x.ver === S.ver && x.fmt === S.format && t >= x.from - 1e-3 && t <= x.to - .02);
  if (r) return { url: r.url, off: r.from, fresh: true, range: r };
  const pv = S.preview;
  return pv && pv.exists && pv.url ? { url: pv.url, off: 0, fresh: !pv.stale } : null;
}
function drawReal(t = now()) {
  const img = $('#pvFrame');
  if (S.mode === 'live' && !FIX) {
    // The live preview over the stage; the sketch under it until it has drawn.
    const on = liveShown(), st = liveNow();
    LIVE.el.hidden = !on; video.hidden = true; img.hidden = true;
    ['k-ground', 'k-copy', 'rig', 'k-end'].forEach((c) => { const el = $('.' + c, stage) || $('#' + c); if (el) el.style.visibility = on ? 'hidden' : ''; });
    realNow = st;
    if (on && !S.parts) liveTime(t); else { drawMarks(null); if (on) liveTime(t); }
    drawLiveParts();
    const show = on ? 'live' : 'sketch';
    if (show + st.text !== lastShow) { lastShow = show + st.text; drawPreviewState(); }
    return show;
  }
  LIVE.el.hidden = true;
  let show = 'sketch', st = { text: '', tone: '', lineB: false, allB: false };
  if (S.mode === 'render' && !FIX && !S.parts) {
    const src = realSrc(t), fr = S.frames.get(fkey(t)), url = fr && fr.url, li = lineAt(t) + 1;
    const said = (s2) => (s2.range ? { text: `<b>Rendered</b> · line ${s2.range.i + 1}, every edit in`, tone: 'ok', lineB: false, allB: false } : { text: '<b>Rendered video</b> · every edit in', tone: 'ok', lineB: false, allB: false });
    if (playing && src && src.fresh) { show = 'video'; st = said(src); }
    else if (playing && liveUrl) { show = 'live'; st = { text: `<b>Live</b> · playing the reel as it draws, ${liveFps ? liveFps.toFixed(0) + ' frames a second' : 'starting…'}`, tone: 'ok', lineB: false, allB: false }; if (img.getAttribute('src') !== liveUrl) { img.src = liveUrl; img.dataset.t = liveT; } }
    else if (!playing && url) { show = 'frame'; st = { text: `<b>Live</b> · ${t.toFixed(2)} s, every edit in`, tone: 'ok', lineB: false, allB: false }; if (img.getAttribute('src') !== url) { img.src = url; img.dataset.t = t; } }
    else if (!playing && src && src.fresh) { show = 'video'; st = said(src); }
    else if (!playing && img.getAttribute('src') && Math.abs((+img.dataset.t || 0) - t) < .05) { show = 'frame-old'; st = { text: frameBusy ? `<b>Drawing the real frame</b> with your change…` : '', tone: frameBusy ? 'busy' : '', lineB: false, allB: false }; }
    else st = { text: S.state && S.state.renderer === false && S.state.frames === false ? '<b>Starting the live preview</b>: the first frame waits for the app to build, about half a minute after the studio starts' : '<b>Drawing the frame…</b>', tone: 'busy', lineB: false, allB: false };
    if (show === 'video' && video.dataset.src !== src.url) { video.dataset.src = src.url; vidOff = src.off; video.src = src.url; video.load(); }
  }
  video.hidden = show !== 'video';
  img.hidden = !(show.startsWith('frame') || show === 'live');
  img.classList.toggle('old', show === 'frame-old');
  ['k-ground', 'k-copy', 'rig', 'k-end'].forEach((c) => { const el = $('.' + c, stage) || $('#' + c); if (el) el.style.visibility = show === 'sketch' ? '' : 'hidden'; });
  realNow = st;
  if (show === 'frame') { marksHeld = false; drawMarks((S.frames.get(fkey(t)) || {}).marks); } else if (show !== 'frame-old') { marksHeld = false; drawMarks(null); }
  if (show + st.text !== lastShow) { lastShow = show + st.text; drawPreviewState(); }
  return show;
}
// Asks for the frame at the playhead once it rests: only the newest ask is drawn.
function wantFrame(now_) {
  if (FIX || S.mode !== 'render' || playing || S.parts || !S.reel || !S.plan) return;
  clearTimeout(frameTimer);
  const t = now(), src = realSrc(t);
  // Paused, a frame is wanted even over a fresh render: it carries the marks to pick.
  if (S.frames.has(fkey(t))) { drawReal(t); return; }
  // Right after a save the frame is asked for at once; a scrub asks as the playhead slows.
  if (now_ === true) askFrame(); else frameTimer = setTimeout(askFrame, 60);
}
async function askFrame() {
  if (playing || (saveTimer && S.dirty)) return; // playing shows video; a save brings its own frame
  const t = Math.round(now() * 30) / 30, key = fkey(t), id = ++frameAsk, ver = S.ver;
  frameBusy = true; drawReal(); drawPreviewState();
  const r = await getJson('/api/n/frame', { method: 'POST', body: JSON.stringify({ reel: S.reel, format: S.format, t }) });
  if (id === frameAsk) frameBusy = false;
  if (r.ok && r.body && r.body.ok) {
    S.frames.set(key, { url: r.body.url, marks: r.body.marks || [] });
    if (S.frames.size > 160) S.frames.delete(S.frames.keys().next().value);
    // With the eye on, the line just edited renders moving once its frame is in.
    if (autoLine && ver === S.ver && !playing) { autoLine = false; clearTimeout(autoTimer); autoTimer = setTimeout(() => { if (!playing && !S.dirty && ver === S.ver && !rangeBusy) renderLine(lineAt(now()), true); }, 2500); }
  } else if (r.body && !r.body.superseded && id === frameAsk) toast((r.body && r.body.error) || 'The real frame failed: see the log');
  if (!playing) renderAt(now());
  drawPreviewState();
}
// Renders line i (a little before it to the next line's start) moving, soft and silent.
async function renderLine(i, auto) {
  if (FIX) { toast('Fixture: lines render in the studio'); return; }
  const ls = lines(); if (!ls.length || i == null) return;
  i = clamp(i, 0, ls.length - 1);
  if (rangeBusy) { rangeNext = i; return; }
  const ln = ls[i], nx = ls[i + 1];
  const from = Math.max(0, ln.s - .3), to = Math.min(L(), nx ? nx.s + .25 : L());
  rangeBusy = { i, from, to, ver: S.ver }; drawPreviewState();
  if (!auto) toast(`Rendering line ${i + 1} moving`);
  const r = await getJson('/api/n/range', { method: 'POST', body: JSON.stringify({ reel: S.reel, format: S.format, from, to, label: `line ${i + 1}` }) });
  const job = rangeBusy; rangeBusy = null;
  if (r.ok && r.body && r.body.ok) {
    S.ranges = S.ranges.filter((x) => !(x.fmt === S.format && x.from < r.body.to && x.to > r.body.from));
    S.ranges.push({ i, from: r.body.from, to: r.body.to, url: r.body.url, ver: job.ver, fmt: S.format });
    if (!auto) toast(`Line ${i + 1} rendered in ${(r.body.seconds || 0).toFixed(1)} s: press play`);
  } else if (!auto) toast((r.body && r.body.error) || 'Could not render it: see the log');
  renderAt(now()); drawPreviewState();
  if (rangeNext != null) { const n = rangeNext; rangeNext = null; renderLine(n, true); }
}
video.addEventListener('ended', () => { if (playing) renderAt(now()); });

/* ---------- The live preview: the real reel, drawn in the page ---------- */
// The app's reels built for the web (app_reels/live.dart), in a frame over the
// stage. The page posts the spec as it is edited, unsaved edits and all, and the
// time as it moves; the frame draws the reel at that moment, with the app's own
// screens, and says where the marked pieces landed.
var LIVE = { el: $('#pvLive'), build: 0, up: false, loaded: false, loading: false, fps: 0, sentSpec: '', sentT: -1, err: null, warned: '' };
function liveState() { return (S.state && S.state.live) || null; }
function liveAvailable() { const l = liveState(); return !FIX && !!(l && l.ready); }
function liveShown() { return S.mode === 'live' && LIVE.loaded && !LIVE.err; }
function livePost(m) { if (LIVE.up && LIVE.el.contentWindow) LIVE.el.contentWindow.postMessage(JSON.stringify(m), '*'); }
// Opens the live build in the frame, again when a new build is made.
function liveBoot() {
  const l = liveState(); if (FIX || !l || !l.ready) return;
  if (LIVE.build === l.build && LIVE.el.getAttribute('src')) return;
  LIVE.build = l.build; LIVE.up = false; LIVE.loaded = false; LIVE.sentSpec = ''; LIVE.sentT = -1; LIVE.err = null;
  LIVE.el.src = `/live/index.html?root=${encodeURIComponent(l.root)}&b=${l.build}`;
}
// The reel as the page holds it: built in the frame and swapped onto its stage.
function liveLoad(force) {
  if (!LIVE.up || !S.reel || !S.spec) return;
  const key = JSON.stringify([S.reel, S.format, S.spec]);
  if (!force && key === LIVE.sentSpec) return;
  LIVE.sentSpec = key; LIVE.loading = true; LIVE.sentT = -1; LIVE.err = null;
  livePost({ blaq: 'load', reel: S.reel, format: S.format, spec: S.spec, t: now() });
  drawPreviewState();
}
let liveSpecTimer = 0;
function liveSpecChanged() { clearTimeout(liveSpecTimer); liveSpecTimer = setTimeout(() => liveLoad(false), 40); }
// The playhead, every frame while playing; paused, with the marks asked for.
function liveTime(t) {
  if (!LIVE.loaded || S.mode !== 'live') return;
  if (playing && Math.abs(t - LIVE.sentT) < 1e-4) return;
  LIVE.sentT = t;
  livePost({ blaq: 'time', t, marks: !playing });
  if (S.parts && !playing) livePost({ blaq: 'parts' });
}
// Parts on the live preview: the named widgets of the screen showing, where the
// live stage draws them; click one to give it a move, as on the sketch.
function liveMovesOn(p) {
  const id = partsScreen();
  return (S.plan.actions || []).map((a, i) => [a, i]).filter(([a]) => a.part && ['tap', 'focus', 'lift', 'type', 'move'].includes(a.kind) && (lines()[a.line] || {}).screen === id && partIs(p, a.part)).map(([, i]) => i);
}
function drawLiveParts() {
  const layer = $('#livePartsLayer'), on = S.parts && liveShown() && !playing;
  layer.hidden = !on;
  if (!on) { layer.innerHTML = ''; return; }
  const ps = (LIVE.parts || []).slice().sort((a, b) => b.stage[2] * b.stage[3] - a.stage[2] * a.stage[3]);
  LIVE.partsShown = ps;
  layer.innerHTML = ps.map((p, j) => {
    const used = liveMovesOn(p), r = p.stage;
    const lab = used.length ? used.map((i) => `${S.plan.actions[i].kind} · line ${S.plan.actions[i].line + 1}`).join(' · ') : partLabel(p);
    return `<button class="pt${used.length ? ' used' : ''}" data-lp="${j}" style="left:${r[0] * 100}%;top:${r[1] * 100}%;width:${r[2] * 100}%;height:${r[3] * 100}%" title="${esc(partLabel(p))}" aria-label="${esc(partLabel(p))}"><b>${esc(lab)}</b></button>`;
  }).join('');
}
$('#livePartsLayer').addEventListener('pointerdown', (e) => { if (e.target.closest('.pt')) e.stopPropagation(); });
$('#livePartsLayer').addEventListener('click', (e) => {
  const b = e.target.closest('.pt'); if (!b) return; e.stopPropagation();
  const p = (LIVE.partsShown || [])[+b.dataset.lp]; if (!p) return;
  const id = partsScreen(), key = partKey(p), a = selAction(), li = lineForParts(id), items = [];
  if (S.pickKind && li != null) { const k = S.pickKind; S.pickKind = null; addMoveOnLine(li, k, key); return; }
  const usedBy = liveMovesOn(p);
  if (usedBy.length) { select('act', usedBy[0], { seek: false }); toast(`${usedBy.length > 1 ? `${usedBy.length} moves use it: ` : ''}editing the ${S.plan.actions[usedBy[0]].kind} on line ${S.plan.actions[usedBy[0]].line + 1}`); return; }
  if (a && ['tap', 'focus', 'lift', 'move'].includes(a.kind)) items.push([`Use it for the selected ${a.kind}`, `line ${a.line + 1}`, '', () => setActionValue(a, a.kind === 'tap' && a.press ? { ...key, press: true } : key)], ['hr']);
  if (li != null) {
    items.push(['Lift it', `line ${li + 1}`, '', () => addMoveOnLine(li, 'lift', key)],
      ['Move it in 3D', `line ${li + 1}`, '', () => addMoveOnLine(li, 'move', { ...key, z: 80, for: 0.8 })],
      ['Focus on it', `line ${li + 1}`, '', () => addMoveOnLine(li, 'focus', key)],
      ['Tap it', `line ${li + 1}`, '', () => addMoveOnLine(li, 'tap', key)],
      ['Press it for real', `line ${li + 1}`, '', () => addMoveOnLine(li, 'tap', { ...key, press: true })]);
  } else items.push(['No line is on this screen', '', '', null]);
  items.push(['hr'], ['Copy how a spec names it', '', '', () => navigator.clipboard && navigator.clipboard.writeText(JSON.stringify(key)).then(() => toast('Copied'))]);
  openMenu(e, items);
});
function liveNow() {
  const l = liveState(), off = (text, tone = '') => ({ text, tone, lineB: false, allB: false });
  if (LIVE.err) return off(`<b>The live preview could not draw this</b>: ${esc(LIVE.err)}`, 'bad');
  if (!l) return off('<b>Starting the studio…</b>', 'busy');
  if (l.state === 'off' && !l.ready) return off(`<b>No live preview</b>: ${esc(l.error || 'the app cannot build one')}`, 'warn');
  if (!LIVE.loaded) {
    if (l.state === 'failed' && !l.ready) return off(`<b>The live preview did not build</b>: ${esc((l.error || '').split('\n')[0])}`, 'bad');
    return off(l.ready ? '<b>Starting the live preview…</b>' : '<b>Building the live preview</b>: the app compiles for the browser, about a minute the first time', 'busy');
  }
  const extra = l.state === 'building' ? ' · rebuilding with your code change' : l.state === 'failed' ? ' · your last code change did not build' : '';
  return off(`<b>Live</b> · ${playing && LIVE.fps ? Math.round(LIVE.fps) + ' fps' : 'the real reel'}, every edit in${extra}`, LIVE.loading || l.state === 'building' ? 'busy' : l.state === 'failed' ? 'warn' : 'ok');
}
addEventListener('message', (e) => {
  if (!LIVE.el.contentWindow || e.source !== LIVE.el.contentWindow) return;
  let m; try { m = JSON.parse(e.data); } catch (_) { return; }
  switch (m.blaq) {
    case 'ready': LIVE.up = true; LIVE.err = null; liveLoad(true); break;
    case 'loaded':
      LIVE.loaded = true; LIVE.loading = false; LIVE.err = null;
      if (S.mode === 'render' && !S.modeChosen) { S.mode = 'live'; setFormat(S.format, false); }
      LIVE.sentT = -1; renderAt(now()); drawPreviewState();
      break;
    case 'marks': if (liveShown() && !playing && !S.parts) drawMarks(m.marks); break;
    case 'parts': LIVE.parts = m.parts; drawLiveParts(); break;
    case 'perf': LIVE.fps = m.fps; if (playing && liveShown()) { realNow = liveNow(); drawPreviewState(); } break;
    case 'warn': if (LIVE.warned !== m.message) { LIVE.warned = m.message; toast(m.message); } break;
    case 'error': LIVE.err = m.message; LIVE.loading = false; renderAt(now()); drawPreviewState(); break;
  }
});

/* ---------- Live play: the renderer's frames, one after another, while the clock runs ---------- */
var liveUrl = null, liveT = 0, liveFps = 0, liveRun = 0;
async function livePlay() {
  if (FIX || S.mode !== 'render') return;
  const run = ++liveRun, started = performance.now(); let n = 0;
  while (playing && run === liveRun) {
    const src = realSrc(now());
    if (src && src.fresh) { await new Promise((r) => setTimeout(r, 120)); continue; } // a fresh render plays itself
    const t = Math.round(now() * 30) / 30;
    const r = await getJson('/api/n/frame', { method: 'POST', body: JSON.stringify({ reel: S.reel, format: S.format, t, scale: .34 }) });
    if (!playing || run !== liveRun) break;
    if (r.ok && r.body && r.body.ok) { liveUrl = r.body.url; liveT = t; n++; liveFps = n / ((performance.now() - started) / 1000); }
    else await new Promise((res) => setTimeout(res, 150));
  }
}

/* ---------- Parts: the screen's named parts, and moves on them ---------- */
function setParts(on) {
  S.parts = !!on; $('#partsT').classList.toggle('on', S.parts);
  // Parts opens on its own inspector; a move already picked stays picked.
  if (S.parts && !(S.sel && S.sel.type === 'act')) S.sel = { type: 'parts', i: 0 };
  if (!S.parts && S.sel && S.sel.type === 'parts') S.sel = null;
  partsShown = ''; renderAt(now()); drawPreviewState();
  if (!S.parts) wantFrame();
  markSel(); drawInspector();
}
$('#partsT').addEventListener('click', () => setParts(!S.parts));
function partsScreen() { const sc = scenesList()[sceneIndexAt(now())]; return sc && sc.screen !== 'end' ? sc.screen : null; }
function sameBox(a, b) { return !!(a && b && a.length === 4 && b.length === 4 && a.every((v, k) => Math.abs(v - b[k]) < 1e-4)); }
var partsShown = '';
function drawParts() {
  const layer = $('#partsLayer');
  if (!S.parts || !S.plan) { layer.hidden = true; partsShown = ''; return; }
  const id = partsScreen(), s = id && screenOf(id);
  const used = (S.plan.actions || []).filter((a) => a.part && ['tap', 'focus', 'lift', 'type', 'move'].includes(a.kind) && (lines()[a.line] || {}).screen === id);
  const sa = selAction(), key = `${id}|${used.map((a) => a.kind + a.line + JSON.stringify(a.part)).join()}|${sa ? sa.kind + sa.line : ''}`;
  if (key === partsShown) return; partsShown = key;
  layer.hidden = !s;
  if (!s) { layer.innerHTML = ''; return; }
  const order = (s.parts || []).map((p, j) => [p, j, partRect(s, p)]).sort((a, b) => b[2][2] * b[2][3] - a[2][2] * a[2][3]);
  layer.innerHTML = order.map(([p, j, r]) => {
    const us = used.filter((a) => sameBox(partBox(id, a.part), r));
    const lab = us.length ? us.map((a) => `${a.kind} · line ${a.line + 1}`).join(' · ') : partLabel(p);
    return `<button class="pt${us.length ? ' used' : ''}" data-p="${j}" style="left:${r[0] * 100}%;top:${r[1] * 100}%;width:${r[2] * 100}%;height:${r[3] * 100}%" title="${esc(partLabel(p))}${us.length ? ' · ' + esc(lab) : ''}" aria-label="${esc(partLabel(p))}"><b>${esc(lab)}</b></button>`;
  }).join('');
}
// The line a move on this screen goes on: the selected one, the one at the playhead, or its first.
function lineForParts(id) {
  const on = (k) => (lines()[k] || {}).screen === id;
  const sel = S.sel && (S.sel.type === 'voice' || S.sel.type === 'words') ? S.sel.i : null;
  if (sel != null && on(sel)) return sel;
  const at = lineAt(now()); if (at != null && on(at)) return at;
  const k = lines().findIndex((_, n) => on(n)); return k < 0 ? null : k;
}
$('#partsLayer').addEventListener('pointerdown', (e) => { if (e.target.closest('.pt')) e.stopPropagation(); });
$('#partsLayer').addEventListener('contextmenu', (e) => { const b = e.target.closest('.pt'); if (!b) return; e.preventDefault(); partMenu(e, +b.dataset.p); });
$('#partsLayer').addEventListener('click', (e) => {
  const b = e.target.closest('.pt'); if (!b) return; e.stopPropagation();
  const id = partsScreen(), sc = screenOf(id), p = sc && sc.parts[+b.dataset.p]; if (!p) return;
  const key = partKey(p), a = selAction(), li = lineForParts(id), items = [];
  if (S.pickKind && li != null) { const k = S.pickKind; S.pickKind = null; addMoveOnLine(li, k, key); return; }
  // A part a move already uses: open that move to edit it (right-click for the menu).
  const usedBy = movesOnPart(id, sc, p);
  if (usedBy.length && e.type === 'click') { select('act', usedBy[0], { seek: false }); toast(`${usedBy.length > 1 ? `${usedBy.length} moves use it: ` : ''}editing the ${S.plan.actions[usedBy[0]].kind} on line ${S.plan.actions[usedBy[0]].line + 1}`); return; }
  if (a && ['tap', 'focus', 'lift', 'move'].includes(a.kind)) items.push([`Use it for the selected ${a.kind}`, `line ${a.line + 1}`, '', () => setActionValue(a, a.kind === 'tap' && a.press ? { ...key, press: true } : key)], ['hr']);
  if (li != null) {
    items.push([`Lift it`, `line ${li + 1}`, '', () => addMoveOnLine(li, 'lift', key)],
      [`Move it in 3D`, `line ${li + 1}`, '', () => addMoveOnLine(li, 'move', { ...key, z: 80, for: 0.8 })],
      [`Focus on it`, `line ${li + 1}`, '', () => addMoveOnLine(li, 'focus', key)],
      [`Tap it`, `line ${li + 1}`, '', () => addMoveOnLine(li, 'tap', key)],
      [`Press it for real`, `line ${li + 1}`, '', () => addMoveOnLine(li, 'tap', { ...key, press: true })]);
  } else items.push(['No line is on this screen', '', '', null]);
  items.push(['hr'], ['Copy how a spec names it', '', '', () => navigator.clipboard && navigator.clipboard.writeText(JSON.stringify(key)).then(() => toast('Copied'))]);
  openMenu(e, items);
});

/* ---------- Parts: where they come from, and every move on them ---------- */
var autoTimer = null;
// The moves (indexes into the plan's actions) that use part p of screen id.
function movesOnPart(id, sc, p) {
  const r = partRect(sc, p);
  return (S.plan.actions || []).map((a, i) => [a, i]).filter(([a]) => a.part && ['tap', 'focus', 'lift', 'type', 'move'].includes(a.kind) && (lines()[a.line] || {}).screen === id && sameBox(partBox(id, a.part), r)).map(([, i]) => i);
}
function partMenu(e, j) {
  const id = partsScreen(), sc = screenOf(id), p = sc && sc.parts[j]; if (!p) return;
  const key = partKey(p), li = lineForParts(id), used = movesOnPart(id, sc, p);
  const items = used.map((ai) => { const a = S.plan.actions[ai]; return [`Edit its ${a.kind}`, `line ${a.line + 1}`, '', () => select('act', ai, { seek: false })]; });
  if (used.length) items.push(['hr']);
  if (li != null) items.push(['Lift it', `line ${li + 1}`, '', () => addMoveOnLine(li, 'lift', key)], ['Move it in 3D', `line ${li + 1}`, '', () => addMoveOnLine(li, 'move', { ...key, z: 80, for: 0.8 })], ['Focus on it', `line ${li + 1}`, '', () => addMoveOnLine(li, 'focus', key)], ['Tap it', `line ${li + 1}`, '', () => addMoveOnLine(li, 'tap', key)], ['Press it for real', `line ${li + 1}`, '', () => addMoveOnLine(li, 'tap', { ...key, press: true })]);
  openMenu(e, items);
}
// The Parts inspector: the screen's named widgets, the moves on each, and adding one.
function partsInspector(b) {
  const id = partsScreen(), sc = id && screenOf(id);
  hdr('var(--c-act)', 'Parts', sc ? `${sc.label || id} · ${(sc.parts || []).length}` : 'no screen here');
  if (!sc) { b.innerHTML = '<p class="note" style="margin-top:12px">Move the playhead onto a screen to see its parts.</p>'; return; }
  const li = lineForParts(id);
  b.innerHTML = `<p class="note" style="margin:10px 0">The named widgets on the <b>${esc(sc.label || id)}</b> screen, read from the app's own screen as the kit stages it (<span class="mono">${esc(id)}</span>). A move on a line lifts, focuses or taps one${li != null ? `; new ones go on line ${li + 1}, the one on this screen at the playhead` : ''}.</p>
    <div style="display:grid;gap:8px">${(sc.parts || []).map((p, j) => {
      const used = movesOnPart(id, sc, p);
      return `<div class="prow" data-prow="${j}"><div class="ph"><b>${esc(p.text ? String(p.text).slice(0, 40) : p.name)}</b><small>${esc(p.name)}</small></div><div class="pm">${used.map((ai) => { const a = S.plan.actions[ai]; return `<button data-editact="${ai}" title="Edit it: motion, timing, which word">${esc(a.kind)} · line ${a.line + 1} · “${esc(a.anchor.length > 18 ? a.anchor.slice(0, 16) + '…' : a.anchor)}”</button>`; }).join('')}${li != null ? ['lift', 'focus', 'tap'].map((k) => `<button class="add" data-addmove="${k}" data-part="${j}">+ ${k}</button>`).join('') : ''}</div></div>`;
    }).join('') || '<p class="note">The catalogue names no parts on this screen.</p>'}</div>`;
  $$('[data-editact]', b).forEach((x) => x.addEventListener('click', () => select('act', +x.dataset.editact, { seek: false })));
  $$('[data-addmove]', b).forEach((x) => x.addEventListener('click', () => { const p = sc.parts[+x.dataset.part]; addMoveOnLine(li, x.dataset.addmove, partKey(p)); }));
  $$('[data-prow]', b).forEach((x) => {
    x.addEventListener('mouseenter', () => { const pt = $(`#partsLayer .pt[data-p="${x.dataset.prow}"]`); if (pt) pt.classList.add('hl'); });
    x.addEventListener('mouseleave', () => { $$('#partsLayer .pt.hl').forEach((pt) => pt.classList.remove('hl')); });
  });
}
// An intro line's words, typed in place on the timeline.
function editIntroLineInPlace(c, k) {
  const o = (S.spec && S.spec.open) || {}, lns = Array.isArray(o.lines) ? o.lines : []; if (k >= lns.length) return;
  const r = c.getBoundingClientRect(), inp = document.createElement('input');
  inp.className = 'wedit'; inp.value = lns[k]; inp.setAttribute('aria-label', `Intro line ${k + 1}, {braces} for the accent`);
  inp.style.left = Math.max(8, Math.min(innerWidth - 420, r.left)) + 'px'; inp.style.top = (r.top + r.height / 2 - 15) + 'px'; inp.style.width = Math.max(380, Math.min(720, r.width)) + 'px';
  document.body.appendChild(inp); inp.focus(); inp.select();
  let done = false;
  const finish = (keep) => { if (done) return; done = true; const v = inp.value.trim(); inp.remove(); if (keep && v !== lns[k]) edit((s) => { s.open = s.open || {}; const l = [...(s.open.lines || [])]; if (v) l[k] = v; else l.splice(k, 1); s.open.lines = l; }); };
  inp.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') { ev.preventDefault(); finish(true); } else if (ev.key === 'Escape') { ev.preventDefault(); finish(false); } });
  inp.addEventListener('blur', () => finish(true));
}

/* ---------- Editing on the timeline ---------- */
function isReading() { return !!(S.spec && S.spec.timing === 'read'); }
function holdOf(i) { return +((specLine(i) || {}).hold || 0); }
var tipEl = null;
function tlTip(e, text) {
  if (!e) { if (tipEl) { tipEl.remove(); tipEl = null; } return; }
  if (!tipEl) { tipEl = document.createElement('div'); tipEl.className = 'tl-tip'; document.body.appendChild(tipEl); }
  tipEl.textContent = text; tipEl.style.left = (e.clientX + 14) + 'px'; tipEl.style.top = (e.clientY - 30) + 'px';
}
// Pacing: drag a line's right edge to set the pause after it (0 to 8 s, in tenths).
// A scene's right edge: how long its screen stays. What ends it decides what the drag sets: the
// pause after its last line when the next line brings the next screen, the go's own `delay` when a
// word sends it, or the end card's `hold`.
function sceneEnder(i) {
  const sc = S.plan.scenes[i], next = S.plan.scenes[i + 1];
  if (!sc) return null;
  // The end card's hold counts from its start: the drag starts from how long it runs now.
  if (!next) return sc.screen === 'end' ? { kind: 'end', now: Math.round(Math.max(+((S.spec.end || {}).hold) || 0, sc.e - sc.s) * 10) / 10 } : null;
  const go = (S.plan.actions || []).find((a) => a.kind === 'go' && a.screen === next.screen && Math.abs(a.t - next.s) < .05) || (S.plan.actions || []).filter((a) => a.kind === 'go' && a.t <= next.s + .05).pop();
  if (!go) return null;
  if (go.implicit || go.anchor == null) return go.line > 0 ? { kind: 'hold', line: go.line - 1, now: holdOf(go.line - 1) } : null;
  const v = (((specLine(go.line) || {}).do || {})[go.anchor] || {}).go;
  // A word sends it: the go waits, and the line's pause grows by as much, so the next line still
  // starts on the next screen.
  return { kind: 'delay', go, value: v, now: v && typeof v === 'object' ? +v.delay || 0 : 0, line: go.line, hold: holdOf(go.line) };
}
function startSceneTrim(e, i) {
  e.preventDefault(); e.stopPropagation();
  const sc = S.plan.scenes[i], how = sceneEnder(i);
  if (!how) { toast('This scene ends with the reel: its length follows the lines'); return; }
  const el = $(`#lanes .clip.scene[data-i="${i}"]`), next = $(`#lanes .clip.scene[data-i="${i + 1}"]`), chip = $(`#lanes .txc[data-tx="${i + 1}"]`);
  const x0 = e.clientX, w0 = el.offsetWidth, l1 = next ? next.offsetLeft : 0, w1 = next ? next.offsetWidth : 0, c0 = chip ? chip.offsetLeft : 0;
  const len = sc.e - sc.s;
  let v = how.now;
  el.classList.add('trimming'); document.body.classList.add('sizing', 'cols');
  const mv = (ev) => {
    const dx = (ev.clientX - x0) / PX;
    v = Math.round(clamp(how.now + dx, 0, how.kind === 'end' ? 20 : 8) * 10) / 10;
    const d = (v - how.now) * PX;
    el.style.width = Math.max(6, w0 + d) + 'px';
    if (next) { next.style.left = l1 + d + 'px'; next.style.width = Math.max(6, w1) + 'px'; }
    if (chip) chip.style.left = c0 + d + 'px';
    tlTip(ev, `${sc.screen === 'end' ? 'End card' : esc(sc.label || screenLabel(sc.screen))}: ${(len + v - how.now).toFixed(1)} s on screen`);
    seek(Math.min(L(), sc.e + v - how.now - .05));
  };
  const up = () => {
    removeEventListener('pointermove', mv); removeEventListener('pointerup', up); tlTip(null);
    el.classList.remove('trimming'); document.body.classList.remove('sizing', 'cols');
    if (Math.abs(v - how.now) < .05) { drawTimeline(); return; }
    if (how.kind === 'hold') setLine(how.line, 'hold', v || '');
    else if (how.kind === 'end') edit((s) => { s.end = s.end || {}; if (v) s.end.hold = v; else delete s.end.hold; });
    else {
      const old = how.value, base = old && typeof old === 'object' ? { ...old } : { screen: old };
      if (v) base.delay = v; else delete base.delay;
      const hold = Math.max(0, Math.round((how.hold + v - how.now) * 10) / 10);
      edit((s) => {
        const d = doOf(s, how.go.line, how.go.anchor); d.go = Object.keys(base).length === 1 ? base.screen : base;
        const l = s.lines[how.go.line]; if (hold) l.hold = hold; else delete l.hold;
      });
    }
    toast(`${sc.screen === 'end' ? 'End card' : sc.label || screenLabel(sc.screen)}: ${(len + v - how.now).toFixed(1)} s on screen`);
  };
  addEventListener('pointermove', mv); addEventListener('pointerup', up);
}
function startHoldDrag(e, i) {
  e.preventDefault(); e.stopPropagation();
  const x0 = e.clientX, h0 = holdOf(i), els = $$(`#lanes .clip[data-i="${i}"]`).filter((c) => c.matches('.voice, .words')), w0 = els.map((c) => c.offsetWidth);
  let h = h0; document.body.classList.add('sizing', 'cols');
  const mv = (ev) => {
    h = Math.round(clamp(h0 + (ev.clientX - x0) / PX, 0, 8) * 10) / 10;
    els.forEach((c, k) => { c.style.width = Math.max(6, w0[k] + (h - h0) * PX) + 'px'; let tl = c.querySelector('.tail'); if (!tl) { tl = document.createElement('b'); tl.className = 'tail'; c.insertBefore(tl, c.querySelector('.grip')); } tl.style.width = h * PX + 'px'; });
    tlTip(ev, `Pause after line ${i + 1}: ${h.toFixed(1)} s`);
  };
  const up = () => {
    removeEventListener('pointermove', mv); removeEventListener('pointerup', up);
    document.body.classList.remove('sizing', 'cols'); tlTip(null);
    if (Math.abs(h - h0) >= .05) { setLine(i, 'hold', h || ''); toast(h ? `Line ${i + 1}: ${h.toFixed(1)} s pause after it` : `Line ${i + 1}: no pause after it`); }
    else drawTimeline();
  };
  addEventListener('pointermove', mv); addEventListener('pointerup', up);
}
// Moves: drag a move along the Actions track onto another [anchor], in any line.
function startActDrag(e, i) {
  const a = (S.plan.actions || [])[i]; if (!a) return;
  const x0 = e.clientX, cands = [];
  lines().forEach((ln, li) => (ln.anchors || []).forEach((an) => cands.push({ line: li, anchor: an.label, t: an.s })));
  let ghost = null, target = null;
  const mv = (ev) => {
    if (!ghost && Math.abs(ev.clientX - x0) < 5) return;
    if (!ghost) {
      document.body.classList.add('sizing', 'cols');
      ghost = document.createElement('div'); ghost.className = 'act ghost'; ghost.innerHTML = '<i></i><span></span>';
      $(`#lanes .lane[data-k="${isMotion(a.kind) ? 'motion' : 'act'}"]`).appendChild(ghost);
      const el = $(`#lanes [data-type="act"][data-i="${i}"]`); if (el) el.classList.add('dragging');
    }
    const t = tFromEvent(ev); target = null;
    cands.forEach((c) => { if (!target || Math.abs(c.t - t) < Math.abs(target.t - t)) target = c; });
    if (!target) return;
    ghost.style.left = (target.t - .08) * PX + 'px';
    ghost.querySelector('span').textContent = `${a.kind} → “${target.anchor}”`;
    tlTip(ev, `${a.kind}: line ${target.line + 1}, on “${target.anchor}”`);
  };
  const up = () => {
    removeEventListener('pointermove', mv); removeEventListener('pointerup', up); tlTip(null);
    document.body.classList.remove('sizing', 'cols');
    if (!ghost) return;
    ghost.remove(); const el = $(`#lanes [data-type="act"][data-i="${i}"]`); if (el) el.classList.remove('dragging');
    if (target && (target.line !== a.line || target.anchor !== a.anchor)) moveAction(a, target.line, target.anchor);
  };
  addEventListener('pointermove', mv); addEventListener('pointerup', up);
}
// An action's own settings in spec s, as an object (a bare form is opened up).
function actOpts(s, a) {
  const d = doOf(s, a.line, a.anchor); let v = d[a.kind];
  if (v === true || v == null) v = {};
  else if (typeof v === 'string') v = { text: v };
  else if (Array.isArray(v)) v = { box: v };
  d[a.kind] = v; return v;
}
// What an action aims at, in a few words.
function actAim(a) { return a.part ? (a.part.text || a.part.type || '') : a.kind === 'type' || a.kind === 'hear' || a.kind === 'pill' || a.kind === 'tip' ? (a.text || '') : a.box || a.at ? 'a box' : ''; }
// The kinds whose end is their own `hold`.
const TRIM = new Set(['lift', 'pill', 'tip', 'orbit', 'camera', 'lens', 'move']);
// Drags an action's end (how long it holds) or a lift's start (how long it waits after its word).
function startActTrim(e, i, side) {
  const a = (S.plan.actions || [])[i], el = $(`#lanes .abar[data-i="${i}"]`); if (!a || !el) return;
  e.preventDefault(); e.stopPropagation();
  const x0 = e.clientX, end0 = a.e != null ? a.e : a.t + .7, base = a.t - (+a.delay || 0);
  // A motion's bar runs on to its rest, and its hold counts from when it has arrived.
  const motion = isMotion(a.kind), go = +a.for || 1, tail = motion && !a.stay ? +a.back || go : 0;
  let moved = false, val = null;
  document.body.classList.add('sizing', 'cols');
  const mv = (ev) => {
    const dx = ev.clientX - x0; if (!moved && Math.abs(dx) < 3) return; moved = true;
    if (side === 'r') {
      const e2 = Math.max(a.t + (motion ? go : .3), end0 + dx / PX); val = r2(e2 - a.t - (motion ? go : 0));
      el.style.width = Math.max(16, (e2 + tail - a.t) * PX - 2) + 'px';
      tlTip(ev, motion ? `${a.kind}: holds ${val.toFixed(2)} s once there` : `${a.kind}: up for ${val.toFixed(2)} s`); seek(e2 - .04);
    } else {
      const t2 = clamp(a.t + dx / PX, base, end0 - .3); val = r2(t2 - base);
      el.style.left = t2 * PX + 'px'; el.style.width = Math.max(16, (end0 + tail - t2) * PX - 2) + 'px';
      tlTip(ev, `${a.kind}: ${val.toFixed(2)} s after its word`); seek(t2 + .25);
    }
  };
  const up = () => {
    removeEventListener('pointermove', mv); removeEventListener('pointerup', up); tlTip(null);
    document.body.classList.remove('sizing', 'cols');
    if (!moved || val == null) return;
    edit((s) => { const o = actOpts(s, a); if (side === 'r') o.hold = val; else if (val > .005) o.delay = val; else delete o.delay; });
    S.pendingAct = { line: a.line, anchor: a.anchor, kind: a.kind };
    toast(side === 'r' ? (motion ? `${a.kind}: holds ${val.toFixed(2)} s once there` : `${a.kind}: up for ${val.toFixed(2)} s`) : `${a.kind}: ${val.toFixed(2)} s after its word`);
  };
  addEventListener('pointermove', mv); addEventListener('pointerup', up);
}

/* ---------- Media: logos and pictures over the reel ---------- */
// The spec's pictures and clips (not 3D hero clips, which come from their own scenes), with their places in it.
function specMedia() { const m = (S.spec || {}).media; return (Array.isArray(m) ? m : []).map((x, i) => ({ m: x, i })).filter(({ m }) => m && (m.image || m.frames)); }
function mediaName(m) { const p = String(m.image || m.frames || ''); const last = p.split('/').pop() || 'picture'; return m.frames && /^logo-/.test(last) ? last.replace(/^logo-/, '').replace(/-ink$/, ' · dark').replace(/-paper$/, ' · light') : last; }
function mediaThumb(m) {
  const p = String(m.image || m.frames || '');
  let r = /(?:^|\/)app_reels\/media\/brand\/(logo-[a-z0-9_-]+)$/.exec(p); if (r) return `/catalogue/${r[1]}.png`;
  r = /(?:^|\/)app_reels\/media\/([^/]+\.(?:png|jpe?g|webp))$/i.exec(p); if (r) return `/media/${r[1]}`;
  return '';
}
async function loadBin() { const r = await getJson('/api/media'); S.bin = r.ok ? r.body : { logos: [], files: [] }; if (S.tab === 'media') drawLib(); }
async function uploadPicture(file) {
  if (FIX) { toast('Fixture: pictures are kept in the studio'); return null; }
  const r = await fetch('/api/media?name=' + encodeURIComponent(file.name), { method: 'POST', body: file });
  if (!r.ok) { toast('Could not keep ' + file.name); return null; }
  const got = await r.json(); await loadBin(); toast(`${got.name} is in app_reels/media/`); return got;
}
// A picture or logo onto the frame at (fx, fy), fractions of it, from the playhead for three seconds.
async function addMediaAt(item, fx, fy) {
  if (FIX || !S.spec) return;
  let entry = null, w = 0, h = 0;
  if (item.kind === 'logo') {
    const r = await getJson('/api/media/brand?id=' + encodeURIComponent(item.id), { method: 'POST' });
    if (!r.ok) { toast((r.body && r.body.error) || 'Could not use that logo'); return; }
    entry = { frames: r.body.frames, fps: r.body.fps, loop: false, move: 'none' }; w = r.body.w; h = r.body.h;
  } else {
    const f = ((S.bin || {}).files || []).find((x) => x.path === item.id) || item.file;
    if (!f) return;
    entry = { image: f.path, move: 'pop' }; w = f.w; h = f.h;
    if (!w || !h) { const im = await new Promise((res) => { const i2 = new Image(); i2.onload = () => res(i2); i2.onerror = () => res(null); i2.src = f.url; }); if (im) { w = im.naturalWidth; h = im.naturalHeight; } }
  }
  const [fw, fh] = FMT_BOX[S.format] || [16, 9], bw = item.kind === 'logo' ? 34 : 42;
  const bh = w && h ? bw * (h / w) * (fw / fh) : bw;
  const at = r2(clamp(now(), 0, L() - .3));
  entry = { ...entry, box: [r1(clamp(fx * 100 - bw / 2, -20, 100)), r1(clamp(fy * 100 - bh / 2, -20, 100)), r1(bw), r1(bh)], at, until: r2(Math.min(L(), at + 3)) };
  let idx = 0;
  edit((s) => { s.media = Array.isArray(s.media) ? s.media : s.media ? [s.media] : []; s.media.push(entry); idx = s.media.length - 1; });
  S.sel = { type: 'media', i: idx }; drawTimeline(); drawInspector(); if (S.tab === 'media') drawLib();
  toast(`${mediaName(entry)} added at ${at.toFixed(2)} s: drag it on the frame, or its clip on the Media track`);
}
function setMedia(i, fn) { edit((s) => { const m = s.media && s.media[i]; if (m) fn(m); }); drawTimeline(); }
function deleteMedia(i) { edit((s) => { s.media.splice(i, 1); if (!s.media.length) delete s.media; }); S.sel = null; drawTimeline(); drawInspector(); if (S.tab === 'media') drawLib(); toast('Removed: ⌘Z brings it back'); }
// Moves a picture's clip in time, or trims one of its ends.
function startMediaDrag(e, i, side) {
  const m = ((S.spec || {}).media || [])[i], el = $(`#lanes .clip.media[data-i="${i}"]`); if (!m || !el) return;
  e.preventDefault();
  const x0 = e.clientX, a0 = +m.at || 0, u0 = m.until != null ? +m.until : L();
  let moved = false, a = a0, u = u0;
  document.body.classList.add('sizing', 'cols');
  const mv = (ev) => {
    const dt = (ev.clientX - x0) / PX; if (!moved && Math.abs(ev.clientX - x0) < 3) return; moved = true;
    if (side === 'm') { a = clamp(a0 + dt, 0, L() - (u0 - a0)); u = a + (u0 - a0); }
    else if (side === 'l') a = clamp(a0 + dt, 0, u0 - .3);
    else u = clamp(u0 + dt, a0 + .3, L());
    el.style.left = a * PX + 'px'; el.style.width = Math.max(6, (u - a) * PX - 3) + 'px';
    tlTip(ev, `${mediaName(m)}: ${a.toFixed(2)}–${u.toFixed(2)} s`); seek(side === 'r' ? u - .05 : a + .3);
  };
  const up = () => {
    removeEventListener('pointermove', mv); removeEventListener('pointerup', up); tlTip(null);
    document.body.classList.remove('sizing', 'cols');
    if (!moved) { seek(a0 + .3); return; }
    setMedia(i, (x) => { x.at = r2(a); x.until = r2(u); });
  };
  addEventListener('pointermove', mv); addEventListener('pointerup', up);
}
const MEDIA_MOVES = [['none', 'Still'], ['pop', 'Pop'], ['rise', 'Rise'], ['float', 'Float'], ['drift', 'Drift'], ['zoom', 'Zoom'], ['spin', 'Spin']];
function mediaInspector(b, i) {
  const m = ((S.spec || {}).media || [])[i];
  if (!m) { S.sel = null; return reelInspector(b); }
  hdr('var(--c-media)', m.frames ? 'Logo' : 'Picture', mediaName(m));
  const th = mediaThumb(m);
  b.innerHTML = `${th ? `<div class="field"><div class="media-pv${/paper|light/.test(mediaName(m)) ? ' light' : ''}"><img src="${esc(th)}" alt=""></div></div>` : ''}
    <div class="two"><div class="field"><div class="lab">From</div><div class="inp mono"><input type="number" id="mAt" min="0" step="0.05" value="${(+m.at || 0).toFixed(2)}" aria-label="From, in seconds"><em>s</em></div></div><div class="field"><div class="lab">Until</div><div class="inp mono"><input type="number" id="mUntil" min="0" step="0.05" value="${m.until != null ? (+m.until).toFixed(2) : ''}" placeholder="the end" aria-label="Until, in seconds"><em>s</em></div></div></div>
    <div class="field"><div class="lab">Comes in</div>${optsRow('mMove', MEDIA_MOVES, m.move || 'none')}</div>
    <div class="field"><div class="lab">Where</div>${optsRow('mBehind', [['', 'In front'], ['behind', 'Behind the screens']], m.behind ? 'behind' : '')}</div>
    <div class="field"><div class="lab">Fit in its box</div>${optsRow('mFit', [['contain', 'Whole'], ['cover', 'Fill, cropped'], ['fill', 'Stretch']], m.fit || 'contain')}</div>
    ${rangeF('mOp', 'Opacity', Math.round((m.opacity != null ? +m.opacity : 1) * 100), '%', 5, 100, 5)}
    <div class="field"><span class="note">Drag it on the frame to place it; its corner resizes it. On the Media track, drag it in time or trim its ends.</span><button class="btn2" id="mDel" style="justify-self:start">Remove it</button></div>`;
  const num = (id, key) => { const el = $('#' + id, b); el.addEventListener('change', () => { const v = parseFloat(el.value); setMedia(i, (x) => { if (Number.isNaN(v)) delete x[key]; else x[key] = r2(Math.max(0, v)); }); }); };
  num('mAt', 'at'); num('mUntil', 'until');
  onOpts('mMove', (v) => { setMedia(i, (x) => { if (v === 'none') delete x.move; else x.move = v; }); drawInspector(); seek((+m.at || 0) + .02); });
  onOpts('mBehind', (v) => { setMedia(i, (x) => { if (v) x.behind = true; else delete x.behind; }); drawInspector(); });
  onOpts('mFit', (v) => { setMedia(i, (x) => { if (v === 'contain') delete x.fit; else x.fit = v; }); drawInspector(); });
  const op = $('#mOp', b); op.addEventListener('input', () => { op.previousElementSibling.querySelector('span').textContent = op.value + '%'; });
  op.addEventListener('change', () => setMedia(i, (x) => { const v = +op.value / 100; if (v >= 1) delete x.opacity; else x.opacity = v; }));
  $('#mDel', b).onclick = () => deleteMedia(i);
}
// The frame takes drops: a logo or picture from the bin, or pictures from the computer.
function stageDropAt(e) { const r = stage.getBoundingClientRect(); return [clamp((e.clientX - r.left) / r.width, 0, 1), clamp((e.clientY - r.top) / r.height, 0, 1)]; }
$('#pvStage').addEventListener('dragover', (e) => { if (FIX || !S.spec) return; const t = e.dataTransfer.types; if (t.includes('application/x-blaq-media') || t.includes('Files')) { e.preventDefault(); e.dataTransfer.dropEffect = 'copy'; stage.classList.add('drop'); } });
$('#pvStage').addEventListener('dragleave', (e) => { if (!e.relatedTarget || !$('#pvStage').contains(e.relatedTarget)) stage.classList.remove('drop'); });
$('#pvStage').addEventListener('drop', async (e) => {
  stage.classList.remove('drop');
  const d = e.dataTransfer.getData('application/x-blaq-media'), files = [...(e.dataTransfer.files || [])].filter((f) => /^image\/(png|jpeg|webp)$/.test(f.type));
  if (!d && !files.length) return;
  e.preventDefault();
  const [fx, fy] = stageDropAt(e);
  if (d) { await addMediaAt(JSON.parse(d), fx, fy); return; }
  for (const [n, f] of files.entries()) { const got = await uploadPicture(f); if (got) await addMediaAt({ kind: 'file', id: got.path, file: got }, clamp(fx + n * .04, 0, 1), clamp(fy + n * .04, 0, 1)); }
});

/* ---------- Transitions: how each scene arrives ---------- */
const TXS = [['push', 'Push', 'The next screen slides in from the right, as a phone does'], ['morph', 'Morph', 'The phone folds into a shape that opens as the next screen'], ['zoomThrough', 'Zoom through', 'The screen grows past the camera as the next comes up'], ['cut', 'Cut', 'Straight from one to the next'], ['fly', 'Fly', 'One take: the camera flies to the next screen']];
const TXN = { push: 'Push', morph: 'Morph', zoomThrough: 'Zoom', cut: 'Cut', fly: 'Fly' };
// The screen change that brings scene i: a go in the script, or a line naming its screen.
function cutOf(i) { const sc = S.plan.scenes[i]; return (S.plan.actions || []).find((a) => a.kind === 'go' && a.screen === sc.screen && Math.abs(a.t - sc.s) < .06) || null; }
function viaName(sc) { return sc.screen === 'end' ? (sc.via === 'morph' ? 'Morph' : 'Card') : TXN[sc.via || 'push'] || sc.via; }
// Whether the reel sets scene i's transition itself, rather than its look.
function viaOwn(i) {
  const sc = S.plan.scenes[i]; if (!S.spec || !sc) return false;
  if (sc.screen === 'end') return S.spec.end && typeof S.spec.end === 'object' && typeof S.spec.end.morph === 'boolean';
  const a = cutOf(i); if (!a) return false;
  const ln = specLine(a.line) || {};
  if (a.implicit) return !!ln.via;
  const d = (ln.do || {})[a.anchor] || {};
  return d.via != null || (d.go && typeof d.go === 'object' && d.go.via != null);
}
function setVia(i, via) {
  const sc = S.plan.scenes[i];
  if (sc.screen === 'end') {
    edit((s) => { s.end = s.end && typeof s.end === 'object' ? s.end : {}; if (via === '') delete s.end.morph; else s.end.morph = via === 'morph'; });
    return true;
  }
  const a = cutOf(i); if (!a) { toast('This screen change is not in the script yet: save, then try again'); return false; }
  edit((s) => {
    if (a.implicit) { const ln = s.lines[a.line]; if (via) ln.via = via; else delete ln.via; return; }
    const d = doOf(s, a.line, a.anchor);
    let g = d.go;
    if (d.via != null) { g = { screen: typeof g === 'string' ? g : g.screen, via: d.via }; delete d.via; }
    if (typeof g === 'string') g = { screen: g };
    if (via) g.via = via; else delete g.via;
    d.go = Object.keys(g).length === 1 ? g.screen : g;
  });
  return true;
}
var txOpen = null, txPop = null, stopAtT = null;
function closeTxPop() { if (txPop) { txPop.remove(); txPop = null; } if (txOpen != null) { txOpen = null; $$('#lanes .txc.sel').forEach((c) => c.classList.remove('sel')); } }
// Plays the stretch around a moment: a transition, as it now happens.
function previewSpan(a, b) { stop(); seek(Math.max(0, a)); stopAtT = Math.min(L(), b); play(); }
function openTxPop(i, chip) {
  closeTxPop();
  const sc = S.plan.scenes[i], prev = S.plan.scenes[i - 1], end = sc.screen === 'end';
  const cur = end ? (sc.via === 'morph' ? 'morph' : 'cut') : sc.via || 'push', own = viaOwn(i);
  const opts = end ? [['morph', 'Morph', 'The phone folds into the end card'], ['cut', 'Card', 'The end card comes in on its own']] : TXS;
  txOpen = i; chip.classList.add('sel');
  txPop = document.createElement('div'); txPop.className = 'txpop'; txPop.setAttribute('role', 'dialog'); txPop.setAttribute('aria-label', 'Transition');
  txPop.innerHTML = `<div class="txh"><span>${esc(prev ? prev.label : 'Intro')} <em>→</em> ${esc(sc.label)}</span><button data-x aria-label="Close">✕</button></div>
    <div class="txg">${opts.map(([k, n, d]) => `<button class="txo${own && k === cur ? ' on' : ''}" data-k="${k}" title="${esc(d)}"><span class="txm tm-${k === 'zoomThrough' ? 'zoom' : end && k === 'cut' ? 'fade' : k}"><i class="a"></i><i class="b"></i></span>${n}</button>`).join('')}</div>
    <button class="txdef${own ? '' : ' on'}" data-k="">The look's own · ${esc(viaName(sc))}</button>
    <p class="note">Each choice plays here as soon as you make it.</p>`;
  document.body.appendChild(txPop);
  const r = chip.getBoundingClientRect(), w = txPop.offsetWidth, h = txPop.offsetHeight;
  txPop.style.left = clamp(r.left + r.width / 2 - w / 2, 8, innerWidth - w - 8) + 'px';
  txPop.style.top = (r.top - h - 10 > 8 ? r.top - h - 10 : r.bottom + 10) + 'px';
  $('[data-x]', txPop).onclick = closeTxPop;
  $$('[data-k]', txPop).forEach((b) => b.addEventListener('click', () => {
    if (!setVia(i, b.dataset.k)) return;
    $$('[data-k]', txPop).forEach((x) => x.classList.toggle('on', x === b));
    // The live preview has the edit at once; give it a moment to build, then play the change.
    setTimeout(() => previewSpan(sc.s - 1, sc.s + 1.2), 450);
  }));
  previewSpan(sc.s - 1, sc.s + 1.2);
}
addEventListener('pointerdown', (e) => { if (txPop && !txPop.contains(e.target) && !e.target.closest('.txc')) closeTxPop(); }, true);
addEventListener('keydown', (e) => { if (e.key === 'Escape' && txPop) closeTxPop(); });

function moveAction(a, line, anchor) {
  const there = ((specLine(line) || {}).do || {})[anchor] || {};
  if (there[a.kind] !== undefined) { toast(`“${anchor}” already has a ${a.kind}`); return; }
  edit((s) => { const from = doOf(s, a.line, a.anchor), v = from[a.kind]; delete from[a.kind]; tidyDo(s.lines[a.line]); doOf(s, line, anchor)[a.kind] = v; });
  S.sel = null; S.pendingAct = { line, anchor, kind: a.kind };
  toast(`${(KINDS[a.kind] || [a.kind])[0]} moved to “${anchor}”${line !== a.line ? `, line ${line + 1}` : ''}`);
}
// Words: double-click a line on the timeline and type; [brackets] mark where moves land.
function editWordsInPlace(i) {
  const c = $(`#lanes .clip.words[data-i="${i}"]`), ln = specLine(i); if (!c || !ln) return;
  select('words', i, { seek: false });
  const r = c.getBoundingClientRect(), inp = document.createElement('input');
  inp.className = 'wedit'; inp.value = ln.say || ''; inp.setAttribute('aria-label', `Line ${i + 1}: the words, with [brackets] where moves land`);
  inp.style.left = Math.max(8, Math.min(innerWidth - 420, r.left)) + 'px'; inp.style.top = (r.top + r.height / 2 - 15) + 'px';
  inp.style.width = Math.max(380, Math.min(720, r.width)) + 'px';
  document.body.appendChild(inp); inp.focus(); inp.select();
  let done = false;
  const finish = (keep) => { if (done) return; done = true; const v = inp.value.trim(); inp.remove(); if (keep && v && v !== ln.say) setSay(i, v); };
  inp.addEventListener('keydown', (ev) => { if (ev.key === 'Enter') { ev.preventDefault(); finish(true); } else if (ev.key === 'Escape') { ev.preventDefault(); finish(false); } });
  inp.addEventListener('blur', () => finish(true));
}
// A move on line li: on the [anchor] at the playhead, else its first free one; a line with no anchor
// becomes one whole anchor. value is the target (a part), or the kind's default to place by hand.
function addMoveOnLine(li, kind, value) {
  const ln = specLine(li); if (!ln) return;
  const an = anchorsOf(ln.say), d = ln.do || {}, t = now(), pl = lines()[li];
  const free = an.filter((x) => !(d[x] && d[x][kind] !== undefined));
  const here = pl && (pl.anchors || []).find((x) => t >= x.s - .1 && t <= x.e + .1);
  let anchor = here && free.includes(here.label) ? here.label : free[0];
  if (!an.length) {
    const say = String(ln.say || '').trim(); if (!say) { toast('Write the line first'); return; }
    anchor = say;
    edit((s) => { s.lines[li].say = `[${say}]`; doOf(s, li, say)[kind] = value !== undefined ? value : defaultFor(kind, null, say); });
  } else if (!anchor) { toast(`Every [anchor] of line ${li + 1} already has a ${kind}: bracket more of its words`); return; }
  else edit((s) => { doOf(s, li, anchor)[kind] = value !== undefined ? value : defaultFor(kind, null, anchor); });
  S.pendingAct = { line: li, anchor, kind };
  toast(`${(KINDS[kind] || [kind])[0]} on “${anchor}”${value !== undefined ? '' : ': place it on the phone'}`);
}

/* ---------- Marks: the intro, the end card and the spoken words, on the real frame ---------- */
// The renderer reports where each lands in the frame at the playhead; each is outlined there to pick,
// drag (its place for this format, percent of the frame) and resize (its size), as Classic did.
var MARK_NAMES = { 'open.logo': 'Intro logo', 'open.lines': 'Intro words', 'end.logo': 'End logo', 'end.line': 'End line', 'end.url': 'Address', words: 'Spoken words' };
// The size Glass Layers draws each text at in this format, in a spec's units (80 = a 9:16 beat word).
var FRAME_SIZES = { vertical: [80, 34], portrait: [64, 30], square: [54, 26], wide: [66, 28] };
function textDefault(id) {
  const [w, l] = FRAME_SIZES[S.format] || FRAME_SIZES.vertical, tall = S.format === 'vertical' || S.format === 'portrait';
  return Math.round(id === 'open.lines' ? 80 * (tall ? .6 : .72) : id === 'end.url' ? 80 * l * .42 / w : 80 * l / w);
}
var marksShown = '', marksHeld = false;
function drawMarks(marks) {
  const layer = $('#marksLayer'); marks = marks || [];
  if (marksHeld && !marks.length) return; // a drop waiting for its frame keeps what was dragged
  marksHeld = false;
  const key = JSON.stringify(marks) + '|' + (S.sel && S.sel.type === 'mark' ? S.sel.id : '');
  if (key === marksShown) return; marksShown = key;
  layer.innerHTML = marks.map((m) => `<div class="mk${S.sel && S.sel.type === 'mark' && S.sel.id === m.id ? ' on' : ''}" data-id="${esc(m.id)}" style="left:${m.rect[0] * 100}%;top:${m.rect[1] * 100}%;width:${m.rect[2] * 100}%;height:${m.rect[3] * 100}%" title="${esc(markName(m.id))}: drag to move, the corner to resize"><b>${esc(markName(m.id))}</b><i data-rs></i></div>`).join('');
}
function markName(id) { if (/^media\.\d+$/.test(id)) { const m = ((S.spec || {}).media || [])[+id.split('.')[1]]; return m ? mediaName(m) : 'Picture'; } return MARK_NAMES[id] || id; }
function selectMark(id) { S.sel = { type: 'mark', i: 0, id }; marksShown = ''; markSel(); drawInspector(); drawReal(); }
$('#marksLayer').addEventListener('pointerdown', (e) => {
  const el = e.target.closest('.mk'); if (!el || e.button !== 0) return;
  e.preventDefault(); e.stopPropagation();
  const id = el.dataset.id, resize = !!e.target.closest('[data-rs]');
  if (!(S.sel && S.sel.type === 'mark' && S.sel.id === id)) selectMark(id);
  const live = $(`#marksLayer .mk[data-id="${CSS.escape(id)}"]`) || el, sr = stage.getBoundingClientRect();
  const x0 = e.clientX, y0 = e.clientY, r0 = { l: live.offsetLeft, t: live.offsetTop, w: live.offsetWidth, h: live.offsetHeight };
  let dx = 0, dy = 0, k = 1, moved = false;
  const frameUrl = !$('#pvFrame').hidden && $('#pvFrame').getAttribute('src');
  const carry = () => { // the piece's own pixels, cut from the frame, move with the pointer; its old place is veiled
    if (!frameUrl) return;
    const sz = `${sr.width * k}px ${sr.height * k}px`, pos = `${-r0.l * k}px ${-r0.t * k}px`;
    Object.assign(live.style, { backgroundImage: `url("${frameUrl}")`, backgroundSize: sz, backgroundPosition: pos });
    live.classList.add('carry');
    if (!$('#marksLayer .hole')) $('#marksLayer').insertAdjacentHTML('afterbegin', `<div class="hole" style="left:${r0.l}px;top:${r0.t}px;width:${r0.w}px;height:${r0.h}px"></div>`);
  };
  document.body.classList.add('sizing', resize ? 'rows' : 'cols');
  const mv = (ev) => {
    dx = ev.clientX - x0; dy = ev.clientY - y0;
    if (!moved && Math.abs(dx) + Math.abs(dy) < 4) return;
    if (!moved) carry();
    moved = true; live.classList.add('moving');
    if (resize) { k = clamp(Math.max((r0.w + dx) / r0.w, (r0.h + dy) / r0.h), .2, 5); live.style.width = r0.w * k + 'px'; live.style.height = r0.h * k + 'px'; if (frameUrl) { live.style.backgroundSize = `${sr.width * k}px ${sr.height * k}px`; live.style.backgroundPosition = `${-r0.l * k}px ${-r0.t * k}px`; } tlTip(ev, `${MARK_NAMES[id]}: ×${k.toFixed(2)}`); }
    else { live.style.left = r0.l + dx + 'px'; live.style.top = r0.t + dy + 'px'; tlTip(ev, `${MARK_NAMES[id]}: ${(dx / sr.width * 100).toFixed(1)}%, ${(dy / sr.height * 100).toFixed(1)}%`); }
  };
  const up = () => {
    removeEventListener('pointermove', mv); removeEventListener('pointerup', up); tlTip(null);
    document.body.classList.remove('sizing', 'rows', 'cols');
    if (!moved) return;
    // The moved piece stays where it was put, carrying its pixels, until the next real frame replaces it.
    marksHeld = true;
    if (resize) scaleMark(id, k); else moveMark(id, dx / sr.width * 100, dy / sr.height * 100);
  };
  addEventListener('pointermove', mv); addEventListener('pointerup', up);
});
function r1(v) { return Math.round(v * 10) / 10; }
function r2(v) { return Math.round(v * 100) / 100; }
function isLogoMark(id) { return id === 'open.logo' || id === 'end.logo'; }
// The object that holds a mark's settings in spec s, made if missing.
function markObj(s, id) {
  const sec = (k) => (s[k] = s[k] && typeof s[k] === 'object' ? s[k] : {});
  if (id === 'open.logo') return sec('open');
  if (id === 'end.logo') return sec('end');
  if (id === 'open.lines') { const o = sec('open'); return (o.words = o.words || {}); }
  if (id === 'end.line') { const o = sec('end'); return (o.lineWords = o.lineWords || {}); }
  if (id === 'end.url') { const o = sec('end'); return (o.urlWords = o.urlWords || {}); }
  return (s.words = s.words || {});
}
function markGet(id) { const s = JSON.parse(JSON.stringify(S.spec || {})); return markObj(s, id); }
function placeOf(o, id) { const k = isLogoMark(id) ? 'logoPlaces' : 'places'; o[k] = o[k] || {}; return (o[k][S.format] = o[k][S.format] || {}); }
function saveNow() { if (!FIX && S.dirty) { clearTimeout(saveTimer); save(); } }
function moveMark(id, dx, dy) {
  if (/^media\.\d+$/.test(id)) { const i = +id.split('.')[1]; edit((s) => { const m = s.media[i], b = m.box || [0, 0, 100, 100]; m.box = [r1(b[0] + dx), r1(b[1] + dy), b[2], b[3]]; }); saveNow(); toast(`${markName(id)} moved`); return; }
  edit((s) => { const p = placeOf(markObj(s, id), id); p.dx = r1((p.dx || 0) + dx); p.dy = r1((p.dy || 0) + dy); });
  saveNow();
  toast(`${MARK_NAMES[id]} moved (${S.format})`);
}
function scaleMark(id, k) {
  if (/^media\.\d+$/.test(id)) { const i = +id.split('.')[1]; edit((s) => { const m = s.media[i], b = m.box || [0, 0, 100, 100]; m.box = [b[0], b[1], r1(clamp(b[2] * k, 2, 200)), r1(clamp(b[3] * k, 2, 200))]; }); saveNow(); toast(`${markName(id)} resized`); return; }
  edit((s) => {
    const o = markObj(s, id);
    if (isLogoMark(id)) o.logoScale = r2(clamp((o.logoScale || 1) * k, .3, 2.5));
    else if (id === 'words') o.scale = r2(clamp((o.scale || 1) * k, .3, 4));
    else o.size = Math.round(clamp((o.size || textDefault(id)) * k, 10, 200));
  });
  saveNow();
  toast(`${MARK_NAMES[id]} resized`);
}
function setMark(id, key, v) { edit((s) => { const o = markObj(s, id); if (v === '' || v == null) delete o[key]; else o[key] = v; }); }
function setMarkPlace(id, key, v) { edit((s) => { const p = placeOf(markObj(s, id), id); if (v === '' || v == null || Number.isNaN(v)) delete p[key]; else p[key] = v; }); }
function resetMarkPlace(id) { edit((s) => { const o = markObj(s, id), k = isLogoMark(id) ? 'logoPlaces' : 'places'; if (o[k]) { delete o[k][S.format]; if (!Object.keys(o[k]).length) delete o[k]; } }); }
// X/Y in percent of the frame for this format, and a way back to where the look puts it.
function placeFields(id) {
  const o = markGet(id), p = ((isLogoMark(id) ? o.logoPlaces : o.places) || {})[S.format] || {};
  return `<div class="field"><div class="lab">Place <span>${esc(S.format)} · % of the frame</span></div><div class="xy"><div class="inp"><input type="number" step="0.5" id="mkX-${id}" value="${p.dx ?? 0}" aria-label="Across"></div><div class="inp"><input type="number" step="0.5" id="mkY-${id}" value="${p.dy ?? 0}" aria-label="Down"></div><button class="btn2 sm" id="mkR-${id}">Reset</button></div><span class="note">Or drag it on the real frame.</span></div>`;
}
function wirePlace(id) {
  on(`mkX-${id}`, 'change', (e) => setMarkPlace(id, 'dx', r1(+e.target.value)));
  on(`mkY-${id}`, 'change', (e) => setMarkPlace(id, 'dy', r1(+e.target.value)));
  on(`mkR-${id}`, 'click', () => resetMarkPlace(id));
}
// A text's style, as Classic set it: size, weight, colour, accent, width, plate.
function textFields(id) {
  const o = markGet(id), p = (o.places || {})[S.format] || {};
  return `${rangeF(`tS-${id}`, 'Size', o.size || textDefault(id), '', 10, 200, 1)}
    <div class="field"><div class="lab">Weight</div>${sel1(`tW-${id}`, [['', "The look's"], ['400', 'Regular'], ['500', 'Medium'], ['600', 'Semibold'], ['700', 'Bold'], ['800', 'Extra bold'], ['900', 'Black']], o.weight || '', 'Weight')}</div>
    <div class="field"><div class="lab">Colour</div><div class="swatch"><input type="color" id="tC-${id}" value="${esc(o.color || '#17181A')}" aria-label="Colour"><button class="btn2 sm" id="tCr-${id}">${o.color ? "The look's" : "Using the look's"}</button>${id !== 'end.url' ? `<input type="color" id="tA-${id}" value="${esc(o.accent || '#FFD97A')}" aria-label="Accent"><button class="btn2 sm" id="tAr-${id}">Accent: the look's</button>` : ''}</div></div>
    ${rangeF(`tWd-${id}`, 'Width', p.width || 90, '%', 20, 100, 1)}
    <div class="field"><div class="lab">Plate</div>${optsRow(`tP-${id}`, [['', "The look's"], ['none', 'None'], ['soft', 'Soft'], ['solid', 'Solid']], o.plate || '')}</div>
    ${placeFields(id)}`;
}
function wireText(id) {
  rangeLive(`tS-${id}`, (v) => setMark(id, 'size', +v));
  on(`tW-${id}`, 'change', (e) => setMark(id, 'weight', e.target.value ? +e.target.value : ''));
  on(`tC-${id}`, 'change', (e) => setMark(id, 'color', e.target.value.toUpperCase()));
  on(`tCr-${id}`, 'click', () => setMark(id, 'color', ''));
  on(`tA-${id}`, 'change', (e) => setMark(id, 'accent', e.target.value.toUpperCase()));
  on(`tAr-${id}`, 'click', () => setMark(id, 'accent', ''));
  rangeLive(`tWd-${id}`, (v) => setMarkPlace(id, 'width', +v));
  onOpts(`tP-${id}`, (v) => setMark(id, 'plate', v));
  wirePlace(id);
}
// A logo: which, its size, where, and whether it zooms in.
function logoFields(id, cur) {
  const o = markGet(id), logos = Object.keys((S.catalogue && S.catalogue.logos) || {});
  return `<div class="field"><div class="lab">Logo</div>${sel1(`lgS-${id}`, [['none', 'None'], ...logos.map((x) => [x, x])], cur, 'Logo')}</div>
    ${rangeF(`lgZ-${id}`, 'Size', o.logoScale || 1, '×', .3, 2.5, .05)}
    <div class="field"><label class="toggle${o.entrance === 'zoom' ? ' on' : ''}" id="lgE-${id}"><span class="sw"></span>Zooms in as it arrives</label></div>
    ${placeFields(id)}`;
}
function wireLogo(id, sec) {
  on(`lgS-${id}`, 'change', (e) => edit((s) => { s[sec] = s[sec] || {}; s[sec].logo = e.target.value === 'none' ? null : e.target.value; }));
  rangeLive(`lgZ-${id}`, (v) => setMark(id, 'logoScale', +v === 1 ? '' : +v));
  on(`lgE-${id}`, 'click', () => edit((s) => { s[sec] = s[sec] || {}; if (s[sec].entrance === 'zoom') delete s[sec].entrance; else s[sec].entrance = 'zoom'; }));
  wirePlace(id);
}
// The spoken words, for the whole reel: the look places them; these move and size them per format.
function spokenFields() {
  const o = markGet('words'), p = (o.places || {})[S.format] || {};
  return `${rangeF('swS', 'Size', o.scale || 1, '×', .5, 2.5, .05)}
    <div class="field"><div class="lab">Weight</div>${sel1('swW', [['', "The look's"], ['400', 'Regular'], ['500', 'Medium'], ['600', 'Semibold'], ['700', 'Bold'], ['800', 'Extra bold'], ['900', 'Black']], o.weight || '', 'Weight')}</div>
    ${colourField('text', 'Colour')}
    ${colourField('marker', 'Highlight', true)}
    ${colourField('box', 'Box behind the words', true)}
    ${rangeF('swWd', 'Width', p.width || 90, '%', 20, 100, 1)}
    ${placeFields('words')}
    <span class="note">The look sets where the spoken line sits; these move and size it from there, in <b>words</b>.</span>`;
}
function wireSpoken() {
  rangeLive('swS', (v) => setMark('words', 'scale', +v === 1 ? '' : +v));
  on('swW', 'change', (e) => setMark('words', 'weight', e.target.value ? +e.target.value : ''));
  rangeLive('swWd', (v) => setMarkPlace('words', 'width', +v));
  wirePlace('words');
}
function markInspector(b, id) {
  if (id.startsWith('open.')) return introInspector(b, id);
  if (id.startsWith('end.')) return endInspector(b, id);
  hdr('var(--c-words)', 'Spoken words', `whole reel · ${S.format}`);
  b.innerHTML = spokenFields(); wireSpoken(); wireColours(b);
}
// The intro: its lines, how they arrive, how long, the logo, and every piece's place and style.
function introInspector(b, focus) {
  const o = (S.spec && S.spec.open) || null;
  hdr('var(--accent)', 'Intro', o ? `${(S.plan && S.plan.intro || 0).toFixed(1)} s` : 'none');
  if (!o) {
    b.innerHTML = `<p class="note" style="margin-top:12px">No intro: the reel opens on its first line.</p><div class="field"><div class="two"><button class="btn2 pri" id="introAddB">Add an intro</button><button class="btn2" id="introAiB">Write it with Claude</button></div></div>`;
    on('introAddB', 'click', () => edit((s) => { s.open = { logo: Object.keys((S.catalogue && S.catalogue.logos) || {})[0] || 'mark', lines: [] }; }));
    on('introAiB', 'click', () => aiAction('intro'));
    return;
  }
  const lns = Array.isArray(o.lines) ? o.lines : [];
  const pieces = (S.plan && S.plan.introParts) || [];
  const piecesHtml = pieces.length ? `<div class="field"><div class="lab">On screen <span>click Show to see and drag it</span></div>${pieces.map((q, k) => `<div class="row-item" style="grid-template-columns:minmax(0,1fr) auto"><span><b>${q.kind === 'logo' ? 'The logo' : esc(q.text.replace(/[{}]/g, ''))}</b><small>${q.s.toFixed(1)}–${q.e.toFixed(1)} s${q.kind === 'line' ? ` · line ${q.i + 1} of the intro` : ''}</small></span><button class="btn2 sm" data-showpiece="${k}">Show</button></div>`).join('')}<span class="note">The intro is its own: these lines are written here, not on the timeline's spoken lines, and appear on the Words track in orange.</span></div>` : '';
  b.innerHTML = piecesHtml + `<div class="field"><label for="inL">Lines <span>one a line · {braces} for the accent</span></label><textarea class="textarea" id="inL" spellcheck="true">${esc(lns.join('\n'))}</textarea></div>
    <div class="field"><div class="lab">They arrive</div>${optsRow('inRv', [['', "The look's"], ['words', 'Words'], ['letters', 'Letters'], ['typewriter', 'Typed'], ['fade', 'Fade']], o.reveal || '')}</div>
    ${rangeF('inLen', 'Length', o.length || (S.plan && S.plan.intro) || 3, ' s', 1.2, 12, .1)}
    ${rangeF('inLogoFor', 'The logo holds for', o.logoFor || 2, ' s', .6, 8, .1)}
    <div class="field"><button class="btn2 sm" id="inLenR">Length by its lines</button><button class="btn2 sm" id="introAiB">Write it with Claude</button><span class="note">The lines share the time before the logo; the logo holds its own at the end.</span></div>
    <div class="sec-t">${focus === 'open.lines' ? '▸ ' : ''}The words</div>${textFields('open.lines')}
    <div class="sec-t">${focus === 'open.logo' ? '▸ ' : ''}The logo</div>${logoFields('open.logo', o.logo === null ? 'none' : o.logo || '')}
    <div class="field"><button class="btn2 danger" id="introRmB">Remove the intro</button></div>`;
  on('inL', 'change', (e) => edit((s) => { s.open = s.open || {}; s.open.lines = e.target.value.split('\n').map((x) => x.trim()).filter(Boolean); }));
  onOpts('inRv', (v) => edit((s) => { s.open = s.open || {}; if (v) s.open.reveal = v; else delete s.open.reveal; }));
  rangeLive('inLen', (v) => edit((s) => { s.open = s.open || {}; s.open.length = +v; }));
  on('inLenR', 'click', () => edit((s) => { if (s.open) delete s.open.length; }));
  rangeLive('inLogoFor', (v) => edit((s) => { s.open = s.open || {}; if (+v === 2) delete s.open.logoFor; else s.open.logoFor = +v; }));
  $$('[data-showpiece]', b).forEach((x) => x.addEventListener('click', () => { const q = pieces[+x.dataset.showpiece]; seek((q.s + q.e) / 2); selectMark(q.kind === 'logo' ? 'open.logo' : 'open.lines'); wantFrame(); }));
  on('introAiB', 'click', () => aiAction('intro'));
  on('introRmB', 'click', () => edit((s) => { delete s.open; }));
  wireText('open.lines'); wireLogo('open.logo', 'open');
  if (focus) { const sec = [...$$('.sec-t', b)].find((x) => x.textContent.startsWith('▸')); if (sec) sec.scrollIntoView({ block: 'start' }); }
}
// The end card: its words, the logo, the address, the look, and every piece's place and style.
var GLASS_END = ['clean', 'glass', 'story', 'steps', 'type', 'bleed', 'spot', 'pills', 'words', 'hero'];
function endInspector(b, focus) {
  const end = (S.spec && S.spec.end) || {}, bands = (S.plan && S.plan.looks) || [];
  const lk = end.look || (bands[bands.length - 1] || {}).look || '', glassy = !lk || GLASS_END.includes(lk);
  hdr('var(--c-scene)', 'End card', end.off ? 'off' : lookOf(lk).n);
  const cta = typeof end.cta === 'object' && end.cta ? end.cta.text : end.cta || '';
  b.innerHTML = `${textF('endLineI', 'Closing line', end.line, 'Spend, say it, done.')}
    <div class="field"><label for="endUrlI">Address</label><div class="inp"><input type="text" id="endUrlI" value="${esc(typeof end.url === 'string' ? end.url : '')}" placeholder="${end.url === false ? 'none' : "the kit's address"}"></div><label class="toggle${end.url === false ? '' : ' on'}" id="endUrlT"><span class="sw"></span>Show an address</label></div>
    <div class="field"><div class="lab">Look</div>${sel1('endLookS', lookOpts('Keep the look before'), end.look || '', 'End card look')}<span class="note">A <b>go: "end"</b> action on the last line brings it in.</span></div>
    ${textF('endCtaI', 'Button', cta, 'Get the app (empty: none)')}
    <div class="field"><label class="toggle${end.morph ? ' on' : ''}" id="endMorphT"><span class="sw"></span>The phone folds into the logo</label></div>
    <div class="sec-t">${focus === 'end.logo' ? '▸ ' : ''}The logo</div>${logoFields('end.logo', end.logo === null || end.logo === 'none' ? 'none' : end.logo || 'wordmark')}
    ${glassy ? `<div class="sec-t">${focus === 'end.line' ? '▸ ' : ''}The closing line</div>${textFields('end.line')}
    <div class="sec-t">${focus === 'end.url' ? '▸ ' : ''}The address</div>${textFields('end.url')}
    <div class="sec-t">Behind it</div><div class="field"><label class="toggle${end.fan === false ? '' : ' on'}" id="endFanT"><span class="sw"></span>The reel's screens fanned behind</label></div>${rangeF('endBlur', 'Their blur', end.blur ?? 2, '', 0, 4, .1)}` : `<p class="note">${esc(lookOf(lk).n)} draws its own end card: the closing line's and address's style, the fan and the blur are Glass-card settings. The logo moves and sizes in every look.</p>`}
    <div class="field"><label class="toggle${end.off ? ' on' : ''}" id="endOffT"><span class="sw"></span>No end card</label></div>`;
  on('endLineI', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}), line: e.target.value }; }));
  on('endUrlI', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}) }; if (e.target.value.trim()) s.end.url = e.target.value.trim(); else delete s.end.url; }));
  on('endUrlT', 'click', () => edit((s) => { s.end = { ...(s.end || {}) }; if (s.end.url === false) delete s.end.url; else s.end.url = false; }));
  on('endLookS', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}) }; if (e.target.value) s.end.look = e.target.value; else delete s.end.look; }));
  on('endCtaI', 'change', (e) => edit((s) => { s.end = { ...(s.end || {}) }; if (e.target.value.trim()) s.end.cta = e.target.value.trim(); else delete s.end.cta; }));
  on('endMorphT', 'click', () => edit((s) => { s.end = { ...(s.end || {}) }; if (s.end.morph) delete s.end.morph; else s.end.morph = true; }));
  on('endFanT', 'click', () => edit((s) => { s.end = { ...(s.end || {}) }; if (s.end.fan === false) delete s.end.fan; else s.end.fan = false; }));
  rangeLive('endBlur', (v) => edit((s) => { s.end = { ...(s.end || {}), blur: +v }; }));
  on('endOffT', 'click', () => edit((s) => { s.end = { ...(s.end || {}) }; if (s.end.off) delete s.end.off; else s.end.off = true; }));
  wireLogo('end.logo', 'end');
  if (glassy) { wireText('end.line'); wireText('end.url'); }
  if (focus) { const sec = [...$$('.sec-t', b)].find((x) => x.textContent.startsWith('▸')); if (sec) sec.scrollIntoView({ block: 'start' }); }
}
/* ---------- Colour: one control for each thing that has one ---------- */
// The background, over every look the reel wears (colors.ground), and the spoken
// words' own colour, highlight band and box (words.color, .marker, .plate).
function brandSwatches() {
  const src = (((S.brand || {}).palette || {}).source) || {};
  return [...new Set([src.ink, src.page, src.card, src.accent, '#000000', '#FFFFFF'].filter(Boolean).map((c) => c.toUpperCase()))];
}
function wordsSet(s, key, v) {
  const w = s.words && typeof s.words === 'object' ? s.words : {};
  if (v === '' || v == null) delete w[key]; else w[key] = v;
  if (Object.keys(w).length) s.words = w; else delete s.words;
}
const COLOUR = {
  text: { get: () => ((S.spec || {}).words || {}).color, set: (s, v) => wordsSet(s, 'color', v) },
  marker: { get: () => ((S.spec || {}).words || {}).marker, set: (s, v) => wordsSet(s, 'marker', v) },
  box: { get: () => ((S.spec || {}).words || {}).plate, set: (s, v) => wordsSet(s, 'plate', v) },
};
// A colour well, the app's swatches, None where it has one, and back to the look's.
function colourField(k, label, none = false) {
  let v = COLOUR[k].get(); if (Array.isArray(v)) v = v[0];
  const off = v === false || v === 'none', hex = typeof v === 'string' && v.startsWith('#') ? v.toUpperCase() : '';
  return `<div class="field"><div class="lab">${esc(label)} <span>${off ? 'none' : hex || "the look's"}</span></div><div class="crow2">
    <label class="cpick${hex ? '' : ' unset'}" style="--c:${hex || 'transparent'}" title="Pick a colour"><input type="color" data-cc="${k}" value="${(hex || '#888888').slice(0, 7)}" aria-label="${esc(label)}"></label>
    ${brandSwatches().map((c) => `<button class="cdot${hex === c ? ' on' : ''}" data-cc="${k}" data-c="${c}" style="background:${c}" title="${c}" aria-label="${esc(label)}: ${c}"></button>`).join('')}
    ${none ? `<button class="chip-t${off ? ' on' : ''}" data-cnone="${k}">None</button>` : ''}
    ${hex || off ? `<button class="chip-t" data-creset="${k}" title="Back to the look's own">Look's</button>` : ''}
  </div></div>`;
}
// While the well is dragged the preview follows without a save; letting go saves once.
var colourBase = null;
function wireColours(b) {
  $$('input[data-cc]', b).forEach((el) => {
    const k = el.dataset.cc;
    el.addEventListener('input', () => {
      if (colourBase == null) colourBase = JSON.stringify(S.spec);
      COLOUR[k].set(S.spec, el.value.toUpperCase()); liveSpecChanged();
      el.parentElement.style.setProperty('--c', el.value); el.parentElement.classList.remove('unset');
    });
    el.addEventListener('change', () => {
      const before = colourBase != null ? colourBase : JSON.stringify(S.spec); colourBase = null;
      COLOUR[k].set(S.spec, el.value.toUpperCase());
      S.undo.push(before); if (S.undo.length > 60) S.undo.shift();
      scheduleSave(); drawInspector();
    });
  });
  $$('.cdot[data-cc]', b).forEach((d) => d.addEventListener('click', () => { colourBase = null; edit((s) => COLOUR[d.dataset.cc].set(s, d.dataset.c)); }));
  $$('[data-cnone]', b).forEach((d) => d.addEventListener('click', () => edit((s) => COLOUR[d.dataset.cnone].set(s, false))));
  $$('[data-creset]', b).forEach((d) => d.addEventListener('click', () => edit((s) => COLOUR[d.dataset.creset].set(s, ''))));
}
/* ---------- The background: a gradient of as many colours as you like ---------- */
// colors.ground as the editor edits it: colours, where each sits (0 to 1) and an angle.
function groundGet() {
  const g = ((S.spec || {}).colors || {}).ground;
  const even = (n) => Array.from({ length: n }, (_, i) => (n < 2 ? 0 : i / (n - 1)));
  if (!g) return null;
  if (typeof g === 'string') return { colors: [g], stops: [0], angle: 180 };
  if (Array.isArray(g)) return g.length ? { colors: [...g], stops: even(g.length), angle: 180 } : null;
  const cs = Array.isArray(g.colors) ? g.colors : [];
  if (!cs.length) return null;
  return { colors: [...cs], stops: Array.isArray(g.stops) && g.stops.length === cs.length ? [...g.stops] : even(cs.length), angle: typeof g.angle === 'number' ? g.angle : 180 };
}
function groundSorted(g) { return g.colors.map((c, i) => [g.stops[i], c]).sort((x, y) => x[0] - y[0]); }
function groundPut(s, g) {
  const c = s.colors && typeof s.colors === 'object' ? s.colors : {};
  if (!g || !g.colors.length) delete c.ground;
  else if (g.colors.length === 1) c.ground = g.colors[0];
  else { const o = groundSorted(g); c.ground = { colors: o.map((x) => x[1]), stops: o.map((x) => Math.round(clamp(x[0], 0, 1) * 1000) / 1000), angle: Math.round(g.angle) % 360 }; }
  if (Object.keys(c).length) s.colors = c; else delete s.colors;
}
function gradientCss(g, angle) {
  if (g.colors.length === 1) return g.colors[0];
  return `linear-gradient(${angle}deg, ${groundSorted(g).map(([p, c]) => `${c} ${Math.round(p * 1000) / 10}%`).join(', ')})`;
}
function hexMix(a, b, t) {
  const n = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
  const [x, y] = [n(a), n(b)];
  return '#' + x.map((v, i) => Math.round(v + (y[i] - v) * t).toString(16).padStart(2, '0')).join('').toUpperCase();
}
function colourAt(g, p) {
  const o = groundSorted(g);
  if (p <= o[0][0]) return o[0][1];
  for (let i = 1; i < o.length; i++) if (p <= o[i][0]) return hexMix(o[i - 1][1], o[i][1], (p - o[i - 1][0]) / Math.max(1e-6, o[i][0] - o[i - 1][0]));
  return o[o.length - 1][1];
}
// Gradients to start from, in the app's own colours.
function groundPresets() {
  const pal = (S.brand || {}).palette || {}, src = pal.source || {}, out = [];
  for (const [side, mood] of [['light', 'match'], ['light', 'lifted'], ['light', 'bold'], ['dark', 'match'], ['dark', 'deep'], ['dark', 'bold']]) {
    const m = (pal[side] || {})[mood];
    if (m && m.base && m.baseDeep) out.push({ colors: [m.glow || m.base, m.base, m.baseDeep].map((c) => c.toUpperCase()), stops: [0, 0.45, 1], angle: 180 });
  }
  if (src.accent && src.ink) out.push({ colors: [src.accent.toUpperCase(), src.ink.toUpperCase()], stops: [0, 1], angle: 160 });
  return out.length ? out : [{ colors: ['#F1F1F3', '#DDDDDF'], stops: [0, 1], angle: 180 }, { colors: ['#1E3A8A', '#0B1220'], stops: [0, 1], angle: 180 }];
}
var gStop = 0;
const ARROWS = [[0, '↑'], [45, '↗'], [90, '→'], [135, '↘'], [180, '↓'], [225, '↙'], [270, '←'], [315, '↖']];
function backgroundField() {
  const g = groundGet();
  if (g && gStop >= g.colors.length) gStop = 0;
  const order = g ? groundSorted(g) : [];
  const selHex = g ? String(g.colors[gStop]).toUpperCase() : '';
  return `<div class="sec-t">Background</div>
  <div class="field"><div class="lab">Gradient <span>${g ? `${g.colors.length} colour${g.colors.length > 1 ? 's' : ''} · ${Math.round(g.angle)}°` : "the look's"}</span></div>
    <div class="gwrap"><div class="gthumb${g ? '' : ' unset'}" style="${g ? `background:${gradientCss(g, g.angle)}` : ''}"></div>
      <div class="gbox"><div class="gbar${g ? '' : ' unset'}" id="gBar" style="${g ? `background:${gradientCss(g, 90)}` : ''}" title="Click to add a colour here"></div>
        <div class="gstops" id="gStops">${g ? g.colors.map((c, i) => `<button class="gstop${i === gStop ? ' on' : ''}" data-gi="${i}" style="left:${g.stops[i] * 100}%;--c:${c}" aria-label="Colour ${i + 1}: ${esc(c)}, drag to move it"></button>`).join('') : ''}</div></div></div>
    <span class="note">${g ? 'Click the bar to add a colour; drag one along to move it, or down off the bar to remove it.' : 'Start from one of these, or click the bar.'}</span>
    <div class="gpresets">${groundPresets().map((pr, i) => `<button class="gpre" data-gp="${i}" style="background:${gradientCss(pr, pr.angle)}" title="Use this gradient" aria-label="Gradient ${i + 1}"></button>`).join('')}${g ? `<button class="chip-t" id="gLook" title="Back to the look's own background">Look's</button>` : ''}</div>
  </div>
  ${g ? `<div class="field"><div class="lab">This colour <span>${selHex} · at ${Math.round(g.stops[gStop] * 100)}%</span></div><div class="crow2">
    <label class="cpick" style="--c:${selHex}" title="Pick a colour"><input type="color" id="gWell" value="${selHex.slice(0, 7)}" aria-label="This colour"></label>
    ${brandSwatches().map((c) => `<button class="cdot${selHex === c ? ' on' : ''}" data-gc="${c}" style="background:${c}" title="${c}" aria-label="This colour: ${c}"></button>`).join('')}
    ${g.colors.length > 1 ? '<button class="chip-t" id="gDel">Remove</button>' : ''}</div></div>
  <div class="field"><div class="lab">Direction <span>${Math.round(g.angle)}°</span></div><div class="crow2">${ARROWS.map(([a, t]) => `<button class="garrow${Math.round(g.angle) === a ? ' on' : ''}" data-ga="${a}" aria-label="${a} degrees">${t}</button>`).join('')}</div></div>` : ''}
  <span class="note">Behind every look in the reel, drawn as it is here; the words turn to read on it.</span>`;
}
// Edits the gradient live while it is dragged or picked, then saves once, as one undo.
function wireBackground(b) {
  let base = null;
  const live = (g) => { if (base == null) base = JSON.stringify(S.spec); groundPut(S.spec, g); liveSpecChanged(); };
  const done = (g) => {
    const before = base != null ? base : JSON.stringify(S.spec); base = null;
    groundPut(S.spec, g); S.undo.push(before); if (S.undo.length > 60) S.undo.shift();
    scheduleSave(); drawInspector();
  };
  const put = (g) => { base = null; edit((s) => groundPut(s, g)); };
  const bar = $('#gBar', b);
  if (bar) bar.addEventListener('click', (e) => {
    const r = bar.getBoundingClientRect(), p = clamp((e.clientX - r.left) / r.width, 0, 1);
    let g = groundGet();
    if (!g) { const pr = groundPresets()[0]; g = { colors: [...pr.colors], stops: [...pr.stops], angle: pr.angle }; gStop = 0; put(g); return; }
    g.colors.push(colourAt(g, p)); g.stops.push(Math.round(p * 1000) / 1000); gStop = g.colors.length - 1;
    // Its place after sorting, so the new colour stays the selected one.
    const sorted = groundSorted(g); gStop = sorted.findIndex(([q, c]) => q === g.stops[g.stops.length - 1] && c === g.colors[g.colors.length - 1]);
    put(g);
  });
  $$('.gstop', b).forEach((h) => h.addEventListener('pointerdown', (e) => {
    e.preventDefault(); e.stopPropagation();
    const i = +h.dataset.gi, g = groundGet(), r = bar.getBoundingClientRect(), y0 = e.clientY;
    if (gStop !== i) { gStop = i; $$('.gstop', b).forEach((x) => x.classList.toggle('on', x === h)); }
    let moved = false, gone = false;
    h.setPointerCapture(e.pointerId);
    const mv = (ev) => {
      moved = true;
      gone = g.colors.length > 1 && ev.clientY - y0 > 36;
      h.classList.toggle('gone', gone);
      g.stops[i] = Math.round(clamp((ev.clientX - r.left) / r.width, 0, 1) * 1000) / 1000;
      h.style.left = g.stops[i] * 100 + '%';
      bar.style.background = gradientCss(g, 90);
      live(gone ? { colors: g.colors.filter((_, k) => k !== i), stops: g.stops.filter((_, k) => k !== i), angle: g.angle } : g);
    };
    const up = () => {
      h.removeEventListener('pointermove', mv); h.removeEventListener('pointerup', up);
      if (!moved) { drawInspector(); return; }
      if (gone) { g.colors.splice(i, 1); g.stops.splice(i, 1); gStop = 0; done(g); return; }
      const c = g.colors[i], q = g.stops[i];
      gStop = groundSorted(g).findIndex(([p2, c2]) => p2 === q && c2 === c);
      done(g);
    };
    h.addEventListener('pointermove', mv); h.addEventListener('pointerup', up);
  }));
  const well = $('#gWell', b);
  if (well) {
    well.addEventListener('input', () => { const g = groundGet(); g.colors[gStop] = well.value.toUpperCase(); live(g); well.parentElement.style.setProperty('--c', well.value); });
    well.addEventListener('change', () => { const g = groundGet(); g.colors[gStop] = well.value.toUpperCase(); done(g); });
  }
  $$('[data-gc]', b).forEach((d) => d.addEventListener('click', () => { const g = groundGet(); g.colors[gStop] = d.dataset.gc; put(g); }));
  on('gDel', 'click', () => { const g = groundGet(); g.colors.splice(gStop, 1); g.stops.splice(gStop, 1); gStop = 0; put(g); });
  $$('[data-ga]', b).forEach((d) => d.addEventListener('click', () => { const g = groundGet(); g.angle = +d.dataset.ga; put(g); }));
  $$('[data-gp]', b).forEach((d) => d.addEventListener('click', () => { const pr = groundPresets()[+d.dataset.gp]; gStop = 0; put({ colors: [...pr.colors], stops: [...pr.stops], angle: pr.angle }); }));
  on('gLook', 'click', () => { gStop = 0; put(null); });
}

// The reel's moving ground, in the app's own colours: a pattern and a mood, no hexes.
var GROUND_PRESETS = ['drift', 'aurora', 'breathe', 'orbit', 'sweep', 'bokeh', 'grid', 'mesh', 'silk', 'ribbons', 'rays'];
function groundFields() {
  const g = (S.spec && typeof S.spec.ground === 'object' && S.spec.ground) || {}, pre = g.preset || g.pattern || '';
  return `<div class="sec-t">Ground · moving, in the app's colours</div>
    <div class="field"><div class="lab">Pattern</div>${sel1('gPre', [['', "The look's own"], ...GROUND_PRESETS.map((x) => [x, x[0].toUpperCase() + x.slice(1)])], pre, 'Ground pattern')}<span class="note">It dresses the reel's own look; a look with its own scenery keeps it.</span></div>
    ${pre ? `<div class="field"><div class="lab">Mood</div>${optsRow('gMood', [['match', 'Match'], ['lifted', 'Lifted'], ['deep', 'Deep'], ['bold', 'Bold']], g.mood || 'match')}</div>
    ${rangeF('gSpeed', 'Speed', g.speed || 1, '×', .25, 3, .05)}
    <div class="field"><label class="toggle${g.grain ? ' on' : ''}" id="gGrain"><span class="sw"></span>Film grain</label></div>
    <div class="field"><label for="gSeed">Variation</label><div class="inp"><input type="number" id="gSeed" value="${g.seed ?? 7}" min="0" step="1"></div></div>` : ''}`;
}
function wireGround() {
  const set = (fn) => edit((s) => { const g = s.ground && typeof s.ground === 'object' ? { ...s.ground } : {}; fn(g); if (g.preset || g.pattern) s.ground = g; else delete s.ground; });
  on('gPre', 'change', (e) => set((g) => { delete g.pattern; if (e.target.value) { g.preset = e.target.value; g.mood = g.mood || 'match'; } else { delete g.preset; } }));
  onOpts('gMood', (v) => set((g) => { g.mood = v; }));
  rangeLive('gSpeed', (v) => set((g) => { g.speed = +v; }));
  on('gGrain', 'click', () => set((g) => { if (g.grain) delete g.grain; else g.grain = true; }));
  on('gSeed', 'change', (e) => set((g) => { g.seed = Math.max(0, Math.round(+e.target.value || 0)); }));
}
// A reel by another name: the spec saved under it, the old one gone.
async function renameReel() {
  if (FIX || !S.reel) return;
  const name = (prompt('A new name for the reel (letters, numbers, - and _):', S.reel) || '').trim();
  if (!name || name === S.reel) return;
  if (!/^[A-Za-z0-9][A-Za-z0-9_-]*$/.test(name)) { toast('Letters, numbers, - and _ only'); return; }
  if ((S.specs || []).some((x) => x.name === name)) { toast(`There is already a reel called ${name}`); return; }
  const r = await fetch(`/api/spec?name=${encodeURIComponent(name)}&from=${encodeURIComponent(S.reel)}`, { method: 'PUT', body: JSON.stringify(S.spec) });
  if (!r.ok) { toast('Could not rename it: ' + (await r.text())); return; }
  toast(`Renamed to ${name}`); S.specs = (await getJson('/api/specs')).body || S.specs; loadReel(name);
}

/* ---------- Pickers: looks, cameras, transitions, text styles and moves, from the timeline ---------- */
var pickEl = null;
function closePick() { if (pickEl) { pickEl.remove(); pickEl = null; } }
function pickFrom(pos, title, items, cur, onPick, tiles) {
  closePick();
  const el = pickEl = document.createElement('div'); el.className = 'pick'; el.setAttribute('role', 'dialog'); el.setAttribute('aria-label', title);
  el.innerHTML = `<h4>${esc(title)}</h4>` + (tiles
    ? `<div class="grid2">${items.map((it, j) => `<button class="asset look play${it.k === cur ? ' on' : ''}" data-j="${j}" title="${esc(it.d || '')}"><div class="thumb wide"><div class="mini" data-k="${esc(it.k)}" style="position:absolute;inset:0">${it.mini || ''}</div></div><div class="cap"><b>${esc(it.n)}</b>${it.k === cur ? '<span class="badge ok">now</span>' : ''}</div></button>`).join('')}</div>`
    : items.map((it, j) => `<button class="row-item${it.k === cur ? ' on' : ''}" data-j="${j}" style="grid-template-columns:minmax(0,1fr) auto"><span><b>${esc(it.n)}</b>${it.d ? `<small>${esc(it.d)}</small>` : ''}</span><span class="badge${it.k === cur ? ' ok' : ''}">${it.k === cur ? 'now' : ''}</span></button>`).join(''));
  document.body.appendChild(el);
  el.style.left = Math.max(8, Math.min(innerWidth - el.offsetWidth - 8, pos.x)) + 'px';
  el.style.top = Math.max(8, Math.min(innerHeight - el.offsetHeight - 8, pos.y - 20)) + 'px';
  el.addEventListener('click', (ev) => { const b = ev.target.closest('[data-j]'); if (!b) return; closePick(); onPick(items[+b.dataset.j]); });
  const f = el.querySelector('button.on') || el.querySelector('button'); if (f) f.focus();
}
addEventListener('pointerdown', (e) => { if (pickEl && !e.target.closest('.pick')) closePick(); }, true);
addEventListener('keydown', (e) => { if (e.key === 'Escape' && pickEl) { e.stopPropagation(); closePick(); } }, true);
function pickLook(pos, where) {
  pickLookBase(pos, where);
  if (FIX || !S.reel || !pickEl) return;
  // Real frames: the playhead's moment in each look, drawn by the renderer one after another.
  const t = Math.round(now() * 100) / 100, el = pickEl, h = el.querySelector('h4');
  h.insertAdjacentHTML('afterend', `<div style="display:flex;gap:8px;align-items:center;margin:-4px 0 10px"><button class="btn2 sm" id="lkReal">Real frames at ${t.toFixed(2)} s</button><span class="note" id="lkProg"></span></div>`);
  // Each tile takes the format's shape once it holds a real frame, the picker a column wider.
  const shape = { vertical: '9 / 16', portrait: '4 / 5', square: '1 / 1', wide: '16 / 9' }[S.format] || '16 / 9';
  const fill = (k, url) => { const m = el.querySelector(`.mini[data-k="${CSS.escape(k)}"]`); if (!m) return; m.innerHTML = `<img src="${url}" alt="" style="position:absolute;inset:0;width:100%;height:100%;object-fit:contain;background:#000">`; m.parentElement.style.aspectRatio = shape; m.parentElement.style.height = 'auto'; if (el.style.width !== '560px') { el.style.width = '560px'; el.style.left = Math.max(8, Math.min(innerWidth - 568, parseFloat(el.style.left) || 8)) + 'px'; } };
  const key = (k) => `${S.ver}|${S.format}|${t}|${k}`;
  S.lookFrames = S.lookFrames || new Map();
  LOOKS.forEach((l) => { const u = S.lookFrames.get(key(l.k)); if (u) fill(l.k, u); });
  el.querySelector('#lkReal').addEventListener('click', async (e) => {
    e.currentTarget.disabled = true;
    const todo = LOOKS.filter((l) => !S.lookFrames.has(key(l.k)));
    for (let n = 0; n < todo.length; n++) {
      if (pickEl !== el) return; // closed: stop asking
      el.querySelector('#lkProg').textContent = `Drawing ${todo[n].n}, ${n + 1} of ${todo.length}…`;
      const r = await getJson('/api/n/lookframe', { method: 'POST', body: JSON.stringify({ reel: S.reel, format: S.format, t, look: todo[n].k }) });
      if (r.ok && r.body && r.body.ok) { S.lookFrames.set(key(todo[n].k), r.body.url); fill(todo[n].k, r.body.url); }
    }
    if (pickEl === el) el.querySelector('#lkProg').textContent = 'Every look at this moment, as it will render.';
  });
}
function pickLookBase(pos, where) {
  const items = LOOKS.map((l) => ({ k: l.k, n: l.n, d: l.d, mini: l.mini }));
  const sc = where.scene != null ? S.plan.scenes[where.scene] : null;
  const t0 = where.intro ? 0 : sc ? sc.s : where.line != null ? lines()[where.line].s : S.plan.looks[where.band].s;
  const title = where.intro ? 'Look · the intro' : sc ? `Look · ${sc.screen === 'end' ? 'the end card' : screenLabel(sc.screen)}` : where.line != null ? `Look from line ${where.line + 1}` : 'Look for this band';
  pickFrom(pos, title, items, (bandAt(t0 + .01) || {}).look, (it) => {
    if (sc) {
      if (sc.screen === 'end') { edit((s) => { s.end = { ...(s.end || {}), look: it.k }; }); }
      else { const ls = linesOfScene(sc); if (!ls.length) { toast('No line in this scene'); return; } setLinesLook(ls[0], ls[ls.length - 1], it.k); }
    } else if (where.intro) { edit((s) => { s.chapters = s.chapters || {}; s.chapters.intro = { ...(s.chapters.intro || {}), look: it.k }; }); }
    else if (where.line != null) { select('voice', where.line, { seek: false }); applyLook(it.k); }
    else { select('look', where.band, { seek: false }); applyLook(it.k); }
    toast(`Look: ${it.n}`); drawLib();
  }, true);
}
function pickBorrow(pos, where, key) {
  if (where.scene != null) select('scene', where.scene, { seek: false }); else if (where.line != null) select('voice', where.line, { seek: false });
  const list = key === 'camera' ? CAMERAS : key === 'transition' ? TRANSITIONS : [['', "The look's own"], ...STYLES.map((x) => [x[0], x[1], x[2]])];
  const name = { camera: 'Camera', transition: 'Transition into it', reveal: 'Text style' }[key];
  pickFrom(pos, `${name} · ${scope() ? scope().name : 'whole reel'}`, list.map(([k, n, d]) => ({ k, n, d })), borrowNow(key), (it) => {
    if (key === 'reveal') { borrowHere('reveal', it.k); borrowHere('captions', it.k); } else borrowHere(key, it.k);
    toast(`${name}: ${it.n}`); drawLib();
  });
}
function pickMove(pos, li) {
  if (li == null || !specLine(li)) { toast('Add a line first'); return; }
  const parts = ['tap', 'focus', 'lift'];
  const items = Object.entries(KINDS).map(([k, [n, d]]) => ({ k, n: parts.includes(k) ? `${n} a part…` : n, d }));
  pickFrom(pos, `Add a move · line ${li + 1}`, items, '', (it) => {
    if (parts.includes(it.k)) { select('voice', li, { seek: false }); S.pickKind = it.k; setParts(true); toast(`Click the part to ${it.k}`); return; }
    addMoveOnLine(li, it.k);
  });
}
function pickKind(pos, i) {
  const a = (S.plan.actions || [])[i]; if (!a) return;
  pickFrom(pos, `Change the move · line ${a.line + 1}`, Object.entries(KINDS).map(([k, [n, d]]) => ({ k, n, d })), a.kind, (it) => { select('act', i, { seek: false }); setActionKind(a, it.k); });
}

/* ---------- Panel sizes ---------- */
// The library, the inspector and the timeline size by dragging the gaps
// beside them (or arrow keys on a focused gap); double-click resets one.
// Remembered in this browser only.
const SIZES_KEY = 'blaqreel-editor-sizes';
const sizeVar = { lib: '--libW', insp: '--inspW', tl: '--tlH' };
let sizes = {}; try { sizes = JSON.parse(localStorage.getItem(SIZES_KEY) || '{}') || {}; } catch (e) { sizes = {}; }
function sizeBounds(k) {
  const mid = $('.mid').getBoundingClientRect(), shell = $('.shell').getBoundingClientRect();
  const lib = $('.lib').getBoundingClientRect().width, insp = $('.insp').getBoundingClientRect().width, rail = $('.rail').getBoundingClientRect().width;
  // The preview keeps at least 320px; the middle row at least 240px.
  if (k === 'lib') return [200, Math.max(200, Math.min(720, mid.width - rail - insp - 30 - 320))];
  if (k === 'insp') return [240, Math.max(240, Math.min(640, mid.width - rail - lib - 30 - 320))];
  return [170, Math.max(170, shell.height - 20 - 54 - 20 - 240)];
}
function setSize(k, px, save) {
  const el = k === 'tl' ? $('.shell') : $('.mid');
  if (px == null) { el.style.removeProperty(sizeVar[k]); delete sizes[k]; }
  else { const [lo, hi] = sizeBounds(k); px = Math.round(Math.max(lo, Math.min(hi, px))); el.style.setProperty(sizeVar[k], px + 'px'); sizes[k] = px; }
  if (save) { try { localStorage.setItem(SIZES_KEY, JSON.stringify(sizes)); } catch (e) {} }
  if (k === 'tl' || save) requestAnimationFrame(() => { drawTimeline(); drawSelBox(); });
}
function curSize(k) { return k === 'lib' ? $('.lib').getBoundingClientRect().width : k === 'insp' ? $('.insp').getBoundingClientRect().width : $('.tl').getBoundingClientRect().height; }
function applySizes() { if (innerWidth <= 860) return; Object.keys(sizeVar).forEach((k) => { if (sizes[k] != null) setSize(k, sizes[k], false); }); }
$$('[data-rz]').forEach((h) => {
  const k = h.dataset.rz;
  h.addEventListener('pointerdown', (e) => {
    if (e.button !== 0) return; e.preventDefault(); h.setPointerCapture(e.pointerId);
    const x0 = e.clientX, y0 = e.clientY, w0 = curSize(k);
    h.classList.add('on'); document.body.classList.add('sizing', k === 'tl' ? 'rows' : 'cols');
    const move = (ev) => setSize(k, k === 'lib' ? w0 + ev.clientX - x0 : k === 'insp' ? w0 - (ev.clientX - x0) : w0 - (ev.clientY - y0), false);
    const up = () => { h.removeEventListener('pointermove', move); h.removeEventListener('pointerup', up); h.removeEventListener('pointercancel', up); h.classList.remove('on'); document.body.classList.remove('sizing', 'rows', 'cols'); setSize(k, curSize(k), true); };
    h.addEventListener('pointermove', move); h.addEventListener('pointerup', up); h.addEventListener('pointercancel', up);
  });
  h.addEventListener('dblclick', () => setSize(k, null, true));
  h.addEventListener('keydown', (e) => {
    const step = e.shiftKey ? 64 : 16, grow = { lib: 'ArrowRight', insp: 'ArrowLeft', tl: 'ArrowUp' }[k], shrink = { lib: 'ArrowLeft', insp: 'ArrowRight', tl: 'ArrowDown' }[k];
    if (e.key === grow || e.key === shrink) { e.preventDefault(); e.stopPropagation(); setSize(k, curSize(k) + (e.key === grow ? step : -step), true); }
    else if (e.key === 'Enter' || e.key === 'Home') { e.preventDefault(); setSize(k, null, true); }
  });
});
applySizes();
addEventListener('resize', () => { applySizes(); fitStage(); drawTimeline(); drawSelBox(); });
new ResizeObserver(() => { fitStage(); drawSelBox(); }).observe($('#pvStage'));
init().catch((e) => { console.error(e); toast('The editor could not start: ' + e.message); });
</script>
</body>
</html>
''';

/// The plan of the Say it test run, as `GET /api/n/plan` answers it: a copy
/// of `docs/narration-plan.example.json` for the editor's fixture mode (a
/// test keeps the two the same).
const editorFixturePlan =
    r'''{"reel":"say-it","format":"wide","length":27.3,"timing":{"source":"kokoro:af_heart","audio":"app_reels/voice/say-it/take.wav","matched":61,"total":67,"stale":false},"lines":[{"i":0,"s":0.0,"e":3.32,"screen":"home","say":"Paid for the groceries again? Don't type it in.","text":"Paid for the groceries again? Don't type it in.","hold":0.3,"chapter":"Say it","words":[{"w":"Paid","s":0.0,"e":0.56,"anchor":null},{"w":"for","s":0.56,"e":0.82,"anchor":null},{"w":"the","s":0.82,"e":0.92,"anchor":null},{"w":"groceries","s":0.92,"e":1.18,"anchor":null},{"w":"again?","s":1.18,"e":1.72,"anchor":null},{"w":"Don't","s":2.48,"e":2.58,"anchor":null},{"w":"type","s":2.58,"e":2.82,"anchor":null},{"w":"it","s":2.82,"e":3.06,"anchor":null},{"w":"in.","s":3.06,"e":3.32,"anchor":null}],"anchors":[]},{"i":1,"s":4.02,"e":4.78,"screen":"home","say":"Tap the [mic],","text":"Tap the mic,","hold":0,"chapter":null,"words":[{"w":"Tap","s":4.02,"e":4.28,"anchor":null},{"w":"the","s":4.28,"e":4.54,"anchor":null},{"w":"mic,","s":4.54,"e":4.78,"anchor":"mic"}],"anchors":[{"label":"mic","s":4.54,"e":4.78}]},{"i":2,"s":4.78,"e":11.7,"screen":"say","say":"and just say it: [I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet.]","text":"and just say it: I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet.","hold":0.4,"chapter":null,"words":[{"w":"and","s":4.78,"e":5.42,"anchor":null},{"w":"just","s":5.42,"e":5.66,"anchor":null},{"w":"say","s":5.66,"e":5.92,"anchor":null},{"w":"it:","s":5.92,"e":6.16,"anchor":null},{"w":"I","s":6.8,"e":6.86,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"spent","s":6.86,"e":7.12,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"seven","s":7.12,"e":7.28,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"hundred","s":7.28,"e":7.493,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"and","s":7.493,"e":7.6,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"sixty","s":7.6,"e":7.76,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"rand","s":7.76,"e":8.86,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"at","s":8.86,"e":9.2,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"Checkers","s":9.2,"e":9.68,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"yesterday,","s":9.68,"e":10.0,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"from","s":10.0,"e":10.9,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"our","s":10.9,"e":11.04,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"shared","s":11.04,"e":11.34,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."},{"w":"wallet.","s":11.34,"e":11.7,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet."}],"anchors":[{"label":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet.","s":6.8,"e":11.7}]},{"i":3,"s":12.62,"e":16.1,"screen":"say","say":"Khumio [writes it down]: the [amount], the [shop], the [wallet].","text":"Khumio writes it down: the amount, the shop, the wallet.","hold":0.3,"chapter":"Check it","words":[{"w":"Khumio","s":12.62,"e":13.08,"anchor":null},{"w":"writes","s":13.08,"e":13.34,"anchor":"writes it down"},{"w":"it","s":13.34,"e":13.58,"anchor":"writes it down"},{"w":"down:","s":13.58,"e":13.8,"anchor":"writes it down"},{"w":"the","s":14.52,"e":14.56,"anchor":null},{"w":"amount,","s":14.56,"e":14.82,"anchor":"amount"},{"w":"the","s":15.18,"e":15.32,"anchor":null},{"w":"shop,","s":15.32,"e":15.52,"anchor":"shop"},{"w":"the","s":15.82,"e":15.88,"anchor":null},{"w":"wallet.","s":15.88,"e":16.1,"anchor":"wallet"}],"anchors":[{"label":"writes it down","s":13.08,"e":13.8},{"label":"amount","s":14.56,"e":14.82},{"label":"shop","s":15.32,"e":15.52},{"label":"wallet","s":15.88,"e":16.1}]},{"i":4,"s":16.94,"e":20.0,"screen":"draft","say":"Nothing is saved until you check it and tap [save].","text":"Nothing is saved until you check it and tap save.","hold":0.3,"chapter":null,"words":[{"w":"Nothing","s":16.94,"e":17.46,"anchor":null},{"w":"is","s":17.46,"e":17.68,"anchor":null},{"w":"saved","s":17.68,"e":18.08,"anchor":null},{"w":"until","s":18.08,"e":18.56,"anchor":null},{"w":"you","s":18.56,"e":18.86,"anchor":null},{"w":"check","s":18.86,"e":19.06,"anchor":null},{"w":"it","s":19.06,"e":19.3,"anchor":null},{"w":"and","s":19.3,"e":19.42,"anchor":null},{"w":"tap","s":19.42,"e":19.62,"anchor":null},{"w":"save.","s":19.62,"e":20.0,"anchor":"save"}],"anchors":[{"label":"save","s":19.62,"e":20.0}]},{"i":5,"s":20.96,"e":24.06,"screen":"wallet","say":"Now it's in your [shared wallet], for everyone in it to see.","text":"Now it's in your shared wallet, for everyone in it to see.","hold":0.5,"chapter":"Share it","words":[{"w":"Now","s":20.96,"e":21.08,"anchor":null},{"w":"it's","s":21.08,"e":21.5,"anchor":null},{"w":"in","s":21.5,"e":21.58,"anchor":null},{"w":"your","s":21.58,"e":21.7,"anchor":null},{"w":"shared","s":21.7,"e":21.96,"anchor":"shared wallet"},{"w":"wallet,","s":21.96,"e":22.36,"anchor":"shared wallet"},{"w":"for","s":22.36,"e":23.0,"anchor":null},{"w":"everyone","s":23.0,"e":23.44,"anchor":null},{"w":"in","s":23.44,"e":23.64,"anchor":null},{"w":"it","s":23.64,"e":23.72,"anchor":null},{"w":"to","s":23.72,"e":23.86,"anchor":null},{"w":"see.","s":23.86,"e":24.06,"anchor":null}],"anchors":[{"label":"shared wallet","s":21.7,"e":22.36}]},{"i":6,"s":24.06,"e":26.84,"screen":"end","say":"Khumio. [Spend, say it, done.]","text":"Khumio. Spend, say it, done.","hold":0,"chapter":null,"words":[{"w":"Khumio.","s":24.06,"e":25.169,"anchor":null},{"w":"Spend,","s":25.169,"e":26.14,"anchor":"Spend, say it, done."},{"w":"say","s":26.14,"e":26.36,"anchor":"Spend, say it, done."},{"w":"it,","s":26.36,"e":26.56,"anchor":"Spend, say it, done."},{"w":"done.","s":26.56,"e":26.84,"anchor":"Spend, say it, done."}],"anchors":[{"label":"Spend, say it, done.","s":25.169,"e":26.84}]}],"scenes":[{"i":0,"s":0,"e":4.8,"screen":"home","label":"Home"},{"i":1,"s":4.8,"e":13.34,"screen":"say","label":"Say it"},{"i":2,"s":13.34,"e":19.88,"screen":"draft","label":"Check before saving"},{"i":3,"s":19.88,"e":25.089,"screen":"wallet","label":"Our money"},{"i":4,"s":25.089,"e":27.3,"screen":"end","label":"End card"}],"actions":[{"t":4.46,"kind":"tap","line":1,"anchor":"mic","box":[0.645,0.954]},{"t":4.8,"kind":"go","line":1,"anchor":"mic","screen":"say"},{"t":6.72,"kind":"type","line":2,"anchor":"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet.","text":"I spent R760 at Checkers yesterday, from our shared wallet","into":[0.044,0.093,0.913,0.104]},{"t":13.0,"kind":"tap","line":3,"anchor":"writes it down","box":[0.807,0.94]},{"t":13.34,"kind":"go","line":3,"anchor":"writes it down","screen":"draft"},{"t":14.48,"kind":"focus","line":3,"anchor":"amount","box":[0.045,0.267,0.91,0.054]},{"t":15.24,"kind":"focus","line":3,"anchor":"shop","box":[0.045,0.321,0.91,0.055]},{"t":15.8,"kind":"focus","line":3,"anchor":"wallet","box":[0.045,0.433,0.91,0.054]},{"t":19.54,"kind":"tap","line":4,"anchor":"save","box":[0.59,0.955]},{"t":19.88,"kind":"go","line":4,"anchor":"save","screen":"wallet"},{"t":21.62,"kind":"lift","line":5,"anchor":"shared wallet","box":[0.045,0.787,0.91,0.063]},{"t":25.089,"kind":"go","line":6,"anchor":"Spend, say it, done.","screen":"end"}],"looks":[{"s":0,"e":3.72,"look":"kinetic","part":"Hook"},{"s":3.72,"e":20.66,"look":"clean","part":"Steps"},{"s":20.66,"e":25.089,"look":"glass","part":"Payoff"},{"s":25.089,"e":27.3,"look":"glow","part":"End card"}],"captions":[{"s":0.0,"e":1.87,"text":"Paid for the groceries again?"},{"s":2.48,"e":3.47,"text":"Don't type it in."},{"s":4.02,"e":4.76,"text":"Tap the mic,"},{"s":4.78,"e":10.88,"text":"and just say it: I spent seven hundred and sixty rand at Checkers yesterday, from"},{"s":10.9,"e":11.85,"text":"our shared wallet."},{"s":12.62,"e":16.25,"text":"Khumio writes it down: the amount, the shop, the wallet."},{"s":16.94,"e":20.15,"text":"Nothing is saved until you check it and tap save."},{"s":20.96,"e":24.04,"text":"Now it's in your shared wallet, for everyone in it to see."},{"s":24.06,"e":26.99,"text":"Khumio. Spend, say it, done."}],"speech":[{"s":0.0,"e":1.72},{"s":2.48,"e":3.32},{"s":4.02,"e":6.16},{"s":6.8,"e":11.7},{"s":12.62,"e":13.8},{"s":14.52,"e":16.1},{"s":16.94,"e":20.0},{"s":20.96,"e":26.84}],"sfx":[{"t":4.46,"sound":"tap"},{"t":4.8,"sound":"whoosh"},{"t":13.0,"sound":"tap"},{"t":13.34,"sound":"whoosh"},{"t":19.54,"sound":"tap"},{"t":19.88,"sound":"whoosh"},{"t":25.089,"sound":"chime"}],"chapters":[{"t":-0.25,"n":1,"name":"Say it"},{"t":12.37,"n":2,"name":"Check it"},{"t":20.71,"n":3,"name":"Share it"}],"peaks":[0.0,0.0,0.0,0.0,0.0,0.0,0.117,0.097,0.421,0.455,0.311,0.397,0.161,0.091,0.455,0.427,0.501,0.092,0.733,0.682,0.381,0.35,0.407,0.302,0.274,0.262,0.231,0.517,0.362,0.209,0.29,0.289,0.198,0.15,0.133,0.08,0.003,0.003,0.002,0.001,0.001,0.001,0.464,0.698,0.433,0.165,0.345,0.189,0.651,0.583,0.323,0.055,0.178,0.344,0.292,0.311,0.401,0.341,0.256,0.125,0.134,0.027,0.003,0.001,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.032,0.288,0.48,0.314,0.491,0.545,0.587,0.158,0.628,0.421,0.552,0.366,0.361,0.297,0.3,0.072,0.222,0.061,0.022,0.002,0.0,0.0,0.0,0.654,0.54,0.598,0.474,0.591,0.487,0.243,0.304,0.282,0.422,0.328,0.327,0.333,0.29,0.198,0.108,0.015,0.001,0.001,0.001,0.0,0.0,0.0,0.0,0.001,0.829,0.475,0.387,0.253,0.127,0.463,0.492,0.476,0.107,0.252,0.229,0.444,0.497,0.411,0.619,0.452,0.309,0.389,0.389,0.334,0.255,0.382,0.391,0.357,0.323,0.267,0.259,0.44,0.127,0.132,0.142,0.28,0.252,0.24,0.365,0.372,0.295,0.296,0.268,0.266,0.205,0.38,0.473,0.013,0.206,0.225,0.154,0.36,0.151,0.179,0.308,0.302,0.254,0.213,0.312,0.358,0.25,0.206,0.163,0.259,0.182,0.262,0.232,0.239,0.182,0.133,0.005,0.006,0.005,0.003,0.002,0.022,0.723,0.506,0.725,0.682,0.232,0.225,0.38,0.339,0.303,0.353,0.336,0.171,0.327,0.342,0.376,0.326,0.308,0.214,0.159,0.154,0.089,0.003,0.001,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.09,0.178,0.151,0.517,0.487,0.393,0.431,0.471,0.46,0.425,0.617,0.552,0.359,0.479,0.527,0.282,0.325,0.367,0.264,0.201,0.185,0.182,0.122,0.1,0.004,0.003,0.002,0.002,0.001,0.001,0.001,0.009,0.407,0.553,0.581,0.402,0.464,0.361,0.447,0.508,0.34,0.162,0.235,0.065,0.002,0.136,0.379,0.361,0.271,0.471,0.634,0.297,0.299,0.26,0.101,0.117,0.549,0.166,0.323,0.286,0.385,0.225,0.275,0.269,0.146,0.278,0.219,0.024,0.001,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.331,0.447,0.704,0.737,0.524,0.117,0.147,0.47,0.475,0.323,0.415,0.295,0.356,0.254,0.401,0.341,0.3,0.256,0.207,0.209,0.167,0.037,0.084,0.001,0.001,0.382,0.457,0.44,0.306,0.495,0.3,0.316,0.079,0.302,0.507,0.573,0.238,0.208,0.393,0.3,0.278,0.192,0.298,0.121,0.416,0.399,0.309,0.15,0.24,0.284,0.325,0.207,0.203,0.212,0.146,0.118,0.028,0.024,0.001,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.273,0.363,0.498,0.408,0.399,0.339,0.352,0.386,0.3,0.479,0.394,0.313,0.338,0.265,0.225,0.227,0.289,0.239,0.339,0.302,0.304,0.297,0.125,0.276,0.335,0.369,0.282,0.237,0.276,0.14,0.206,0.098,0.003,0.004,0.002,0.002,0.052,0.64,0.469,0.003,0.89,0.592,0.396,0.422,0.361,0.441,0.487,0.328,0.306,0.32,0.025,0.269,0.319,0.397,0.348,0.207,0.16,0.138,0.104,0.072,0.012,0.001,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.0,0.042,0.225,0.141,0.53,0.531,0.46,0.443,0.453,0.373,0.393,0.358,0.276,0.081,0.004,0.056,0.259,0.26,0.889,0.851,0.386,0.314,0.384,0.538,0.477,0.329,0.362,0.381,0.019,0.011,0.597,0.571,0.303,0.214,0.133,0.118,0.031,0.001,0.0,0.0,0.0]}''';

/// The narrated spec the fixture plan was made from: a copy of
/// `docs/narration-spec.example.json`.
const editorFixtureSpec =
    r'''{"arc":"walkthrough","format":"wide","look":"clean","timing":"voice","voice":{"provider":"kokoro","voice":"af_heart","pace":150,"tone":"warm, unhurried, like showing a friend"},"lines":[{"screen":"home","say":"Paid for the groceries again? Don't type it in.","hold":0.3,"chapter":"Say it","look":"kinetic"},{"screen":"home","say":"Tap the [mic],","do":{"mic":{"tap":[0.645,0.954],"go":"say"}},"look":"clean"},{"screen":"say","say":"and just say it: [I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet.]","hold":0.4,"do":{"I spent seven hundred and sixty rand at Checkers yesterday, from our shared wallet.":{"type":{"text":"I spent R760 at Checkers yesterday, from our shared wallet","into":[0.044,0.093,0.913,0.104]}}}},{"screen":"say","say":"Khumio [writes it down]: the [amount], the [shop], the [wallet].","hold":0.3,"chapter":"Check it","do":{"writes it down":{"tap":[0.807,0.94],"go":"draft"},"amount":{"focus":[0.045,0.267,0.91,0.054]},"shop":{"focus":[0.045,0.321,0.91,0.055]},"wallet":{"focus":[0.045,0.433,0.91,0.054]}}},{"screen":"draft","say":"Nothing is saved until you check it and tap [save].","hold":0.3,"do":{"save":{"tap":[0.59,0.955],"go":"wallet"}}},{"screen":"wallet","say":"Now it's in your [shared wallet], for everyone in it to see.","hold":0.5,"chapter":"Share it","do":{"shared wallet":{"lift":[0.045,0.787,0.91,0.063]}},"look":"glass"},{"screen":"end","say":"Khumio. [Spend, say it, done.]","do":{"Spend, say it, done.":{"go":"end"}}}],"end":{"logo":"wordmark","line":"Spend, say it, done.","look":"glow"}}''';

/// What `POST /api/n/draft` answers, canned: the fixture's "Draft the script"
/// gives this after a pause, so the dialog and a draft with a problem on its
/// line can be tried with no Claude Code. A test keeps its problems the ones
/// the drafter's rules find.
const editorFixtureDraft =
    r'''{"spec":{"arc":"walkthrough","format":"wide","look":"clean","timing":"voice","voice":{"provider":"kokoro","voice":"af_heart","pace":150,"tone":"warm, plain, unhurried, like showing a friend","names":["Khumio"]},"lines":[{"screen":"home","say":"Splitting the shopping with housemates? Don't type it in.","hold":0.3,"chapter":"Say it"},{"screen":"home","say":"Tap the [mic] and say what you spent.","do":{"mic":{"tap":[0.645,0.954],"go":"say"}}},{"screen":"say","say":"[Corner shop, one hundred and twenty rand, from our shared wallet.]","hold":0.4,"do":{"Corner shop, one hundred and twenty rand, from our shared wallet.":{"type":{"text":"Corner shop one hundred and twenty rand, from our shared wallet","into":[0.044,0.093,0.913,0.104]}}}},{"screen":"say","say":"Khumio [writes it down] as a record you can check, with the [amount], the [shop] and the [wallet].","chapter":"Check it","do":{"writes it down":{"tap":[0.807,0.94],"go":"draft"},"amount":{"focus":[0.045,0.267,0.91,0.054]},"shop":{"focus":[0.045,0.321,0.91,0.055]},"wallet":{"focus":[0.045,0.433,0.91,0.054]}}},{"screen":"draft","say":"Nothing is saved until you tap [save]. Take your time.","hold":0.3,"do":{"save":{"tap":[0.59,0.955],"go":"wallet"}}},{"screen":"wallet","say":"Now it's in your [shared wallet], and everyone in it can see.","chapter":"Share it","do":{"shared wallet":{"lift":[0.045,0.787,0.91,0.063]}}},{"screen":"end","say":"Khumio. [Spend, say it, done.]","do":{"Spend, say it, done.":{"go":"end"}}}],"end":{"logo":"wordmark","line":"Spend, say it, done."}},"problems":[{"line":2,"rule":"typed","message":"type on \"Corner shop, one hundred and twenty r…\" spells a number out. Type it as the app writes it (\"R842\"); only the voice says it in words."}],"retried":false,"note":"A canned draft: the studio writes a real one with Claude Code.","words":73,"seconds":31.4,"target":{"seconds":30,"pace":150,"words":75,"minWords":68,"maxWords":82}}''';
