# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

## [1.1.0] - 2026-12-29

### Added
- Options: `--once`, `--wait`, `--player`, `--config`, `--help` and `--version`
- Config file at `~/.config/spotify-notify/config`, with `config.example` as a starting point
- Custom notification title and text, including the album name
- `replace` setting to replace the previous notification instead of adding another one
- `notify_playback` setting for pause and resume notifications
- `skip_ads` setting
- Support for other MPRIS players, including local album art
- Installer options `--yes`, `--no-autostart`, `--uninstall` and `--purge`
- Automated tests and a CI workflow

### Changed
- Follows `playerctl` events instead of polling every second
- Skipping quickly through tracks gives one notification for the last track
- Auto-start uses `--wait`, so the script keeps running when Spotify is closed
- Only one instance runs at a time
- Respects `XDG_CACHE_HOME` and `XDG_CONFIG_HOME`
- Tracks without an artist show only the title instead of ` - Title`

### Fixed
- Auto-start did nothing if Spotify was not open yet at login, because the script exited at once
- Failed or partial downloads were cached and shown as broken album art from then on
- Artist and title could come from different tracks when the track changed between two `playerctl` calls
- `&`, `<`, `>` and backslashes in track names could garble the notification
- No notification for artists whose name starts with a dash
- Cache cleanup failed if the path contained a space
- Album art was not saved after deleting the cache folder while the script was running
- Installer stopped without a message if there was no systemd user session or no terminal
- Service and autostart files broke if the path contained a space
- Installer and dependency checker suggested the wrong `notify-send` package on Fedora and Arch

### Removed
- Crontab instructions from the README: a cron job is not part of the desktop session

### Upgrading
- If you enabled auto-start with 1.0.0, run `./install.sh` again to get the fixed service
- If you edited `spotify-notify.sh`, move your changes to the config file

## [1.0.0] - 2025-04-04

### Added
- Initial release of Spotify Album Art Notifications
- Album art display in desktop notifications
- Smart cache management (keeps last 30 albums)
- Automatic cleanup of old cached images
- MD5-based caching system
- Support for all major Linux distributions
- Systemd service template
- Desktop autostart support
- Persistent cache across script restarts
- Graceful exit when Spotify closes

### Technical Details
- Pure bash implementation (no heavy dependencies)
- MPRIS integration via playerctl
- Efficient curl-based image fetching
- Time-based cache cleanup algorithm