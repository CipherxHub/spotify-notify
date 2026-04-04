# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/).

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