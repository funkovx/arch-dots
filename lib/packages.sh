# shellcheck shell=bash
# Package lists shared by install.sh and sync.sh.
# shellcheck disable=SC2034

PKG_MINIMAL=(git curl htop zsh zsh-autosuggestions grc networkmanager base-devel fastfetch python grub plymouth)
PKG_EXTENDED=(
    firefox nautilus sushi gvfs gvfs-mtp file-roller adw-gtk-theme dolphin ark mpv hyprland waybar kitty hyprlock hyprpolkitagent
    greetd greetd-tuigreet rofi swaybg swaync swayosd
    inter-font noto-fonts noto-fonts-emoji otf-geist-mono-nerd ttf-jetbrains-mono-nerd papirus-icon-theme
    code telegram-desktop qemu-full virt-manager libvirt dnsmasq
    breeze breeze-icons plasma-integration qt5-wayland qt6-wayland hypridle xdg-utils
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    kde-cli-tools kservice archlinux-xdg-menu imv zathura zathura-pdf-mupdf cliphist wl-clipboard
    brightnessctl playerctl jq
    bluez bluez-utils pipewire pipewire-pulse wireplumber libpulse
    gtk3 gtk-layer-shell python-gobject power-profiles-daemon libnotify
    udisks2 rust qt6-declarative qt6-webengine qt6-imageformats kimageformats
)
PKG_AUR_EXTENDED=(hyprshot libinput-gestures)
