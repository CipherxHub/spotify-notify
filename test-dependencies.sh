#!/usr/bin/env bash
# Dependency checker for spotify-notify
# Run this before installing to check if all dependencies are met

echo "🔍 Checking dependencies for Spotify Notify..."
echo ""

missing_deps=()

# Check playerctl
if command -v playerctl &>/dev/null; then
    echo "✅ playerctl: $(playerctl --version)"
else
    echo "❌ playerctl: NOT FOUND"
    missing_deps+=("playerctl")
fi

# Check curl
if command -v curl &>/dev/null; then
    echo "✅ curl: $(curl --version | head -n1)"
else
    echo "❌ curl: NOT FOUND"
    missing_deps+=("curl")
fi

# Check notify-send
if command -v notify-send &>/dev/null; then
    echo "✅ notify-send: FOUND"
else
    echo "❌ notify-send: NOT FOUND (install libnotify-bin)"
    missing_deps+=("libnotify-bin")
fi

# Check if Spotify is running
echo ""
if playerctl --player=spotify status &>/dev/null; then
    echo "✅ Spotify: RUNNING"
    echo "   Current track: $(playerctl --player=spotify metadata title 2>/dev/null)"
else
    echo "⚠️  Spotify: NOT RUNNING (start Spotify to test notifications)"
fi

echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ ${#missing_deps[@]} -eq 0 ]; then
    echo "🎉 All dependencies satisfied!"
    echo ""
    echo "You're ready to run: ./spotify-notify.sh"
    exit 0
else
    echo "❌ Missing dependencies: ${missing_deps[*]}"
    echo ""
    echo "Install with:"
    echo "  sudo apt install ${missing_deps[*]}"
    echo ""
    echo "After installation, run this script again to verify."
    exit 1
fi