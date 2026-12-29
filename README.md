
# Spotify Album Art Notifications for Linux

A lightweight bash script that displays **desktop notifications with album art** when your Spotify track changes on Linux.

![Demo Screenshot](screenshots/notification-demo.png)

## Features

- **Album art thumbnails** in notifications
- **Event-driven** - reacts to `playerctl` events, no polling while the music plays
- **Smart caching** - keeps last 30 albums, auto-cleanup
- **Persistent cache** - survives script restarts for faster notifications
- **Configurable** - text, duration, cache size and more in a simple config file
- **Optional extras** - album name, pause/resume notifications, replacing the previous notification, skipping ads
- **Other players** - works with any player that `playerctl` can see
- **Plug & play** - for Linux desktops with `notify-send`

## Dependencies

Install these packages using your distribution's package manager:

```bash
# Debian/Ubuntu/Linux Mint
sudo apt install playerctl curl libnotify-bin

# Fedora
sudo dnf install playerctl curl libnotify

# Arch Linux
sudo pacman -S playerctl curl libnotify
```

You also need bash 4.4 or newer, playerctl 2 or newer, and the GNU core tools and `flock` that most distributions include.

## Installation

### Quick Install (Recommended)
```bash
# Clone the repository
git clone https://github.com/CipherxHub/spotify-notify.git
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

Run it again at any time, for example after moving the folder. Use `./install.sh --yes` to enable auto-start without being asked, and `./install.sh --no-autostart` to skip it.

**That's it!** Play a song in Spotify and watch the notifications appear. 🎵

### Uninstall

```bash
# Stop the script and remove auto-start
./install.sh --uninstall

# The same, and also delete the cache and config file
./install.sh --purge
```

Then delete the `spotify-notify` folder.

---

### Manual Installation (Advanced Users)

If you prefer manual setup:
```bash
# 1. Clone the repository
git clone https://github.com/CipherxHub/spotify-notify.git
cd spotify-notify

# 2. Check dependencies
chmod +x test-dependencies.sh
./test-dependencies.sh

# 3. Make executable
chmod +x spotify-notify.sh

# 4. Run manually
./spotify-notify.sh
```
---

## Usage

```
./spotify-notify.sh [options]

  -o, --once           Notify about the current track, then exit
  -w, --wait           Keep running when the player is closed and wait for it to start
  -p, --player NAME    Player to follow, as listed by "playerctl -l" (default: spotify)
  -c, --config FILE    Read settings from FILE
  -h, --help           Show help
  -V, --version        Show the version
```

Without options, the script exits when Spotify is closed. Only one instance runs at a time; starting a second one prints a message and exits. `--once` always works, so you can bind it to a key.

---

## Auto-start on Login

The installer sets this up for you. To do it by hand, choose the method that works best for your system. Both use `--wait`, because Spotify is usually not open yet when you log in.

### Method 1: Systemd User Service (Recommended - No manual edits needed!)

**One-command setup:**
```bash
mkdir -p ~/.config/systemd/user && cat > ~/.config/systemd/user/spotify-notify.service <<EOF
[Unit]
Description=Spotify Album Art Notifications
After=graphical-session.target

[Service]
Type=simple
ExecStart=$HOME/spotify-notify/spotify-notify.sh --wait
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
Exec=$HOME/spotify-notify/spotify-notify.sh --wait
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

## How It Works

1. **Follows Spotify** using `playerctl --follow`, which reports track changes via MPRIS as they happen
2. **Waits a moment** (0.3 seconds) so that skipping quickly through tracks gives one notification
3. **Fetches album art** from Spotify's CDN using the metadata URL
4. **Caches images** locally in `~/.cache/spotify-notify/` (MD5 hash-based filenames)
5. **Smart cleanup** keeps only the last 30 albums (configurable)
6. **Sends notifications** using `notify-send` with the cached album art
7. **Auto-exits** when Spotify is closed, unless started with `--wait`

## Cache Management

The script automatically manages its cache intelligently:

- **Location**: `~/.cache/spotify-notify/` (or `$XDG_CACHE_HOME/spotify-notify/`)
- **Default limit**: 30 album arts (customizable)
- **Persistence**: Cache survives script restarts
- **Auto-cleanup**: Oldest images deleted when limit exceeded
- **Complete files only**: Failed or partial downloads are never cached

### Customize Cache Size

Set `max_cache_files` in the [config file](#customization):
```ini
max_cache_files=50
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

## Troubleshooting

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

The script shows one player at a time, and `playerctl` decides which one. If you're running multiple Spotify instances, it might not work as expected.

---

## Customization

Settings live in `~/.config/spotify-notify/config` (or `$XDG_CONFIG_HOME/spotify-notify/config`). Start from the example, which lists every setting with its default:

```bash
mkdir -p ~/.config/spotify-notify
cp config.example ~/.config/spotify-notify/config
```

| Setting | Default | Meaning |
|---------|---------|---------|
| `player` | `spotify` | Player to follow, as listed by `playerctl -l`. Accepts a comma-separated list, or `%any` for every player |
| `summary` | `Now Playing` | Notification title |
| `format` | `{artist} - {title}` | Notification text |
| `timeout` | `10000` | Notification duration in milliseconds |
| `max_cache_files` | `30` | Number of album covers to keep |
| `replace` | `no` | Replace the previous notification instead of adding another one |
| `notify_playback` | `no` | Also notify when playback is paused or resumed |
| `skip_ads` | `no` | No notifications for Spotify ads |
| `wait` | `no` | Same as `--wait` |

`summary` and `format` can use `{artist}`, `{title}`, `{album}` and `{player}`, and `\n` for a new line. For example, to show the album on a second line:

```ini
format={title}\n{artist} - {album}
```

The file is read as plain `key=value` lines and never executed. Unknown settings and invalid values are reported and ignored. Restart the script to apply changes:

```bash
systemctl --user restart spotify-notify.service
```

`replace=yes` needs a `notify-send` with the `--replace-id` option (check with `notify-send --help`). Without it, the script prints a warning and shows separate notifications.

---

## Known Limitations

- **Small album art on Cinnamon**: Cinnamon desktop environment limits notification icons to 128px. This is a desktop limitation, not a script issue. Consider using Dunst for larger icons (up to 512px).
- **Local files**: Album art may not appear for locally stored music files (limitation of Spotify's MPRIS implementation)
- **Podcasts**: Spotify's MPRIS doesn't always provide podcast artwork
- **Network issues**: If album art fails to download, the default Spotify icon is shown instead
- **Multiple Spotify instances**: The script shows one player at a time
- **Ads**: `skip_ads` relies on the track ID that Spotify reports for ads

---

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) for details.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Test thoroughly on at least 2 different distros
4. Commit your changes (`git commit -m 'Add amazing feature'`)
5. Push to the branch (`git push origin feature/amazing-feature`)
6. Open a Pull Request

---

## Why This Script?

Many Linux users experience Spotify notifications without album art thumbnails. This happens because:

1. **Spotify's Linux client** doesn't natively show album art in notifications
2. **MPRIS metadata** provides the album art URL, but notification daemons don't auto-download it
3. **Existing solutions** are often overcomplicated, use heavy frameworks, or don't handle caching properly

This script bridges that gap with a **simple, efficient, production-ready bash solution** that just works.

---

## Performance

- **While a track plays**: No polling. The script and one `playerctl` process sleep until something changes (version 1.0.0 started about five processes per second)
- **Per track change**: A handful of short-lived processes, plus one download if the art is not cached
- **Network**: Only downloads album art that is not in the cache

---

## Tested On

Version 1.0.0:

- ✅ Ubuntu 22.04 LTS
- ✅ Linux Mint 21.x (Cinnamon)
- ✅ Debian 11/12
- ✅ Fedora 38+
- ✅ Arch Linux
- ✅ Pop!_OS 22.04
- ✅ Manjaro

Should work on any Linux distribution with `playerctl`, `curl`, and `libnotify`.

The automated tests run without a desktop, using stand-ins for `playerctl`, `notify-send`, `curl` and `systemctl`:

```bash
./tests/run-tests.sh
```

---

## License

MIT License - see [LICENSE](LICENSE) file for details

---

## Acknowledgments

- [playerctl](https://github.com/altdesktop/playerctl) - For MPRIS media player control
- The Linux audio community for MPRIS standardization
- All contributors who helped test and improve this script

---

## ⭐ Star This Repo

If this script saved you time or improved your Linux experience, consider starring the repo! It helps others discover it.

---

## Support

- **Found a bug?** [Open an issue](https://github.com/CipherxHub/spotify-notify/issues)
- **Have a feature idea?** [Start a discussion](https://github.com/CipherxHub/spotify-notify/discussions)
- **Need help?** Check [Troubleshooting](#troubleshooting) first, then open an issue

---

**Made with ❤️ for the Linux community by [CipherxHub](https://github.com/CipherxHub)**

*Enjoying Spotify on Linux with style? Share your setup!*

