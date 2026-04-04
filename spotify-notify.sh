#!/usr/bin/env bash
# Spotify Album Art Notifications for Linux
# Author: CipherxHub 
# Repository: https://github.com/cipherxhub/spotify-notify
# Version: 1.0.0
# License: MIT
#
# Displays desktop notifications with album art when Spotify track changes
# Dependencies: playerctl, curl, libnotify

CACHE_DIR="$HOME/.cache/spotify-notify"
MAX_CACHE_FILES=30  # Adjust this number to keep more/fewer cached albums
mkdir -p "$CACHE_DIR"
last_track=""

cleanup_old_cache() {
    # Keep only the last MAX_CACHE_FILES album arts
    file_count=$(find "$CACHE_DIR" -type f -name "*.jpg" 2>/dev/null | wc -l)
    
    if [[ $file_count -gt $MAX_CACHE_FILES ]]; then
        # Delete oldest files, keep newest MAX_CACHE_FILES
        find "$CACHE_DIR" -type f -name "*.jpg" -printf '%T+ %p\n' | \
            sort | head -n -$MAX_CACHE_FILES | cut -d' ' -f2- | \
            xargs -r rm -f
        echo "Cleaned old cache. Kept last $MAX_CACHE_FILES albums."
    fi
}

while true; do
    # Exit if Spotify is closed
    if ! playerctl --player=spotify status &>/dev/null; then
        echo "Spotify closed. Cache preserved at $CACHE_DIR"
        break
    fi
    
    # Get track info
    artist=$(playerctl --player=spotify metadata artist 2>/dev/null)
    title=$(playerctl --player=spotify metadata title 2>/dev/null)
    art_url=$(playerctl --player=spotify metadata mpris:artUrl 2>/dev/null)
    
    [[ -z "$title" ]] && sleep 1 && continue
    
    track="$artist - $title"
    
    # Skip if same track
    [[ "$track" == "$last_track" ]] && sleep 1 && continue
    last_track="$track"
    
    icon="spotify"
    
    # Download album art if URL exists
    if [[ -n "$art_url" && "$art_url" =~ ^https?:// ]]; then
        hash=$(echo -n "$art_url" | md5sum | awk '{print $1}')
        cache_file="$CACHE_DIR/$hash.jpg"
        
        # Download only if not cached
        if [[ ! -f "$cache_file" || ! -s "$cache_file" ]]; then
            curl -LSs --max-time 8 --retry 2 "$art_url" -o "$cache_file" 2>/dev/null
            cleanup_old_cache  # Clean after each new download
        fi
        
        # Use cached image if it exists and is valid
        if [[ -s "$cache_file" ]]; then
            icon="$cache_file"
        fi
    fi
    
    # Send notification with larger image hint
    notify-send -a "Spotify" -i "$icon" \
        -h "int:image-size:128" \
        "Now Playing" "$track" -t 10000
    
    sleep 1
done