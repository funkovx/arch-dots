-- ~/.config/hypr/hyprland.lua
-- Lua configuration for Hyprland 0.55+
-- Reference: https://wiki.hypr.land/Configuring/Start/

------------------
---- MONITORS ----
------------------

hl.monitor({
    output   = "",
    mode     = "preferred",
    position = "auto",
    scale    = "auto",
})

---------------------
---- MY PROGRAMS ----
---------------------

local terminal    = "kitty"
local fileManager = "nautilus --new-window"
local menu         = "rofi -show drun"

-------------------
---- AUTOSTART ----
-------------------

hl.on("hyprland.start", function()
    hl.exec_cmd("systemctl --user start hyprpolkitagent")
    -- One supervised idle daemon: systemd restarts it if it crashes.
    hl.exec_cmd("dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP HYPRLAND_INSTANCE_SIGNATURE && pkill -x hypridle; systemctl --user restart hypridle")
    hl.exec_cmd("swaybg -m fill -i ~/.config/hypr/wallpaper.png")
    hl.exec_cmd("waybar")
    hl.exec_cmd("swaync")
    hl.exec_cmd("swayosd-server")
    hl.exec_cmd("~/.local/bin/usb-notify")
    -- Without this cache Dolphin asks which application to use for every file.
    hl.exec_cmd("kbuildsycoca6 --noincremental")
    hl.exec_cmd("command -v throne >/dev/null 2>&1 && throne", { workspace = "9 silent" })
    hl.exec_cmd("wl-paste --type text --watch cliphist store")
    hl.exec_cmd("wl-paste --type image --watch cliphist store")
    hl.exec_cmd("~/.config/hypr/scripts/desktop-settings.sh")
end)

-------------------------------
---- ENVIRONMENT VARIABLES ----
-------------------------------

hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_SIZE", "24")
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("QT_QPA_PLATFORMTHEME", "kde")
hl.env("XDG_MENU_PREFIX", "arch-")

-----------------------
---- LOOK AND FEEL ----
-----------------------

hl.config({
    general = {
        gaps_in = 3,
        gaps_out = 6,

        border_size = 1,

        col = {
            active_border = "rgba(ffffff38)",
            inactive_border = "rgba(ffffff14)",
        },

        resize_on_border = true,
        allow_tearing = false,
        layout = "dwindle",
    },

    decoration = {
        rounding = 12,
        rounding_power = 2.4,

        active_opacity = 1.0,
        inactive_opacity = 1.0,

        shadow = {
            enabled = true,
            range = 28,
            render_power = 3,
            color = 0x99000000,
        },

        blur = {
            enabled = true,
            size = 5,
            passes = 2,
            vibrancy = 0.1696,
        },
    },

    animations = {
        enabled = true,
    },
})

-- Smooth acceleration and braking without overshoot.
hl.curve("smooth", { type = "bezier", points = { {0.42, 0}, {0.58, 1} } })

hl.animation({ leaf = "windows",         enabled = true, speed = 1.8, bezier = "smooth", style = "popin 100%" })
hl.animation({ leaf = "windowsOut",      enabled = true, speed = 1.8, bezier = "smooth", style = "popin 100%" })
hl.animation({ leaf = "border",          enabled = true, speed = 6.7, bezier = "smooth" })
hl.animation({ leaf = "fade",            enabled = true, speed = 1.8, bezier = "smooth" })
hl.animation({ leaf = "workspaces",      enabled = true, speed = 1.8, bezier = "smooth", style = "fade" })
hl.animation({ leaf = "layers",          enabled = true, speed = 2.2, bezier = "smooth", style = "slide" })
hl.animation({ leaf = "specialWorkspace",enabled = true, speed = 1.8, bezier = "smooth", style = "fade" })

hl.config({
    dwindle = {
        force_split = 0,
        preserve_split = true,
    },

    master = {
        new_status = "master",
    },

    misc = {
        disable_hyprland_logo = true,
        background_color = 0xff000000,

        -- hypridle switches the panel off; any input switches it back on.
        key_press_enables_dpms = true,
        mouse_move_enables_dpms = true,
    },
})

---------------
---- INPUT ----
---------------

hl.config({
    input = {
        kb_layout = "us,ru",
        kb_variant = "",
        kb_model = "",
        kb_options = "grp:alt_shift_toggle",
        kb_rules = "",

        follow_mouse = 1,
        sensitivity = 0,

        touchpad = {
            natural_scroll = true,
            disable_while_typing = true,
        },
    },
})

-- Three-finger horizontal swipe switches workspaces.
hl.gesture({
    fingers = 3,
    direction = "horizontal",
    action = "workspace",
})

-- Optional machine-specific overrides; this untracked file stays local.
local local_config = os.getenv("HOME") .. "/.config/hypr/local.lua"
local local_file = io.open(local_config, "r")
if local_file then
    local_file:close()
    dofile(local_config)
end

---------------------
---- KEYBINDINGS ----
---------------------

local mainMod = "SUPER"

-- Every described bind appears in the Super+comma help.
local function bind(keys, action, description)
    hl.bind(keys, action, { description = description })
end

bind(mainMod .. " + comma", hl.dsp.exec_cmd("~/.config/hypr/scripts/help.py"), "Settings and shortcuts")
bind(mainMod .. " + Escape", hl.dsp.exec_cmd("~/.config/hypr/scripts/system-menu.py"), "Lock, sleep, shut down")
bind(mainMod .. " + A", hl.dsp.exec_cmd(menu), "Applications")
bind(mainMod .. " + T", hl.dsp.exec_cmd(terminal), "Terminal")
bind(mainMod .. " + E", hl.dsp.exec_cmd(fileManager), "Files")
bind(mainMod .. " + V", hl.dsp.exec_cmd("~/.config/hypr/scripts/clipboard.py"), "Clipboard history")
bind(mainMod .. " + N", hl.dsp.exec_cmd("swaync-client -t -sw"), "Notifications")
bind(mainMod .. " + P", hl.dsp.exec_cmd("hyprshot -m region -o ~/Pictures/Screenshots -f screenshot_$(date +%Y-%m-%d_%H-%M).png"), "Screenshot of an area")

bind(mainMod .. " + Q", hl.dsp.window.close(), "Close window")
bind(mainMod .. " + F", hl.dsp.window.fullscreen({ mode = 0 }), "Fullscreen")
bind(mainMod .. " + SHIFT + F", hl.dsp.window.fullscreen({ mode = 1 }), "Maximize window")
-- Detached windows float in the centre, the same key tiles them back
bind(mainMod .. " + D", function()
    local w, m = hl.get_active_window(), hl.get_active_monitor()
    if not w or not m then return end
    local floated = w.floating
    if (w.fullscreen or 0) > 0 then hl.dispatch(hl.dsp.window.fullscreen({ mode = w.fullscreen == 1 and 1 or 0 })) end
    hl.dispatch(hl.dsp.window.float({ action = "toggle" }))
    if floated then return end
    hl.dispatch(hl.dsp.window.resize({ x = math.floor(m.width / m.scale * 0.62), y = math.floor(m.height / m.scale * 0.72) }))
    hl.dispatch(hl.dsp.window.center())
end, "Detach window or tile it back")

bind(mainMod .. " + L", hl.dsp.exec_cmd("pidof hyprlock || hyprlock"), "Lock screen")
bind(mainMod .. " + G", hl.dsp.exec_cmd("~/.config/hypr/scripts/game-mode.py"), "Game mode")
bind(mainMod .. " + B", hl.dsp.exec_cmd("pkill -SIGUSR1 -x waybar"), "Hide or show the bar")
bind("ALT + W", hl.dsp.exec_cmd("pkill -SIGUSR2 -x waybar"), "Reload the bar")
bind(mainMod .. " + M", hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"), "Log out")

for i = 1, 10 do
    local key = i % 10 -- workspace 10 is on the 0 key
    bind(mainMod .. " + " .. key, hl.dsp.focus({ workspace = i }), "Workspace " .. i)
    bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }), "Move window to workspace " .. i)
end

bind(mainMod .. " + S", hl.dsp.workspace.toggle_special("magic"), "Scratchpad")
bind(mainMod .. " + SHIFT + S", hl.dsp.window.move({ workspace = "special:magic" }), "Move window to scratchpad")

hl.bind(mainMod .. " + Z", hl.dsp.window.drag(), { mouse = true, description = "Move window with the pointer" })
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(), { mouse = true, description = "Move window" })
hl.bind(mainMod .. " + X", hl.dsp.window.resize(), { mouse = true, description = "Resize window with the pointer" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Resize window" })

-- Volume and brightness, with an on-screen level.
local osd = "~/.config/hypr/scripts/osd.sh "
hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd(osd .. "volume up"), { locked = true, repeating = true })
hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd(osd .. "volume down"), { locked = true, repeating = true })
hl.bind("XF86AudioMute", hl.dsp.exec_cmd(osd .. "volume mute"), { locked = true })
hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd(osd .. "mic mute"), { locked = true })
hl.bind("XF86MonBrightnessUp", hl.dsp.exec_cmd(osd .. "brightness up"), { locked = true, repeating = true })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd(osd .. "brightness down"), { locked = true, repeating = true })

hl.bind("XF86AudioNext", hl.dsp.exec_cmd("playerctl next"), { locked = true })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPlay", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true })
hl.bind("XF86AudioPrev", hl.dsp.exec_cmd("playerctl previous"), { locked = true })

--------------------------------
---- WINDOWS AND WORKSPACES ----
--------------------------------

hl.window_rule({
    name = "suppress-maximize-events",
    match = { class = ".*" },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "fix-xwayland-drags",
    match = {
        class = "^$",
        title = "^$",
        xwayland = true,
        float = true,
        fullscreen = false,
        pin = false,
    },
    no_focus = true,
})

hl.window_rule({
    name = "move-hyprland-run",
    match = { class = "hyprland-run" },
    move = "20 monitor_h-120",
    float = true,
})

-- imv (fallback image viewer)
hl.window_rule({
    name = "imv-floating",
    match = { class = "imv" },
    float = true,
    center = true,
    size = "80% 80%",
})

-- Image viewer: the window takes the size of the photo
hl.window_rule({
    name = "night-photo",
    match = { initial_title = "^Photo: .*" },
    float = true,
    center = true,
})

-- nmtui (network manager)
hl.window_rule({
    name = "nmtui-menu",
    match = { class = "nmtui-float" },
    float = true,
    center = true,
    size = "700 450",
    pin = true,
})

-- The control panel covers the screen to catch outside clicks, so it fades
-- instead of sliding.
hl.layer_rule({
    name = "quick-settings-fade",
    match = { namespace = "waybar-quick-settings" },
    animation = "fade",
})

-- Quick Look (Space in Files)
hl.window_rule({
    name = "quick-look",
    match = { class = "org.gnome.NautilusPreviewer" },
    float = true,
    center = true,
})
