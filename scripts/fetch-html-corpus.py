#!/usr/bin/env python3
# SPDX-License-Identifier: MPL-2.0
"""Fetch the corpus of real pages the page layout is measured against
(docs/html-css-plan.md section 6) into toolchain/html-corpus, never
committed, and have Chrome lay each one out.

Each page lands in a directory of its own, `page.html`, with what it
names beside it in `files/`: its style sheets - their @font-face rules
taken out, a page's own fonts being row 11's - and its pictures, every
address made the file's. Its scripts and its <noscript> are taken out,
and with them what only a script or the network would use: a <link>
that is not a style sheet, <source>, `srcset`, `loading`, <base>, a
refresh. What was fetched from where, and when, is in `address`.

Then google-chrome-stable lays out a copy of each page headless, 1280
by 1000 pixels - a box in it that scrolls with its scroll bars, 15
pixels as html.library draws them, the viewport with none -, without
the network and with no fonts but the disk's
Liberation families - its generic families and their stand-ins, Arial,
Times and Courier, too, and Sans for `system-ui` and a family it does
not know (`fonts.conf`) - and the fallbacks font.prefs names, Noto Sans
Devanagari, Arabic, CJK and Color Emoji (toolchain/fonts/noto), in which
a character the Liberation families lack is drawn and whose lines a
line of `line-height: normal` counts, their outlines not hinted and
neither kerned nor joined in ligatures, as htmlcompare measures text. A
script added at the copy's end writes every element's box into it, as
`getBoundingClientRect` has it, and `--dump-dom` hands them out:
`boxes.txt`: the viewport's width and height - the window's, less what
headless Chrome keeps of it -, then a line an element in document order:
its number, name, `display`, `float`, and x, y, width and height in
pixels. Chrome's
picture of the page's top is `chrome.png`. htmlcompare --corpus holds
the engine's boxes against them (`zig build html-corpus`).

    python3 -I scripts/fetch-html-corpus.py           fetch, then lay out
    python3 -I scripts/fetch-html-corpus.py --boxes   lay out again only
"""

import html
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request

PAGES = [
    ("wikipedia-riscv", "https://en.wikipedia.org/wiki/RISC-V"),
    ("wikipedia-amiga", "https://en.wikipedia.org/wiki/Amiga"),
    ("zig-reference", "https://ziglang.org/documentation/0.16.0/"),
    ("github-readme", "https://github.com/torvalds/linux"),
    ("hacker-news", "https://news.ycombinator.com/"),
    ("npr-text", "https://text.npr.org/"),
    ("cnn-lite", "https://lite.cnn.com/"),
]

WIDTH, HEIGHT = 1280, 1000
MOST_BYTES = 16 << 20
MOST_PICTURES = 120
AGENT = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36"

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CORPUS = os.path.join(ROOT, "toolchain", "html-corpus")
LIBERATION = os.path.join(ROOT, "toolchain", "fonts", "liberation-fonts-ttf-2.1.5")
NOTO = os.path.join(ROOT, "toolchain", "fonts", "noto")


def get(url):
    request = urllib.request.Request(url, headers={"User-Agent": AGENT, "Accept-Language": "en"})
    with urllib.request.urlopen(request, timeout=60) as answer:
        data = answer.read(MOST_BYTES + 1)
        if len(data) > MOST_BYTES:
            raise ValueError("too large")
        return data, answer.headers.get_content_type()


ATTRIBUTE = re.compile(rb"""([^\s=/>]+)(?:\s*=\s*("[^"]*"|'[^']*'|[^\s>]+))?""")


def attributes(tag):
    """A start tag's attributes, in order, their values unquoted."""
    inner = re.match(rb"<[A-Za-z0-9]+(.*?)/?>\Z", tag, re.S).group(1)
    found = []
    for name, value in ATTRIBUTE.findall(inner):
        if value[:1] in (b'"', b"'"):
            value = value[1:-1]
        found.append((name.lower(), value))
    return found


def tag_of(name, attrs):
    parts = [b"<" + name]
    for key, value in attrs:
        parts.append(key + b'="' + value.replace(b'"', b"&quot;") + b'"')
    return b" ".join(parts) + b">"


def address_of(value, base):
    text = html.unescape(value.decode("utf-8", "replace")).strip()
    if not text or text.startswith(("data:", "javascript:", "#")):
        return None
    return urllib.parse.urljoin(base, text)


EXTENSIONS = {"text/css": ".css", "image/png": ".png", "image/jpeg": ".jpg", "image/gif": ".gif",
              "image/webp": ".webp", "image/svg+xml": ".svg"}


def strip_font_faces(css):
    return re.sub(rb"@font-face\s*\{[^}]*\}", b"", css, flags=re.I)


def fetch_page(name, url):
    where = os.path.join(CORPUS, name)
    shutil.rmtree(where, ignore_errors=True)
    os.makedirs(os.path.join(where, "files"))
    page, _ = get(url)
    fetched = [url]
    count = [0]

    def keep(address, kind):
        try:
            data, content_type = get(address)
        except Exception as e:
            print(f"  {address}: {e}")
            return None
        fetched.append(address)
        count[0] += 1
        extension = EXTENSIONS.get(content_type) or os.path.splitext(urllib.parse.urlparse(address).path)[1][:6] or ".bin"
        local = f"files/{count[0]:03d}{extension}"
        if kind == "sheet":
            data = strip_font_faces(data)
        with open(os.path.join(where, local), "wb") as out:
            out.write(data)
        return local.encode()

    # What only a script or the network would use.
    page = re.sub(rb"<script\b[^>]*>.*?</script\s*>", b"", page, flags=re.S | re.I)
    page = re.sub(rb"<noscript\b[^>]*>.*?</noscript\s*>", b"", page, flags=re.S | re.I)
    page = re.sub(rb"<style\b([^>]*)>(.*?)</style\s*>",
                  lambda m: b"<style" + m.group(1) + b">" + strip_font_faces(m.group(2)) + b"</style>",
                  page, flags=re.S | re.I)
    pictures = [0]

    def rewrite(match):
        tag = match.group(0)
        name_ = match.group(1).lower()
        attrs = attributes(tag)
        if name_ in (b"source", b"base"):
            return b""
        if name_ == b"meta":
            if any(k == b"http-equiv" and v.lower() == b"refresh" for k, v in attrs):
                return b""
            return tag
        if name_ == b"link":
            rel = dict(attrs).get(b"rel", b"").lower().split()
            if b"stylesheet" not in rel or b"alternate" in rel:
                return b""
            href = address_of(dict(attrs).get(b"href", b""), url)
            local = keep(href, "sheet") if href else None
            if local is None:
                return b""
            kept = [(k, local if k == b"href" else v) for k, v in attrs if k not in (b"integrity", b"crossorigin")]
            return tag_of(b"link", kept)
        # <img>
        kept = [(k, v) for k, v in attrs if k not in (b"srcset", b"sizes", b"loading", b"decoding", b"fetchpriority")]
        src = address_of(dict(attrs).get(b"src", b""), url)
        if src and pictures[0] < MOST_PICTURES:
            pictures[0] += 1
            local = keep(src, "picture")
            if local is not None:
                kept = [(k, local if k == b"src" else v) for k, v in kept]
        return tag_of(b"img", kept)

    page = re.sub(rb"<(link|img|source|base|meta)\b[^>]*>", rewrite, page, flags=re.I)
    with open(os.path.join(where, "page.html"), "wb") as out:
        out.write(page)
    with open(os.path.join(where, "address"), "w") as out:
        out.write(f"{url}\nfetched {time.strftime('%Y-%m-%d %H:%M:%S')}\n")
        for address in fetched[1:]:
            out.write(f"  {address}\n")
    print(f"{name}: {len(page)} bytes, {count[0]} files")


FONTS_CONF = """<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <dir>{liberation}</dir>
  <dir>{noto}</dir>
  <cachedir>{cache}</cachedir>
  <match target="pattern">
    <edit name="family" mode="append_last"><string>Liberation Sans</string></edit>
  </match>
  <match target="font">
    <edit name="hinting" mode="assign"><bool>false</bool></edit>
    <edit name="antialias" mode="assign"><bool>true</bool></edit>
    <edit name="rgba" mode="assign"><const>none</const></edit>
  </match>
{aliases}
</fontconfig>
"""

STAND_INS = {
    "Liberation Serif": ["serif", "Times", "Times New Roman", "Tinos"],
    "Liberation Sans": ["sans-serif", "Arial", "Helvetica", "Helvetica Neue", "Arimo", "cursive", "fantasy", "system-ui"],
    "Liberation Mono": ["monospace", "Monospace", "Courier", "Courier New", "Cousine"],
}

# Text as htmlcompare measures it - each glyph's advance, no kerning, no
# ligatures - and every element's box in document order, written into
# the page once it is laid out. The two are the page's last elements
# and are left out.
INJECTED = b"""
<style data-corpus>*{font-kerning:none!important;font-variant-ligatures:none!important;font-feature-settings:normal!important}:root{scrollbar-width:none!important}</style>
<script data-corpus>
addEventListener('load', function () {
  var all = document.getElementsByTagName('*'), out = ['# ' + innerWidth + ' ' + innerHeight];
  for (var i = 0; i < all.length; i++) {
    var e = all[i];
    if (e.hasAttribute('data-corpus')) continue;
    var r = e.getBoundingClientRect(), s = getComputedStyle(e);
    out.push([i, e.localName, s.display, s.cssFloat, r.left + scrollX, r.top + scrollY, r.width, r.height].join(' '));
  }
  var p = document.createElement('pre');
  p.setAttribute('data-corpus', '');
  p.textContent = out.join('\\n');
  document.body.appendChild(p);
});
</script>
"""


def chrome():
    for name in ("google-chrome-stable", "google-chrome", "chromium"):
        found = shutil.which(name)
        if found:
            return found
    return None


def lay_out(name, browser, conf):
    where = os.path.join(CORPUS, name)
    with open(os.path.join(where, "page.html"), "rb") as f:
        page = f.read()
    copy = os.path.join(where, "chrome.html")
    with open(copy, "wb") as out:
        out.write(page + INJECTED)
    env = dict(os.environ, FONTCONFIG_FILE=conf)
    with tempfile.TemporaryDirectory() as profile:
        common = [browser, "--headless", "--disable-gpu", "--no-first-run",
                  f"--user-data-dir={profile}", "--host-resolver-rules=MAP * ~NOTFOUND",
                  f"--window-size={WIDTH},{HEIGHT}", "--virtual-time-budget=10000"]
        dom = subprocess.run(common + ["--dump-dom", "file://" + copy], env=env,
                             capture_output=True, timeout=180).stdout
        subprocess.run(common + [f"--screenshot={os.path.join(where, 'chrome.png')}", "file://" + copy],
                       env=env, capture_output=True, timeout=180)
    found = re.search(rb"<pre data-corpus=\"\">(.*?)</pre>", dom, re.S)
    if not found:
        print(f"{name}: Chrome wrote no boxes")
        return
    boxes = html.unescape(found.group(1).decode("utf-8", "replace"))
    with open(os.path.join(where, "boxes.txt"), "w") as out:
        out.write(f"{boxes}\n")
    print(f"{name}: {boxes.count(chr(10))} elements, a viewport of {boxes.splitlines()[0][2:]}")


def main():
    boxes_only = "--boxes" in sys.argv[1:]
    os.makedirs(CORPUS, exist_ok=True)
    if not boxes_only:
        for name, url in PAGES:
            try:
                fetch_page(name, url)
            except Exception as e:
                print(f"{name}: {url}: {e}")
    browser = chrome()
    if browser is None:
        print("no google-chrome-stable: the pages are not laid out")
        return
    conf = os.path.join(CORPUS, "fonts.conf")
    aliases = "\n".join(
        f"  <alias binding=\"same\"><family>{alias}</family><prefer><family>{family}</family></prefer></alias>"
        for family, names in STAND_INS.items() for alias in names)
    with open(conf, "w") as out:
        out.write(FONTS_CONF.format(liberation=LIBERATION, noto=NOTO, cache=os.path.join(CORPUS, ".fontcache"), aliases=aliases))
    for name, _ in PAGES:
        if os.path.exists(os.path.join(CORPUS, name, "page.html")):
            lay_out(name, browser, conf)


if __name__ == "__main__":
    main()
