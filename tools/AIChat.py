"""Windows clipboard companion for Mini QoL AI Chat. Requires Python 3.10+."""

import argparse
from collections import OrderedDict
from contextlib import contextmanager
import ctypes
from ctypes import wintypes
from getpass import getpass
from http.client import HTTPException
import json
import os
from pathlib import Path
import re
import time
from urllib.error import HTTPError, URLError
from urllib.parse import quote, unquote_to_bytes, urlsplit
from urllib.request import HTTPRedirectHandler, ProxyHandler, Request, build_opener


OPENAI_BASE = "https://api.openai.com/v1"
ANTHROPIC_BASE = "https://api.anthropic.com/v1"
ROUTES = {"chat": "chat/completions", "responses": "responses", "messages": "messages"}
MODES = (*ROUTES, "agent")
CONFIG_FIELDS = {"mode", "baseURL", "endpoint", "model", "timeout", "apiKeyEnv",
                 "headers", "headerEnv", "requestOptions"}
RESERVED_OPTIONS = {"model", "messages", "input", "instructions", "system", "request_id",
                    "stream", "background"}
RESERVED_HEADERS = {"accept", "connection", "content-encoding", "content-length", "content-type",
                    "expect", "host", "proxy-authorization", "transfer-encoding", "upgrade"}
HEADER_NAME = re.compile(r"[!#$%&'*+.^_`|~0-9A-Za-z-]+", re.ASCII)
HEADER_VALUE = re.compile(r"[\t\x20-\x7e\xa0-\xff]*")
ENV_NAME = re.compile(r"[A-Za-z_][A-Za-z0-9_]*", re.ASCII)
LOOPBACK = {"127.0.0.1", "localhost", "::1"}
SYSTEM = ("You are a helpful World of Warcraft: Forever reference assistant. "
          "Distinguish Forever from Retail and Classic. Keep answers concise and use plain text. "
          "When you look something up, include the source URLs. Say when you are unsure.")
MAX_PROMPT, MAX_REPLY, HISTORY_TURNS = 1000, 5000, 3
MAX_PACKET = (HISTORY_TURNS * (MAX_PROMPT + MAX_REPLY) + MAX_PROMPT) * 3 + 100
MAX_HTTP_BODY = 1024 * 1024
REQUEST = re.compile(r"MQAI1 ASK ([0-9-]{1,48}) (.+)", re.ASCII)
INVALID_FIELD = re.compile(r"%(?![0-9A-Fa-f]{2})|[^A-Za-z0-9_.%\-]", re.ASCII)


def parse_prompt(packet):
    match = REQUEST.fullmatch(packet) if len(packet) <= MAX_PACKET else None
    if not match:
        return None
    turn, body = match.groups()
    fields = body.split("~")
    if len(fields) % 2 == 0 or len(fields) > 2 * HISTORY_TURNS + 1:
        return None
    messages = [{"role": "system", "content": SYSTEM}]
    for index, field in enumerate(fields):
        if not field or INVALID_FIELD.search(field):
            return None
        value = unquote_to_bytes(field)
        user = index % 2 == 0
        if len(value) > (MAX_PROMPT if user else MAX_REPLY):
            return None
        try:
            content = value.decode("utf-8")
        except UnicodeDecodeError:
            return None
        if not content.strip() or "\x00" in content:
            return None
        messages.append({"role": "user" if user else "assistant", "content": content})
    return turn, messages


def reply_packet(turn, state, answer):
    suffix = "\n\n[Reply shortened]"
    encoded = answer.encode("utf-8", errors="replace")
    if len(encoded) > MAX_REPLY:
        answer = encoded[:MAX_REPLY - len(suffix)].decode("utf-8", "ignore").rstrip() + suffix
    body = quote(answer, safe="", errors="replace").replace("~", "%7E")
    return f"MQAI1 {state} {turn} {body}"


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def parse_url(value):
    message = "use a full HTTP(S) URL without embedded credentials or fragments"
    if not isinstance(value, str) or re.search(r"[\x00-\x20\x7f\\#]", value):
        raise ValueError(message)
    try:
        url = urlsplit(value)
        port = url.port
    except ValueError:
        raise ValueError(message) from None
    if url.scheme not in ("http", "https") or not url.hostname or url.username is not None or port == 0:
        raise ValueError(message)
    return url


def text_parts(parts, fields):
    if isinstance(parts, str):
        return parts
    if not isinstance(parts, list):
        return ""
    text = []
    for part in parts:
        if isinstance(part, dict):
            value = part.get(fields.get(part.get("type")))
            if isinstance(value, str):
                text.append(value)
    return "".join(text)


class Provider:
    def __init__(self, endpoint, mode, model, key, timeout, *, headers=None, options=None):
        url = parse_url(endpoint)
        self.endpoint, self.mode, self.model = endpoint, mode, model
        self.hostname = url.hostname
        self.headers = {"content-type": "application/json", "accept": "application/json"}
        if mode == "messages":
            self.headers["anthropic-version"] = "2023-06-01"
        local = self.hostname in LOOPBACK
        if (key or headers) and url.scheme != "https" and not local:
            raise ValueError("use HTTPS when sending a key or custom headers to a remote endpoint")
        self.headers.update(headers or {})
        if key:
            name, value = ("x-api-key", key) if mode == "messages" else ("authorization", f"Bearer {key}")
            if name in self.headers:
                raise ValueError("configure the provider key or its authentication header once")
            if not HEADER_VALUE.fullmatch(value):
                raise ValueError("the API key contains invalid header characters")
            self.headers[name] = value
        self.options = options or {}
        self.timeout = timeout
        self.opener = build_opener(NoRedirect(), ProxyHandler({})) if local else build_opener(NoRedirect())

    def payload(self, turn, messages):
        if self.mode == "agent":
            return {**self.options, "request_id": turn, "messages": messages}
        payload = {**self.options, "model": self.model, "stream": False}
        if self.mode == "responses":
            payload.setdefault("store", False)
            payload.update(instructions=messages[0]["content"], input=messages[1:])
        elif self.mode == "messages":
            payload.setdefault("max_tokens", 2048)
            payload.update(system=messages[0]["content"], messages=messages[1:])
        else:
            payload["messages"] = messages
        return payload

    def answer(self, result):
        if self.mode == "agent":
            return result["reply"]
        if self.mode == "responses":
            if result.get("status") in ("cancelled", "failed", "in_progress", "queued"):
                return None
            fields = {"output_text": "text", "refusal": "refusal"}
            return "\n".join(filter(None, (
                text_parts(item.get("content"), fields)
                for item in result["output"] if item.get("type") == "message"
            )))
        if self.mode == "messages":
            return text_parts(result["content"], {"text": "text"})
        message = result["choices"][0]["message"]
        return text_parts(message.get("content"), {"text": "text"}) or message.get("refusal")

    def ask(self, turn, messages):
        try:
            payload = self.payload(turn, messages)
            request = Request(self.endpoint, json.dumps(payload, allow_nan=False).encode("utf-8"),
                              self.headers, method="POST")
            with self.opener.open(request, timeout=self.timeout) as response:
                body = response.read(MAX_HTTP_BODY + 1)
            if len(body) > MAX_HTTP_BODY:
                return "ERROR", "The provider response was too large. Ask for a shorter answer."
            answer = self.answer(json.loads(body))
            if not isinstance(answer, str):
                return "ERROR", "The provider returned no text. Check the companion's mode and model."
            answer = re.sub(r"[\x00-\x08\x0b-\x1f\x7f]", "", answer.replace("\r\n", "\n").replace("\r", "\n").expandtabs(4)).strip()
            if not answer:
                return "ERROR", "The provider returned an empty reply."
            return "OK", answer
        except HTTPError as error:
            error.close()
            return "ERROR", f"Provider HTTP {error.code}. Check the companion's endpoint, key, model or quota."
        except (TimeoutError, URLError, OSError, HTTPException):
            return "ERROR", "Could not reach the provider or it timed out. Check the endpoint and try again."
        except (TypeError, KeyError, IndexError, ValueError, AttributeError):
            return "ERROR", "The provider response could not be read. Check the companion's endpoint and mode."


class Clipboard:
    UNICODE_TEXT = 13
    MOVEABLE = 2

    def __init__(self, window):
        self.window = window
        user = ctypes.WinDLL("user32", use_last_error=True)
        kernel = ctypes.WinDLL("kernel32", use_last_error=True)
        self.sequence = self.bind(user.GetClipboardSequenceNumber, wintypes.DWORD)
        self.open = self.bind(user.OpenClipboard, wintypes.BOOL, wintypes.HWND)
        self.close = self.bind(user.CloseClipboard, wintypes.BOOL)
        self.empty = self.bind(user.EmptyClipboard, wintypes.BOOL)
        self.get = self.bind(user.GetClipboardData, wintypes.HANDLE, wintypes.UINT)
        self.set = self.bind(user.SetClipboardData, wintypes.HANDLE, wintypes.UINT, wintypes.HANDLE)
        self.allocate = self.bind(kernel.GlobalAlloc, wintypes.HGLOBAL, wintypes.UINT, ctypes.c_size_t)
        self.size = self.bind(kernel.GlobalSize, ctypes.c_size_t, wintypes.HGLOBAL)
        self.lock = self.bind(kernel.GlobalLock, ctypes.c_void_p, wintypes.HGLOBAL)
        self.unlock = self.bind(kernel.GlobalUnlock, wintypes.BOOL, wintypes.HGLOBAL)
        self.free = self.bind(kernel.GlobalFree, wintypes.HGLOBAL, wintypes.HGLOBAL)

    @staticmethod
    def bind(function, result, *arguments):
        function.restype, function.argtypes = result, arguments
        return function

    @contextmanager
    def opened(self):
        if not self.open(self.window):
            raise BlockingIOError("Clipboard busy")
        try:
            yield
        finally:
            self.close()

    def read(self):
        handle = self.get(self.UNICODE_TEXT)
        if not handle:
            return ""
        address = self.lock(handle)
        if not address:
            raise BlockingIOError("Clipboard text busy")
        try:
            # Read at most one character beyond the largest matching packet.
            prefix = "MQAI1 ASK ".encode("utf-16-le")
            size = min(self.size(handle), (MAX_PACKET + 1) * 2)
            if size < len(prefix) or ctypes.string_at(address, len(prefix)) != prefix:
                return ""
            return ctypes.string_at(address, size).decode("utf-16-le", "replace").partition("\0")[0]
        finally:
            self.unlock(handle)

    def replace(self, original, reply):
        # Compare and write under the same lock to keep later clipboard copies.
        with self.opened():
            if self.read() != original:
                return False
            text = ctypes.create_unicode_buffer(reply)
            size = ctypes.sizeof(text)
            handle = self.allocate(self.MOVEABLE, size)
            if not handle:
                raise ctypes.WinError(ctypes.get_last_error())
            try:
                address = self.lock(handle)
                if not address:
                    raise ctypes.WinError(ctypes.get_last_error())
                try:
                    ctypes.memmove(address, text, size)
                finally:
                    self.unlock(handle)
                if not self.empty() or not self.set(self.UNICODE_TEXT, handle):
                    raise ctypes.WinError(ctypes.get_last_error())
                handle = None  # Windows owns the clipboard data now.
            finally:
                if handle:
                    self.free(handle)
            return True


class Bridge:
    def __init__(self, clipboard, provider):
        self.clipboard, self.provider = clipboard, provider
        self.seen = clipboard.sequence()
        self.replies = OrderedDict()

    def step(self):
        sequence = self.clipboard.sequence()
        if sequence == self.seen:
            return None
        with self.clipboard.opened():
            packet = self.clipboard.read()
        request = parse_prompt(packet)
        if not request:
            self.seen = sequence
            return None
        turn, messages = request
        if packet not in self.replies:
            state, answer = self.provider.ask(turn, messages)
            self.replies[packet] = reply_packet(turn, state, answer)
            if len(self.replies) > 16:
                self.replies.popitem(last=False)
        delivered = self.clipboard.replace(packet, self.replies[packet])
        self.seen = sequence
        return delivered


def config_object(value, name):
    if not isinstance(value, dict):
        raise ValueError(f"{name} must be a JSON object")
    return value


def env_value(name, environment):
    if not isinstance(name, str) or not ENV_NAME.fullmatch(name):
        raise ValueError("use an environment variable name for apiKeyEnv and headerEnv values")
    value = environment.get(name, "").strip()
    if not value:
        raise ValueError(f"set the {name} environment variable")
    return value


def provider_url(mode, *, endpoint=None, baseURL=None):
    if mode not in MODES:
        raise ValueError("mode must be chat, responses, messages or agent")
    if endpoint is not None:
        return parse_url(endpoint)
    if mode == "agent":
        raise ValueError("agent mode requires a full endpoint URL")
    default = ANTHROPIC_BASE if mode == "messages" else OPENAI_BASE
    base = parse_url(default if baseURL is None else baseURL)
    return base._replace(path=f"{base.path.rstrip('/')}/{ROUTES[mode]}")


def origin(url):
    return url.scheme, url.hostname, url.port or (443 if url.scheme == "https" else 80)


def provider_from_args(args, environment, prompt_key=getpass):
    settings = {}
    if args.config:
        try:
            settings = config_object(json.loads(args.config.read_text(encoding="utf-8-sig")), "config")
        except (OSError, UnicodeError, json.JSONDecodeError):
            raise ValueError("could not read the provider config as a UTF-8 JSON file") from None
    if not settings.keys() <= CONFIG_FIELDS:
        raise ValueError("unknown config field; see the AI Chat settings in README.md")
    if "baseURL" in settings and "endpoint" in settings:
        raise ValueError("set either baseURL or endpoint in the provider config")

    configured_mode = settings.get("mode", "chat")
    mode = args.mode or configured_mode
    address = {name: settings[name] for name in ("baseURL", "endpoint") if name in settings}
    if args.endpoint is not None or args.baseURL is not None:
        url = provider_url(mode, endpoint=args.endpoint, baseURL=args.baseURL)
    else:
        url = provider_url(mode, **address)
    if {"apiKeyEnv", "headers", "headerEnv"} & settings.keys():
        if origin(url) != origin(provider_url(configured_mode, **address)):
            raise ValueError("use a separate config to send different credentials or headers to another origin")

    model = args.model if args.model is not None else settings.get("model")
    if mode != "agent" and (not isinstance(model, str) or not model.strip()):
        raise ValueError(f"{mode} mode requires a model name")
    timeout = args.timeout if args.timeout is not None else settings.get("timeout", 90)
    if type(timeout) is not int or timeout < 1:
        raise ValueError("timeout must be a positive number of seconds")

    options = config_object(settings.get("requestOptions", {}), "requestOptions")
    if args.request_options is not None:
        try:
            options = options | config_object(json.loads(args.request_options), "--request-options")
        except json.JSONDecodeError:
            raise ValueError("--request-options must contain a JSON object") from None
    reserved = options.keys() & RESERVED_OPTIONS
    if reserved:
        raise ValueError(f"the companion sets these request fields: {', '.join(sorted(reserved))}")
    try:
        json.dumps(options, allow_nan=False)
    except ValueError:
        raise ValueError("requestOptions must contain finite JSON values") from None

    headers = {}
    for field in ("headers", "headerEnv"):
        for name, value in config_object(settings.get(field, {}), field).items():
            name = name.lower()
            if not HEADER_NAME.fullmatch(name) or name in RESERVED_HEADERS or name in headers:
                raise ValueError("custom header names must be valid, distinct and outside the HTTP transport headers")
            if field == "headerEnv":
                value = env_value(value, environment)
            if not isinstance(value, str) or not HEADER_VALUE.fullmatch(value):
                raise ValueError("custom headers must contain valid HTTP header text")
            headers[name] = value

    official_env = None
    if origin(url) == ("https", "api.openai.com", 443) and mode != "messages":
        official_env = "OPENAI_API_KEY"
    elif origin(url) == ("https", "api.anthropic.com", 443) and mode == "messages":
        official_env = "ANTHROPIC_API_KEY"
    key_env = args.apiKeyEnv if args.apiKeyEnv is not None else settings.get("apiKeyEnv")
    custom_auth = headers.keys() & {"authorization", "api-key", "x-api-key"}
    key = None
    if not args.ask_key:
        if key_env is not None:
            key = env_value(key_env, environment)
        elif not custom_auth:
            key = environment.get("MINIQOL_AI_API_KEY") or (environment.get(official_env) if official_env else None)
    if args.ask_key or (official_env and not (key or custom_auth)):
        key = prompt_key("API key: ").strip()
        if not key:
            raise ValueError("enter a key or set the API key environment variable")
    return Provider(url.geturl(), mode, model, key, timeout, headers=headers, options=options)


def argument_parser():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--config", type=Path, help="JSON provider settings file")
    parser.add_argument("--mode", choices=MODES,
                        help="API protocol: Chat Completions (default), Responses, Claude Messages, or a JSON agent")
    urls = parser.add_mutually_exclusive_group()
    urls.add_argument("--base-url", dest="baseURL", help="API base URL, including any /v1 or proxy path")
    urls.add_argument("--endpoint", help="full POST URL, including any required query parameters")
    parser.add_argument("--model", help="provider model ID")
    parser.add_argument("--ask-key", action="store_true", help="enter an API key privately at startup")
    parser.add_argument("--api-key-env", dest="apiKeyEnv", help="environment variable containing the provider key")
    parser.add_argument("--request-options", help="JSON object with additional model request fields")
    parser.add_argument("--timeout", type=int, help="provider timeout in seconds (default 90)")
    return parser


def main():
    parser = argument_parser()
    args = parser.parse_args()
    if os.name != "nt":
        parser.error("the clipboard companion requires Windows")
    try:
        provider = provider_from_args(args, os.environ)
    except ValueError as error:
        parser.error(str(error))
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    create_mutex = Clipboard.bind(kernel.CreateMutexW, wintypes.HANDLE, ctypes.c_void_p, wintypes.BOOL, wintypes.LPCWSTR)
    mutex = create_mutex(None, False, "Local\\MiniQoL.AIChat")
    if not mutex or ctypes.get_last_error() == 183:
        parser.error("close the other Mini QoL AI Chat companion first")

    import tkinter
    import winsound

    root = tkinter.Tk()
    root.withdraw()
    root.update_idletasks()
    bridge = Bridge(Clipboard(root.winfo_id()), provider)
    print(f"Mini QoL AI Chat is listening for copied prompts ({provider.hostname}, {provider.mode} mode).")
    print("Use /mqol ask in WoW. Press Ctrl+C in this console to stop.", flush=True)
    try:
        while True:
            root.update()
            try:
                delivered = bridge.step()
            except BlockingIOError:
                delivered = None
            if delivered:
                winsound.MessageBeep()
                print("Reply on clipboard. Paste it in WoW.", flush=True)
            elif delivered is False:
                print("Clipboard changed during the request. Copy that prompt again to recover its reply.", flush=True)
            time.sleep(0.25)
    except KeyboardInterrupt:
        print("Stopped Mini QoL AI Chat.")
    finally:
        root.destroy()
        Clipboard.bind(kernel.CloseHandle, wintypes.BOOL, wintypes.HANDLE)(mutex)


if __name__ == "__main__":
    main()
