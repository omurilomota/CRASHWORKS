#!/usr/bin/env python3
"""Small local static server for a single-threaded Godot web export.

Usage: python3 tools/serve_web.py build 8000
Optional precompressed files index.wasm.br / index.wasm.gz are served when the
browser advertises brotli / gzip. No COOP/COEP headers are required.
"""
from __future__ import annotations

import os
import sys
from functools import partial
from http.server import HTTPServer, SimpleHTTPRequestHandler


class WebHandler(SimpleHTTPRequestHandler):
    extensions_map = {
        **SimpleHTTPRequestHandler.extensions_map,
        ".html": "text/html; charset=utf-8",
        ".js": "text/javascript; charset=utf-8",
        ".wasm": "application/wasm",
        ".pck": "application/octet-stream",
        ".json": "application/json",
        ".svg": "image/svg+xml",
        ".wav": "audio/wav",
    }

    def send_head(self):
        path = self.translate_path(self.path)
        if os.path.isdir(path):
            return super().send_head()
        accept = self.headers.get("Accept-Encoding", "").lower()
        for suffix, encoding in ((".br", "br"), (".gz", "gzip")):
            compressed = path + suffix
            if encoding in accept and os.path.isfile(compressed):
                return self._send_compressed(compressed, encoding, path)
        return super().send_head()

    def _send_compressed(self, compressed: str, encoding: str, original: str):
        try:
            handle = open(compressed, "rb")
        except OSError:
            self.send_error(404, "Compressed file not found")
            return None
        self.send_response(200)
        self.send_header("Content-Type", self.guess_type(original))
        self.send_header("Content-Encoding", encoding)
        self.send_header("Content-Length", str(os.fstat(handle.fileno()).st_size))
        self.send_header("Vary", "Accept-Encoding")
        self.end_headers()
        return handle


def main() -> None:
    directory = sys.argv[1] if len(sys.argv) > 1 else "build"
    port = int(sys.argv[2]) if len(sys.argv) > 2 else 8000
    handler = partial(WebHandler, directory=directory)
    server = HTTPServer(("0.0.0.0", port), handler)
    print(f"CRASHWORKS web server: http://localhost:{port}/ (directory={directory})")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()


if __name__ == "__main__":
    main()
