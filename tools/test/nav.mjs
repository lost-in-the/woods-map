// Text-mode driver for the Woods Map prototype, for timed navigation tests.
// usage: node nav.mjs <protoDir> <sessionFile> <cmd> [arg]
//   cmds: start | show | click N | search TEXT | back
// Every call replays the session's earlier actions, then prints the page with numbered things to press.
import {JSDOM, VirtualConsole} from 'jsdom';
import fs from 'fs';
const [dir, sess, cmd, ...rest] = process.argv.slice(2);
const arg = rest.join(' ');
let S = fs.existsSync(sess) && cmd !== 'start' ? JSON.parse(fs.readFileSync(sess, 'utf8')) : {actions: [], log: []};
const html = fs.readFileSync(dir + '/index.html', 'utf8').replace('<script src="app.js"></script>', '');
const vc = new VirtualConsole();
const dom = new JSDOM(html, {runScripts: 'outside-only', url: 'https://x.test/' + (process.env.APP ? '?app=' + process.env.APP : '') + '#home', virtualConsole: vc, pretendToBeVisual: true});
const w = dom.window; const doc = w.document;
w.fetch = async p => ({json: async () => JSON.parse(fs.readFileSync(dir + '/' + p, 'utf8'))});
w.scrollTo = () => {}; w.Element.prototype.scrollIntoView = () => {};
w.matchMedia = w.matchMedia || (() => ({matches: false, addEventListener() {}}));
w.eval(fs.readFileSync(dir + '/app.js', 'utf8'));
const sleep = ms => new Promise(r => setTimeout(r, ms));
for (let i = 0; i < 60 && /Loading the map/.test(doc.body.textContent); i++) await sleep(100);
await sleep(300);
const ROOTS = () => [doc.querySelector('header'), doc.querySelector('#view'), doc.querySelector('#trail')];
const isClickable = el => el.matches('a[href],button,summary,[role=option]');
function hidden(el) {
  if (el.hidden || el.getAttribute('aria-hidden') === 'true') return true;
  const det = el.parentElement?.closest('details');
  if (det && !det.open && !el.closest('summary') && el !== det) { if (!el.closest('summary')) return true; }
  const cs = w.getComputedStyle(el); return cs.display === 'none' || cs.visibility === 'hidden';
}
const BLOCK = /^(DIV|P|LI|TR|H1|H2|H3|H4|TABLE|UL|OL|SECTION|NAV|HEADER|MAIN|FOOTER|DETAILS|SUMMARY|FIGURE|ARTICLE|ASIDE|PRE|THEAD|TBODY|DL|DT|DD|FIELDSET)$/;
function render() {
  const list = []; let out = '';
  const walk = (n) => {
    if (n.nodeType === 3) { out += n.parentElement?.closest('pre') ? n.textContent : n.textContent.replace(/\s+/g, ' '); return; }
    if (n.nodeType !== 1) return;
    if (/^(SCRIPT|STYLE|SVG|svg|INPUT|TEMPLATE)$/.test(n.tagName)) return;
    if (n.tagName === 'SELECT') { out += ` (drop-down list: ${n.options[n.selectedIndex]?.text || ''}) `; return; }
    if (hidden(n)) return;
    if (n.tagName === 'DETAILS' && !n.open) { const s = n.querySelector('summary'); if (s) walk(s); return; }
    if (isClickable(n)) {
      const kids = [...n.childNodes].filter(c => c.nodeType === 1 ? !hidden(c) : c.textContent.trim());
      const label = (n.getAttribute('aria-label') || (kids.length > 1 ? kids.map(c => c.textContent.trim()).filter(Boolean).join(' · ') : n.textContent)).replace(/\s+/g, ' ').trim();
      const pressed = n.getAttribute('aria-pressed') === 'true' ? '*' : '';
      list.push(n); out += ` [${list.length}${pressed}: ${label}] `; return;
    }
    const block = BLOCK.test(n.tagName) || (n.tagName === 'SPAN' && n.closest('pre') && w.getComputedStyle(n).display === 'block');
    if (block) out += '\n';
    if (n.tagName === 'TD' || n.tagName === 'TH') out += ' | ';
    if (/^H[1-4]$/.test(n.tagName)) out += '#'.repeat(+n.tagName[1]) + ' ';
    for (const c of n.childNodes) walk(c);
    out += block ? '\n' : ' ';
  };
  for (const r of ROOTS()) if (r) { out += '\n'; walk(r); }
  const sugg = doc.querySelector('#sugg');
  return {text: out.split('\n').map(l => l.replace(/ +/g, ' ').trim()).filter(Boolean).join('\n'), list};
}
async function act(a) {
  const {list} = render();
  if (a.t === 'click') { const el = list[a.n - 1]; if (!el) return 'No item ' + a.n; el.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); if (el.tagName === 'SUMMARY') { const d = el.closest('details'); const was = d.dataset.navWas === '1'; if (d.open === was) d.open = !was; d.dataset.navWas = d.open ? '1' : '0'; await sleep(80); } }
  if (a.t === 'search') { const q = doc.querySelector('#q'); q.value = a.q; q.dispatchEvent(new w.Event('input', {bubbles: true})); }
  if (a.t === 'back') { w.history.back(); await sleep(50); w.dispatchEvent(new w.PopStateEvent('popstate', {state: w.history.state})); }
  await sleep(30); return '';
}
for (const a of S.actions) await act(a);
let msg = '';
if (cmd === 'click') { const a = {t: 'click', n: +arg}; msg = await act(a); if (!msg) S.actions.push(a); }
if (cmd === 'search') { const a = {t: 'search', q: arg}; await act(a); S.actions.push(a); }
if (cmd === 'back') { const a = {t: 'back'}; await act(a); S.actions.push(a); }
if (cmd !== 'show') S.log.push({cmd, arg, at: Date.now()});
fs.writeFileSync(sess, JSON.stringify(S));
const {text} = render();
let sug = '';
const box = doc.querySelector('#sugg');
if (box && box.classList.contains('open')) sug = '\n(Search suggestions are listed above as numbered items.)';
const MAX = 9000;
console.log((msg ? msg + '\n' : '') + `Actions so far: ${S.actions.length}\n` + (text.length > MAX ? text.slice(0, MAX) + `\n…(page continues, ${text.length - MAX} more characters cut)` : text) + sug);
