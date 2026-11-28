#!/bin/bash
# 校验 EFI 副本是否与源逐字节一致；不一致则自动「删除 + 重写」修复。
#
# 为什么需要：macOS 15 的 FAT32 驱动（fskit）在往 U 盘写入时可能静默丢数据，
# 产生「文件大小相同、内容不同」的坏文件。普通 cp/rsync 不会报错，
# 必须逐个哈希比对才能发现。
#
# 用法:
#   bash check-usb.sh <源EFI目录> <目标EFI目录>            # 只检查
#   bash check-usb.sh <源EFI目录> <目标EFI目录> --fix      # 检查并修复
#
# 例:
#   bash check-usb.sh /Volumes/MAC-EFI/EFI /Volumes/EFI
#
# 注意：修复必须「先删除再复制」。fskit 下直接 `cp` 覆盖会失败。

set -uo pipefail

SRC="${1:-/Volumes/MAC-EFI/EFI}"
DST="${2:-/Volumes/EFI}"
FIX=0
[ "${3:-}" = "--fix" ] && FIX=1

[ -d "$SRC" ] || { echo "❌ 源目录不存在: $SRC"; echo "用法: bash check-usb.sh <源EFI> <目标EFI> [--fix]"; exit 1; }
[ -d "$DST" ] || { echo "❌ 目标目录不存在（U 盘没插？）: $DST"; exit 1; }

echo "源  : $SRC"
echo "目标: $DST"
[ "$FIX" = "1" ] && echo "模式: 检查并修复" || echo "模式: 只检查"
echo

bad=0; n=0
cd "$SRC" || exit 1

for f in $(find . -type f); do
    n=$((n+1))
    a=$(shasum -a 256 "./$f" | cut -d' ' -f1)
    b=$(shasum -a 256 "$DST/$f" 2>/dev/null | cut -d' ' -f1)
    if [ "$a" != "$b" ]; then
        bad=$((bad+1))
        echo "  ❌ 不一致: $f"
        if [ "$FIX" = "1" ]; then
            rm -f "$DST/$f"
            cp "./$f" "$DST/$f"
            echo "     → 已重写"
        fi
    fi
done

echo
echo "共比对 $n 个文件，不一致 $bad 个"

if [ "$bad" -gt 0 ]; then
    if [ "$FIX" = "0" ]; then
        echo "→ 加 --fix 参数可自动修复"
    else
        echo "→ 已修复，请再跑一次确认全部通过"
    fi
    exit 1
fi

echo "✅ 完全一致"
