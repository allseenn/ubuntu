#!/usr/bin/env bash
set -euo pipefail

EDID_DIR="/lib/firmware/edid"
EDID_REL="edid/samsung-ue19d4020.bin"
EDID_OUT="/lib/firmware/${EDID_REL}"
CONNECTOR="${1:-HDMI-A-1}"
XRANDR_OUT="${2:-HDMI-0}"
AUDIO_CARD="${3:-0}"

HOOK_PATH="/etc/initramfs-tools/hooks/radeon-edid"
MODPROBE_CONF="/etc/modprobe.d/radeon-samsung-hdmi.conf"
GRUB_FILE="/etc/default/grub"
KERNEL_ARGS="drm.edid_firmware=${CONNECTOR}:${EDID_REL} video=${CONNECTOR}:e"

# 1. Генерация 256-байтного EDID (EDID 1.3 + CEA-861)
install -d -m 0755 "$EDID_DIR"
python3 - "$EDID_OUT" <<'EOF'
import sys

out_path = sys.argv[1]

def checksum(block127):
    return (-sum(block127)) & 0xFF

# --- Block 0: Base EDID 1.3 (128 bytes) ---
b0 = bytearray(128)
b0[0:8] = b"\x00\xff\xff\xff\xff\xff\xff\x00"
b0[8:10] = bytes([(19 << 2) | (1 >> 3), ((1 & 7) << 5) | 13])
b0[10:12] = b"\x20\x08"
b0[12:16] = b"\x01\x00\x00\x00"
b0[16] = 10
b0[17] = 21
b0[18:20] = b"\x01\x03"
b0[20] = 0x80
b0[21] = 41
b0[22] = 23
b0[23] = 120
b0[24] = 0x0A
b0[25:35] = bytes([0xEE, 0x91, 0xA3, 0x54, 0x4C, 0x99, 0x26, 0x0F, 0x50, 0x54])
b0[35:38] = b"\x21\x08\x00"
for i in range(8):
    b0[38 + i*2 : 40 + i*2] = b"\x01\x01"

pclk = 8550
ha, hbl = 1366, 418
hso, hpw = 70, 143
va, vbl = 768, 30
vso, vpw = 3, 5
hsize_mm, vsize_mm = 409, 230
hborder, vborder = 0, 0
dtd = bytearray(18)
dtd[0] = pclk & 0xFF
dtd[1] = (pclk >> 8) & 0xFF
dtd[2] = ha & 0xFF
dtd[3] = hbl & 0xFF
dtd[4] = ((ha >> 8) << 4) | ((hbl >> 8) & 0x0F)
dtd[5] = va & 0xFF
dtd[6] = vbl & 0xFF
dtd[7] = ((va >> 8) << 4) | ((vbl >> 8) & 0x0F)
dtd[8] = hso & 0xFF
dtd[9] = hpw & 0xFF
dtd[10] = ((vso & 0x0F) << 4) | (vpw & 0x0F)
dtd[11] = (((hso >> 8) & 3) << 6) | (((hpw >> 8) & 3) << 4) | (((vso >> 4) & 3) << 2) | ((vpw >> 4) & 3)
dtd[12] = hsize_mm & 0xFF
dtd[13] = vsize_mm & 0xFF
dtd[14] = (((hsize_mm >> 8) & 0x0F) << 4) | ((vsize_mm >> 8) & 0x0F)
dtd[15] = hborder
dtd[16] = vborder
dtd[17] = 0x1E
b0[54:72] = dtd

def make_desc(tag, text):
    raw = text.encode("ascii")[:13].ljust(13, b" ")
    if len(text) < 13:
        raw = text.encode("ascii") + b"\x0a" + b" " * (12 - len(text))
    return bytes([0x00, 0x00, 0x00, tag, 0x00]) + raw

b0[72:90] = bytes([0x00, 0x00, 0x00, 0xFD, 0x00, 50, 75, 30, 65, 11, 0x00, 0x0A, 0x20, 0x20, 0x20, 0x20, 0x20, 0x20])
b0[90:108] = make_desc(0xFC, "UE19D4020")
b0[108:126] = make_desc(0xFF, "SAM0101")
b0[126] = 1
b0[127] = checksum(b0[:127])

# --- Block 1: CEA-861 Extension (128 bytes) ---
b1 = bytearray(128)
b1[0] = 0x02
b1[1] = 0x03
adb = bytes([(1 << 5) | 3, 0x09, 0x07, 0x07])
vdb = bytes([(2 << 5) | 2, 0x01, 0x04])
data_blocks = adb + vdb
dtd_offset = 4 + len(data_blocks)
b1[2] = dtd_offset
b1[3] = 0x40
b1[4 : 4 + len(data_blocks)] = data_blocks
b1[dtd_offset : dtd_offset + 18] = dtd
b1[127] = checksum(b1[:127])

with open(out_path, "wb") as f:
    f.write(b0 + b1)
EOF
chmod 0644 "$EDID_OUT"

# 2. Опции radeon и хук initramfs
cat >"$MODPROBE_CONF" <<EOF
options radeon audio=1
EOF

cat >"$HOOK_PATH" <<EOF
#!/bin/sh
set -e
PREREQ=""
case \$1 in
  prereqs) echo "\$PREREQ"; exit 0 ;;
esac
. /usr/share/initramfs-tools/hook-functions
if [ -f "/lib/firmware/$EDID_REL" ]; then
  copy_file firmware "/lib/firmware/$EDID_REL" "/lib/firmware/$EDID_REL"
fi
EOF
chmod 0755 "$HOOK_PATH"
update-initramfs -u

# 3. Обновление GRUB_CMDLINE_LINUX_DEFAULT и запуск update-grub
if [[ -f "$GRUB_FILE" ]]; then
  cp -a "$GRUB_FILE" "${GRUB_FILE}.bak"
  python3 - "$GRUB_FILE" "$KERNEL_ARGS" <<'EOF'
import re, sys

path, extra_args = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as f:
    content = f.read()

pattern = re.compile(r'^(GRUB_CMDLINE_LINUX_DEFAULT=")(.*)(")$', re.M)
m = pattern.search(content)
if not m:
    raise SystemExit("Не найдена строка GRUB_CMDLINE_LINUX_DEFAULT в /etc/default/grub")

current = m.group(2)
tokens = current.split()
for arg in extra_args.split():
    if arg not in tokens:
        tokens.append(arg)

new_line = f'{m.group(1)}{" ".join(tokens)}{m.group(3)}'
content = pattern.sub(new_line, content, count=1)
with open(path, "w", encoding="utf-8") as f:
    f.write(content)
EOF
  update-grub
fi

# 4. Применение в текущей X11-сессии (если запущен X)
if [[ -n "${DISPLAY:-}" ]] && command -v xrandr >/dev/null 2>&1; then
  xrandr --output "$XRANDR_OUT" --set audio on || true
  xrandr --output "$XRANDR_OUT" --auto || true
fi

# 5. Восстановление микшера VT1708S (card 0) и сохранение состояния
amixer -c "$AUDIO_CARD" cset numid=32 on
amixer -c "$AUDIO_CARD" cset numid=11 off,off
amixer -c "$AUDIO_CARD" cset numid=16 on,on
amixer -c "$AUDIO_CARD" cset numid=2 on,on
amixer -c "$AUDIO_CARD" cset numid=4 on,on
amixer -c "$AUDIO_CARD" cset numid=7 on
amixer -c "$AUDIO_CARD" cset numid=8 on
amixer -c "$AUDIO_CARD" cset numid=18 on,on
amixer -c "$AUDIO_CARD" cset numid=22 on,on
amixer -c "$AUDIO_CARD" cset numid=30 off
amixer -c "$AUDIO_CARD" cset numid=29 off
amixer -c "$AUDIO_CARD" cset numid=14 on,on
amixer -c "$AUDIO_CARD" cset numid=10 on,on

amixer -c "$AUDIO_CARD" cset numid=31 40
amixer -c "$AUDIO_CARD" cset numid=1 42,42
amixer -c "$AUDIO_CARD" cset numid=46 255,255
amixer -c "$AUDIO_CARD" cset numid=24 0,0
amixer -c "$AUDIO_CARD" cset numid=15 30,30
amixer -c "$AUDIO_CARD" cset numid=3 42,42
amixer -c "$AUDIO_CARD" cset numid=5 42
amixer -c "$AUDIO_CARD" cset numid=6 42
amixer -c "$AUDIO_CARD" cset numid=17 30,30
amixer -c "$AUDIO_CARD" cset numid=21 29,29
amixer -c "$AUDIO_CARD" cset numid=47 60,60
amixer -c "$AUDIO_CARD" cset numid=23 0,0
amixer -c "$AUDIO_CARD" cset numid=9 42,42

amixer -c "$AUDIO_CARD" cset numid=20 1
amixer -c "$AUDIO_CARD" cset numid=12 0
amixer -c "$AUDIO_CARD" cset numid=19 0
amixer -c "$AUDIO_CARD" cset numid=25 0
amixer -c "$AUDIO_CARD" cset numid=28 'AES0=0x04,AES1=0x82,AES2=0x00,AES3=0x02'

alsactl store "$AUDIO_CARD"
echo "Готово: EDID собран (256B), initramfs и GRUB обновлены, микшер card ${AUDIO_CARD} сохранён."