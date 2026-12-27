#!/usr/bin/env python3
"""Clipboard history in the app drawer: text, links and image thumbnails."""

import re
import subprocess
from html import escape
from pathlib import Path

THUMBNAILS = Path.home() / ".cache/cliphist/thumbnails"
IMAGE = re.compile(r"\[\[ ?binary data (?P<size>.+?) (?P<kind>png|jpe?g|bmp|gif|webp) (?P<area>\d+x\d+) ?\]\]")
DELETE, CLEAR = 10, 11


def cliphist(*args, stdin=None):
    return subprocess.run(["cliphist", *args], input=stdin, capture_output=True, check=False).stdout


def row(entry):
    """One rofi row: text plus an icon, with markup escaped."""
    number, _, preview = entry.partition("\t")
    image = IMAGE.search(preview)
    if image:
        THUMBNAILS.mkdir(parents=True, exist_ok=True)
        path = THUMBNAILS / f"{number}.{image['kind']}"
        if not path.exists():
            path.write_bytes(cliphist("decode", stdin=entry.encode()))
        return f"Image  <span alpha='55%'>{image['area']} · {image['size']}</span>", str(path)
    icon = "web-browser-symbolic" if re.match(r"\s*https?://\S+\s*$", preview) else "text-x-generic-symbolic"
    return escape(" ".join(preview.split())), icon


def prune(entries):
    """Drop thumbnails of entries that left the history."""
    known = {entry.partition("\t")[0] for entry in entries}
    for path in THUMBNAILS.glob("*"):
        if path.stem not in known:
            path.unlink(missing_ok=True)


def main():
    while True:
        entries = [line for line in cliphist("list").decode(errors="replace").splitlines() if line]
        prune(entries)
        rows = b"\n".join(f"{text}\0icon\x1f{icon}".encode() for text, icon in map(row, entries[:200]))
        result = subprocess.run(
            ["rofi", "-dmenu", "-i", "-markup-rows", "-show-icons", "-format", "i",
             "-kb-delete-entry", "", "-kb-custom-1", "Shift+Delete", "-kb-custom-2", "Control+Shift+Delete",
             "-mesg", "Enter copies  ·  Shift+Delete removes  ·  Ctrl+Shift+Delete clears all",
             "-theme-str", 'entry { placeholder: "Search clipboard"; }'],
            input=rows, capture_output=True, check=False)
        if result.returncode == CLEAR:
            cliphist("wipe")
            return
        choice = result.stdout.decode().strip()
        if not choice.isdigit() or int(choice) >= len(entries):
            return
        entry = entries[int(choice)].encode()
        if result.returncode == DELETE:
            cliphist("delete", stdin=entry)
            continue
        if result.returncode == 0:
            subprocess.run(["wl-copy"], input=cliphist("decode", stdin=entry), check=False)
        return


if __name__ == "__main__":
    main()
