#!/usr/bin/env bash
# 向 VIKINGYFY/immortalwrt owrt (6.18) 注入 KST-WF3000A 设备
# 用法: inject_device.sh <源码目录> <补丁目录>
set -euo pipefail
SRC="$1"
PATCHDIR="$2"
DTS_DIR="$SRC/target/linux/mediatek/dts"
IMG="$SRC/target/linux/mediatek/image/filogic.mk"

cp "$PATCHDIR/mt7981b-kst-wf3000a.dtsi" "$DTS_DIR/"
cp "$PATCHDIR/mt7981b-kst-wf3000a.dts" "$DTS_DIR/"

# 注入 02_network：KST-WF3000A 的 LAN/WAN 接口与 MAC 规则
#   LAN = factory 0x04 (2.4G MAC) - 2，WAN = LAN + 1，label = LAN
NET="$SRC/target/linux/mediatek/base-files/etc/board.d/02_network"
if [ -f "$NET" ] && ! grep -q "kst,wf3000a)" "$NET"; then
python3 - "$NET" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p, encoding="utf-8").read()
if "kst,wf3000a)" in s:
    sys.exit(0)
anchor_if = '\t*)\n\t\tucidef_set_interfaces_lan_wan "lan1 lan2 lan3 lan4" wan\n'
ins_if = '\tkst,wf3000a)\n\t\tucidef_set_interfaces_lan_wan "lan1 lan2 lan3" wan\n\t\t;;\n'
if anchor_if not in s:
    raise SystemExit("02_network interfaces anchor not found")
s = s.replace(anchor_if, ins_if + anchor_if, 1)
anchor_mac = '\tyuncore,ax835)\n\t\tlabel_mac=$(mtd_get_mac_binary "Factory" 0x4)\n\t\t;;\n\tesac\n'
ins_mac = ('\tkst,wf3000a)\n'
           '\t\twlan_2g_mac=$(mtd_get_mac_binary Factory 4)\n'
           '\t\tlan_mac=$(macaddr_add "$wlan_2g_mac" -2)\n'
           '\t\twan_mac=$(macaddr_add "$lan_mac" 1)\n'
           '\t\tlabel_mac=$lan_mac\n'
           '\t\t;;\n')
if anchor_mac not in s:
    raise SystemExit("02_network mac anchor not found")
s = s.replace(anchor_mac, ins_mac + anchor_mac, 1)
open(p, "w", encoding="utf-8").write(s)
print("Patched 02_network for kst,wf3000a")
PYEOF
fi

if ! grep -q "define Device/kst_wf3000a$" "$IMG"; then
cat >> "$IMG" <<'EOF'

define Device/kst_wf3000a
  DEVICE_VENDOR := KST
  DEVICE_MODEL := WF3000A
  DEVICE_DTS := mt7981b-kst-wf3000a
  DEVICE_DTS_DIR := ../dts
  DEVICE_PACKAGES := kmod-mt7915e kmod-mt7981-firmware mt7981-wo-firmware
  SUPPORTED_DEVICES := kst,wf3000a
  UBINIZE_OPTS := -E 5
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  IMAGE_SIZE := 116736k
  KERNEL_IN_UBI := 1
  IMAGES += factory.bin
  IMAGE/factory.bin := append-ubi | check-size $$$$(IMAGE_SIZE)
  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata
  KERNEL = kernel-bin | lzma | \
	fit lzma $$(KDIR)/image-$$(firstword $$(DEVICE_DTS)).dtb
  KERNEL_INITRAMFS = kernel-bin | lzma | \
	fit lzma $$(KDIR)/image-$$(firstword $$(DEVICE_DTS)).dtb with-initrd
endef
TARGET_DEVICES += kst_wf3000a
EOF
fi

cat > "$SRC/.config" <<'EOF'
CONFIG_TARGET_mediatek=y
CONFIG_TARGET_mediatek_filogic=y
CONFIG_TARGET_mediatek_filogic_DEVICE_kst_wf3000a=y
EOF

echo "Injected. Device check:"
grep -n -A3 "define Device/kst_wf3000a$" "$IMG" | head -5
echo ".config:"
cat "$SRC/.config"
