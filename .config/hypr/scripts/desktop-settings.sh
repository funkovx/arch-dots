#!/usr/bin/env bash
# Settings that GNOME applications and portals read from dconf.
set -uo pipefail

ui() { gsettings set org.gnome.desktop.interface "$1" "$2" 2>/dev/null || true; }
files() { gsettings set org.gnome.nautilus."$1" "$2" "$3" 2>/dev/null || true; }

ui color-scheme prefer-dark
ui accent-color slate
ui gtk-theme adw-gtk3-dark
ui icon-theme NightLED
ui font-name "Inter 10.5"
ui document-font-name "Inter 10.5"
ui monospace-font-name "JetBrainsMono Nerd Font 10.5"
ui font-antialiasing grayscale
ui font-hinting none
gsettings set org.gnome.desktop.wm.preferences button-layout ":close" 2>/dev/null || true
files preferences default-folder-viewer list-view
files preferences show-create-link true
files list-view use-tree-view true
