
# 🎵 Spotify Album Art Notifications for Linux

A lightweight bash script that displays **desktop notifications with album art** when your Spotify track changes on Linux.

![Demo Screenshot](screenshots/notification-demo.png)

## ✨ Features

- 🎨 **Album art thumbnails** in notifications
- ⚡ **Lightweight** - pure bash, minimal resource usage (~5MB RAM)
- 💾 **Smart caching** - keeps last 30 albums, auto-cleanup
- 🔄 **Persistent cache** - survives script restarts for faster notifications
- 🧹 **Auto-cleanup** - manages disk space automatically
- 🚀 **Plug & play** - works with any Linux distro using `notify-send`
- 🔧 **Configurable** - adjust cache size and polling interval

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

### ⚡ Quick Install (Recommended)
```bash
# Clone the repository
git clone https://github.com/cipherxhub/spotify-notify.git
cd spotify-notify

# Run the installer
chmod +x install.sh
./install.sh
```

The installer will:
1. ✅ Check all dependencies (playerctl, curl, notify-send)
2. ✅ Set correct file permissions
3. ✅ Ask if you want auto-start on login
4. ✅ Configure systemd service OR desktop autostart
5. ✅ Start the service immediately (if systemd available)

**That's it!** Play a song in Spotify and watch the notifications appear. 🎵

---

### 🔧 Manual Installation (Advanced Users)

If you prefer manual setup:
```bash
# 1. Clone the repository
git clone https://github.com/cipherxhub/spotify-notify.git
cd spotify-notify

# 2. Check dependencies
chmod +x test-dependencies.sh
./test-dependencies.sh

# 3. Make executable
chmod +x spotify-notify.sh

# 4. Run manually
./spotify-notify.sh
```

For auto-start setup, see the [Auto-start on Login](#-auto-start-on-login) section.
---

## 🚀 Auto-start on Login

Choose the method that works best for your system:

### Method 1: Systemd User Service (Recommended - No manual edits needed!)

**One-command setup:**
```bash
mkdir -p ~/.config/systemd/user && cat > ~/.config/systemd/user/spotify-notify.service <<EOF
[Unit]
Description=Spotify Album Art Notifications
After=graphical-session.target

[Service]
Type=simple
ExecStart=$HOME/spotify-notify/spotify-notify.sh
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
EOF
```

**Enable and start:**
```bash
systemctl --user daemon-reload
systemctl --user enable spotify-notify.service
systemctl --user start spotify-notify.service
```

**Verify it's running:**
```bash
systemctl --user status spotify-notify.service
```

---

### Method 2: Desktop Autostart Entry (Simpler, works everywhere)

**One-liner setup:**
```bash
mkdir -p ~/.config/autostart && cat > ~/.config/autostart/spotify-notify.desktop <<EOF
[Desktop Entry]
Type=Application
Name=Spotify Notifications
Comment=Show album art in Spotify notifications
Exec=$HOME/spotify-notify/spotify-notify.sh
Icon=spotify
Terminal=false
X-GNOME-Autostart-enabled=true
StartupNotify=false
EOF
```

**To disable:** Simply delete the autostart file
```bash
rm ~/.config/autostart/spotify-notify.desktop
```

---

### Method 3: Crontab (Alternative)

```bash
crontab -e
```

Add this line:
```
@reboot sleep 30 && /home/YOUR_USERNAME/spotify-notify/spotify-notify.sh &
```

---

## 🔧 How It Works

1. **Monitors Spotify** using `playerctl` for track changes via MPRIS
2. **Fetches album art** from Spotify's CDN using the metadata URL
3. **Caches images** locally in `~/.cache/spotify-notify/` (MD5 hash-based filenames)
4. **Smart cleanup** keeps only the last 30 albums (configurable)
5. **Sends notifications** using `notify-send` with the cached album art
6. **Auto-exits** when Spotify is closed to save resources

## 💾 Cache Management

The script automatically manages its cache intelligently:

- **Location**: `~/.cache/spotify-notify/`
- **Default limit**: 30 album arts (customizable)
- **Persistence**: Cache survives script restarts
- **Auto-cleanup**: Oldest images deleted when limit exceeded
- **Disk usage**: Typically 5-15 MB for 30 albums

### Customize Cache Size

Edit `spotify-notify.sh` and change this line:
```bash
MAX_CACHE_FILES=30  # Change to 50, 100, or any number you want
```

### Manual Cache Operations

```bash
# View cache size
du -sh ~/.cache/spotify-notify/

# View number of cached albums
ls ~/.cache/spotify-notify/ | wc -l

# Manually clear cache
rm -rf ~/.cache/spotify-notify/

# View oldest cached albums
ls -lt ~/.cache/spotify-notify/ | tail -10

# View newest cached albums
ls -lt ~/.cache/spotify-notify/ | head -10
```

---

## 🐛 Troubleshooting

### Run Dependency Checker First

```bash
./test-dependencies.sh
```

This will show you exactly what's missing.

---

### Notifications show but no album art

**Check if playerctl can access album art:**
```bash
playerctl --player=spotify metadata mpris:artUrl
```

✅ If it returns a URL like `https://i.scdn.co/image/...`, the script should work  
❌ If empty, Spotify might not be providing metadata

**Solution:** Restart Spotify and try again

---

### Script doesn't detect Spotify

**Verify Spotify is running and playerctl detects it:**
```bash
playerctl --player=spotify status
```

Should return: `Playing` or `Paused`

**If you see an error:**
- Make sure Spotify is actually running
- Try restarting Spotify
- Check if `playerctl` is installed: `playerctl --version`

---

### Notifications don't appear at all

**Test your notification system:**
```bash
notify-send "Test" "If you see this, notifications work!"
```

❌ **If that fails**, check your notification daemon is running:
```bash
ps aux | grep -E 'dunst|notify-osd|mako|notification-daemon|cinnamon'
```

**For Cinnamon users:** Make sure notifications aren't disabled in system settings

---

### Album art is too small (Cinnamon users)

Cinnamon limits notification icon size to 128px by default. Increase it:

```bash
gsettings set org.cinnamon.desktop.notifications icon-size 128
```

For **larger icons**, consider switching to [Dunst](https://dunst-project.org/) which allows custom icon sizes.

---

### Script keeps running after Spotify closes

This shouldn't happen. If it does:
```bash
# Kill the script manually
pkill -f spotify-notify.sh

# Check for running instances
ps aux | grep spotify-notify
```

---

### Permission denied errors

Make sure the script is executable:
```bash
chmod +x spotify-notify.sh
```

---

### Multiple Spotify instances issue

The script monitors only the first detected Spotify instance. If you're running multiple instances (e.g., web player + desktop app), it might not work as expected.

---

## 🎨 Customization

### Change notification duration

Edit the script and modify the `-t` value (in milliseconds):
```bash
notify-send -a "Spotify" -i "$icon" \
    -h "int:image-size:128" \
    "Now Playing" "$track" -t 5000  # 5 seconds instead of 10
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

### Change cache limit

Modify `MAX_CACHE_FILES` at the top of the script:
```bash
MAX_CACHE_FILES=50  # Keep 50 albums instead of 30
```

---

## ⚠️ Known Limitations

- **Small album art on Cinnamon**: Cinnamon desktop environment limits notification icons to 128px. This is a desktop limitation, not a script issue. Consider using Dunst for larger icons (up to 512px).
- **Local files**: Album art may not appear for locally stored music files (limitation of Spotify's MPRIS implementation)
- **Podcasts**: Spotify's MPRIS doesn't always provide podcast artwork
- **Network issues**: If album art fails to download, the default Spotify icon is shown instead
- **Multiple Spotify instances**: Script only monitors the first detected Spotify instance
- **Very rapid track changes**: Might cause notification spam due to polling-based detection

---

## 🤝 Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) for details.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Test thoroughly on at least 2 different distros
4. Commit your changes (`git commit -m 'Add amazing feature'`)
5. Push to the branch (`git push origin feature/amazing-feature`)
6. Open a Pull Request

---

## 💡 Why This Script?

Many Linux users experience Spotify notifications without album art thumbnails. This happens because:

1. **Spotify's Linux client** doesn't natively show album art in notifications
2. **MPRIS metadata** provides the album art URL, but notification daemons don't auto-download it
3. **Existing solutions** are often overcomplicated, use heavy frameworks, or don't handle caching properly

This script bridges that gap with a **simple, efficient, production-ready bash solution** that just works.

---

## 📊 Performance

- **RAM usage**: ~5MB (minimal footprint)
- **CPU usage**: Negligible (<0.1% on modern systems)
- **Disk usage**: 5-15MB for 30 cached albums
- **Network**: Only downloads each album art once (smart caching)
- **Startup time**: Instant (<1 second)

---

## 🧪 Tested On

- ✅ Ubuntu 22.04 LTS
- ✅ Linux Mint 21.x (Cinnamon)
- ✅ Debian 11/12
- ✅ Fedora 38+
- ✅ Arch Linux
- ✅ Pop!_OS 22.04
- ✅ Manjaro

Should work on any Linux distribution with `playerctl`, `curl`, and `libnotify`.

---

## 📜 License

MIT License - see [LICENSE](LICENSE) file for details

---

## 🙏 Acknowledgments

- [playerctl](https://github.com/altdesktop/playerctl) - For MPRIS media player control
- The Linux audio community for MPRIS standardization
- All contributors who helped test and improve this script

---

## ⭐ Star This Repo

If this script saved you time or improved your Linux experience, consider starring the repo! It helps others discover it.

---

## 📞 Support

- 🐛 **Found a bug?** [Open an issue](https://github.com/cipherxhub/spotify-notify/issues)
- 💡 **Have a feature idea?** [Start a discussion](https://github.com/cipherxhub/spotify-notify/discussions)
- 📖 **Need help?** Check [Troubleshooting](#-troubleshooting) first, then open an issue

---

**Made with ❤️ for the Linux community by [CipherxHub](https://github.com/cipherxhub)**

*Enjoying Spotify on Linux with style? Share your setup!*

