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

## Syncing Updates
Run:
```bash
./sync.sh
# or with a message:
./sync.sh "tweak quickshell volume panel"
```
This copies the latest approved configs from `~/.config/` without modifying your live setup, keeps `quickshell/calendar_notes.json` empty, commits, and pushes to `origin main`.

## External / Optional Dependencies
- **GPU hotspot temperature:** `quickshell/modules/GpuTempCenter.qml` calls `sudo -n /usr/local/bin/nvidia-gpu-sensors --query hot` from [philipl/nvidia-gpu-sensors](https://github.com/philipl/nvidia-gpu-sensors) (requires building/installing to `/usr/local/bin/nvidia-gpu-sensors` and a `NOPASSWD` sudoers entry).
- **Theme assets (not committed):** `adw-gtk3`, `Papirus-Dark`, `Bibata-Modern-Classic`, and your wallpapers in `~/Pictures/wallpapers/W39/`.
