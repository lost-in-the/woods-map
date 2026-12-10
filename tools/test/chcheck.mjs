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
const click = sel => $(sel)?.dispatchEvent(new w.MouseEvent('click', {bubbles: true}));
click('nav [data-go="changes"]'); await sleep(100);
const t = () => $('#view').textContent.replace(/\s+/g, ' ');
const tri = t(); const i = tri.indexOf('rule for'); console.log('TRI:', i >= 0 ? tri.slice(Math.max(0, i - 200), i + 200) : 'no data-rule line');
click('[data-chapter="1"]'); await sleep(100);
const c = t(); for (const k of ['records saved before', 'test files changed']) { const j = c.indexOf(k); console.log('\n' + k + ':', j >= 0 ? c.slice(Math.max(0, j - 150), j + 250) : 'MISSING'); }
console.log(errs.join('\n'));
