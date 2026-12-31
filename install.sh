#!/usr/bin/env bash
set -euo pipefail

# Installer for Chizus-dots (Hyprland + Quickshell + Matugen rice)
# Detects available package manager, checks repo availability, proposes installing
# available packages, prints download links for anything missing, backs up
# existing configs, and copies dotfiles into ~/.config/.

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/chizus-dots"
INSTALLED_LISTFILE="$STATE_DIR/installed_files.txt"

# Options
DRY_RUN=0
DO_DEPS=1
DO_FILES=1
DO_UNINSTALL=0

for arg in "$@"; do
  case "$arg" in
    --dry-run|-n)   DRY_RUN=1 ;;
    --deps-only)    DO_DEPS=1; DO_FILES=0 ;;
    --files-only)   DO_DEPS=0; DO_FILES=1 ;;
    --uninstall)    DO_UNINSTALL=1 ;;
    -h|--help)
      cat <<EOF
Usage: $0 [OPTIONS]

Options:
  --dry-run, -n   Show what would happen without installing, backing up, or copying anything.
  --deps-only     Only check/install packages and external dependencies.
  --files-only    Only back up existing configs and copy dotfiles into ~/.config/.
  --uninstall     Remove files previously recorded in $INSTALLED_LISTFILE.
  -h, --help      Show this help message.
EOF
      exit 0
      ;;
    *)
      echo "Unknown option: $arg (use --help for usage)" >&2
      exit 1
      ;;
  esac
done

# Colors
if [[ -t 1 ]]; then
  C_RESET='\033[0m'
  C_BOLD='\033[1m'
  C_GREEN='\033[0;32m'
  C_YELLOW='\033[1;33m'
  C_RED='\033[0;31m'
  C_CYAN='\033[0;36m'
else
  C_RESET=''; C_BOLD=''; C_GREEN=''; C_YELLOW=''; C_RED=''; C_CYAN=''
fi

info()  { echo -e "${C_CYAN}==>${C_RESET} ${C_BOLD}$*${C_RESET}"; }
ok()    { echo -e "  ${C_GREEN}✓${C_RESET} $*"; }
warn()  { echo -e "  ${C_YELLOW}!${C_RESET} $*"; }
err()   { echo -e "  ${C_RED}✗${C_RESET} $*"; }

# ------------------------------------------------------------------------------
# Safety: refuse to run as root / via sudo
# ------------------------------------------------------------------------------
if [[ "${EUID:-$(id -u)}" -eq 0 ]]; then
  err "Do not run this script as root or with sudo."
  echo "    It needs to write to your user's ~/.config/ and will call sudo only when installing packages."
  exit 1
fi

# ------------------------------------------------------------------------------
# Sudo keepalive helpers (started only when installing packages)
# ------------------------------------------------------------------------------
SUDO_KEEPALIVE_PID=""
sudo_start_keepalive() {
  if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then return; fi
  sudo -v
  (
    while true; do
      sleep 55
      sudo -n true 2>/dev/null || exit 0
    done
  ) &
  SUDO_KEEPALIVE_PID=$!
}
sudo_stop_keepalive() {
  if [[ -n "$SUDO_KEEPALIVE_PID" ]]; then
    kill "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
    wait "$SUDO_KEEPALIVE_PID" 2>/dev/null || true
    SUDO_KEEPALIVE_PID=""
  fi
}
trap sudo_stop_keepalive EXIT INT TERM

# ------------------------------------------------------------------------------
# Uninstall mode
# ------------------------------------------------------------------------------
if [[ $DO_UNINSTALL -eq 1 ]]; then
  if [[ ! -f "$INSTALLED_LISTFILE" ]]; then
    err "No install record found at $INSTALLED_LISTFILE."
    exit 1
  fi
  info "Uninstall plan from $INSTALLED_LISTFILE:"
  mapfile -t recorded < <(sort -u "$INSTALLED_LISTFILE")
  echo "  ${#recorded[@]} recorded file(s)."
  if [[ $DRY_RUN -eq 1 ]]; then
    for f in "${recorded[@]}"; do
      [[ -e "$f" || -L "$f" ]] && echo "  [dry-run] Would remove: $f"
    done
    exit 0
  fi
  read -r -p "Remove all recorded dotfiles? [y/N]: " uans
  if [[ ! "$uans" =~ ^[Yy]$ ]]; then
    info "Uninstall cancelled."
    exit 0
  fi
  removed=0
  for f in "${recorded[@]}"; do
    if [[ -f "$f" || -L "$f" ]]; then
      rm -f "$f"
      removed=$((removed + 1))
    fi
  done
  rm -f "$INSTALLED_LISTFILE"
  ok "Removed $removed file(s). (Any backups in ~/.config/.rice-backup-* were left untouched.)"
  exit 0
fi

# ------------------------------------------------------------------------------
# 1. Detect package manager directly (works on any derivative distro)
# ------------------------------------------------------------------------------
OS_NAME="Linux"
if [[ -r /etc/os-release ]]; then
  # shellcheck source=/dev/null
  source /etc/os-release
  OS_NAME="${PRETTY_NAME:-${ID:-Linux}}"
fi

PM="none"
AUR_HELPER=""
if command -v pacman >/dev/null 2>&1; then
  PM="pacman"
  if command -v paru >/dev/null 2>&1; then
    AUR_HELPER="paru"
  elif command -v yay >/dev/null 2>&1; then
    AUR_HELPER="yay"
  fi
elif command -v dnf >/dev/null 2>&1; then
  PM="dnf"
elif command -v apt-get >/dev/null 2>&1; then
  PM="apt"
elif command -v zypper >/dev/null 2>&1; then
  PM="zypper"
fi

info "System: $OS_NAME (detected package manager: $PM${AUR_HELPER:+, AUR helper: $AUR_HELPER})"
if [[ $DRY_RUN -eq 1 ]]; then
  warn "DRY RUN MODE: no packages will be installed, no backups created, and no files modified."
fi

# ------------------------------------------------------------------------------
# 2. Package catalog: logical_name | arch_pkg | fedora_pkg | debian_pkg | suse_pkg | url | description
# ------------------------------------------------------------------------------
declare -a PACKAGES=(
  "hyprland|hyprland|hyprland|hyprland|hyprland|https://github.com/hyprwm/Hyprland|Hyprland Wayland compositor"
  "hypridle|hypridle|hypridle|hypridle|hypridle|https://github.com/hyprwm/hypridle|Idle daemon for Hyprland"
  "hyprlock|hyprlock|hyprlock|hyprlock|hyprlock|https://github.com/hyprwm/hyprlock|Screen locker for Hyprland"
  "hyprpicker|hyprpicker|hyprpicker|hyprpicker|hyprpicker|https://github.com/hyprwm/hyprpicker|Wayland color picker (ALT+F10)"
  "hyprpolkitagent|hyprpolkitagent|hyprpolkitagent|hyprpolkitagent|hyprpolkitagent|https://github.com/hyprwm/hyprpolkitagent|Polkit authentication agent"
  "portal-hyprland|xdg-desktop-portal-hyprland|xdg-desktop-portal-hyprland|xdg-desktop-portal-hyprland|xdg-desktop-portal-hyprland|https://github.com/hyprwm/xdg-desktop-portal-hyprland|XDG desktop portal for Hyprland"
  "portal-gtk|xdg-desktop-portal-gtk|xdg-desktop-portal-gtk|xdg-desktop-portal-gtk|xdg-desktop-portal-gtk|https://github.com/flatpak/xdg-desktop-portal-gtk|XDG desktop portal (GTK fallback)"
  "quickshell|quickshell|quickshell|quickshell|quickshell|https://quickshell.org/|Quickshell bar, launcher, lockscreen & widgets"
  "matugen|matugen|matugen|matugen|matugen|https://github.com/InioX/matugen|Material You color generator"
  "awww|awww|awww|awww|awww|https://codeberg.org/LGFae/awww|Animated Wayland wallpaper daemon"
  "kitty|kitty|kitty|kitty|kitty|https://sw.kovidgoyal.net/kitty/|Terminal emulator"
  "btop|btop|btop|btop|btop|https://github.com/aristocratos/btop|System resource monitor"
  "cava|cava|cava|cava|cava|https://github.com/karlstav/cava|Audio visualizer (used on lock screen)"
  "jq|jq|jq|jq|jq|https://jqlang.github.io/jq/|JSON processor (used by LanguageModule)"
  "cliphist|cliphist|cliphist|cliphist|cliphist|https://github.com/sentriz/cliphist|Clipboard history manager"
  "wl-clipboard|wl-clipboard|wl-clipboard|wl-clipboard|wl-clipboard|https://github.com/bugaevc/wl-clipboard|Wayland clipboard utilities (wl-paste)"
  "wireplumber|wireplumber|wireplumber|wireplumber|wireplumber|https://pipewire.pages.freedesktop.org/wireplumber/|Audio control (wpctl)"
  "playerctl|playerctl|playerctl|playerctl|playerctl|https://github.com/altdesktop/playerctl|Media playback control"
  "brightnessctl|brightnessctl|brightnessctl|brightnessctl|brightnessctl|https://github.com/Hummer12007/brightnessctl|Screen brightness control"
  "nwg-look|nwg-look|nwg-look|nwg-look|nwg-look|https://github.com/nwg-piotr/nwg-look|GTK3/4 settings exporter"
  "qt6ct|qt6ct|qt6ct|qt6ct|qt6ct|https://github.com/trialuser02/qt6ct|Qt6 configuration tool"
  "adw-gtk3|adw-gtk-theme|adw-gtk3-theme|adw-gtk3|adw-gtk3-theme|https://github.com/lassekongo83/adw-gtk3|adw-gtk3-dark GTK theme"
  "papirus|papirus-icon-theme|papirus-icon-theme|papirus-icon-theme|papirus-icon-theme|https://github.com/PapirusDevelopmentTeam/papirus-icon-theme|Papirus-Dark icon pack"
  "bibata-cursor|bibata-cursor-theme|bibata-cursor-theme|bibata-cursor-theme|bibata-cursor-theme|https://github.com/ful1e5/Bibata_Cursor|Bibata-Modern-Classic cursor theme"
  "noto-sans|noto-fonts|google-noto-sans-fonts|fonts-noto-core|noto-sans-fonts|https://fonts.google.com/noto/specimen/Noto+Sans|Noto Sans font (GTK3/4)"
  "nerd-font-0xproto|ttf-0xproto-nerd|0xproto-nerd-fonts|fonts-0xproto|0xproto-nerd-fonts|https://www.nerdfonts.com/font-downloads|0xProto Nerd Font Mono (Quickshell icons)"
  "nerd-font-symbols|ttf-nerd-fonts-symbols|nerd-fonts-symbols|fonts-nerd-fonts-symbols|nerd-fonts-symbols|https://www.nerdfonts.com/font-downloads|Symbols Nerd Font fallback"
  "material-symbols|ttf-material-symbols-variable|material-symbols-rounded-fonts|fonts-material-symbols|material-symbols-fonts|https://fonts.google.com/icons|Material Symbols Rounded (Quickshell UI icons)"
  "adwaita-fonts|adwaita-fonts|adwaita-mono-fonts|fonts-adwaita|adwaita-fonts|https://gitlab.gnome.org/GNOME/adwaita-fonts|Adwaita Mono font (kitty)"
  "red-hat-display|ttf-redhat-display|redhat-display-fonts|fonts-red-hat|redhat-display-fonts|https://fonts.google.com/specimen/Red+Hat+Display|Red Hat Display font (hyprlock)"
)

pkg_for_pm() {
  local entry="$1"
  local arch fedora debian suse
  IFS='|' read -r _ arch fedora debian suse _ _ <<< "$entry"
  case "$PM" in
    pacman) echo "$arch" ;;
    dnf)    echo "$fedora" ;;
    apt)    echo "$debian" ;;
    zypper) echo "$suse" ;;
    *)      echo "" ;;
  esac
}

is_installed() {
  local pkg="$1"
  case "$PM" in
    pacman) pacman -Qq "$pkg" >/dev/null 2>&1 ;;
    dnf)    rpm -q "$pkg" >/dev/null 2>&1 ;;
    apt)    dpkg -s "$pkg" >/dev/null 2>&1 ;;
    zypper) rpm -q "$pkg" >/dev/null 2>&1 ;;
    *)      return 1 ;;
  esac
}

in_official_repo() {
  local pkg="$1"
  case "$PM" in
    pacman) pacman -Si "$pkg" >/dev/null 2>&1 ;;
    dnf)    dnf -q list --available "$pkg" >/dev/null 2>&1 ;;
    apt)    apt-cache show "$pkg" >/dev/null 2>&1 ;;
    zypper) zypper --quiet search --match-exact "$pkg" >/dev/null 2>&1 ;;
    *)      return 1 ;;
  esac
}

in_aur() {
  local pkg="$1"
  [[ -n "$AUR_HELPER" ]] && "$AUR_HELPER" -Si "$pkg" >/dev/null 2>&1
}

# ------------------------------------------------------------------------------
# 3. Check repo availability and install dependencies
# ------------------------------------------------------------------------------
if [[ $DO_DEPS -eq 1 ]]; then
  declare -a TO_INSTALL_OFFICIAL=()
  declare -a TO_INSTALL_AUR=()
  declare -a MISSING_MANUAL=()
  declare -a ALREADY_INSTALLED=()

  info "Checking package availability..."
  for entry in "${PACKAGES[@]}"; do
    IFS='|' read -r id _ _ _ _ url desc <<< "$entry"
    pkg="$(pkg_for_pm "$entry")"

    if [[ -n "$pkg" ]] && is_installed "$pkg"; then
      ALREADY_INSTALLED+=("$id ($pkg)")
      continue
    fi

    if [[ "$PM" == "none" || -z "$pkg" ]]; then
      MISSING_MANUAL+=("$desc — $url")
    elif in_official_repo "$pkg"; then
      TO_INSTALL_OFFICIAL+=("$pkg")
    elif [[ "$PM" == "pacman" ]] && in_aur "$pkg"; then
      TO_INSTALL_AUR+=("$pkg")
    else
      MISSING_MANUAL+=("$id ($pkg): $desc — $url")
    fi
  done

  echo ""
  if [[ ${#ALREADY_INSTALLED[@]} -gt 0 ]]; then
    ok "${#ALREADY_INSTALLED[@]} packages already installed."
  fi

  if [[ ${#TO_INSTALL_OFFICIAL[@]} -gt 0 ]]; then
    echo ""
    info "Available to install from official repos (${#TO_INSTALL_OFFICIAL[@]}):"
    printf "    %s\n" "${TO_INSTALL_OFFICIAL[*]}"
    if [[ $DRY_RUN -eq 1 ]]; then
      case "$PM" in
        pacman) echo "  [dry-run] Would run: sudo pacman -S --needed ${TO_INSTALL_OFFICIAL[*]}" ;;
        dnf)    echo "  [dry-run] Would run: sudo dnf install -y ${TO_INSTALL_OFFICIAL[*]}" ;;
        apt)    echo "  [dry-run] Would run: sudo apt update && sudo apt install -y ${TO_INSTALL_OFFICIAL[*]}" ;;
        zypper) echo "  [dry-run] Would run: sudo zypper install -y ${TO_INSTALL_OFFICIAL[*]}" ;;
      esac
    else
      read -r -p "Install these packages now with $PM? [Y/n]: " ans
      if [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]; then
        sudo_start_keepalive
        case "$PM" in
          pacman) sudo pacman -S --needed "${TO_INSTALL_OFFICIAL[@]}" ;;
          dnf)    sudo dnf install -y "${TO_INSTALL_OFFICIAL[@]}" ;;
          apt)    sudo apt update && sudo apt install -y "${TO_INSTALL_OFFICIAL[@]}" ;;
          zypper) sudo zypper install -y "${TO_INSTALL_OFFICIAL[@]}" ;;
        esac
      else
        warn "Skipped official repo installation."
      fi
    fi
  fi

  if [[ ${#TO_INSTALL_AUR[@]} -gt 0 ]]; then
    echo ""
    info "Available to install from AUR via $AUR_HELPER (${#TO_INSTALL_AUR[@]}):"
    printf "    %s\n" "${TO_INSTALL_AUR[*]}"
    if [[ $DRY_RUN -eq 1 ]]; then
      echo "  [dry-run] Would run: $AUR_HELPER -S --needed ${TO_INSTALL_AUR[*]}"
    else
      read -r -p "Install these AUR packages now? [Y/n]: " ans
      if [[ -z "$ans" || "$ans" =~ ^[Yy]$ ]]; then
        sudo_start_keepalive
        "$AUR_HELPER" -S --needed "${TO_INSTALL_AUR[@]}"
      else
        warn "Skipped AUR installation."
      fi
    fi
  fi

  # External / manual items & missing packages
  echo ""
  info "External / manual dependencies & items not found in your repos:"

  if [[ ${#MISSING_MANUAL[@]} -gt 0 ]]; then
    for item in "${MISSING_MANUAL[@]}"; do
      warn "$item"
    done
  else
    ok "All tracked repo packages were found or already installed."
  fi

  if [[ ! -x /usr/local/bin/nvidia-gpu-sensors ]]; then
    warn "nvidia-gpu-sensors (optional, for GPU hotspot temp in Quickshell)"
    echo "      Download/build: https://github.com/philipl/nvidia-gpu-sensors"
    echo "      Requires installing binary to /usr/local/bin/nvidia-gpu-sensors and a NOPASSWD sudoers rule."
  fi

  if ! command -v luciole >/dev/null 2>&1; then
    warn "luciole (file manager & XDG FileChooser portal in hyprland-portals.conf)"
    echo "      Install it manually if you want the configured file picker, or edit xdg-desktop-portal/hyprland-portals.conf."
  fi

  if ! command -v colorsnap >/dev/null 2>&1; then
    warn "colorsnap (screenshot/color tool bound to SUPER+SHIFT+S)"
    echo "      Install it manually or rebind in ~/.config/hypr/modules/binds.lua."
  fi

  if command -v fc-list >/dev/null 2>&1; then
    FC_FAMILIES="$(fc-list : family 2>/dev/null || true)"
    for fam in "Material Symbols Rounded" "0xProto Nerd Font Mono" "Red Hat Display" "Adwaita Mono" "Noto Sans"; do
      if ! grep -Fqi "$fam" <<< "$FC_FAMILIES"; then
        warn "Font not detected by fontconfig: $fam"
      fi
    done
  fi
fi

# ------------------------------------------------------------------------------
# 4. Copy dotfiles into ~/.config/ (with backup & installed-file tracking)
# ------------------------------------------------------------------------------
if [[ $DO_FILES -eq 1 ]]; then
  echo ""
  BACKUP_DIR="$CFG/.rice-backup-$(date +%Y%m%d-%H%M%S)"
  DIRS=(
    hypr
    quickshell
    gtk-3.0
    gtk-4.0
    nwg-look
    qt6ct
    xdg-desktop-portal
    matugen
    kitty
    btop
    cava
    obs-studio/themes
    vesktop/themes
    luciole
    colorsnap
    heroic_themes
  )

  USE_RSYNC=0
  command -v rsync >/dev/null 2>&1 && USE_RSYNC=1

  if [[ $DRY_RUN -eq 1 ]]; then
    info "Dotfiles copy plan (dry-run, method: $([[ $USE_RSYNC -eq 1 ]] && echo rsync || echo cp)):"
    for d in "${DIRS[@]}"; do
      if [[ -e "$CFG/$d" ]]; then
        echo "  [dry-run] Would back up $CFG/$d -> $BACKUP_DIR/$d"
      fi
      echo "  [dry-run] Would copy    $REPO_DIR/$d/. -> $CFG/$d/"
    done
    echo "  [dry-run] Would record installed paths in $INSTALLED_LISTFILE"
    echo "  [dry-run] Would run: chmod +x $CFG/matugen/post-hook-scripts/*.sh"
  else
    read -r -p "Copy Chizus-dots configs into $CFG now? (existing files will be backed up) [Y/n]: " copy_ans
    if [[ -n "$copy_ans" && ! "$copy_ans" =~ ^[Yy]$ ]]; then
      info "Stopped before copying dotfiles. No existing configs were modified."
      exit 0
    fi

    backed_up=0
    for d in "${DIRS[@]}"; do
      if [[ -e "$CFG/$d" ]]; then
        mkdir -p "$BACKUP_DIR/$(dirname "$d")"
        cp -a "$CFG/$d" "$BACKUP_DIR/$d"
        backed_up=1
      fi
    done
    if [[ $backed_up -eq 1 ]]; then
      ok "Existing configs backed up to: $BACKUP_DIR"
    fi

    mkdir -p "$STATE_DIR"
    : > "$INSTALLED_LISTFILE"

    for d in "${DIRS[@]}"; do
      mkdir -p "$CFG/$d"
      if [[ $USE_RSYNC -eq 1 ]]; then
        rsync -a "$REPO_DIR/$d/" "$CFG/$d/"
      else
        cp -a "$REPO_DIR/$d/." "$CFG/$d/"
      fi
      # Record installed files for --uninstall
      (cd "$REPO_DIR/$d" && find . -type f -o -type l) | while read -r rel; do
        printf '%s/%s\n' "$CFG/$d" "${rel#./}" >> "$INSTALLED_LISTFILE"
      done
    done
    chmod +x "$CFG/matugen/post-hook-scripts/"*.sh 2>/dev/null || true

    ok "Dotfiles installed into $CFG (tracked in $INSTALLED_LISTFILE)"
  fi
fi

# ------------------------------------------------------------------------------
# 5. Post-install setup (GTK settings/symlinks & optional NVIDIA hotspot sensor)
# ------------------------------------------------------------------------------
has_nvidia_gpu() {
  if command -v nvidia-smi >/dev/null 2>&1; then
    return 0
  fi
  local vf
  for vf in /sys/class/drm/card*/device/vendor; do
    if [[ -r "$vf" ]] && grep -qi '^0x10de$' "$vf"; then
      return 0
    fi
  done
  return 1
}

if [[ $DO_FILES -eq 1 ]]; then
  echo ""
  info "Applying GTK settings & GTK4 symlinks..."
  GTK4_THEME_DIR="/usr/share/themes/adw-gtk3-dark/gtk-4.0"

  if [[ $DRY_RUN -eq 1 ]]; then
    if command -v gsettings >/dev/null 2>&1; then
      echo "  [dry-run] Would run: gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark'"
      echo "  [dry-run] Would run: gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark'"
      echo "  [dry-run] Would run: gsettings set org.gnome.desktop.interface cursor-theme 'Bibata-Modern-Classic'"
      echo "  [dry-run] Would run: gsettings set org.gnome.desktop.interface cursor-size 12"
      echo "  [dry-run] Would run: gsettings set org.gnome.desktop.interface font-name 'Noto Sans 10'"
      echo "  [dry-run] Would run: gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark'"
    else
      echo "  [dry-run] gsettings not found; would skip GTK gsettings step."
    fi
    if [[ -d "$GTK4_THEME_DIR" ]]; then
      echo "  [dry-run] Would symlink $GTK4_THEME_DIR/assets -> $CFG/gtk-4.0/assets"
      echo "  [dry-run] Would symlink $GTK4_THEME_DIR/gtk-dark.css -> $CFG/gtk-4.0/gtk-dark.css"
    else
      echo "  [dry-run] $GTK4_THEME_DIR not found yet (install adw-gtk3: https://github.com/lassekongo83/adw-gtk3)"
    fi
  else
    if command -v gsettings >/dev/null 2>&1; then
      gsettings set org.gnome.desktop.interface gtk-theme 'adw-gtk3-dark' 2>/dev/null || true
      gsettings set org.gnome.desktop.interface icon-theme 'Papirus-Dark' 2>/dev/null || true
      gsettings set org.gnome.desktop.interface cursor-theme 'Bibata-Modern-Classic' 2>/dev/null || true
      gsettings set org.gnome.desktop.interface cursor-size 12 2>/dev/null || true
      gsettings set org.gnome.desktop.interface font-name 'Noto Sans 10' 2>/dev/null || true
      gsettings set org.gnome.desktop.interface color-scheme 'prefer-dark' 2>/dev/null || true
      ok "Applied GTK gsettings."
    else
      warn "gsettings not found — install glib2 or apply theme manually."
    fi
    if [[ -d "$GTK4_THEME_DIR" ]]; then
      mkdir -p "$CFG/gtk-4.0"
      ln -sfn "$GTK4_THEME_DIR/assets" "$CFG/gtk-4.0/assets"
      ln -sfn "$GTK4_THEME_DIR/gtk-dark.css" "$CFG/gtk-4.0/gtk-dark.css"
      ok "Recreated GTK4 symlinks from $GTK4_THEME_DIR."
    else
      warn "adw-gtk3-dark not found at $GTK4_THEME_DIR — install it from https://github.com/lassekongo83/adw-gtk3"
    fi
  fi
fi

# Optional NVIDIA hotspot sensor build/install (only when an NVIDIA GPU is detected)
if has_nvidia_gpu && [[ ! -x /usr/local/bin/nvidia-gpu-sensors ]]; then
  echo ""
  info "NVIDIA GPU detected — optional hotspot sensor (nvidia-gpu-sensors)"
  echo "  Repo: https://github.com/philipl/nvidia-gpu-sensors"
  if [[ $DRY_RUN -eq 1 ]]; then
    echo "  [dry-run] Would prompt to clone, build (meson/ninja), and install nvidia-gpu-sensors to /usr/local/bin/nvidia-gpu-sensors"
  else
    read -r -p "Clone, build, and install nvidia-gpu-sensors now? (requires git, meson, ninja, gcc) [y/N]: " nv_ans
    if [[ "$nv_ans" =~ ^[Yy]$ ]]; then
      if command -v git >/dev/null 2>&1 && command -v meson >/dev/null 2>&1 && command -v ninja >/dev/null 2>&1; then
        sudo_start_keepalive
        nv_tmp="$(mktemp -d)"
        git clone https://github.com/philipl/nvidia-gpu-sensors.git "$nv_tmp/nvidia-gpu-sensors"
        meson setup "$nv_tmp/nvidia-gpu-sensors/build" "$nv_tmp/nvidia-gpu-sensors"
        ninja -C "$nv_tmp/nvidia-gpu-sensors/build"
        sudo install -m 0755 "$nv_tmp/nvidia-gpu-sensors/build/nvidia-gpu-sensors" /usr/local/bin/nvidia-gpu-sensors
        rm -rf "$nv_tmp"
        ok "Installed /usr/local/bin/nvidia-gpu-sensors"
        echo "  To let Quickshell read hotspot temps without a password, add this line via 'sudo visudo':"
        echo "    $(whoami) ALL=(root) NOPASSWD: /usr/local/bin/nvidia-gpu-sensors --query hot"
      else
        warn "Missing build tools (git, meson, ninja). Install them or build manually from https://github.com/philipl/nvidia-gpu-sensors"
      fi
    else
      warn "Skipped nvidia-gpu-sensors. You can install it later from https://github.com/philipl/nvidia-gpu-sensors"
    fi
  fi
fi

echo ""
info "Post-install checklist:"
echo "  1. Put wallpapers in ~/Pictures/wallpapers/ so Quickshell's Wallpaper Picker finds them (ALT+F9)."
if has_nvidia_gpu && [[ ! -x /usr/local/bin/nvidia-gpu-sensors ]]; then
  echo "  2. Optional NVIDIA hotspot sensor: https://github.com/philipl/nvidia-gpu-sensors"
  echo "     (install to /usr/local/bin/nvidia-gpu-sensors + NOPASSWD sudoers rule for '--query hot')"
  echo "  3. Reload Hyprland or log out and back in."
else
  echo "  2. Reload Hyprland or log out and back in."
fi
echo ""
ok "Done!"
