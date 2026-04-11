# PiTV

Raspberry Pi Zero-based media player that plays random video files fullscreen on a small DPI display with Bluetooth audio output.

## Architecture

```
Videos/ --> VLC (fullscreen, random, loop)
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
- **VLC** runs as a system service, playing all files in `~/Videos/` randomly in a loop
- Auto-restarts on crash (handles bluetooth disconnections gracefully)
- Script: [`home/vlc.sh`](home/vlc.sh)
- Service: [`systemd/system/vlc.service`](systemd/system/vlc.service)

### Bluetooth Audio
The audio pipeline uses PulseAudio to route VLC audio to a Bluetooth speaker:

1. **Null sink** (`vlc_output`) - virtual audio device that VLC outputs to
2. **Combine sink** (`vlc_bt`) - merges the null sink with the Bluetooth output device
3. **Bluetooth auto-connect** - PulseAudio's `module-bluetooth-discover` detects when the paired BT speaker powers on and connects automatically

Key configs:
- [`etc/pulse/default.pa`](etc/pulse/default.pa) - PulseAudio with bluetooth modules, `tsched=0`, `autodetect_mtu=yes`
- [`etc/pulse/daemon.conf.snippet`](etc/pulse/daemon.conf.snippet) - Lower fragment size for BT audio latency
- [`etc/bluetooth/main.conf.snippet`](etc/bluetooth/main.conf.snippet) - `AutoEnable=true`, BlueZ reconnect disabled (PulseAudio handles it)

## Setup

### 1. Install dependencies
```bash
sudo apt install vlc pulseaudio pulseaudio-module-bluetooth bluez
```

### 2. Deploy configs
```bash
# Boot config (requires reboot)
sudo cp boot/config.txt /boot/firmware/config.txt

# VLC player
cp home/vlc.sh ~/vlc.sh && chmod +x ~/vlc.sh

# System service - edit BT_MAC_ADDR to your bluetooth device MAC (underscores, not colons)
sudo cp systemd/system/vlc.service /etc/systemd/system/vlc.service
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

### 4. Add videos
Place video files in `~/Videos/` (subdirectories supported).

### 5. Start
```bash
sudo systemctl start vlc.service
```
