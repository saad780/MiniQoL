"""Native Windows notification area for the MiniQoL auction watcher."""
import ctypes as ct
from ctypes import wintypes as w
import logging
import os
import struct
import time

TITLE = "MiniQoL Auction Sync"
WM_ICON, WM_STATUS = 0x8001, 0x8002
WM_CLOSE, WM_DESTROY, WM_TIMER = 0x10, 2, 0x113
NIN_SELECT, NIN_KEYSELECT, WM_CONTEXTMENU = 0x400, 0x401, 0x7B
NIM_ADD, NIM_MODIFY, NIM_DELETE, NIM_SETFOCUS, NIM_SETVERSION = range(5)
REFRESH, LOG, EXIT = 1, 2, 3
COLORS = {"idle": 0xA3B4C5, "active": 0x49DF87, "syncing": 0x43C5FF, "error": 0xFF694D}

user = ct.WinDLL("user32", use_last_error=True)
shell = ct.WinDLL("shell32", use_last_error=True)
kernel = ct.WinDLL("kernel32", use_last_error=True)
WindowProc = ct.WINFUNCTYPE(ct.c_ssize_t, w.HWND, w.UINT, w.WPARAM, w.LPARAM)


class WindowClass(ct.Structure):
    _fields_ = [("style", w.UINT), ("proc", WindowProc), ("class_extra", ct.c_int),
                ("window_extra", ct.c_int), ("instance", w.HINSTANCE), ("icon", w.HICON),
                ("cursor", w.HANDLE), ("background", w.HBRUSH), ("menu", w.LPCWSTR), ("name", w.LPCWSTR)]


class NotifyIcon(ct.Structure):
    _fields_ = [("size", w.DWORD), ("window", w.HWND), ("id", w.UINT), ("flags", w.UINT),
                ("callback", w.UINT), ("icon", w.HICON), ("tip", w.WCHAR * 128),
                ("state", w.DWORD), ("mask", w.DWORD), ("info", w.WCHAR * 256),
                ("version", w.UINT), ("title", w.WCHAR * 64), ("info_flags", w.DWORD),
                ("guid", ct.c_byte * 16), ("balloon_icon", w.HICON)]


def bind(dll, name, result, *args):
    fn = getattr(dll, name)
    fn.argtypes, fn.restype = args, result
    return fn


# Give every handle and window message pointer-width arguments on 64-bit Windows.
bind(kernel, "GetModuleHandleW", w.HINSTANCE, w.LPCWSTR)
bind(shell, "Shell_NotifyIconW", w.BOOL, w.DWORD, ct.POINTER(NotifyIcon))
bind(user, "RegisterClassW", w.ATOM, ct.POINTER(WindowClass))
bind(user, "UnregisterClassW", w.BOOL, w.LPCWSTR, w.HINSTANCE)
bind(user, "RegisterWindowMessageW", w.UINT, w.LPCWSTR)
bind(user, "CreateWindowExW", w.HWND, w.DWORD, w.LPCWSTR, w.LPCWSTR, w.DWORD, ct.c_int, ct.c_int,
     ct.c_int, ct.c_int, w.HWND, w.HMENU, w.HINSTANCE, w.LPVOID)
bind(user, "DefWindowProcW", ct.c_ssize_t, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
bind(user, "PostMessageW", w.BOOL, w.HWND, w.UINT, w.WPARAM, w.LPARAM)
bind(user, "GetMessageW", ct.c_int, ct.POINTER(w.MSG), w.HWND, w.UINT, w.UINT)
bind(user, "DispatchMessageW", ct.c_ssize_t, ct.POINTER(w.MSG))
bind(user, "TranslateMessage", w.BOOL, ct.POINTER(w.MSG))
bind(user, "PostQuitMessage", None, ct.c_int)
bind(user, "DestroyWindow", w.BOOL, w.HWND)
bind(user, "SetTimer", ct.c_size_t, w.HWND, ct.c_size_t, w.UINT, w.LPVOID)
bind(user, "KillTimer", w.BOOL, w.HWND, ct.c_size_t)
bind(user, "GetSystemMetrics", ct.c_int, ct.c_int)
bind(user, "CreateIconFromResourceEx", w.HICON, w.LPCVOID, w.DWORD, w.BOOL, w.DWORD, ct.c_int, ct.c_int, w.UINT)
bind(user, "DestroyIcon", w.BOOL, w.HICON)
bind(user, "LoadIconW", w.HICON, w.HINSTANCE, w.LPVOID)
bind(user, "CreatePopupMenu", w.HMENU)
bind(user, "AppendMenuW", w.BOOL, w.HMENU, w.UINT, ct.c_size_t, w.LPCWSTR)
bind(user, "TrackPopupMenu", w.UINT, w.HMENU, w.UINT, ct.c_int, ct.c_int, ct.c_int, w.HWND, w.LPVOID)
bind(user, "DestroyMenu", w.BOOL, w.HMENU)
bind(user, "SetForegroundWindow", w.BOOL, w.HWND)
bind(user, "GetCursorPos", w.BOOL, ct.POINTER(w.POINT))


def make_icon(logo, color):
    # MiniQoL's 64x64 TGA is already bottom-up BGRA, the same as a Windows
    # icon bitmap. Draw a small bordered state indicator in the lower left.
    if len(logo) != 18 + 64 * 64 * 4 or logo[:3] != b"\0\0\2" or logo[12:18] != b"@\0@\0 \x08":
        raise ValueError("Unsupported MiniQoL logo format")
    pixels = bytearray(logo[18:])
    for y in range(24):
        for x in range(24):
            d = (x - 12) ** 2 + (y - 12) ** 2
            if d <= 121:
                struct.pack_into("<I", pixels, 4 * (64 * y + x), 0xFF000000 | (color if d <= 81 else 0x12181E))
    header = struct.pack("<IiiHHIIiiII", 40, 64, 128, 1, 32, 0, len(pixels), 0, 0, 0, 0)
    bitmap = header + pixels + bytes(64 * 8)  # 1-bit AND mask
    side = user.GetSystemMetrics(49) or 16  # SM_CXSMICON
    icon = user.CreateIconFromResourceEx(bitmap, len(bitmap), True, 0x30000, side, side, 0)
    if not icon:
        raise ct.WinError(ct.get_last_error())
    return icon


def stamp(timestamp):
    return time.strftime("%b %d, %I:%M %p", time.localtime(timestamp)) if timestamp else "Never"


class Tray:
    def __init__(self, watcher):
        self.watcher = watcher
        self.title = f"{TITLE} ({watcher.region.upper()})"
        self.icons = {}
        self.visible = self.modern = False
        self.restart = user.RegisterWindowMessageW("TaskbarCreated")
        self.cls = WindowClass(proc=WindowProc(self.dispatch), instance=kernel.GetModuleHandleW(None),
                               name="MiniQoL.AuctionSync")
        if not user.RegisterClassW(ct.byref(self.cls)):
            raise ct.WinError(ct.get_last_error())
        # A hidden top-level window receives Explorer's TaskbarCreated broadcast.
        self.window = user.CreateWindowExW(0x80, self.cls.name, self.title, 0x80000000, 0, 0, 0, 0,
                                           None, None, self.cls.instance, None)
        if not self.window:
            error = ct.WinError(ct.get_last_error())
            user.UnregisterClassW(self.cls.name, self.cls.instance)
            raise error
        # NIF_MESSAGE | NIF_ICON | NIF_TIP | NIF_SHOWTIP
        self.data = NotifyIcon(size=ct.sizeof(NotifyIcon), window=self.window, id=1, flags=0x87, callback=WM_ICON)
        try:
            logo = (watcher.target / "Media" / "Logo.tga").read_bytes()
            for kind, color in COLORS.items():
                self.icons[kind] = make_icon(logo, color)
        except (OSError, ValueError):
            logging.warning("Using the Windows fallback icon", exc_info=True)
        watcher.notify = lambda: user.PostMessageW(self.window, WM_STATUS, 0, 0)
        self.update()

    def notify(self, operation):
        return shell.Shell_NotifyIconW(operation, ct.byref(self.data))

    def update(self):
        status = self.watcher.status
        self.data.icon = self.icons.get(status.kind) or user.LoadIconW(None, 32512)
        tip = f"{self.title}\n{status.message}\nLast update  {stamp(status.updated)}"
        if status.checked:
            tip += f"\nLast check  {stamp(status.checked)}"
        self.data.tip = tip[:127]
        if self.visible and self.notify(NIM_MODIFY):
            return
        self.visible = bool(self.notify(NIM_ADD) or self.notify(NIM_MODIFY))
        if self.visible:
            user.KillTimer(self.window, 1)
            self.data.version = 4
            self.modern = bool(self.notify(NIM_SETVERSION))
            logging.info("Tray icon registered (%s)", status.message)
        else:
            # Explorer may still be starting at sign-in.
            user.SetTimer(self.window, 1, 5000, None)

    def menu(self, point):
        status = self.watcher.status
        menu = user.CreatePopupMenu()
        if not menu:
            return
        try:
            for line in (self.title, status.message, "Last update  " + stamp(status.updated),
                         "Last check  " + stamp(status.checked)):
                user.AppendMenuW(menu, 1, 0, line)
            if status.next_check:
                user.AppendMenuW(menu, 1, 0, "Next check  " + stamp(status.next_check))
            user.AppendMenuW(menu, 0x800, 0, None)
            user.AppendMenuW(menu, int(status.kind == "syncing"), REFRESH, "&Refresh now")
            user.AppendMenuW(menu, 0, LOG, "View &log")
            user.AppendMenuW(menu, 0x800, 0, None)
            user.AppendMenuW(menu, 0, EXIT, "E&xit")
            user.SetForegroundWindow(self.window)
            # TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON
            choice = user.TrackPopupMenu(menu, 0x182, point.x, point.y, 0, self.window, None)
        finally:
            user.DestroyMenu(menu)
            user.PostMessageW(self.window, 0, 0, 0)
            self.notify(NIM_SETFOCUS)
        if choice == REFRESH:
            self.watcher.refresh_now()
        elif choice == LOG:
            os.startfile(self.watcher.cache_file.with_name("sync.log"))
        elif choice == EXIT:
            user.PostMessageW(self.window, WM_CLOSE, 0, 0)

    def dispatch(self, window, msg, wp, lp):
        try:
            if msg == WM_ICON:
                event = lp & 0xFFFF
                if self.modern and event in (NIN_SELECT, NIN_KEYSELECT, WM_CONTEXTMENU):
                    point = w.POINT(ct.c_short(wp).value, ct.c_short(wp >> 16).value)
                    if point.x == point.y and point.x in (-1, 0):
                        user.GetCursorPos(ct.byref(point))
                    self.menu(point)
                elif not self.modern and event in (0x202, 0x205):  # left or right mouse up
                    point = w.POINT()
                    user.GetCursorPos(ct.byref(point))
                    self.menu(point)
            elif msg == self.restart and self.restart:
                self.visible = False
                self.update()
            elif msg == WM_STATUS or (msg == WM_TIMER and wp == 1):
                self.update()
            elif msg == WM_CLOSE:
                user.DestroyWindow(window)
            elif msg == WM_DESTROY:
                self.watcher.stop()
                self.notify(NIM_DELETE)
                user.PostQuitMessage(0)
            else:
                return user.DefWindowProcW(window, msg, wp, lp)
        except Exception:
            logging.exception("Tray message failed")
        return 0

    def run(self):
        msg = w.MSG()
        try:
            while user.GetMessageW(ct.byref(msg), None, 0, 0) > 0:
                user.TranslateMessage(ct.byref(msg))
                user.DispatchMessageW(ct.byref(msg))
        finally:
            self.watcher.notify = lambda: None
            for icon in self.icons.values():
                user.DestroyIcon(icon)
            user.UnregisterClassW(self.cls.name, self.cls.instance)
