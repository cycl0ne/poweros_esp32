#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Chrome's verdicts merged: wpt.fyi's run first, this machine's where it has none.

    verdicts.py --run RUN --local LOCAL.tsv (--fyi FILE | --fyi-run ID)
                [--out FINAL.tsv] [--list wpt-chrome-fail.txt [--write]]

--fyi is a wpt.fyi run's summary (`summary_v2.json`, gzipped or not: each
test's path to `{"s": status, "c": [subtests passed, subtests]}`);
--fyi-run ID fetches it - https://wpt.fyi/api/runs/ID names it
(`results_url`), and the run's id is on wpt.fyi's page of the run, e.g.
https://wpt.fyi/api/runs?label=master&label=stable&product=chrome - and
keeps a copy beside RUN (RUN/fyi-ID.json.gz). A reftest passes there when
its status is P(ASS); a check-layout test when the harness is O(K) and
every subtest passed. A test wpt.fyi does not have takes LOCAL's verdict
(compare.mjs). FINAL.tsv (RUN/final.tsv by default), a line a test:
test, ours, chrome, source (wpt.fyi/local), local, fyi (- for none),
folder, kind; and RUN/disagree.tsv the tests the two judge apart.

With --list, the tests of RUN Chrome fails are held against the list
(tools/htmlcompare/wpt-chrome-fail.txt: `#` lines, then a test a line,
sorted by byte): those it lacks and those it has that Chrome passes are
named, and with --write the list is written again so - its other tests
and its `#` lines kept.
"""
import argparse, gzip, json, os, sys, urllib.request
from collections import Counter

ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
ap.add_argument('--run', required=True)
ap.add_argument('--local', required=True)
ap.add_argument('--fyi')
ap.add_argument('--fyi-run')
ap.add_argument('--out')
ap.add_argument('--list')
ap.add_argument('--write', action='store_true')
args = ap.parse_args()


def read_summary(file):
    data = open(file, 'rb').read()
    if data[:2] == b'\x1f\x8b': data = gzip.decompress(data)
    return json.loads(data)


if args.fyi:
    fyi = read_summary(args.fyi)
elif args.fyi_run:
    keep = os.path.join(args.run, 'fyi-%s.json.gz' % args.fyi_run)
    if not os.path.exists(keep):
        agent = {'User-Agent': 'htmlcompare-chrome-verdicts'}
        with urllib.request.urlopen(urllib.request.Request('https://wpt.fyi/api/runs/%s' % args.fyi_run, headers=agent)) as r:
            about = json.load(r)
        print('wpt.fyi run %s: %s %s on %s, wpt %s' % (args.fyi_run, about['browser_name'], about['browser_version'], about['os_name'], about['revision']), file=sys.stderr)
        with urllib.request.urlopen(urllib.request.Request(about['results_url'], headers=agent)) as r:
            open(keep, 'wb').write(r.read())
    fyi = read_summary(keep)
else:
    sys.exit('verdicts.py: --fyi FILE or --fyi-run ID')

meta = {m['test']: m for m in json.load(open(os.path.join(args.run, 'meta.json')))}
rows, disagree = [], []
for line in open(args.local):
    r = line.rstrip('\n').split('\t')
    if len(r) < 5: continue
    test = r[0]
    m = meta[test]
    v = fyi.get('/' + m['url']) or fyi.get('/' + test)
    local = 'pass' if r[2] == 'pass' else 'fail'
    if v is None: there = '-'
    elif m['kind'] == 'checklayout': there = 'pass' if v['c'][1] > 0 and v['c'][0] == v['c'][1] and v['s'] in ('O', 'OK') else 'fail'
    else: there = 'pass' if v['s'] in ('P', 'PASS') else 'fail'
    chrome = there if there != '-' else local
    ours = 'pass' if r[1] == 'pass' else 'fail'
    rows.append([test, ours, chrome, 'wpt.fyi' if there != '-' else 'local', local, there, r[3], r[4]])
    if there != '-' and there != local: disagree.append([test, local, there, r[3], r[6] if len(r) > 6 else ''])

out = args.out or os.path.join(args.run, 'final.tsv')
open(out, 'w').write(''.join('\t'.join(x) + '\n' for x in rows))
open(os.path.join(args.run, 'disagree.tsv'), 'w').write(''.join('\t'.join(x) + '\n' for x in disagree))
both = sum(1 for x in rows if x[5] != '-')
c = Counter((x[1], x[2]) for x in rows)
passes = sum(v for (o, ch), v in c.items() if ch == 'pass')
print('%d tests: Chrome passes %d, fails %d; wpt.fyi has %d, agrees with this machine on %d (%.1f %%)' % (
    len(rows), passes, len(rows) - passes, both, both - len(disagree), 100 * (both - len(disagree)) / both if both else 0))
print('we pass %d of Chrome\'s passes (%.1f %%), %d it fails' % (c[('pass', 'pass')], 100 * c[('pass', 'pass')] / passes if passes else 0, c[('pass', 'fail')]))

if args.list:
    text = open(args.list).read().split('\n')
    header = [l for l in text if l.startswith('#')]
    listed = set(l.strip() for l in text if l.strip() and not l.startswith('#'))
    fails = set(x[0] for x in rows if x[2] == 'fail')
    passes_ = set(x[0] for x in rows if x[2] == 'pass')
    added, dropped = sorted(fails - listed), sorted(listed & passes_)
    print('%s: %d to add, %d Chrome passes to take out' % (args.list, len(added), len(dropped)))
    for t in added[:20]: print('  + ' + t)
    for t in dropped[:20]: print('  - ' + t)
    if args.write:
        new = sorted((listed - passes_) | fails, key=lambda s: s.encode())
        open(args.list, 'w').write('\n'.join(header + new) + '\n')
        print('%s: %d tests' % (args.list, len(new)))
