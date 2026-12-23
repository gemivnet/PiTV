# PiTV

Raspberry Pi Zero-based media player in a 3D-printed miniature TV that plays classic TV shows on loop with Bluetooth audio.

Supports two modes:
- **VLC mode** - plays local video files from `~/Videos/`
- **Jellyfin mode** - streams random episodes from a Jellyfin server

## Architecture

```
~/.pitv.conf (MODE=VLC or JELLYFIN)
        |
        v
    pitv.sh (launcher)
       / \
      /   \
vlc.sh   jellyfin.sh
  |           |
  |     Jellyfin API --> playlist of stream URLs
  |           |
  v           v
      cvlc (fullscreen, random, loop)
              |
              v
         PulseAudio null-sink (vlc_output)
              |
              v
         PulseAudio combine-sink (vlc_bt)
              |
              v
         Bluetooth A2DP speaker (auto-connects on power-on)
```

## Components

### Display
- **320x480 DPI display** driven via `vc4-kms-dpi-generic` overlay
- Rotated 270 degrees (portrait display used in landscape) via `wlr-randr`
- Boot config: [`boot/config.txt`](boot/config.txt)
- Rotation service: [`systemd/user/rotate-display.service`](systemd/user/rotate-display.service)

### Video Playback
- **VLC mode**: plays all files in `~/Videos/` randomly in a loop
- **Jellyfin mode**: queries a Jellyfin server for episodes from shows listed in `~/shows.txt`, builds a streaming playlist, and plays randomly in a loop
  - Each stream asks Jellyfin for a 480x320 H.264/AAC transcode at about 1 Mbit/s (the screen's own size, and a fraction of the original files' bitrate over the Pi Zero's 2.4 GHz Wi-Fi), and the playlist is shuffled once at build time so every start begins on a different show
- Auto-restarts on crash (handles bluetooth disconnections gracefully)
- Starts without the Bluetooth speaker: the combine-sink step is allowed to fail (`ExecStartPre=-...`), so video still plays when the speaker is off
- Config template: [`home/.pitv.conf.example`](home/.pitv.conf.example) (copied to `~/.pitv.conf`)
- Launcher: [`home/pitv.sh`](home/pitv.sh)
- VLC script: [`home/vlc.sh`](home/vlc.sh)
- Jellyfin script: [`home/jellyfin.sh`](home/jellyfin.sh)
- Show list template: [`home/shows.txt.example`](home/shows.txt.example) (copied to `~/shows.txt`)

### Bluetooth Audio
The audio pipeline uses PulseAudio to route VLC audio to a Bluetooth speaker:

1. **Null sink** (`vlc_output`) - virtual audio device that VLC outputs to
2. **Combine sink** (`vlc_bt`) - merges the null sink with the Bluetooth output device
3. **Bluetooth auto-connect** - PulseAudio's `module-bluetooth-discover` detects when the paired BT speaker powers on and connects automatically

On Raspberry Pi OS Bookworm the PulseAudio server is PipeWire's (`pactl info` says "PulseAudio (on PipeWire ...)"), which
the `bluez_output.` sink name in `vlc.service` relies on. PipeWire does not read `/etc/pulse/default.pa` or `daemon.conf`:
those two files matter only on a system that runs PulseAudio itself, where the sink is called `bluez_sink.<MAC>.a2dp_sink`.

Key configs:
- [`etc/pulse/default.pa`](etc/pulse/default.pa) - PulseAudio with bluetooth modules, `tsched=0`, `autodetect_mtu=yes`
- [`etc/pulse/daemon.conf.snippet`](etc/pulse/daemon.conf.snippet) - Lower fragment size for BT audio latency
- [`etc/bluetooth/main.conf.snippet`](etc/bluetooth/main.conf.snippet) - `AutoEnable=true`, BlueZ reconnect disabled (PulseAudio handles it)

## Setup

### 1. Install dependencies
```bash
sudo apt install vlc pulseaudio pulseaudio-module-bluetooth bluez curl jq
```

### 2. Deploy configs
```bash
# Boot config (requires reboot)
sudo cp boot/config.txt /boot/firmware/config.txt

# PiTV scripts
cp home/pitv.sh home/vlc.sh home/jellyfin.sh ~/ && chmod +x ~/pitv.sh ~/vlc.sh ~/jellyfin.sh

# Config templates — copy, then edit (these hold your mode, Jellyfin URL/API key, and show list).
# The real ~/.pitv.conf and ~/shows.txt are gitignored, so only the .example files ship in the repo.
cp home/.pitv.conf.example ~/.pitv.conf
cp home/shows.txt.example ~/shows.txt

# System service. The template uses two placeholders you must fill in:
#   PITV_USER    -> the Linux user PiTV runs as
#   BT_MAC_ADDR  -> your Bluetooth speaker MAC, underscores not colons (e.g. AA_BB_CC_DD_EE_FF)
# The sed below auto-fills PITV_USER with the current user; you still set the MAC.
# (The unit also assumes that user's UID is 1000 — the Raspberry Pi OS default. If yours
#  differs, also update the two /run/user/1000 paths in the installed file.)
sed "s/PITV_USER/$USER/g" systemd/system/vlc.service | sudo tee /etc/systemd/system/vlc.service >/dev/null
sudo sed -i 's/BT_MAC_ADDR/AA_BB_CC_DD_EE_FF/' /etc/systemd/system/vlc.service   # <-- set your speaker's MAC
sudo systemctl daemon-reload
sudo systemctl enable vlc.service

# Display rotation (user service)
mkdir -p ~/.config/systemd/user/graphical-session.target.wants
cp systemd/user/rotate-display.service ~/.config/systemd/user/
ln -sf ~/.config/systemd/user/rotate-display.service ~/.config/systemd/user/graphical-session.target.wants/

# PulseAudio
sudo cp etc/pulse/default.pa /etc/pulse/default.pa
# Apply daemon.conf snippet manually

# Bluetooth
# Apply main.conf.snippet changes to /etc/bluetooth/main.conf [Policy] section
```

### 3. Pair Bluetooth speaker
```bash
bluetoothctl
> power on
> scan on
> pair XX:XX:XX:XX:XX:XX
> trust XX:XX:XX:XX:XX:XX
> connect XX:XX:XX:XX:XX:XX
```

### 4. Configure mode

Edit `~/.pitv.conf`:
```bash
# For local files:
MODE=VLC

# For Jellyfin streaming:
MODE=JELLYFIN
JELLYFIN_URL=https://jellyfin.hardingave.com
JELLYFIN_API_KEY=your-api-key-here
```

For Jellyfin mode, add shows to `~/shows.txt` (one per line):
```
Friends
IT Crowd
Home Improvement
```

### 5. Add videos (VLC mode only)
Place video files in `~/Videos/` (subdirectories supported).

### 6. Start
```bash
sudo systemctl start vlc.service
```

## License

[MIT](LICENSE)
