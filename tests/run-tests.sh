#!/usr/bin/env bash
# Tests for spotify-notify. Uses stand-ins for playerctl, notify-send, curl and
# systemctl, and a temporary home directory, so nothing on the system changes.
# Usage: tests/run-tests.sh [name-filter]
#
# Scenarios are expanded by the stand-in player, not here:
# shellcheck disable=SC2016

set -u

TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="$(dirname "$TESTS_DIR")"
WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT

BIN="$WORK/bin"
mkdir -p "$BIN"
cp "$TESTS_DIR"/stubs/* "$BIN/"
chmod +x "$BIN"/*
# Use the real flock where there is one
REAL_FLOCK="$(command -v flock || true)"
[[ -z "$REAL_FLOCK" ]] || mv "$BIN/flock" "$WORK/flock-stub"
export PATH="$BIN:$PATH"

passed=0
failed=0
problems=""

fail() {
    problems+="    $*"$'\n'
}

assert_eq() { # what expected actual
    [[ "$2" == "$3" ]] || fail "$1: expected [$2], got [$3]"
}

assert_contains() { # what needle haystack
    [[ "$3" == *"$2"* ]] || fail "$1: expected [$2] in [$3]"
}

assert_missing() { # what path
    [[ ! -e "$2" ]] || fail "$1: $2 should not exist"
}

# A fresh home (with a space in its path) for every test
new_home() {
    HOME="$WORK/home $1"
    STATE="$HOME/state"
    CACHE="$HOME/.cache/spotify-notify"
    CONFIG="$HOME/.config/spotify-notify/config"
    XDG_RUNTIME_DIR="$HOME/run"
    mkdir -p "$STATE" "$XDG_RUNTIME_DIR" "${CONFIG%/*}"
    export HOME STATE XDG_RUNTIME_DIR
    unset XDG_CACHE_HOME XDG_CONFIG_HOME PLAYER_NAME
    touch "$STATE/running" "$STATE/scenario"
}

# Read what the stand-in player does from stdin, then run the script
scenario() {
    cat >"$STATE/scenario"
}

run_notify() {
    OUTPUT="$(timeout 20 bash "$REPO/spotify-notify.sh" "$@" 2>&1)"
    STATUS=$?
}

notifications() { cat "$STATE/notify.log" 2>/dev/null; }
bodies() { notifications | cut -d'|' -f5; }
titles() { notifications | cut -d'|' -f4; }
count() { if [[ -e "$1" ]]; then wc -l <"$1" | tr -d ' '; else echo 0; fi; }

wait_for() { # file number-of-lines
    local i
    for (( i = 0; i < 100; i++ )); do
        (( $(count "$1") >= $2 )) && return 0
        sleep 0.1
    done
    fail "timed out waiting for $2 lines in $1"
}

test_help_and_version() {
    local version
    version="$(sed -n 's/^VERSION="\(.*\)"$/\1/p' "$REPO/spotify-notify.sh")"
    run_notify --version
    assert_eq "version" "spotify-notify $version" "$OUTPUT"
    assert_contains "script header" "# Version: $version" "$(head -n 6 "$REPO/spotify-notify.sh")"
    assert_contains "installer" "# Version: $version" "$(head -n 4 "$REPO/install.sh")"
    assert_contains "installer banner" "Installer v$version" "$(cat "$REPO/install.sh")"
    assert_contains "changelog" "## [$version]" "$(cat "$REPO/CHANGELOG.md")"
    run_notify --help
    assert_eq "help status" 0 "$STATUS"
    assert_contains "help" "--once" "$OUTPUT"
    run_notify --nonsense
    assert_eq "unknown option status" 2 "$STATUS"
    run_notify --player
    assert_eq "missing value status" 2 "$STATUS"
}

test_default_notification() {
    scenario <<'END'
event Playing id https://art/one "The Artist" "The Album" "The Title"
sleep 0.5
quit
END
    run_notify
    assert_eq "status" 0 "$STATUS"
    assert_contains "output" "Spotify closed" "$OUTPUT"
    # The file name is the MD5 of the URL, as in version 1.0.0
    assert_eq "notification" \
        "Spotify|$CACHE/$(printf 'https://art/one' | md5sum | cut -d' ' -f1).jpg|-hint:image-size:128 -t10000|Now Playing|The Artist - The Title" \
        "$(notifications)"
    # Running at start, the follower, and one check when it closed
    assert_eq "playerctl calls" 3 "$(count "$STATE/playerctl.log")"
}

test_same_track_is_announced_once() {
    scenario <<'END'
event Playing id "" A Al T
sleep 0.5
event Paused id "" A Al T
sleep 0.5
event Playing id "" A Al T
sleep 0.5
event Playing id2 "" A Al T2
sleep 0.5
quit
END
    run_notify
    assert_eq "bodies" $'A - T\nA - T2' "$(bodies)"
}

test_fast_skipping_announces_last_track() {
    scenario <<'END'
event Playing 1 "" A Al One
event Playing 2 "" A Al Two
event Playing 3 "" A Al Three
sleep 0.6
quit
END
    run_notify
    assert_eq "bodies" "A - Three" "$(bodies)"
}

test_special_characters() {
    scenario <<'END'
event Playing 1 "" "-M-" Al 'R&B <b>x</b> \n "q" $(touch "$STATE/pwned") {album}'
sleep 0.6
event Playing 2 "" "" Al $'Podcast\nsecond line'
sleep 0.6
quit
END
    run_notify
    assert_eq "bodies" \
        '-M- - R&amp;B &lt;b&gt;x&lt;/b&gt; \\n "q" $(touch "$STATE/pwned") {album}'$'\n''Podcast' \
        "$(bodies)"
    assert_missing "command in title" "$STATE/pwned"
}

test_failed_downloads_are_not_cached() {
    scenario <<'END'
event Playing 1 https://art/partial A Al One
sleep 0.8
event Playing 2 https://art/missing A Al Two
sleep 0.8
event Playing 3 https://art/login-page A Al Three
sleep 0.8
quit
END
    run_notify
    assert_eq "icons" $'spotify\nspotify\nspotify' "$(notifications | cut -d'|' -f2)"
    assert_eq "cache" "" "$(ls -A "$CACHE")"
}

test_cached_art_is_reused() {
    scenario <<'END'
event Playing 1 https://art/one A Al One
sleep 0.8
event Playing 2 https://art/one A Al Two
sleep 0.8
quit
END
    run_notify
    assert_eq "notifications" 2 "$(count "$STATE/notify.log")"
    assert_eq "downloads" 1 "$(count "$STATE/curl.log")"
}

test_cache_is_trimmed() {
    local i
    mkdir -p "$CACHE"
    for i in 1 2 3 4 5; do
        echo x >"$CACHE/old$i.jpg"
        touch -d "2020-01-0$i" "$CACHE/old$i.jpg"
    done
    echo "max_cache_files=3" >"$CONFIG"
    scenario <<<'event Playing 1 https://art/new A Al One; sleep 0.8; quit'
    run_notify
    assert_eq "files left" 3 "$(find "$CACHE" -name '*.jpg' | wc -l | tr -d ' ')"
    assert_missing "oldest" "$CACHE/old3.jpg"
    [[ -e "$CACHE/old5.jpg" ]] || fail "newest old file was deleted"
    assert_contains "output" "Kept last 3 albums" "$OUTPUT"
}

test_xdg_directories() {
    export XDG_CACHE_HOME="$HOME/other cache" XDG_CONFIG_HOME="$HOME/other config"
    mkdir -p "$XDG_CONFIG_HOME/spotify-notify"
    echo "summary=From XDG" >"$XDG_CONFIG_HOME/spotify-notify/config"
    scenario <<<'event Playing 1 https://art/new A Al One; sleep 0.8; quit'
    run_notify
    assert_eq "title" "From XDG" "$(titles)"
    assert_contains "icon" "$XDG_CACHE_HOME/spotify-notify/" "$(notifications)"
    assert_missing "default cache" "$CACHE"
}

test_config_file() {
    printf '%s\r\n' '# comment' '' '  timeout = 08000 ' \
        'summary="{player}: $(touch "$HOME/pwned")"' \
        'format=<b>{title}</b>\n{album} {nope}' >"$CONFIG"
    printf '%s\n' 'max_cache_files=0' 'replace=maybe' 'colour=red' 'nonsense' >>"$CONFIG"
    scenario <<<'event Playing 1 "" A "Al & Co" "{album}"; sleep 0.6; quit'
    run_notify
    assert_eq "notification" \
        'Spotify|spotify|-hint:image-size:128 -t8000|Spotify: $(touch "$HOME/pwned")|<b>{album}</b><NL>Al &amp; Co {nope}' \
        "$(notifications)"
    assert_missing "command in config" "$HOME/pwned"
    assert_contains "warnings" "config:6: invalid value for max_cache_files" "$OUTPUT"
    assert_contains "warnings" "config:7: invalid value for replace" "$OUTPUT"
    assert_contains "warnings" "config:8: unknown setting colour" "$OUTPUT"
    assert_contains "warnings" "config:9: expected key=value" "$OUTPUT"
}

test_example_config_matches_defaults() {
    sed 's/^#\([a-z_]*=\)/\1/' "$REPO/config.example" >"$CONFIG"
    scenario <<<'event Playing 1 "" A Al T; sleep 0.6; quit'
    run_notify
    assert_eq "notification" "Spotify|spotify|-hint:image-size:128 -t10000|Now Playing|A - T" "$(notifications)"
    assert_eq "output" "Spotify closed. Cache preserved at $CACHE" "$(grep -v flock <<<"$OUTPUT")"
}

test_replace() {
    echo "replace=yes" >"$CONFIG"
    scenario <<<'event Playing 1 "" A Al One; sleep 0.8; event Playing 2 "" A Al Two; sleep 0.8; quit'
    run_notify
    assert_eq "options" $'-hint:image-size:128 -t10000\n-hint:image-size:128 -t10000 -r1' \
        "$(notifications | cut -d'|' -f3)"
}

test_replace_unsupported() {
    echo "replace=yes" >"$CONFIG"
    touch "$STATE/no-replace"
    scenario <<<'event Playing 1 "" A Al One; sleep 0.6; quit'
    run_notify
    assert_contains "output" "cannot replace notifications" "$OUTPUT"
    assert_eq "options" "-hint:image-size:128 -t10000" "$(notifications | cut -d'|' -f3)"
}

test_playback_notifications() {
    echo "notify_playback=yes" >"$CONFIG"
    scenario <<'END'
event Playing 1 "" A Al T
sleep 0.6
event Paused 1 "" A Al T
sleep 0.6
event Playing 1 "" A Al T
sleep 0.6
event Stopped 1 "" A Al T
sleep 0.6
quit
END
    run_notify
    assert_eq "titles" $'Now Playing\nPaused\nResumed' "$(titles)"
}

test_skip_ads() {
    echo "skip_ads=yes" >"$CONFIG"
    scenario <<'END'
event Playing spotify:ad:0001 "" "" "" Advertisement
sleep 0.6
event Playing /com/spotify/ad/0002 "" Brand "" Buy
sleep 0.6
event Playing /com/spotify/track/ad "" A Al T
sleep 0.6
quit
END
    run_notify
    assert_eq "bodies" "A - T" "$(bodies)"
}

test_other_player_with_local_art() {
    export PLAYER_NAME=vlc
    echo image >"$HOME/my cover.jpg"
    scenario <<<'event Playing 1 "file://${HOME// /%20}/my%20cover.jpg" A Al T; sleep 0.6; quit'
    run_notify --player vlc,mpv
    assert_eq "notification" "Vlc|$HOME/my cover.jpg|-hint:image-size:128 -t10000|Now Playing|A - T" "$(notifications)"
    assert_contains "player option" "--player=vlc,mpv metadata --follow" "$(cat "$STATE/playerctl.log")"
    assert_contains "output" "Player closed (vlc,mpv)" "$OUTPUT"
    run_notify --player '-bad name'
    assert_eq "invalid player status" 2 "$STATUS"
}

test_once() {
    scenario <<<'event Paused 1 "" A Al T'
    run_notify --once
    assert_eq "status" 0 "$STATUS"
    assert_eq "bodies" "A - T" "$(bodies)"
    rm "$STATE/running"
    run_notify --once
    assert_eq "status without player" 1 "$STATUS"
    assert_eq "notifications" 1 "$(count "$STATE/notify.log")"
}

test_exits_when_not_running() {
    rm "$STATE/running"
    run_notify
    assert_eq "status" 0 "$STATUS"
    assert_contains "output" "Spotify closed" "$OUTPUT"
}

# playerctl does not repeat its empty line, so closing after a moment without
# metadata has to be noticed by the script itself
test_exits_when_closed_without_metadata() {
    scenario <<<'echo; sleep 1; rm -f "$STATE/running"'
    run_notify
    assert_eq "status" 0 "$STATUS"
    assert_contains "output" "Spotify closed" "$OUTPUT"
}

test_restarts_playerctl() {
    scenario <<'END'
if [[ ! -e "$STATE/crashed" ]]; then
    touch "$STATE/crashed"
    exit 1
fi
event Playing 1 "" A Al T
sleep 0.6
quit
END
    run_notify
    assert_eq "status" 0 "$STATUS"
    assert_eq "bodies" "A - T" "$(bodies)"
}

test_wait_survives_close_and_stops_cleanly() {
    local pid
    rm "$STATE/running"
    scenario <<'END'
touch "$STATE/running"
event Playing 1 "" A Al T
sleep 0.6
quit
sleep 0.6
touch "$STATE/running"
event Playing 1 "" A Al T
END
    bash "$REPO/spotify-notify.sh" --wait >"$STATE/out" 2>&1 &
    pid=$!
    wait_for "$STATE/notify.log" 2
    assert_eq "bodies" $'A - T\nA - T' "$(bodies)"
    kill -TERM "$pid"
    wait "$pid" 2>/dev/null
    assert_eq "status" 143 "$?"
    sleep 0.2
    kill -0 "$(cat "$STATE/follower.pid")" 2>/dev/null && fail "playerctl is still running"
}

test_single_instance() {
    local lock="$XDG_RUNTIME_DIR/spotify-notify.lock"
    scenario <<<'event Playing 1 "" A Al T'
    if [[ -n "$REAL_FLOCK" ]]; then
        exec {held}>"$lock"
        flock -n "$held"
    else
        touch "$STATE/locked"
    fi
    run_notify
    [[ -z "$REAL_FLOCK" ]] || exec {held}>&-
    assert_eq "status" 0 "$STATUS"
    assert_contains "output" "already running" "$OUTPUT"
    assert_eq "notifications" 0 "$(count "$STATE/notify.log")"
}

# Copy the project to a folder whose name needs quoting in every file format
install_copy() {
    APP="$HOME/50% my app"
    mkdir -p "$APP"
    cp "$REPO"/*.sh "$APP/"
    SERVICE="$HOME/.config/systemd/user/spotify-notify.service"
    DESKTOP="$HOME/.config/autostart/spotify-notify.desktop"
}

run_install() {
    OUTPUT="$(cd / && timeout 20 bash "$APP/install.sh" "$@" 2>&1 </dev/null)"
    STATUS=$?
}

test_install_with_systemd() {
    install_copy
    run_install --yes
    assert_eq "status" 0 "$STATUS"
    assert_contains "service" "ExecStart=\"${APP//%/%%}/spotify-notify.sh\" --wait" "$(cat "$SERVICE")"
    assert_missing "desktop entry" "$DESKTOP"
    assert_contains "systemctl" "--user enable spotify-notify.service" "$(cat "$STATE/systemctl.log")"
    assert_contains "systemctl" "--user restart spotify-notify.service" "$(cat "$STATE/systemctl.log")"
    cp "$SERVICE" "$STATE/first"
    run_install --yes
    assert_eq "second status" 0 "$STATUS"
    cmp -s "$SERVICE" "$STATE/first" || fail "second install changed the service"
}

test_install_without_systemd() {
    install_copy
    touch "$STATE/no-systemd"
    run_install --yes
    assert_eq "status" 0 "$STATUS"
    assert_contains "desktop entry" "Exec=\"${APP//%/%%}/spotify-notify.sh\" --wait" "$(cat "$DESKTOP")"
    assert_missing "service" "$SERVICE"
}

test_install_without_answer() {
    install_copy
    run_install
    assert_eq "status" 0 "$STATUS"
    assert_contains "output" "Skipped auto-start" "$OUTPUT"
    assert_missing "service" "$SERVICE"
    assert_missing "desktop entry" "$DESKTOP"
}

test_uninstall() {
    install_copy
    run_install --yes
    mkdir -p "$CACHE" "${DESKTOP%/*}"
    touch "$CACHE/a.jpg" "$DESKTOP"
    run_install --uninstall
    assert_eq "status" 0 "$STATUS"
    assert_missing "service" "$SERVICE"
    assert_missing "desktop entry" "$DESKTOP"
    [[ -e "$CACHE/a.jpg" ]] || fail "uninstall deleted the cache"
    assert_contains "systemctl" "disable --now" "$(cat "$STATE/systemctl.log")"
    run_install --purge
    assert_eq "purge status" 0 "$STATUS"
    assert_missing "cache" "$CACHE"
    assert_missing "config" "${CONFIG%/*}"
    [[ -d "$HOME/.config" ]] || fail "purge deleted too much"
}

for name in $(compgen -A function test_); do
    [[ "$name" == *"${1:-}"* ]] || continue
    problems=""
    new_home "$name"
    "$name"
    if [[ -z "$problems" ]]; then
        passed=$(( passed + 1 ))
        echo "ok    ${name#test_}"
    else
        failed=$(( failed + 1 ))
        printf 'FAIL  %s\n%s' "${name#test_}" "$problems"
    fi
done

echo ""
echo "$passed passed, $failed failed"
(( failed == 0 && passed > 0 ))
