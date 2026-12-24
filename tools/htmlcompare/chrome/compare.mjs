// SPDX-License-Identifier: MIT
// compare.mjs - Chrome's verdict of each test of a run, from shoot.mjs' pictures.
//
//   node compare.mjs [--wpt DIR] RUN RESULTS.jsonl OUT.tsv
//
// Judged as htmlcompare judges ours: like one of the pages it matches (any),
// unlike every one it mismatches, a comparison within the test's
// `<meta name=fuzzy>` for that reference (the last that applies; one naming a
// reference for that one alone) - the largest difference of a channel and the
// pixels that differ at all -; a check-layout test by testharness' results
// (all its subtests pass and the harness is OK). A reference that is not in
// the checkout is `noref`, a page without a picture `noshot`.
//
// OUT.tsv, a line a test: test, ours, chrome (pass/fail/noref/noshot),
// folder, kind, fuzzy or -, what was measured.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { parseArgs } from 'node:util';

const here = path.dirname(new URL(import.meta.url).pathname);
const { values: opt, positionals } = parseArgs({
  allowPositionals: true,
  options: { wpt: { type: 'string', default: path.resolve(here, '../../../toolchain/wpt') } },
});
if (positionals.length !== 3) {
  console.error('usage: node compare.mjs [--wpt DIR] RUN RESULTS.jsonl OUT.tsv');
  process.exit(2);
}
const [run, resultsPath, outPath] = positionals;
const meta = JSON.parse(fs.readFileSync(path.join(run, 'meta.json'), 'utf8'));
const jobs = new Map(JSON.parse(fs.readFileSync(path.join(run, 'jobs.json'), 'utf8')).map(j => [j.url, j]));
const results = new Map();
for (const l of fs.readFileSync(resultsPath, 'utf8').split('\n')) {
  if (!l.trim()) continue;
  const r = JSON.parse(l);
  results.set(r.url, r);
}

// A PNG's pixels as RGB, 8 bits each: what Chrome's screenshots are (8-bit
// grey, grey and alpha, RGB or RGBA, not interlaced); null for another.
function decodePng(bytes) {
  if (bytes.readUInt32BE(0) !== 0x89504e47) return null;
  let at = 8, width = 0, height = 0, depth = 0, type = 0, interlace = 0;
  const idat = [];
  while (at + 8 <= bytes.length) {
    const len = bytes.readUInt32BE(at), kind = bytes.toString('latin1', at + 4, at + 8);
    const data = bytes.subarray(at + 8, at + 8 + len);
    if (kind === 'IHDR') { width = data.readUInt32BE(0); height = data.readUInt32BE(4); depth = data[8]; type = data[9]; interlace = data[12]; }
    else if (kind === 'IDAT') idat.push(data);
    else if (kind === 'IEND') break;
    at += 12 + len;
  }
  const channels = { 0: 1, 2: 3, 4: 2, 6: 4 }[type];
  if (depth !== 8 || !channels || interlace) return null;
  const raw = zlib.inflateSync(Buffer.concat(idat));
  const stride = width * channels, bpp = channels;
  const px = Buffer.alloc(stride * height);
  let prev = Buffer.alloc(stride);
  for (let y = 0; y < height; y++) {
    const filter = raw[y * (stride + 1)];
    const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
    const cur = px.subarray(y * stride, (y + 1) * stride);
    for (let i = 0; i < stride; i++) {
      const a = i >= bpp ? cur[i - bpp] : 0, b = prev[i], c = i >= bpp ? prev[i - bpp] : 0;
      let v = line[i];
      switch (filter) {
        case 1: v += a; break;
        case 2: v += b; break;
        case 3: v += (a + b) >> 1; break;
        case 4: { const p = a + b - c, pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c); v += pa <= pb && pa <= pc ? a : pb <= pc ? b : c; break; }
      }
      cur[i] = v & 255;
    }
    prev = cur;
  }
  const rgb = Buffer.alloc(width * height * 3);
  for (let i = 0, o = 0; i < px.length; i += channels, o += 3) {
    if (channels >= 3) { rgb[o] = px[i]; rgb[o + 1] = px[i + 1]; rgb[o + 2] = px[i + 2]; }
    else { rgb[o] = rgb[o + 1] = rgb[o + 2] = px[i]; }
  }
  return { width, height, rgb };
}

const cache = new Map();
function load(url) {
  if (cache.has(url)) return cache.get(url);
  const j = jobs.get(url), r = results.get(url);
  let img = null;
  if (j && r && !r.err && fs.existsSync(j.png)) img = decodePng(fs.readFileSync(j.png));
  if (cache.size > 400) cache.delete(cache.keys().next().value);
  cache.set(url, img);
  return img;
}

function range(s) {
  s = s.trim();
  if (s.includes('-')) { const [a, b] = s.split('-', 2); return [parseInt(a.trim() || '0', 10), parseInt(b.trim(), 10)]; }
  const n = parseInt(s, 10);
  return [n, n];
}

// `maxDifference;totalPixels`, each a number or a range, by name or place.
function fuzzyOf(content) {
  let ch = [0, 0], px = [0, 0];
  const parts = content.split(';').map(p => p.trim());
  for (let i = 0; i < parts.length; i++) {
    if (!parts[i]) continue;
    let which = i, val = parts[i];
    if (val.includes('=')) {
      const k = val.slice(0, val.indexOf('=')).trim().toLowerCase();
      val = val.slice(val.indexOf('=') + 1);
      which = k === 'maxdifference' ? 0 : k === 'totalpixels' ? 1 : -1;
      if (which < 0) return null;
    }
    const r = range(val);
    if (r.some(Number.isNaN)) return null;
    if (which === 0) ch = r; else px = r;
  }
  return [ch, px];
}

const white = { width: 800, height: 600, rgb: Buffer.alloc(800 * 600 * 3, 255) };

function judge(m) {
  if (m.kind === 'checklayout') {
    const r = results.get(m.url);
    if (!r || r.err) return ['noshot', ''];
    const th = r.th;
    if (!th) return ['fail', 'no testharness result'];
    const bad = th.tests.filter(t => t[1] !== 0);
    if (th.status !== 0 || bad.length || !th.tests.length) return ['fail', `th status ${th.status}, ${bad.length} of ${th.tests.length} subtests fail`];
    return ['pass', `${th.tests.length} subtests`];
  }
  const test = load(m.url);
  if (!test) return ['noshot', 'test'];
  if (test.width !== 800 || test.height !== 600) return ['fail', `size ${test.width}x${test.height}`];
  let matched = m.match.length === 0, ok = true;
  const detail = [];
  for (const [rel, refs] of [['==', m.match], ['!=', m.mismatch]]) {
    for (const ref of refs) {
      let img;
      if (ref.path === 'about:blank') img = white;
      else {
        if (!fs.existsSync(path.join(opt.wpt, ref.path))) return ['noref', ref.path];
        img = load(ref.url);
        if (!img) return ['noshot', ref.url];
      }
      let pixels = 0, largest = 0;
      if (img.width !== test.width || img.height !== test.height) { pixels = test.width * test.height; largest = 255; }
      else {
        const a = test.rgb, b = img.rgb;
        for (let i = 0; i < a.length; i += 3) {
          const d = Math.max(Math.abs(a[i] - b[i]), Math.abs(a[i + 1] - b[i + 1]), Math.abs(a[i + 2] - b[i + 2]));
          if (d > 0) { pixels++; if (d > largest) largest = d; }
        }
      }
      let fz = [[0, 0], [0, 0]];
      for (const f of m.fuzzy) {
        if (f.ref !== null && f.ref !== ref.path) continue;
        const got = fuzzyOf(f.content);
        if (got) fz = got;
      }
      const same = pixels === 0 || (fz[0][0] <= largest && largest <= fz[0][1] && fz[1][0] <= pixels && pixels <= fz[1][1]);
      detail.push(`${rel}${path.basename(ref.path)}:${pixels}/${largest}`);
      if (rel === '==' && same) matched = true;
      if (rel === '!=' && same) ok = false;
    }
  }
  return [ok && matched ? 'pass' : 'fail', detail.join(' ')];
}

const lines = [];
const counts = {};
for (const m of meta) {
  const [v, why] = judge(m);
  lines.push([m.test, m.ours, v, m.folder, m.kind, m.fuzzy.length ? 'fuzzy' : '-', why].join('\t'));
  const k = `${m.ours === 'pass' ? 'pass' : 'fail'}/${v}`;
  counts[k] = (counts[k] || 0) + 1;
}
fs.writeFileSync(outPath, lines.join('\n') + '\n');
console.log('ours/chrome', counts);
