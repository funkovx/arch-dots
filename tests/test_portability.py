"""Regression checks for boot setup and machine-independent configuration."""

import importlib.util
import os
import re
from pathlib import Path
import subprocess
import tempfile
import unittest
import shutil

ROOT = Path(__file__).resolve().parents[1]


def module(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    result = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(result)
    return result


class Portability(unittest.TestCase):
    def test_grub_install_and_rollback(self):
        for existing in (False, True):
            for failure in ("none", "generate", "syntax", "missing-theme"):
                with self.subTest(existing=existing, failure=failure), tempfile.TemporaryDirectory() as temp:
                    root = Path(temp)
                    for folder in ("etc/default", "boot/grub/themes", "commands"):
                        (root / folder).mkdir(parents=True)
                    default = root / "etc/default/grub"
                    original = ('GRUB_CMDLINE_LINUX_DEFAULT="cryptdevice=UUID=test:root quiet"\n'
                                '  export GRUB_TERMINAL=console\n'
                                ' GRUB_THEME="/old/theme.txt"\nGRUB_GFXMODE=auto\n')
                    default.write_text(original)
                    grub = root / "boot/grub/grub.cfg"
                    grub.write_text("original config")
                    theme = root / "boot/grub/themes/thinkgrub"
                    if existing:
                        theme.mkdir()
                        (theme / "theme.txt").write_text("old theme")
                        (theme / "logo.png").write_bytes(b"old logo")
                    shutil.copytree(ROOT / "grub/thinkgrub", root / "app")
                    script = (root / "app/install.sh").read_text()
                    script = script.replace("if (( EUID != 0 )); then", "if false; then")
                    for prefix in ("/etc/", "/boot/"):
                        script = script.replace(prefix, str(root) + prefix)
                    (root / "app/install.sh").write_text(script)
                    config = "# /themes/thinkgrub/theme.txt" if failure != "missing-theme" else "# no theme"
                    stubs = {
                        "grub-mkconfig": f'echo "{config}" > "$2"\nexit {1 if failure == "generate" else 0}',
                        "grub-script-check": f'exit {1 if failure == "syntax" else 0}',
                    }
                    for name, body in stubs.items():
                        path = root / "commands" / name
                        path.write_text("#!/bin/sh\n" + body + "\n")
                        path.chmod(0o755)
                    env = {**os.environ, "PATH": str(root / "commands") + ":" + os.environ["PATH"]}
                    run = lambda: subprocess.run(["bash", str(root / "app/install.sh"), "asus"],
                                                 env=env, capture_output=True, text=True)
                    result = run()
                    if failure != "none":
                        self.assertNotEqual(result.returncode, 0)
                        self.assertEqual(default.read_text(), original)
                        self.assertEqual(grub.read_text(), "original config")
                        if existing:
                            self.assertEqual({p.name for p in theme.iterdir()}, {"theme.txt", "logo.png"})
                            self.assertEqual((theme / "theme.txt").read_text(), "old theme")
                            self.assertEqual((theme / "logo.png").read_bytes(), b"old logo")
                        else:
                            self.assertFalse(theme.exists())
                    else:
                        self.assertEqual(result.returncode, 0, result.stderr)
                        settings = default.read_text()
                        self.assertIn(original.splitlines()[0], settings)
                        self.assertNotIn("GRUB_TERMINAL=console", settings)
                        self.assertEqual(settings.count("GRUB_THEME="), 1)
                        self.assertIn("1920x1080,1600x900,1280x720,1024x768,auto", settings)
                        self.assertEqual((theme / "theme.txt").read_bytes(),
                                         (ROOT / "grub/thinkgrub/theme/theme.txt").read_bytes())
                        result = run()
                        self.assertEqual(result.returncode, 0, result.stderr)
                        self.assertEqual(default.read_text(), settings)

    def test_prepared_grub_assets_are_self_contained(self):
        for logo in ("asus", "thinkpad", "none"):
            with self.subTest(logo=logo), tempfile.TemporaryDirectory() as temp:
                subprocess.run([str(ROOT / "grub/thinkgrub/prepare.sh"), temp, logo],
                               check=True, capture_output=True)
                target = Path(temp)
                theme = (target / "theme.txt").read_text()
                for asset in re.findall(r'(?:file\s*=|[\w-]*(?:box|style)\s*[:=])\s*"([^"]+\.png)"', theme):
                    self.assertTrue(list(target.glob(asset)), asset)
                fonts = b"".join(p.read_bytes() for p in target.glob("*.pf2"))
                for font in re.findall(r'(?:[\w-]*font)\s*[:=]\s*"([^"]+)"', theme):
                    self.assertIn(font.encode(), fonts)

    def test_plymouth_setup_and_rollback(self):
        for fail in (False, True):
            with self.subTest(build_failure=fail), tempfile.TemporaryDirectory() as temp:
                root = Path(temp)
                for folder in ("etc/default", "etc/plymouth", "etc/mkinitcpio.d", "boot/grub", "app", "commands"):
                    (root / folder).mkdir(parents=True)
                default = root / "etc/default/grub"
                default.write_text('GRUB_CMDLINE_LINUX_DEFAULT="rootflags=subvol=@ quiet"\n')
                original = default.read_text()
                (root / "etc/mkinitcpio.conf").write_text("HOOKS=(base udev autodetect kms block filesystems)\n")
                image = root / "boot/initramfs-linux.img"
                image.write_text("original initramfs")
                grub = root / "boot/grub/grub.cfg"
                grub.write_text("original grub config")
                (root / "etc/mkinitcpio.d/linux.preset").write_text(f"PRESETS=(default)\ndefault_image='{image}'\n")
                shutil.copytree(ROOT / "plymouth/arch-minimal", root / "app/arch-minimal")
                shutil.copy(ROOT / "plymouth/kernel-args.py", root / "app/kernel-args.py")
                script = (ROOT / "plymouth/install.sh").read_text()
                script = script.replace("if (( EUID != 0 )); then", "if false; then")
                for prefix in ("/etc/", "/boot/", "/var/lib/", "/usr/share/"):
                    script = script.replace(prefix, str(root) + prefix)
                (root / "app/install.sh").write_text(script)
                stubs = {
                    "pacman": "exit 0",
                    "plymouth-set-default-theme": f"echo Theme=arch-minimal > '{root}/etc/plymouth/plymouthd.conf'",
                    "mkinitcpio": f"echo new-initramfs > '{image}'\nexit {1 if fail else 0}",
                    "lsinitcpio": "echo usr/share/plymouth/themes/arch-minimal/logo.png",
                    "grub-mkconfig": 'echo "linux /vmlinuz quiet splash" > "$2"',
                    "grub-script-check": "exit 0",
                    "systemctl": "exit 0",
                }
                for name, body in stubs.items():
                    path = root / "commands" / name
                    path.write_text("#!/bin/sh\n" + body + "\n")
                    path.chmod(0o755)
                env = {**os.environ, "PATH": str(root / "commands") + ":" + os.environ["PATH"]}
                result = subprocess.run(["bash", str(root / "app/install.sh")], env=env, capture_output=True, text=True)
                if fail:
                    self.assertNotEqual(result.returncode, 0)
                    self.assertEqual(default.read_text(), original)
                    self.assertEqual(image.read_text(), "original initramfs")
                    self.assertEqual(grub.read_text(), "original grub config")
                    self.assertFalse((root / "etc/mkinitcpio.conf.d/99-dotfiles-plymouth.conf").exists())
                else:
                    self.assertEqual(result.returncode, 0, result.stderr)
                    self.assertIn("quiet splash", default.read_text())
                    hooks = (root / "etc/mkinitcpio.conf.d/99-dotfiles-plymouth.conf").read_text()
                    self.assertIn("kms plymouth block", hooks)

    def test_kernel_arguments_preserved_and_idempotent(self):
        helper = module("kernel_args", ROOT / "plymouth/kernel-args.py")
        original = 'GRUB_THEME="/existing/theme.txt"\nGRUB_CMDLINE_LINUX_DEFAULT="rootflags=subvol=@ loglevel=3 quiet"\n'
        result = helper.configure(original)
        self.assertEqual(result, helper.configure(result))
        self.assertIn("rootflags=subvol=@ loglevel=3", result)
        self.assertIn('GRUB_THEME="/existing/theme.txt"', result)
        self.assertIn("quiet splash", result)
        self.assertIn("splash", helper.configure('GRUB_CMDLINE_LINUX_DEFAULT=""\n'))

    def test_logo_detection(self):
        script = 'source "$1"; detect_logo "$2"'
        for identity, expected in (("LENOVO 21HM ThinkPad X1", "thinkpad"),
                                   ("ASUSTeK COMPUTER INC. Vivobook", "asus"),
                                   ("LENOVO Yoga", "none"), ("", "none")):
            result = subprocess.check_output(["bash", "-c", script, "_",
                                              str(ROOT / "grub/thinkgrub/prepare.sh"), identity], text=True)
            self.assertEqual(result.strip(), expected)

    def test_unknown_machine_has_no_logo(self):
        with tempfile.TemporaryDirectory() as temp:
            subprocess.run([str(ROOT / "grub/thinkgrub/prepare.sh"), temp, "none"], check=True, capture_output=True)
            theme = Path(temp, "theme.txt").read_text()
            self.assertNotIn('file = "logo.png"', theme)
            self.assertFalse(Path(temp, "logo.png").exists())

    def test_link_preserves_existing_directory_and_is_idempotent(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            source, dest = root / "source", root / "config"
            source.mkdir(); dest.mkdir()
            (dest / "local.lua").write_text("keep me")
            script = 'source "$1"; safe_link "$2" "$3"; safe_link "$2" "$3"'
            subprocess.run(["bash", "-eu", "-c", script, "_", str(ROOT / "lib/install-common.sh"),
                            str(source), str(dest)], env={**os.environ, "XDG_STATE_HOME": str(root / "state")},
                           check=True, capture_output=True)
            self.assertEqual(dest.resolve(), source)
            backups = list((root / "state/dotfiles/backups").glob("*/config/local.lua"))
            self.assertEqual(len(backups), 1)
            self.assertEqual(backups[0].read_text(), "keep me")

    def test_temperature_intel_amd_and_missing(self):
        sensor = module("cpu_temperature", ROOT / ".config/waybar/scripts/cpu-temperature.py")
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            hwmon = root / "class/hwmon/hwmon8"
            hwmon.mkdir(parents=True)
            self.assertIsNone(sensor.temperature(root))
            for name, label, raw in (("coretemp", "Package id 0", "57000"),
                                     ("k10temp", "Tctl", "63000")):
                (hwmon / "name").write_text(name)
                (hwmon / "temp2_label").write_text(label)
                (hwmon / "temp2_input").write_text(raw)
                self.assertEqual(sensor.temperature(root), int(raw) / 1000)

    def test_help_lists_described_binds(self):
        helper = module("hypr_help", ROOT / ".config/hypr/scripts/help.py")
        binds = [{"modmask": 65, "key": "S", "description": "Move <window>"},
                 {"modmask": 64, "key": "comma", "description": "Settings"},
                 {"modmask": 0, "key": "XF86AudioMute", "description": "Mute"},
                 {"modmask": 64, "key": "Z", "description": ""}]
        self.assertEqual(helper.rows(binds), [("Move <window>", "Super + Shift + S"), ("Settings", "Super + ,")])
        self.assertIn("Move &lt;window&gt;", helper.line("Move <window>", ""))

    def test_clipboard_rows(self):
        clipboard = module("hypr_clipboard", ROOT / ".config/hypr/scripts/clipboard.py")
        self.assertEqual(clipboard.row("7\ta <b>  c"), ("a &lt;b&gt; c", "text-x-generic-symbolic"))
        self.assertEqual(clipboard.row("8\thttps://example.com")[1], "web-browser-symbolic")
        with tempfile.TemporaryDirectory() as temp:
            clipboard.THUMBNAILS = Path(temp)
            clipboard.cliphist = lambda *_args, **_kwargs: b"image"
            text, icon = clipboard.row("9\t[[ binary data 12 KiB png 640x480 ]]")
            self.assertIn("640x480", text)
            self.assertEqual(Path(icon).read_bytes(), b"image")
            clipboard.prune(["7\ttext"])
            self.assertFalse(Path(icon).exists())

    def test_zsh_prompt_switch_is_reversible_and_idempotent(self):
        original = ('if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-x.zsh" ]]; then\n'
                    '  source "x"\nfi\nZSH_THEME="powerlevel10k/powerlevel10k"\nalias ll="ls -l"\n'
                    '[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh\n')
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            (home / ".zshrc").write_text(original)
            run = lambda: subprocess.run(
                ["bash", "-eu", "-c", 'source "$1"; configure_zsh', "_", str(ROOT / "lib/install-common.sh")],
                env={**os.environ, "HOME": temp, "XDG_STATE_HOME": str(home / "state")},
                check=True, capture_output=True)
            run()
            first = (home / ".zshrc").read_text()
            run()
            self.assertEqual((home / ".zshrc").read_text(), first)
            active = [line for line in first.splitlines() if not line.startswith("#")]
            self.assertFalse([line for line in active if "p10k" in line or "powerlevel10k" in line])
            self.assertIn('ZSH_THEME=""', active)
            self.assertIn('alias ll="ls -l"', active)
            backups = list((home / "state/dotfiles/backups").glob("*/.zshrc"))
            self.assertEqual([path.read_text() for path in backups], [original])

    def test_own_apps_are_default_and_installed(self):
        mime = (ROOT / ".config/mimeapps.list").read_text()
        install = (ROOT / "lib/install-common.sh").read_text()
        for name in ("night-photo", "night-text", "pdf-view"):
            launcher = (ROOT / f"apps/desktop/{name}.desktop").read_text()
            self.assertIn(f"Exec=@HOME@/.local/bin/{name} %F", launcher)
            self.assertIn(f"={name}.desktop", mime)
            self.assertIn(name, install)


if __name__ == "__main__":
    unittest.main()
