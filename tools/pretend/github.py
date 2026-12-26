#!/usr/bin/env python3
"""A pretend GitHub on this Mac. DuoLoader isn't told: the names lead here through /etc/hosts, and macOS trusts the certificate that session.sh made.
Releases are folders in $PRETEND/github/OWNER/NAME/TAG, holding files, notes.md, and a file called prerelease if it is one.
With a file called limit in $PRETEND, the API is used up, and only the pages for a browser answer."""
import datetime, hashlib, html, http.server, json, os, pathlib, ssl, sys, urllib.parse

HERE = pathlib.Path(sys.argv[1]); SITE = HERE / "github"

def stamp(file): return datetime.datetime.fromtimestamp(file.stat().st_mtime, datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")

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
            if (HERE / "limit").exists(): return self.give(403, b"{}", X_RateLimit_Reset=str(int(datetime.datetime.now().timestamp()) + 1800))
            if not repo.exists(): return self.give(404, b"{}")
            releases = []
            for tag in sorted(repo.iterdir(), key=lambda t: -t.stat().st_ctime):
                files = [f for f in tag.iterdir() if f.suffix in (".ipa", ".zip")]
                releases.append({"tag_name": tag.name, "name": tag.name.lstrip("v"), "body": (tag / "notes.md").read_text() if (tag / "notes.md").exists() else "", "draft": False, "prerelease": (tag / "prerelease").exists(), "published_at": max(map(stamp, files)),
                    "assets": [{"id": f.stat().st_ino, "name": f.name, "size": f.stat().st_size, "digest": "sha256:" + hashlib.sha256(f.read_bytes()).hexdigest(), "state": "uploaded", "updated_at": stamp(f), "browser_download_url": f"https://github.com/{parts[1]}/{parts[2]}/releases/download/{tag.name}/{f.name}"} for f in files]})
            return self.give(200, json.dumps(releases).encode(), Content_Type="application/json")
        if host == "github.com" and len(parts) == 3 and parts[2] == "releases" and (repo := SITE / parts[0] / parts[1]).exists():
            return self.give(200, "".join(f'''<section><relative-time datetime="{max(stamp(f) for f in tag.iterdir())}">today</relative-time><a href="/{parts[0]}/{parts[1]}/releases/tag/{tag.name}" class="Link">{tag.name.lstrip("v")}</a>
                {'<span class="Label">Pre-release</span>' if (tag / "prerelease").exists() else ""}<div data-test-selector="body-content" class="markdown-body"><ul>{"".join(f"<li>{html.escape(line[2:])}</li>" for line in ((tag / "notes.md").read_text() if (tag / "notes.md").exists() else "").splitlines() if line.startswith("- "))}</ul></div>
                <include-fragment src="https://github.com/{parts[0]}/{parts[1]}/releases/expanded_assets/{tag.name}"></include-fragment></section>''' for tag in sorted(repo.iterdir(), key=lambda t: -t.stat().st_ctime)).encode(), Content_Type="text/html; charset=utf-8")
        if host == "github.com" and parts[2:4] == ["releases", "expanded_assets"] and (tag := SITE / parts[0] / parts[1] / parts[4]).exists():
            return self.give(200, "".join(f'<li><a href="/{parts[0]}/{parts[1]}/releases/download/{tag.name}/{f.name}">{f.name}</a><span>sha256:{hashlib.sha256(f.read_bytes()).hexdigest()}</span><relative-time datetime="{stamp(f)}">today</relative-time></li>' for f in tag.iterdir() if f.suffix in (".ipa", ".zip")).encode(), Content_Type="text/html; charset=utf-8")
        if host == "github.com" and "download" in parts: return self.give(302, Location=f"https://release-assets.githubusercontent.com/{parts[0]}/{parts[1]}/{parts[4]}/{parts[5]}")
        if host == "release-assets.githubusercontent.com" and (file := SITE / "/".join(parts)).is_file(): return self.give(200, file.read_bytes(), Content_Type="application/octet-stream")
        self.give(404)

server = http.server.ThreadingHTTPServer(("127.0.0.1", 443), Answer)
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); context.load_cert_chain(HERE / "web.pem", HERE / "web-key.pem")
server.socket = context.wrap_socket(server.socket, server_side=True)
server.serve_forever()
