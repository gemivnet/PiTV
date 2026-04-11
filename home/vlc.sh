#!/bin/bash
LOG_FILE="$HOME/vlc_player.log"

find "$HOME/Videos" -type f > "$HOME/playlist.m3u"
count=$(wc -l < "$HOME/playlist.m3u")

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
    "$HOME/playlist.m3u" 2>> "$LOG_FILE"
