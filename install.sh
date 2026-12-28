#!/usr/bin/env bash
# Auto-installer for Spotify Notify
# Author: CipherxHub 
# Version: 1.0.0

set -e  # Exit on any error

# Color codes for pretty output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Function to print colored messages
print_success() {
    echo -e "${GREEN}✅ $1${NC}"
}

print_error() {
    echo -e "${RED}❌ $1${NC}"
}

print_warning() {
    echo -e "${YELLOW}⚠️  $1${NC}"
}

print_info() {
    echo -e "${BLUE}ℹ️  $1${NC}"
}

usage() {
    cat <<USAGE
Usage: ./install.sh [options]

Options:
  -y, --yes         Enable auto-start without asking
  --no-autostart    Check and prepare everything, but do not set up auto-start
  --uninstall       Stop spotify-notify and remove auto-start
  --purge           Like --uninstall, and also delete the cache and config file
  -h, --help        Show this help
USAGE
}

# Absolute path, so the installer works from any directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT_PATH="$SCRIPT_DIR/spotify-notify.sh"

# XDG paths must be absolute; anything else is ignored, as the spec requires
CONFIG_HOME="${XDG_CONFIG_HOME:-}"
[[ "$CONFIG_HOME" == /* ]] || CONFIG_HOME="$HOME/.config"
CACHE_HOME="${XDG_CACHE_HOME:-}"
[[ "$CACHE_HOME" == /* ]] || CACHE_HOME="$HOME/.cache"

SERVICE_FILE="$CONFIG_HOME/systemd/user/spotify-notify.service"
DESKTOP_FILE="$CONFIG_HOME/autostart/spotify-notify.desktop"

# systemctl can be installed without a running user manager (containers, other
# init systems), so ask it something instead of only looking for the command
has_systemd_user() {
    command -v systemctl &>/dev/null && systemctl --user show-environment &>/dev/null
}

remove_service() {
    [[ -e "$SERVICE_FILE" ]] || return 0
    if has_systemd_user; then
        systemctl --user disable --now spotify-notify.service &>/dev/null || true
    fi
    rm -f -- "$SERVICE_FILE"
    if has_systemd_user; then
        systemctl --user daemon-reload &>/dev/null || true
    fi
    print_success "Removed systemd service"
}

remove_desktop_entry() {
    [[ -e "$DESKTOP_FILE" ]] || return 0
    rm -f -- "$DESKTOP_FILE"
    print_success "Removed desktop autostart entry"
}

uninstall() {
    remove_service
    remove_desktop_entry
    if [[ "$1" == purge ]]; then
        rm -rf -- "$CACHE_HOME/spotify-notify" "$CONFIG_HOME/spotify-notify"
        print_success "Deleted cache and config file"
    else
        print_info "Kept the cache and config file (delete them with: ./install.sh --purge)"
    fi
    print_success "Auto-start is removed"
    print_info "To remove the program itself, delete $SCRIPT_DIR"
}

setup_systemd() {
    local path="$SCRIPT_PATH"
    # Quote the path for systemd: \ and " are escaped, % starts a specifier
    path="${path//\\/"\\\\"}"
    path="${path//\"/"\\\""}"
    path="${path//%/%%}"

    echo -e "${BLUE}Setting up systemd user service...${NC}"
    mkdir -p -- "${SERVICE_FILE%/*}"
    cat > "$SERVICE_FILE" <<EOF
[Unit]
Description=Spotify Album Art Notifications
After=graphical-session.target

[Service]
Type=simple
ExecStart="$path" --wait
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
    print_success "Created systemd service file"

    if ! systemctl --user daemon-reload || ! systemctl --user enable spotify-notify.service; then
        print_warning "Could not enable the systemd service"
        remove_service
        return 1
    fi
    print_success "Enabled auto-start"

    # restart, so that running the installer again also applies changes
    if systemctl --user restart spotify-notify.service; then
        print_success "Started service"
    else
        print_warning "Service did not start, see: journalctl --user -u spotify-notify.service"
    fi
    remove_desktop_entry  # Two auto-start entries are one too many

    echo ""
    print_success "Auto-start configured via systemd!"
    echo ""
    print_info "Useful commands:"
    echo -e "  ${BLUE}systemctl --user status spotify-notify.service${NC}  # Check status"
    echo -e "  ${BLUE}systemctl --user stop spotify-notify.service${NC}    # Stop service"
    echo -e "  ${BLUE}systemctl --user restart spotify-notify.service${NC} # Restart service"
    echo -e "  ${BLUE}journalctl --user -u spotify-notify.service -f${NC}  # View logs"
}

setup_desktop_entry() {
    local path="$SCRIPT_PATH" char
    # Quote the path for Exec: escape \ " ` $ inside the quotes, then escape
    # each backslash once more for the .desktop file, and double each %
    for char in \\ '"' '`' '$'; do
        path="${path//"$char"/"\\$char"}"
    done
    path="${path//\\/"\\\\"}"
    path="${path//%/%%}"

    echo -e "${BLUE}Setting up desktop autostart entry...${NC}"
    mkdir -p -- "${DESKTOP_FILE%/*}"
    cat > "$DESKTOP_FILE" <<EOF
[Desktop Entry]
Type=Application
Name=Spotify Notifications
Comment=Show album art in Spotify notifications
Exec="$path" --wait
Icon=spotify
Terminal=false
X-GNOME-Autostart-enabled=true
StartupNotify=false
Categories=Audio;
EOF
    print_success "Created desktop autostart entry"
    print_success "Auto-start configured!"
    echo ""
    print_info "To disable: ./install.sh --uninstall"
}

autostart="ask"
action="install"
while (( $# > 0 )); do
    case "$1" in
        -y | --yes) autostart="yes" ;;
        --no-autostart) autostart="no" ;;
        --uninstall) action="uninstall" ;;
        --purge) action="purge" ;;
        -h | --help) usage; exit 0 ;;
        *)
            print_error "Unknown option: $1"
            usage
            exit 2 ;;
    esac
    shift
done

if [[ "$action" != install ]]; then
    uninstall "$action"
    exit 0
fi

# Banner
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo -e "${BLUE}   🎵 Spotify Notify - Auto Installer v1.0.0${NC}"
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo ""

if [[ ! -f "$SCRIPT_PATH" ]]; then
    print_error "spotify-notify.sh not found in $SCRIPT_DIR!"
    print_info "Please keep install.sh in the spotify-notify folder"
    exit 1
fi

# Step 1: Check dependencies
echo -e "${YELLOW}Step 1: Checking dependencies...${NC}"
echo ""

missing_deps=()

# Check playerctl
if command -v playerctl &>/dev/null; then
    print_success "playerctl: $(playerctl --version 2>&1 | head -n1)"
else
    print_error "playerctl: NOT FOUND"
    missing_deps+=("playerctl")
fi

# Check curl
if command -v curl &>/dev/null; then
    print_success "curl: $(curl --version 2>&1 | head -n1 | cut -d' ' -f1-2)"
else
    print_error "curl: NOT FOUND"
    missing_deps+=("curl")
fi

# Check notify-send
if command -v notify-send &>/dev/null; then
    print_success "notify-send: FOUND"
else
    print_error "notify-send: NOT FOUND"
    # Debian and Ubuntu ship notify-send in a package of its own
    if command -v apt &>/dev/null; then
        missing_deps+=("libnotify-bin")
    else
        missing_deps+=("libnotify")
    fi
fi

echo ""

# If missing dependencies, show install command and exit
if [ ${#missing_deps[@]} -gt 0 ]; then
    print_error "Missing required dependencies!"
    echo ""
    print_info "Install missing packages with:"
    
    # Detect package manager
    if command -v apt &>/dev/null; then
        echo -e "  ${BLUE}sudo apt install ${missing_deps[*]}${NC}"
    elif command -v dnf &>/dev/null; then
        echo -e "  ${BLUE}sudo dnf install ${missing_deps[*]}${NC}"
    elif command -v pacman &>/dev/null; then
        echo -e "  ${BLUE}sudo pacman -S ${missing_deps[*]}${NC}"
    else
        echo -e "  ${BLUE}Use your package manager to install: ${missing_deps[*]}${NC}"
    fi
    
    echo ""
    print_info "After installing, run this script again"
    exit 1
fi

print_success "All dependencies satisfied!"
echo ""

# Step 2: Check if Spotify is installed (warning only, not fatal)
echo -e "${YELLOW}Step 2: Checking for Spotify...${NC}"
if command -v spotify &>/dev/null; then
    print_success "Spotify is installed"
else
    print_warning "Spotify not found in PATH (you may have installed it via Snap/Flatpak)"
fi

# Check if Spotify is running
if playerctl --player=spotify status &>/dev/null; then
    current_track=$(playerctl --player=spotify metadata title 2>/dev/null || echo "Unknown")
    print_success "Spotify is running - Currently playing: $current_track"
else
    print_warning "Spotify is not running (start it to test notifications)"
fi
echo ""

# Step 3: Set permissions
echo -e "${YELLOW}Step 3: Setting file permissions...${NC}"

for file in spotify-notify.sh test-dependencies.sh; do
    [[ -f "$SCRIPT_DIR/$file" ]] || continue
    if [[ -x "$SCRIPT_DIR/$file" ]] || chmod +x "$SCRIPT_DIR/$file"; then
        print_success "$file is executable"
    else
        print_error "Could not make $file executable"
        exit 1
    fi
done

echo ""

# Step 4: Ask about auto-start
echo -e "${YELLOW}Step 4: Auto-start configuration${NC}"
echo ""
if [[ "$autostart" == ask ]]; then
    print_info "Do you want to enable auto-start on login?"
    print_info "The script will start automatically when you log in"
    echo ""
    REPLY=""
    # Without a terminal there is no answer, which counts as no
    read -p "Enable auto-start? (y/n): " -n 1 -r || true
    echo ""
    echo ""
    autostart="no"
    [[ "$REPLY" =~ ^[Yy]$ ]] && autostart="yes"
fi

started="no"
if [[ "$autostart" == yes ]]; then
    if has_systemd_user && setup_systemd; then
        started="yes"
    else
        setup_desktop_entry
    fi
else
    print_info "Skipped auto-start setup"
    echo ""
    print_info "You can run the script manually anytime with:"
    echo -e "  ${BLUE}$SCRIPT_PATH${NC}"
fi

echo ""
echo -e "${GREEN}════════════════════════════════════════════════${NC}"
echo -e "${GREEN}   ✅ Installation Complete!${NC}"
echo -e "${GREEN}════════════════════════════════════════════════${NC}"
echo ""

# Final instructions
if [[ "$started" == yes ]]; then
    print_info "The service is now running in the background"
    print_info "Play a song in Spotify to see notifications!"
elif [[ "$autostart" == yes ]]; then
    print_info "The script will start automatically on next login"
    print_info "To start now, run: $SCRIPT_PATH --wait"
else
    print_info "To start notifications, run:"
    echo -e "  ${BLUE}$SCRIPT_PATH${NC}"
fi

echo ""
print_info "Cache location: $CACHE_HOME/spotify-notify/"
print_info "Settings: copy config.example to $CONFIG_HOME/spotify-notify/config"
echo ""

# Check if Spotify is running for immediate test
if playerctl --player=spotify status &>/dev/null; then
    print_success "Spotify is running - notifications should appear when you change tracks!"
else
    print_warning "Start Spotify and play a song to test notifications"
fi

echo ""
print_info "For troubleshooting, run: ./test-dependencies.sh"
print_info "Report issues: https://github.com/cipherxhub/spotify-notify/issues"
echo ""
echo -e "${BLUE}Enjoy your enhanced Spotify experience! 🎵${NC}"
echo ""

exit 0