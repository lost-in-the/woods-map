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
const fire = (k, v) => { const b = w.document.createElement('button'); b.dataset[k] = v; w.document.body.append(b); b.dispatchEvent(new w.MouseEvent('click', {bubbles: true})); b.remove(); };
for (const u of ['Card', 'Webhook::Delivery', 'User']) { fire('open', u); await sleep(50); const t = w.document.querySelector('#view').textContent.replace(/\s+/g, ' '); const i = t.indexOf('cover it directly'); console.log(u, '→', t.slice(i - 20, i + 70)); }
console.log(errs.join('\n'));
