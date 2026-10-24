// The storyboard as one page: a numbered panel a shot, each with a sketch
// of its framing (the ground, the phones turned and placed by the camera,
// the words) and the camera's move drawn on it, then what happens, the
// camera, the words, the voice, the sounds and how the scene ends, and a
// note. One button copies every note for the agent. A switch shows the
// film in each shape it is made in, as BlaqReel makes it: the film's whole
// frame kept, the ground grown round it, each scene's nudge applied.
// Pure Dart: the page is a string, its data the board's JSON.
import 'dart:convert';

import 'board.dart';

/// [board] as a page, for the app [app].
String boardPage(Board board, {required String app}) {
  final data = const JsonEncoder().convert(board.toJson());
  // `</` can never close the script it sits in.
  final safe = data.replaceAll('</', r'<\/');
  return _page
      .replaceAll('%TITLE%', _html('${_title(board.film)} storyboard'))
      .replaceAll('%APP%', _html(app))
      .replaceAll('%FILM%', _html(_title(board.film)))
      .replaceAll('%DATA%', safe);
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
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=JetBrains+Mono:wght@400;600&family=Plus+Jakarta+Sans:wght@500;700;800&display=swap">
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
.page{max-width:1360px;margin:0 auto;padding:36px max(16px,env(safe-area-inset-right,0px)) 64px max(16px,env(safe-area-inset-left,0px));display:grid;gap:28px}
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
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(min(100%,300px),1fr));gap:14px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:14px;overflow:hidden;display:grid;align-content:start}
.scn{display:flex;align-items:center;gap:8px;padding:10px 14px 0;font:400 11px/1.2 var(--mono);letter-spacing:.08em;text-transform:uppercase;color:var(--fg3)}
.scn b{font-weight:600;color:var(--fg2)}
.card.first .scn b{color:var(--accent)}
.scn .sw{margin-left:auto;display:inline-flex;gap:3px}
.scn .sw i{width:11px;height:11px;border-radius:3px;border:1px solid #333;display:block}
.fw{position:relative;padding:10px 10px 0}
.badge{position:absolute;left:18px;top:18px;z-index:5;background:rgba(17,17,19,.86);color:#fff;font:600 12px/1 var(--mono);padding:6px 8px;border-radius:6px}
.box{display:flex;align-items:center;justify-content:center;border-radius:8px;overflow:hidden;position:relative;max-width:100%}
.frame{container-type:inline-size;position:relative;overflow:hidden;width:100%;max-width:100%}
.inner{position:absolute;left:50%;top:50%;transform-origin:center}
.gnd{position:absolute;inset:-50%}
.stage{position:absolute;inset:0;perspective:220cqw}
.ph{position:absolute;aspect-ratio:417/876;transform-style:preserve-3d;filter:drop-shadow(0 2cqw 2.4cqw rgba(0,0,0,.25))}
.ph .bd{position:absolute;inset:0;border-radius:12% / 5.6%;background:#16161A;padding:2.9%}
.ph .sc{position:relative;width:100%;height:100%;border-radius:9.8% / 4.5%;background:#F6F6F8;overflow:hidden;display:flex;flex-direction:column;gap:3%;padding:16% 8% 0}
.ph .sc i{display:block;height:2.4%;border-radius:2px;background:#DCDCE2}
.ph .sc i.t{height:3.4%;width:55%;background:#C4C4CC}
.ph .sc i.c{height:12%;background:#fff;border:1px solid #E3E3E8}
.ph .sc i:nth-child(4n){width:72%}
.ph .sc b{position:absolute;left:0;right:0;bottom:40%;text-align:center;font:600 1.6cqw/1.2 var(--mono);color:#7A7A84;letter-spacing:.06em;text-transform:uppercase;padding:0 6%}
.ph .isl{position:absolute;left:37%;right:37%;top:2.2%;height:2.4%;background:#000;border-radius:99px}
.wd{position:absolute;transform:translate(-50%,-50%);font-family:var(--film);font-weight:800;letter-spacing:-.02em;line-height:1.05;text-align:center;white-space:pre-line;width:90%}
.wd.logo{font:700 3cqw/1 var(--mono);border:.3cqw dashed currentColor;border-radius:1cqw;padding:2cqw;width:auto;opacity:.75}
.arrows{position:absolute;inset:0;width:100%;height:100%;z-index:4;pointer-events:none}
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
.f .none{color:#F87171}
textarea{width:100%;min-height:38px;resize:vertical;background:var(--raise);border:1px solid transparent;border-radius:8px;color:var(--fg);font:400 13px/1.4 var(--sans);padding:8px 10px;margin-top:2px}
textarea:focus{outline:none;border-color:var(--accent)}
.note{color:var(--fg3);font-size:12px;margin:0}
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
      <p class="how">The plan of the film, before anything renders. Leave a note on any shot, then copy your notes and paste them to the agent.</p>
      <div class="act"><span class="toast" id="toast" aria-live="polite"></span><button class="b" id="copy">Copy notes</button></div>
    </div>
  </header>
  <main class="grid" id="board"></main>
  <p class="note">Frames are sketches of each shot's framing, worked out from the script: the screens are drawn as placeholders with their names. The render shows the app itself.</p>
  <textarea id="copyfall" hidden aria-label="Notes to copy"></textarea>
</div>
<script>
const B = %DATA%;
const $ = id => document.getElementById(id);
const fmt = t => `${Math.floor(t/60)}:${(t%60).toFixed(1).padStart(4,'0')}`;
const esc = s => String(s).replace(/[&<>"]/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c]));
const key = 'board:' + B.film;
let notes = {}; try { notes = JSON.parse(localStorage.getItem(key) || '{}'); } catch (e) {}
let shape = B.shapes[0];

$('meta').innerHTML = [
  `${B.duration.toFixed(0)} s`,
  `${B.scenes.length} scene${B.scenes.length === 1 ? '' : 's'} · ${B.shots.length} shot${B.shots.length === 1 ? '' : 's'}`,
  B.shapes.map(s => s.name).join(' · '),
].map(m => `<span>${esc(m)}</span>`).join('');

// The camera's move, drawn on the frame as arrows, in a box 160 wide and
// as tall as the frame's shape makes it (so the arrows keep their shape).
function arrows(move, ratio) {
  const H = 160 / ratio, s = Math.min(1, H / 90);
  const corner = out => [[1,1],[-1,1],[1,-1],[-1,-1]].map(([sx, sy]) => {
    const x = sx > 0 ? 20 * s : 160 - 20 * s, y = sy > 0 ? 16 * s : H - 16 * s;
    const p = [x, y], q = [x + sx * 12 * s, y + sy * 7 * s];
    const [a, b] = out ? [q, p] : [p, q];
    return `M${a[0]} ${a[1]} L${b[0]} ${b[1]}`; });
  const top = 0.22 * H, low = 0.88 * H;
  const paths = {
    push: corner(false), into: corner(false), pull: corner(true),
    'turn-left': [`M${80 + 48 * s} ${top} Q80 ${top - 16 * s} ${80 - 0 * s} ${top - 4 * s}`],
    'turn-right': [`M${80 - 48 * s} ${top} Q80 ${top - 16 * s} ${80 + 0 * s} ${top - 4 * s}`],
    'pan-left': [`M${80 + 30 * s} ${low} L${80 - 20 * s} ${low}`],
    'pan-right': [`M${80 - 30 * s} ${low} L${80 + 20 * s} ${low}`],
    'pan-up': [`M${160 - 10 * s} ${H / 2 + 15 * s} L${160 - 10 * s} ${H / 2 - 15 * s}`],
    'pan-down': [`M${160 - 10 * s} ${H / 2 - 15 * s} L${160 - 10 * s} ${H / 2 + 15 * s}`],
  }[move];
  if (!paths) return '';
  return `<svg class="arrows" viewBox="0 0 160 ${H}" aria-hidden="true"><defs><marker id="ah" viewBox="0 0 10 10" refX="7" refY="5" markerWidth="3.2" markerHeight="3.2" orient="auto"><path d="M0 0 L10 5 L0 10 z" fill="#FF6B00"/></marker></defs>
    ${paths.map(d => `<path d="${d}" fill="none" stroke="rgba(17,17,19,.5)" stroke-linecap="round" vector-effect="non-scaling-stroke" style="stroke-width:5px"/>`).join('')}
    ${paths.map(d => `<path d="${d}" fill="none" stroke="#FF6B00" stroke-linecap="round" marker-end="url(#ah)" vector-effect="non-scaling-stroke" style="stroke-width:2.6px"/>`).join('')}</svg>`;
}

function ground(g) {
  const c = g.colours.length ? g.colours : ['#EDEFF3', '#D5D9E1'];
  const top = c[0], bottom = c[1] || c[0];
  const glows = c.slice(2).map((x, i) => `radial-gradient(40% 40% at ${i % 2 ? 78 : 22}% ${i % 2 ? 72 : 28}%, ${x}AA, transparent 70%)`);
  return [...glows, `linear-gradient(180deg, ${top}, ${bottom})`].join(',');
}

function words(w) {
  const style = `left:${w.x * 100}%;top:${w.y * 100}%;color:${w.colour};font-size:${w.size * 100}cqw`;
  if (w.logo) return `<div class="wd logo" style="left:${w.x * 100}%;top:${w.y * 100}%;color:${w.colour}">${esc(w.text)}</div>`;
  const html = esc(w.text).replace(/\{([^}]*)\}/g, (_, x) => `<span style="color:${w.accent || 'inherit'}">${x}</span>`);
  return `<div class="wd" style="${style}">${html}</div>`;
}

function phone(p, ratio) {
  // Its height is a fraction of the frame's; its width follows.
  const h = p.height * 100, w = p.height * (417 / 876) / ratio * 100;
  return `<div class="ph" style="left:${(p.x * 100 - w / 2).toFixed(2)}%;top:${(p.y * 100 - h / 2).toFixed(2)}%;height:${h.toFixed(2)}%;transform:rotateY(${-p.yaw}deg) rotateX(${-p.pitch}deg)">
    <div class="bd"><div class="sc"><i class="t"></i><i></i><i class="c"></i><i></i><i></i><i></i><i></i><b>${esc(p.screen)}</b></div><div class="isl"></div></div></div>`;
}

// One shot's frame in the chosen shape: the film's frame kept whole and
// the ground grown round it, then the scene's nudge.
function frame(s) {
  const film = B.width / B.height, out = shape.width / shape.height;
  const nudge = shape.nudges[s.sceneName] || {x: 0, y: 0, scale: 1};
  // The film's frame inside the shape, as fractions of the shape's frame.
  const fw = film >= out ? 1 : film / out, fh = film >= out ? out / film : 1;
  const px = nudge.x / (B.width / 2) * fw * 100, py = nudge.y / (B.height / 2) * fh * 100;
  return `<div class="frame" style="aspect-ratio:${shape.width}/${shape.height};background:${ground(s.ground)}">
    <div class="inner" style="width:${fw * 100}%;height:${fh * 100}%;transform:translate(calc(-50% + ${px}cqw), calc(-50% + ${py}cqw)) scale(${nudge.scale})">
      <div class="stage" style="container-type:inline-size">
        ${s.drawn.filter(w => w.behind).map(words).join('')}
        ${s.phones.map(p => phone(p, film)).join('')}
        ${s.drawn.map(words).join('')}
      </div>
    </div>
    ${arrows(s.move, shape.width / shape.height)}
  </div>`;
}

function field(label, html) { return `<div class="f"><span>${label}</span>${html}</div>`; }

function render() {
  const notesKey = i => shape === B.shapes[0] ? String(i) : `${shape.name}|${i}`;
  $('board').innerHTML = '';
  B.shots.forEach((s, i) => {
    const first = i === 0 || B.shots[i - 1].scene !== s.scene;
    const card = document.createElement('article');
    card.className = 'card' + (first ? ' first' : '');
    const actions = s.actions.length
      ? (s.actions.length === 1 ? `<p>${esc(s.actions[0])}</p>` : `<ul>${s.actions.map(a => `<li>${esc(a)}</li>`).join('')}</ul>`)
      : '<p class="none">Nothing happens in the app</p>';
    card.innerHTML = `
      <div class="scn"><b>Scene ${s.scene + 1}</b> ${esc(s.sceneName)}<span class="sw">${s.ground.colours.map(c => `<i style="background:${c}"></i>`).join('')}</span></div>
      <div class="fw"><div class="box">${frame(s)}</div><span class="badge">${String(i + 1).padStart(2, '0')}</span></div>
      <div class="body">
        <div class="ht"><h3>${esc(s.phones.map(p => p.screen).join(' + ') || s.sceneName)}</h3><span class="tm">${fmt(s.from)} – ${fmt(s.to)} · ${(s.to - s.from).toFixed(1)} s</span></div>
        ${field('App', actions)}
        ${field('Camera', `<p>${esc(s.camera)}</p>`)}
        ${s.words.length ? field('On screen', `<p class="os">${s.words.map(esc).join('<br>')}</p>`) : ''}
        ${s.voice.length ? field('Voice', `<p class="vo">“${s.voice.map(esc).join(' ')}”</p>`) : ''}
        ${s.sounds.length ? field('Sound', `<p class="sd">${s.sounds.map(esc).join(' · ')}</p>`) : ''}
        ${s.then ? field('Then', `<p class="jn">${esc(s.then)} into scene ${s.scene + 2}</p>`) : ''}
        <textarea id="note-${i}" aria-label="Note on shot ${i + 1}" placeholder="Note on this shot${shape === B.shapes[0] ? '' : ' in ' + esc(shape.name)}">${esc(notes[notesKey(i)] || '')}</textarea>
      </div>`;
    card.querySelector('textarea').addEventListener('input', e => {
      notes[notesKey(i)] = e.target.value;
      try { localStorage.setItem(key, JSON.stringify(notes)); } catch (_) {}
    });
    $('board').append(card);
  });
}

if (B.shapes.length > 1) {
  const seg = $('shapes');
  seg.hidden = false;
  seg.innerHTML = B.shapes.map((s, j) => `<button data-j="${j}" aria-pressed="${j === 0}">${esc(s.name)}</button>`).join('');
  seg.querySelectorAll('button').forEach(b => b.addEventListener('click', () => {
    shape = B.shapes[+b.dataset.j];
    seg.querySelectorAll('button').forEach(x => x.setAttribute('aria-pressed', String(x === b)));
    render();
  }));
}
render();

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
