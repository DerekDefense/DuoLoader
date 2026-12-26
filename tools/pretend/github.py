#!/usr/bin/env python3
"""A pretend GitHub on this Mac. DuoLoader isn't told: the names lead here through /etc/hosts, and macOS trusts the certificate that session.sh made.
Releases are folders in $PRETEND/github/OWNER/NAME/TAG, holding files, notes.md, and a file called prerelease if it is one."""
import datetime, hashlib, http.server, json, os, pathlib, ssl, sys, urllib.parse

HERE = pathlib.Path(sys.argv[1]); SITE = HERE / "github"

class Answer(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(self, *_): pass
    def give(self, code, body=b"", **headers):
        self.send_response(code)
        for name, value in headers.items(): self.send_header(name.replace("_", "-"), value)
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        host, parts = self.headers["Host"], [urllib.parse.unquote(p) for p in self.path.split("?")[0].strip("/").split("/")]
        with open(HERE / "log", "a") as log: log.write(f"GitHub: {host}{self.path}\n")
        if host == "api.github.com" and parts[0] == "repos":
            repo = SITE / parts[1] / parts[2]
            if not repo.exists(): return self.give(404, b"{}")
            stamp = lambda f: datetime.datetime.fromtimestamp(f.stat().st_mtime, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
            releases = []
            for tag in sorted(repo.iterdir(), key=lambda t: -t.stat().st_ctime):
                files = [f for f in tag.iterdir() if f.suffix in (".ipa", ".zip")]
                releases.append({"tag_name": tag.name, "name": tag.name.lstrip("v"), "body": (tag / "notes.md").read_text() if (tag / "notes.md").exists() else "", "draft": False, "prerelease": (tag / "prerelease").exists(), "published_at": max(map(stamp, files)),
                    "assets": [{"id": f.stat().st_ino, "name": f.name, "size": f.stat().st_size, "digest": "sha256:" + hashlib.sha256(f.read_bytes()).hexdigest(), "state": "uploaded", "updated_at": stamp(f), "browser_download_url": f"https://github.com/{parts[1]}/{parts[2]}/releases/download/{tag.name}/{f.name}"} for f in files]})
            return self.give(200, json.dumps(releases).encode(), Content_Type="application/json")
        if host == "github.com" and "download" in parts: return self.give(302, Location=f"https://release-assets.githubusercontent.com/{parts[0]}/{parts[1]}/{parts[4]}/{parts[5]}")
        if host == "release-assets.githubusercontent.com" and (file := SITE / "/".join(parts)).is_file(): return self.give(200, file.read_bytes(), Content_Type="application/octet-stream")
        self.give(404)

server = http.server.ThreadingHTTPServer(("127.0.0.1", 443), Answer)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); context.load_cert_chain(HERE / "web.pem", HERE / "web-key.pem")
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
