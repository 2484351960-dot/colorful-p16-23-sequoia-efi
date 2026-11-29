# 排查手册

按**现象**查。每条给出：原因 → 解决。

## 症状索引

**开不了机 / 引导相关**

- 开不了机 / 卡在苹果 logo
- 选盘启动时报 `Halting on critical error`
- 选盘启动时报 `is missing for injected kext`
- 菜单里没有 OpenCore / 看不到某块硬盘

**网络与无线**

- Wi-Fi 能扫到网络，但一个都连不上 ⭐
- iPhone 个人热点连不上
- AirDrop 传完一个设备，另一个要等一会儿
- 蓝牙显示 `BCM_4350C2` / `v0 c0` / `Address: NULL`，状态 Off

**音频**

- AirPods 播几秒就断 / 音乐视频持续卡顿 ⭐
- 内置喇叭没声音（耳机正常）

**系统与硬件**

- 「关于本机」打开了却一片空白 ⭐
- 电源一直显示「使用电池」，但明明插着电
- 睡眠后唤不醒（键鼠无反应，像断电）
- 系统卡顿
- 触控板完全不能用

**文件与 U 盘**

- 复制到 U 盘后文件损坏（大小对、内容错）
- `rsync -a` 显示完成，但文件其实没同步

**其他**

- 系统设置里那几个 `bash` 能关吗？
- 重启后自动打开一堆窗口
- 通用排查命令

> ⭐ = 2026-11-29 新增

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

> 如果蓝牙**能连上、地址也正常**，但 **AirPods 没声音或播几秒就断**，那是另一个问题，见「AirPods 播几秒就断 / 音乐视频持续卡顿」。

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

**原因**：驱动只维持**一条 Block Ack（块确认）会话**。第一个设备占着，第二个设备只能干等它空闲。

**解决**：升级 `ForbiddenItlwm` 到 0.7.0+，并在 `boot-args` 加：

```
-itlawdlpeerhandoff
```

**⚠️ 不要用 `-itlawdlmultipeer`**：它给每个设备分配独立会话，理论上更彻底，但上游有**未修复**的 BUG（[#103](https://github.com/retropineaple/ForbiddenItlwm/issues/103)）——第二个设备的 Block Ack 有时永远不启动。官方明确建议用 `peerhandoff` 代替它，两者**不要同时加**。

**验证是否生效**：

```bash
ioreg -l -w0 | grep ITLAWDLPeerChannels
# "nearby now: 149 1"   ← 加参数前，只看到 1 个对端
# "nearby now: 149 2"   ← 加参数后，同时看到 iPhone 和 iPad
```

**残余限制**：两个设备**同时**传输时，后一个仍会慢一些（单会话架构的固有限制，上游 [#81](https://github.com/retropineaple/ForbiddenItlwm/issues/81) / [#45](https://github.com/retropineaple/ForbiddenItlwm/issues/45) 仍在追踪）。但「干等一段时间」的体验问题已消除。

**⚠️ 千万不要加 `itlawdlsched=1`**：它会让 Wi-Fi 完全连不上，见下一条。

**版本权衡**（血泪教训）：

| 版本 | AirDrop 多设备 | Instant Hotspot |
|---|---|---|
| 0.5.1 | ❌ 单站点 | ✅ 可用 |
| 0.6.0 | ❌ 未修 | ❌ 坏 |
| 0.7.0-alpha.4 | ⚠️ 用 `peerhandoff` 后「排队干等」消失，同时传输仍略慢 | ❌ 不支持（用「其他...」绕过） |

**0.6.0 是死路**：多设备没修，热点还坏了。

---

## Wi-Fi 能扫到网络，但一个都连不上

**现象**：Wi-Fi 菜单里能看到一堆网络（说明射频和驱动正常），但连不上——连 iPhone 热点用「其他...」手动加入也失败。`ifconfig en0` 显示 `status: inactive`。

**原因**：`boot-args` 里加了 **`itlawdlsched=1`**（AirDrop 调度器）。它让驱动跟随 macOS 的 AirDrop 信道计划，会操控信道，把**正常关联**也带偏了。

**快速确认射频正常**（能扫到 = 故障在关联环节，不是硬件）：

```bash
system_profiler SPAirPortDataType | sed -n '/Other Local Wi-Fi Networks/,$p' | grep -c "Security"
# 输出 > 0 说明射频工作正常
```

**解决**：从 `boot-args` 移除这 4 个实验性参数，重启：

```
itlawdlsched=1   -itlawdlmultipeer   -itlwmwpa3   -btleadvnodupfilter
```

移除后热点立即恢复（`WPA2_PSK` / `status: active`）。

> **教训**：上游 release notes 里的「推荐参数集」是作者在**自己的网卡和系统版本**上验证的，照抄到不同硬件未必成立。实验性参数应当**一个一个加**，出问题才容易定位。
>
> `-itlwmwpa3` 不是必需的（本机热点是 WPA2）。只有要加入 **WPA3** 网络时才需要它。

---

## AirPods 播几秒就断 / 音乐视频持续卡顿

**现象**：AirPods 在蓝牙里显示已连接（甚至能读到左右耳电池），但音乐/视频**播几秒就暂停**、一直卡顿；系统提示音偶尔能完整播完，给人一种「有时能响」的错觉。

**第一步：定性（区分两种原因）**

**关掉 Wi-Fi 再试一次**：

```bash
sudo networksetup -setairportpower en0 off
# 播放音乐测试，然后开回来
sudo networksetup -setairportpower en0 on
```

| 结果 | 结论 | 去哪 |
|---|---|---|
| Wi-Fi 关了就不卡 | 射频共存问题（Wi-Fi 与蓝牙抢天线） | 见「AirDrop 传完一个设备…」一节，考虑 `-itlawdlpeerhandoff` |
| **Wi-Fi 关了照样卡** | **蓝牙栈问题** | **继续往下看** |

**原因**（第二种情况）：Intel 蓝牙控制器与 AirPods 建立 **A2DP** 连接时存在**蓝牙时钟检查**问题，需要 `BlueToolFixup` 里的对应补丁。但——

| | 支持的参数 | 二进制大小 |
|---|---|---|
| 官方版 `BlueToolFixup` 2.7.3 | `-btlfxallowanyaddr` `-btlfxbeta` `-btlfxboardid` `-btlfxdbg` `-btlfxnvramcheck` `-btlfxoff` | 41336 字节 |
| **Fork 版 2.7.3** | 上面全部 **+ `-btlfxa2dpcheck`** | **42464 字节** |

**官方版根本没有这段补丁代码，所以光加启动参数无效，必须换 kext。**

本机对应的是上游 [issue #100](https://github.com/retropineaple/ForbiddenItlwm/issues/100)（*AirPods Pro 2 (USB-C) audio stuttering on Intel AX211*，**目前仍未修复**），处方来自同作者的 [issue #52](https://github.com/retropineaple/ForbiddenItlwm/issues/52)。

**解决**：

1. 从 [hexxyan/BlueToolFixup-FixA2DP](https://github.com/hexxyan/BlueToolFixup-FixA2DP) 的 Release 下载 `BrcmPatchRAM-2.7.3-RELEASE.zip`
2. 取其中的 `BlueToolFixup.kext`，替换 `EFI/OC/Kexts/BlueToolFixup.kext`
3. `boot-args` 末尾加 `-btlfxa2dpcheck`
4. 重启

**验证是否装对**：

```bash
# 应输出 42464（官方版是 41336）
stat -f%z /Volumes/MAC-EFI/EFI/OC/Kexts/BlueToolFixup.kext/Contents/MacOS/BlueToolFixup

# 应输出 ≥1
strings -a /Volumes/MAC-EFI/EFI/OC/Kexts/BlueToolFixup.kext/Contents/MacOS/BlueToolFixup | grep -c btlfxa2dpcheck

# 确认参数已生效
nvram boot-args | grep -o btlfxa2dpcheck

# 听感测试：连续 20 次提示音应无中断
for i in $(seq 20); do afplay /System/Library/Sounds/Tink.aiff; done
```

> - Fork 版与官方版的 bundle ID / 版本号**完全相同**（`as.acidanthera.BlueToolFixup` 2.7.3），可直接替换，**不需要改 `config.plist` 的条目**。
> - 它与 `BTLEAdvFixup` **不冲突**（上游作者确认）。
> - `IntelBTPatcher` 仍应保持禁用，**不要**为了恢复这个补丁而重新启用它。
> - 换回官方版会让 AirPods 重新变成「播几秒就断」。

---

## 「关于本机」打开了却一片空白

**现象**：点  → 关于本机，窗口能打开，但里面什么都不显示。

**原因**：`RestrictEvents.kext` 按**编译时的偏移量**去 patch `AppleSystemInfo` 的内存页。如果它的构建版本比系统旧（本机是 1.1.7，编译于 2025-07-13；系统是 macOS 15.8.3），函数位置已变 → 改坏了该页的代码签名哈希 → 系统读这一页时校验失败 → 渲染进程崩溃 → 窗口空白。

**确认崩溃**：

```bash
ls -t ~/Library/Logs/DiagnosticReports/AboutExtension-*.ips | head -3
```

崩溃报告的异常是 `EXC_BAD_ACCESS (SIGBUS)` + `"FS pagein error: 94 Bad message"`，调用栈落在 `AppleSystemInfo`。**关键看 `vmRegionInfo` 字段**，它直接指出是哪个文件分页失败：

```
--->  __TEXT  ...  SM=COW
      /System/Library/PrivateFrameworks/AppleSystemInfo.framework/Versions/A/AppleSystemInfo
```

**解决**：禁用 `RestrictEvents.kext`，并清掉 NVRAM 残留：

```bash
sudo nvram -d revpatch
sudo nvram -d revcpuname
sudo nvram -d revcpu
```

**副作用**：「关于本机」里的处理器名称会显示成 `十六核 Intel Xeon W` 之类的错误值（原本由 `revpatch=cpuname` 修正）。这是**纯显示问题**，不影响性能。

> **排查要点**：
> - 崩溃报告里的 `vmRegionInfo` 是定位「哪个文件分页失败」的关键，容易漏看。
> - 如果**所有崩溃都聚集在同一个框架**，几乎一定指向一个专门 patch 该框架的 kext。
> - `RestrictEvents` 的版本号可能是官方从未发布过的构建（本机 1.1.7，而上游 release 只到 1.1.6），这类版本与系统错配的风险更高。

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

# AirPods 音频链路（必须看到 A2DP 才算连上音频）
system_profiler SPBluetoothDataType | grep -A16 "<AirPods的MAC>" | grep Services
#   Services: 0x980019 < HFP AVRCP A2DP AACP GATT ACL >   ← 正常
#   Services: 0x400000 < BLE >                            ← 只有 BLE，音频没通

# BlueToolFixup 是否含 A2DP 补丁（应 42464 / ≥ 1）
stat -f%z EFI/OC/Kexts/BlueToolFixup.kext/Contents/MacOS/BlueToolFixup
strings -a EFI/OC/Kexts/BlueToolFixup.kext/Contents/MacOS/BlueToolFixup | grep -c btlfxa2dpcheck

# 关键启动参数是否生效
nvram boot-args | tr ' ' '\n' | grep -E "btlfxa2dpcheck|peerhandoff"

# ⚠️ 这两个不该出现（前者坏 Wi-Fi，后者有 BUG）
nvram boot-args | tr ' ' '\n' | grep -E "itlawdlsched|multipeer"

# AirDrop 对端数量（加 peerhandoff 后应能看到多个）
ioreg -l -w0 | grep ITLAWDLPeerChannels

# 「关于本机」是否在崩溃（有近期 .ips = RestrictEvents 没禁用）
ls -t ~/Library/Logs/DiagnosticReports/AboutExtension-*.ips 2>/dev/null | head -3

# Wi-Fi 连接类型（WPA2_PSK = 普通关联）
ipconfig getsummary en0 | grep -iE "SSID|Security"

# 电源
pmset -g batt; ioreg -rn AppleSmartBattery | grep ExternalConnected

# 显卡
system_profiler SPDisplaysDataType | grep -E "Chipset|VRAM|Metal"

# OpenCore 日志（若 Debug.Target 包含写文件位）
ls -t /Volumes/<EFI分区>/opencore-*.txt | head -1
```
