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

# Banner
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo -e "${BLUE}   🎵 Spotify Notify - Auto Installer v1.0.0${NC}"
echo -e "${BLUE}════════════════════════════════════════════════${NC}"
echo ""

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

# Check if running from correct directory
if [[ ! -f "spotify-notify.sh" ]]; then
    print_error "spotify-notify.sh not found in current directory!"
    print_info "Please run this script from the spotify-notify folder"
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
    missing_deps+=("libnotify-bin")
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

chmod +x spotify-notify.sh 2>/dev/null
print_success "Made spotify-notify.sh executable"

if [[ -f "test-dependencies.sh" ]]; then
    chmod +x test-dependencies.sh 2>/dev/null
    print_success "Made test-dependencies.sh executable"
fi

echo ""

# Step 4: Ask about auto-start
echo -e "${YELLOW}Step 4: Auto-start configuration${NC}"
echo ""
print_info "Do you want to enable auto-start on login?"
print_info "The script will start automatically when you log in"
echo ""

read -p "Enable auto-start? (y/n): " -n 1 -r
echo ""
echo ""

if [[ $REPLY =~ ^[Yy]$ ]]; then
    # Detect init system
    if command -v systemctl &>/dev/null; then
        # Use systemd
        echo -e "${BLUE}Setting up systemd user service...${NC}"
        
        # Create systemd user directory
        mkdir -p ~/.config/systemd/user
        
        # Get absolute path to script
        SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/spotify-notify.sh"
        
        # Create service file
        cat > ~/.config/systemd/user/spotify-notify.service <<EOF
[Unit]
Description=Spotify Album Art Notifications
After=graphical-session.target

[Service]
Type=simple
ExecStart=$SCRIPT_PATH
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
        
        print_success "Created systemd service file"
        
        # Reload systemd
        systemctl --user daemon-reload 2>/dev/null
        print_success "Reloaded systemd daemon"
        
        # Enable service
        if systemctl --user enable spotify-notify.service 2>/dev/null; then
            print_success "Enabled auto-start"
        else
            print_error "Failed to enable service"
            exit 1
        fi
        
        # Start service
        if systemctl --user start spotify-notify.service 2>/dev/null; then
            print_success "Started service"
        else
            print_warning "Service started but may need Spotify running"
        fi
        
        echo ""
        print_success "Auto-start configured via systemd!"
        echo ""
        print_info "Useful commands:"
        echo -e "  ${BLUE}systemctl --user status spotify-notify.service${NC}  # Check status"
        echo -e "  ${BLUE}systemctl --user stop spotify-notify.service${NC}    # Stop service"
        echo -e "  ${BLUE}systemctl --user restart spotify-notify.service${NC} # Restart service"
        echo -e "  ${BLUE}journalctl --user -u spotify-notify.service -f${NC}  # View logs"
        
    else
        # Fallback to desktop autostart file
        echo -e "${BLUE}Setting up desktop autostart entry...${NC}"
        
        mkdir -p ~/.config/autostart
        
        # Get absolute path to script
        SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/spotify-notify.sh"
        
        cat > ~/.config/autostart/spotify-notify.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Spotify Notifications
Comment=Show album art in Spotify notifications
Exec=$SCRIPT_PATH
Icon=spotify
Terminal=false
X-GNOME-Autostart-enabled=true
StartupNotify=false
Categories=Audio;
EOF
        
        print_success "Created desktop autostart entry"
        print_success "Auto-start configured!"
        echo ""
        print_info "To disable: rm ~/.config/autostart/spotify-notify.desktop"
    fi
    
else
    print_info "Skipped auto-start setup"
    echo ""
    print_info "You can run the script manually anytime with:"
    echo -e "  ${BLUE}./spotify-notify.sh${NC}"
fi

echo ""
echo -e "${GREEN}════════════════════════════════════════════════${NC}"
echo -e "${GREEN}   ✅ Installation Complete!${NC}"
echo -e "${GREEN}════════════════════════════════════════════════${NC}"
echo ""

# Final instructions
if [[ $REPLY =~ ^[Yy]$ ]]; then
    if command -v systemctl &>/dev/null; then
        print_info "The service is now running in the background"
        print_info "Play a song in Spotify to see notifications!"
    else
        print_info "The script will start automatically on next login"
        print_info "To start now, run: ./spotify-notify.sh"
    fi
else
    print_info "To start notifications, run:"
    echo -e "  ${BLUE}./spotify-notify.sh${NC}"
fi

echo ""
print_info "Cache location: ~/.cache/spotify-notify/"
print_info "Cache limit: 30 albums (configurable in script)"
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