#!/bin/bash
# 把 EFI 安装到内置硬盘的 ESP 分区。
#
# ⚠️ 风险提示：这个脚本会改写启动分区。执行前请确保：
#     1. 有一个能正常启动的 U 盘（救援盘）
#     2. 已备份现有 ESP
#     ESP 空间通常只有 100 MB 左右，Windows 会占掉约 26 MB。
#
# 用法: sudo bash install.sh [EFI源目录]
# 默认源: 脚本所在目录的上一级（即仓库根的 EFI/）

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SRC="${1:-$HERE/../EFI}"
TS=$(date +%Y%m%d-%H%M%S)

if [ "$(id -u)" -ne 0 ]; then
    echo "需要管理员权限，正在重新以 sudo 运行…"
    exec sudo -p "[sudo] 请输入登录密码: " bash "$0" "$@"
fi

[ -d "$SRC/OC" ] || { echo "❌ 找不到 $SRC/OC"; exit 1; }

# ---- 定位 ESP ----
# APFS 下 `diskutil info /` 的 Part of Whole 是合成盘，必须顺着 APFS Physical Store 找物理盘
PS=$(diskutil info / | awk -F: '/APFS Physical Store/{gsub(/ /,"",$2); print $2}')
[ -n "$PS" ] || { echo "❌ 找不到系统盘的物理分区"; exit 1; }
ROOT_DISK=$(printf '%s' "$PS" | sed -E 's/s[0-9]+$//')
ESP="/dev/${ROOT_DISK}s1"

echo "系统分区: $PS"
echo "物理盘  : $ROOT_DISK"
echo "ESP     : $ESP"

diskutil mount "$ESP" >/dev/null 2>&1 || true
sleep 1
MNT=$(diskutil info "$ESP" | awk -F: '/Mount Point/{sub(/^ +/,"",$2); print $2}')
MNT="${MNT%/}"

# ---- 硬校验：确认真的是那个 FAT32 的 ESP，避免误写到 APFS 系统卷 ----
DEV=$(diskutil info "$MNT" 2>/dev/null | awk -F: '/Device Node/{gsub(/ /,"",$2); print $2}')
FS=$(diskutil info "$MNT" 2>/dev/null | awk -F: '/File System Personality/{sub(/^ +/,"",$2); print $2}')
if [ "$DEV" != "$ESP" ] || ! echo "$FS" | grep -qi "MS-DOS"; then
    echo "❌ 挂载校验失败：$MNT (device=$DEV, fs=$FS) 不是 FAT32 的 ESP，已中止"
    exit 1
fi
echo "挂载点  : $MNT ($FS)"
df -h "$MNT" | tail -1

# ---- 空间检查（替换是「先删旧再写新」，所以旧 OC 的体积也算可用） ----
NEED=$(du -sm "$SRC" | awk '{print $1}')
OLD=$(du -sm "$MNT/EFI/OC" 2>/dev/null | awk '{print $1}'); OLD=${OLD:-0}
AVAIL=$(df -m "$MNT" | tail -1 | awk '{print $4}')
echo "需要 ${NEED}MB / 可用 ${AVAIL}MB / 旧 OC 占 ${OLD}MB"
[ $((AVAIL + OLD)) -gt $((NEED + 5)) ] || { echo "❌ ESP 空间不足"; exit 1; }

# ---- 备份到调用者的桌面 ----
REAL_USER="${SUDO_USER:-$USER}"
BACKUP="/Users/${REAL_USER}/Desktop/ESP-BACKUP-${TS}"
echo "→ 备份现有 ESP 到 $BACKUP"
mkdir -p "$BACKUP"
[ -d "$MNT/EFI" ] && rsync -a "$MNT/EFI/" "$BACKUP/" || true

# ---- 写入 ----
echo "→ 写入 OpenCore"
rm -rf "$MNT/EFI/OC"
mkdir -p "$MNT/EFI/OC" "$MNT/EFI/BOOT"
rsync -a "$SRC/OC/" "$MNT/EFI/OC/"
cp -f "$SRC/BOOT/BOOTx64.efi" "$MNT/EFI/BOOT/BOOTx64.efi"

echo "→ 注册启动项"
bless --mount "$MNT" --setBoot --file "$MNT/EFI/BOOT/BOOTx64.efi" >/dev/null 2>&1 || true

sync
df -h "$MNT" | tail -1
echo
echo "✅ 完成。"
echo "   备份位置: $BACKUP"
echo "   回滚方法: 用备份覆盖回 ESP 的 EFI 目录，或直接用救援 U 盘启动。"
echo
echo "⚠️  建议改写完后跑一次校验:"
echo "   bash \"$HERE/check-usb.sh\" \"$SRC\" \"$MNT/EFI\""
