# IdeaPad Pro 5 14IAH10 (Arrow Lake-H) — Hyprland OLED Setup

Custom Hyprland v0.41.2 + Xwayland 23.2.6 desktop environment tuned for Intel Core Ultra 9 285H + Arc 140T (`xe`) on Ubuntu 22.04 LTS (`2880x1800 @ 120Hz` OLED).

## Key Highlights
- **Zero XWayland Blur**: `xwayland { force_zero_scaling = true }` + `Xwayland 23.2.6` (`xwayland-shell-v1`), `Xft.dpi: 192`, `GDK_SCALE=2`, `STEAM_FORCE_DESKTOPUI_SCALING=2`.
- **120Hz OLED & Low Power**: `misc:vfr = true`, `vrr = 0`, pure OLED black (`#000000`) theme across Waybar, Wofi, Mako, `ff-dock`, `ff-panel`, `ff-audio`, `ff-desktop-widgets`.
- **15s Idle Dimming + ToF Wake**: Native C `ff-hypr-idle` (`ext-idle-notify-v1`) + `ff-oled-dim` (3% fade) + `ff-arr-rate` (60Hz battery ARR) + `ff-presence-sensor` wake.
- **Audio & Gaming**: `ff-audio` OLED quick-mixer, dynamic `ff-jbl-eq-watcher`, `MangoHud` minimal FPS/Temp HUD, `ff-xbox-max-rumble` + `xpadneo` (`disable_deadzones=1`, low-latency BLE `6..10`, `fuzz=0`).
- **Firefox Fix**: `/usr/local/bin/firefox` wrapper loading `/opt/hyprland/client-libs` (`libwayland-client 1.23.0`) to prevent `wl_pointer` event 9 crashes.

## Layout
- `config/hypr/` — `hyprland.conf`, `hypridle.conf`
- `config/waybar/`, `config/wofi/`, `config/mako/`, `config/MangoHud/`
- `config/pipewire/`, `config/wireplumber/` — audio tuning, JBL Pure Bass EQ, BlueZ A2DP config
- `bin/` — `ff-panel`, `ff-dock`, `ff-desktop-widgets`, `ff-audio`, `ff-win-action`, `ff-oled-dim`, `ff-arr-rate`, `sway-arr-daemon`, `ff-game-mode`, `ff-drone-menu`, `ff-jbl-eq-watcher`, `ff-xbox-max-rumble`, `spotify-macos`
- `src/` — `ff-hypr-idle.c`
- `system/` — `hyprland-session`, `hyprland.desktop`, `firefox` wrapper, `99-xbox-max-rumble.rules`, `xpadneo.conf`, `bluetooth-xbox.conf`, `Xresources`, `electron-flags.conf`, `chrome-flags.conf`
