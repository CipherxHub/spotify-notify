#!/usr/bin/env bash
# Spotify Album Art Notifications for Linux
# Author: CipherxHub 
# Repository: https://github.com/cipherxhub/spotify-notify
# Version: 1.1.0
# License: MIT
#
# Displays desktop notifications with album art when Spotify track changes
# Dependencies: bash 4.4+, playerctl 2+, curl, libnotify

set -u

# XDG paths must be absolute; anything else is ignored, as the spec requires
xdg_cache="${XDG_CACHE_HOME:-}"
[[ "$xdg_cache" == /* ]] || xdg_cache="$HOME/.cache"

xdg_config="${XDG_CONFIG_HOME:-}"
[[ "$xdg_config" == /* ]] || xdg_config="$HOME/.config"

VERSION="1.1.0"
CACHE_DIR="$xdg_cache/spotify-notify"
CONFIG_FILE="$xdg_config/spotify-notify/config"

# Defaults. Change them in the config file, not here.
PLAYER="spotify"
SUMMARY="Now Playing"
BODY="{artist} - {title}"
TIMEOUT=10000       # Notification duration in milliseconds
MAX_CACHE_FILES=30
REPLACE="no"
NOTIFY_PLAYBACK="no"
SKIP_ADS="no"
WAIT="no"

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
last_status=""
last_id=""

usage() {
    cat <<USAGE
Usage: spotify-notify.sh [options]

Shows a desktop notification with album art when the Spotify track changes.

Options:
  -o, --once           Notify about the current track, then exit
  -w, --wait           Keep running when the player is closed and wait for it
                       to start (for use with auto-start)
  -p, --player NAME    Player to follow, as listed by "playerctl -l"
                       (default: spotify)
  -c, --config FILE    Read settings from FILE
  -h, --help           Show this help
  -V, --version        Show the version

Config file: $CONFIG_FILE
USAGE
}

log() {
    printf '%s\n' "$*"
}

warn() {
    printf 'spotify-notify: %s\n' "$*" >&2
}

# Strip leading and trailing whitespace from $1 into TRIMMED
trim() {
    TRIMMED="${1#"${1%%[![:space:]]*}"}"
    TRIMMED="${TRIMMED%"${TRIMMED##*[![:space:]]}"}"
}

# Validate and apply one setting. Returns 1 if the value is not valid and
# 2 if there is no such setting.
set_option() {
    local key="$1" value="$2"
    case "$key" in
        player)
            [[ "$value" =~ ^[A-Za-z0-9_%][A-Za-z0-9_.,%-]*$ ]] || return 1
            PLAYER="$value" ;;
        summary)
            [[ -n "$value" ]] || return 1
            SUMMARY="$value" ;;
        format)
            [[ -n "$value" ]] || return 1
            BODY="$value" ;;
        timeout)
            [[ "$value" =~ ^[0-9]{1,8}$ ]] || return 1
            TIMEOUT=$(( 10#$value )) ;;
        max_cache_files)
            [[ "$value" =~ ^[0-9]{1,6}$ ]] && (( 10#$value > 0 )) || return 1
            MAX_CACHE_FILES=$(( 10#$value )) ;;
        replace | notify_playback | skip_ads | wait)
            [[ "$value" == yes || "$value" == no ]] || return 1
            case "$key" in
                replace) REPLACE="$value" ;;
                notify_playback) NOTIFY_PLAYBACK="$value" ;;
                skip_ads) SKIP_ADS="$value" ;;
                wait) WAIT="$value" ;;
            esac ;;
        *)
            return 2 ;;
    esac
}

# The config file is read as plain key=value lines and never executed
load_config() {
    local file="$1" line key value number=0
    while IFS= read -r line || [[ -n "$line" ]]; do
        (( ++number ))
        trim "$line"
        line="$TRIMMED"
        [[ -z "$line" || "$line" == '#'* ]] && continue
        if [[ "$line" != *=* ]]; then
            warn "$file:$number: expected key=value, ignored"
            continue
        fi
        trim "${line%%=*}"
        key="$TRIMMED"
        trim "${line#*=}"
        value="$TRIMMED"
        [[ "$value" =~ ^\"(.*)\"$ || "$value" =~ ^\'(.*)\'$ ]] && value="${BASH_REMATCH[1]}"

        set_option "$key" "$value"
        case $? in
            1) warn "$file:$number: invalid value for $key, using the default" ;;
            2) warn "$file:$number: unknown setting $key, ignored" ;;
        esac
    done <"$file"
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

# Fill in the placeholders of template $1 and store the result in RENDERED.
# Scans once from left to right, so text inside a title is never expanded.
# With $2 set to "escape", values are escaped for use in a notification body.
render() {
    local rest="${1//'\n'/$'\n'}" mode="${2:-}" out="" value tidy=""
    while [[ "$rest" == *'{'* ]]; do
        out+="${rest%%'{'*}"
        rest="${rest#*'{'}"
        case "$rest" in
            'artist}'*) value="$artist" ;;
            'title}'*) value="$title" ;;
            'album}'*) value="$album" ;;
            'player}'*) value="$app" ;;
            *)
                out+='{'
                continue ;;
        esac
        rest="${rest#*'}'}"
        [[ -n "$value" ]] || tidy="yes"
        if [[ "$mode" == escape ]]; then
            escape_body "$value"
            value="$ESCAPED"
        fi
        out+="$value"
    done
    out+="$rest"

    # An empty value, e.g. a podcast without an artist, leaves a loose " - "
    if [[ -n "$tidy" ]]; then
        trim "$out"
        out="${TRIMMED#- }"
        out="${out% -}"
    fi
    RENDERED="$out"
}

send_notification() {
    local summary="$1" body="$2" id
    local args=(-a "$app" -i "$ICON" -h "int:image-size:128" -t "$TIMEOUT")

    # -- because a track may start with a dash
    if [[ "$REPLACE" == yes ]]; then
        [[ -n "$last_id" ]] && args+=(-r "$last_id")
        if id=$(notify-send "${args[@]}" -p -- "$summary" "$body"); then
            [[ "$id" =~ ^[0-9]+$ ]] && last_id="$id"
            return 0
        fi
    elif notify-send "${args[@]}" -- "$summary" "$body"; then
        return 0
    fi
    warn "notify-send failed"
}

# Announce the state in LINE if it differs from the last one
handle_track() {
    local status name trackid art_url artist album title
    local app track previous_status="$last_status" summary

    IFS="$SEP" read -r status name trackid art_url artist album title <<<"$LINE"
    [[ -n "$title" ]] || return 0
    name="${name:-spotify}"
    app="${name^}"
    track="$name$SEP$artist$SEP$title"
    last_status="$status"

    if [[ "$track" != "$last_track" ]]; then
        last_track="$track"
        render "$SUMMARY"
        summary="$RENDERED"
    elif [[ "$NOTIFY_PLAYBACK" == yes && "$status" != "$previous_status" ]]; then
        case "$status" in
            Playing) summary="Resumed" ;;
            Paused) summary="Paused" ;;
            *) return 0 ;;
        esac
    else
        return 0
    fi

    # Spotify marks ads in the track ID: spotify:ad:... or /com/spotify/ad/...
    [[ "$SKIP_ADS" == yes && "$trackid" =~ [:/]ad[:/] ]] && return 0

    resolve_icon "$art_url" "$name"
    render "$BODY" escape
    send_notification "$summary" "$RENDERED"
}

# The player is gone: exit, or forget the last track and keep waiting
closed() {
    if [[ "$WAIT" == yes ]]; then
        last_track=""
        last_status=""
        return 0
    fi
    if [[ "$PLAYER" == spotify ]]; then
        log "Spotify closed. Cache preserved at $CACHE_DIR"
    else
        log "Player closed ($PLAYER). Cache preserved at $CACHE_DIR"
    fi
    exit 0
}

notify_once() {
    if ! LINE=$(playerctl --player="$PLAYER" metadata --format "$FORMAT" 2>/dev/null) ||
        [[ -z "$LINE" ]]; then
        warn "no track information from $PLAYER, is it running?"
        exit 1
    fi
    handle_track
}

watch_player() {
    local restarts=0 recheck="$RECHECK_TIME" unsure rc
    # When waiting for the player anyway, there is no need to check
    [[ "$WAIT" == yes ]] && recheck=""

    while true; do
        start_follower
        # playerctl prints an empty line when it has nothing to report. That
        # usually means the player quit, but it can also have no metadata, and
        # playerctl does not repeat the line when it quits later. So while
        # there is no track, check now and then whether it is still open.
        unsure="$recheck"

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
            unsure="$recheck"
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

need_value() {
    if (( $2 < 2 )); then
        warn "$1 needs a value"
        exit 2
    fi
}

main() {
    local once="no" cli_wait="" cli_player="" cli_config=""

    while (( $# > 0 )); do
        case "$1" in
            -o | --once) once="yes" ;;
            -w | --wait) cli_wait="yes" ;;
            -p | --player) need_value "$1" $#; cli_player="$2"; shift ;;
            -c | --config) need_value "$1" $#; cli_config="$2"; shift ;;
            -h | --help) usage; exit 0 ;;
            -V | --version) echo "spotify-notify $VERSION"; exit 0 ;;
            *)
                warn "unknown option: $1 (see --help)"
                exit 2 ;;
        esac
        shift
    done

    if [[ -n "$cli_config" ]]; then
        if [[ ! -r "$cli_config" ]]; then
            warn "cannot read $cli_config"
            exit 2
        fi
        CONFIG_FILE="$cli_config"
    fi
    [[ -r "$CONFIG_FILE" ]] && load_config "$CONFIG_FILE"

    # Options given on the command line win over the config file
    [[ -n "$cli_wait" ]] && WAIT="$cli_wait"
    if [[ -n "$cli_player" ]] && ! set_option player "$cli_player"; then
        warn "invalid player name: $cli_player"
        exit 2
    fi

    if [[ "$REPLACE" == yes && "$(notify-send --help 2>/dev/null)" != *--replace-id* ]]; then
        warn "this notify-send cannot replace notifications, ignoring replace=yes"
        REPLACE="no"
    fi

    trap cleanup EXIT
    trap 'on_signal HUP' HUP
    trap 'on_signal INT' INT
    trap 'on_signal TERM' TERM

    mkdir -p -- "$CACHE_DIR"

    if [[ "$once" == yes ]]; then
        notify_once
        exit 0
    fi

    if ! acquire_lock; then
        log "spotify-notify is already running."
        exit 0
    fi

    player_running || closed
    watch_player
}

main "$@"
