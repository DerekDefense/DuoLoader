"""For mitmdump: writes down every request exactly as the app sent it, then what came back."""
import json, os, pathlib
W = pathlib.Path(os.environ["W"]); token = os.environ.get("GH_TOKEN")

class Hear:
    def request(self, flow):
        flow.metadata["sent"] = {"port": flow.client_conn.peername[1], "method": flow.request.method, "url": flow.request.pretty_url,
            "headers": [[k, v if k.lower() != "authorization" else "(hidden)"] for k, v in flow.request.headers.items()], "body": len(flow.request.raw_content or b""),
            "bait": (W / "mark").read_text().strip().encode() in (flow.request.raw_content or b"") + str(flow.request.headers).encode() + flow.request.url.encode()}
        # GitHub Macs share addresses, so GitHub's limit for strangers is often used up. This is added after writing down what the app sent.
        if token and flow.request.pretty_host == "api.github.com" and "authorization" not in flow.request.headers: flow.request.headers["authorization"] = f"Bearer {token}"
    def response(self, flow):
        r = flow.response
        with open(W / "heard.jsonl", "a") as out: out.write(json.dumps(flow.metadata["sent"] | {"code": r.status_code, "got": len(r.raw_content or b""), "type": r.headers.get("content-type", ""), "to": r.headers.get("location", "").split("?")[0]}) + "\n")

addons = [Hear()]
