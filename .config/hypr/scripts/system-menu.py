#!/usr/bin/env python3
"""System menu behind the Arch logo: help, lock, sleep, restart, shut down."""

import subprocess
from pathlib import Path

SCRIPTS = Path.home() / ".config/hypr/scripts"
ITEMS = [
    ("Settings and shortcuts", "preferences-system-symbolic", [str(SCRIPTS / "help.py")]),
    ("Lock", "system-lock-screen-symbolic", ["sh", "-c", "pidof hyprlock || hyprlock"]),
    ("Sleep", "system-suspend-symbolic", ["systemctl", "suspend"]),
    ("Restart", "system-reboot-symbolic", ["systemctl", "reboot"]),
    ("Shut down", "system-shutdown-symbolic", ["systemctl", "poweroff"]),
    ("Log out", "system-log-out-symbolic", ["hyprctl", "dispatch", "hl.dsp.exit()"]),
]
THEME = """
window { location: north west; anchor: north west; x-offset: 8px; y-offset: 4px;
         width: 260px; border-radius: 14px; }
mainbox { children: [ listview ]; padding: 6px; }
listview { lines: 6; }
element { padding: 7px 10px; border-radius: 9px; }
element-icon { size: 20px; }
"""


def main():
    rows = "\n".join(f"{name}\0icon\x1f{icon}" for name, icon, _ in ITEMS)
    choice = subprocess.run(
        ["rofi", "-dmenu", "-show-icons", "-format", "i", "-hover-select",
         "-me-select-entry", "", "-me-accept-entry", "MousePrimary", "-theme-str", THEME],
        input=rows, capture_output=True, text=True, check=False).stdout.strip()
    if choice.isdigit():
        subprocess.Popen(ITEMS[int(choice)][2], start_new_session=True)


if __name__ == "__main__":
    main()
