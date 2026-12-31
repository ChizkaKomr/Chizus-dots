# Chizus-dots

Personal Hyprland + Quickshell + Matugen dotfiles.

## What's Included
- **`hypr/`** — Hyprland (Lua config), `hypridle`, `hyprlock`, and modules
- **`quickshell/`** — Custom Quickshell bar, panels, launcher, lock screen, clipboard, wallpaper picker (`calendar_notes.json` is kept empty in the repo)
- **`gtk-3.0/` & `gtk-4.0/`** — GTK theme settings and Matugen color CSS (GTK4 symlinks to `adw-gtk3-dark` are skipped and recreated by `nwg-look`)
- **`nwg-look/`** & **`qt6ct/`** — GTK/XWayland export preferences and Qt6 styling
- **`xdg-desktop-portal/`** — `hyprland-portals.conf` (routes file dialogs to Luciole)
- **`matugen/`** — Config, templates, and post-hook script
- **Matugen-themed apps:** `kitty/`, `btop/`, `cava/`, `obs-studio/themes/`, `vesktop/themes/`, `luciole/`, `colorsnap/`, `heroic_themes/`

## Installing
Run:
```bash
./install.sh              # Full install (deps + backup + copy configs)
./install.sh --dry-run    # Preview everything without changing anything
./install.sh --deps-only  # Only check/install packages
./install.sh --files-only # Only back up and copy dotfiles
./install.sh --uninstall  # Remove previously installed files
```
This refuses to run as root, detects your available package manager (`pacman`, `dnf`, `apt`, `zypper`, plus `paru`/`yay` on Arch), checks repo availability, prints download links for anything missing, backs up existing configs in `~/.config/`, copies dotfiles using `rsync` (or `cp`), and records installed paths in `~/.local/state/chizus-dots/installed_files.txt`.

## External / Optional Dependencies
- **GPU hotspot temperature:** `quickshell/modules/GpuTempCenter.qml` calls `sudo -n /usr/local/bin/nvidia-gpu-sensors --query hot` from [philipl/nvidia-gpu-sensors](https://github.com/philipl/nvidia-gpu-sensors) (requires building/installing to `/usr/local/bin/nvidia-gpu-sensors` and a `NOPASSWD` sudoers entry).
- **Theme assets (not committed):** `adw-gtk3`, `Papirus-Dark`, `Bibata-Modern-Classic`, and your wallpapers in `~/Pictures/wallpapers/`.
