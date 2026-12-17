"""Exercise the Lua wire format against the companion's real HTTP client."""

from contextlib import nullcontext
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from threading import Thread

from lupa.lua51 import LuaRuntime

from AIChat import Bridge, Provider, parse_prompt


class Clipboard:
    def __init__(self):
        self.text, self.serial = "existing clipboard text", 0

    def copy(self, text):
        self.text = text
        self.serial += 1

    def sequence(self):
        return self.serial

    def opened(self):
        return nullcontext()

    def read(self):
        return self.text

    def replace(self, original, reply):
        if self.text != original:
            return False
        self.copy(reply)
        return True


def check_ai_chat(shell):
    lua = LuaRuntime()
    ai = lua.execute(r"""
        local path = ...
        local function object()
            return { SetText = function(self, text) self.text = text end,
                GetText = function(self) return self.text end,
                AddMessage = function(self, text) self[#self + 1] = text end,
                SetTextColor = function() end, SetFocus = function() end,
                SetMaxBytes = function() end, HighlightText = function() end,
                ScrollToBottom = function() end, Show = function() end, Hide = function() end }
        end
        time = function() return 123 end
        local ns = { Theme = { Color = function() return 1, 1, 1 end }, RegisterFeature = function() end }
        assert(loadfile(path))("MiniQoL", ns)
        local ai = ns.AIChat
        ai.input, ai.status, ai.primary, ai.cancel, ai.transcript = object(), object(), object(), object(), object()
        return ai
    """, (shell / "AIChat.lua").as_posix())
    clipboard = Clipboard()
    requests = []
    answer = "Try Café\r\n|Hitem:15|h [item] ~ 50% 😺"

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_POST(self):
            data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            requests.append((self.path, self.headers.get("Authorization"), data))
            if self.path == "/agent":
                clipboard.copy("another app's clipboard")
                body = {"reply": answer}
            elif self.path == "/error":
                self.send_error(401)
                return
            else:
                body = {"choices": [{"message": {"content": answer}}]}
            self.send_response(200)
            self.end_headers()
            self.wfile.write(json.dumps(body).encode("utf-8"))

    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        thread = Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            origin = f"http://127.0.0.1:{server.server_port}"
            bridge = Bridge(clipboard, Provider(origin + "/chat", "chat", "test-model", "test-key", 5))
            assert bridge.step() is None
            question = "Where is Café? |Hitem:15|h ~ 50% 😺"
            ai.input.text = question
            ai.Submit(ai)
            clipboard.copy(ai.pending.packet)
            assert bridge.step() is True
            first = clipboard.text
            assert requests[-1][0:2] == ("/chat", "Bearer test-key")
            payload = requests[-1][2]
            assert payload["model"] == "test-model" and payload["stream"] is False
            assert payload["messages"][-1] == {"role": "user", "content": question}
            ai.Receive(ai, first)
            assert ai.pending is None
            assert ai.transcript[4] == answer.replace("\r\n", "\n").replace("|", "||")

            ai.input.text = "And where else?"
            ai.Submit(ai)
            ai.Receive(ai, first)
            assert ai.pending is not None and "earlier" in ai.status.text
            packet = ai.pending.packet
            bridge = Bridge(clipboard, Provider(origin + "/agent", "agent", None, None, 5))
            clipboard.copy(packet)
            assert bridge.step() is False and clipboard.text == "another app's clipboard"
            path, auth, payload = requests[-1]
            assert (path, auth) == ("/agent", None) and payload["request_id"] == ai.pending.id
            assert payload["messages"][-3:] == [
                {"role": "user", "content": question},
                {"role": "assistant", "content": answer.replace("\r\n", "\n")},
                {"role": "user", "content": "And where else?"},
            ]
            clipboard.copy(packet)
            assert bridge.step() is True and len(requests) == 2, "re-copy must reuse the reply"
            ai.Receive(ai, clipboard.text)
            assert ai.pending is None

            bridge = Bridge(clipboard, Provider(origin + "/error", "agent", None, None, 5))
            ai.input.text = "Try again?"
            ai.Submit(ai)
            clipboard.copy(ai.pending.packet)
            assert bridge.step() is True
            ai.Receive(ai, clipboard.text)
            assert ai.pending is None and ai.input.text == "Try again?" and "HTTP 401" in ai.status.text
            assert parse_prompt("MQAI1 ASK 1 malformed%XX") is None
            assert parse_prompt("MQAI1 ASK 1 too~many~missing~last") is None
        finally:
            server.shutdown()
            thread.join()
    print("AI Chat: clipboard round trip, follow-ups, stale replies, recopy and provider errors passed")
