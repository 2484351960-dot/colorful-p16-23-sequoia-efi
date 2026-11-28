#!/bin/bash
# 导出本机真实的 ACPI 表（DSDT / SSDT），用于制作针对自己机器的补丁。
#
# 为什么需要：同型号机器不同 BIOS 版本，ACPI 表可能完全不同。
#           直接套用别人 EFI 里的 ACPI 补丁字节，很可能打不中。
#           本机 DSDT 是 541 KB，而某个参考 EFI 里的是 655 KB，
#           `_PSR`（电源检测）实现完全不一样。
#
# 用法:
#   sudo bash dump-acpi.sh           # 开启 SysReport 并提示重启
#   sudo bash dump-acpi.sh --off     # 导出完成后关闭 SysReport
#
# 导出位置（注意是 EFI 分区的根目录，不是 EFI/OC/）:
#   <EFI分区>/SysReport/ACPI/DSDT.aml

set -euo pipefail

MODE="${1:-on}"

if [ "$(id -u)" -ne 0 ]; then
    exec sudo -p "[sudo] 请输入登录密码: " bash "$0" "$@"
fi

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

if [ "$MODE" = "--off" ]; then
    /usr/libexec/PlistBuddy -c "Set :Misc:Debug:SysReport false" "$CFG"
    echo "✅ 已关闭 SysReport"
else
    /usr/libexec/PlistBuddy -c "Set :Misc:Debug:SysReport true" "$CFG"
    echo "✅ 已开启 SysReport"
    echo
    echo "接下来:"
    echo "  1. 重启一次（OpenCore 会在启动时导出全部 ACPI 表）"
    echo "  2. 导出位置: $MNT/SysReport/ACPI/DSDT.aml"
    echo "  3. 拿到 DSDT 后，关掉它: sudo bash $0 --off"
    echo
    echo "提示: OpenCore 的 Debug.Target 需要包含写文件位（如 67）才会输出日志，"
    echo "      但 SysReport 的导出不依赖它。"
fi

plutil -lint "$CFG"
sync
