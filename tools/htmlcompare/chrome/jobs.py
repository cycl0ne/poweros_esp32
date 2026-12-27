#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""The pages Chrome is to draw for the tests `zig build wpt-reftests` runs.

    jobs.py [--wpt DIR] [--only LIST] REPORTS OUT

REPORTS is a directory of htmlcompare's reports (`--report`, one file a
folder, `# folder` and then `verdict ... path ...` lines) or one such
file. Every test they ran - passed, failed or in error, not those not run
- is taken, with its references and `<meta name=fuzzy>` read as
htmlcompare reads them: a `rel=match`/`rel=mismatch` link's address
against the page, `/` from the checkout's top, a fuzzy range for one
reference where it names it, the last that applies; a test with no
references is a check-layout test, judged by its testharness results.
A test with a `<meta name=variant>` is drawn with its first, and so is a
reference of it that reads it (variant-class.js). With `--only`, the
tests the file names alone, one a line.

Written to OUT: meta.json (each test: path, our verdict, folder, url,
kind, match, mismatch, fuzzy) and jobs.json (each page once: path, url,
png, th - whether testharness' results are to be kept); OUT/shots/ is
where shoot.mjs puts the pictures.
"""
import argparse, glob, json, os, posixpath, re
from collections import Counter
from urllib.parse import urlsplit

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..', '..'))

ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
ap.add_argument('--wpt', default=os.path.join(REPO, 'toolchain', 'wpt'))
ap.add_argument('--only')
ap.add_argument('reports')
ap.add_argument('out')
args = ap.parse_args()
WPT, OUT = args.wpt, args.out
only = set(open(args.only).read().split()) if args.only else None

files = sorted(glob.glob(os.path.join(args.reports, '*.txt'))) if os.path.isdir(args.reports) else [args.reports]
tests = []
for f in files:
    folder = None
    for line in open(f):
        line = line.rstrip('\n')
        if line.startswith('#'):
            folder = line[1:].strip()
            continue
        p = line.split(' ', 4)
        if len(p) < 4 or p[0] in ('skip', 'none'): continue
        if only is not None and p[3] not in only: continue
        tests.append((p[3], p[0], folder))

# `<html:link>` too: an SVG document's links are XHTML's under a prefix.
tag_re = re.compile(r'<(?:[A-Za-z_][\w.-]*:)?(link|meta)\b[^>]*>', re.I)

def attr(tag, name):
    m = re.search(r'[\s<]' + name + r'\s*=\s*("([^"]*)"|\'([^\']*)\'|([^\s>]+))', tag, re.I)
    if not m: return None
    v = m.group(2) if m.group(2) is not None else (m.group(3) if m.group(3) is not None else m.group(4))
    return v.replace('&amp;', '&')

def locate(page, href):
    href = href.strip()
    if href.lower() == 'about:blank': return 'about:blank', 'about:blank'
    sp = urlsplit(href)
    if sp.scheme in ('http', 'https') or href.startswith('/'): path = sp.path.lstrip('/')
    else: path = posixpath.normpath(posixpath.join(posixpath.dirname(page), sp.path))
    return path, path + (('?' + sp.query) if sp.query else '')

def png_for(url):
    return os.path.join(os.path.abspath(OUT), 'shots', re.sub(r'[^A-Za-z0-9._-]', '_', url.replace('/', '__')) + '.png')

meta, jobs, seen = [], [], {}

def add_job(url, path, th):
    if url in seen:
        if th: seen[url]['th'] = True
        return
    seen[url] = {'path': path, 'url': url, 'png': png_for(url), 'th': th}
    jobs.append(seen[url])

for t, ours, folder in tests:
    src = open(os.path.join(WPT, t), encoding='utf-8', errors='replace').read()
    matches, mismatches, fuzzy, variant = [], [], [], None
    for m in tag_re.finditer(src):
        tag = m.group(0)
        if m.group(1).lower() == 'link':
            rel = (attr(tag, 'rel') or '').lower().split()
            href = attr(tag, 'href')
            if href is None: continue
            if 'match' in rel: matches.append(href)
            if 'mismatch' in rel: mismatches.append(href)
        else:
            name = (attr(tag, 'name') or '').lower()
            if name == 'variant' and variant is None: variant = attr(tag, 'content')
            elif name == 'fuzzy':
                c = attr(tag, 'content')
                if c is not None: fuzzy.append(c)
    q = variant if (variant and variant.startswith('?')) else ''

    def refs(lst):
        out = []
        for h in lst:
            path, url = locate(t, h)
            file = os.path.join(WPT, path)
            if q and path != 'about:blank' and os.path.exists(file) and 'variant-class.js' in open(file, errors='replace').read():
                url = path + q
            out.append({'href': h, 'path': path, 'url': url})
        return out

    M, MM = refs(matches), refs(mismatches)
    kind = 'reftest' if (M or MM) else 'checklayout'
    fz = []
    for c in fuzzy:
        s, ref = c.strip(), None
        if ':' in s:
            i = s.rindex(':')
            ref, s = locate(t, s[:i].strip())[0], s[i + 1:]
        fz.append({'ref': ref, 'content': s})
    meta.append({'test': t, 'ours': ours, 'folder': folder, 'url': t + q, 'kind': kind, 'match': M, 'mismatch': MM, 'fuzzy': fz})
    add_job(t + q, t, kind == 'checklayout')
    for r in M + MM:
        if r['path'] != 'about:blank': add_job(r['url'], r['path'], False)

os.makedirs(os.path.join(OUT, 'shots'), exist_ok=True)
json.dump(jobs, open(os.path.join(OUT, 'jobs.json'), 'w'), indent=0)
json.dump(meta, open(os.path.join(OUT, 'meta.json'), 'w'), indent=0)
print(len(meta), 'tests', dict(Counter(m['ours'] for m in meta)), dict(Counter(m['kind'] for m in meta)), len(jobs), 'pages')
