#!/bin/bash
# PiTV launcher - reads ~/.pitv.conf and starts the appropriate mode
CONFIG="$HOME/.pitv.conf"

if [ ! -f "$CONFIG" ]; then
    echo "ERROR: Config file not found: $CONFIG" >&2
    exit 1
fi

source "$CONFIG"

case "${MODE:-}" in
    VLC)
        exec "$HOME/vlc.sh"
        ;;
    JELLYFIN)
        exec "$HOME/jellyfin.sh"
        ;;
    *)
        echo "ERROR: Unknown MODE '${MODE:-}' in $CONFIG (expected VLC or JELLYFIN)" >&2
        exit 1
        ;;
esac
