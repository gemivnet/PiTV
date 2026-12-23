#!/bin/bash
# PiTV Jellyfin mode - streams random episodes from a Jellyfin server
set -euo pipefail

CONFIG="$HOME/.pitv.conf"
SHOWS_FILE="$HOME/shows.txt"
PLAYLIST="$HOME/playlist.m3u"
LOG_FILE="$HOME/vlc_player.log"

source "$CONFIG"

if [ -z "${JELLYFIN_URL:-}" ] || [ -z "${JELLYFIN_API_KEY:-}" ]; then
    echo "ERROR: JELLYFIN_URL and JELLYFIN_API_KEY must be set in $CONFIG" >> "$LOG_FILE"
    exit 1
fi

API="${JELLYFIN_URL}"
AUTH_HEADER="Authorization: MediaBrowser Token=\"${JELLYFIN_API_KEY}\""

jf_api() {
    curl -sf -H "$AUTH_HEADER" "${API}${1}"
}

echo "Building Jellyfin playlist..." >> "$LOG_FILE"

# Read show names from shows.txt (skip comments and blank lines)
mapfile -t SHOWS < <(grep -v '^\s*#' "$SHOWS_FILE" | grep -v '^\s*$')

if [ ${#SHOWS[@]} -eq 0 ]; then
    echo "ERROR: No shows listed in $SHOWS_FILE" >> "$LOG_FILE"
    exit 1
fi

> "$PLAYLIST"

for show in "${SHOWS[@]}"; do
    # Trim in the shell: xargs stops on a quote ("Grey's Anatomy"), and set -e then ended the script.
    show_trimmed="${show#"${show%%[![:space:]]*}"}"
    show_trimmed="${show_trimmed%"${show_trimmed##*[![:space:]]}"}"
    echo "Looking up: $show_trimmed" >> "$LOG_FILE"

    # Search for the series by name
    series_json=$(jf_api "/Items?IncludeItemTypes=Series&Recursive=true&SearchTerm=$(printf '%s' "$show_trimmed" | jq -sRr @uri)&Limit=1")
    series_id=$(echo "$series_json" | jq -r '.Items[0].Id // empty')

    if [ -z "$series_id" ]; then
        echo "WARNING: Show not found: $show_trimmed" >> "$LOG_FILE"
        continue
    fi

    # Get all episodes for this series
    episodes_json=$(jf_api "/Shows/${series_id}/Episodes?Fields=MediaSources&IsVirtualUnaired=false&IsMissing=false")
    episode_ids=$(echo "$episodes_json" | jq -r '.Items[].Id')

    count=0
    while IFS= read -r ep_id; do
        [ -z "$ep_id" ] && continue
        echo "${API}/Videos/${ep_id}/stream.mp4?VideoCodec=h264&MaxWidth=480&MaxHeight=320&VideoBitRate=1000000&AudioCodec=aac&AudioBitRate=128000&api_key=${JELLYFIN_API_KEY}" >> "$PLAYLIST"
        count=$((count + 1))
    done <<< "$episode_ids"

    echo "  Found $count episodes for: $show_trimmed" >> "$LOG_FILE"
done

# Shuffle the playlist so we don't always start with the same show
sort -R "$PLAYLIST" -o "$PLAYLIST"

total=$(wc -l < "$PLAYLIST")
echo "Playlist built: $total total episodes (shuffled)" >> "$LOG_FILE"

if [ "$total" -eq 0 ]; then
    echo "ERROR: No episodes found for any shows" >> "$LOG_FILE"
    exit 1
fi

exec cvlc \
    --no-video-title-show \
    --playlist-tree \
    --random \
    --loop \
    --fullscreen \
    --no-osd \
    --no-video-deco \
    --video-on-top \
    --vout=x11 \
    --aspect-ratio 3:2 \
    "$PLAYLIST" 2>> "$LOG_FILE"
