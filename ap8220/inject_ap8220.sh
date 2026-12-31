#!/usr/bin/env bash
# 向 FanchMWRT (OpenWrt 24.10.4) 源码树注入 Aliyun AP8220 (IPQ8071A) 设备支持
# 依据 OpenWrt 上游提交 51d485ef315c ("qualcommax: add support for Aliyun AP8220")
# 用法: bash inject_ap8220.sh <fanchmwrt 源码目录>
set -euo pipefail

SRC="${1:-$PWD}"
PATCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DTS_SRC="$PATCH_DIR/ipq8071-ap8220.dts"
DTS_DIR="$SRC/target/linux/qualcommax/files/arch/arm64/boot/dts/qcom"
IMAGE_MK="$SRC/target/linux/qualcommax/image/ipq807x.mk"
ENVTOOLS_FILE="$SRC/package/boot/uboot-envtools/files/qualcommax_ipq807x"
IPQWIFI_MK="$SRC/package/firmware/ipq-wifi/Makefile"
NETWORK_FILE="$SRC/target/linux/qualcommax/ipq807x/base-files/etc/board.d/02_network"
CALDATA_FILE="$SRC/target/linux/qualcommax/ipq807x/base-files/etc/hotplug.d/firmware/11-ath11k-caldata"
PLATFORM_FILE="$SRC/target/linux/qualcommax/ipq807x/base-files/lib/upgrade/platform.sh"

for f in "$IMAGE_MK" "$ENVTOOLS_FILE" "$IPQWIFI_MK" "$NETWORK_FILE" "$CALDATA_FILE" "$PLATFORM_FILE"; do
  if [ ! -f "$f" ]; then
    echo "ERROR: 未找到文件: $f（源码目录是否正确？）" >&2
    exit 1
  fi
done
if [ ! -d "$DTS_DIR" ]; then
  echo "ERROR: 未找到 DTS 目录: $DTS_DIR" >&2
  exit 1
fi

install -m 0644 "$DTS_SRC" "$DTS_DIR/ipq8071-ap8220.dts"
echo "[1/7] 已复制 DTS: $DTS_DIR/ipq8071-ap8220.dts"

python3 - "$IMAGE_MK" "$ENVTOOLS_FILE" "$IPQWIFI_MK" "$NETWORK_FILE" "$CALDATA_FILE" "$PLATFORM_FILE" "$SRC" <<'PY'
import sys

img, env, ipqwifi, net, cal, plat, src = sys.argv[1:8]

# ---------- 1. target/linux/qualcommax/image/ipq807x.mk ----------
s = open(img, encoding="utf-8").read()
if "define Device/aliyun_ap8220" not in s:
    block = """define Device/aliyun_ap8220
\t$(call Device/FitImage)
\t$(call Device/UbiFit)
\tDEVICE_VENDOR := Aliyun
\tDEVICE_MODEL := AP8220
\tBLOCKSIZE := 128k
\tPAGESIZE := 2048
\tDEVICE_DTS_CONFIG := config@ac02
\tSOC := ipq8071
\tDEVICE_PACKAGES := ipq-wifi-aliyun_ap8220
endef
TARGET_DEVICES += aliyun_ap8220

"""
    anchor = "define Device/arcadyan_aw1000"
    if anchor not in s:
        raise SystemExit("ERROR: ipq807x.mk 中未找到 Device/arcadyan_aw1000 插入点")
    s = s.replace(anchor, block + anchor, 1)
    open(img, "w", encoding="utf-8", newline="\n").write(s)
    print("[2/7] 已写入 ipq807x.mk: Device/aliyun_ap8220")
else:
    print("[2/7] ipq807x.mk 已包含 aliyun_ap8220，跳过")

# ---------- 2. uboot-envtools ----------
s = open(env, encoding="utf-8").read()
if "aliyun,ap8220" not in s:
    old = "compex,wpq873|\\\nedgecore,eap102|\\\nzyxel,nbg7815)\n"
    new = "aliyun,ap8220|\\\n" + old
    if old not in s:
        raise SystemExit("ERROR: uboot-envtools 中未找到插入点")
    s = s.replace(old, new, 1)
    open(env, "w", encoding="utf-8", newline="\n").write(s)
    print("[3/7] 已写入 uboot-envtools: aliyun,ap8220 -> 0:appsblenv 0x10000")
else:
    print("[3/7] uboot-envtools 已包含 aliyun,ap8220，跳过")

# ---------- 3. ipq-wifi Makefile ----------
s = open(ipqwifi, encoding="utf-8").read()
changed = False
if "aliyun_ap8220" not in s:
    old = "\t8devices_mango \\\n"
    new = "\t8devices_mango \\\n\taliyun_ap8220 \\\n"
    if old not in s:
        raise SystemExit("ERROR: ipq-wifi ALLWIFIBOARDS 中未找到 8devices_mango")
    s = s.replace(old, new, 1)
    old2 = "$(eval $(call generate-ipq-wifi-package,8devices_mango,8devices Mango))\n"
    new2 = old2 + "$(eval $(call generate-ipq-wifi-package,aliyun_ap8220,Aliyun AP8220))\n"
    if old2 not in s:
        raise SystemExit("ERROR: ipq-wifi generate 行中未找到 8devices_mango")
    s = s.replace(old2, new2, 1)
    changed = True
# ipq-wifi 源码默认从 git.openwrt.org 全量克隆 qca-wireless，CI 上极易卡住；
# 改用 GitHub 镜像（同一提交 a1529e18，内容一致），克隆仅数秒。
old_url = "PKG_SOURCE_URL=$(PROJECT_GIT)/project/firmware/qca-wireless.git"
new_url = "PKG_SOURCE_URL=https://github.com/openwrt/firmware_qca-wireless.git"
if old_url in s:
    s = s.replace(old_url, new_url, 1)
    changed = True

if changed:
    open(ipqwifi, "w", encoding="utf-8", newline="\n").write(s)
    print("[4/7] 已写入 ipq-wifi/Makefile: ipq-wifi-aliyun_ap8220 + GitHub 镜像源")
else:
    print("[4/7] ipq-wifi/Makefile 已包含 aliyun_ap8220，跳过")

# ---------- 4. 02_network ----------
s = open(net, encoding="utf-8").read()
changed = False
if "aliyun,ap8220" not in s:
    old = "\tedgecore,eap102|\\\n\tyuncore,ax880|\\\n\tzte,mf269)\n\t\tucidef_set_interfaces_lan_wan \"lan\" \"wan\"\n"
    new = "\taliyun,ap8220|\\\n" + old
    if old not in s:
        raise SystemExit("ERROR: 02_network interfaces 中未找到 lan/wan 分组")
    s = s.replace(old, new, 1)
    old2 = "\tcase \"$board\" in\n\t\tlinksys,mx4200v2|\\\n"
    new2 = (
        "\tcase \"$board\" in\n"
        "\t\taliyun,ap8220)\n"
        "\t\t\twan_mac=$(mtd_get_mac_text product_info 0x4b)\n"
        "\t\t\tlan_mac=$(macaddr_add \"$wan_mac\" 1)\n"
        "\t\t\tlabel_mac=\"$wan_mac\"\n"
        "\t\t\t;;\n"
        "\t\tlinksys,mx4200v2|\\\n"
    )
    if old2 not in s:
        raise SystemExit("ERROR: 02_network setup_macs 中未找到 linksys,mx4200v2")
    s = s.replace(old2, new2, 1)
    changed = True
if changed:
    open(net, "w", encoding="utf-8", newline="\n").write(s)
    print("[5/7] 已写入 02_network: lan/wan 映射与 product_info MAC 提取")
else:
    print("[5/7] 02_network 已包含 aliyun,ap8220，跳过")

# ---------- 5. 11-ath11k-caldata ----------
s = open(cal, encoding="utf-8").read()
if "aliyun,ap8220" not in s:
    old = "\tcase \"$board\" in\n\tasus,rt-ax89x)\n"
    new = (
        "\tcase \"$board\" in\n"
        "\taliyun,ap8220)\n"
        "\t\tcaldata_extract \"0:art\" 0x1000 0x20000\n"
        "\t\taddr=$(mtd_get_mac_text product_info 0x4b)\n"
        "\t\tath11k_patch_mac $addr 0\n"
        "\t\tath11k_patch_mac $(macaddr_add $addr 8) 1\n"
        "\t\tath11k_set_macflag\n"
        "\t\t;;\n"
        "\tasus,rt-ax89x)\n"
    )
    if old not in s:
        raise SystemExit("ERROR: 11-ath11k-caldata 中未找到 asus,rt-ax89x 插入点")
    s = s.replace(old, new, 1)
    open(cal, "w", encoding="utf-8", newline="\n").write(s)
    print("[6/7] 已写入 11-ath11k-caldata: Aliyun-AP8220 校准与 MAC patch")
else:
    print("[6/7] 11-ath11k-caldata 已包含 aliyun,ap8220，跳过")

# ---------- 6. platform.sh ----------
s = open(plat, encoding="utf-8").read()
if "aliyun,ap8220" not in s:
    old = "platform_do_upgrade() {\n\tcase \"$(board_name)\" in\n\tarcadyan,aw1000|\\\n"
    new = (
        "platform_do_upgrade() {\n"
        "\tcase \"$(board_name)\" in\n"
        "\taliyun,ap8220)\n"
        "\t\tactive=\"$(fw_printenv -n active)\"\n"
        "\t\tif [ \"$active\" -eq \"1\" ]; then\n"
        "\t\t\tCI_UBIPART=\"rootfs1\"\n"
        "\t\telse\n"
        "\t\t\tCI_UBIPART=\"rootfs2\"\n"
        "\t\tfi\n"
        "\t\tnand_do_upgrade \"$1\"\n"
        "\t\t;;\n"
        "\tarcadyan,aw1000|\\\n"
    )
    if old not in s:
        raise SystemExit("ERROR: platform.sh 中未找到 platform_do_upgrade 插入点")
    s = s.replace(old, new, 1)
    open(plat, "w", encoding="utf-8", newline="\n").write(s)
    print("[7/7] 已写入 platform.sh: active=1 -> rootfs1, 否则 rootfs2")
else:
    print("[7/7] platform.sh 已包含 aliyun,ap8220，跳过")

# ---------- 7. ath11k-firmware：改用本地预取的 IPQ8074 固件文件 ----------
import os
ath = os.path.join(src, "package/firmware/ath11k-firmware/Makefile")
if os.path.exists(ath):
    t = open(ath, encoding="utf-8").read()
    old_decl = """PKG_SOURCE_DATE:=2024-10-14
PKG_SOURCE_VERSION:=15f050122da5ef5bef2cc8c7c19dfb7f98060a49
PKG_MIRROR_HASH:=e7a89d1570f32552ade539376181494724b5eafb31d00451ff2dcf5a2922a0cb
PKG_RELEASE:=1

PKG_SOURCE_PROTO:=git
PKG_SOURCE_URL:=https://git.codelinaro.org/clo/ath-firmware/ath11k-firmware.git
"""
    new_decl = """PKG_RELEASE:=1
# 本地 files/ipq8074 提供 IPQ8074 固件（工作流从 GitHub 镜像预取，避免 CDN 大包下载卡住）
"""
    old_inst = "$(PKG_BUILD_DIR)/IPQ8074/hw2.0/2.9.0.1/WLAN.HK.2.9.0.1-02146-QCAHKSWPL_SILICONZ-1/*"
    new_inst = "./files/ipq8074/*"
    if old_decl in t:
        t = t.replace(old_decl, new_decl, 1)
    if old_inst in t:
        t = t.replace(old_inst, new_inst, 1)
    if "files/ipq8074" in t:
        open(ath, "w", encoding="utf-8", newline="\n").write(t)
        print("[9/9] 已改写 ath11k-firmware: 使用本地 files/ipq8074 固件")
    else:
        print("[9/9] ath11k-firmware 未改动（未找到预期片段）")
else:
    print("[9/9] ath11k-firmware Makefile 不存在，跳过")
PY

# ---------- 7. 第三方 feeds: PassWall + OpenClash ----------
FEEDS="$SRC/feeds.conf.default"
# 固定 fanchmwrt 附加 feed 到 2026-10-22 提交（59c6b96）：
# 之后新增的 luci-app-fwx-topology 与 luci-compat 形成 Kconfig 递归依赖（rpcd 循环），
# 会导致 make defconfig 报 "recursive dependency detected" 并丢弃依赖 select 的包。
if [ -f "$FEEDS" ] && ! grep -q "fanchmwrt-packages.git\^" "$FEEDS"; then
  sed -i 's#^src-git fanchmwrt https://github.com/fanchmwrt/fanchmwrt-packages.git$#src-git fanchmwrt https://github.com/fanchmwrt/fanchmwrt-packages.git^59c6b967e611a8c8562f3fd17eaa6aec9977f071#' "$FEEDS"
  echo "[8/8] feeds.conf.default: 已固定 fanchmwrt feed 到 59c6b96"
fi
if [ -f "$FEEDS" ] && ! grep -q "^src-git passwall " "$FEEDS"; then
  cat >> "$FEEDS" <<'EOF_FEEDS'

src-git passwall https://github.com/Openwrt-Passwall/openwrt-passwall.git^a1ae1524afc06848822135c5fbd0f4f1e35fc648
src-git passwall_packages https://github.com/Openwrt-Passwall/openwrt-passwall-packages.git^35e418bcc0875320d35309485d1bd7fbb5ac8317
src-git openclash https://github.com/vernesong/OpenClash.git^e553e82e01c697aefbe1555261a503f425e00ccd
EOF_FEEDS
  echo "[8/8] feeds.conf.default: 已加入 passwall / passwall_packages / openclash feeds"
else
  echo "[8/8] feeds.conf.default 已含 PassWall/OpenClash feeds，跳过"
fi

echo "Aliyun AP8220 设备注入完成。"
