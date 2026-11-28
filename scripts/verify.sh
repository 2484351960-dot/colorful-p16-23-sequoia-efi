#!/bin/bash
# COLORFUL P16 23 黑苹果体检脚本（只读，不改任何配置）
# 用法: bash verify.sh
# 参考: https://github.com/findbaicha/victus16-2023-r0445tx-1401-macos15-sequoia-efi

pass=0; fail=0; warn=0
ok(){ printf '  \033[32m✅ %s\033[0m\n' "$1"; pass=$((pass+1)); }
no(){ printf '  \033[31m❌ %s\033[0m\n' "$1"; fail=$((fail+1)); }
wrn(){ printf '  \033[33m⚠️  %s\033[0m\n' "$1"; warn=$((warn+1)); }
hdr(){ printf '\n\033[1m== %s ==\033[0m\n' "$1"; }

hdr "系统"
sw_vers
echo "  SMBIOS: $(sysctl -n hw.model)  CPU: $(sysctl -n machdep.cpu.brand_string)"
echo "  内存: $(( $(sysctl -n hw.memsize) / 1024 / 1024 / 1024 )) GB"

hdr "显卡 (NullMoth / Metal)"
GPU=$(system_profiler SPDisplaysDataType 2>/dev/null)
echo "$GPU" | grep -q "NVIDIA" && ok "检测到 NVIDIA 显卡" || no "未检测到 NVIDIA 显卡"
echo "$GPU" | grep -qi "Metal 3" && ok "Metal 3 已启用" || wrn "Metal 未达 3"
VRAM=$(echo "$GPU" | grep -m1 "VRAM" | sed 's/.*: //')
echo "  显存: ${VRAM:-未知}"
[ -n "$VRAM" ] && ! echo "$VRAM" | grep -qiE "^(8|4|6|12) MB" && ok "显存已扩到 ${VRAM}" || wrn "显存可能仍是核显/未加速"
for k in NVRM NVRMFB NVAccel NVRMAGDC; do
  if kmutil showloaded --list-only 2>/dev/null | grep -q "com.nullmoth.$k"; then ok "$k 已加载"; else no "$k 未加载"; fi
done

hdr "Wi-Fi (ForbiddenItlwm / 原生 IO80211)"
if kmutil showloaded --list-only 2>/dev/null | grep -qi "ForbiddenItlwm"; then
  ok "ForbiddenItlwm 已加载"
else
  no "ForbiddenItlwm 未加载（若仍是 com.zxystd.itlwm 请检查 config）"
fi
if ioreg -l 2>/dev/null | grep -q "ItlwmAWDLInterfaceBuild"; then
  ok "AWDL 接口构建: $(ioreg -l 2>/dev/null | grep -m1 'ItlwmAWDLInterfaceBuild' | sed 's/.*= //;s/"//g')"
else
  wrn "未找到 ItlwmAWDLInterfaceBuild（AirDrop 会不可用）"
fi
if ifconfig awdl0 2>/dev/null | grep -q "RUNNING"; then ok "awdl0 已激活 (AirDrop); ether $(ifconfig awdl0 | awk '/ether/{print $2}')"; else wrn "awdl0 未激活"; fi
if networksetup -listallhardwareports 2>/dev/null | grep -q "Wi-Fi"; then ok "系统原生 Wi-Fi 端口存在"; else no "无原生 Wi-Fi 端口（说明不是 ForbiddenItlwm）"; fi
WIFI=$(networksetup -listallhardwareports 2>/dev/null | grep -A2 "Wi-Fi" | grep "Device:" | awk '{print $2}')
[ -n "$WIFI" ] && echo "  Wi-Fi 设备: $WIFI  状态: $(ifconfig "$WIFI" 2>/dev/null | grep 'status:' | awk '{print $2}')"

hdr "蓝牙"
BT=$(system_profiler SPBluetoothDataType 2>/dev/null)
echo "$BT" | grep -q "State: On" && ok "蓝牙已开启" || no "蓝牙未开启 (State: Off)"
echo "$BT" | grep -q "BCM_4350C2" && no "仍是 BCM_4350C2 假状态（bluetoothExternalDongleFailed 或固件版本问题）" || ok "蓝牙芯片识别正常"
echo "$BT" | grep -q "Address: NULL" && no "蓝牙地址为 NULL" || ok "蓝牙地址正常"
echo "$BT" | grep -q "Firmware Version: v0 c0" && no "蓝牙固件未加载 (v0 c0)" || ok "蓝牙固件已加载"
if kmutil showloaded --list-only 2>/dev/null | grep -q IntelBluetoothFirmware; then
  BV=$(kmutil showloaded --list-only 2>/dev/null | grep -o "IntelBluetoothFirmware ([0-9.]*)" | grep -o "[0-9.]*")
  [ "$(printf '%s\n' 2.5.2 "$BV" | sort -V | head -1)" = "2.5.2" ] && ok "IntelBluetoothFirmware $BV (≥2.5.2)" || wrn "IntelBluetoothFirmware $BV，建议 ≥2.5.2"
fi
DONGLE=$(ioreg -l -w0 2>/dev/null | grep -c "bluetoothExternalDongleFailed")
echo "  (NVRAM) bluetoothExternalDongleFailed = $(nvram bluetoothExternalDongleFailed 2>/dev/null | awk '{print $2}')"

hdr "音频 (AppleALC / ALC256)"
SP=$(system_profiler SPAudioDataType 2>/dev/null)
echo "$SP" | grep -q "Built-in Output" && ok "内置输出存在" || no "内置输出缺失"
echo "  默认输出: $(echo "$SP" | grep -m1 'Default Output Device' | sed 's/.*: //')"
LAYOUT=$(ioreg -l -w0 2>/dev/null | grep -m1 '"alc-layout-id"' | sed 's/.*<//;s/>.*//' | sed 's/^\(..\)\(..\)\(..\)\(..\)$/\4\3\2\1/' | xargs -I{} printf "%d" 0x{})
echo "  AppleALC alc-layout-id: ${LAYOUT:-未知}  （本 EFI 使用 11）"
kmutil showloaded --list-only 2>/dev/null | grep -q AppleALC && ok "AppleALC 已加载" || no "AppleALC 未加载"

hdr "触控板 (VoodooI2C)"
if ioreg -l 2>/dev/null | grep -q "VoodooI2CHIDDevice"; then ok "VoodooI2CHIDDevice 已挂载"; else no "VoodooI2CHIDDevice 未挂载（检查 DSDT XCRS / SSDT-TPD0CRS）"; fi
if ioreg -l 2>/dev/null | grep -q "VoodooI2CPrecisionTouchpadHIDEventDriver"; then ok "精确触控板驱动已加载"; else wrn "精确触控板驱动未加载"; fi
I2C0IRQ=$(ioreg -n I2C0 -r 2>/dev/null | grep -m1 "IOInterruptSpecifiers")
echo "  I2C0 中断: ${I2C0IRQ:-无}"

hdr "电池 / 电源"
pmset -g batt 2>/dev/null | tail -1
BAT=$(pmset -g batt 2>/dev/null | grep -c "InternalBattery")
[ "$BAT" -gt 0 ] && ok "电池识别正常" || no "电池未识别"
DS=$(pmset -g 2>/dev/null | awk '/SleepDisabled/{print $2}')
[ "$DS" = "1" ] && ok "睡眠已禁用 (SleepDisabled=1)" || wrn "未禁用睡眠，建议: sudo pmset -a disablesleep 1"

hdr "USB / 其他"
system_profiler SPUSBDataType 2>/dev/null | grep -q "XHC\|USB 3" && ok "USB 控制器正常" || wrn "USB 信息异常"
nvram -p 2>/dev/null | grep -q "csr-active-config" && echo "  SIP(csr-active-config): $(nvram csr-active-config | awk '{print $2}')  （本 EFI: 0x0A43）"
echo "  boot-args: $(nvram boot-args 2>/dev/null | cut -f2-)"
found=$(ls -d /Volumes/*/EFI/OC/OpenCore.efi 2>/dev/null | head -1)
echo "  OpenCore: ${found:-未找到已挂载的 EFI 分区}"

printf '\n\033[1m结果: %d 通过, %d 警告, %d 失败\033[0m\n' "$pass" "$warn" "$fail"
[ "$fail" -eq 0 ] && printf '\033[32m体检通过 🎉\033[0m\n' || printf '\033[33m有 %d 项需要处理\033[0m\n' "$fail"
