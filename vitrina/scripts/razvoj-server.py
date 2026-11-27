#!/usr/bin/env python3
"""Lokalni server za razvoj: kao http.server, ali nepostojeće adrese (npr. /oglas/5) vraća na index.html,
isto kao .htaccess na hostingu.  Pokretanje: python3 scripts/razvoj-server.py [port]"""
import http.server, os, sys

KOREN = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")

class Rukovalac(http.server.SimpleHTTPRequestHandler):
    def __init__(self, *a, **k): super().__init__(*a, directory=KOREN, **k)
    def send_head(self):
        putanja = self.translate_path(self.path)
        if not os.path.exists(putanja): self.path = "/index.html"
        return super().send_head()

port = int(sys.argv[1]) if len(sys.argv) > 1 else 8110
http.server.ThreadingHTTPServer(("127.0.0.1", port), Rukovalac).serve_forever()
