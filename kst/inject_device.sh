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
