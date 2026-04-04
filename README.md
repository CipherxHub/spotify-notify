# 🎵 Spotify Album Art Notifications for Linux

A lightweight bash script that displays **desktop notifications with album art** when your Spotify track changes on Linux.

![Demo Screenshot](screenshots/notification-demo.png)

## ✨ Features

- 🎨 **Album art thumbnails** in notifications
- ⚡ **Lightweight** - pure bash, no heavy dependencies
- 🔄 **Smart caching** - downloads album art only once per album
- 🧹 **Auto-cleanup** - manages cache to prevent disk bloat
- 🚀 **Plug & play** - works with any Linux distro using `notify-send`

## 🛠️ Dependencies

Install these packages using your distribution's package manager:
```bash
# Debian/Ubuntu/Linux Mint
sudo apt install playerctl curl libnotify-bin

# Fedora
sudo dnf install playerctl curl libnotify

# Arch Linux
sudo pacman -S playerctl curl libnotify
```

## 📥 Installation

### Quick Install
```bash
# Clone the repository
git clone https://github.com/YOUR_USERNAME/spotify-notify.git
cd spotify-notify

# Make the script executable
chmod +x spotify-notify.sh

# Run it
./spotify-notify.sh
```

### Auto-start on Login (Optional)

#### Method 1: Using systemd (Recommended)

Create a systemd user service:
```bash
mkdir -p ~/.config/systemd/user
nano ~/.config/systemd/user/spotify-notify.service
```

Add this content:
```ini
[Unit]
Description=Spotify Album Art Notifications
After=graphical-session.target

[Service]
Type=simple
ExecStart=/home/YOUR_USERNAME/spotify-notify/spotify-notify.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
```

Enable and start:
```bash
systemctl --user enable spotify-notify.service
systemctl --user start spotify-notify.service
```

Check status:
```bash
systemctl --user status spotify-notify.service
```

#### Method 2: Desktop Autostart Entry
```bash
mkdir -p ~/.config/autostart
cat > ~/.config/autostart/spotify-notify.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Spotify Notifications
Exec=/home/YOUR_USERNAME/spotify-notify/spotify-notify.sh
X-GNOME-Autostart-enabled=true
EOF
```

## 🔧 How It Works

1. **Monitors Spotify** using `playerctl` for track changes
2. **Fetches album art** from Spotify's CDN via the MPRIS metadata
3. **Caches images** locally in `~/.cache/spotify-notify/` (MD5 hash-based filenames)
4. **Sends notifications** using `notify-send` with the cached album art
5. **Auto-exits** when Spotify is closed to save resources

## 🐛 Troubleshooting

### Notifications show but no album art

**Check if playerctl can access album art:**
```bash
playerctl --player=spotify metadata mpris:artUrl
```

If it returns a URL, the script should work. If empty, Spotify might not be providing metadata.

### Script doesn't detect Spotify

**Verify Spotify is running and playerctl detects it:**
```bash
playerctl --player=spotify status
```

### Notifications don't appear at all

**Test your notification system:**
```bash
notify-send "Test" "If you see this, notifications work!"
```

If that fails, check your notification daemon is running:
```bash
ps aux | grep -E 'dunst|notify-osd|mako|notification-daemon'
```

### Permission denied errors

Make sure the script is executable:
```bash
chmod +x spotify-notify.sh
```

## 🎨 Customization

### Change notification duration

Edit line with `notify-send` and modify `-t` value (in milliseconds):
```bash
notify-send -a "Spotify" -i "$icon" "Now Playing" "$track" -t 5000  # 5 seconds
```

### Change cache directory

Modify the `CACHE_DIR` variable at the top of the script:
```bash
CACHE_DIR="$HOME/.local/share/spotify-notify"  # Your custom path
```

### Adjust polling interval

Change the `sleep 1` at the end of the while loop:
```bash
sleep 2  # Check every 2 seconds instead of 1
```

## 🤝 Contributing

Contributions are welcome! Please feel free to submit a Pull Request.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/AmazingFeature`)
3. Commit your changes (`git commit -m 'Add some AmazingFeature'`)
4. Push to the branch (`git push origin feature/AmazingFeature`)
5. Open a Pull Request

## 📝 Known Issues

- Album art may not appear for local files or podcasts (limitation of Spotify's MPRIS implementation)
- Very rapid track changes might cause notification spam (polling-based detection)

## 💡 Why This Script?

Many Linux users experience Spotify notifications without album art thumbnails. This happens because:

1. **Spotify's Linux client** doesn't natively show album art in notifications
2. **MPRIS metadata** provides the album art URL, but notification daemons don't auto-download it
3. **Existing solutions** are often overcomplicated or use heavy frameworks

This script bridges that gap with a simple, efficient bash solution.

## 📜 License

MIT License - see [LICENSE](LICENSE) file for details

## 🙏 Acknowledgments

- [playerctl](https://github.com/altdesktop/playerctl) - For MPRIS control
- The Linux audio community for MPRIS standardization

## ⭐ Star This Repo

If this script saved you time, consider starring the repo! It helps others discover it.

---

**Made with ❤️ for the Linux community**

*Having issues? [Open an issue](https://github.com/YOUR_USERNAME/spotify-notify/issues) or check [Discussions](https://github.com/YOUR_USERNAME/spotify-notify/discussions)*