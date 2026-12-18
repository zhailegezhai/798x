#!/usr/bin/env bash
# 向 FanchMWRT (OpenWrt 24.10.4) 源码树注入 HONOR FUR-602/603 设备支持
# 用法: bash inject_device.sh <fanchmwrt 源码目录>
set -euo pipefail

SRC="${1:-$PWD}"
PATCH_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

DTS_SRC="$PATCH_DIR/mt7981b-honor-fur-602.dts"
DTS_DIR="$SRC/target/linux/mediatek/dts"
IMAGE_MK="$SRC/target/linux/mediatek/image/filogic.mk"
NETWORK_FILE="$SRC/target/linux/mediatek/filogic/base-files/etc/board.d/02_network"
ENVTOOLS_FILE="$SRC/package/boot/uboot-envtools/files/mediatek_filogic"

for f in "$IMAGE_MK" "$NETWORK_FILE" "$ENVTOOLS_FILE"; do
  if [ ! -f "$f" ]; then
    echo "ERROR: 未找到文件: $f（源码目录是否正确？）" >&2
    exit 1
  fi
done
if [ ! -d "$DTS_DIR" ]; then
  echo "ERROR: 未找到 DTS 目录: $DTS_DIR" >&2
  exit 1
fi

install -m 0644 "$DTS_SRC" "$DTS_DIR/mt7981b-honor-fur-602.dts"
echo "[1/4] 已复制 DTS: $DTS_DIR/mt7981b-honor-fur-602.dts"

python3 - "$IMAGE_MK" "$NETWORK_FILE" "$ENVTOOLS_FILE" "$SRC" <<'PY'
import sys, os

img, net, env, src = sys.argv[1:5]

# ---------- 1. target/linux/mediatek/image/filogic.mk ----------
s = open(img, encoding="utf-8").read()
if "define Device/honor_fur-602" not in s:
    block = """define Device/honor_fur-602
  DEVICE_VENDOR := HONOR
  DEVICE_MODEL := FUR-602/603
  DEVICE_VARIANT := (expand 114M layout)
  DEVICE_DTS := mt7981b-honor-fur-602
  DEVICE_DTS_DIR := ../dts
  SUPPORTED_DEVICES += honor,fur-602
  DEVICE_PACKAGES := kmod-mt7915e kmod-mt7981-firmware mt7981-wo-firmware uboot-envtools
  UBINIZE_OPTS := -E 5
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  IMAGE_SIZE := 116736k
  KERNEL_IN_UBI := 1
  IMAGES += factory.bin
  IMAGE/factory.bin := append-ubi | check-size $$$$(IMAGE_SIZE)
  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata
endef
TARGET_DEVICES += honor_fur-602

"""
    anchor = "define Device/hiveton_h5000m"
    if anchor in s:
        s = s.replace(anchor, block + anchor, 1)
    else:
        s = s.rstrip("\n") + "\n\n" + block
    open(img, "w", encoding="utf-8", newline="\n").write(s)
    print("[2/4] 已写入 filogic.mk 设备定义: honor_fur-602")
else:
    print("[2/4] filogic.mk 已包含 honor_fur-602，跳过")

# ---------- 2. base-files/etc/board.d/02_network ----------
s = open(net, encoding="utf-8").read()
changed = False
if "honor,fur-602|" not in s:
    old = "\tconfiabits,mt7981|\\\n\tcudy,wr3000-v1|\\\n"
    new = "\tconfiabits,mt7981|\\\n\thonor,fur-602|\\\n\tcudy,wr3000-v1|\\\n"
    if old not in s:
        raise SystemExit("ERROR: 02_network 中未找到接口分组插入点")
    s = s.replace(old, new, 1)
    changed = True

if "honor,fur-602*)" not in s:
    old = "\tyuncore,ax835)\n\t\tlabel_mac=$(mtd_get_mac_binary \"Factory\" 0x4)\n"
    new = (
        "\thonor,fur-602*)\n"
        "\t\twan_mac=$(mtd_get_mac_binary Factory 0x24)\n"
        "\t\tlan_mac=$(mtd_get_mac_binary Factory 0x2a)\n"
        "\t\tlabel_mac=$lan_mac\n"
        "\t\t;;\n"
        + old
    )
    if old not in s:
        raise SystemExit("ERROR: 02_network 中未找到 mediatek_setup_macs 插入点")
    s = s.replace(old, new, 1)
    changed = True

if changed:
    open(net, "w", encoding="utf-8", newline="\n").write(s)
    print("[3/4] 已写入 02_network: 网口映射(lan1 lan2 lan3 + wan) 与 Factory MAC 读取")
else:
    print("[3/4] 02_network 已包含 honor,fur-602，跳过")

# ---------- 3. uboot-envtools ----------
s = open(env, encoding="utf-8").read()
if "honor,fur-602" not in s:
    anchor = "comfast,cf-e393ax)\n"
    block = (
        "honor,fur-602*)\n"
        "\tubootenv_add_uci_config \"/dev/mtd1\" \"0x0\" \"0x20000\" \"0x20000\" \"1\"\n"
        "\t;;\n"
    )
    if anchor not in s:
        raise SystemExit("ERROR: uboot-envtools 中未找到插入点")
    s = s.replace(anchor, block + anchor, 1)
    open(env, "w", encoding="utf-8", newline="\n").write(s)
    print("[4/4] 已写入 uboot-envtools: /dev/mtd1 env 0x20000, 单副本")
else:
    print("[4/4] uboot-envtools 已包含 honor,fur-602，跳过")

# ---------- 4. fcm 包在 OpenWrt 24.10 上的构建适配 ----------
# /var 在 root-mediatek 镜像根中是 -> /tmp 的符号链接，向 $(1)/var 下安装目录会导致
# "cp: cannot overwrite non-directory .../var with directory" 打包失败。
# fwx-audit 运行时会自行 mkdir -p /var/log/fwx，因此直接去掉该安装行。
fa = os.path.join(src, "package/fcm/fwx-audit/Makefile")
if os.path.exists(fa):
    s = open(fa, encoding="utf-8").read()
    if "$(INSTALL_DIR) $(1)/var/log/fwx" in s:
        s = "\n".join(line for line in s.splitlines()
                      if "$(INSTALL_DIR) $(1)/var/log/fwx" not in line) + "\n"
        open(fa, "w", encoding="utf-8", newline="\n").write(s)
        print("[5/5] 已修复 fwx-audit Makefile: 移除 /var/log/fwx 安装行")
    else:
        print("[5/5] fwx-audit Makefile 无需修复")

# 24.10 内核已内建 CONFIG_VLAN_8021Q=y，不存在 kmod-8021q 软件包；
# 依赖名无效会导致 fwx-vlan 被跳过/缺依赖，移除该无效依赖。
fv = os.path.join(src, "package/fcm/fwx-vlan/Makefile")
if os.path.exists(fv):
    s = open(fv, encoding="utf-8").read()
    if "+kmod-8021q " in s:
        s = s.replace("+kmod-8021q ", "", 1)
        open(fv, "w", encoding="utf-8", newline="\n").write(s)
        print("[5/5] 已修复 fwx-vlan Makefile: 移除无效依赖 kmod-8021q")
    else:
        print("[5/5] fwx-vlan Makefile 无需修复")

# fwxd 的 fwx_common.h 与 fwx.h 重复定义 LOG_ERROR/LOG_WARN/LOG_INFO/LOG_DEBUG。
# 当 fwx.h 先被包含时，fwx_common.h 重定义 LOG_INFO 为 syslog(LOG_INFO, ...)，
# 宏自引用被预处理器抑制后变成未声明的标识符，在 GCC 13 musl 下直接编译失败。
# 修复：先 undef 旧宏，LOG_INFO 的优先级改用数值 6，避免自引用。
fh = os.path.join(src, "package/fcm/fwxd/src/fwx_common.h")
if os.path.exists(fh):
    s = open(fh, encoding="utf-8").read()
    start = s.find("#define LOG_ERROR(fmt, ...) \\")
    end = s.find("\n/*", start) if start != -1 else -1
    if start != -1 and end != -1 and "syslog(LOG_INFO" in s[start:end]:
        new_block = """#undef LOG_ERROR
#undef LOG_WARN
#undef LOG_INFO
#undef LOG_DEBUG

#define LOG_ERROR(fmt, ...) \\
    syslog(LOG_ERR, "[FWX][ERROR] " fmt, ##__VA_ARGS__)

#define LOG_WARN(fmt, ...) \\
    syslog(LOG_WARNING, "[FWX][WARN] " fmt, ##__VA_ARGS__)

#define LOG_INFO(fmt, ...) \\
    syslog(6, "[FWX][INFO] " fmt, ##__VA_ARGS__)

#if FWX_DEBUG_LEVEL > 0
#define LOG_DEBUG(fmt, ...) \\
    syslog(7, "[FWX][DEBUG] " fmt, ##__VA_ARGS__)
#else
#define LOG_DEBUG(fmt, ...) do {} while(0)
#endif
"""
        s = s[:start] + new_block + s[end:]
        open(fh, "w", encoding="utf-8", newline="\n").write(s)
        print("[6/6] 已修复 fwxd/src/fwx_common.h: 解除 LOG_* 宏冲突")
    else:
        print("[6/6] fwxd/src/fwx_common.h 无需修复")

# fwxd 的 fwx_common.h 只包含了 stdio/stdlib/string/stdint，但自身与各 .c 使用了
# access()/F_OK、strncasecmp()、stat()、localtime()、strdup() 等 POSIX 接口；
# 在 musl + -Werror=implicit-function-declaration 下会按编译顺序逐个报错。
# 在公共头中一次性补齐所需的标准/POSIX 头文件。
if os.path.exists(fh):
    s = open(fh, encoding="utf-8").read()
    if "#include <unistd.h>" not in s:
        old = "#include <stdint.h>\n"
        add = (
            "#include <stdint.h>\n"
            "#include <stdbool.h>\n"
            "#include <stdarg.h>\n"
            "#include <limits.h>\n"
            "#include <unistd.h>\n"
            "#include <fcntl.h>\n"
            "#include <errno.h>\n"
            "#include <ctype.h>\n"
            "#include <strings.h>\n"
            "#include <time.h>\n"
            "#include <dirent.h>\n"
            "#include <sys/types.h>\n"
            "#include <sys/stat.h>\n"
            "#include <sys/time.h>\n"
        )
        if old not in s:
            raise SystemExit("ERROR: fwx_common.h 未找到 #include <stdint.h>")
        s = s.replace(old, add, 1)
        open(fh, "w", encoding="utf-8", newline="\n").write(s)
        print("[8/8] fwx_common.h: 补齐 unistd/strings/stat/time 等标准头文件")
    else:
        print("[8/8] fwx_common.h 头文件已补齐")

# FanchMWRT 源码中部分中文注释在生成时被截断（UTF-8 残字节 + '?'），
# 把紧随其后的代码并进了 // 注释，或吞掉字符串结束引号，导致 musl/GCC 13 编译失败。
# 下面按字节精确修复，恢复换行与字符串引号。
import re

# fwx_ubus.c: "// 注释<残字节>?   <代码>" -> 补回换行（块注释内同样安全）
ub = os.path.join(src, "package/fcm/fwxd/src/fwx_ubus.c")
b = open(ub, "rb").read()
n = b.count(b"\xef\xbf\xbd?")
if n:
    b = b.replace(b"\xef\xbf\xbd?", b"\xef\xbf\xbd\n")
    open(ub, "wb").write(b)
print(f"[7/7] fwx_ubus.c: 修复 {n} 处被注释吞掉的换行")

# fwx_system.c: "// 默认值为0（light<残字节>?    <代码>" -> 补回全角右括号与换行
sy = os.path.join(src, "package/fcm/fwxd/src/fwx_system.c")
b = open(sy, "rb").read()
n = b.count(b"\xef\xbc?    ")
if n:
    b = b.replace(b"\xef\xbc?    ", b"\xef\xbc\x89\n    ")
    open(sy, "wb").write(b)
print(f"[7/7] fwx_system.c: 修复 {n} 处被注释吞掉的语句")

# fwx_hardware.c: display_name 字符串缺结束引号 -> 补回合法字符串
hw = os.path.join(src, "package/fcm/fwxd/src/fwx_hardware.c")
b = open(hw, "rb").read()
fixed = 0
for name in ("最小防御", "最大防御"):
    b, n = re.subn(rb'\.display_name = "[^"\r\n]*\?,',
                   ('.display_name = "' + name + '",').encode("utf-8"), b, count=1)
    fixed += n
if fixed:
    open(hw, "wb").write(b)
print(f"[7/7] fwx_hardware.c: 修复 {fixed} 处未闭合的 display_name 字符串")
PY

echo "HONOR FUR-602/603 设备注入完成。"
