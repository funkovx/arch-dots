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

# Papirus with grey folders. A small theme of links on top of the packaged one,
# so package updates never overwrite it.
build_icon_theme() {
    local source=/usr/share/icons/Papirus target size link name
    target="${XDG_DATA_HOME:-$HOME/.local/share}/icons/NightLED"
    [[ -d "$source" ]] || return 0
    rm -rf -- "$target"
    mkdir -p "$target"
    {
        echo "[Icon Theme]"
        echo "Name=NightLED"
        echo "Inherits=Papirus-Dark,Adwaita,hicolor"
        echo "Directories=22x22/places,24x24/places,32x32/places,48x48/places,64x64/places"
        for size in 22 24 32 48 64; do
            printf '\n[%sx%s/places]\nContext=Places\nSize=%s\nType=%s\n' "$size" "$size" "$size" \
                "$([[ $size == 64 ]] && echo Scalable || echo Fixed)"
            [[ $size != 64 ]] || printf 'MinSize=49\nMaxSize=512\n'
        done
    } > "$target/index.theme"
    for size in 22 24 32 48 64; do
        mkdir -p "$target/${size}x$size/places"
        for link in "$source/${size}x$size/places"/{folder,user}-grey*.svg; do
            [[ -e "$link" ]] || continue
            name=$(basename -- "$link")
            ln -s -- "$link" "$target/${size}x$size/places/${name/-grey/}"
        done
        for name in folder-videos:folder-grey-video inode-directory:folder-grey folder-publicshare:folder-grey-public; do
            link="$source/${size}x$size/places/${name#*:}.svg"
            [[ ! -e "$link" ]] || ln -sf -- "$link" "$target/${size}x$size/places/${name%%:*}.svg"
        done
    done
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

# Own programs are copied rather than linked, so a pull never breaks a running one.
install_apps() {
    local bin="$HOME/.local/bin" share="${XDG_DATA_HOME:-$HOME/.local/share}" app file
    mkdir -p "$bin" "$share/applications"
    for app in night-photo night-pdf; do
        mkdir -p "$share/$app"
        install -m644 "$DOTFILES_DIR/apps/$app/"*.qml "$share/$app/"
    done
    install -m755 "$DOTFILES_DIR/apps/night-photo/night-photo" "$share/night-photo/night-photo"
    ln -sf -- "$share/night-photo/night-photo" "$bin/night-photo"
    install -m755 "$DOTFILES_DIR/apps/night-pdf/pdf-view" "$DOTFILES_DIR/apps/usb-notify/usb-notify" "$bin/"
    for file in "$DOTFILES_DIR"/apps/desktop/*.desktop; do
        sed "s#@HOME@#$HOME#g" "$file" > "$share/applications/$(basename -- "$file")"
    done
    update-desktop-database "$share/applications" 2>/dev/null || true
    build_text_editor "$bin/night-text"
}

# Rebuilt only when the source changes.
build_text_editor() {
    local out=$1 source="$DOTFILES_DIR/apps/night-text" stamp sum target
    stamp="${XDG_STATE_HOME:-$HOME/.local/state}/dotfiles/night-text.sum"
    sum=$(cat "$source/src/main.rs" "$source/Cargo.lock" | sha256sum | cut -d' ' -f1)
    [[ -x "$out" && "$(cat "$stamp" 2>/dev/null)" == "$sum" ]] && return 0
    command -v cargo >/dev/null || { echo "  cargo not found, skipping night-text"; return 0; }
    target=$(mktemp -d)
    if cargo build --release --locked --manifest-path "$source/Cargo.toml" --target-dir "$target"; then
        install -m755 "$target/release/night-text" "$out"
        mkdir -p "$(dirname -- "$stamp")"
        echo "$sum" > "$stamp"
    fi
    rm -rf -- "$target"
}

link_configs() {
    local folder file
    for folder in hypr kitty waybar gtk-3.0 gtk-4.0 fontconfig autostart rofi swayosd swaync; do
        safe_link "$DOTFILES_DIR/.config/$folder" "$CONFIG_DIR/$folder"
    done
    for file in arkrc dolphinrc kdeglobals kiorc trashrc mimeapps.list libinput-gestures.conf; do
        safe_link "$DOTFILES_DIR/.config/$file" "$CONFIG_DIR/$file"
    done
    safe_link "$DOTFILES_DIR/bin/lock-screen" "$HOME/.local/bin/lock-screen"
    safe_link "$DOTFILES_DIR/bin/why-awake" "$HOME/.local/bin/why-awake"
    safe_link "$DOTFILES_DIR/.local/share/dolphin/view_properties/global/.directory" \
        "$HOME/.local/share/dolphin/view_properties/global/.directory"
    build_icon_theme
    install_apps
}
