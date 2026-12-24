"""A stand-in for the services Vastra talks to, on this machine: the Anthropic Messages API (plain and streamed),
an image search page shaped like Bing's, the pictures it links to, and Open-Meteo's geocoding and forecast.

python3 tests/mock_api.py <port>

The last part of the key picks the behaviour ("sk-ant-test-0000-<scenario>"):
  ok           a normal answer for the task in the request (venue, looks, mirror report, catalogue, follow-up)
  keyheader    refuses the Authorization header (401) and accepts x-api-key
  bad          refuses the key either way
  nofallback   400 while the request has "fallbacks" or the fallback beta header
  notitles     400 while the request asks for thinking titles
  nosummaries  400 while the request asks to see any of the thinking
  noformat     400 while the request has both a JSON schema and web search; then prose around the JSON
  nosearch     400 while the request has any web search tool
  pause        first a paused turn (search in progress), then the answer when the turn is handed back
  refuse       stop_reason "refusal"
  busy         529 once, then a normal answer
  streamerror  a stream that fails with an overloaded error once, then a normal one
  search       an answer after search blocks, split over two text blocks
  restart      a start of the JSON that was given up, then the whole answer in a block of its own
  misfit       stop_reason "schema_enforcement_failed" with half an answer, every other time
  misfits      the same every time
  cutoff       stop_reason "max_tokens" with half an answer
  echo         an answer that describes the request that was sent
  slow         a normal answer after 3 seconds
"""
import base64
import json
import re
import socketserver
import sys
import time
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

FALLBACK_BETA = "server-side-fallback-2026-07-01"
TITLES_BETA = "thinking-display-titles-2026-12-01"
SEEN = {}
IST = timezone(timedelta(hours=5, minutes=30))

VENUE = {
    "found": True, "name": "The Copper Hop", "branch": "Indiranagar", "city": "Bengaluru",
    "address": "12th Main, Indiranagar", "kind": "Brewpub", "ambience": "Brick, copper tanks and warm bulbs.",
    "lighting": "low and warm", "interiorColors": ["brick", "copper"], "seating": "bar stools and sofas",
    "crowd": "young professionals", "dressCode": "smart casual", "music": "indie rock", "setting": "indoors with a terrace",
    "hours": "12 PM to 1 AM", "openAtTime": "Yes", "hoursNote": "", "notes": ["Book the terrace.", " "],
    "imageQuery": "The Copper Hop Indiranagar interior", "otherBranches": [],
    "sources": [{"title": "Listing", "url": "https://example.com/copper-hop"}, {"title": "Bad", "url": "ftp://x"}],
}


def codes_in(texts):
    """Wardrobe codes in the catalogue lines of a request ("  U3: ...")."""
    found = []
    for t in texts:
        for m in re.finditer(r"^\s*([ULFA]\d+): ", t, re.M):
            if m.group(1) not in found:
                found.append(m.group(1))
    return found


def ask_answer(codes, labels, follow_up=False):
    def first(prefix):
        return next((c for c in codes if c.startswith(prefix)), None)
    items = []
    for prefix, role, how in (("U", "shirt", "tucked, sleeves rolled twice"), ("L", "trousers", "no break at the hem"),
                              ("F", "shoes", "no-show socks"), ("A", "watch", "left wrist")):
        c = first(prefix)
        if c:
            items.append({"code": c, "role": role, "how": how})
    look = {"title": "Warm navy, easy terrace" if not follow_up else "Off duty", "vibe": "Relaxed and sharp",
            "items": items + [{"code": "Z9", "role": "ghost", "how": "not in the wardrobe"}],
            "why": "Navy suits the warm light.", "colorStory": "Navy and stone.", "styling": ["Tuck it in.", ""],
            "grooming": "Trim the beard line.", "fitCheck": "Shoulders on the shoulder bone."}
    return {
        "read": ("It's warm and dim in there, so earthy colours glow." if not follow_up
                 else "Easy: swap to the polo and keep the rest."),
        "photosUsed": ([labels[0], "[V9]"] if labels else []) if not follow_up else [],
        "dressCode": "Smart casual, one notch up" if not follow_up else "",
        "palette": [{"name": "navy", "hex": "#1F2A44"}, {"name": "stone", "hex": "nothex"}] if not follow_up else [],
        "looks": [look] if items else [],
        "avoid": ["Black head to toe: it disappears in amber light."] if not follow_up else [],
        "buy": [{"item": "An olive overshirt", "why": "A layer between shirt and blazer."}] if not follow_up else [],
        "activityNote": "",
    }


def mirror_answer(codes):
    swap_code = next((c for c in codes if c.startswith("U")), "")
    return {
        "outfit": "A navy shirt and stone chinos.", "lightRead": "Warm bulb overhead.",
        "me": {"skinTone": "medium, wheatish", "undertone": "warm", "skinHex": "b98a68", "contrast": "medium",
               "bodyType": "rectangle", "build": "lean", "faceShape": "oval", "facialFullness": "balanced",
               "hair": "short, dark", "heightRead": "about 178 cm"},
        "working": ["The navy suits you.", ""],
        "tweaks": [{"title": "Roll the sleeves twice", "detail": "Shows the watch.", "area": "fit", "impact": "high", "when": "now"},
                   {"title": "", "detail": "empty title is dropped", "area": "fit", "impact": "low", "when": "now"}],
        "swaps": [{"replace": "the tee", "code": swap_code, "with": "the shirt", "why": "Sharper."},
                  {"replace": "the belt", "code": "Q7", "with": "a brown belt", "why": "Ties in the shoes."}],
        "bestColors": [{"name": "navy", "hex": "#1F2A44"}, {"name": "olive", "hex": ""}],
        "avoidColors": [{"name": "pastel yellow", "hex": "#F2E6A0"}],
        "grooming": ["Trim the beard line."], "finishingTouch": "The watch.", "photoNote": "",
        "headline": "Easy, warm and nearly there", "score": 8.25, "summary": "Two small fixes.",
    }


def tag_answer(n):
    return {"items": [{"index": i + 1, "name": "light blue oxford shirt", "kind": "button-down shirt",
                       "colors": [{"name": "light blue", "hex": "#AECBE8"}, {"name": "navy", "hex": "wrong"}],
                       "pattern": "solid", "fabric": "cotton oxford", "fit": "slim", "formality": 9, "warmth": 1,
                       "season": "all year", "notes": "button-down collar"} for i in range(n)]}


def usage(searches=0):
    return {"input_tokens": 1000, "output_tokens": 500, "cache_read_input_tokens": 200,
            "cache_creation_input_tokens": 0, "server_tool_use": {"web_search_requests": searches}}


def message(blocks, model, stop="end_turn", searches=0, extra=None):
    body = {"id": "msg_mock", "type": "message", "role": "assistant", "model": model,
            "content": blocks, "stop_reason": stop, "usage": usage(searches)}
    if extra:
        body.update(extra)
    return body


def text(s):
    return {"type": "text", "text": s}


def forecast():
    start = datetime.now(IST).replace(hour=0, minute=0, second=0, microsecond=0) - timedelta(days=1)
    hours = [start + timedelta(hours=h) for h in range(24 * 17)]
    days = [start + timedelta(days=d) for d in range(17)]
    return {
        "latitude": 12.97, "longitude": 77.59, "timezone": "Asia/Kolkata", "utc_offset_seconds": 19800,
        "hourly": {
            "time": [h.strftime("%Y-%m-%dT%H:%M") for h in hours],
            "temperature_2m": [21.0 for _ in hours], "apparent_temperature": [21.4 for _ in hours],
            "relative_humidity_2m": [68 for _ in hours], "precipitation_probability": [10 for _ in hours],
            "weather_code": [2 for _ in hours], "wind_speed_10m": [9.0 for _ in hours],
        },
        "daily": {"time": [d.strftime("%Y-%m-%d") for d in days],
                  "sunrise": [d.strftime("%Y-%m-%d") + "T06:38" for d in days],
                  "sunset": [d.strftime("%Y-%m-%d") + "T18:05" for d in days]},
    }


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("mock: " + fmt % args + "\n")

    def raw(self, code, data, ctype, headers=None):
        self.send_response(code)
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(data)))
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def send(self, code, body, headers=None):
        self.raw(code, json.dumps(body).encode(), "application/json", headers)

    def error(self, code, msg, kind="invalid_request_error", headers=None):
        self.send(code, {"type": "error", "error": {"type": kind, "message": msg}}, headers)

    def key(self):
        auth = self.headers.get("Authorization", "")
        if auth.startswith("Bearer "):
            return auth[7:], "bearer"
        return self.headers.get("x-api-key", ""), "header"

    def allowed(self):
        key, how = self.key()
        scenario = key.rsplit("-", 1)[-1]
        if not key.startswith("sk-ant-") or scenario == "bad":
            self.error(401, "invalid x-api-key", "authentication_error")
            return None
        if scenario == "keyheader" and how == "bearer":
            self.error(401, "Invalid bearer token", "authentication_error")
            return None
        return scenario

    # MARK: GET: models, the image search, pictures, the weather

    def do_GET(self):
        url = urlparse(self.path)
        q = parse_qs(url.query)
        if url.path == "/health":
            return self.send(200, {"ok": True})
        if url.path.startswith("/v1/models"):
            if self.allowed() is None:
                return
            return self.send(200, {"data": [{"id": "claude-opus-5-6"}], "has_more": False})
        if url.path == "/images/search":
            if "Macintosh" not in self.headers.get("User-Agent", ""):
                return self.raw(200, b"<html>mobile page without results</html>", "text/html")
            return self.raw(200, self.search_page(q.get("q", [""])[0]).encode(), "text/html; charset=utf-8")
        if url.path.startswith("/img/"):
            name = url.path[5:]
            pics = {"big1.jpg": BIG, "big2.jpg": BIG, "small.jpg": SMALL, "tiny.jpg": TINY}
            if name not in pics:
                return self.raw(404, b"not found", "text/plain")
            return self.raw(200, base64.b64decode(pics[name]), "image/jpeg")
        if url.path == "/v1/search":
            name = q.get("name", [""])[0]
            if not name:
                return self.send(200, {})
            return self.send(200, {"results": [
                {"name": name, "latitude": 40.1, "longitude": -75.0, "country_code": "US", "timezone": "America/New_York"},
                {"name": name, "latitude": 12.97, "longitude": 77.59, "country_code": "IN", "timezone": "Asia/Kolkata"},
            ]})
        if url.path == "/v1/forecast":
            ok = "temperature_2m" in q.get("hourly", [""])[0] and q.get("daily", [""])[0] == "sunrise,sunset"
            if not ok or q.get("latitude", [""])[0] != "12.9700":
                return self.error(400, "mock: unexpected forecast query")
            return self.send(200, forecast())
        self.error(404, "not found", "not_found_error")

    def search_page(self, query):
        host = "http://%s" % self.headers.get("Host", "127.0.0.1")

        def item(murl, turl, purl, title, w, h):
            m = json.dumps({"murl": murl, "turl": turl, "purl": purl, "t": title, "desc": ""})
            m = m.replace("&", "&amp;").replace('"', "&quot;")
            href = "/images/search?view=detailV2&amp;q=x&amp;expw=%d&amp;exph=%d" % (w, h)
            return '<div class="imgpt"><a class="iusc" style="height:180px" m="%s" mad="{}" href="%s">x</a></div>' % (m, href)
        # Four results that name the venue (one only in its page address), a repeat, and one about something else
        # entirely (the real search engine sends such pages to clients it does not trust).
        rows = [
            item(host + "/img/big1.jpg", host + "/img/small.jpg", "https://example.com/the-copper-hop/1", "Inside &amp; out " + query, 640, 480),
            item(host + "/img/missing.jpg", host + "/img/small.jpg", "https://example.org/copper-hop-review", "The Copper Hop, reviewed", 1200, 800),
            item(host + "/img/big1.jpg", host + "/img/small.jpg", "https://example.com/the-copper-hop/1", "Same again", 640, 480),
            item(host + "/img/tiny.jpg", host + "/img/tiny.jpg", "https://example.net/tiny", "Copper Hop, too small", 120, 90),
            item(host + "/img/big2.jpg", "", "https://example.com/the-copper-hop/2", "The terrace", 640, 480),
            item(host + "/img/panda.jpg", "", "https://example.net/pandas", "Giant panda behaviour", 800, 600),
        ]
        return "<html><body><div id=\"mmComponent\">" + "".join(rows) + "</div></body></html>"

    # MARK: POST /v1/messages

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        if self.path != "/v1/messages":
            return self.error(404, "not found", "not_found_error")
        scenario = self.allowed()
        if scenario is None:
            return
        try:
            body = json.loads(raw)
        except ValueError:
            return self.error(400, "mock: body is not JSON")
        problems = []
        if self.headers.get("anthropic-version") != "2026-10-21":
            problems.append("anthropic-version")
        if not body.get("model", "").startswith("claude-"):
            problems.append("model")
        if not isinstance(body.get("max_tokens"), int):
            problems.append("max_tokens")
        msgs = body.get("messages") or []
        if not msgs or msgs[0].get("role") != "user":
            problems.append("messages")
        for m in msgs:
            c = m.get("content")
            if isinstance(c, list) and not c or (isinstance(c, str) and not c.strip()):
                problems.append("an empty message")
        if not isinstance(body.get("system"), list):
            problems.append("system")
        effort = (body.get("output_config") or {}).get("effort")
        if effort not in ("low", "medium", "high"):
            problems.append("effort")
        for forbidden in ("temperature", "top_p", "top_k", "budget_tokens"):
            if forbidden in body:
                problems.append(forbidden)
        thinking = body.get("thinking")
        if thinking is not None and thinking.get("type") != "adaptive":
            problems.append("thinking must be adaptive")
        display = (thinking or {}).get("display", "")
        betas = [b.strip() for b in self.headers.get("anthropic-beta", "").split(",") if b.strip()]
        if set(betas) - {FALLBACK_BETA, TITLES_BETA}:
            problems.append("an unknown beta")
        if ("fallbacks" in body) != (FALLBACK_BETA in betas):
            problems.append("fallbacks without its beta header (or the header without fallbacks)")
        if (display == "titles") != (TITLES_BETA in betas):
            problems.append("titles without their beta header (or the header without titles)")
        if display and body.get("stream") is not True:
            problems.append("notes nobody can see")
        fmt = (body.get("output_config") or {}).get("format")
        if fmt is not None and (fmt.get("type") != "json_schema" or not isinstance(fmt.get("schema"), dict)):
            problems.append("format")
        if problems:
            return self.error(400, "mock: malformed request: " + ", ".join(problems))

        tools = body.get("tools") or []
        has_format = fmt is not None
        stream = body.get("stream") is True
        model = body["model"]
        count = SEEN.get(scenario, 0)
        SEEN[scenario] = count + 1

        if scenario == "nofallback" and "fallbacks" in body:
            return self.error(400, "fallbacks: Extra inputs are not permitted")
        if scenario == "notitles" and TITLES_BETA in betas:
            return self.error(400, "Unexpected value(s) `%s` for the `anthropic-beta` header." % TITLES_BETA)
        if scenario == "nosummaries" and display:
            return self.error(400, "thinking.display: Extra inputs are not permitted")
        if scenario == "nosearch" and tools:
            return self.error(400, "tools.0: web search is not enabled for this organization (web_search)")
        if scenario == "busy" and count == 0:
            return self.error(529, "Overloaded", "overloaded_error", {"retry-after": "0"})
        if scenario == "refuse":
            if stream:
                return self.sse(model, [], stop="refusal")
            return self.send(200, message([], model, stop="refusal", extra={"stop_details": {"type": "refusal"}}))

        answer = self.answer(body, msgs, tools, effort, has_format)
        if scenario == "noformat":
            if has_format and tools:
                return self.error(400, "output_config.format: structured outputs cannot be combined with citations")
            answer = "Here is what I found.\n\n```json\n" + answer + "\n```\nEnjoy the evening!"
        if scenario == "slow":
            time.sleep(3)
        half = len(answer) // 2
        stop = "end_turn"
        if scenario == "misfits" or (scenario == "misfit" and count % 2 == 0):
            answer, stop = answer[:half], "schema_enforcement_failed"
        if scenario == "cutoff":
            answer, stop = answer[:half], "max_tokens"
        given_up = answer[:half] if scenario == "restart" else ""
        if stream:
            if scenario == "streamerror" and count == 0:
                return self.sse(model, [], error=True)
            # A title is one whole event ending in a line break, with empty ones between; a summary comes in pieces.
            thoughts = {"titles": ["Reading the light in the photos.\n", "", "Weighing the navy against the room.\n"],
                        "summarized": ["Looking at the light first. ", "Now the fit."]}.get(display, [""])
            return self.sse(model, thoughts, answer=answer, stop=stop, given_up=given_up)
        if given_up:
            return self.send(200, message([text(given_up), text(answer)], model))
        if stop != "end_turn":
            return self.send(200, message([text(answer)], model, stop=stop))
        if scenario == "pause":
            if len(msgs) == 1:
                return self.send(200, message([
                    {"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search", "input": {"query": "copper hop indiranagar"}},
                ], model, stop="pause_turn", searches=1, extra={"container": {"id": "container_mock"}}))
            ok = msgs[1].get("role") == "assistant" and msgs[1]["content"][0].get("type") == "server_tool_use" \
                and body.get("container") == "container_mock"
            if not ok:
                return self.error(400, "mock: the paused turn was not handed back unchanged")
            return self.send(200, message([text(answer)], model, searches=1))
        if scenario == "search":
            return self.send(200, message([
                text("Let me look that up. {\"not\": \"the answer\"}"),
                {"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search", "input": {"query": "copper hop"}},
                {"type": "web_search_tool_result", "tool_use_id": "srvtoolu_1", "content": []},
                text(answer[:half]), text(answer[half:]),
            ], model, searches=2))
        return self.send(200, message([text(answer)], model, searches=1 if tools else 0))

    def answer(self, body, msgs, tools, effort, has_format):
        """The answer for the task the request is for, as text."""
        first = msgs[0]["content"]
        first_blocks = first if isinstance(first, list) else [{"type": "text", "text": first}]
        texts = [b.get("text", "") for b in first_blocks if b.get("type") == "text"]
        images = [b for b in first_blocks if b.get("type") == "image"]
        last = msgs[-1]["content"]
        last_text = last if isinstance(last, str) else " ".join(b.get("text", "") for b in last if b.get("type") == "text")
        joined = "\n".join(texts)
        scenario = self.key()[0].rsplit("-", 1)[-1]
        if scenario == "echo":
            tool = tools[0] if tools else {}
            labels = [t for t in texts if re.fullmatch(r"\s*[ULFA]\d+\s*", t)]
            seen = {
                "tool": tool.get("type", "none"),
                "city": (tool.get("user_location") or {}).get("city", ""),
                "maxUses": tool.get("max_uses", 0),
                "fallbacks": body.get("fallbacks", ""),
                "effort": effort,
                "format": has_format,
                "stream": body.get("stream") is True,
                "thinking": (body.get("thinking") or {}).get("display", ""),
                "betas": self.headers.get("anthropic-beta", ""),
                "images": len(images),
                "jpeg": all(b["source"].get("media_type") == "image/jpeg" and b["source"].get("type") == "base64" for b in images),
                "lastCached": (first_blocks[-1].get("cache_control") or {}).get("type", ""),
                "systemCached": body["system"][0].get("cache_control", {}).get("type", ""),
                "model": body["model"],
                "workspace": self.headers.get("anthropic-workspace-id", ""),
                "messages": len(msgs),
                "labels": len(labels),
            }
            return json.dumps(seen)
        if "FOLLOW-UP" in last_text and len(msgs) > 1:
            if "plain text" in last_text:
                return "Yes. The camel blazer over the navy shirt works; roll the sleeves down under it."
            return json.dumps(ask_answer(codes_in(texts), [], follow_up=True))
        if "TASK: VENUE RESEARCH" in joined:
            return json.dumps(VENUE)
        if "TASK: OCCASION STYLING" in joined:
            labels = re.findall(r"^(V\d+)(?: \(|$)", joined, re.M)
            return json.dumps(ask_answer(codes_in(texts), labels))
        if "TASK: MIRROR CHECK" in joined:
            return json.dumps(mirror_answer(codes_in(texts)))
        if "TASK: CATALOGUE NEW PIECES" in joined:
            return json.dumps(tag_answer(len(re.findall(r"^Item \d+ \(filed under", joined, re.M))))
        return json.dumps({"note": "no task found"})

    def sse(self, model, thoughts, answer="", stop="end_turn", error=False, given_up=""):
        self.send_response(200)
        self.send_header("Content-Type", "text/event-stream")
        self.send_header("Cache-Control", "no-cache")
        self.send_header("Connection", "close")
        self.end_headers()
        self.close_connection = True

        def ev(kind, data):
            data["type"] = kind
            self.wfile.write(("event: %s\ndata: %s\n\n" % (kind, json.dumps(data))).encode())
            self.wfile.flush()
        ev("message_start", {"message": {"id": "msg_mock", "model": model, "role": "assistant",
                                         "usage": {"input_tokens": 1200, "output_tokens": 1, "cache_read_input_tokens": 300,
                                                   "cache_creation_input_tokens": 0}}})
        if error:
            ev("error", {"error": {"type": "overloaded_error", "message": "Overloaded"}})
            return
        ev("content_block_start", {"index": 0, "content_block": {"type": "thinking", "thinking": ""}})
        for t in thoughts:
            ev("content_block_delta", {"index": 0, "delta": {"type": "thinking_delta", "thinking": t}})
            time.sleep(0.05)
        ev("content_block_stop", {"index": 0})
        for index, part in enumerate([p for p in (given_up, answer) if p], 1):
            ev("content_block_start", {"index": index, "content_block": {"type": "text", "text": ""}})
            step = max(1, len(part) // 6)
            for i in range(0, len(part), step):
                ev("content_block_delta", {"index": index, "delta": {"type": "text_delta", "text": part[i:i + step]}})
                time.sleep(0.02)
            ev("content_block_stop", {"index": index})
        ev("message_delta", {"delta": {"stop_reason": stop}, "usage": {"output_tokens": 640}})
        ev("message_stop", {})


# Test pictures (made with Pillow, drawn shapes only): 640x480, 300x225 and a 120x90 one too small to keep.
BIG = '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gLhRRRQMKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAoopaAOh8O2w2GYjntW9WfogAsFrQrhqO8max2CiiioKCiiigBrqHQqehrjdTgEF46jpmu0rl/EQAux9K2ov3rET2MeiiiuszCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACilqzFZSyLnoKTaW4JXK1NdwgpScDNVHYs2apK5MnYHkZjTaKKsyuFOVyp4NNooAtRyBx71JVJSVORVxG3KDUNWNIyuLRRRSLCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooA6nw/NvtNmeVrWrkNIvPstyNx+U9a61HEiBlOQa46sbSNYvQdRRRWRQUUUUAFclrk3mXpA6Cuh1K7W1t2JPzEcVx0jmSQuepNdFCPUib6DaKKK6TMKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAqxb2c1w2I0P1q3pWmm7fc+Qgrp4II4ECooGKxnV5dEUo3MCLQJGH7x8U9vDxCnbJzXQ0Vj7WRfKjj7rSbi3Gdu4e1USCDgjBrvSAwwRkVjappKSI0sQww7VpCtfRkuPY5qilZSrEEYIpK6CAooooAKKKKACiio5JQvA60CbsTw7fNXd0zW+mNox0rkTI2c5rRt9WeNArjdioqU29hwqpblac4SqtWbj7lVq2jsZT3CiiimQFFFFABVi3ORiq9T23elLYqG5YooorM2CiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAK19M1docRy8p61kUUpRUlZjTsdxDcxTLlHBqauFinliPyORVpdWu1GN9c7oPoXznXkgdTVK91KG2Q4YFvSubl1K6kHMhFVGZnOWJJpxodxOZYvb2S7k3OeOwqtRRXQlbYkKKKKBBRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAVLbQmedUHc1FWpoEYe8ye1KTsrjR0lrAsECooxgVNRRXCahRRRSGFBGRg0UUAcxr1n5U3moPlasiur12MPZEntXKV2UpXiZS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pyIzttUEn2q8ujXrReYIjik2luBn0U+SJ4m2yKQfemUwCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAsWkPmvk9BWqAAMCq1igWLPrVmsJu7NIrQKKKKgYUUUUAZ17BsO9ehqnWvdIGhPtWQetbwd0ZyWoUUUVYgooooAKKKKACiiigAooooAKKKKACiiigBaKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigArpdGuhLAIyfmWuaqa1uHt5Q6GonHmQ1odlRVGz1GK4UAkBveroIPQ1yNNblC0UmQKrXV9DbqSWBPpQk3sAzU7lbe2bn5j0rlWO5iT3qxe3b3UuT07Cq1ddOHKiXqFFFFWI6XwtYo+6dwDjpXU4AGMcVyPhrUVgcwythT0rrBLGV3Bxj1zXHVvzalIwvE1ijW3noACvWuQrqfEupI0XkRMDnriuWrejfl1EwooorUQUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAatmQYRU9ULCQAlSav1zzVmaLYKKKKkYUUUUAR3BxC2fSsc9a0b6QBNoPJrOramtCJbhRRRWhIUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACqzKcqSDVmPULmPo5qrRSaT3AtyalcuMFzVZ3ZzlmJNNooSS2ASilopgJRS0UAAJByDirAvrkJsErbfrVeilYAZixyxJNJS0UwEopaKAEopaKAEopaKAEoqQRuRkKaaQQcGkA2ilopgJRS0UAJRS0UAJRS0UAKrFWBFaVvcLIoBODWZSglTkGplG407G1RWbHduvXmpft3+zWTgy+ZF2oZp1iHXmqkl47fd4qszFjljmmqfcTkLI5dyxplLRWpAlFLRTASilooASilooASilooASilooASilooASilooAWiiigAooooAKKKKACiiigAooqeG0mm+4hpN2GQU1mCjJNXm0y5VSdnSsa8EyuVdSoFONpbESfKh0l3g4UVCbmTPWoaK1UUYObZOt04PPNWYrhX4PBrPoBweKHFDU2jXoqrbT7vlbrVqsmrG6d1cKKKKBhRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAVJboHlANR05HKOGHakxmuFCjAFU76NQAw4NSJdoV54NVbmfzTgdBWUU7lNqxBRRRWxAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQMKKKKACiiigApetJVrToPPulU9BSbsrgaGmaYrKJZh9BW0kaIMKoApVUKoUdBS1xyk5MoKqXdhBdoVdBk96t0Uk2tgaucFq+nNYT4GSh6Gs+u81u0W5sX4+ZRkVwjDaxB7V30Z88dTlqR5WJRRRWpmOQkOCK6S10uW4gWRSMEVzNd1oBJ01M1jXbiro2o72MuXSriPoM1SdGQ4YEGu0qle2EdwhOMMK541u5vY5aipJ4mhkKMMYqOtxBRRRTAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKAFopaKQCUUtFACUUtFACVp6Hj7SfpWbU9lN5Fyrds1MldWA62imxuJEDKeDTq4ywooooAiucC3kz6V53cf69/rXaa/erbWbID8zcVxBOSSe9dmGjZNnNWethKKKK6TEcilnCjua77SoPIsY074rl9B01rm4Ejqdi812igKoA6CuTETv7qOijHqLRRRXKbmNrkA2iUDnvWHXT6tj7E1czXVSd4ksSilorQQlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLRQAlFLSUAFFGRS0AJRS0UAFFFFABRRRQAUUUUAFFFFAGpp2pmECOTlfWtuK4ilXKODXIU9JZIz8rEVlKknqh3OwLADkiql1qEUCHDAt6Vzxu5yMGQ1CWLHJOalUe4XKuq3E93cF3B29hWfg+lbJAPUUwxIf4RXVGVlYxlTu7mUFJ6CtjStEkuiJJOEpqxovQCtXSr7yG8uQ/LU1Jyt7o40l1Ny2t47eIRxqABUtNR1dQynINOrhZsFFFV7q6jt0JZuewoSuBR1yYCIRg8msGprqdriUux+lQ11wjyqwgoooqhBRRRQAUUUUAFFFFABSqjN0GaStC0C+XkYzUydkNK5QZSpwRikq7ehdoPeqVOLugaCiiimIKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKSlqtdzbF2jqaaVxN2VxZrlY+F5NVHuZG74qEnJyaK1UUjnlNsk86T+8alju3X73NVqKLISk0asciyDINSVkxSGNwQa1I3DoGFZyjY3hPmH0UUVJoFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFAFq3v5oOFbI9KvJrTBfmTJrHoqXCLA1JdZkbhFxWfNNJM2XYmo6KFFLYAoopVG5gB3qgFRGc4UEmpGtZlGTGcVvadZJDEGIyxq6yKwwQMVi6tnoFjjulFaerWYhbzEHBrMrWLurgFFFFMAooooAKekjJ900yigBzuznLGm0UUAFFFFABRRRQBDPOIh71Qe4kY9cUty5aU+1Q1rGJzTm2yaO5dDycitCGUSrkVk1ZsnIlx2NEo6DhN3saNFFFZHQFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRSqCzADvQAKpY4AzUn2eTGcVdhiVFHHNS1k6nYfKZLIynkYpK1JI1dcEVmyIUcqauMriasNoooqgCiiigAooooAKKKKAEJwM1lTvvlJrUf7h+lZD/fP1q4GNUSiiitDAKKKKACrti/BWqVWrH/WmlLYuD940KKkiieZwqDJNaiaKxQFnwa53JLc6jHoq3eWMlscnlfWqlNNPYAooooAKKKKACiiigAooooAKKKKACiiigAoopQCTgUAJS4zWrp2izXWGcbU966G30S0hAym4j1rOVSMQOJ2t6GnIdsik9jXef2daf88V/Kql1oVrKp2LtapVZAQWsiyQKVPapqyZLe70pjgF46ik1lipCpg1HI3sMk1uVfLEYPNYdSSytM5Zzkmo63jHlVhBRRRVAFFFFABRRRQAUUUUAFFFFABRRRQBmXUZSUnsagrWmiWVcGqT2bg/LyK2jJHPODvoVqtWUZMm7sKI7Nyfm4FXo41jXC0pS0CEHe7HUUUVkdAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFTW2PNGahpyNtYGh7AatFMikDqCDT65ywqheY8yrrsEXJNZsr73Jq4LUTGUUUVqSFFFFABRRRQAUUUUAB5FZVymyU1q1BdQiRMgfMKuLszOpG6MyilZSpwRSVqcwUUUUAFX7FMKWNVYIWkcccVqIoRQBUTfQ2pR1ub2iRL5ZcjmtasDSbwQt5b9DW6HVhkEYrhqJ8x0Ed1GskDBh2rlZBtkYDsa6LUL1IYioOWNc4x3MSe9aUk7AxKKWitRCUUtFACUUtFACUUtFACUUtFACUUtFACVu6BpYnbzpl+UdKyLaLzrhI/U13lpCtvbpGo6Csqs7KyAlVQigKMAU6iiuUAooooAZLGkqFXAINcdremm0m3oPkau0qlqlstzZupHIGRV058rA4OinSLsdlPY0ldgCUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACUUtFACo7Icqam+1PioKKTSYxzys/U0ylopiEopaKAEopaKAEopaKAEopaKAEopaKAIJrdZR6Gqj2bj7vNaVFUpNESgmZX2WX0qaOy7uav0U+diVKKGIioMKKdS0VJpYKmW5mUYDnFQ0UrAOZ2c5Ykmm0UUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAaOhqG1FMjNdsOlcNpEvlX8ZPc13IOQDXNW3AWiiisQCiiigAprjKEH0p1MlbZEzHsKAOD1EBb2UAcZqCNC7YFS3r+ZdSN6mn2eMmu29ojRItsgHPJqOa2AGUq3QelZqTKsZVFPl/1hxTK2JCiiigQUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAtFFFAwooooAKKKKACiiigAooooAKKKKACiiigAooooAVGKOGHUGu20e8W6tF5+ZRg1xFXNOvnspgyn5T1FZ1IcyA7uiqlnfw3aAowz3FW65WrCCmSOI0LHoKfUcyCSJkJxkUhmHcarKZj5ZwopuoauGsNg4duDVO9jW2mKlgazLiXe2B0FbxgmxshJycmnxSGNsimUV0CNBZkYZzUc1wAMKcmqdFRyIdwJyc0UUVYgooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAlhnkhbdGxBrVt/EE8YAkG4CsWipcU9wOk/wCEl/6ZVTudeuJQVT5Qax6KSpxQD5JHkbc7EmmUUVYBRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABS0qqWOBVyK3VRk8mpckgsUwjHoDSmNh1BrQAA6ClIB7VPOOxmUlX5IFccDBqm6FGwapSTCwyiiiqEFFFFABRRRQAUUUUALRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0UAJRS0qDLgUAW7eMKmSOTU1IBgAUtYN3ZQUUUUgCo5ow6H1qSihOwGYRg4oqSYYkNMrdEiUUtFMBKKWigBKKWigAooopDCiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAp0Zw4NNooA0hyKKigfcnuKlrBqwwooooAKKKZK+xCaAKk5zIajpScnNJW6EFFFFABRRRQAUUUUALRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAUUUUAFFFFABRRRQAjMFGScU1ZUY/KwNZl7OzyFQeBVdJGRgQa0UNDF1rOxvUVHbyeZEGqSoNk7hRRRSAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigAooooAKKKKACiiigByOUORVuOVWHXmqVAOOlJxuBo0VRErjvSmZz3qORjLTyKg5NVJJC59qaST1pKpRsIKKKKoAooooAKKKKACiiigD/9k='
SMALL = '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'
TINY = '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDABsSFBcUERsXFhceHBsgKEIrKCUlKFE6PTBCYFVlZF9VXVtqeJmBanGQc1tdhbWGkJ6jq62rZ4C8ybqmx5moq6T/2wBDARweHigjKE4rK06kbl1upKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKSkpKT/wAARCABaAHgDASIAAhEBAxEB/8QAHwAAAQUBAQEBAQEAAAAAAAAAAAECAwQFBgcICQoL/8QAtRAAAgEDAwIEAwUFBAQAAAF9AQIDAAQRBRIhMUEGE1FhByJxFDKBkaEII0KxwRVS0fAkM2JyggkKFhcYGRolJicoKSo0NTY3ODk6Q0RFRkdISUpTVFVWV1hZWmNkZWZnaGlqc3R1dnd4eXqDhIWGh4iJipKTlJWWl5iZmqKjpKWmp6ipqrKztLW2t7i5usLDxMXGx8jJytLT1NXW19jZ2uHi4+Tl5ufo6erx8vP09fb3+Pn6/8QAHwEAAwEBAQEBAQEBAQAAAAAAAAECAwQFBgcICQoL/8QAtREAAgECBAQDBAcFBAQAAQJ3AAECAxEEBSExBhJBUQdhcRMiMoEIFEKRobHBCSMzUvAVYnLRChYkNOEl8RcYGRomJygpKjU2Nzg5OkNERUZHSElKU1RVVldYWVpjZGVmZ2hpanN0dXZ3eHl6goOEhYaHiImKkpOUlZaXmJmaoqOkpaanqKmqsrO0tba3uLm6wsPExcbHyMnK0tPU1dbX2Nna4uPk5ebn6Onq8vP09fb3+Pn6/9oADAMBAAIRAxEAPwCzJIF+tV2kZqQkk5NJXJY6wqN4VYdKkopgZs8TRnnpUNasqCRSDWZIuxyK1jK5lJWG05F3OBTamtRmUVT2JW5oRrtQCrtivzE1Uq1ZvtyK52blxnC0zzvaoiSTk0lSItKwbpS1WVipqyDkZpAFFFFAGPRRRVjCiiigAqrPbF33CrVFNOwmrmY9u69qSE7JBnitTGahktlkORxVqfchw7EwORmrEC4GarKjRqAeR61ahOUrNlklFGaUDd0qQAdasqMKKZHHjk1J0pAFFVbu4ZRtiBLUVSjcRTdCjYNNq26BxUDQsOlO5RHRTtjelPWEnrQBFRVsRrtxiq8ibT7UXAZRSgFjgVbhtM8vQBXJ3REY5HSqf2mWPgIa3ViRRwopTFGf4R+VCkiWc1JdzMeSRSR3kyHIc1uz6fDKv3cH2rHvNPktySBlfWtYyi9CGmi3a6qWIWTg+tXvMLDOeK5rpWpptwWHlseRUzhbVDjLozQooorIsKKKKACiiigApGUMMGlpyDLUALbQBPmPWrFA4opAFFFFABSOiupVhkGlooA5zUrQ28uQPlNQ2blbhcVvalCJbZs9RWHZRlrgD0NdEZXjqZtWZuDpRQOlFYGgUUUUAFFFFABUsP3qiqSI4agCeiiikAUUUUAFFFFADZRujYe1Z9lYmMs7DBJrSopp2VhWIlh9aKlopDMcXbZ5FWEuEbvis+gVq4oDVDA9DRVS0J31bqGrAFKDg0lFICyjblp1Qw9ampAFFFFABRRQehoAr3F2sTAdakjmSQZU1k3X+uakgJDcE1fLoBt0VHb8xiioA//Z'


class Server(ThreadingHTTPServer):
    daemon_threads = True

    def server_bind(self):
        # HTTPServer asks for this machine's full name here, which takes over half a minute on GitHub's Macs.
        socketserver.TCPServer.server_bind(self)
        self.server_name, self.server_port = self.server_address[:2]


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 18765
    Server(("127.0.0.1", port), Handler).serve_forever()
