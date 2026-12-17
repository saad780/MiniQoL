"""Exercise the Lua wire format against the companion's real HTTP client."""

from contextlib import nullcontext
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import json
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread

from lupa.lua51 import LuaRuntime

from AIChat import Bridge, Provider, argument_parser, parse_prompt, provider_from_args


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


def check_provider_settings(origin, requests, headers):
    parser = argument_parser()
    messages = [
        {"role": "system", "content": "Help with WoW."},
        {"role": "user", "content": "First question"},
        {"role": "assistant", "content": "First answer"},
        {"role": "user", "content": "Follow-up?"},
    ]

    def provider(*args, env=None):
        return provider_from_args(parser.parse_args(args), env or {})

    def rejects(expected, *args, env=None):
        try:
            provider(*args, env=env)
        except ValueError as error:
            assert expected in str(error), str(error)
        else:
            raise AssertionError(f"Expected invalid settings: {expected}")

    official_keys = {"OPENAI_API_KEY": "openai-test", "ANTHROPIC_API_KEY": "claude-test"}
    openai = provider("--model", "test", env=official_keys)
    assert openai.endpoint == "https://api.openai.com/v1/chat/completions"
    assert openai.headers["authorization"] == "Bearer openai-test"
    claude = provider("--mode", "messages", "--model", "test", env=official_keys)
    assert claude.endpoint == "https://api.anthropic.com/v1/messages"
    assert claude.headers["x-api-key"] == "claude-test"
    custom = provider("--base-url", origin + "/local/v1/", "--model", "local", env=official_keys)
    assert custom.ask("1", messages)[0] == "OK"
    assert requests[-1] == ("/local/v1/chat/completions", None,
                            {"model": "local", "messages": messages, "stream": False})
    alternate_port = provider("--base-url", "https://api.openai.com:8443/v1", "--model", "test", env=official_keys)
    assert "authorization" not in alternate_port.headers

    with TemporaryDirectory() as directory:
        config = Path(directory) / "provider.json"
        settings = {
            "mode": "chat", "baseURL": origin + "/gateway/v1/", "model": "org/custom",
            "timeout": 7, "apiKeyEnv": "MODEL_TOKEN", "headers": {"X-Tenant": "test"},
            "headerEnv": {"X-Gateway-Key": "GATEWAY_KEY"},
            "requestOptions": {"temperature": 0.7, "chat_template_kwargs": {"enable_thinking": False}},
        }
        config.write_text(json.dumps(settings), encoding="utf-8-sig")
        env = {"MODEL_TOKEN": "model-key", "GATEWAY_KEY": "gateway-key"}
        options = ("--config", str(config))
        custom = provider(*options, "--request-options", '{"temperature": 0.2, "max_tokens": 160}', env=env)
        assert custom.timeout == 7 and custom.ask("1", messages)[0] == "OK"
        assert requests[-1] == ("/gateway/v1/chat/completions", "Bearer model-key", {
            "model": "org/custom", "stream": False, "messages": messages, "temperature": 0.2,
            "max_tokens": 160, "chat_template_kwargs": {"enable_thinking": False},
        })
        assert headers[-1]["X-Tenant"] == "test" and headers[-1]["X-Gateway-Key"] == "gateway-key"
        rejects("MODEL_TOKEN", *options, env={"GATEWAY_KEY": "gateway-key"})
        rejects("another origin", *options, "--base-url", "https://other.example/v1", env=env)
        rejects("sets these request fields", *options, "--request-options", '{"stream": true}', env=env)
        config.write_text(json.dumps(settings | {"headers": {"X-Tenant": "test\r\ninjected: value"}}), encoding="utf-8")
        rejects("valid HTTP header text", *options, env=env)

        config.write_text(json.dumps({
            "mode": "messages", "baseURL": origin + "/vendor/v1", "model": "claude-test",
            "apiKeyEnv": "MODEL_TOKEN", "headers": {"Anthropic-Version": "2026-10-21"},
            "requestOptions": {"max_tokens": 256},
        }), encoding="utf-8")
        custom = provider(*options, env=env)
        assert custom.ask("1", messages) == ("OK", "Claude reply")
        assert requests[-1] == ("/vendor/v1/messages", None, {
            "model": "claude-test", "stream": False, "messages": messages[1:],
            "system": messages[0]["content"], "max_tokens": 256,
        })
        assert headers[-1]["x-api-key"] == "model-key" and headers[-1]["anthropic-version"] == "2026-10-21"

    responses = provider("--mode", "responses", "--endpoint", origin + "/responses?api-version=test",
                         "--model", "spark-agent", "--request-options", '{"reasoning": {"effort": "low"}}')
    assert responses.ask("1", messages) == ("OK", "Responses reply")
    assert requests[-1] == ("/responses?api-version=test", None, {
        "model": "spark-agent", "stream": False, "input": messages[1:], "store": False,
        "instructions": messages[0]["content"], "reasoning": {"effort": "low"},
    })
    rejects("use HTTPS", "--base-url", "http://remote.example/v1", "--model", "test",
            "--api-key-env", "MODEL_TOKEN", env={"MODEL_TOKEN": "model-key"})
    rejects("without embedded credentials", "--endpoint", "https://user:secret@remote.example/ask", "--mode", "agent")
    redirect = provider("--endpoint", origin + "/redirect", "--model", "test", "--api-key-env", "MODEL_TOKEN",
                        env={"MODEL_TOKEN": "model-key"})
    count = len(requests)
    assert "HTTP 307" in redirect.ask("1", messages)[1]
    assert len(requests) == count + 1, "credentials and prompt must never follow a redirect"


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
    headers = []
    answer = "Try Café\r\n|Hitem:15|h [item] ~ 50% 😺"

    class Handler(BaseHTTPRequestHandler):
        def log_message(self, *_):
            pass

        def do_POST(self):
            data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            requests.append((self.path, self.headers.get("Authorization"), data))
            headers.append(self.headers)
            if self.path == "/agent":
                clipboard.copy("another app's clipboard")
                body = {"reply": answer}
            elif self.path == "/error":
                self.send_error(401)
                return
            elif self.path == "/redirect":
                self.send_response(307)
                self.send_header("Location", "/unexpected")
                self.end_headers()
                return
            elif self.path.startswith("/responses?"):
                body = {"status": "completed", "output": [
                    {"type": "reasoning", "summary": []},
                    {"type": "function_call", "arguments": "{}"},
                    {"type": "message", "content": [{"type": "output_text", "text": "Responses reply"}]},
                ]}
            elif self.path == "/vendor/v1/messages":
                body = {"content": [{"type": "thinking", "thinking": "hidden"},
                                    {"type": "text", "text": "Claude reply"}]}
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
            check_provider_settings(origin, requests, headers)
        finally:
            server.shutdown()
            thread.join()
    print("AI Chat: clipboard round trip, follow-ups, provider protocols, custom settings and auth passed")
