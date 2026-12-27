#!/usr/bin/env bash
# Change volume or brightness, then show the level at the top of the screen.
set -uo pipefail

show() {
    command -v swayosd-client >/dev/null || return 0
    swayosd-client --custom-icon "$1" --custom-progress "$2" --custom-progress-text "$3"
}

fraction() { awk -v value="$1" 'BEGIN { printf "%.2f", value / 100 }'; }

volume() {
    local target=$1 name=$2 icon=$3 state level
    state=$(wpctl get-volume "$target")
    level=$(awk '{ printf "%d", $2 * 100 + 0.5 }' <<< "$state")
    if [[ "$state" == *MUTED* ]]; then
        show "$icon-muted-symbolic" 0 "$name muted"
    else
        show "$icon-high-symbolic" "$(fraction "$level")" "$name $level"
    fi
}

case "${1:-} ${2:-}" in
    "volume up")   wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ ;;
    "volume down") wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- ;;
    "volume mute") wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle ;;
    "mic mute")    wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle ;;
    "brightness up")   brightnessctl -q -e4 -n2 set 5%+ ;;
    "brightness down") brightnessctl -q -e4 -n2 set 5%- ;;
    *) echo "Usage: ${0##*/} volume up|down|mute, mic mute, brightness up|down" >&2; exit 2 ;;
esac

case "$1" in
    volume) volume @DEFAULT_AUDIO_SINK@ Volume audio-volume ;;
    mic)    volume @DEFAULT_AUDIO_SOURCE@ Microphone microphone-sensitivity ;;
    brightness)
        level=$(brightnessctl -e4 -m | cut -d, -f4 | tr -d %)
        show display-brightness-symbolic "$(fraction "$level")" "Brightness $level"
        ;;
esac
