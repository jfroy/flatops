"""Compare Kubernetes OIDC discovery and public signing keys with Git pins."""

import hashlib
import json
import os
import ssl
from concurrent.futures import ThreadPoolExecutor
from contextlib import closing
from http.client import HTTPException, HTTPSConnection
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ACCOUNT = Path("/var/run/secrets/kubernetes.io/serviceaccount")
SERVERS = os.environ["API_SERVERS"].split()
ISSUER = os.environ["EXPECTED_ISSUER"]
PINS = sorted(os.environ["EXPECTED_JWK_SHA256"].split())
if not (SERVERS and ISSUER and PINS):
    raise ValueError("Missing API servers, issuer or signing key pins")


def fingerprint(key):
    canonical = json.dumps(key, sort_keys=True, separators=(",", ":"))
    return hashlib.sha256(canonical.encode()).hexdigest()


def fetch(connection, path):
    token = (ACCOUNT / "token").read_text().strip()
    connection.request("GET", path, headers={"Authorization": f"Bearer {token}"})
    response = connection.getresponse()
    if response.status != 200:
        raise HTTPException(f"{path} returned HTTP {response.status}")
    return json.load(response)


def probe(server):
    try:
        context = ssl.create_default_context(cafile=ACCOUNT / "ca.crt")
        with closing(HTTPSConnection(server, 6443, timeout=3, context=context)) as connection:
            issuer = fetch(connection, "/.well-known/openid-configuration")["issuer"]
            keys = fetch(connection, "/openid/v1/jwks")["keys"]
        matches = issuer == ISSUER and sorted(map(fingerprint, keys)) == PINS
    except (OSError, HTTPException, ValueError, KeyError, TypeError) as error:
        print(f"{server}: {error}")
        return f'kantai_jwks_probe_success{{apiserver="{server}"}} 0\n'
    return (
        f'kantai_jwks_probe_success{{apiserver="{server}"}} 1\n'
        f'kantai_jwks_matches{{apiserver="{server}"}} {int(matches)}\n'
    )


class Metrics(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path != "/metrics":
            self.send_error(404)
            return
        with ThreadPoolExecutor(max_workers=len(SERVERS)) as pool:
            body = "".join(pool.map(probe, SERVERS)).encode()
        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    HTTPServer(("0.0.0.0", 8080), Metrics).serve_forever()
