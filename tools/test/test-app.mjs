import {JSDOM, VirtualConsole} from 'jsdom';
import fs from 'fs';
const [dir, app] = process.argv.slice(2);
const html = fs.readFileSync(dir + '/index.html', 'utf8').replace('<script src="app.js"></script>', '');
const vc = new VirtualConsole(); const errs = [];
vc.on('jsdomError', e => errs.push('jsdom: ' + e.message)); vc.on('error', e => errs.push('console: ' + e));
const dom = new JSDOM(html, {runScripts: 'outside-only', url: `https://x.test/?app=${app}#home`, virtualConsole: vc, pretendToBeVisual: true});
const w = dom.window;
w.fetch = async p => ({json: async () => JSON.parse(fs.readFileSync(dir + '/' + p, 'utf8'))});
w.scrollTo = () => {};
w.addEventListener('error', e => errs.push('uncaught: ' + e.message));
try { w.eval(fs.readFileSync(dir + '/app.js', 'utf8')); } catch (e) { errs.push('eval: ' + e.stack); }
const sleep = ms => new Promise(r => setTimeout(r, ms));
await sleep(1500);
const $ = s => w.document.querySelector(s);
const txt = () => $('#view').textContent.replace(/\s+/g, ' ').trim();
const click = sel => { const el = $(sel); if (!el) { errs.push('missing ' + sel); return false; } el.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); return true; };
const fire = (k, v) => { const b = w.document.createElement('button'); b.dataset[k] = v; w.document.body.append(b); b.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); b.remove(); };
const D = JSON.parse(fs.readFileSync(`${dir}/data/${app}/data.json`));
const report = name => console.log(`\n=== ${name} (${$('#view').querySelectorAll('*').length} nodes) ===\n` + txt().slice(0, 700));
const top = k => Object.values(D.units).filter(u => u.kind === k && !u.plumbing).sort((a, b) => b.importance - a.importance)[0]?.id;
const longest = Object.entries(D.flows).sort((a, b) => b[1].stops.length - a[1].stops.length)[0][0];
const steps = [
 ['home', () => {}],
 ['ask where', () => click('[data-ask="where"]')],
 ['ask changed', () => click('[data-ask="changed"]')],
 ['map', () => click('nav [data-go="map"]')],
 ['area 1', () => click(`[data-area="${D.areas[0].id}"]`)],
 ['model ' + top('model'), () => fire('open', top('model'))],
 ['controller ' + top('controller'), () => fire('open', top('controller'))],
 ['job ' + top('job'), () => fire('open', top('job'))],
 ['flow ' + longest, () => fire('flow', longest)],
 ['changes', () => click('nav [data-go="changes"]')],
 ['next', () => click('[data-step-go="1"]')],
 ['chapter 2', () => click('[data-chapter="1"]')],
];
for (const [n, f] of steps) { const t0 = performance.now(); try { f(); } catch (e) { errs.push(n + ': ' + e.stack); } await sleep(50); report(n + ` [${Math.round(performance.now() - t0)}ms]`); }
let t0 = performance.now();
for (const id of Object.keys(D.units)) { fire('open', id); if (!txt().length) errs.push('empty unit ' + id); }
console.log('\nall units', Object.keys(D.units).length, Math.round(performance.now() - t0), 'ms');
t0 = performance.now();
for (const id of Object.keys(D.flows)) fire('flow', id);
console.log('all flows', Object.keys(D.flows).length, Math.round(performance.now() - t0), 'ms');
console.log('\nERRORS (' + errs.length + '):\n' + errs.slice(0, 30).join('\n'));
