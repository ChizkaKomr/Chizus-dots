#!/usr/bin/env bash
set -euo pipefail

# Automatically sync approved rice dotfiles into this folder and push to GitHub.
# Never modifies live configs in ~/.config/.

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG="$HOME/.config"

echo "Syncing dotfiles into $REPO_DIR ..."

mkdir -p "$REPO_DIR"/{hypr/modules,quickshell/modules,quickshell/sound,gtk-3.0,gtk-4.0,nwg-look,qt6ct,xdg-desktop-portal,matugen/post-hook-scripts,matugen/templates,kitty,btop/themes,cava/themes,cava/shaders,obs-studio/themes,vesktop/themes,luciole,colorsnap,heroic_themes}

# Hyprland (skip *.save and current_wallpaper symlink)
cp "$CFG/hypr/hyprland.lua" "$CFG/hypr/hypridle.conf" "$CFG/hypr/hyprlock.conf" "$REPO_DIR/hypr/"
rm -f "$REPO_DIR/hypr/modules/"*.lua
cp "$CFG/hypr/modules/"*.lua "$REPO_DIR/hypr/modules/"

# Quickshell (skip backup/ and keep calendar_notes.json empty in repo)
cp "$CFG/quickshell/shell.qml" "$CFG/quickshell/Theme.qml" "$CFG/quickshell/NotificationService.qml" \
   "$CFG/quickshell/qmldir" "$CFG/quickshell/cava_lock.conf" "$CFG/quickshell/just_colors.json" \
   "$REPO_DIR/quickshell/"
rm -rf "$REPO_DIR/quickshell/modules" "$REPO_DIR/quickshell/sound"
mkdir -p "$REPO_DIR/quickshell/modules" "$REPO_DIR/quickshell/sound"
cp -r "$CFG/quickshell/modules/." "$REPO_DIR/quickshell/modules/"
cp -r "$CFG/quickshell/sound/." "$REPO_DIR/quickshell/sound/"
printf '{}\n' > "$REPO_DIR/quickshell/calendar_notes.json"
sed -i 's|/Pictures/wallpapers/W39|/Pictures/wallpapers|g' "$REPO_DIR/quickshell/modules/WallpaperPicker.qml"

# GTK 3 & 4 (skip locks, bookmarks, and system theme symlinks)
cp "$CFG/gtk-3.0/settings.ini" "$CFG/gtk-3.0/gtk.css" "$CFG/gtk-3.0/colors.css" "$REPO_DIR/gtk-3.0/"
cp "$CFG/gtk-4.0/settings.ini" "$CFG/gtk-4.0/gtk.css" "$CFG/gtk-4.0/colors.css" "$REPO_DIR/gtk-4.0/"

# GTK/Qt helpers & XDG desktop portal
cp "$CFG/nwg-look/config" "$REPO_DIR/nwg-look/"
cp "$CFG/qt6ct/qt6ct.conf" "$REPO_DIR/qt6ct/"
cp "$CFG/xdg-desktop-portal/hyprland-portals.conf" "$REPO_DIR/xdg-desktop-portal/"

# Matugen
cp "$CFG/matugen/config.toml" "$REPO_DIR/matugen/"
cp "$CFG/matugen/post-hook-scripts/gtk-themes-reload.sh" "$REPO_DIR/matugen/post-hook-scripts/"
rm -rf "$REPO_DIR/matugen/templates"
mkdir -p "$REPO_DIR/matugen/templates"
cp -r "$CFG/matugen/templates/." "$REPO_DIR/matugen/templates/"

# Matugen-themed apps
cp "$CFG/kitty/kitty.conf" "$CFG/kitty/colors.conf" "$REPO_DIR/kitty/"
cp "$CFG/btop/btop.conf" "$REPO_DIR/btop/"
cp "$CFG/btop/themes/btop_matugen.theme" "$REPO_DIR/btop/themes/"
cp "$CFG/cava/config" "$REPO_DIR/cava/"
rm -rf "$REPO_DIR/cava/themes" "$REPO_DIR/cava/shaders"
mkdir -p "$REPO_DIR/cava/themes" "$REPO_DIR/cava/shaders"
cp -r "$CFG/cava/themes/." "$REPO_DIR/cava/themes/"
cp -r "$CFG/cava/shaders/." "$REPO_DIR/cava/shaders/"
cp "$CFG/obs-studio/themes/matugen.obt" "$REPO_DIR/obs-studio/themes/"
cp "$CFG/vesktop/themes/midnight-discord.css" "$REPO_DIR/vesktop/themes/"
cp "$CFG/luciole/colors.toml" "$CFG/luciole/settings.toml" "$REPO_DIR/luciole/"
cp "$CFG/colorsnap/colors.conf" "$REPO_DIR/colorsnap/"
cp "$CFG/heroic_themes/matugen_theme.css" "$REPO_DIR/heroic_themes/"

# Clean up any stray temp/backup/lock files if they ever sneak in
find "$REPO_DIR" -path "$REPO_DIR/.git" -prune -o \
  \( -name '*.save' -o -name '*.lock' -o -name '*.log' -o -name '*.bak' -o -name '.directory' \) \
  -print -delete

cd "$REPO_DIR"

if [[ ! -d .git ]]; then
  echo "Error: $REPO_DIR is not a git repository."
  exit 1
fi

git add -A

if git diff --cached --quiet; then
  echo "No changes to commit. Everything is already up to date."
  exit 0
fi

if [[ $# -gt 0 ]]; then
  MSG="$*"
else
  read -r -p "Enter commit message (leave empty for timestamp): " MSG
  if [[ -z "$MSG" ]]; then
    MSG="Update dotfiles ($(date '+%Y-%m-%d %H:%M'))"
  fi
fi

git commit -m "$MSG"
git push origin main

echo "Done! Synced and pushed to GitHub."
