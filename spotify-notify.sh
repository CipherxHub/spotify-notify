#!/usr/bin/env bash
# Spotify Album Art Notifications for Linux
# Author: CipherxHub 
# Repository: https://github.com/cipherxhub/spotify-notify
# Version: 1.0.0
# License: MIT
#
# Displays desktop notifications with album art when Spotify track changes
# Dependencies: bash 4.4+, playerctl 2+, curl, libnotify

set -u

# XDG paths must be absolute; anything else is ignored, as the spec requires
xdg_cache="${XDG_CACHE_HOME:-}"
[[ "$xdg_cache" == /* ]] || xdg_cache="$HOME/.cache"

CACHE_DIR="$xdg_cache/spotify-notify"
MAX_CACHE_FILES=30  # Adjust this number to keep more/fewer cached albums
PLAYER="spotify"
TIMEOUT=10000       # Notification duration in milliseconds

SETTLE_TIME=0.3     # Seconds without a new event before a change is announced
RECHECK_TIME=5      # Seconds between "is it still open?" checks when unsure
RESTART_DELAY=2     # Seconds before restarting playerctl if it dies
MAX_RESTARTS=5

# Track data is requested as one line with fields split by the ASCII unit
# separator, which does not occur in real tags. The title comes last so that a
# stray newline in it cannot shift the other fields.
SEP=$'\x1f'
FORMAT="{{status}}$SEP{{playerName}}$SEP{{mpris:trackid}}$SEP{{mpris:artUrl}}"
FORMAT+="$SEP{{artist}}$SEP{{album}}$SEP{{title}}"

LINE=""
partial=""
follow_fd=""
follow_pid=""
lock_fd=""
tmp_file=""
last_track=""

log() {
    printf '%s\n' "$*"
}

warn() {
    printf 'spotify-notify: %s\n' "$*" >&2
}

cleanup() {
    [[ -n "$follow_pid" ]] && kill "$follow_pid" 2>/dev/null
    [[ -n "$tmp_file" ]] && rm -f -- "$tmp_file"
    return 0
}

# Clean up, then die from the same signal so that the caller (a shell or
# systemd) sees a normal signal exit instead of a failure.
on_signal() {
    trap - "$1" EXIT
    cleanup
    kill -s "$1" "$$"
}

acquire_lock() {
    local dir="${XDG_RUNTIME_DIR:-/run/user/$UID}"
    [[ -d "$dir" && -w "$dir" ]] || dir="$CACHE_DIR"

    if ! command -v flock &>/dev/null; then
        warn "flock not found, cannot check for another running instance"
        return 0
    fi
    exec {lock_fd}>"$dir/spotify-notify.lock"
    flock -n "$lock_fd"
}

player_running() {
    playerctl --player="$PLAYER" status &>/dev/null
}

start_follower() {
    stop_follower
    partial=""
    exec {follow_fd}< <(
        # Do not let playerctl hold the lock if this script is killed
        [[ -n "$lock_fd" ]] && exec {lock_fd}>&-
        exec playerctl --player="$PLAYER" metadata --follow --format "$FORMAT"
    )
    follow_pid=$!
}

stop_follower() {
    [[ -n "$follow_pid" ]] && kill "$follow_pid" 2>/dev/null
    [[ -n "$follow_fd" ]] && exec {follow_fd}<&-
    follow_pid=""
    follow_fd=""
}

# Read one line from playerctl into LINE, waiting at most $1 seconds if given.
# Returns 0 for a line, 1 if playerctl ended, 2 on timeout.
read_line() {
    local chunk="" rc
    IFS= read -r -u "$follow_fd" ${1:+-t "$1"} chunk
    rc=$?
    # On timeout, read hands over what it has so far; keep it for the next call
    partial+="$chunk"
    if (( rc == 0 )); then
        LINE="$partial"
        partial=""
        return 0
    fi
    (( rc > 128 )) && return 2
    return 1
}

# Players often send several updates for one track change, and users skip
# quickly through tracks. Wait until things are quiet and keep the last state.
settle() {
    local latest="$LINE" i
    for (( i = 0; i < 10; i++ )); do
        read_line "$SETTLE_TIME" || break
        # Ignore leftovers of a title that contained a newline
        [[ -z "$LINE" || "$LINE" == *"$SEP"* ]] && latest="$LINE"
    done
    LINE="$latest"
}

cleanup_old_cache() {
    local files=("$CACHE_DIR"/*.jpg) old=()
    (( ${#files[@]} > MAX_CACHE_FILES )) || return 0

    # Delete oldest files, keep newest MAX_CACHE_FILES
    mapfile -d '' -t old < <(
        find "$CACHE_DIR" -maxdepth 1 -type f -name '*.jpg' -printf '%T@ %p\0' |
            sort -z -n -r | tail -z -n "+$(( MAX_CACHE_FILES + 1 ))" | cut -z -d' ' -f2-
    )
    (( ${#old[@]} > 0 )) || return 0
    rm -f -- "${old[@]}"
    log "Cleaned old cache. Kept last $MAX_CACHE_FILES albums."
}

# Download $1 to $2. The file only appears in the cache once it is complete.
download_art() {
    local url="$1" target="$2" type
    [[ -d "$CACHE_DIR" ]] || mkdir -p -- "$CACHE_DIR" || return 1

    tmp_file="$CACHE_DIR/.download.$$"
    if type=$(curl --fail --location --silent --globoff --proto '=http,https' \
            --connect-timeout 4 --max-time 8 --retry 2 --retry-max-time 12 \
            --write-out '%{content_type}' --output "$tmp_file" --url "$url") &&
        [[ -s "$tmp_file" && "$type" != text/* ]] &&
        mv -f -- "$tmp_file" "$target"; then
        tmp_file=""
        return 0
    fi
    rm -f -- "$tmp_file"
    tmp_file=""
    return 1
}

# Set ICON to the album art for URL $1, or to the icon named $2
resolve_icon() {
    local url="$1" hash cache_file path
    ICON="$2"

    if [[ "$url" =~ ^https?:// ]]; then
        hash=$(printf '%s' "$url" | md5sum)
        cache_file="$CACHE_DIR/${hash%% *}.jpg"
        if [[ ! -s "$cache_file" ]]; then
            download_art "$url" "$cache_file" || return 0
            cleanup_old_cache  # Clean after each new download
        fi
        ICON="$cache_file"
    elif [[ "$url" == file:///* ]]; then
        # Local art: undo the URL's %XX encoding
        path="${url#file://}"
        path="${path//\\/\\\\}"
        printf -v path '%b' "${path//%/\\x}"
        [[ -s "$path" ]] && ICON="$path"
    fi
    return 0
}

# Notification bodies are parsed as markup, and notify-send itself expands
# backslashes in them. The quotes matter: bash 5.2+ treats a bare & specially.
escape_body() {
    local s="$1"
    s="${s//\\/"\\\\"}"
    s="${s//&/'&amp;'}"
    s="${s//</'&lt;'}"
    s="${s//>/'&gt;'}"
    ESCAPED="$s"
}

send_notification() {
    local app="$1" summary="$2" body="$3"
    # -- because a track may start with a dash
    notify-send -a "$app" -i "$ICON" \
        -h "int:image-size:128" -t "$TIMEOUT" \
        -- "$summary" "$body" || warn "notify-send failed"
}

handle_track() {
    local name art_url artist title track
    IFS="$SEP" read -r _ name _ art_url artist _ title <<<"$LINE"
    [[ -n "$title" ]] || return 0

    track="${artist:+$artist - }$title"
    [[ "$track" == "$last_track" ]] && return 0
    last_track="$track"

    resolve_icon "$art_url" "${name:-spotify}"
    escape_body "$track"
    name="${name:-spotify}"
    send_notification "${name^}" "Now Playing" "$ESCAPED"
}

closed() {
    log "Spotify closed. Cache preserved at $CACHE_DIR"
    exit 0
}

watch_player() {
    local restarts=0 unsure rc

    while true; do
        start_follower
        # playerctl prints an empty line when it has nothing to report. That
        # usually means the player quit, but it can also have no metadata, and
        # playerctl does not repeat the line when it quits later. So while
        # there is no track, check now and then whether it is still open.
        unsure="$RECHECK_TIME"

        while true; do
            read_line "$unsure"
            rc=$?
            (( rc == 1 )) && break
            if (( rc == 0 )); then
                restarts=0
                settle
                if [[ -n "$LINE" ]]; then
                    unsure=""
                    [[ "$LINE" == *"$SEP"* ]] && handle_track
                    continue
                fi
            fi
            player_running || closed
            unsure="$RECHECK_TIME"
        done

        # playerctl itself ended, which it should not do
        player_running || closed
        if (( ++restarts > MAX_RESTARTS )); then
            warn "playerctl keeps exiting, giving up"
            exit 1
        fi
        sleep "$RESTART_DELAY"
    done
}

trap cleanup EXIT
trap 'on_signal HUP' HUP
trap 'on_signal INT' INT
trap 'on_signal TERM' TERM

mkdir -p -- "$CACHE_DIR"

if ! acquire_lock; then
    log "spotify-notify is already running."
    exit 0
fi

player_running || closed
watch_player
