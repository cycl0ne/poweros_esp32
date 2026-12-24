#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""web-platform-tests' checkout over HTTP on 127.0.0.1, for shoot.mjs.

    serve.py [--wpt DIR] PORT

Every file with a type of its own: .xht and .xhtml as
application/xhtml+xml, so that Chrome draws them as XHTML, and nothing as
application/octet-stream or anything else a browser saves rather than
shows - a file of a kind not listed is text/plain. Nothing is cached, and
only GET and HEAD are answered (SimpleHTTPRequestHandler's own). Stop it
by its PID.
"""
import argparse, http.server, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..', '..'))
TYPES = {
    '.html': 'text/html', '.htm': 'text/html', '.xht': 'application/xhtml+xml', '.xhtml': 'application/xhtml+xml',
    '.xml': 'application/xml', '.svg': 'image/svg+xml', '.css': 'text/css', '.js': 'text/javascript', '.mjs': 'text/javascript',
    '.json': 'application/json', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.gif': 'image/gif',
    '.webp': 'image/webp', '.avif': 'image/avif', '.bmp': 'image/bmp', '.ico': 'image/x-icon', '.ttf': 'font/ttf',
    '.otf': 'font/otf', '.ttc': 'font/collection', '.woff': 'font/woff', '.woff2': 'font/woff2', '.vtt': 'text/vtt',
    '.webm': 'video/webm', '.mp4': 'video/mp4', '.ogv': 'video/ogg', '.ogg': 'audio/ogg', '.oga': 'audio/ogg',
    '.wav': 'audio/wav', '.mp3': 'audio/mpeg', '.txt': 'text/plain', '.mathml': 'application/mathml+xml',
    '.wasm': 'application/wasm',
}

ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
ap.add_argument('--wpt', default=os.path.join(REPO, 'toolchain', 'wpt'))
ap.add_argument('port', type=int)
args = ap.parse_args()
WPT = os.path.abspath(args.wpt)


class Handler(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k):
        super().__init__(*a, directory=WPT, **k)

    def guess_type(self, path):
        return TYPES.get(os.path.splitext(path)[1].lower(), 'text/plain')

    def end_headers(self):
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()

    def log_message(self, fmt, *a):
        if len(a) > 1 and str(a[1]) not in ('200', '304'): sys.stderr.write('%s\n' % (fmt % a))


http.server.ThreadingHTTPServer.daemon_threads = True
http.server.ThreadingHTTPServer(('127.0.0.1', args.port), Handler).serve_forever()
