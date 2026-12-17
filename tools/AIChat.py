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
import re
import time
from urllib.error import HTTPError, URLError
from urllib.parse import quote, unquote_to_bytes, urlsplit
from urllib.request import HTTPRedirectHandler, Request, build_opener


OPENAI_URL = "https://api.openai.com/v1/chat/completions"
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


class Provider:
    def __init__(self, endpoint, mode, model, key, timeout):
        self.endpoint, self.mode, self.model = endpoint, mode, model
        self.headers = {"Content-Type": "application/json", "Accept": "application/json"}
        if key:
            self.headers["Authorization"] = f"Bearer {key}"
        self.timeout = timeout
        self.opener = build_opener(NoRedirect())

    def ask(self, turn, messages):
        payload = {"messages": messages}
        if self.mode == "agent":
            payload["request_id"] = turn
        else:
            payload.update(model=self.model, stream=False)
        request = Request(self.endpoint, json.dumps(payload).encode("utf-8"), self.headers, method="POST")
        try:
            with self.opener.open(request, timeout=self.timeout) as response:
                body = response.read(MAX_HTTP_BODY + 1)
            if len(body) > MAX_HTTP_BODY:
                return "ERROR", "The provider response was too large. Ask for a shorter answer."
            result = json.loads(body)
            if self.mode == "agent":
                answer = result["reply"]
            else:
                message = result["choices"][0]["message"]
                answer = message["content"] or message.get("refusal")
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
        except (TypeError, KeyError, IndexError, ValueError):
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("chat", "agent"), default="chat",
                        help="OpenAI-compatible Chat Completions or a custom JSON agent")
    parser.add_argument("--endpoint", help="full POST URL (defaults to OpenAI in chat mode)")
    parser.add_argument("--model", help="provider model name for chat mode")
    parser.add_argument("--ask-key", action="store_true", help="enter an API key privately at startup")
    parser.add_argument("--timeout", type=int, default=90, help="provider timeout in seconds")
    args = parser.parse_args()
    if os.name != "nt":
        parser.error("the clipboard companion requires Windows")
    if args.mode == "chat" and not args.model:
        parser.error("chat mode requires --model")
    if args.mode == "agent" and not args.endpoint:
        parser.error("agent mode requires --endpoint")
    if args.timeout < 1:
        parser.error("--timeout must be positive")
    endpoint = args.endpoint or OPENAI_URL
    try:
        url = urlsplit(endpoint)
        if url.scheme not in ("http", "https") or not url.hostname or url.username or url.password or url.fragment:
            raise ValueError
    except ValueError:
        parser.error("use a full HTTP(S) endpoint URL without embedded credentials or fragments")
    kernel = ctypes.WinDLL("kernel32", use_last_error=True)
    create_mutex = Clipboard.bind(kernel.CreateMutexW, wintypes.HANDLE, ctypes.c_void_p, wintypes.BOOL, wintypes.LPCWSTR)
    mutex = create_mutex(None, False, "Local\\MiniQoL.AIChat")
    if not mutex or ctypes.get_last_error() == 183:
        parser.error("close the other Mini QoL AI Chat companion first")
    openai = url.scheme == "https" and url.netloc.lower() == "api.openai.com"
    key = os.environ.get("MINIQOL_AI_API_KEY") or (os.environ.get("OPENAI_API_KEY") if openai else None)
    if args.ask_key or (openai and not key):
        key = getpass("API key: ").strip()
        if not key:
            parser.error("enter a key or set the API key environment variable")
    if key and url.scheme != "https" and url.hostname not in ("127.0.0.1", "localhost", "::1"):
        parser.error("use HTTPS when sending a key to a remote endpoint")

    import tkinter
    import winsound

    root = tkinter.Tk()
    root.withdraw()
    root.update_idletasks()
    bridge = Bridge(Clipboard(root.winfo_id()), Provider(endpoint, args.mode, args.model, key, args.timeout))
    print(f"Mini QoL AI Chat is listening for copied prompts ({url.hostname}, {args.mode} mode).")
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
