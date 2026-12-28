# Contributing to Spotify Notify

First off, thanks for taking the time to contribute! 🎉

## How Can I Contribute?

### Reporting Bugs

Before creating bug reports, please check existing issues. When creating a bug report, include:

- **Linux distribution and version** (e.g., Ubuntu 22.04, Linux Mint 21)
- **Spotify version**: Run `spotify --version`
- **Playerctl version**: Run `playerctl --version`
- **Notification daemon**: Run `ps aux | grep -E 'dunst|notify-osd|cinnamon'`
- **Debug output**: Run `bash -x spotify-notify.sh 2>&1 | tee debug.log` and attach the log

### Suggesting Features

Feature requests are welcome! Please include:

- Clear description of the feature
- Why it would be useful
- Expected behavior
- Possible implementation approach (optional)

### Pull Requests

1. Fork the repository
2. Create your feature branch: `git checkout -b feature/amazing-feature`
3. Test thoroughly on at least 2 different Linux distributions
4. Update README.md if you're adding features
5. Update CHANGELOG.md
6. Commit your changes: `git commit -m 'Add amazing feature'`
7. Push to the branch: `git push origin feature/amazing-feature`
8. Open a Pull Request

### Testing Checklist

Before submitting a PR, ensure:

- [ ] Scripts pass `shellcheck *.sh tests/*.sh tests/stubs/*` with no errors
- [ ] `./tests/run-tests.sh` passes, with a test for new behavior
- [ ] Works on Debian/Ubuntu-based systems
- [ ] Works on at least one other distro (Fedora/Arch)
- [ ] Cache cleanup functions properly
- [ ] No memory leaks during extended testing (24hrs+)
- [ ] Script exits cleanly when Spotify closes
- [ ] Documentation is updated

## Code Style

- Use 4-space indentation
- Follow existing bash style conventions
- Add comments for complex logic
- Keep functions small and focused

## Questions?

Feel free to open an issue with the "question" label!