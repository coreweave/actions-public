"""Local GitHub OIDC fixture. Never request a runner identity."""

from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
from sys import argv
from urllib.parse import parse_qs, urlsplit


class Issuer(BaseHTTPRequestHandler):
    def do_GET(self):
        audience = parse_qs(urlsplit(self.path).query).get('audience')
        if self.headers.get('Authorization') != 'Bearer fixture':
            self.send_error(403)
            return
        if audience == ['https://coreweave.com/iam']:
            body = b'{"value":"fixture-iam"}'
        elif audience is None:
            body = b'{"value":"fixture-default"}'
        else:
            self.send_error(400)
            return
        self.send_response(200)
        self.send_header('Content-Type', 'application/json')
        self.end_headers()
        self.wfile.write(body)


with HTTPServer(('127.0.0.1', 0), Issuer) as server:
    Path(argv[1]).write_text(f'http://127.0.0.1:{server.server_port}/token?fixture=1')
    server.serve_forever()
