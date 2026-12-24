# Chrome's verdicts of the reftests

`tools/htmlcompare/wpt-chrome-fail.txt` lists the tests `zig build
wpt-reftests` runs that Chrome itself fails; the summary leaves them out of
"X of Y reftests Chrome passes pass". These scripts make that list again:
each test's verdict from web-platform-tests' own Chrome run on wpt.fyi, and
for a test wpt.fyi does not have, from Chrome on this machine, judged the way
htmlcompare judges ours.

They need Node 24 (its built-in WebSocket and zlib) and Python 3 (the
standard library only), and Chrome at `/usr/bin/google-chrome-stable`
(`--chrome` names another one). Chrome runs headless with a profile of its
own (`--profile`, never your own). **It never downloads anything:**
`shoot.mjs` denies every download over CDP before it opens a page, points the
profile's download folder into the profile, and stops if a download starts
anyway (`PROFILE/downloads.log`). `serve.py` serves `.xht` as XHTML and never
sends `application/octet-stream`. Check that `~/Downloads` is untouched
afterwards.

```sh
S=/tmp/chrome-verdicts                # any scratch directory
cd tools/htmlcompare/chrome
# 1. The reports of a wpt-reftests run: one file per folder.
(cd ../../.. && ./zig build wpt-reftests)
R=$(dirname "$(ls -t ../../../.zig-cache/o/*/css-css-display.txt | head -1)")
# 2. The pages to draw (all tests, or --only LIST for some).
python3 -I jobs.py "$R" "$S/run"
# 3. Chrome draws them, served from the checkout on a port of its own.
python3 -I serve.py 8151 & echo $! > "$S/serve.pid"
node shoot.mjs --jobs "$S/run/jobs.json" --results "$S/run/results.jsonl" \
    --profile "$S/profile" --base http://127.0.0.1:8151/
kill "$(cat "$S/serve.pid")"
# 4. Judged as htmlcompare judges ours.
node compare.mjs "$S/run" "$S/run/results.jsonl" "$S/run/local.tsv"
# 5. Merged with wpt.fyi's run of the same Chrome, and the list written.
python3 -I verdicts.py --run "$S/run" --local "$S/run/local.tsv" \
    --fyi-run 6217594651279360 --list ../wpt-chrome-fail.txt --write
```

| file | what it does |
|---|---|
| `jobs.py` | reads the reports, finds each test's references, `<meta name=fuzzy>` and variant as htmlcompare does; writes `meta.json` and `jobs.json` |
| `serve.py` | serves `toolchain/wpt` (or `--wpt DIR`) on 127.0.0.1 |
| `shoot.mjs` | draws each page at 800x600, scale 1, after load, `document.fonts.ready`, `reftest-wait` and two frames; keeps testharness results for check-layout tests; can resume an interrupted run |
| `compare.mjs` | gives a verdict for each test from the PNGs: a match with one reference, a mismatch with every mismatch reference, within the fuzzy range; check-layout tests by their subtests |
| `verdicts.py` | uses wpt.fyi's verdict where wpt.fyi has the test and this machine's otherwise; writes `final.tsv` and `disagree.tsv` and with `--write` updates the list (sorted by byte, `#` lines kept) |

`--fyi-run ID` downloads the run's summary once from wpt.fyi
(`https://wpt.fyi/api/runs/ID` names it) and keeps it in the run directory;
`--fyi FILE` takes one you already have. Run 6217594651279360 is Chrome
159.0.8154.59 on Linux at wpt 50ef8bc2. Find another one with
`https://wpt.fyi/api/runs?product=chrome&label=master&label=stable`.

About 45 pages a second with 4 tabs (`--par`): the 958 tests fetched in
round 34 were 1,632 pages. Chrome is restarted every 300 pages
(`--chunk`).
Where wpt.fyi and this machine disagree it is mostly hyphenation (a headless
profile has no dictionaries) and fonts only the wpt.fyi bots have, which is
why wpt.fyi's verdict comes first.
