#!/bin/bash
# 切换 AppleALC 音频 layout-id（改完需要重启才生效）
#
# 用法: sudo bash set-layout.sh 12
# 候选: 11（本机可用）→ 12 → 13
#
# 说明: 自动定位内置硬盘的 ESP。APFS 下不能用 `diskutil info /` 的分区号，
#       要顺着 APFS Physical Store 找到物理盘再取第一个分区。

set -euo pipefail

ID="${1:?用法: sudo bash set-layout.sh <layout-id>}"

if [ "$(id -u)" -ne 0 ]; then
    exec sudo -p "[sudo] 请输入登录密码: " bash "$0" "$@"
fi

# ---- 定位 ESP ----
PS=$(diskutil info / | awk -F: '/APFS Physical Store/{gsub(/ /,"",$2); print $2}')
[ -n "$PS" ] || { echo "❌ 找不到系统盘的物理分区"; exit 1; }
ROOT_DISK=$(printf '%s' "$PS" | sed -E 's/s[0-9]+$//')
ESP="/dev/${ROOT_DISK}s1"

diskutil mount "$ESP" >/dev/null 2>&1 || true
sleep 1
MNT=$(diskutil info "$ESP" | awk -F: '/Mount Point/{sub(/^ +/,"",$2); print $2}')
MNT="${MNT%/}"

CFG="$MNT/EFI/OC/config.plist"
[ -f "$CFG" ] || { echo "❌ 找不到 $CFG"; exit 1; }

# ---- 修改 ----
/usr/libexec/PlistBuddy -c "Set :DeviceProperties:Add:PciRoot(0x0)/Pci(0x1f,0x3):layout-id $ID" "$CFG"
plutil -lint "$CFG"
sync

echo "✅ layout-id 已改为 $ID，重启后生效"
echo "   如果内置喇叭仍然无声，依次试: 11 → 12 → 13"
