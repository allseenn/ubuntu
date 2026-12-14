# HDMI Display & Audio Recovery Script

## Why HDMI Fails on This Setup

- **HDMI video/handshake issues:** On the **Radeon HD 7570 (`TURKS`)** connected via a direct HDMI-HDMI cable to LCD TV **Samsung UE19D4020NW**, EDID/mode detection can fail or produce an unstable signal during boot, while enabling `audio=1` on the `radeon` driver helps stabilize the HDMI output path.
- **No audio over HDMI:** HDMI audio (`card 1`, `HDA ATI HDMI`) lacks valid ELD / monitor presence handshake (`monitor_present 0`, `eld_valid 0`), so audio does not pass over HDMI to the Samsung display.

## Solution Included in the Script

- **Custom 256-byte EDID & early boot persistence:** Generates a 256-byte EDID binary (`EDID 1.3` + `CEA-861` extension for `UE19D4020`, `1366x768@60Hz`) at `/lib/firmware/edid/samsung-ue19d4020.bin`, sets `options radeon audio=1`, embeds the firmware into `initramfs`, updates `GRUB_CMDLINE_LINUX_DEFAULT` with `drm.edid_firmware` and `video=<connector>:e`, runs `update-grub`, and applies `xrandr` settings if X11 is active.
- **Analog audio fallback (`VT1708S` / `card 0`):** Because HDMI audio is not passed to the display, the script also restores the ALSA mixer state for the motherboard's `VT1708S` (`HDA ATI SB`, `card 0`) analog subsystem and saves it via `alsactl store`.

[Recovery script](./samsung-ue19d4020.sh)