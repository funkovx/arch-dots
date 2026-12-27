#!/bin/bash
set -e

DOTFILES_DIR=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
CONFIG_DIR="$HOME/.config"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles"

log()  { echo "  $*"; }
info() { echo; echo "▸ $*"; }

cd "$DOTFILES_DIR"
if [[ "${1:-}" != --after-pull ]]; then
    info "Pulling from GitHub..."
    # Applications write into linked configs. Set those edits aside instead of
    # failing on them.
    if [[ -n "$(git status --porcelain --untracked-files=no)" ]]; then
        git stash push --message "sync.sh $(date +%F_%H-%M)"
        log "Local edits stashed. See them: git stash show -p; restore: git stash pop"
    fi
    git pull --ff-only
    # Continue with the version that was just pulled.
    exec "$DOTFILES_DIR/sync.sh" --after-pull
fi

source "$DOTFILES_DIR/lib/install-common.sh"
source "$DOTFILES_DIR/lib/packages.sh"

profile=2
[[ ! -r "$STATE_DIR/profile" ]] || profile=$(cat "$STATE_DIR/profile")
packages=("${PKG_MINIMAL[@]}")
[[ "$profile" == 1 ]] || packages+=("${PKG_EXTENDED[@]}")

# pacman -T prints the dependencies that are not installed.
mapfile -t missing < <(pacman -T "${packages[@]}" || true)
if (( ${#missing[@]} )); then
    info "Installing missing packages: ${missing[*]}"
    # Arch does not support partial upgrades, so new packages come with -Syu.
    sudo pacman -Syu --needed "${missing[@]}"
fi

info "Relinking configs..."
link_shell
[[ "$profile" == 1 ]] || link_configs
configure_zsh

info "Reloading Hyprland..."
if command -v hyprctl >/dev/null && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    hyprctl reload config-only
fi

echo
echo "Sync complete. Log out and back in to restart the bar and services."
