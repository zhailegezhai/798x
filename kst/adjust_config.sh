#!/usr/bin/env bash
# 在 make defconfig 前强制调整 KST-WF3000A 的 .config
# 关闭指定的大插件，加入 passwall，确保镜像塞进 114MB ubi
set -euo pipefail
CFG="${1:-.config}"

echo "=== KST config adjust: $CFG ==="

# 需要关闭的插件符号（用户指定：1-9, 11, 14）
DISABLE=(
  luci-app-openclash
  easytier luci-app-easytier
  lucky luci-app-lucky
  axonhub luci-app-axonhub
  cloudflared luci-app-cloudflared
  luci-app-samba4
  luci-app-vlmcsd
  luci-app-tingreader luci-i18n-tingreader-zh-cn
  luci-app-ttyd luci-i18n-ttyd-zh-cn
  luci-app-wolultra luci-i18n-wolultra-zh-cn
  luci-app-mini-diskmanager luci-i18n-mini-diskmanager-zh-cn
)

# 关闭相关 i18n（避免 orphan 占位）
DISABLE+=(
  luci-i18n-openclash-zh-cn
  luci-i18n-easytier-zh-cn
  luci-i18n-lucky-zh-cn
  luci-i18n-axonhub-zh-cn
  luci-i18n-cloudflared-zh-cn
  luci-i18n-samba4-zh-cn
  luci-i18n-vlmcsd-zh-cn
)

# 需要启用的新增插件
ENABLE=(
  luci-app-passwall
  luci-i18n-passwall-zh-cn
)

set_symbol() {
  local sym="$1" val="$2" key="CONFIG_PACKAGE_${1}"
  if grep -q "^${key}=" "$CFG"; then
    sed -i "s/^${key}=.*/${key}=${val}/" "$CFG"
  else
    echo "${key}=${val}" >> "$CFG"
  fi
}

for sym in "${DISABLE[@]}"; do
  set_symbol "$sym" n
done

for sym in "${ENABLE[@]}"; do
  set_symbol "$sym" y
done

echo "Disabled plugins: ${DISABLE[*]}"
echo "Enabled plugins:  ${ENABLE[*]}"
