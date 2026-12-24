// SPDX-License-Identifier: MIT
// shoot.mjs - each page of jobs.json drawn by Chrome, headless, over raw CDP.
//
//   node shoot.mjs --jobs RUN/jobs.json --results RUN/results.jsonl --profile DIR
//       [--base http://127.0.0.1:8151/] [--chrome /usr/bin/google-chrome-stable]
//       [--port 9351] [--par 4] [--chunk 300]
//
// As web-platform-tests' reftest runner takes a page: 800 by 600 at device
// scale factor 1; once loaded, its fonts ready, `reftest-wait` ended (it is
// sent `TestRendered`; 10 s at most) and two animation frames on, the
// viewport's picture saved where the job says. A page that loads testharness
// has its results kept (check-layout tests). A line of RESULTS for each page;
// pages it already has a picture of are passed over, so a run cut short goes
// on where it stopped.
//
// Chrome is started here with a profile of its own (--profile, never the
// user's), PAR tabs at once, and started again after CHUNK pages; stopped
// by its own process group. It never downloads: before any page is opened
// the browser is told to deny every download (Browser.setDownloadBehavior),
// the profile's download folder is one in the profile, and a download that
// is begun all the same is logged to PROFILE/downloads.log and ends the run.
import fs from 'node:fs';
import path from 'node:path';
import { spawn } from 'node:child_process';
import { parseArgs } from 'node:util';

const { values: opt } = parseArgs({
  options: {
    jobs: { type: 'string' }, results: { type: 'string' }, profile: { type: 'string' },
    base: { type: 'string', default: 'http://127.0.0.1:8151/' },
    chrome: { type: 'string', default: '/usr/bin/google-chrome-stable' },
    port: { type: 'string', default: '9351' }, par: { type: 'string', default: '4' }, chunk: { type: 'string', default: '300' },
  },
});
if (!opt.jobs || !opt.results || !opt.profile) {
  console.error('usage: node shoot.mjs --jobs JOBS.json --results RESULTS.jsonl --profile DIR [--base URL] [--par N] [--chunk N]');
  process.exit(2);
}
const PROFILE = path.resolve(opt.profile);
const BASE = opt.base.endsWith('/') ? opt.base : opt.base + '/';
const PORT = +opt.port, PAR = +opt.par, CHUNK = +opt.chunk;

const allJobs = JSON.parse(fs.readFileSync(opt.jobs, 'utf8'));
const done = new Set();
if (fs.existsSync(opt.results)) {
  for (const l of fs.readFileSync(opt.results, 'utf8').split('\n')) {
    if (!l) continue;
    try { const r = JSON.parse(l); if (!r.err && fs.existsSync(r.png)) done.add(r.url); } catch {}
  }
}
const todo = allJobs.filter(j => !done.has(j.url));
console.error(`jobs ${allJobs.length}, done ${done.size}, to do ${todo.length}`);
const out = fs.openSync(opt.results, 'a');

// Should anything slip past the deny, it lands in the profile, not ~/Downloads.
const dl = path.join(PROFILE, 'downloads');
fs.mkdirSync(path.join(PROFILE, 'Default'), { recursive: true });
fs.mkdirSync(dl, { recursive: true });
const prefsPath = path.join(PROFILE, 'Default', 'Preferences');
let prefs = {};
try { prefs = JSON.parse(fs.readFileSync(prefsPath, 'utf8')); } catch {}
prefs.download = { ...(prefs.download || {}), default_directory: dl, prompt_for_download: false, directory_upgrade: true };
prefs.savefile = { ...(prefs.savefile || {}), default_directory: dl };
fs.writeFileSync(prefsPath, JSON.stringify(prefs));
let downloaded = false;

const sleep = ms => new Promise(r => setTimeout(r, ms));
const withTimeout = (p, ms, what) => Promise.race([p, new Promise((_, j) => setTimeout(() => j(new Error('timeout ' + what)), ms))]);

function startChrome() {
  const args = ['--headless=new', `--remote-debugging-port=${PORT}`, `--user-data-dir=${PROFILE}`, '--window-size=800,600',
    '--force-device-scale-factor=1', '--force-color-profile=srgb', '--no-first-run', '--no-default-browser-check', '--disable-gpu',
    '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows',
    '--disable-extensions', '--disable-sync', '--disable-component-update', '--mute-audio', '--autoplay-policy=no-user-gesture-required',
    'about:blank'];
  const child = spawn(opt.chrome, args, { detached: true, stdio: ['ignore', 'ignore', 'pipe'] });
  fs.writeFileSync(path.join(PROFILE, 'chrome.pid'), String(child.pid));
  return new Promise((res, rej) => {
    let buf = '';
    const t = setTimeout(() => rej(new Error('chrome did not start')), 30000);
    child.stderr.on('data', d => {
      buf += d;
      const m = buf.match(/DevTools listening on (ws:\/\/\S+)/);
      if (m) { clearTimeout(t); child.stderr.removeAllListeners('data'); child.stderr.on('data', () => {}); res({ child, ws: m[1] }); }
    });
    child.on('exit', () => rej(new Error('chrome exited')));
  });
}

async function stopChrome(child, cdp) {
  try { await withTimeout(cdp.send('Browser.close'), 5000, 'Browser.close'); } catch {}
  for (let i = 0; i < 100 && child.exitCode === null && child.signalCode === null; i++) await sleep(100);
  try { process.kill(-child.pid, 'SIGKILL'); } catch {}
}

function connect(url) {
  const ws = new WebSocket(url);
  let id = 0; const pending = new Map(); const listeners = [];
  ws.onmessage = ev => {
    const m = JSON.parse(ev.data);
    if (m.id && pending.has(m.id)) { const p = pending.get(m.id); pending.delete(m.id); m.error ? p.rej(new Error(JSON.stringify(m.error))) : p.res(m.result); }
    else if (m.method) for (const l of listeners.slice()) l(m);
  };
  const send = (method, params = {}, sessionId) => {
    const mid = ++id; const msg = { id: mid, method, params }; if (sessionId) msg.sessionId = sessionId;
    ws.send(JSON.stringify(msg));
    return new Promise((res, rej) => pending.set(mid, { res, rej }));
  };
  return new Promise((res, rej) => { ws.onopen = () => res({ ws, send, listeners }); ws.onerror = rej; });
}

const settle = `(async () => {
  const t0 = performance.now();
  if (document.readyState !== 'complete') await new Promise(r => addEventListener('load', r, {once:true}));
  await document.fonts.ready;
  const root = document.documentElement;
  if (root && root.classList && root.classList.contains('reftest-wait')) {
    root.dispatchEvent(new Event('TestRendered', {bubbles: true}));
    while (root.classList.contains('reftest-wait') && performance.now() - t0 < 10000) await new Promise(r => setTimeout(r, 50));
    await document.fonts.ready;
  }
  await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(r)));
  return {wait: !!(root && root.classList && root.classList.contains('reftest-wait')), fonts: document.fonts.status, w: innerWidth, h: innerHeight, ct: document.contentType};
})()`;
// testharness' results, caught as its completion callback is set.
const thHook = `(() => { let real; window.__th = null; Object.defineProperty(window, 'add_completion_callback', { configurable: true, get() { return real; }, set(f) { real = f; let n = 0; const reg = () => { try { f((tests, status) => { window.__th = { status: status.status, tests: tests.map(t => [t.name, t.status, t.message]) }; }); } catch (e) { if (++n < 1000) Promise.resolve().then(reg); } }; reg(); } }); })()`;
const thGet = `(async () => { const t0 = performance.now(); if (!window.add_completion_callback) return null; while (!window.__th && performance.now() - t0 < 5000) await new Promise(r => setTimeout(r, 50)); return window.__th; })()`;

async function openTab(cdp) {
  return withTimeout((async () => {
    const { targetId } = await cdp.send('Target.createTarget', { url: 'about:blank', newWindow: true });
    const { sessionId } = await cdp.send('Target.attachToTarget', { targetId, flatten: true });
    await cdp.send('Page.enable', {}, sessionId);
    await cdp.send('Emulation.setDeviceMetricsOverride', { width: 800, height: 600, deviceScaleFactor: 1, mobile: false }, sessionId);
    await cdp.send('Page.addScriptToEvaluateOnNewDocument', { source: thHook }, sessionId);
    return { targetId, sessionId };
  })(), 15000, 'openTab');
}

function waitEvent(cdp, name, sessionId, ms) {
  let remove;
  return new Promise((res, rej) => {
    const t = setTimeout(() => { remove(); rej(new Error('timeout ' + name)); }, ms);
    const f = m => { if (m.method === name && m.sessionId === sessionId) { clearTimeout(t); remove(); res(m.params); } };
    remove = () => { const i = cdp.listeners.indexOf(f); if (i >= 0) cdp.listeners.splice(i, 1); };
    cdp.listeners.push(f);
  });
}

async function shoot(cdp, tab, job) {
  const rec = { url: job.url, png: job.png };
  const loaded = waitEvent(cdp, 'Page.loadEventFired', tab.sessionId, 20000);
  loaded.catch(() => {});
  const nav = await withTimeout(cdp.send('Page.navigate', { url: BASE + job.url }, tab.sessionId), 20000, 'navigate');
  if (nav.errorText) rec.nav = nav.errorText;
  try { await loaded; } catch { rec.load = 'timeout'; }
  const st = await withTimeout(cdp.send('Runtime.evaluate', { expression: settle, awaitPromise: true, returnByValue: true }, tab.sessionId), 20000, 'settle');
  rec.info = st.result && st.result.value;
  if (st.exceptionDetails) rec.settleErr = st.exceptionDetails.text;
  const shot = await withTimeout(cdp.send('Page.captureScreenshot', { format: 'png' }, tab.sessionId), 20000, 'screenshot');
  fs.mkdirSync(path.dirname(job.png), { recursive: true });
  fs.writeFileSync(job.png, Buffer.from(shot.data, 'base64'));
  if (job.th) {
    const th = await withTimeout(cdp.send('Runtime.evaluate', { expression: thGet, awaitPromise: true, returnByValue: true }, tab.sessionId), 10000, 'th');
    rec.th = th.result && th.result.value;
  }
  return rec;
}

const started = Date.now();
let count = 0;
for (let at = 0; at < todo.length && !downloaded; at += CHUNK) {
  const chunk = todo.slice(at, at + CHUNK);
  const { child, ws } = await startChrome();
  const cdp = await connect(ws);
  await cdp.send('Browser.setDownloadBehavior', { behavior: 'deny', eventsEnabled: true });
  cdp.listeners.push(m => {
    if (m.method === 'Browser.downloadWillBegin') {
      fs.appendFileSync(path.join(PROFILE, 'downloads.log'), JSON.stringify(m.params) + '\n');
      downloaded = true;
    }
    if (m.method === 'Page.javascriptDialogOpening') cdp.send('Page.handleJavaScriptDialog', { accept: true }, m.sessionId).catch(() => {});
  });
  let next = 0;
  async function worker() {
    let tab = await openTab(cdp);
    while (next < chunk.length && !downloaded) {
      const job = chunk[next++];
      let rec;
      try { rec = await shoot(cdp, tab, job); }
      catch (e) {
        rec = { url: job.url, png: job.png, err: String(e.message || e) };
        try { await withTimeout(cdp.send('Target.closeTarget', { targetId: tab.targetId }), 5000, 'close'); } catch {}
        tab = await openTab(cdp);
      }
      fs.writeSync(out, JSON.stringify(rec) + '\n');
      count++;
    }
    try { await withTimeout(cdp.send('Target.closeTarget', { targetId: tab.targetId }), 5000, 'close'); } catch {}
  }
  await Promise.all(Array.from({ length: PAR }, worker));
  await stopChrome(child, cdp);
  cdp.ws.close();
  const s = (Date.now() - started) / 1000;
  console.error(`${Math.min(at + CHUNK, todo.length)}/${todo.length} pages, ${s.toFixed(0)} s, ${(count / s).toFixed(1)} pages/s`);
}
fs.closeSync(out);
if (downloaded) {
  console.error(`a page began a download (denied): see ${path.join(PROFILE, 'downloads.log')} - stopped`);
  process.exit(1);
}
process.exit(0);
