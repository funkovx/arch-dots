#!/usr/bin/env python3
"""Searchable settings and keyboard shortcuts, opened with Super+comma."""

import json
import subprocess
from html import escape
from pathlib import Path

PANEL = str(Path.home() / ".config/waybar/scripts/quick-settings.py")
SETTINGS = [
    ("Quick settings", [PANEL]),
    ("Wi-Fi", [PANEL, "wifi"]),
    ("Bluetooth", [PANEL, "bluetooth"]),
    ("Sound", [PANEL, "sound"]),
    ("Brightness", [PANEL, "brightness"]),
    ("Power mode", [PANEL, "power"]),
    ("Clipboard history", [str(Path(__file__).with_name("clipboard.py"))]),
    ("Lock, sleep, shut down", [str(Path(__file__).with_name("system-menu.py"))]),
    ("Notifications", ["swaync-client", "-t", "-sw"]),
    ("Why is the screen not turning off?", ["kitty", "--hold", str(Path.home() / ".local/bin/why-awake")]),
]
MODIFIERS = ((64, "Super"), (4, "Ctrl"), (8, "Alt"), (1, "Shift"))
KEYS = {"comma": ",", "slash": "/", "mouse:272": "Left drag", "mouse:273": "Right drag"}


def shortcut(bind):
    parts = [name for bit, name in MODIFIERS if bind.get("modmask", 0) & bit]
    key = bind.get("key", "")
    parts.append(KEYS.get(key, key.upper() if len(key) == 1 else key))
    return " + ".join(parts)


def rows(binds):
    """Described binds only; media keys need no explanation."""
    return [(bind["description"], shortcut(bind)) for bind in binds
            if bind.get("description") and not bind.get("key", "").startswith("XF86")]


def line(title, note):
    return f"{escape(title)}  <span alpha='55%'>{escape(note)}</span>"


def main():
    result = subprocess.run(["hyprctl", "binds", "-j"], capture_output=True, text=True, check=False)
    try:
        binds = json.loads(result.stdout)
    except ValueError:
        binds = []
    entries = [line(title, "Settings") for title, _ in SETTINGS]
    entries += [line(*row) for row in rows(binds)]
    choice = subprocess.run(
        ["rofi", "-dmenu", "-i", "-markup-rows", "-no-show-icons", "-format", "i",
         "-theme-str", 'entry { placeholder: "Search settings and shortcuts"; } listview { lines: 12; }'],
        input="\n".join(entries), capture_output=True, text=True, check=False).stdout.strip()
    if choice.isdigit() and int(choice) < len(SETTINGS):
        subprocess.Popen(SETTINGS[int(choice)][1], start_new_session=True)


if __name__ == "__main__":
    main()
