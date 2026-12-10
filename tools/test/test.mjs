import {JSDOM, VirtualConsole} from 'jsdom';
import fs from 'fs';
const dir = process.argv[2];
const html = fs.readFileSync(dir + '/index.html', 'utf8').replace('<script src="app.js"></script>', '');
const vc = new VirtualConsole(); const errs = [];
vc.on('jsdomError', e => errs.push('jsdom: ' + e.message)); vc.on('error', e => errs.push('console: ' + e));
const dom = new JSDOM(html, {runScripts: 'outside-only', url: 'https://x.test/#home', virtualConsole: vc, pretendToBeVisual: true});
const w = dom.window;
w.fetch = async p => ({json: async () => JSON.parse(fs.readFileSync(dir + '/' + p, 'utf8'))});
w.scrollTo = () => {};
w.addEventListener('error', e => errs.push('uncaught: ' + e.message));
try { w.eval(fs.readFileSync(dir + '/app.js', 'utf8')); } catch (e) { errs.push('eval: ' + e.stack); }
const sleep = ms => new Promise(r => setTimeout(r, ms));
await sleep(500);
const $ = s => w.document.querySelector(s);
const txt = () => $('#view').textContent.replace(/\s+/g, ' ').trim();
const click = sel => { const el = $(sel); if (!el) { errs.push('missing ' + sel); return false; } el.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); return true; };
const fire = (k, v) => { const b = w.document.createElement('button'); b.dataset[k] = v; w.document.body.append(b); b.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); b.remove(); };
const report = name => console.log(`\n=== ${name} (${$('#view').querySelectorAll('*').length} nodes) ===\n` + (name.startsWith('next')||name.startsWith('chapter')||name==='changes' ? ($('.story > div') ? $('.story > div').textContent.replace(/\s+/g,' ') : '') : name.startsWith('flow')||name==='controller'||name==='job' ? txt() : txt().slice(0, 600)).slice(0,1800));
const steps = [
 ['home', () => {}],
 ['ask where', () => click('[data-ask="where"]')],
 ['ask when', () => click('[data-ask="when"]')],
 ['ask changed', () => click('[data-ask="changed"]')],
 ['map', () => click('nav [data-go="map"]')],
 ['area Publishing', () => click('[data-area="Publishing"]')],
 ['open Article', () => click('.ladder [data-open="Article"]')],
 ['controller', () => fire('open','ArticlesController')],
 ['job', () => fire('open','NotifySubscribersJob')],
 ['flow publish', () => fire('flow','ArticlesController#publish')],
 ['flow run_due', () => fire('flow','DashboardController#run_due')],
 ['changes', () => click('nav [data-go="changes"]')],
 ['next x3', () => { click('[data-step-go="1"]'); click('[data-step-go="1"]'); click('[data-step-go="1"]'); }],
 ['chapter 2', () => click('[data-chapter="1"]')],
 ['A-Z', () => click('[data-toggle="az"]')],
];
for (const [n, f] of steps) { try { f(); } catch (e) { errs.push(n + ': ' + e.stack); } await sleep(50); report(n); }
// search
const q = $('#q'); q.value = 'invoice'; q.dispatchEvent(new w.Event('input'));
console.log('\n=== search invoice ===\n' + $('#sugg').textContent.replace(/\s+/g, ' ').slice(0, 500));
// every unit and every flow renders
const D = JSON.parse(fs.readFileSync(dir + '/data/data.json'));
let bad = 0;
for (const id of Object.keys(D.units)) { const b = w.document.createElement('button'); b.dataset.open = id; w.document.body.append(b); b.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); b.remove(); if (!txt().length) { bad++; errs.push('empty unit ' + id); } }
for (const id of Object.keys(D.flows)) { const b = w.document.createElement('button'); b.dataset.flow = id; w.document.body.append(b); b.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); b.remove(); }
console.log('\nunits/flows rendered; trail:', $('#trail').textContent.replace(/\s+/g, ' ').slice(0, 200));
console.log('\nERRORS (' + errs.length + '):\n' + errs.slice(0, 30).join('\n'));
