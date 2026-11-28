# 排查手册

按**现象**查。每条给出：原因 → 解决。

---

## 开不了机 / 卡在苹果 logo

**原因**：EFI 拷贝不完整（最常见），或配置引用的文件缺失。

**解决**：

1. 插救援 U 盘，`F9` 选 U 盘启动
2. 检查 EFI 是否完整 —— 用 `scripts/check-usb.sh` 逐字节比对
3. 用 Windows 资源管理器复制的 EFI 经常不完整，请在 macOS 下用：

   ```bash
   rsync -a --checksum --delete <源>/EFI/ <目标>/EFI/
   ```

---

## 选盘启动时报 `Halting on critical error`

```
OCM: Failed to start image - Already started
OC: Failed to start OpenCore image - Already started
```

**原因**：`Misc/Boot/LauncherOption = Full` 把 OpenCore 写进了固件启动项，但它记录的是**当时启动的设备**。从 U 盘启动就记成 U 盘，拔掉后失效；插回去又同时存在两条指向 OC 的路径，于是报冲突。

**解决**：把 `LauncherOption` 改回 `Disabled`，并进 BIOS 恢复默认启动项（或 `F10` → Restore Defaults）。

---

## 选盘启动时报 `is missing for injected kext`

```
OC: Image Kexts/UTBDefault.kext/Contents/MacOS/UTBDefault is missing for injected kext
```

**原因**：给纯 plist 的 kext 填了 `ExecutablePath`。`UTBDefault.kext` 只有 `Contents/Info.plist`，没有二进制。

**解决**：把该条目的 `Kernel/Add/ExecutablePath` 改成**空字符串**。

---

## 菜单里没有 OpenCore / 看不到某块硬盘

**原因**：固件启动项丢失或不一致。

**解决**：开机 `F9` 手动选设备。若菜单里有 `Boot From EFI File`，可以手动浏览到 `<分区>\EFI\BOOT\BOOTX64.EFI` 启动。

---

## 电源一直显示「使用电池」，但明明插着电

**现象**：菜单栏电池图标显示「未充电」，`pmset -g batt` 显示 `Now drawing from 'Battery Power'`，`ExternalConnected = No`。

**原因**：本机 ACPI 里 `ACAD._PSR` **依赖 HP 的 WMI 握手对象**（`WMI_.HKDR`），macOS 下握手不成立，永远返回 0。

**验证**：

```bash
ioreg -rn AppleSmartBattery | grep -E "ExternalConnected|IsCharging"
```

**解决**：打 `_PSR` 补丁，把它改成恒返回「插电」。**不要套用本仓库的字节**，要先导出自己的 DSDT：

```bash
sudo bash scripts/dump-acpi.sh     # 开启 SysReport
# 重启一次
# 导出位置: <EFI分区>/SysReport/ACPI/DSDT.aml
sudo bash scripts/dump-acpi.sh --off
```

然后在 DSDT 里搜索 `_PSR` 定位方法，按**你自己的字节**生成长度严格相等的替换（`Return(One)` + `Noop` 填充）。

**副作用**：真拔电源时系统不会预警。

---

## 蓝牙显示 `BCM_4350C2` / `v0 c0` / `Address: NULL`，状态 Off

**原因**（按可能性排序）：

1. `IntelBluetoothFirmware` 版本过低（2.5.0 在 Sequoia 上下发固件会失败）
2. NVRAM 里有 `bluetoothExternalDongleFailed = 01` 的**粘滞标志**，系统会永远跳过初始化
3. `IntelBTPatcher` 与 `BTLEAdvFixup` 冲突

**解决**：

1. `IntelBluetoothFirmware` 升到 2.5.2+
2. 在 `NVRAM/Delete` 里加入 `bluetoothExternalDongleFailed`，同时在 `NVRAM/Add` 里写 `0x00`
3. 只保留 `BTLEAdvFixup`，禁用 `IntelBTPatcher`

**补充**：先试一次**完全关机再开机**（不是重启）——CNVi 蓝牙固件失败时，冷启动往往能恢复。

---

## iPhone 个人热点连不上

**关键**：**不要点 Wi-Fi 菜单里「个人热点」那一栏。**

**原因**：同 iCloud 账户下 iPhone 热点走 **Instant Hotspot** 通道（iCloud 信任 + AWDL + 蓝牙 LE），本驱动**未实现**该通道；macOS 又会把同一 SSID 去重，所以它不会出现在「其他网络」里。其他品牌手机没有 Apple 蓝牙信标，不走这条路，所以正常。

**解决**：用「其他...」手动加入，走普通 Wi-Fi 关联：

1. iPhone 打开「设置 → 个人热点」，**保持页面开着**（iOS 此时才广播 SSID）
2. Mac：Wi-Fi 菜单 → **「其他...」**
3. 名称填 iPhone 名称（注意空格），安全性选 **WPA2/WPA3 个人级**，输入密码

**成功后**：连接类型显示 `WPA2_PSK`，且 AirDrop 仍可用。

**如果失败**：iPhone 打开「最大兼容性」（强制 2.4 GHz + WPA2）。

> 钥匙串里那条热点密码删不掉是正常的：它由 `wifid` 从 iCloud 账户自动重建。

---

## AirDrop 传完一个设备，另一个要等一会儿

**原因**：驱动版本过老的「单站点」限制——一个设备占用唯一接收会话时，其他设备被拒绝。

**解决**：升级 `ForbiddenItlwm` 到 0.7.0+ 并加 `-itlawdlmultipeer`：

```
-itlawdlmultipeer  itlawdlsched=1
```

**注意版本权衡**（血泪教训）：

| 版本 | AirDrop 多设备 | Instant Hotspot |
|---|---|---|
| 0.5.1 | ❌ 单站点 | ✅ 可用 |
| 0.6.0 | ❌ 未修 | ❌ 坏 |
| 0.7.0-alpha.4 | ✅ 可用 | ❌ 不支持（用「其他...」绕过） |

**0.6.0 是死路**：多设备没修，热点还坏了。

---

## 内置喇叭没声音（耳机正常）

**原因**：`layout-id` 与机器的喇叭 pin 路径不匹配。**同 codec 不代表同路径。**

**解决**：逐个试 layout：

```bash
sudo bash scripts/set-layout.sh 11
# 重启后仍无声 → 12 → 13
```

**确认当前值**：

```bash
ioreg -l -w0 | grep '"alc-layout-id"'
```

---

## 睡眠后唤不醒（键鼠无反应，像断电）

**原因**：固件级恢复失败，本驱动/机型无解。

**解决**：禁用睡眠：

```bash
sudo pmset -a disablesleep 1
```

**注意**：`disablesleep` **不跨重启保留**，而且开机早期 `powerd` 会覆盖它。用仓库里的守护脚本：

```bash
sudo cp scripts/dsh-nosleep.sh /usr/local/bin/ && sudo chmod 755 /usr/local/bin/dsh-nosleep.sh
sudo cp scripts/local.disablesleep.plist /Library/LaunchDaemons/
sudo chown root:wheel /Library/LaunchDaemons/local.disablesleep.plist
sudo launchctl bootstrap system /Library/LaunchDaemons/local.disablesleep.plist
```

**验证**：

```bash
pmset -g | grep SleepDisabled      # 应为 1
cat /var/log/dsh-nosleep.log 2>/dev/null   # 没有输出 = 正常
```

**副作用**：合盖也不会睡，机器会持续运行发热。

---

## 系统卡顿

**先测量，别猜。** 三个独立原因，解法不同：

### ① 网页渲染卡（最常见）

网页光栅化走 CPU（WebKit 的 GPU 进程跑在 `CA::CG` / `CA::OGL::SWContext`），一个持续重绘的页面固定吃 1.5~2 个核。

**排查**：

```bash
top -l 2 -o cpu -n 8 -stats pid,command,cpu
```

**注意**：
- **换浏览器无效**（Chromium 一样）
- **不是刷新率问题**（165 Hz 与 60 Hz 的 WindowServer 占用差不到 4%）
- `H.264` 无硬解（`HEVC` 有），网页视频走软解

**缓解**：窗口别全屏、避开重动画页面。

### ② 短任务迟滞（点击、滚动「黏」一下）

低频爬频延迟。用 `CPUFriend` + `CPUFriendDataProvider` 抬高空闲频率，实测短任务 **0.252s → 0.061s**。

**代价**：风扇转速上升、功耗增加。

### ③ 触控板输入迟滞

I2C 时序过慢。加 `SSDT-I2CTM.aml` 把 178 kHz 提到 400 kHz，每次读 64 字节报告 **3.2 ms → 1.4 ms**。

---

## 触控板完全不能用

**检查链路**：

```bash
ioreg -l | grep -E "VoodooI2CHIDDevice|VoodooI2CPrecisionTouchpadHIDEventDriver"
ioreg -n I2C0 -r | grep IOInterruptSpecifiers
```

**常见原因**：I2C0 没有中断（`IOInterruptSpecifiers` 为空），控制器驱动启动失败。

**排查方向**：DSDT 里 `TPD0._CRS` 是否声明了中断、是否与 I2C0 的 `_PRT` 冲突。
本机 I2C0 中断正常（`<1b00000007000000>`），因此**没有**采用改名方案。

---

## 复制到 U 盘后文件损坏（大小对、内容错）

**原因**：macOS 15 的 FAT32 驱动换成用户态 `fskit`，写入时会静默丢数据。`mount` 输出里能看到：

```
/dev/disk2s1 on /Volumes/U盘 (msdos, ..., fskit)
```

**特征**：文件**大小完全相同**，但哈希不同；40 MB 随机数据读写测试正常，不是坏块。

**解决**：

```bash
bash scripts/check-usb.sh /Volumes/源EFI /Volumes/目标EFI --fix
```

修复必须**先删除再复制**——直接 `cp` 覆盖无效。

**预防**：拔 U 盘前先在 Finder 里推出，或 `diskutil eject disk2`。

---

## `rsync -a` 显示完成，但文件其实没同步

**原因**：`rsync -a` 的判据是**大小 + 修改时间**。本仓库的 `OpenCore.efi` 在多个副本里大小（872448）和时间戳完全相同，会被判定「没变」而跳过。

**解决**：跨盘复制 EFI 一律加 `--checksum`：

```bash
rsync -a --checksum --delete <源>/EFI/ <目标>/EFI/
```

---

## 系统设置里那几个 `bash` 能关吗？

**不能。** 「设置 → 通用 → 登录项 → 允许在后台」里名为 `bash`、标注「项目来自身份不明的开发者」的条目，实际是 NullMoth 显卡驱动的脚本：

| 界面显示 | 实际文件 |
|---|---|
| `bash` | `/Library/NullMoth/bootguard.sh` |
| `bash` | `/Library/NullMoth/backlight.sh` |
| `bash` | `/Library/NullMoth/nullmoth-recover.sh` |

关掉的后果：显卡驱动加载失败 → 显存退回 8 MB → 系统极度卡顿甚至进不了桌面。
点条目右侧的 ⓘ 图标可看到真实路径。

---

## 重启后自动打开一堆窗口

**原因**：macOS 的窗口恢复机制（Windows 没这个行为）。

**解决**：

```bash
sudo defaults write /Library/Preferences/com.apple.loginwindow TALLogoutSavesState -bool false
```

或重启时在对话框里取消勾选「重新打开窗口」。

---

## 通用排查命令

```bash
# 体检
bash scripts/verify.sh

# EFI 完整性
bash scripts/check-usb.sh <源> <目标>

# 蓝牙
system_profiler SPBluetoothDataType | head -12

# Wi-Fi 连接类型（WPA2_PSK = 普通关联）
ipconfig getsummary en0 | grep -iE "SSID|Security"

# 电源
pmset -g batt; ioreg -rn AppleSmartBattery | grep ExternalConnected

# 显卡
system_profiler SPDisplaysDataType | grep -E "Chipset|VRAM|Metal"

# OpenCore 日志（若 Debug.Target 包含写文件位）
ls -t /Volumes/<EFI分区>/opencore-*.txt | head -1
```
