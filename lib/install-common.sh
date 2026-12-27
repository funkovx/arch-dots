#!/usr/bin/env bash
# Preserve existing local files and skip identical symlinks.

safe_link() {
    local src=$1 dest=$2 backup
    [[ -e "$src" ]] || return 0
    mkdir -p "$(dirname -- "$dest")"
    if [[ -L "$dest" && "$(readlink -f -- "$dest")" == "$(readlink -f -- "$src")" ]]; then
        return 0
    fi
    if [[ -e "$dest" || -L "$dest" ]]; then
        mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/backups"
        backup=$(mktemp -d "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/backups/config.XXXXXX")
        mv -- "$dest" "$backup/$(basename -- "$dest")"
        echo "  Existing config saved: $backup"
    fi
    ln -s -- "$src" "$dest"
    echo "  $dest → $src"
}

link_shell() {
    safe_link "$DOTFILES_DIR/.config/night-led" "$CONFIG_DIR/night-led"
}

# Replace the Powerlevel10k prompt with Night LED. Lines are commented out, not
# deleted, and the first run keeps a copy of the file. Aliases stay untouched.
configure_zsh() {
    local rc="$HOME/.zshrc" backup
    [[ -f "$rc" ]] || return 0
    if ! grep -q 'night-led.zsh' "$rc"; then
        mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/backups"
        backup=$(mktemp -d "${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/backups/zshrc.XXXXXX")
        cp -L -- "$rc" "$backup/.zshrc"
        echo "  Previous .zshrc saved: $backup"
        sed -i --follow-symlinks -E \
            -e 's/^ZSH_THEME=.*/ZSH_THEME=""/' \
            -e '/^if .*p10k-instant-prompt/,/^fi/ s/^/# /' \
            -e 's/^([^#].*(p10k\.zsh|powerlevel10k\.zsh-theme).*)$/# \1/' "$rc"
        cat >> "$rc" <<'EOF'

# night-led: prompt and black hole
[[ -r /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh ]] &&
  source /usr/share/zsh/plugins/zsh-autosuggestions/zsh-autosuggestions.zsh
[[ -r ~/.config/night-led/night-led.zsh ]] && source ~/.config/night-led/night-led.zsh
EOF
    fi
}

link_configs() {
    local folder file
    for folder in hypr kitty waybar gtk-3.0 autostart rofi swayosd swaync; do
        safe_link "$DOTFILES_DIR/.config/$folder" "$CONFIG_DIR/$folder"
    done
    for file in arkrc dolphinrc kdeglobals kiorc trashrc mimeapps.list libinput-gestures.conf; do
        safe_link "$DOTFILES_DIR/.config/$file" "$CONFIG_DIR/$file"
    done
    safe_link "$DOTFILES_DIR/bin/lock-screen" "$HOME/.local/bin/lock-screen"
    safe_link "$DOTFILES_DIR/bin/why-awake" "$HOME/.local/bin/why-awake"
    safe_link "$DOTFILES_DIR/.local/share/dolphin/view_properties/global/.directory" \
        "$HOME/.local/share/dolphin/view_properties/global/.directory"
}
