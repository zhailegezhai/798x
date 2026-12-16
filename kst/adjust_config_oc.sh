#!/usr/bin/env bash
# KST-WF3000A OpenClash 版：保留 openclash，去掉 passwall
set -euo pipefail
CFG="${1:-.config}"
echo "=== KST config adjust (OpenClash edition): $CFG ==="

DISABLE=(
  easytier luci-app-easytier luci-i18n-easytier-zh-cn
  lucky luci-app-lucky luci-i18n-lucky-zh-cn
  axonhub luci-app-axonhub luci-i18n-axonhub-zh-cn
  cloudflared luci-app-cloudflared luci-i18n-cloudflared-zh-cn
  luci-app-samba4 luci-i18n-samba4-zh-cn
  luci-app-vlmcsd luci-i18n-vlmcsd-zh-cn
  luci-app-tingreader luci-i18n-tingreader-zh-cn
  luci-app-ttyd luci-i18n-ttyd-zh-cn
  luci-app-wolultra luci-i18n-wolultra-zh-cn
  luci-app-mini-diskmanager luci-i18n-mini-diskmanager-zh-cn
  luci-app-passwall luci-i18n-passwall-zh-cn
)

ENABLE=(
  luci-app-openclash
  luci-i18n-openclash-zh-cn
)

set_symbol() {
  local key="CONFIG_PACKAGE_${1}"
  if grep -q "^${key}=" "$CFG"; then
    sed -i "s/^${key}=.*/${key}=${2}/" "$CFG"
  else
    echo "${key}=${2}" >> "$CFG"
  fi
}
for sym in "${DISABLE[@]}"; do set_symbol "$sym" n; done
for sym in "${ENABLE[@]}"; do set_symbol "$sym" y; done

echo "Disabled: ${DISABLE[*]}"
echo "Enabled:  ${ENABLE[*]}"
