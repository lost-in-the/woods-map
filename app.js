{
/* Woods Map prototype. Data comes from data/data.json (or data/<app>/data.json with ?app=<app>), exported from a Woods index. */
const APP_DIR = (n => n ? `data/${n}/` : 'data/')((new URLSearchParams(location.search).get('app') || '').replace(/[^a-z0-9-]/g, ''));
const $ = (s, r = document) => r.querySelector(s);
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({'&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;'}[c]));
const store = {
  get(k, d) { try { const v = localStorage.getItem('wm:' + k); return v ? JSON.parse(v) : d; } catch (e) { return d; } },
  set(k, v) { try { localStorage.setItem('wm:' + k, JSON.stringify(v)); } catch (e) {} }
};
let D, U, OUT = {}, IN = {}, SRC = null;
const S = {
  view: 'home', unit: store.get('unit', null), flow: store.get('flow', 'ArticlesController#publish'),
  dial: 'close', plumb: false, marks: true, area: 'Publishing', mentions: false, expanded: {}, ask: null,
  chapter: 0, step: 0, az: false, compare: true,
  trail: store.get('trail', []), pins: store.get('pins', []), reviewed: store.get('reviewed', {})
};
const FAM_COLOR = f => `var(--${f})`;
const VIEWS = ['home', 'map', 'area', 'unit', 'flow', 'changes'];

/* ---------- helpers ---------- */
const unitName = id => U[id] ? U[id].label : id;
const ulink = (id, text) => U[id]
  ? `<a href="#unit" data-unit="${esc(id)}" data-open="${esc(id)}"${dead(id) ? ' class="deadlink"' : ''}>${esc(text ?? U[id].label)}</a>${deadPill(id)}`
  : `<span>${esc(text ?? id)}</span>`;
// A callback or check written as a bare block shows its code, then where it lives.
const codeName = (s, mono = true) => { const m = /^(.*) \(block, ([^)]*)\)$/.exec(s ?? ''); const w = t => mono ? `<span class="mono">${esc(t)}</span>` : esc(t); return m ? `${w(m[1])} <span class="small faint">block in ${esc(m[2])}</span>` : w(s); };
// A route that `resource :x` draws but no action or template answers: a request there fails.
const dead = id => !!U[id]?.facts?.noAction;
const deadPill = id => dead(id) ? '<span class="pill dead" title="No controller action or template answers this route">no action</span>' : '';
const kindPill = id => U[id] ? `<span class="pill">${esc(U[id].kindLabel)}</span>` : '';
const chgPill = id => !U[id] || !S.marks ? '' : U[id].new ? '<span class="pill new">new</span>' : U[id].changed ? '<span class="pill chg">changed</span>' : '';
const areaOf = id => D.areas.find(a => a.id === U[id]?.area);
const layerOf = id => D.layers.find(l => l.id === U[id]?.layer);
function flowTitle(e) {
  const f = D.flows[e];
  if (f && f.route) return `${f.route.verb} ${f.route.path}`;
  if (e.endsWith('#perform')) return `${e.replace('#perform', '')} runs`;
  return e;
}
function condText(c) { const m = /^(if|unless) (.+)$/.exec(c || ''); return m ? `only ${m[1] === 'if' ? 'when' : 'unless'} <code>${esc(m[2])}</code>${m[1] === 'if' ? ' is true' : ''}` : esc(c); }
function flowArea(e) { const id = e.split('#')[0]; return U[id]?.area || 'Shared'; }
function flowsLoading(id) { return Object.keys(D.flows).filter(e => D.flows[e].stops.some(st => st.kind === 'controller' && (OUT[st.unit] || []).some(o => o.via === 'loads' && o.to === id))); }
function flowsThrough(id) { return Object.keys(D.flows).filter(e => D.flows[e].stops.some(s => s.unit === id)); }

/* ---------- navigation and trail ---------- */
function go(view, opts = {}) {
  if (opts.unit) { if (opts.unit !== S.unit) S.colUse = null; S.unit = opts.unit; store.set('unit', S.unit); }
  if (opts.flow) { if (opts.flow !== S.flow && S.view !== 'changes') { S.fromChapter = false; S.flowChap = null; } S.flow = opts.flow; store.set('flow', S.flow); }
  if (opts.area) S.area = opts.area;
  if (opts.chapter !== undefined) { S.chapter = opts.chapter; S.step = opts.step || 0; }
  S.view = view;
  const label = view === 'unit' ? unitName(S.unit) : view === 'flow' ? flowTitle(S.flow) : view === 'area' ? areaName(S.area) : {home: 'Start', map: 'Map', changes: 'Changes'}[view];
  const last = S.trail[S.trail.length - 1];
  const entry = {view, id: view === 'unit' ? S.unit : view === 'flow' ? S.flow : view === 'area' ? S.area : null, label};
  if (!last || last.view !== entry.view || last.id !== entry.id) { S.trail.push(entry); S.trail = S.trail.slice(-8); store.set('trail', S.trail); }
  // Every page gets its own history entry, so Back returns to the previous profile, not the previous view
  const st = {view, unit: S.unit, flow: S.flow, area: S.area};
  const cur = history.state;
  if (!cur || cur.view !== view || cur[view] !== st[view]) history.pushState(st, '', '#' + view);
  render();
  window.scrollTo(0, 0);
}
function fromHash(e) {
  const st = e && e.state;
  if (st && VIEWS.includes(st.view)) { if (U[st.unit]) S.unit = st.unit; if (D.flows[st.flow]) S.flow = st.flow; if (st.area) S.area = st.area; S.view = st.view; return render(); }
  const h = location.hash.slice(1); S.view = VIEWS.includes(h) ? h : 'home'; if (S.view === 'unit' && !U[S.unit]) S.view = 'home'; render(); }
window.addEventListener('popstate', fromHash);

function renderTrail() {
  const pins = S.pins.filter(id => U[id]);
  const t = S.trail.slice(-6);
  $('#trail').innerHTML =
    `<button data-go="home" title="Go back to the start page">Back to start</button>` +
    (pins.length ? `<span class="lab">Pinned</span><div class="pins">${pins.map(id => `<button data-open="${esc(id)}" data-unit="${esc(id)}">${esc(unitName(id))}</button>`).join('')}</div>` : '') +
    `<span class="lab">Your trail</span>` +
    t.map((e, i) => `${i ? '<span class="sep">›</span>' : ''}<button data-trail="${S.trail.length - t.length + i}" ${i === t.length - 1 ? 'aria-current="page"' : ''}>${esc(e.label)}</button>`).join('');
}

/* ---------- search: pick, don't recall ---------- */
const searchIndex = () => {
  const items = Object.values(U).map(u => ({type: 'unit', id: u.id, text: u.label, sub: `${u.kindLabel} · ${u.area}`, imp: u.importance, plumb: u.plumbing,
    hay: (u.label + ' ' + (u.facts.path || '') + ' ' + u.kindLabel + ' ' + u.area).toLowerCase()}));
  for (const e of Object.keys(D.flows)) items.push({type: 'flow', id: e, text: flowTitle(e), sub: `What happens · ${e}`, imp: 0, hay: (flowTitle(e) + ' ' + e).toLowerCase()});
  // Commits, by message or sha: a reviewer often starts from a PR title, not a class name.
  const chi = new Map((D.changes?.chapters || []).map((ch, i) => [ch.commit.sha, i]));
  for (const c of D.changes?.commits || []) {
    const ci = chi.get(c.sha);
    items.push({type: 'commit', id: c.sha, chapter: ci, text: c.message, sub: ci === undefined ? (/^Merge (pull request|branch)/.test(c.message) ? `Merge commit ${c.sha} · its commits are listed on their own` : `Commit ${c.sha} · changes no mapped app code`) : `Commit ${c.sha} · chapter ${ci + 1} of the review`,
      imp: 0, hay: (c.message + ' ' + c.sha + ' commit').toLowerCase()});
  }
  return items;
};
let IDX = [];
function search(q) {
  const words = q.toLowerCase().trim().split(/\s+/).filter(Boolean).map(w => w.replace(/(ies)$/, 'y').replace(/s$/, ''));
  if (!words.length) return [];
  return IDX.map(it => {
    let s = 0;
    for (const w of words) {
      const i = it.hay.indexOf(w);
      if (i < 0) return null;
      s += i === 0 ? 3 : /[\s:_/#.]/.test(it.hay[i - 1]) ? 2 : 1;
    }
    const lab = it.text.toLowerCase().replace(/^.*::/, '');
    if (words.length === 1 && (lab === words[0] || lab === words[0] + 's')) s += 4;
    return {...it, score: s + it.imp * 3 - (it.plumb ? 3 : 0) - (it.type === 'flow' ? 1.5 : it.type === 'commit' ? 2 : 0)};
  }).filter(Boolean).sort((a, b) => b.score - a.score).slice(0, 12);
}
let suggOn = -1, suggList = [];
function showSugg() {
  const q = $('#q').value; suggList = search(q); suggOn = suggList.length ? 0 : -1;
  const box = $('#sugg');
  if (!q.trim()) { box.classList.remove('open'); return; }
  box.innerHTML = suggList.length
    ? suggList.map((it, i) => `<button role="option" data-i="${i}" class="${i === suggOn ? 'on' : ''}"><span>${esc(it.text)}</span><span class="small muted">${esc(it.sub)}</span></button>`).join('')
    : `<div class="empty">Nothing matches “${esc(q)}”. Try one word, or <a href="#map" data-go="map">browse the map</a>.</div>`;
  box.classList.add('open');
}
function pickSugg(i) {
  const it = suggList[i]; if (!it) return;
  $('#sugg').classList.remove('open'); $('#q').value = ''; $('#q').blur();
  if (it.type === 'commit') { S.az = false; if (it.chapter === undefined) return go('changes'); go('changes', {chapter: it.chapter, step: 0}); return showStep(); }
  it.type === 'unit' ? go('unit', {unit: it.id}) : go('flow', {flow: it.id});
}
$('#q').addEventListener('input', showSugg);
$('#q').addEventListener('keydown', e => {
  if (e.key === 'ArrowDown' || e.key === 'ArrowUp') { e.preventDefault(); suggOn = Math.max(0, Math.min(suggList.length - 1, suggOn + (e.key === 'ArrowDown' ? 1 : -1))); [...$('#sugg').children].forEach((b, i) => b.classList.toggle('on', i === suggOn)); }
  if (e.key === 'Enter') { e.preventDefault(); pickSugg(suggOn); }
  if (e.key === 'Escape') { $('#sugg').classList.remove('open'); }
});
$('#q').addEventListener('blur', () => setTimeout(() => $('#sugg').classList.remove('open'), 200));

/* ---------- Ask (home) ---------- */
const ICON = {
  where: '<path d="M12 21s-7-6.2-7-11a7 7 0 0 1 14 0c0 4.8-7 11-7 11z"/><circle cx="12" cy="10" r="2.5"/>',
  what: '<rect x="4" y="4" width="16" height="16" rx="3"/><path d="M8 9h8M8 13h8M8 17h5"/>',
  when: '<path d="M4 12h4l3-6 4 12 3-6h2"/>',
  uses: '<circle cx="6" cy="12" r="2.5"/><circle cx="18" cy="6" r="2.5"/><circle cx="18" cy="18" r="2.5"/><path d="M8.3 11l7.4-4M8.3 13l7.4 4"/>',
  changed: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4"/><circle cx="12" cy="12" r="4"/>'
};
const svgIcon = k => `<svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICON[k]}</svg>`;
const QUESTIONS = [
  ['where', 'Where is something?', 'Browse the app by area, no names needed'],
  ['what', 'What does something do?', 'Open a profile: its data, rules and links'],
  ['when', 'What happens when…?', 'Follow a request or job from start to end'],
  ['uses', 'What depends on something?', 'Open a part; the left column lists what uses it, layer by layer'],
  ['changed', 'What changed recently?', 'Review the latest changes as a short story']
];
function topUnits(filter, n) { return Object.values(U).filter(u => !u.plumbing && filter(u)).sort((a, b) => b.importance - a.importance).slice(0, n); }
function unitRows(list, sub) {
  return `<div class="rows">${list.map(u => `<div class="row"><div>${ulink(u.id)} ${chgPill(u.id)}</div><span class="pill">${esc(u.kindLabel)}</span><div class="sub">${esc(sub ? sub(u) : u.purpose || u.area)}</div></div>`).join('')}</div>`;
}
function askPanel(k) {
  if (k === 'where') return `<div class="pick"><p class="muted">${D.app.name} has ${D.areas.filter(a => a.id !== 'Shared').length} feature areas, plus shared code they all use. Each card shows an area's most connected parts. To see everything, <a href="#map" data-go="map">open the whole map</a>.</p>
    <div class="questions">${D.areas.filter(a => a.id !== 'Shared').map(a => `<div class="card"><h3>${esc(a.name)}</h3><p class="small muted" style="margin:2px 0 10px">${esc(a.note)}</p>
    ${topUnits(u => u.area === a.id && ['model', 'controller', 'service', 'job'].includes(u.kind), 4).map(u => `<div style="margin:3px 0">${ulink(u.id)} <span class="faint small">${esc(u.kindLabel)}</span></div>`).join('')}
    <button class="small" style="margin-top:8px" data-area="${esc(a.id)}">Open ${esc(a.name)}</button></div>`).join('')}</div></div>`;
  if (k === 'what' || k === 'uses') {
    const recent = [...new Set(S.trail.filter(t => t.view === 'unit' && U[t.id]).map(t => t.id).reverse())].slice(0, 5);
    const verb = k === 'uses' ? 'uses' : 'does';
    return `<div class="pick">${recent.length ? `<div class="grouphead">You looked at these recently</div>${unitRows(recent.map(id => U[id]))}` : ''}
      <div class="grouphead">The app's main parts, most connected first</div>${unitRows(topUnits(u => ['model', 'controller', 'service', 'job', 'mailer'].includes(u.kind), 10))}
      <p class="small muted">Not here? Type one word in the search box above, for example “invoice”. Pick any name to see what it ${verb}.</p></div>`;
  }
  if (k === 'when') {
    const groups = {};
    for (const e of Object.keys(D.flows)) (groups[flowArea(e)] ||= []).push(e);
    return `<div class="pick">${D.areas.filter(a => groups[a.id]).map(a => `<div class="grouphead">${esc(a.name)}</div><div class="rows">${groups[a.id].sort((x, y) => D.flows[y].stops.length - D.flows[x].stops.length).slice(0, 8).map(e => `<div class="row"><div><a href="#flow" data-flow="${esc(e)}">${esc(flowTitle(e))}</a></div><span class="small muted">${D.flows[e].stops.length} stops</span><div class="sub mono">${esc(e)}</div></div>`).join('')}</div>`).join('')}</div>`;
  }
  if (k === 'changed') { const c = D.changes, chs = c.chapters; return `<div class="pick card"><p style="margin:0 0 10px">${chs.length === c.commits.length ? `${c.commits.length} commits` : `${chs.length} of ${c.commits.length} commits`} changed ${changedParts().length} parts of the app. ${(l => `The latest to change app code is <b>${esc(l.message)}</b>, ${esc(when(l.date))}.`)(chs.map(x => x.commit).sort((a, b) => b.date.localeCompare(a.date))[0])} The review reads them riskiest first, not by date.</p>
    <div class="rows">${c.chapters.map((ch, i) => `<div class="row"><div><a href="#changes" data-chapter="${i}" data-step="0"><b>${i + 1}. ${esc(ch.commit.message)}</b></a></div><span class="pill ${i === 0 ? 'risk' : ''}">${i === 0 ? 'read first' : 'then'}</span><span class="small muted">${esc(when(ch.commit.date || (c.commits.find(x => x.sha === ch.commit.sha) || {}).date || ''))}</span><div class="sub">${esc(ch.why.join('; '))}</div></div>`).join('')}</div>
    <div style="margin-top:12px"><button class="primary" data-go="changes">Start the review</button></div></div>`; }
  return '';
}
function viewHome() {
  const last = S.trail.slice().reverse().find(t => t.view === 'unit' || t.view === 'flow');
  return `<section><h1>What do you want to know about ${esc(D.app.name)}?</h1>
    <p class="lead">${esc(D.app.about)} Pick a question; you can always get back here from the bar at the bottom.</p>
    ${last ? `<div class="resume"><span class="muted">Pick up where you left off:</span><button ${last.view === 'unit' ? `data-open="${esc(last.id)}"` : `data-flow="${esc(last.id)}"`}>${esc(last.label)}</button></div>` : ''}
    <div class="questions">${QUESTIONS.map(([k, t, s]) => `<button class="q" data-ask="${k}" aria-pressed="${S.ask === k}">${svgIcon(k)}<div><b>${esc(t)}</b><span>${esc(s)}</span></div></button>`).join('')}</div>
    ${S.ask ? askPanel(S.ask) : ''}</section>`;
}

/* ---------- Map: the areas, then one area as a ladder of layers ---------- */
function neighbours(id) {
  const m = new Map();
  for (const e of OUT[id] || []) if (e.fam !== 'tests') m.set(e.to, m.get(e.to) || e.fam);
  for (const e of IN[id] || []) if (e.fam !== 'tests') m.set(e.from, m.get(e.from) || e.fam);
  return m;
}
const byImp = (x, y) => (y.importance - x.importance) || x.label.localeCompare(y.label);
const areaUnits = id => Object.values(U).filter(u => u.area === id && (S.plumb || !u.plumbing) && u.kind !== 'caching');
const areaName = id => D.areas.find(a => a.id === id)?.name || id;
const changedCount = us => us.filter(u => u.changed || u.new).length;
const changedParts = () => Object.values(U).filter(u => u.changed && u.kind !== 'caching' && !/^app\//.test(u.id));
const when = iso => new Date(iso).toLocaleString(undefined, {month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit'});
function commitList() {
  const chi = new Map(D.changes.chapters.map((ch, i) => [ch.commit.sha, i]));
  const cs = [...D.changes.commits].sort((a, b) => b.date.localeCompare(a.date));
  const code = cs.filter(c => chi.has(c.sha)), other = cs.filter(c => !chi.has(c.sha));
  const row = (c, i) => `<tr><td class="small" style="white-space:nowrap">${esc(when(c.date))}${i === 0 && c === cs[0] ? ' <span class="pill">latest</span>' : ''}</td><td>${chi.has(c.sha) ? `<a href="#changes" data-chapter="${chi.get(c.sha)}" data-step="0">${esc(c.message)}</a>` : esc(c.message)} <span class="mono small faint">${esc(c.sha)}</span></td><td class="num">${c.files.length}</td></tr>`;
  const table = list => `<div class="tablebox"><table class="commits"><thead><tr><th>When</th><th>Commit, newest first</th><th class="num">Files</th></tr></thead><tbody>${list.map(row).join('')}</tbody></table></div>`;
  return (code.length > 8 ? `<details><summary>${code.length} commits that change app code, newest first</summary>${table(code)}</details>` : table(code))
    + (other.length ? `<details><summary>${other.length} more commit${other.length > 1 ? 's' : ''} changed no app code: dependencies, tests, assets or settings</summary>${table(other)}</details>` : '');
}
function mapTools() {
  return `<div class="atlas-tools"><button class="small" data-toggle="marks" aria-pressed="${S.marks}">Mark recent changes</button>
    <button class="small" data-toggle="plumb" aria-pressed="${S.plumb}">Show base classes and plumbing</button></div>`;
}
function viewMap() {
  const rows = D.areas.map(a => {
    const us = areaUnits(a.id).sort(byImp), ch = changedCount(us);
    return `<tr><td><b>${esc(a.name)}</b><div class="small muted">${esc(a.note)}</div></td>
      <td class="parts">${us.slice(0, 4).map(u => ulink(u.id)).join('<span class="faint">, </span>')}</td>
      <td class="num">${us.length}</td>
      <td>${S.marks && ch ? `<span class="pill chg">${ch} changed</span>` : ''}</td>
      <td><button class="small" data-area="${esc(a.id)}">Open ${esc(a.name)}</button></td></tr>`;
  }).join('');
  return `<section><h1>Map of ${esc(D.app.name)}</h1>
    <p class="lead">${esc(D.app.name)} is split into ${D.areas.length - 1} feature areas, plus shared code they all use. Open an area to see its parts in layers, from where requests come in down to the tables.</p>
    ${mapTools()}
    <div class="tablebox"><table class="areas"><thead><tr><th>Area</th><th>Most connected parts</th><th class="num">Parts</th><th>Changes</th><th></th></tr></thead><tbody>${rows}</tbody></table></div></section>`;
}
function areaLinks(id) {
  // Links from this area's parts to other areas, leaving out plain mentions and tests
  const out = {};
  for (const u of areaUnits(id)) for (const e of OUT[u.id] || []) {
    const v = U[e.to]; if (!v || v.area === id || e.fam === 'reference' || e.fam === 'tests' || (!S.plumb && v.plumbing)) continue;
    (out[v.area] ||= []).push([u.id, e.via, v.id]);
  }
  return Object.entries(out).sort((x, y) => y[1].length - x[1].length);
}
function viewArea() {
  const a = D.areas.find(x => x.id === S.area); if (!a) return viewMap();
  const us = areaUnits(a.id);
  const rows = D.layers.map(l => {
    let list = us.filter(u => u.layer === l.id).sort(byImp);
    const key = a.id + '|' + l.id, cap = S.expanded[key] ? 999 : 12;
    // Routes collapse into one chip per resource path, with its verbs: 177 routes read as ~40 places
    const deadN = l.id === 'entry' ? list.filter(u => dead(u.id)).length : 0;
    const res = l.id === 'entry' ? routeResources(list.filter(u => !dead(u.id))) : [];
    if (res.length || deadN) list = [...res, ...list.filter(u => u.kind !== 'route')];
    // Views sit behind their own button, so the controllers that own them come first
    const views = l.id === 'web' ? list.filter(u => u.kind === 'view_template') : [];
    const vkey = key + '|views';
    if (views.length) list = list.filter(u => u.kind !== 'view_template').concat(S.expanded[vkey] ? views : []);
    const chips = list.slice(0, cap).map(u => u.resource ? resourceChip(u) : `<button class="chip ${u.plumbing ? 'plumb' : ''} ${S.marks && (u.changed || u.new) ? 'chg' : ''}" data-open="${esc(u.id)}" data-unit="${esc(u.id)}"><span class="nm">${chipName(u)}</span>${chgPill(u.id)}</button>`).join('');
    const deadNote = deadN ? `<p class="small faint" style="margin:8px 0 0">${deadN} more route${deadN > 1 ? 's are' : ' is'} drawn in the routes file but no action answers ${deadN > 1 ? 'them' : 'it'}, so ${deadN > 1 ? 'they are' : 'it is'} left out.</p>` : '';
    return `<tr><th scope="row">${esc(l.name)}<div class="small faint" style="font-weight:400">${esc(l.note)}</div></th>
      <td>${deadNote ? '' : ''}${list.length ? `<div class="chips">${chips}</div>${list.length > cap ? `<button class="small" style="margin-top:8px" data-expand="${esc(key)}">Show ${list.length - cap} more</button> ` : ''}${views.length && !S.expanded[vkey] ? `<button class="small" style="margin-top:8px" data-expand="${esc(vkey)}">Show its ${views.length} view${views.length > 1 ? 's' : ''}</button>` : ''}` : '<span class="faint small">Nothing in this layer</span>'}${deadNote}</td></tr>`;
  }).join('');
  const links = areaLinks(a.id);
  const linkRows = links.map(([other, list]) => `<tr><td><button class="small" data-area="${esc(other)}">${esc(areaName(other))}</button></td><td class="num">${list.length}</td>
    <td class="small">${list.slice(0, 3).map(([f, via, t]) => `${ulink(f)} ${esc(D.viaWords[via] || via)} ${ulink(t)}`).join('<br>')}</td></tr>`).join('');
  return `<section><div class="crumbs"><a href="#map" data-go="map">Map</a> › ${esc(a.name)}</div><h1>${esc(a.name)}</h1>
    <p class="lead">${esc(a.note)}. ${us.length} parts, in layers from where requests come in down to the tables.</p>
    <div class="areapick" role="group" aria-label="Other areas">${D.areas.map(x => `<button class="small" data-area="${esc(x.id)}" aria-pressed="${x.id === a.id}">${esc(x.name)}</button>`).join('')}</div>
    ${mapTools()}
    <div class="tablebox"><table class="ladder"><tbody>${rows}</tbody></table></div>
    ${links.length ? `<h2 style="margin-top:28px">What ${esc(a.name)} uses in other areas</h2>
    <div class="tablebox"><table><thead><tr><th>Area</th><th class="num">Links</th><th>For example</th></tr></thead><tbody>${linkRows}</tbody></table></div>` : ''}</section>`;
}
function routeResources(list) {
  const m = new Map();
  for (const u of list) {
    const r = /^(GET|POST|PUT|PATCH|DELETE|ANY) (\S+)/.exec(u.label); if (!r || u.kind !== 'route') continue;
    const segs = r[2].replace(/\(\.:format\)$/, '').split('/');
    while (segs.length > 2 && /^(:\w+|new|edit)$/.test(segs[segs.length - 1])) segs.pop();
    const path = segs.join('/') || '/';
    const g = m.get(path) || {resource: true, path, verbs: new Set(), routes: [], importance: 0};
    g.verbs.add(r[1]); g.routes.push(u); g.importance = Math.max(g.importance, u.importance || 0);
    m.set(path, g);
  }
  for (const g of m.values()) {
    const ctl = g.routes.flatMap(u => (OUT[u.id] || []).filter(e => e.via === 'route_dispatch').map(e => e.to)).find(id => U[id]);
    g.open = ctl || g.routes[0].id; g.changed = g.routes.some(u => u.changed || u.new) || (ctl && U[ctl].changed);
  }
  for (const g of m.values()) if (g.verbs.has('PATCH')) g.verbs.delete('PUT');
  return [...m.values()].sort((x, y) => x.path.localeCompare(y.path));
}
function resourceChip(g) {
  const order = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'ANY'];
  const brk = t => esc(t).replace(/(\/|_)/g, '$1<wbr>');
  const title = g.routes.map(u => u.label).join('\n');
  return `<button class="chip ${S.marks && g.changed ? 'chg' : ''}" data-open="${esc(g.open)}" title="${esc(title)}" aria-label="${esc(g.path)}: ${g.routes.length} route${g.routes.length > 1 ? 's' : ''}, opens ${esc(U[g.open]?.label || '')}"><span class="nm">${brk(g.path)}<span class="verbs">${order.filter(v => g.verbs.has(v)).map(v => `<span class="verb">${v}</span>`).join(' ')}</span></span></button>`;
}
function chipName(u) {
  const brk = t => esc(t).replace(/(\/|::|_|\.)/g, '$1<wbr>').replace(/([a-z])([A-Z])/g, '$1<wbr>$2');
  let n = u.label.replace(/ \[format=json\]$/, '');
  const r = /^(GET|POST|PUT|PATCH|DELETE|ANY) (.+)$/.exec(n);
  if (r) return `<span class="verb">${r[1]}</span> ${brk(r[2])}`;
  const m = /^(.+)::(.+)$/.exec(n);
  if (m && D.areas.some(a => a.id === u.area && m[1].split('::')[0] === a.id)) return `<span class="ns">${esc(m[1])}::</span><wbr>${brk(m[2])}`;
  return brk(n);
}
/* ---------- Unit profile ---------- */
function factsHtml(u) {
  const f = u.facts || {}, out = [];
  if (u.kind === 'policy') out.push(`<div class="grouphead">Rules in this policy</div><div id="rules" class="small muted">Reading the rules…</div>`);
  const tbl = (head, rows) => `<div class="tablebox"><table><thead><tr>${head.map(h => `<th>${esc(h)}</th>`).join('')}</tr></thead><tbody>${rows.join('')}</tbody></table></div>`;
  if (u.kind === 'model') {
    const tableId = 'table:' + (f.table || '');
    out.push(`<p class="small">Stored in ${U[tableId] ? ulink(tableId) : esc(f.table)}. Inherits from ${ulink(f.parent, f.parent)}${f.concerns?.length ? `, and includes ${f.concerns.map(c => ulink(c, c)).join(', ')}` : ''}.</p>`);
    out.push(`<div class="grouphead">Callbacks written in this app, in run order</div>`);
    out.push(f.callbacks.length ? tbl(['When', 'Runs', 'Effect'], f.callbacks.map(c => `<tr><td class="mono">${esc(c.event)}</td><td>${codeName(c.name)}${c.if ? `<div class="small muted">${esc(c.if)}</div>` : ''}</td><td class="small">${c.effects.length ? c.effects.map(fx => (m => m && U[m[2]] ? `${esc(m[1])} ${ulink(m[2], m[2])}` : esc(fx))(fx.match(/^(enqueues|delivers|calls) ([\w:]+)$/))).join('; ') : '—'}</td></tr>`)) : '<p class="small muted">None.</p>');
    if (f.framework_callbacks) out.push(`<p class="small faint">${f.framework_callbacks} more callbacks come from Rails itself and are hidden.</p>`);
    out.push(`<div class="grouphead">Associations</div>` + tbl(['Kind', 'Name', 'Model'], f.associations.map(a => `<tr><td class="mono small">${esc(a[0])}</td><td class="mono">${esc(a[1])}</td><td>${ulink(a[2], a[2])}${a[3] ? ` <span class="faint small">through ${esc(a[3])}</span>` : ''}</td></tr>`)));
    if (f.methods?.length) {
      const groups = new Map(); for (const m of f.methods) { const o = m[3] || u.id; if (!groups.has(o)) groups.set(o, []); groups.get(o).push(m); }
      const order = [...groups.keys()].sort((a, b) => (a === u.id ? -1 : b === u.id ? 1 : 0) || groups.get(b).length - groups.get(a).length);
      const pub = f.methods.filter(m => m[2] === 'public').length;
      const nm = m => `<code title="${esc(`${m[2]} ${m[1]} method, line ${m[4] ?? '?'} of ${m[3] || u.id}`)}">${m[1] === 'class' ? 'self.' : ''}${esc(m[0])}</code>`;
      out.push(`<details id="methbox"><summary>${f.methods.length} methods <span class="small faint" style="margin-left:6px">${pub} public, written in ${groups.size} file${groups.size > 1 ? 's' : ''}</span></summary>${tbl(['Written in', 'Methods'], order.map(o => { const ms = groups.get(o), p = ms.filter(m => m[2] === 'public'), q = ms.filter(m => m[2] !== 'public');
        return `<tr><td>${o === u.id ? `<b>${esc(u.label)}</b> itself` : ulink(o, o)}</td><td class="small methods">${p.length ? `<div><span class="mlab">Public</span>${p.map(nm).join(' ')}</div>` : ''}${q.length ? `<div class="faint"><span class="mlab">Private</span>${q.map(nm).join(' ')}</div>` : ''}</td></tr>`; }))}<p class="small faint">Public methods are the ones other code can call. Hover a name for its line.</p></details>`);
    }
    out.push(checksHtml(u, tbl), rulesHtml(u, tbl));
    if (f.scopes.length && !(f.scope_bodies || []).length) out.push(`<div class="grouphead">Scopes</div><div class="badges">${f.scopes.map(s => `<span class="beacon">${esc(s)}</span>`).join('')}</div>`);
    const cu = S.colUse && S.colUse.startsWith(u.id + '|') ? S.colUse.slice(u.id.length + 1) : null;
    out.push(`<details id="colbox"${cu || S.colOpen === u.id ? ' open' : ''}><summary>${f.columns.length} table columns <span class="small faint" style="margin-left:6px">and where each is used</span></summary>${tbl(['Column', 'Type', ''], f.columns.map(c => `<tr><td class="mono">${esc(c[0])}</td><td class="small muted">${esc(c[1])}</td><td>${c[0] === 'id' ? '' : `<button class="small" data-coluse="${esc(u.id + '|' + c[0])}">Where it is used</button>`}</td></tr>`))}</details>`);
  } else if (u.kind === 'controller') {
    out.push(`<div class="grouphead">Actions and the checks that run first</div>` + tbl(['Action', 'Route', 'App checks'], f.actions.map(a => `<tr><td class="mono">${esc(a.name)}</td><td>${a.path ? `<a href="#flow" data-flow="${esc(u.id + '#' + a.name)}">${esc(a.verb + ' ' + a.path)}</a>` : '—'}</td><td class="small">${a.filters.length ? a.filters.map(x => codeName(x, false)).join(', ') : '—'}</td></tr>`)));
    if (f.framework_filters) out.push(`<p class="small faint">${f.framework_filters} more checks come from Rails itself and are hidden.</p>`);
    if (f.filters.length) out.push(`<div class="grouphead">Checks (before_action and friends)</div>` + tbl(['Kind', 'Check', 'Defined in'], f.filters.map(x => `<tr><td class="mono small">${esc(x.kind)}</td><td>${codeName(x.name)}</td><td>${ulink(x.owner, x.owner)}</td></tr>`)));
  } else if (u.kind === 'job') {
    out.push(`<p>Runs on the <b>${esc(f.queue || 'default')}</b> queue${f.params?.length ? ` with ${f.params.map(p => `<code>${esc(p)}</code>`).join(', ')}` : ''}.</p>`);
    for (const [k, v] of Object.entries(f.effects || {})) out.push(`<p class="small">${esc(k.replace(/_/g, ' '))}: ${v.map(x => ulink(x, x)).join(', ')}</p>`);
  } else if (u.kind === 'mailer') {
    out.push(tbl(['Email', 'Template'], f.actions.map(a => `<tr><td class="mono">${esc(a)}</td><td class="small">${(f.templates[a] || []).map(t => esc(t.replace('app/views/', ''))).join('<br>')}</td></tr>`)));
  } else if (u.kind === 'service') {
    out.push(`<p>Call it with ${(f.entry || []).filter(m => m !== 'unknown').map(m => `<code>${esc(m)}</code>`).join(', ') || 'its public methods'}.</p>`);
    for (const [k, v] of Object.entries(f.effects || {})) out.push(`<p class="small">${esc(k.replace(/_/g, ' '))}: ${[...new Set(v)].map(x => ulink(x, x)).join(', ')}</p>`);
  } else if (u.kind === 'route') {
    const ctl = f.to?.split('#')[0]; const cid = Object.keys(U).find(k => U[k].kind === 'controller' && k.toLowerCase().replace(/::/g, '/') === (ctl + 'controller').replace(/_/g, '')) ;
    out.push(`<p>Sends <code>${esc(f.verb)} ${esc(f.path)}</code> to <code>${esc(f.to)}</code>.</p>`);
    if (f.noAction) out.push(`<div class="callout"><b>Nothing answers this route.</b> The controller has no <code>${esc(f.to.split('#')[1])}</code> action and there is no template for it, so a request here fails. A line like <code>resource :${esc(f.to.split('#')[0].split('/').pop().replace(/s$/, ''))}</code> in <code>config/routes.rb</code> draws all seven routes unless it says <code>only:</code>.</div>`);
    const fl = Object.keys(D.flows).find(e => D.flows[e].route && D.flows[e].route.path === f.path && D.flows[e].route.verb === f.verb);
    if (fl) out.push(`<p><button class="primary" data-flow="${esc(fl)}">Follow this request</button></p>`);
  } else if (u.kind === 'database_table' || u.kind === 'database_view') {
    out.push(`<p class="small">Used by ${(f.models || []).map(m => ulink(m, m)).join(', ') || 'no model'}.</p>` + tbl(['Column', 'Type'], f.columns.map(c => `<tr><td class="mono">${esc(c[0])}</td><td class="small muted">${esc(c[1])}</td></tr>`)));
  } else if (u.kind === 'concern') {
    out.push(`<p class="small">A ${esc(f.scope || '')} concern. Adds methods ${(f.methods || []).map(m => `<code>${esc(m)}</code>`).join(', ') || '—'}${f.callbacks?.length ? `, callbacks ${f.callbacks.map(c => codeName(c)).join(', ')}` : ''}${f.scopes?.length ? `, scopes ${f.scopes.map(c => `<code>${esc(c)}</code>`).join(', ')}` : ''}.</p>`);
    out.push(rulesHtml(u, tbl));
  }
  if (u.kind === 'concern') out.splice(out.length - 1, 0, checksHtml(u, tbl));
  out.push(constsHtml(u, tbl));
  const recent = (f.git?.recent || []).filter(c => !/^Merge (remote-tracking branch|branch|pull request)\b/.test(c[1])).slice(0, 4);
  const chapOf = sha => D.changes?.chapters.findIndex(ch => sha && ch.commit.sha && (sha.startsWith(ch.commit.sha) || ch.commit.sha.startsWith(sha)));
  if (recent.length) out.push(`<div class="grouphead">Recent history</div><div class="rows">${recent.map(c => { const ci = chapOf(c[0]); return `<div class="row"><div>${ci >= 0 ? `<a href="#changes" data-chapter="${ci}" data-step="0">${esc(c[1])}</a>` : esc(c[1])}</div><span class="small faint">${ci >= 0 ? 'in the review' : `<span class="mono">${esc(c[0])}</span>`}</span></div>`; }).join('')}</div>${recent.some(c => chapOf(c[0]) >= 0) ? '' : '<p class="small faint">None of these is part of the changes under review.</p>'}`);
  return out.join('');
}
// One-line predicates (admin?, can_change?) and scope bodies, so a reader sees what a rule checks.
// What a model refuses to save (validates lines, and custom validate methods shown whole).
function checksHtml(u, tbl) {
  const f = u.facts || {}, src = [u.id, ...(u.kind === 'model' ? (f.concerns || []).filter(c => U[c]?.facts?.checks?.length) : [])];
  const rows = src.flatMap(o => (U[o]?.facts?.checks || []).map(r => [o, ...r]));
  if (!rows.length) return '';
  return `<div class="grouphead">Checks before it saves <span class="small faint">a record that fails one is not saved</span></div><div class="rules">${tbl(['Check', 'What it does'], rows.map(r => `<tr><td><span class="mono" title="${esc(`line ${r[3]} of ${r[0]}`)}">${esc(r[1])}</span>${r[0] !== u.id ? `<div class="small faint">in ${ulink(r[0], r[0])}</div>` : ''}</td><td>${r[2] ? `<pre class="src snippet">${esc(r[2])}</pre>` : `<span class="small faint">${/presence/.test(r[1]) ? 'Must be filled in' : /uniqueness/.test(r[1]) ? 'Must be unique' : /format/.test(r[1]) ? 'Must match the pattern shown' : /length/.test(r[1]) ? 'Length limit shown' : /numericality/.test(r[1]) ? 'Must be a number' : /inclusion/.test(r[1]) ? 'Must be one of the values shown' : 'As written'}</span>`}</td></tr>`))}</div>`;
}
// Constants with their values: allow-lists, thresholds, limits.
function constsHtml(u, tbl) {
  const c = u.facts?.consts || [];
  if (!c.length) return '';
  return `<div class="grouphead">Fixed values set in this file</div><div class="rules">${tbl(['Name', 'Value'], c.map(x => `<tr><td class="mono" title="${esc(`line ${x[2]}`)}">${esc(x[0])}</td><td class="mono small">${esc(x[1])}</td></tr>`))}</div>`;
}
function rulesHtml(u, tbl) {
  const f = u.facts || {}, src = [u.id, ...(u.kind === 'model' ? (f.concerns || []).filter(c => U[c]?.facts?.rules?.length) : [])];
  const rows = src.flatMap(o => (U[o]?.facts?.rules || []).map(r => [o, ...r]));
  const scopes = f.scope_bodies || [];
  if (!rows.length && !scopes.length) return '';
  const many = rows.length > 8;
  const table = rows.length ? `<div class="rules">${tbl(['Rule', 'What it checks'], rows.map(r => `<tr><td><span class="mono" title="${esc(`line ${r[3]} of ${r[0]}`)}">${esc(r[1])}</span>${src.length > 1 && r[0] !== u.id ? `<div class="small faint">in ${ulink(r[0], r[0])}</div>` : ''}</td><td class="mono small">${esc(r[2])}</td></tr>`))}</div>` : '';
  const sc = scopes.length ? `<div class="grouphead">What each scope selects</div>` + `<div class="rules">${tbl(['Scope', 'Selects'], scopes.map(x => `<tr><td class="mono">${esc(x[0])}</td><td class="mono small">${esc(x[1])}</td></tr>`))}</div>` : '';
  return rows.length ? (many ? `<details id="rulebox"><summary>${rows.length} yes-or-no rules <span class="small faint" style="margin-left:6px">and what each checks</span></summary>${table}</details>${sc}` : `<div class="grouphead">Yes-or-no rules and what each checks</div>${table}${sc}`) : sc;
}
function relations(id) {
  const fam = {};
  const add = (other, via, dir) => {
    if (!U[other]) return; const e = {id: other, via, dir};
    const f = D.families.find(x => x.id === (FAMV[via] || 'reference')).id;
    (fam[f] ||= new Map());
    // One line per part and direction; when two links join the same pair, keep the stronger (belongs to beats has many).
    const k = other + '|' + dir, had = fam[f].get(k), R = {belongs_to: 0, belongs_to_poly: 0.5, has_one: 1, has_many: 2, has_and_belongs_to_many: 3, inheritance: 4};
    if (!had || (R[via] ?? 9) < (R[had.via] ?? 9)) fam[f].set(k, e);
  };
  // Incoming links first: when B belongs to A and A has many B, B depends on A,
  // so B belongs under "Uses A", not under "A uses".
  const owns = v => v === 'has_many' || v === 'has_one';
  const ownerOf = new Set((OUT[id] || []).filter(e => e.via === 'belongs_to' || e.via === 'belongs_to_poly').map(e => e.to));   // id belongs to these
  const ownedBy = new Set((IN[id] || []).filter(e => e.via === 'belongs_to' || e.via === 'belongs_to_poly').map(e => e.from));  // these belong to id
  for (const e of IN[id] || []) if (!(owns(e.via) && ownerOf.has(e.from))) add(e.from, e.via, 'in');
  for (const e of OUT[id] || []) if (!(owns(e.via) && ownedBy.has(e.to))) add(e.to, e.via, 'out');
  // Jobs and mail its own callbacks queue (some come from included concerns), so this table agrees with the counts above.
  for (const cb of U[id]?.facts?.callbacks || []) for (const fx of cb.effects || []) { const m = fx.match(/^(?:enqueues|delivers) ([\w:]+)$/); if (m && U[m[1]] && m[1] !== id) add(m[1], 'job_enqueue', 'out'); }
  return fam;
}
let FAMV = {};
function relSentence(e, selfLabel) {
  const w = D.viaWords[e.via] || e.via;
  return e.dir === 'out' ? `${selfLabel} ${w} it` : `it ${w} ${selfLabel}`;
}
// "Card belongs to User" says little; the association's own name says how: as creator.
function assocRole(src, tgt, via) {
  const plain = tgt.split('::').pop().replace(/(?<!^)(?=[A-Z])/g, '_').toLowerCase();
  const names = (U[src]?.facts?.associations || []).filter(a => a[0] === via && a[2] === tgt).map(a => a[1])
    .filter(n => n !== plain && n !== plain + 's' && n !== plain.replace(/y$/, 'ies') && n !== plain + 'es');
  return names.map(n => n.replace(/_/g, ' ')).join(', ');
}
function ladderHtml(u) {
  // Every direct link, placed in the layer of the thing at the other end:
  // the left column is what uses this part, the right is what this part uses.
  // Plain mentions (a name in the code) go on one quiet line under the real links.
  const fam = relations(u.id), all = [];
  for (const [f, m] of Object.entries(fam)) if (f !== 'tests') for (const e of m.values()) all.push({...e, f});
  const deadKey = u.id + '|dead', deadAll = all.filter(e => dead(e.id) && !dead(u.id));
  const shown = all.filter(e => (S.plumb || !U[e.id].plumbing) && U[e.id].kind !== 'caching' && U[e.id].kind !== 'state_machine' && (S.expanded[deadKey] || dead(u.id) || !dead(e.id)));
  // A name mention adds nothing when a real link to the same part is already shown, in either column.
  const strongIds = new Set(shown.filter(e => e.f !== 'reference').map(e => e.id));
  for (let i = shown.length - 1; i >= 0; i--) if (shown[i].f === 'reference' && strongIds.has(shown[i].id)) shown.splice(i, 1);
  const cell = (list, key, dir) => {
    if (!list.length) return '<span class="faint small">—</span>';
    // Ownership first (belongs to, then has one/many), so a part's direct children are never behind "Show more".
    const VR = {belongs_to: 0, belongs_to_poly: 0.5, has_one: 1, has_many: 2, has_and_belongs_to_many: 3, inheritance: 4};
    list = [...list]; list.sort((x, y) => (VR[x.via] ?? 9) - (VR[y.via] ?? 9) || byImp(U[x.id], U[y.id]));
    // Migrations touch a table once and teach little about the part: one quiet line, after the real links.
    const isMig = e => U[e.id].kind === 'migration' && u.kind !== 'database_table' && u.kind !== 'migration';
    const migs = list.filter(isMig); list = list.filter(e => !isMig(e));
    const strong = list.filter(e => e.f !== 'reference'), ment = list.filter(e => e.f === 'reference');
    const open = S.expanded[key], cap = open ? 999 : Math.max(6, list.filter(e => e.via === 'belongs_to' || e.via === 'belongs_to_poly').length), mcap = open ? 999 : 3;
    // Each link reads as a sentence, so its direction never depends on the column: "Card belongs to Board", "Board belongs to Account".
    const me = `<span class="via">${esc(u.label)}</span>`;
    const line = e => { const w = `<span class="via">${esc(D.viaWords[e.via] || e.via)}</span>`, it = ulink(e.id) + chgPill(e.id);
      const role = assocRole(dir === 'in' ? e.id : u.id, dir === 'in' ? u.id : e.id, e.via);
      const src = dir === 'in' ? e.id : u.id, tgt = dir === 'in' ? u.id : e.id;
      const th = [...new Set((U[src]?.facts?.associations || []).filter(a => a[0] === e.via && a[2] === tgt && a[3]).map(a => a[3].replace(/_/g, ' ')))];
      return `<li><i class="dot" style="background:${FAM_COLOR(e.f)}" title="${esc(D.families.find(x => x.id === e.f).name)}"></i>${dir === 'in' ? `${it} ${w} ${me}` : `${me} ${w} ${it}`}${role ? ` <span class="faint">as ${esc(role)}</span>` : ''}${th.length ? ` <span class="faint">through its ${esc(th.join(', '))}</span>` : ''}</li>`; };
    const btn = (n, what) => n > 0 ? `<button class="small" data-expand="${esc(key)}">Show ${n} more${what}</button>` : '';
    let h = strong.length ? `<ul class="links">${strong.slice(0, cap).map(line).join('')}</ul>${btn(strong.length - cap, '')}` : '';
    if (ment.length) h += `<div class="ment"><span class="faint">${dir === 'in' ? 'Its name also appears in the code of' : 'Also mentions by name'}</span> ${ment.slice(0, mcap).map(e => ulink(e.id) + chgPill(e.id)).join('<span class="faint">, </span>')}${btn(ment.length - mcap, ' names')}</div>`;
    if (migs.length) h += `<div class="ment"><span class="faint">${migs.length === 1 ? 'Migration' : migs.length + ' migrations'}</span> ${migs.slice(0, open ? 999 : 2).map(e => ulink(e.id)).join('<span class="faint">, </span>')}${open ? '' : btn(migs.length - 2, ' migrations')}</div>`;
    return h;
  };
  const rows = D.layers.map(l => {
    const ins = shown.filter(e => e.dir === 'in' && U[e.id].layer === l.id), outs = shown.filter(e => e.dir === 'out' && U[e.id].layer === l.id);
    const here = u.layer === l.id;
    if (!ins.length && !outs.length && !here) return `<tr class="emptyrow"><th scope="row">${esc(l.name)}</th><td colspan="2" class="faint small">Nothing linked in this layer</td></tr>`;
    return `<tr class="${here ? 'here' : ''}"><th scope="row">${esc(l.name)}${here ? `<span class="herebadge">${esc(u.label)} is here</span>` : ''}</th>
      <td class="${ins.length ? '' : 'none'}" data-label="Uses ${esc(u.label)}">${cell(ins, u.id + '|in|' + l.id, 'in')}</td><td class="${outs.length ? '' : 'none'}" data-label="${esc(u.label)} uses">${cell(outs, u.id + '|out|' + l.id, 'out')}</td></tr>`;
  }).join('');
  const deadNote = deadAll.length ? `<p class="small faint" style="margin:8px 0 0">${S.expanded[deadKey] ? `Showing ${deadAll.length} route${deadAll.length > 1 ? 's' : ''} that no action answers, marked <span class="pill dead">no action</span>.` : `${deadAll.length} route${deadAll.length > 1 ? 's' : ''} to ${esc(u.label)} ${deadAll.length > 1 ? 'are' : 'is'} drawn in the routes file but no action answers ${deadAll.length > 1 ? 'them' : 'it'}, so ${deadAll.length > 1 ? 'they are' : 'it is'} hidden.`} <button class="small" data-expand="${esc(deadKey)}">${S.expanded[deadKey] ? 'Hide them' : 'Show them'}</button></p>` : '';
  return `${deadNote}<div class="tablebox"><table class="ladder bfly"><thead><tr><th>Layer</th><th>Uses ${esc(u.label)}</th><th>${esc(u.label)} uses</th></tr></thead><tbody>${rows}</tbody></table></div>
    <div class="legend small" style="margin-top:8px">${D.families.filter(f => f.id !== 'tests' && f.id !== 'reference').map(f => `<span><i class="dot" style="background:${FAM_COLOR(f.id)}"></i>${esc(f.name)} <span class="faint">${esc(f.note)}</span></span>`).join('')}</div>`;
}
/* What a change here can reach: everything that depends on it, then everything that depends on those.
   One table with counts by kind answers "what would changing Card affect?" before the long lists below. */
const REACH_GROUPS = [
  ['Screens and JSON', k => k === 'view_template'],
  ['Controllers', k => k === 'controller'],
  ['Routes', k => k === 'route'],
  ['Models', k => k === 'model'],
  ['Background jobs', k => k === 'job' || k === 'scheduled_job'],
  ['Emails', k => k === 'mailer'],
  ['Other code', () => true],
];
const MENTION_ROW = 'Only its name appears';
function reachOf(id) {
  const skip = x => !U[x] || x === id || U[x].plumbing || dead(x) || ['migration', 'database_table', 'caching', 'state_machine'].includes(U[x].kind);
  const d1 = new Set(), d2 = new Set();
  const strong = new Set();
  for (const e of IN[id] || []) if (e.fam !== 'tests' && !skip(e.from)) { d1.add(e.from); if (e.fam !== 'reference') strong.add(e.from); }
  // Jobs and mail its own callbacks queue: they receive the record, so they change with it.
  for (const cb of U[id]?.facts?.callbacks || []) for (const fx of cb.effects || []) { const m = fx.match(/^(?:enqueues|delivers) ([\w:]+)$/); if (m && U[m[1]] && m[1] !== id) { d1.add(m[1]); strong.add(m[1]); } }
  const via = new Map();
  for (const a of [...d1].sort((x, y) => byImp(U[x], U[y]))) for (const e of IN[a] || []) if (e.fam !== 'tests' && e.fam !== 'reference' && !skip(e.from) && !d1.has(e.from)) { d2.add(e.from); if (!via.has(e.from)) via.set(e.from, a); }
  const group = set => { const g = REACH_GROUPS.map(() => []); for (const x of set) g[REACH_GROUPS.findIndex(([, t]) => t(U[x].kind))].push(x); return g; };
  const weak = [...d1].filter(x => !strong.has(x));
  const g1 = group([...d1].filter(x => strong.has(x)));
  g1.push(weak);
  const g2 = group(d2); g2.push([]);
  const areas = new Map(); for (const [set, k] of [[d1, 0], [d2, 1]]) for (const x of set) { const a = U[x].area || 'Shared'; if (!areas.has(a)) areas.set(a, [[], []]); areas.get(a)[k].push(x); }
  return {g1, g2, n1: d1.size, n2: d2.size, via, areas};
}
// Which parts of the app a change reaches: one bar per area, solid for direct links, pale for one step further.
function spreadHtml(u, r, open) {
  const rows = [...r.areas.entries()].map(([a, [l1, l2]]) => [a, l1.length, l2.length]).sort((x, y) => (y[1] + y[2]) - (x[1] + x[2]));
  if (rows.length < 2) return '';
  const max = Math.max(...rows.map(x => x[1] + x[2])), home = u.area || 'Shared';
  const shown = rows.slice(0, S.expanded[u.id + '|spread'] ? 99 : 8);
  return `<div class="spread"><p style="margin:0 0 6px"><b>${rows.length}</b> areas of the app${rows.length > 1 ? `, ${rows.filter(x => x[0] !== home).length} besides ${esc(areaName(home))}` : ''}</p>
    ${shown.map(([a, n1, n2]) => `<button class="sp-row" data-reach="${esc(u.id + '|a|' + a)}" aria-expanded="${open === 'a|' + a}"><span class="sp-name">${esc(areaName(a))}</span><span class="sp-bar"><span class="sp-d1" style="width:${(n1 / max * 100).toFixed(1)}%"></span><span class="sp-d2" style="width:${(n2 / max * 100).toFixed(1)}%"></span></span><span class="sp-n">${n1}${n2 ? ` + ${n2}` : ''}</span></button>`).join('')}
    ${rows.length > 8 && !S.expanded[u.id + '|spread'] ? `<button class="small" data-expand="${esc(u.id)}|spread">Show ${rows.length - 8} more areas</button>` : ''}
    <div class="sp-key faint"><span class="k1"></span>direct <span class="k2"></span>one step further</div></div>`;
}
function reachHtml(u) {
  const r = reachOf(u.id); if (r.n1 + r.n2 < 3) return '';
  const tests = (IN[u.id] || []).filter(e => e.fam === 'tests').length;
  const incl = (OUT[u.id] || []).filter(e => e.fam === 'structure' && e.via === 'include').map(e => e.to);
  const inclTests = incl.reduce((n, x) => n + (IN[x] || []).filter(e => e.fam === 'tests').length, 0);
  const reqs = new Set([...flowsThrough(u.id), ...flowsLoading(u.id)]).size;
  const open = S.reachOpen && S.reachOpen.startsWith(u.id + '|') ? S.reachOpen.slice(u.id.length + 1) : null;
  const cell = (list, key) => list.length ? `<button class="small cnt" data-reach="${esc(u.id + '|' + key)}" aria-expanded="${open === key}">${list.length}</button>` : '<span class="faint">—</span>';
  const names = [...REACH_GROUPS.map(g => g[0]), MENTION_ROW];
  const rows = names.map((name, i) => (r.g1[i].length || r.g2[i].length) ? `<tr${i === REACH_GROUPS.length ? ' class="weakrow"' : ''}><th scope="row">${esc(name)}${i === REACH_GROUPS.length ? '<div class="small faint">check by hand</div>' : ''}</th><td>${cell(r.g1[i], '1|' + i)}</td><td>${cell(r.g2[i], '2|' + i)}</td></tr>` : '').join('');
  let list = '';
  const thru = x => r.via.has(x) ? ` <span class="small faint">through ${esc(U[r.via.get(x)].label)}</span>` : '';
  if (open && open.startsWith('a|')) { const a = open.slice(2), [l1, l2] = r.areas.get(a) || [[], []];
    const chips = (ids, far) => ids.map(x => U[x]).sort(byImp).map(x => ulink(x.id) + chgPill(x.id) + (far ? thru(x.id) : '')).join('');
    list = `<div class="reachlist"><p class="small muted" style="margin:0 0 6px">In ${esc(areaName(a))}, linked to ${esc(u.label)} directly (${l1.length}):</p><div class="chips">${chips(l1) || '<span class="faint">none</span>'}</div>${l2.length ? `<p class="small muted" style="margin:10px 0 6px">One step further out (${l2.length}):</p><div class="chips">${chips(l2, true)}</div>` : ''}</div>`; }
  else if (open) { const [d, i] = open.split('|'), items = (d === '1' ? r.g1 : r.g2)[+i].map(x => U[x]).sort(byImp);
    list = `<div class="reachlist"><p class="small muted" style="margin:0 0 6px">${+i === REACH_GROUPS.length ? `Code that mentions ${esc(u.label)} by name, with no link the index could confirm` : `${esc(REACH_GROUPS[+i][0])}, ${d === '1' ? `linked to ${esc(u.label)} directly` : 'one step further out'}`}:</p><div class="chips">${items.slice(0, S.expanded['reach|' + open] ? 999 : 40).map(x => ulink(x.id) + chgPill(x.id) + (d === '2' ? thru(x.id) : '')).join('')}</div>${items.length > 40 && !S.expanded['reach|' + open] ? `<button class="small" data-expand="reach|${esc(open)}">Show all ${items.length}</button>` : ''}</div>`; }
  return `<h2>If it changes</h2><p class="small muted" style="margin-top:-4px">What depends on ${esc(u.label)}, and what depends on those. Press a number to list them.</p>
    <div class="reach"><div class="tablebox"><table class="facts reachtbl"><thead><tr><th></th><th>Directly</th><th>One step further</th></tr></thead><tbody>${rows}</tbody></table></div>
    <div class="reachside small">${spreadHtml(u, r, open)}${reqs ? `<p><b>${reqs}</b> traced request${reqs > 1 ? 's' : ''} run or load it <a href="#reqs" data-scroll="reqs">see below</a></p>` : ''}<p><b>${tests}</b> test file${tests === 1 ? ' covers' : 's cover'} it directly${inclTests ? `, plus ${inclTests} for the concerns it includes` : ''}${tests || inclTests ? '' : ', so a change here is not caught by its own tests'}</p></div></div>${list}`;
}
function viewUnit() {
  const u = U[S.unit]; if (!u) return '<div class="empty">Pick something first.</div>';
  if (S.colUse && S.colUse.startsWith(u.id + '|')) {
    const col = S.colUse.slice(u.id.length + 1), cols = (u.facts?.columns || []).filter(c => c[0] !== 'id');
    return `<section><div class="crumbs"><a href="#area" data-area="${esc(u.area)}">${esc(areaName(u.area))}</a> › <a href="#unit" data-coluse="${esc(S.colUse)}">${esc(u.label)}</a> › where a column is used</div>
      <div class="uhead"><div><h1>Where ${esc(u.label)}.${esc(col)} is used</h1><div class="small muted" style="margin-top:4px">Every place a rename or type change of this column has to touch.</div></div>
      <div><button data-coluse="${esc(S.colUse)}">Back to ${esc(u.label)}</button></div></div>
      <div id="coluse" class="small">Looking through the code…</div>
      <h2>Other columns of ${esc(u.label)}</h2><div class="chips">${cols.filter(c => c[0] !== col).map(c => `<button class="small" data-coluse="${esc(u.id + '|' + c[0])}">${esc(c[0])}</button>`).join(' ')}</div></section>`;
  }
  const pinned = S.pins.includes(u.id);
  const fl = flowsThrough(u.id);
  return `<section><div class="crumbs"><a href="#map" data-go="map">Map</a> › <a href="#area" data-area="${esc(u.area)}">${esc(areaName(u.area))}</a> › ${esc(layerOf(u.id).name)}</div>
    <div class="uhead"><div><h1>${esc(u.label)}</h1>${u.file ? `<div class="mono small muted" style="margin-top:4px">${esc(u.file)}</div>` : ''}</div>
      <div style="display:flex;gap:8px;flex-wrap:wrap"><button data-pin="${esc(u.id)}" aria-pressed="${pinned}">${pinned ? 'Pinned' : 'Pin it'}</button>${fl.length === 1 ? `<button data-flow="${esc(fl[0])}">Follow the request through it</button>` : fl.length ? `<button data-scroll="reqs">Pick a request through it (${fl.length})</button>` : ''}</div></div>
    <div class="badges"><span class="pill">${esc(u.kindLabel)}</span>${chgPill(u.id)}${u.beacons.map(b => `<span class="beacon">${esc(b)}</span>`).join('')}</div>
    ${u.purpose ? `<p class="lead">${esc(u.purpose)}</p>` : ''}
    ${u.areaGuessed && u.area !== 'Shared' ? `<p class="small faint">Area guessed from the name; it has no namespace.</p>` : ''}
    ${reachHtml(u)}
    <h2>Where it sits</h2>${ladderHtml(u)}
    <div class="cols" style="margin-top:28px"><div><h2>Details</h2>${factsHtml(u) || '<p class="muted">No extra facts for this kind yet.</p>'}</div>
      <div id="reqs">${fl.length ? `<h2>Requests and jobs through it (${fl.length})</h2><div class="rows">${fl.slice(0, S.expanded[u.id + '|reqs'] ? 999 : 8).map(e => `<div class="row"><div><a href="#flow" data-flow="${esc(e)}">${esc(flowTitle(e))}</a></div><span class="small muted">${D.flows[e].stops.length} stops</span></div>`).join('')}</div>${fl.length > 8 && !S.expanded[u.id + '|reqs'] ? `<button class="small" data-expand="${esc(u.id)}|reqs">Show ${fl.length - 8} more</button>` : ''}` : ''}
      ${(ld => ld.length ? `<h2>Requests that load it (${ld.length})</h2><p class="small muted">Their controller sets it up before the action, so a change to it can change these too.</p><div class="rows">${ld.slice(0, S.expanded[u.id + '|loads'] ? 999 : 8).map(e => `<div class="row"><div><a href="#flow" data-flow="${esc(e)}">${esc(flowTitle(e))}</a></div><span class="small muted">${esc(D.flows[e].stops.find(st => st.kind === 'controller')?.unit || '')}</span></div>`).join('')}</div>${ld.length > 8 && !S.expanded[u.id + '|loads'] ? `<button class="small" data-expand="${esc(u.id)}|loads">Show ${ld.length - 8} more</button>` : ''}` : '')(flowsLoading(u.id).filter(e => !fl.includes(e)))}
      <details style="margin-top:16px" id="srcbox"><summary>Show the code <span class="small faint">as it is now${u.changed || u.new ? ", after the changes under review" : ""}</span></summary><div id="src" class="small muted">Loading…</div></details></div></div></section>`;
}
// A policy's rules, read from its own code: each `def name?` and, for one-line rules, what it allows.
async function loadRules() {
  const box = $('#rules'); if (!box) return;
  try {
    if (!SRC) { const r = await fetch(APP_DIR + 'source.json'); SRC = await r.json(); }
    const e = SRC[S.unit], code = typeof e === 'string' ? e : e?.code || '';
    const rules = [...code.matchAll(/^\s*def (\w+\?)\s*(?:=\s*(.+))?$/gm)].map(m => [m[1], (m[2] || '').trim()]);
    box.outerHTML = rules.length ? `<div class="tablebox"><table><thead><tr><th>Rule</th><th>Allows it when</th></tr></thead><tbody>${rules.map(([n, b]) => `<tr><td class="mono">${esc(n)}</td><td class="mono small">${b ? esc(b) : '<span class="faint">several lines, see the code</span>'}</td></tr>`).join('')}</tbody></table></div>` : '<p class="small muted">No rules found in its code.</p>';
  } catch (err) { box.textContent = 'The rules could not be read.'; }
}
// Where a column is read or written: the model, its concerns, and everything that depends on it,
// searched for .col, :col, col: and the Rails change helpers. A rename has to touch every one.
async function loadColUse() {
  const box = $('#coluse'); if (!box) return;
  const [mid, col] = [S.colUse.slice(0, S.colUse.lastIndexOf('|')), S.colUse.slice(S.colUse.lastIndexOf('|') + 1)];
  try {
    if (!SRC) { const r = await fetch(APP_DIR + 'source.json'); SRC = await r.json(); }
    const r = reachOf(mid), scope = new Set([mid, ...(OUT[mid] || []).filter(e => e.fam === 'structure').map(e => e.to), ...r.g1.flat(), ...r.g2.flat()]);
    const c = col.replace(/[^\w]/g, '');
    const re = new RegExp(`\\.${c}\\b(?!\\?)|:${c}\\b|\\b${c}:\\s|["']${c}["']|\\b${c}_(?:changed|was|previously_changed|before_last_save)\\b|(?:will_save_change|saved_change)_to_${c}\\b|\\b${c}\\s*=[^=~>]|\\b${c}\\b(?=\\s*(?:\\|\\||\\.|\\)|,|$))`);
    const hits = [], other = [];
    for (const id of scope) {
      const e = SRC[id], code = typeof e === 'string' ? e : e?.code; if (!code || !U[id]) continue;
      const own = id === mid || (OUT[mid] || []).some(x => x.to === id && x.fam === 'structure');
      // In a view, title: "Edit" or title="..." is an HTML attribute, not the column.
      const attr = new RegExp(`\\b${c}:\\s*(?:["'\`]|t\\(|I18n\\.)|\\b${c}=["']`, 'g'), view = U[id].kind === 'view_template';
      const lines = code.split('\n').filter(l => !BANNER.test(l) && !/^\s*#/.test(l) && re.test(view ? l.replace(attr, '') : l) && (own || !new RegExp(`\\b${c}\\b`).test(l) || /\.|:/.test(l)));
      if (!lines.length) continue;
      // A line like tag.title, where tag is another model that has its own title column, is about that model.
      const theirs = l => { const m = l.match(new RegExp(`@?(\\w+)\\.${c}\\b`)); if (!m) return false; const v = m[1].replace(/ies$/, 'y').replace(/s$/, ''), name = v.split('_').filter(Boolean).map(w => w[0].toUpperCase() + w.slice(1)).join('');
        const cand = Object.keys(U).find(k => U[k].kind === 'model' && (k === name || k.endsWith('::' + name))); return !!cand && cand !== mid && (U[cand].facts?.columns || []).some(x => x[0] === c); };
      const mine = own ? lines : lines.filter(l => !theirs(l));
      if (mine.length) hits.push({id, n: mine.length, first: mine[0].trim().slice(0, 90), own});
      else other.push(id);
    }
    hits.sort((a, b) => (b.own - a.own) || b.n - a.n);
    const row = h => `<div class="row"><div>${ulink(h.id)} <span class="faint">${h.n} line${h.n > 1 ? 's' : ''}</span><div class="mono faint" style="margin-top:2px">${esc(h.first)}</div></div></div>`;
    const own = hits.filter(h => h.own), rest = hits.filter(h => !h.own);
    box.innerHTML = hits.length ? `<p class="muted" style="margin:4px 0">${hits.length} part${hits.length > 1 ? 's' : ''} mention <span class="mono">${esc(col)}</span>. Matched by name, so another model's field called ${esc(col)} can show up too.</p>
      ${own.length ? `<div class="grouphead">In ${esc(U[mid].label)} and the code it includes</div><div class="rows">${own.map(row).join('')}</div>` : ''}
      ${rest.length ? `<div class="grouphead">In code that depends on ${esc(U[mid].label)}</div><div class="rows">${rest.slice(0, S.expanded['col|' + S.colUse] ? 999 : 20).map(row).join('')}</div>${rest.length > 20 && !S.expanded['col|' + S.colUse] ? `<button class="small" data-expand="col|${esc(S.colUse)}">Show ${rest.length - 20} more</button>` : ''}` : ''}
      ${other.length ? `<p class="small faint" style="margin-top:8px">Left out because they read another model's own ${esc(col)}: ${other.map(x => ulink(x)).join(', ')}</p>` : ''}`
      : (() => { const any = Object.entries(SRC).filter(([id, e]) => U[id] && !['migration', 'database_table'].includes(U[id].kind) && new RegExp(`\\b${c}\\b`).test(typeof e === 'string' ? e : e?.code || '')).map(([id]) => id);
          return any.length ? `<p class="muted">No code linked to ${esc(U[mid].label)} mentions ${esc(col)}. These other parts use the name, so check whether they mean this column: ${any.slice(0, 8).map(x => ulink(x)).join(', ')}</p>`
            : `<p><strong>Nothing in the app's code mentions ${esc(col)}.</strong> <span class="muted">Only the schema and migrations name it, so it looks unused.</span></p>`; })();
  } catch (e) { box.textContent = 'The code could not be loaded.'; }
}
async function loadSource() {
  const box = $('#src'); if (!box) return;
  try {
    if (!SRC) { const r = await fetch(APP_DIR + 'source.json'); SRC = await r.json(); }
    const entry = SRC[S.unit], code = typeof entry === 'string' ? entry : entry?.code, start = entry?.start || 1;
    box.innerHTML = code ? `<pre class="src" style="counter-reset:l ${start - 1}">${code.split('\n').filter(l => !BANNER.test(l)).map(l => `<span>${esc(l) || ' '}</span>`).join('')}</pre>` : 'No code stored for this one.';
  } catch (e) { box.textContent = 'The code could not be loaded.'; }
}

/* One line of a stop. A line that calls a method of the same class can be opened to show that method's lines. */
// Every line text in a stop, inner lines included, to compare a trace with its before-version.
function opTexts(ops, set = new Set()) { for (const o of ops || []) { if (!o.more) set.add(o.text); opTexts(o.sub, set); } return set; }
// A changed line is "new" when the commit being compared added it; a line another commit in the review
// changed gets a quiet "other commit" mark instead, so a reviewer can trust what this commit did.
const CMP = {add: null, rem: null};
const normLine = t => (t || '').trim().replace(/^Otherwise, if (.*):$/, 'elsif $1').replace(/^Otherwise:$/, 'else').replace(/\s+/g, ' ');
function inCommit(t, set) {
  if (!set) return true;
  const n = normLine(t); if (set.has(n)) return true;
  if (/^If it fails with /.test(t)) { const names = t.replace(/^If it fails with |,? or others:?$|:$/g, '').split(/, | or /); return [...set].some(l => l.startsWith('rescue') && names.every(x => l.includes(x))); }
  if (n.endsWith('…')) { const pre = n.slice(0, -1).trim(); return pre.length > 6 && [...set].some(l => l.startsWith(pre)); }
  return false;
}
const lineMark = (o, prev) => !prev || o.more || prev.has(o.text) ? '' : inCommit(o.text, CMP.add) ? 'new' : 'other';
const MARK = {new: ' <span class="pill new">new</span>', other: ' <span class="pill faint" title="Changed by another commit in this review">other commit</span>', '': ''};
const hasNew = (o, prev) => prev && (o.sub || []).some(x => lineMark(x, prev) === 'new' || hasNew(x, prev));
function opHtml(o, owner, prev, depth = 0) {
  const mark = MARK[lineMark(o, prev)];
  if (o.label) return `<li class="faint small">${esc(o.text)}${mark}</li>`;
  if (o.more) return `<li class="faint small">${esc(o.text)}</li>`;
  const text = o.tx ? `<span class="faint">${esc(o.text)}</span>` : `<code>${esc(o.text)}</code>`;
  const tail = `${o.unit && o.unit !== owner ? ` ${ulink(o.unit, (o.go === 'async' ? '⇢ later: ' : o.go === 'mail' ? '✉ ' : '→ ') + unitName(o.unit))}` : ''}${o.cond && depth === 0 ? ` <span class="when">${condText(o.cond)}</span>` : ''}${o.effects?.length && !o.sub ? ` <span class="small">${esc(o.effects.join('; '))}</span>` : ''}${mark}`;
  if (!o.sub?.length) return `<li>${text}${tail}</li>`;
  const v = o.via || {}, from = v.owner && v.owner !== owner ? ` from ${unitName(v.owner)}` : '';
  const n = o.sub.filter(x => !x.label && !x.more).length;
  return `<li class="hasinner"><details${(depth === 0 && o.sub.some(x => x.unit)) || hasNew(o, prev) ? ' open' : ''}><summary>${text}${tail} <span class="opener">${n} line${n > 1 ? 's' : ''} inside${esc(from)}${hasNew(o, prev) ? ', some new' : ''}</span></summary><ul class="ops inner">${o.sub.map(x => opHtml(x, owner, prev, depth + 1)).join('')}</ul></details></li>`;
}

/* A small tree of the request: what it runs now, and what it hands to background jobs and emails.
   Lists hide fan-out; one glance at this shows that saving a card starts six jobs. */
function flowMap(f) {
  const stops = f.stops.filter(s => s.kind !== 'filter');
  if (stops.length < 3) return '';
  const byLabel = new Map(stops.map(s => [s.label, s]));
  const root = stops.find(s => s.how === 'entry') || stops[0];
  const kids = new Map(stops.map(s => [s, []]));
  for (const s of stops) if (s !== root) kids.get(byLabel.get(s.from) && byLabel.get(s.from) !== s ? byLabel.get(s.from) : root).push(s);
  const later = s => s.how === 'async' || s.how === 'mail';
  // Is a stop part of the request itself, or does it only run after a hand-off?
  const phase = new Map(); const mark = (s, bg) => { const b = bg || later(s); phase.set(s, b); kids.get(s).forEach(k => mark(k, b)); }; mark(root, false);
  const now = stops.filter(s => !phase.get(s)).length, jobs = stops.filter(s => s.how === 'async').length, mails = stops.filter(s => s.how === 'mail').length;
  const checks = f.stops.filter(s => s.kind === 'filter').length;
  // A job whose only work is one method call reads better as one box: "DetectionJob → detect_activity_spikes".
  const via = new Map();
  for (const s of stops) { const ks = kids.get(s); if (s.how === 'async' && ks.length === 1 && ks[0].how === 'call' && ks[0].label.includes('#')) { const k = ks[0]; via.set(s, k); kids.set(s, kids.get(k)); kids.set(k, []); } }
  const merged = new Set(via.values());
  const W = 176, H = 42, CW = 212, RH = 52, pos = new Map(); let row = 0, maxD = 0;
  const place = (s, d) => { maxD = Math.max(maxD, d); const ks = kids.get(s); if (!ks.length) { pos.set(s, {x: d * CW, y: row++ * RH}); return; }
    ks.forEach(k => place(k, d + 1)); const ys = ks.map(k => pos.get(k).y); pos.set(s, {x: d * CW, y: (Math.min(...ys) + Math.max(...ys)) / 2}); };
  place(root, 0);
  const short = t => t.length > 25 ? t.slice(0, 24) + '…' : t;
  const tail = id => (id || '').split('::').pop();
  const lines = s => {
    if (s.kind === 'callbacks') return [tail(s.unit) + ' callbacks', s.label.replace(/^.* on /, 'when it is ') + 'd'];
    const [cls, m] = s.label.split('#');
    if (s.how === 'async') return [tail(cls), via.has(s) ? 'job, runs ' + via.get(s).label.split('#')[1] : 'background job'];
    if (s.how === 'mail') return [m || tail(cls), 'email from ' + tail(cls)];
    if (s === root) return [f.route ? `${f.route.verb} ${f.route.path}` : tail(cls), tail(cls) + (m ? '#' + m : '')];
    return [m || tail(cls), tail(cls)];
  };
  const edges = [], boxes = [];
  for (const s of stops) for (const k of kids.get(s)) {
    const a = pos.get(s), b = pos.get(k), x1 = a.x + W, y1 = a.y + H / 2, x2 = b.x, y2 = b.y + H / 2, mx = (x1 + x2) / 2;
    edges.push(`<path class="fm-e ${later(k) ? 'later' : k.kind === 'callbacks' ? 'cb' : ''}" d="M${x1} ${y1} C${mx} ${y1} ${mx} ${y2} ${x2} ${y2}"/>`);
  }
  for (const s of stops) {
    if (merged.has(s)) continue;
    const p = pos.get(s), [l1, l2] = lines(s), i = f.stops.indexOf(s), chg = s.unit && U[s.unit]?.changed && S.marks;
    const cls = ['fm-n', s === root ? 'root' : '', later(s) ? 'later' : phase.get(s) ? 'bg' : '', s.kind === 'callbacks' ? 'cb' : '', chg ? 'chg' : ''].join(' ');
    boxes.push(`<g class="${cls}" data-stopjump="${i}" tabindex="0" role="button" aria-label="${esc(l1 + ', ' + l2)}. Show this step"><title>${esc(s.label)}</title><rect x="${p.x}" y="${p.y}" width="${W}" height="${H}" rx="6"/><text x="${p.x + 10}" y="${p.y + 17}" class="t1">${esc(short(l1))}</text><text x="${p.x + 10}" y="${p.y + 33}" class="t2">${esc(short(l2))}</text></g>`);
  }
  const w = (maxD + 1) * CW - (CW - W) + 2, h = row * RH;
  const said = [`It runs ${now} step${now > 1 ? 's' : ''} while the person waits${checks ? `, after ${checks} checks` : ''}`];
  // A job queued under a condition (a callback's if:, or an if around the hand-off) may not run on every request.
  const iffy = st => !!(st.cond || jobTrigger(f, st)?.cond);
  const sure = stops.filter(st => st.how === 'async' && !iffy(st)).length, maybe = jobs - sure;
  const jobWords = sure && maybe ? `starts ${sure} background job${sure > 1 ? 's' : ''}, and up to ${maybe} more when their conditions hold` : maybe ? `may start up to ${maybe} background job${maybe > 1 ? 's' : ''}, each only when its condition holds` : `starts ${jobs} background job${jobs > 1 ? 's' : ''}`;
  const bgs = [jobs && jobWords, mails && `sends ${mails} email${mails > 1 ? 's' : ''}`].filter(Boolean);
  return `<div class="fmap"><p class="fm-say">${said[0]}${bgs.length ? `, then ${bgs.join(' and ')}` : ''}.</p>
    <div class="fm-legend small faint"><span class="k now"></span>While the person waits <span class="k later"></span>Later, in the background <span class="k cb"></span>Runs automatically on save</div>
    <div class="fm-scroll"><svg width="${w}" height="${h}" viewBox="-1 -1 ${w} ${h + 2}" role="group" aria-label="Map of this request">${edges.join('')}${boxes.join('')}</svg></div>
    <p class="small faint" style="margin:4px 0 0">Press a box to jump to that step below.</p></div>`;
}

/* What queues a background job or email: the line that hands it off, the step it sits in, and
   the condition, if any. A job that only runs when, say, the card moves boards must not read as
   something every save does. */
function jobTrigger(f, s) {
  const parent = f.stops.find(x => x.label === s.from); if (!parent) return null;
  const find = (ops, top) => { for (const o of ops || []) { const t = top || o; if (o.unit === s.unit && (o.go === 'async' || o.go === 'mail')) return {top: t, op: o}; const r = find(o.sub, t); if (r) return r; } return null; };
  const hit = find(parent.ops); if (!hit) return {parent};
  const m = (hit.top.text || '').match(/^(\w+) (\S+)(?: \((.*)\))?$/);
  const ifs = m && m[3] ? (m[3].match(/(?:if|unless): ([^ ]+(?: [^:]+)?)(?= on:|$)/) || [])[0] : null;
  const cond = ifs ? condText(ifs.replace(/^(if|unless): :?/, '$1 ')) : hit.op.cond ? condText(hit.op.cond) : '';
  return {parent, callback: m && parent.kind === 'callbacks' ? m[2] : null, event: m ? m[1] : null, line: hit.op.text, cond};
}

/* ---------- Flow: one request as a transit line ---------- */
function stopKey(s) { return s.kind + '|' + s.label; }
function viewFlow() {
  const f = D.flows[S.flow]; if (!f) return '<div class="empty">Pick a request or job.</div>';
  const chs = D.changes.chapters, mine = chs.map((c, i) => i).filter(i => chs[i].flows.includes(S.flow));
  const ci = mine.includes(S.flowChap) ? S.flowChap : mine.includes(S.chapter) && S.fromChapter ? S.chapter : mine[0];
  const chap = chs[ci];
  const before = D.changes.flowsBefore[S.flow];
  const quiet = !!chap && !S.fromChapter && S.flowChap == null;
  const cmp = S.compare && before && !quiet;
  CMP.add = cmp && chap?.lines ? new Set(chap.lines.add.map(normLine)) : null; CMP.rem = cmp && chap?.lines ? new Set(chap.lines.rem.map(normLine)) : null;
  let otherGone = 0;
  const beforeStops = cmp ? new Map(before.stops.map(s => [stopKey(s), s])) : null;
  const groups = {};
  for (const e of Object.keys(D.flows)) (groups[flowArea(e)] ||= []).push(e);
  // A list beside the flow, grouped by area, with a filter: recognise the request instead of recalling its name.
  const VORD = {GET: 0, POST: 1, PATCH: 2, PUT: 3, DELETE: 4};
  const sortKey = e => { const r = D.flows[e].route; return r ? `1 ${r.path} ${VORD[r.verb] ?? 9}` : `0 ${e}`; };
  const item = e => { const r = D.flows[e].route, on = e === S.flow;
    return `<li><button class="fitem${on ? ' on' : ''}" data-flow="${esc(e)}" data-q="${esc((flowTitle(e) + ' ' + e).toLowerCase())}" title="${esc(flowTitle(e))}"${on ? ' aria-current="true"' : ''}>${r ? `<span class="verb">${esc(r.verb)}</span>${esc(r.path)}` : `<span class="verb">JOB</span>${esc(e.replace('#perform', ''))}`}${U[e.split('#')[0]]?.changed && S.marks ? ' <i class="cdot" title="Changed"></i>' : ''}</button></li>`; };
  const here = flowArea(S.flow);
  const list = D.areas.filter(a => groups[a.id]).map(a => `<details class="fgroup"${a.id === here ? ' open' : ''}><summary>${esc(a.name)} <span class="faint">${groups[a.id].length}</span></summary><ul>${groups[a.id].sort((x, y) => sortKey(x) < sortKey(y) ? -1 : 1).map(item).join('')}</ul></details>`).join('');
  const HOW = {entry: 'Starts here', call: 'Calls', async: 'Later, in the background', mail: 'Sends an email, later', filter: 'Check before the action', callbacks: 'Runs automatically'};
  // Checks that come from app-wide modules (sign-in, request setup) run on nearly every request:
  // fold them into one stop so the checks this request adds stand out.
  const shown = [];
  for (const s of f.stops) {
    if (s.kind === 'filter' && s.appWide) { const last = shown[shown.length - 1]; if (last?.kind === 'appchecks') last.items.push(s); else shown.push({kind: 'appchecks', items: [s]}); }
    else shown.push(s);
  }
  const stops = shown.map(s => {
    if (s.kind === 'appchecks') return `<div class="stop filter appchecks"><div class="rail"><i></i></div><div class="body"><div class="title"><b>${s.items.length} app-wide check${s.items.length > 1 ? 's' : ''}</b><span class="pill">check</span><span class="small faint">Most requests run these first</span></div>
      <div class="small muted" style="margin-top:3px">${s.items.map(i => `${codeName(i.label, false)}${i.owner && U[i.owner] ? ` <span class="faint">from</span> ${ulink(i.owner, unitName(i.owner))}` : ''}`).join('<span class="faint"> · </span>')}</div></div></div>`;
    const id = s.unit;
    const isNew = cmp && !beforeStops.has(stopKey(s)) && (chap.steps.some(st => st.unit === s.unit) || (s.ops || []).some(o => inCommit(o.text, CMP.add)));
    const prev = cmp && beforeStops.get(stopKey(s));
    const changed = id && U[id]?.changed && S.marks;
    const queue = s.kind === 'job' && U[id]?.facts.queue ? ` on the ${U[id].facts.queue} queue` : '';
    const prevSet = prev ? opTexts(prev.ops) : null, nowSet = prev ? opTexts(s.ops) : null;
    let ops = (s.ops || []).map(o => opHtml(o, id, prevSet));
    if (prev) { const all = [...prevSet].filter(t => !nowSet.has(t) && t.trim() && t.trim() !== '…'), gone = all.filter(t => inCommit(t, CMP.rem));
      otherGone += all.length - gone.length;
      if (gone.length) ops.push(`<li class="faint small">Lines the change took out:</li>` + gone.map(t => `<li><code style="text-decoration:line-through">${esc(t)}</code> <span class="pill chg">removed</span></li>`).join('')); }
    const cls = ['stop', s.kind === 'filter' ? 'filter' : '', s.how === 'async' ? 'async' : '', s.how === 'mail' ? 'mail' : '', s.kind === 'callbacks' ? 'callbacks' : '', changed || isNew ? 'chgd' : ''].join(' ');
    return `<div class="${cls}" id="st-${f.stops.indexOf(s)}"><div class="rail"><i></i></div><div class="body">
      ${s.how === 'async' || s.how === 'mail' ? (t => `<div class="transfer">${esc(HOW[s.how])}${esc(queue)}${s.cond ? ', ' + condText(s.cond) : ''}</div>${t ? `<div class="small muted" style="margin:2px 0 4px">Queued by ${t.callback ? `the <code>${esc(t.event)} ${esc(t.callback)}</code> callback` : `<b>${esc(t.parent.label)}</b>`}${t.line ? `, at <code>${esc(t.line)}</code>` : ''}${t.cond ? `, <span class="when">${t.cond}</span>` : ''}.</div>` : ''}`)(jobTrigger(f, s)) : ''}
      <div class="title"><b>${id && s.kind !== 'callbacks' ? ulink(id, s.label) : esc(s.label)}</b><span class="pill">${esc(s.kind === 'filter' ? 'check' : s.kind === 'callbacks' ? 'callbacks' : U[id]?.kindLabel || s.kind)}</span>${isNew ? '<span class="pill new">new stop</span>' : changed ? '<span class="pill chg">changed</span>' : ''}
        ${s.how !== 'async' && s.how !== 'mail' ? `<span class="small faint">${esc(HOW[s.how] || '')}</span>` : ''}</div>
      ${s.kind === 'model' && !s.ops?.length ? `<div class="note">Runs the <code>${esc(s.label.split('#')[1] || '')}</code> method of ${ulink(id, unitName(id))}${s.line ? `, defined at line ${s.line}` : ''}. Its code could not be read, so the trace stops here.</div>` : ''}
      ${s.followed ? `<div class="small faint" style="margin-top:2px">Read from the code${s.line ? `, line ${s.line}` : ''}. The recorded trace stops before this.</div>` : ''}
      ${s.kind === 'callbacks' ? `<div class="note">These ${ulink(id, unitName(id))} callbacks run because the step above saves it. The traced request ends at the save, so this map adds them from the model's own code.</div>` : ''}
      ${ops.length ? `<ul class="ops">${ops.join('')}</ul>` : ''}${s.fw ? `<div class="small faint">${s.fw} Rails check${s.fw > 1 ? 's' : ''} hidden</div>` : ''}</div></div>`;
  }).join('');
  const gone = cmp ? before.stops.filter(s => !f.stops.some(x => stopKey(x) === stopKey(s))) : [];
  return `<section><h1>What happens when…</h1>
    <div class="flowwrap"><div class="flowmain">
    <h2 style="margin-top:0">${esc(flowTitle(S.flow))}</h2><div class="mono small muted">${esc(S.flow)} · ${f.stops.length} stops</div>
    ${quiet ? `<p class="small muted" style="margin-top:12px">${mine.length > 1 ? `${mine.length} recent commits` : `A recent commit, “${esc(chap.commit.message)}”,`} changed this request. <button class="small" data-flowchap="${ci}">Show what changed</button></p>` : chap ? `<div class="note warn" style="margin-top:12px">${mine.length > 1 ? `${mine.length} commits in this review change this request. Showing:<div class="chaplist">${mine.map(i => `<button class="small" data-flowchap="${i}" aria-pressed="${i === ci}">${i + 1}. ${esc(chs[i].commit.message)}</button>`).join('')}</div>` : `Changed by “${esc(chap.commit.message)}”. `}<button class="small" data-toggle="compare" aria-pressed="${S.compare}">Compare with before</button> <button class="small" data-chapter="${ci}">Read that change</button>${cmp ? `<div class="small" style="margin-top:4px">Marked <span class="pill new">new</span> and <span class="pill chg">removed</span>: only what “${esc(chap.commit.message)}” did.${mine.length > 1 ? ` Lines other commits in the review changed are marked <span class="pill faint">other commit</span>.` : ''}${otherGone ? ` ${otherGone} more line${otherGone > 1 ? 's were' : ' was'} taken out by other commits.` : ''}</div>` : ''}</div>` : ''}
    ${flowMap(f)}
    <div class="line">${stops}${gone.map(s => `<div class="stop gone"><div class="rail"><i></i></div><div class="body"><div class="title"><b>${esc(s.label)}</b><span class="pill chg">no longer here</span></div></div></div>`).join('')}</div>
    <p class="small faint" style="margin-top:10px">Solid line: runs now, in order. Dashed purple: runs later in the background. Square stops are checks that run before the action.</p></div><nav class="flowlist" aria-label="Other requests and jobs"><h2 class="sr">Other requests and jobs</h2><input id="flowfilter" type="search" placeholder="Filter, e.g. cards or POST" aria-label="Filter requests and jobs" value="${esc(S.flowq || '')}"><p class="small faint fcount">${Object.keys(D.flows).length} requests and jobs, by area</p>${list}</nav></div></section>`;
}

/* ---------- Changes: a story, riskiest first ---------- */
const BANNER = /^[+\- ]?# [╔║╚]/;
function diffHtml(lines) {
  lines = lines.filter(l => !BANNER.test(l) && !l.startsWith('+++') && !l.startsWith('---'));
  // Split into hunks; drop hunks that only touch Woods' own comment header in the indexed copy.
  // Line numbers are left out on purpose: the index numbers its annotated copy, not the real file.
  const hunks = [];
  for (const l of lines) { if (l.startsWith('@@') || !hunks.length) hunks.push([]); if (!l.startsWith('@@')) hunks[hunks.length - 1].push(l); }
  const real = hunks.filter(h => h.some(l => /^[+-]/.test(l)) && !h.every(l => /^[+\- ]\s*#/.test(l) || !l.slice(1).trim()));
  const hidden = hunks.length - real.length;
  diffHtml.add = real.flat().filter(l => l[0] === '+').length; diffHtml.del = real.flat().filter(l => l[0] === '-').length;
  return `<pre class="src diff">${real.map(h => h.map(l => {
    const k = l[0] === '+' ? 'add' : l[0] === '-' ? 'del' : '';
    return `<span class="${k}" data-n=""><b class="sg">${k === 'add' ? '+' : k === 'del' ? '−' : ' '}</b>${esc(l.slice(1)) || ' '}</span>`;
  }).join('')).join('<span class="hunk" data-n="">⋯</span>')}</pre>${hidden ? `<p class="small faint">${hidden} change${hidden > 1 ? 's' : ''} to Woods' own notes at the top of the file left out.</p>` : ''}`;
}
function causedGroups(list) {
  const groups = new Map();
  for (const r of list) {
    const k = [r.kind, r.owner || '', r.what || ''].join('|');
    if (!groups.has(k)) groups.set(k, []);
    groups.get(k).push(r);
  }
  return [...groups.values()];
}
// Which chapter a risk comes from: the one whose steps change the part that owns it.
function causedChapter(r) {
  if (Number.isInteger(r.chapter)) return r.chapter;
  const chs = D.changes.chapters, owner = r.owner || r.unit;
  let i = chs.findIndex(ch => ch.steps.some(st => st.unit === owner));
  if (i < 0 && U[owner]?.file) i = chs.findIndex(ch => (ch.commit.files || []).includes(U[owner].file));
  return i;
}
function causedText(list, withChapter = true) {
  return causedGroups(list).map(g => {
    const r = g[0], units = g.map(x => x.unit);
    const names = units.slice(0, 3).map(u => ulink(u)).join(', ') + (units.length > 3 ? ` and ${units.length - 3} more` : '');
    if (r.what) {
      const where = r.owner && units.some(u => u !== r.owner) ? `In ${ulink(r.owner)}, ${esc(r.what)}` : esc(r.what[0].toUpperCase() + r.what.slice(1));
      const ci = withChapter ? causedChapter(r) : -1;
      return `<p>${where}. This changes the checks that run before ${units.length} ${units.length > 1 ? 'controllers' : 'controller'}: ${names}.${ci >= 0 ? ` <a href="#changes" data-chapter="${ci}" data-step="0">From chapter ${ci + 1}</a>` : ''}</p>`;
    }
    return `<p>${esc(r.kind.replace(/_/g, ' '))} in ${names}.</p>`;
  }).join('');
}
// What one commit reaches: the parts it changes, what uses them, and the requests and jobs that run them.
function chapterImpact(ch) {
  const parts = [...new Set(ch.steps.map(st => st.unit).filter(Boolean))];
  const users = new Map();
  for (const p of parts) for (const e of IN[p] || []) if (e.fam !== 'tests' && e.fam !== 'reference' && !parts.includes(e.from) && U[e.from] && !U[e.from].plumbing && U[e.from].kind !== 'migration') users.set(e.from, U[e.from]);
  const top = [...users.values()].sort(byImp);
  const flows = [...new Set([...ch.flows, ...parts.flatMap(flowsThrough)])];
  const tests = (ch.commit.files || []).filter(f => /^(test|spec)\//.test(f)).length;
  const flowLink = e => `<a href="#flow" data-flow="${esc(e)}">${esc(flowTitle(e))}</a>`;
  const rows = [
    `<tr><th scope="row">Changes</th><td>${parts.map(p => ulink(p)).join(', ') || '<span class="faint">no mapped part</span>'}</td></tr>`,
    `<tr><th scope="row">Used by</th><td>${top.length ? `${top.length} other part${top.length > 1 ? 's' : ''}: ${top.slice(0, 5).map(x => ulink(x.id)).join(', ')}${top.length > 5 ? ` and ${top.length - 5} more` : ''}` : '<span class="faint">nothing else links to it</span>'}</td></tr>`,
    `<tr><th scope="row">Runs in</th><td>${flows.length ? `${flows.length} request${flows.length > 1 ? 's' : ''} or job${flows.length > 1 ? 's' : ''}: ${flows.slice(0, 5).map(flowLink).join(', ')}${flows.length > 5 ? ` and ${flows.length - 5} more` : ''}` : '<span class="faint">no traced request or job</span>'}</td></tr>`,
    (ld => ld.length ? `<tr><th scope="row">Also loaded by</th><td>${ld.length} request${ld.length > 1 ? 's' : ''} whose controller sets it up first: ${ld.slice(0, 5).map(flowLink).join(', ')}${ld.length > 5 ? ` and ${ld.length - 5} more` : ''}</td></tr>` : '')([...new Set(parts.flatMap(flowsLoading))].filter(e => !flows.includes(e))),
    (cs => cs.length ? `<tr class="riskrow"><th scope="row">Risk</th><td>${causedText(cs, false)}</td></tr>` : '')(D.changes.caused.filter(r => D.changes.chapters[causedChapter(r)] === ch)),
    ...(ch.dataRules || []).filter(r => !r.migration).map(r => `<tr class="riskrow"><th scope="row">Risk</th><td><p>${ulink(r.model)} gets a new rule for <span class="mono">${esc(r.field)}</span>${r.onlyOnChange ? `, and it only runs when ${esc(r.field)} changes. Records saved before this commit are never checked against it` : `. Records saved before this commit are only checked the next time they are saved`}, and no migration here fixes them.${r.readers.length ? ` ${r.readers.map(x => ulink(x)).join(', ')} also ${r.readers.length > 1 ? 'apply' : 'applies'} the rule when ${r.readers.length > 1 ? 'they run' : 'it runs'}, so those older records may start failing there.` : ''}${(r.after || []).map(a => ` Each time ${ulink(a.reader)} runs, it hands its result to ${ulink(a.via)} (<code>${esc(a.calls)}</code>), which runs <code>${esc(a.line)}</code>. So an older record can end up changed by <code>${esc(r.model)}#${esc(a.then)}</code> without anyone editing it.`).join('')}${(r.locked || []).length ? ` ${r.locked.map(x => ulink(x)).join(', ')} leave${r.locked.length > 1 ? '' : 's'} <span class="mono">${esc(r.field)}</span> out of updates, so an owner cannot fix an older record there.` : ''}</p></td></tr>`),
    tests ? `<tr><th scope="row">Tests</th><td>${tests} test file${tests > 1 ? 's' : ''} changed: ${(ch.commit.files || []).filter(f => /^(test|spec)\//.test(f)).map(f => `<span class="mono" title="${esc(f)}">${esc(f.replace(/^(test|spec)\//, ''))}</span>`).join(', ')}</td></tr>` : ''];
  return `<div class="tablebox" style="margin-top:8px"><table class="facts small"><caption class="sr">What this commit reaches</caption><tbody>${rows.join('')}</tbody></table></div>`;
}
function viewChanges() {
  const c = D.changes, chs = c.chapters;
  const affFlows = new Set(chs.flatMap(ch => ch.flows));
  const existing = Object.entries(c.existing).map(([k, n]) => `${n} ${k}${n > 1 ? 's' : ''}`).join(', ');
  const allSteps = chs.flatMap((ch, ci) => ch.steps.map((s, si) => ({ci, si, s})));
  const done = allSteps.filter(x => S.reviewed[x.ci + ':' + x.s.label]).length;
  const head = `<section><h1>What changed</h1>
    <p class="lead">${chs.length === c.commits.length ? `${c.commits.length} commits` : `${chs.length} of ${c.commits.length} commits`} changed ${changedParts().length} parts of ${esc(D.app.name)}. ${(l => `The latest to change app code is <b>${esc(l.message)}</b>, ${esc(when(l.date))}.`)(chs.map(x => x.commit).sort((a, b) => b.date.localeCompare(a.date))[0])} The review below reads each commit as a chapter, riskiest first; each step is one part, in the order a request reaches it.</p>
    ${commitList()}
    <div class="tri"><div class="card caused">${(dr => `${(n => `<b>${n}</b>${n === 1 ? 'risk' : 'risks'} caused across all ${chs.length} commits`)(causedGroups(c.caused).length + dr.length)}<div class="small muted">${causedText(c.caused)}${dr.map(([r, ci]) => `<p>${ulink(r.model)} gets a new rule for <span class="mono">${esc(r.field)}</span> that records saved earlier never met${(r.after || []).length ? `, and older ones can be changed on their own by <code>${esc(r.model)}#${esc(r.after[0].then)}</code>` : ''}. <a href="#changes" data-chapter="${ci}" data-step="0">From chapter ${ci + 1}</a></p>`).join('')}</div>`)(chs.flatMap((ch, ci) => (ch.dataRules || []).filter(r => !r.migration).map(r => [r, ci])))}</div>
      <div class="card affected"><b>${affFlows.size}</b>requests and jobs that now behave differently<div class="small muted">${[...affFlows].slice(0, 4).map(e => esc(flowTitle(e))).join('; ')}${affFlows.size > 4 ? '…' : ''}</div></div>
      <div class="card existing"><b>${Object.values(c.existing).reduce((a, b) => a + b, 0)}</b>issues that were already there<div class="small muted">${esc(existing)}. Not caused by these changes, so left out of the review.</div></div></div>`;
  if (S.az) {
    const list = changedParts().sort((a, b) => a.label.localeCompare(b.label));
    return head + `<div class="navbtns"><span></span><button data-toggle="az" aria-pressed="true">Back to the story</button></div>${unitRows(list, u => u.new ? 'new' : 'changed')}</section>`;
  }
  const ch = chs[S.chapter], s = ch.steps[S.step];
  const key = S.chapter + ':' + s.label;
  const tocShort = (x, ci) => { const n = x.steps.filter(st => S.reviewed[ci + ':' + st.label]).length;
    return `<button data-chapter="${ci}" data-step="0"><div class="row"><span class="check ${x.steps.length && n === x.steps.length ? 'on' : ''}">${x.steps.length && n === x.steps.length ? '✓' : ''}</span><div><div>${ci + 1}. ${esc(x.commit.message.length > 60 ? x.commit.message.slice(0, 58) + '…' : x.commit.message)}</div><div class="small muted">${!x.steps.length ? 'No traced parts: front-end code only' : `${n ? `${n} of ` : ''}${x.steps.length} step${x.steps.length > 1 ? 's' : ''}${n ? ' reviewed' : ''}`}</div></div></div></button>`; };
  const toc = chs.map((x, ci) => ci !== S.chapter ? tocShort(x, ci) : `<div class="grouphead" title="${esc(x.commit.message)}">${ci + 1}. ${esc(x.commit.message.length > 60 ? x.commit.message.slice(0, 58) + '…' : x.commit.message)}</div><div class="rows">${x.steps.map((st, si) => {
    const on = S.reviewed[ci + ':' + st.label];
    return `<button data-chapter="${ci}" data-step="${si}"><div class="row ${ci === S.chapter && si === S.step ? 'cur' : ''}"><span class="check ${on ? 'on' : ''}">${on ? '✓' : ''}</span><div><div>${esc(st.label)}</div><div class="small muted">${esc(st.items[0]?.text || '')}</div></div></div></button>`;
  }).join('')}</div>`);
  const tocHtml = `${toc.slice(0, S.chapter).length ? `<div class="rows">${toc.slice(0, S.chapter).join('')}</div>` : ''}${toc[S.chapter]}${S.chapter < chs.length - 1 ? `<div class="grouphead">Later chapters</div><div class="rows">${toc.slice(S.chapter + 1).join('')}</div>` : ''}`;
  const also = s.alsoRunsFrom.filter(e => !s.flows.includes(e) || true);
  const isFirst = S.chapter === 0 && S.step === 0, isLast = S.chapter === chs.length - 1 && S.step === ch.steps.length - 1;
  return head + `<div class="story">
    <div class="storymain"><div class="chapterhead"><div class="small muted">Chapter ${S.chapter + 1} of ${chs.length} · commit <span class="mono">${esc(ch.commit.sha)}</span></div>
      <h2 style="margin-top:4px">${esc(ch.commit.message)}</h2>
      ${ch.why.length ? `<p class="small" style="margin:8px 0 0">${S.chapter === 0 ? 'Read first because it ' : 'It '}${esc(ch.why.join(', '))}.</p>` : ''}
      ${chapterImpact(ch)}</div>
      <div class="card"><div class="small muted">Step ${S.step + 1} of ${ch.steps.length}</div>
        <div class="title" style="display:flex;gap:8px;align-items:baseline;flex-wrap:wrap;margin-top:4px"><h2>${s.unit ? ulink(s.unit, s.label) : esc(s.label)}</h2>${s.unit ? kindPill(s.unit) : ''}${chgPill(s.unit)}</div>
        ${s.items.map(i => `<p class="sentence">${esc(i.text)}</p>`).join('')}
        ${also.length ? `<div class="note warn"><b>This runs on every save that meets its condition, not only in the change's own request.</b> Today that includes ${also.map(e => `<a href="#flow" data-flow="${esc(e)}">${esc(flowTitle(e))}</a>`).join(', ')}.</div>` : ''}
        ${s.items.some(i => i.risk === 'access') ? `<div class="note warn"><b>Who can do what changes here.</b> ${s.items.filter(i => i.risk === 'access').map(i => esc(i.text)).join('; ')}. It applies on: ${s.flows.map(e => `<a href="#flow" data-flow="${esc(e)}">${esc(flowTitle(e))}</a>`).join(', ')}.</div>` : ''}
        ${s.flows.length && !also.length && !s.items.some(i => i.risk === 'access') ? `<p class="small muted">On ${s.flows.length} request${s.flows.length > 1 ? 's' : ''} or job${s.flows.length > 1 ? 's' : ''}: ${s.flows.slice(0, 5).map(e => `<a href="#flow" data-flow="${esc(e)}">${esc(flowTitle(e))}</a>`).join(', ')}</p>` : ''}
        ${s.diff.length ? (() => { const body = diffHtml(s.diff); return `<details open style="margin-top:10px"><summary>The code change (${diffHtml.add} added, ${diffHtml.del} removed)</summary>${body}</details>`; })() : ''}</div>
      <div class="navbtns"><button data-step-go="-1" ${isFirst ? 'disabled' : ''}>Previous</button>
        <span style="display:flex;gap:8px"><button data-review="${esc(key)}" aria-pressed="${!!S.reviewed[key]}">${S.reviewed[key] ? 'Reviewed' : 'Mark reviewed'}</button><button class="primary" data-step-go="1" ${isLast ? 'disabled' : ''}>${isLast ? 'All steps read' : 'Next step'}</button></span></div>
      ${(() => { const extra = ch.minor.filter(m => !ch.steps.some(st => U[st.unit]?.file === m.label)); return extra.length ? `<p class="small faint">Also touched in this commit, with no step of its own: ${extra.map(m => esc(m.label)).join(', ')}.</p>` : ''; })()}</div><nav class="toc" aria-label="Review steps"><div class="small muted">${done} of ${allSteps.length} steps reviewed</div><div class="progress"><i style="width:${allSteps.length ? done / allSteps.length * 100 : 0}%"></i></div>${tocHtml}
      <p><button class="small" data-toggle="az" aria-pressed="false">Show all changed parts A to Z</button></p></nav></div></section>`;
}
function stepGo(d) {
  const chs = D.changes.chapters; let c = S.chapter, s = S.step + d;
  if (s >= chs[c].steps.length) { if (c < chs.length - 1) { c++; s = 0; } else s = chs[c].steps.length - 1; }
  if (s < 0) { if (c > 0) { c--; s = chs[c].steps.length - 1; } else s = 0; }
  S.chapter = c; S.step = s; render(); showStep();
}
// On a narrow screen the step list sits under the step: bring the step's top into view after a move
function showStep() {
  const m = $('.storymain'); if (m && innerWidth <= 980 && m.getBoundingClientRect().top < 0) m.scrollIntoView({behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth', block: 'start'});
}

/* ---------- render and events ---------- */
function render() {
  const v = {home: viewHome, map: viewMap, area: viewArea, unit: viewUnit, flow: viewFlow, changes: viewChanges}[S.view] || viewHome;
  $('#view').innerHTML = v();
  document.querySelectorAll('nav [data-go]').forEach(b => b.setAttribute('aria-pressed', b.dataset.go === S.view || (S.view === 'area' && b.dataset.go === 'map')));
  renderTrail();
  hidePeek();
  if (S.view === 'unit' && U[S.unit]?.kind === 'policy') loadRules();
  if (S.view === 'flow') { if (S.flowq) filterFlows(S.flowq); const on = $('.fitem.on'), L = $('.flowlist'); if (on && L) L.scrollTop = on.offsetTop - L.clientHeight / 3; }
  if (S.view === 'changes') { const c = $('.toc .row.cur'), T = $('.story>.toc'); if (c && T && T.scrollHeight > T.clientHeight) T.scrollTop = c.offsetTop - T.clientHeight / 3; }
  if (S.view === 'unit' && S.colUse) loadColUse();
  if (S.view === 'unit') { const d = $('#srcbox'); d && d.addEventListener('toggle', () => d.open && loadSource(), {once: true}); }
}
document.addEventListener('click', e => {
  const t = e.target.closest('[data-go],[data-open],[data-flow],[data-ask],[data-area],[data-expand],[data-toggle],[data-dial],[data-pin],[data-mapsel],[data-mapsel-area],[data-flowsof],[data-chapter],[data-step-go],[data-review],[data-trail],[data-stopjump],[data-reach],[data-coluse],[data-scroll],[data-flowchap],#sugg button');
  if (!t) return;
  if (t.tagName === 'A') e.preventDefault();
  const d = t.dataset;
  if (t.closest('#sugg')) return pickSugg(+d.i);
  if (d.go === 'flow' && S.view !== 'flow') { const fl = contextFlow(); if (fl) return go('flow', {flow: fl}); }
  if (d.go) return go(d.go);
  if (d.open) return go('unit', {unit: d.open});
  if (d.flowchap !== undefined) { S.flowChap = +d.flowchap; return render(); }
  if (d.flow) { S.flowChap = S.view === 'changes' ? S.chapter : null; S.fromChapter = S.view === 'changes'; return go('flow', {flow: d.flow}); }
  if (d.ask) {
    S.ask = S.ask === d.ask ? null : d.ask; render();
    // On a narrow screen the answer lands below the five cards: bring it into view
    const p = $('.pick'); if (p && p.getBoundingClientRect().top > innerHeight * .6) p.scrollIntoView({behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth', block: 'start'});
    return;
  }
  if (d.expand) { S.expanded[d.expand] = true; return render(); }
  if (d.toggle) { S[d.toggle] = !S[d.toggle]; return render(); }
  if (d.dial) { S.dial = d.dial; return render(); }
  if (d.pin) { S.pins = S.pins.includes(d.pin) ? S.pins.filter(x => x !== d.pin) : [...S.pins, d.pin].slice(-6); store.set('pins', S.pins); return render(); }
  if (d.mapselArea) return go('area', {area: d.mapselArea});
  if (d.area) return go('area', {area: d.area});
  if (d.flowsof) { const fl = flowsThrough(d.flowsof); return go('flow', {flow: fl.sort((a, b) => D.flows[b].stops.length - D.flows[a].stops.length)[0]}); }
  if (d.chapter !== undefined) { S.az = false; go('changes', {chapter: +d.chapter, step: +(d.step || 0)}); return showStep(); }
  if (d.stopjump !== undefined) return jumpToStop(d.stopjump);
  if (d.coluse) { const back = S.colUse === d.coluse; S.colUse = back ? null : d.coluse; S.colOpen = S.unit; render(); if (back) document.getElementById('colbox')?.scrollIntoView({block: 'center'}); else scrollTo(0, 0); return; }
  if (d.reach) { S.reachOpen = S.reachOpen === d.reach ? null : d.reach; return render(); }
  if (d.scroll) { document.getElementById(d.scroll)?.scrollIntoView({behavior: 'smooth', block: 'start'}); return; }
  if (d.stepGo) return stepGo(+d.stepGo);
  if (d.review) { S.reviewed[d.review] = !S.reviewed[d.review]; store.set('reviewed', S.reviewed); if (S.reviewed[d.review]) return stepGo(1); return render(); }
  if (d.trail) { const en = S.trail[+d.trail]; if (en) { S.trail = S.trail.slice(0, +d.trail); go(en.view, en.view === 'unit' ? {unit: en.id} : en.view === 'flow' ? {flow: en.id} : {}); } }
});
function jumpToStop(i) {
  const el = document.getElementById('st-' + i); if (!el) return;
  el.scrollIntoView({behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth', block: 'center'});
  el.classList.remove('flash'); void el.offsetWidth; el.classList.add('flash');
  el.querySelectorAll('details.inner-auto').forEach(d => d.open = true);
}
document.addEventListener('keydown', e => { const g = e.target.closest?.('[data-stopjump]'); if (g && (e.key === 'Enter' || e.key === ' ')) { e.preventDefault(); jumpToStop(g.dataset.stopjump); } });
// The Flows tab opens on a request through what is on screen (a part, or an area's parts), not the last one seen.
function contextFlow() {
  const longest = fl => fl.sort((a, b) => D.flows[b].stops.length - D.flows[a].stops.length)[0];
  if (S.view === 'unit' && S.unit) { const fl = flowsThrough(S.unit); if (fl.length) return longest(fl); }
  if (S.view === 'area' && S.area) {
    const ids = new Set(Object.keys(D.units).filter(id => D.units[id].area === S.area));
    const fl = Object.keys(D.flows).filter(k => D.flows[k].stops.some(st => ids.has(st.unit)));
    if (fl.length) return longest(fl);
  }
  return null;
}
function filterFlows(q) {
  q = (q || '').trim().toLowerCase(); S.flowq = q; let n = 0;
  for (const g of document.querySelectorAll('.fgroup')) {
    let hit = 0;
    for (const b of g.querySelectorAll('.fitem')) { const ok = !q || q.split(/\s+/).every(w => b.dataset.q.includes(w)); b.parentElement.hidden = !ok; hit += ok; }
    g.hidden = !hit; if (q) g.open = hit > 0 && hit <= 40; n += hit;
  }
  const c = document.querySelector('.fcount'); if (c) c.textContent = q ? `${n} match${n === 1 ? '' : 'es'}` : `${Object.keys(D.flows).length} requests and jobs, by area`;
}
document.addEventListener('input', e => { if (e.target.id === 'flowfilter') filterFlows(e.target.value); });
document.addEventListener('keydown', e => {
  if (e.target.matches('input,select,textarea')) return;
  if (e.key === '/') { e.preventDefault(); $('#q').focus(); }
  if (e.key === 'Escape') hidePeek();
  if (S.view === 'changes' && !S.az) { if (e.key === 'ArrowRight' || e.key === 'n') stepGo(1); if (e.key === 'ArrowLeft' || e.key === 'p') stepGo(-1); }
});

/* ---------- peek: know what a link is before following it ---------- */
let peekTimer;
function showPeek(el) {
  const id = el.dataset.unit, u = U[id]; if (!u) return;
  const p = $('#peek');
  p.innerHTML = `<div class="crumbs">${esc(u.area)} › ${esc(layerOf(id).name)}</div><b>${esc(u.label)}</b> <span class="pill">${esc(u.kindLabel)}</span> ${chgPill(id)}
    ${u.purpose ? `<p class="small muted" style="margin:6px 0">${esc(u.purpose)}</p>` : ''}${u.beacons.length ? `<div class="badges" style="margin-top:6px">${u.beacons.map(b => `<span class="beacon">${esc(b)}</span>`).join('')}</div>` : ''}
    <p class="small faint" style="margin:8px 0 0">${neighbours(id).size} connections${flowsThrough(id).length ? ` · on ${flowsThrough(id).length} flows` : ''}</p>`;
  const r = el.getBoundingClientRect();
  const left = Math.min(window.innerWidth - 336, Math.max(8, r.left));
  const below = r.bottom + 8 + 170 < window.innerHeight;
  p.style.left = left + 'px'; p.style.top = (below ? r.bottom + 8 : Math.max(8, r.top - 8 - 170)) + 'px';
  p.classList.add('open');
}
function hidePeek() { clearTimeout(peekTimer); $('#peek').classList.remove('open'); }
document.addEventListener('mouseover', e => { const el = e.target.closest('[data-unit]'); if (!el) return; clearTimeout(peekTimer); peekTimer = setTimeout(() => showPeek(el), 150); });
document.addEventListener('mouseout', e => { if (e.target.closest('[data-unit]')) hidePeek(); });
document.addEventListener('focusin', e => { const el = e.target.closest('[data-unit]'); el ? (peekTimer = setTimeout(() => showPeek(el), 150)) : hidePeek(); });
window.addEventListener('scroll', hidePeek, {passive: true});

/* ---------- boot ---------- */
(async () => {
  try {
    const r = await fetch(APP_DIR + 'data.json');
    D = await r.json();
  } catch (e) { $('#loading').textContent = 'The map data could not be loaded.'; return; }
  U = D.units;
  // Tidy counts that come from the index: "1 scopes" → "1 scope", drop "0 columns"
  const tidy = s => s.replace(/(^| · )0 columns( · |$)/, (m, a, b) => a && b ? ' · ' : '').replace(/\b1 ((?:app )?[a-z]+?)s\b/g, '1 $1');
  for (const k in U) { if (U[k].purpose) U[k].purpose = tidy(U[k].purpose); if (U[k].beacons) U[k].beacons = U[k].beacons.map(tidy); }
  for (const u of Object.values(U)) if (u.kind === 'caching') { u.plumbing = true; u.label = 'Cache use in ' + u.label.replace(/^app\//, ''); }
  const known = new Set(D.edges.map(e => e[0] + '>' + e[1]));
  D.viaWords.flow_call ||= 'calls';
  for (const f of Object.values(D.flows)) for (const st of f.stops) for (const o of st.ops || [])
    if (st.unit && o.unit && st.unit !== o.unit && U[st.unit] && U[o.unit] && !known.has(st.unit + '>' + o.unit)) { known.add(st.unit + '>' + o.unit); D.edges.push([st.unit, o.unit, 'flow_call', 'request']); }
  for (const [a, b, via, fam] of D.edges) { (OUT[a] ||= []).push({to: b, via, fam}); (IN[b] ||= []).push({from: a, via, fam}); FAMV[via] = fam; }
  IDX = searchIndex();
  if (!U[S.unit]) S.unit = Object.values(U).filter(u => u.kind === 'model' && !u.plumbing).sort((a, b) => (b.importance || 0) - (a.importance || 0))[0]?.id || Object.keys(U)[0];
  if (!D.areas.some(a => a.id === S.area)) S.area = D.areas[0].id;
  $('#appname').textContent = '· ' + D.app.name;
  document.title = 'Woods Map · ' + D.app.name;
  if (!D.flows[S.flow]) {
    const len = e => D.flows[e].stops.length, all = Object.keys(D.flows);
    const through = all.filter(e => D.flows[e].stops.some(st => st.unit === S.unit || (st.ops || []).some(o => o.unit === S.unit)));
    S.flow = (through.length ? through : all).sort((a, b) => len(b) - len(a))[0];
  }
  // Preview links: ?view=unit&unit=Article (used to check each view; plain hash routes still work)
  const qp = new URLSearchParams(location.search);
  if (qp.get('view')) {
    for (const k of ['unit', 'flow', 'area', 'ask']) if (qp.get(k)) S[k] = qp.get(k);
    if (qp.get('chapter')) { S.chapter = +qp.get('chapter'); S.step = +(qp.get('step') || 0); }
    if (qp.get('theme')) document.documentElement.dataset.theme = qp.get('theme');
    S.view = qp.get('view'); render(); return;
  }
  fromHash();
})();
}
