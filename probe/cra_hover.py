#!/usr/bin/env python3
"""Read-only macOS check for Cra favorite previews during Mission Control.

Run python3 cra_hover.py, then hover a favorite in Cra, wait for its card
and swipe up slowly. Keep Mission Control open for two seconds. No clicks,
screenshots, window titles, files or network requests are needed.
"""
import argparse
import ctypes as c
import platform
import plistlib
import time


class WindowList:
    """Read the public, on-screen window list in screen points (top left origin)."""

    def __init__(self):
        cg = c.CDLL("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics")
        cf = c.CDLL("/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
        ptr = c.c_void_p
        self.copy = cg.CGWindowListCopyWindowInfo
        self.copy.argtypes = [c.c_uint32, c.c_uint32]
        self.copy.restype = ptr
        self.serialize = cf.CFPropertyListCreateData
        self.serialize.argtypes = [ptr, ptr, c.c_long, c.c_ulong, ptr]
        self.serialize.restype = ptr
        self.bytes = cf.CFDataGetBytePtr
        self.bytes.argtypes = [ptr]
        self.bytes.restype = ptr
        self.size = cf.CFDataGetLength
        self.size.argtypes = [ptr]
        self.size.restype = c.c_long
        self.release = cf.CFRelease
        self.release.argtypes = [ptr]
        self.release.restype = None

    def read(self):
        windows = self.copy(1 | 16, 0)  # on screen, excluding desktop elements
        if not windows:
            raise RuntimeError("WindowServer unavailable")
        try:
            data = self.serialize(None, windows, 200, 0, None)  # binary plist
            if not data:
                raise RuntimeError("Unable to read window metadata")
            try:
                return plistlib.loads(c.string_at(self.bytes(data), self.size(data)))
            finally:
                self.release(data)
        finally:
            self.release(windows)


def snapshot(windows, pid=None):
    # Same layers as CraCore WindowCoverage.missionControlShowing. App Exposé
    # can produce the same indicators, so use only the upward gesture here.
    mc = False
    cra = {}
    for w in windows:
        owner, layer = w.get("kCGWindowOwnerName"), w["kCGWindowLayer"]
        bounds = w["kCGWindowBounds"]
        rect = tuple(round(bounds[key], 1) for key in ("X", "Y", "Width", "Height"))
        x, y, width, height = rect
        if (owner == "Dock" and layer == 18 or owner == "WindowManager" and layer in (19, 1500)):
            mc |= width >= 400 and height >= 300
        ours = owner == "Cra" if pid is None else w["kCGWindowOwnerPID"] == pid
        if ours and w.get("kCGWindowAlpha", 1) > 0.01:
            cra[w["kCGWindowNumber"]] = (layer, rect)
    return mc, cra


def identify(cra, main_id=None):
    # The card is 238 or 240 pt wide with 24 pt on each side for the shadow.
    # Pick the frontmost containing browser window, ahead of its drawn shadow.
    # Once attached to the browser a panel can be listed at its parent's level.
    cards = [(i, r) for i, (level, r) in cra.items()
             if level in (0, 3) and 285 <= r[2] <= 289 and 70 <= r[3] <= 320]
    if len(cards) != 1:
        return None
    card, (cx, cy, _, _) = cards[0]
    for i, (level, (x, y, width, height)) in cra.items():
        if main_id is not None and i != main_id:
            continue
        if level == 0 and width > 400 and height > 300 and x <= cx+24 <= x+width and y <= cy+24 <= y+height:
            return i, card
    return None


def observe(source, seconds, pid=None, main_id=None):
    start = time.monotonic()
    previous = None
    last_listing = None
    locked = None
    seen_mc = False
    samples = []
    smallest = 1.0
    while time.monotonic() - start < seconds:
        mc, windows = snapshot(source.read(), pid)
        now = time.monotonic() - start
        if not locked and (mc, windows) != last_listing:
            print(f"{now:6.3f}s MC={int(mc)} Cra windows (layer, bounds) {windows}", flush=True)
            last_listing = (mc, windows)
        if locked is None and not mc:
            ids = identify(windows, main_id)
            if ids:
                main, card = ids
                base, panel = windows[main][1], windows[card][1]
                locked = ids
                print(f"Tracking browser #{main}, preview #{card}", flush=True)
        if locked is not None:
            current = windows.get(main, (None, None))[1]
            popup = windows.get(card, (None, None))[1]
            state = (mc, current, popup)
            if state != previous:
                print(f"{now:6.3f}s MC={int(mc)} browser={current} preview={popup}", flush=True)
                previous = state
            seen_mc |= mc
            scale = current[2] / base[2] if current else 1.0
            stationary = bool(popup and max(abs(a-b) for a, b in zip(popup, panel)) <= 2)
            samples.append((now, mc, scale, stationary))
            if seen_mc and not mc:
                break
        time.sleep(0.015)
    if not locked:
        print("Inconclusive. No unique Cra preview and browser pair detected.")
    elif not seen_mc:
        print("Inconclusive. No Mission Control indicator detected.")
    else:
        # The Dock's indicator may first appear well into the animation.
        onset = next(t for t, mc, _, _ in samples if mc)
        since, longest = None, 0.0
        for t, mc, scale, stationary in samples:
            if t < onset - 1.25 or (not mc and t > onset):
                continue
            smallest = min(smallest, scale)
            if stationary and scale < 0.95:
                if since is None:
                    since = t
                longest = max(longest, t - since)
            else:
                since = None
        if smallest >= 0.95:
            print("Inconclusive. No browser shrink measured.")
            return
        print(f"Smallest browser width during entry/overview: {smallest:.1%}. "
              f"Longest observed stationary preview during shrink: {longest:.3f}s.")
        print("Window metadata cannot establish pixel visibility. Check the screen as well.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seconds", type=float, default=20)
    parser.add_argument("--pid", type=int)
    parser.add_argument("--main-id", type=int)
    args = parser.parse_args()
    if platform.system() != "Darwin":
        parser.error("Requires a logged-in macOS desktop.")
    print(f"macOS {platform.mac_ver()[0]}. Hover a Cra favorite, then swipe up and hold for 2 s.", flush=True)
    observe(WindowList(), args.seconds, args.pid, args.main_id)
