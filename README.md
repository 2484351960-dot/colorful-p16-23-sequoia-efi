# COLORFUL P16 23 · macOS Sequoia 黑苹果 EFI

> 适用于 **七彩虹 COLORFUL P16 23（16 英寸游戏本，2023 款，京东销售型号 MU5104）** 的 OpenCore EFI。
> 实测环境：**macOS 15.8.3 (24H241) · OpenCore 1.0.9**
>
> 已可用：原生 Wi-Fi、**AirPods 音频**、AirDrop、蓝牙、内置喇叭、电池与电源识别、CPU 响应优化、触控板。
>
> 本文档同时是**改动记录**：每个改动解决什么问题、依据是什么、哪些方案试过但失败，都写在下面。
>
> 📄 **Word 版**：[docs/COLORFUL-P16-23-黑苹果优化实录.docx](docs/COLORFUL-P16-23-黑苹果优化实录.docx)（适合离线阅读 / 打印）

---

## ⚠️ 使用前必读

### 1. 必须重新生成 SMBIOS

本 EFI 已清空个人标识，**下载后必须填自己的值**，否则 iServices（iMessage / FaceTime / iCloud）不可用，多人共用同一套序列号还会被 Apple 封禁。

| 字段 | 本仓库的值 | 你要做的 |
|---|---|---|
| `SystemSerialNumber` | `SERIAL-HERE` | 用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 生成 |
| `MLB` | `MLB-HERE` | 同上 |
| `SystemUUID` | `00000000-0000-0000-0000-000000000000` | 同上 |
| `ROM` | `00 00 00 00 00 00` | 填自己网卡的 MAC（6 字节） |

`SystemProductName` 保持 `MacBookPro16,2`（机型标识，不含个人信息）。

### 2. 显卡驱动不在 EFI 内

RTX 4060 需要 **NullMoth** 社区驱动，单独安装，不在本仓库里。装好后 `/Library/Extensions/` 下应有：

```
NVRM.kext  NVRMFB.kext  NVAccel.kext  NVRMAGDC.kext
```

不装的话只有核显，显存 8 MB，系统会非常卡。

**显卡驱动导致开不了机时**：OpenCore 启动菜单里有两个救援入口（来自 EFI 自带的 `NullMothSafe.efi`）：

| 菜单项 | 作用 |
|---|---|
| `1401: Remove NVIDIA driver` | 卸载 NullMoth 驱动，回到核显 |
| `1401: Start once without NVIDIA driver` | 只这一次不加载驱动，便于排查 |

如果连菜单都进不去，可以插救援 U 盘启动，然后执行 `/Library/NullMoth/uninstall.sh` 卸载。

### 3. 睡眠必须手动禁用

这台机器**睡着之后唤不醒**，只能长按电源硬关机。本 EFI 附带一个 LaunchDaemon 自动维护：

```bash
sudo pmset -a disablesleep 1
```

注意 `disablesleep` 不跨重启保留，且开机早期会被 `powerd` 覆盖，所以 `scripts/` 里提供了一个带重试的守护脚本（见 §八）。

### 4. iPhone 个人热点要手动加入

**不要点 Wi-Fi 菜单里的「个人热点」那一栏**，那条通道（Instant Hotspot）在本驱动上不支持。正确做法：

**Wi-Fi 菜单 → 「其他...」 → 手动输入 iPhone 的名称 + 密码**（详见 §四-3）。

### 5. 不要把 `BlueToolFixup` 换成官方版

本 EFI 里用的是 **[hexxyan/BlueToolFixup-FixA2DP](https://github.com/hexxyan/BlueToolFixup-FixA2DP) 的 Fork 版**（二进制 **42464 字节**）。

它的 bundle ID 与版本号和官方版**完全相同**（`as.acidanthera.BlueToolFixup` 2.7.3），肉眼分辨不出来——但**官方版没有 A2DP 补丁**，一旦换上去，**AirPods 就会变成「播几秒就断、持续卡顿」**。

判断是否装对：

```bash
stat -f%z EFI/OC/Kexts/BlueToolFixup.kext/Contents/MacOS/BlueToolFixup
# 42464 = Fork 版（正确）    41336 = 官方版（AirPods 会卡顿）
```

`boot-args` 里的 `-btlfxa2dpcheck` 就是启用这个补丁的开关，两者缺一不可。详见 §七-13。

### 6. 这份 EFI 的由来

最初参考了 [findbaicha/victus16-2023-r0445tx-1401-macos15-sequoia-efi](https://github.com/findbaicha/victus16-2023-r0445tx-1401-macos15-sequoia-efi)（一台 **HP Victus 16-r0445tx** 的 EFI）。

**注意：那是另一台机器的 EFI，不是同一型号。**它能在这台七彩虹 P16 23 上跑起来，是因为两者共用同一套底层硬件平台：

| 共同点 | 说明 |
|---|---|
| Intel 平台 | Alder Lake-P Mobile（`ADL-P-M`） |
| CPU | i7-13620H |
| 独显 | RTX 4060 Laptop |
| 无线网卡 | Intel AX211（CNVi） |
| BIOS 厂商 | 都是 Insyde H2O |

但**整机不同、ACPI 表不同**（本机 DSDT 541 KB，HP 那台 655 KB），所以电源检测（`_PSR`）的实现完全不一样——直接套用它的补丁字节是打不中的。

文中标注了哪些做法沿用自它、哪些是针对本机重新排查的。

> 参考别人的 EFI 时请注意：**即使是同一机型，DSDT 也可能不同**（BIOS 版本差异）；而本仓库参考的那份 EFI 来自**另一台机器**（HP Victus 16-r0445tx）——两者硬件平台相同，但 ACPI 表不同（本机 541 KB，HP 那台 655 KB），电源检测的实现完全不一样。这一点在 §七 有详细说明。

---

## 仓库结构

```
.
├── EFI/                          OpenCore 引导（拷贝到 EFI 分区即可用）
│   ├── BOOT/BOOTx64.efi
│   └── OC/
│       ├── ACPI/                 9 张 SSDT
│       ├── Drivers/              HfsPlus / OpenRuntime / OpenCanopy / ResetNvramEntry
│       ├── Kexts/                29 个 .kext（config 里 36 条条目，32 条启用）
│       │                         ⚠️ BlueToolFixup 是含 A2DP 补丁的 Fork 版，勿换官方版
│       ├── Resources/            OpenCanopy 主题
│       ├── Tools/                NullMothSafe.efi（显卡驱动救援工具）
│       ├── OpenCore.efi
│       └── config.plist          ← 已脱敏，用前必须填自己的 SMBIOS
├── docs/
│   ├── TROUBLESHOOTING.md        排查手册（按现象索引）
│   └── COLORFUL-P16-23-黑苹果优化实录.docx   Word 版完整文档
└── scripts/
    ├── verify.sh                 体检：逐项检查驱动、网络、音频、电源
    ├── check-usb.sh              EFI 逐字节校验与修复（对付 fskit 静默丢数据）
    ├── install.sh                安装到内置 ESP（带多重校验与自动备份）
    ├── set-layout.sh             切换 AppleALC layout-id
    ├── dump-acpi.sh              导出本机 ACPI 表（做补丁前必用）
    ├── dsh-nosleep.sh            睡眠禁用守护（带重试）
    ├── local.disablesleep.plist  对应的 LaunchDaemon
    ├── displays.c                切换显示分辨率/刷新率的工具
    └── bench.c                   单核响应速度自测
```

**脚本用法速查**

```bash
bash scripts/verify.sh                              # 体检
bash scripts/check-usb.sh <源EFI> <目标EFI> [--fix]  # EFI 校验/修复
sudo bash scripts/install.sh [EFI源]                 # 装到内置 ESP
sudo bash scripts/set-layout.sh 12                   # 换音频 layout
sudo bash scripts/dump-acpi.sh                       # 导出 ACPI 表
clang -O2 -o displays scripts/displays.c && ./displays 1280 800 60   # 切显示模式
clang -O2 -o bench scripts/bench.c && ./bench        # 性能自测（数字越小越好）
```

---

## 一、机型与硬件

| 项目 | 规格 |
|---|---|
| 机型 | 七彩虹 COLORFUL P16 23（16 英寸游戏本，2023 款；京东销售型号 MU5104） |
| CPU | Intel Core i7-13620H（6P + 4E / 16 线程） |
| 独显 | NVIDIA GeForce RTX 4060 Laptop（8 GB，Device ID `0x28A0`） |
| 核显 | Intel UHD（无 macOS 驱动） |
| WiFi / 蓝牙 | Intel AX211（CNVi，WiFi `8086:51F1`，蓝牙 `8087:0033`） |
| 音频 | Realtek ALC256（`0x10EC0256`） |
| 触控板 | Synaptics SYNA3602（I2C-HID，`PNP0C50`，I2C0 地址 `0x2C`） |
| 有线网卡 | Realtek RTL8168H/8111H |
| 屏幕 | BOE NE160QDM-NY1，16 英寸 2560×1600 @165Hz |
| 内存 | 16 GB |
| 硬盘 | NVMe SSD |
| macOS | 15.8.3（24H241） |

---

## 二、工作状态

| 功能 | 状态 | 说明 |
|---|---|---|
| 显卡加速 | ✅ | RTX 4060 / 8 GB 显存 / Metal 3（NullMoth 3.0） |
| Wi-Fi | ✅ | 原生 `IO80211Family`（ForbiddenItlwm 0.7.0-alpha.4） |
| AirDrop | ✅ | 双向可用，**多设备互不排队** |
| 蓝牙 | ✅ | Intel 原生，`v12490 c12490` |
| 音频输出 | ✅ | 内置喇叭、耳机、蓝牙 |
| 音频输入 | ✅ | 内置麦克风 |
| 触控板 | ✅ | 轮询模式，I2C 已提速到 400 kHz |
| 电池 | ✅ | 含 80% 充电保护 |
| 电源识别 | ✅ | `AC Power` / `ExternalConnected = Yes` |
| CPU 响应 | ✅ | 短任务延迟 0.252s → 0.061s |
| 睡眠唤醒 | ❌ | 睡着唤不醒，需禁用睡眠 |
| 无线 Sidecar | ❌ | 本驱动不支持 |
| 通用控制 / 连续互通相机 | ❌ | 本驱动不支持 |

---

## 三、改动总览

| # | 区域 | 改动 | 依据 |
|---|---|---|---|
| 1 | 蓝牙 | `IntelBluetoothFirmware` 2.5.0 → **2.5.2** | 2.5.0 在 Sequoia 上固件下发失败 |
| 2 | 蓝牙 | NVRAM `bluetoothExternalDongleFailed` 归零 | 该粘滞标志会让系统永远跳过蓝牙初始化 |
| 3 | Wi-Fi | `itlwm` → **ForbiddenItlwm**，接入系统原生 `IO80211Family` | 换取系统 Wi-Fi 菜单与 AirDrop |
| 4 | Wi-Fi | 新增 `BTLEAdvFixup`，禁用 `IntelBTPatcher` | 两者抢同一设备 |
| 5 | Wi-Fi | `boot-args` 追加 AirDrop 相关参数 | 见 §五 |
| 6 | 音频 | `layout-id` **97 → 11** | 97 下内置喇叭无声 |
| 7 | 触控板 | 新增 `SSDT-I2CTM.aml`，I2C 178 kHz → **400 kHz** | 每次读报告 3.2 ms → 1.4 ms |
| 8 | 性能 | 启用 **`CPUFriend` + `CPUFriendDataProvider`** | 抬高空闲频率，见 §四-2 |
| 9 | 性能 | 新增 `CpuTscSync` | 多核 TSC 同步 |
| 10 | 性能 | `boot-args` 加 `-nvrmnopm` | 显卡不降频（代价：发热、耗电） |
| 11 | **电源** | **自定义 ACPI 补丁 `ACAD._PSR → Return(One)`** | 见 §四-1 |
| 12 | 稳定 | `Misc/Boot/LauncherOption` = `Disabled` | = `Full` 会导致启动项冲突（见 §七） |
| 13 | 清理 | 移除 `-v debug=0x100 keepsyms=1`、关闭 OC 文件日志 | 正式使用 |

---

## 四、三个关键修复

### 1. 电源识别：`_PSR` 补丁（本仓库最核心的改动）

**现象**：电源一直插着，但 macOS 显示「使用电池」，`ExternalConnected = No`。Windows 下正常。

**排查**：

1. 先怀疑参照仓库的做法——它的 DSDT 里 `ACAD._PSR` 直接读 EC 位：

   ```asl
   Method (_PSR, 0, NotSerialized) {
       Local0 = ^^EC0.ADPT
       Return (Local0)
   }
   ```

   按这段字节做补丁，**无效**。

2. 用 OpenCore 的 `Misc/Debug/SysReport` 导出**本机真实 DSDT**，发现本机实现完全不同：

   ```asl
   Method (_PSR, 0, NotSerialized) {
       If (LNot (LEqual (^^WMI_.HKDR, 0))) ...
   }
   ```

   本机 `_PSR` **依赖 HP 的 WMI 握手对象**，macOS 下 WMI 握手不成立 → 永远返回 0。

**解决**：按真实 DSDT 定位方法全体（103 字节），整体替换为等长的 `Return(One)` + `Noop` 填充：

```
Find   : 14 46 06 5F 50 53 52 00 A0 49 05 90 93 5E 5E 2E 57 4D 49 5F 48 4B ...
Replace: 14 46 06 5F 50 53 52 00 A4 01 A3 A3 A3 A3 A3 A3 A3 A3 A3 A3 ...
```

长度严格相等（103 = 103），方法头一并匹配，`TableSignature = DSDT`、`Count = 1`。

**结果**：`ExternalConnected = Yes`，`Now drawing from 'AC Power'`，电源档生效（显示器休眠从 2 分钟变 10 分钟），后台任务不再被按电池策略挂起。

**副作用**：真正拔掉电源时 macOS 不会预警。

> ⚠️ **不要直接复用本仓库的补丁字节**。你的 DSDT 大概率不同，必须自己导出来比对。参见 §七-1 的方法。

### 2. CPU 响应：CPUFriend 抬空闲频率

**现象**：系统能用，但点击、滚动、切窗口总是「黏」一下。

**原因**：macOS 默认让 CPU 停在低 P-State，短任务要先爬频（几百毫秒）。

**做法**：启用 `CPUFriend.kext` + `CPUFriendDataProvider.kext`（`CPUFloor = 1200` + 完整频率向量表）。

**实测**（同一 benchmark，各连跑 5 次取中位数）：

| | 单核短任务耗时 |
|---|---|
| 启用前 | 0.252 s |
| 启用后 | **0.061 s** |

**代价**：风扇转速略升、待机功耗增加。想回调就调低 `CPUFloor`。

### 3. iPhone 热点：绕开 Instant Hotspot

**现象**：iPhone 热点在 Wi-Fi 菜单里显示为「个人热点」，点了连不上。其他品牌手机的热点显示在「其他网络」里，正常能连。

**原因**：同 iCloud 账户下，iPhone 热点走的是 **Instant Hotspot** 通道（`iCloud 信任 + AWDL + 蓝牙 LE + 自动 PSK 协商`）。驱动二进制里的日志格式证实 macOS 确实发了带该标志的关联请求：

```
%s: %s ssid_len=%d mode=%d ad_auth_lower=%d ...
, Instant Hotspot
, Auto Instant Hotspot
, closed Network
```

而 `ForbiddenItlwm` **只把它记进日志、不实现**（上游 release notes：*Not working yet: Instant Hotspot*）。macOS 又会把同一 SSID 去重，所以它不会重复出现在「其他网络」里。

**解决**：用「其他...」手动加入，此时 macOS 发的是**普通关联请求**，绕开坏掉的通道。

1. iPhone：打开「设置 → 个人热点」，**保持该页面开着**（iOS 此时才广播 SSID）
2. Mac：Wi-Fi 菜单 → **「其他...」**
3. 名称填 iPhone 的名称（注意空格），安全性选 **WPA2/WPA3 个人级**，密码填热点密码

**结果**：`WPA2_PSK` 连接成功，**且 AirDrop 仍可用**（`awdl0` 保持 RUNNING）——两者可以同时拥有。

> 若连接失败，去 iPhone 打开「最大兼容性」（强制 2.4 GHz + WPA2）。
>
> 本 EFI 的 `boot-args` **不含** `-itlwmwpa3`（它属于 §五 里被移除的实验组参数）。你的热点是 WPA2，用不到；**如果需要加入 WPA3 网络**，把这个参数加回 `boot-args` 末尾即可。

---

## 五、配置快照

### boot-args

```
-vi2c-force-polling ctrsmt=full nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth
amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0 gfxrst=4
-btlfxallowanyaddr -btleadv
-itlawdlcoexprobe -itlawdliface -itlawdlnativeup -itlawdlcoexrx -itlawdlcoextx
-itlawdlcoexmulti -itlawdlcoexdata -itlawdlmitx -itlawdlelicit -itlawdlcaps
-itlawdlsvcmerge -itlawdlawsync itlawdlintcoal=4 -itlawdlcoexbatx
-itlawdlcoexpeerpause -itlawdlcoexbatrace itlawdltxqueue=4096
-nvrmnopm -btlfxa2dpcheck -itlawdlpeerhandoff
```

> 总长 505 字符。**`boot-args` 超过 1024 字符会被 macOS 全部忽略**，加参数时注意。

**两个必须保留的蓝牙相关参数**：

| 参数 | 作用 |
|---|---|
| `-btlfxa2dpcheck` | 启用 A2DP 时钟校验补丁，**修复 AirPods 播几秒就断**（见 §七-13）。**只有本仓库用的 Fork 版 `BlueToolFixup` 认这个参数** |
| `-itlawdlpeerhandoff` | AirDrop 多设备切换（见 §七-14） |
| `-btleadv` | 启用 BTLEAdvFixup，AirDrop 发现的前提 |

**三个被移除的实验性参数（重要）**：

| 参数 | 为什么移除 |
|---|---|
| `itlawdlsched=1` | **会让 Wi-Fi 连不上**。它让驱动跟随 macOS 的 AirDrop 信道计划，把正常关联也带偏了。本机实测：加上它热点完全连不上（见 §七-12） |
| `-itlawdlmultipeer` | 多设备 AirDrop 的另一种方案，但上游有未修复的 BUG（[#103](https://github.com/retropineaple/ForbiddenItlwm/issues/103)）。已改用 `-itlawdlpeerhandoff` |
| `-itlwmwpa3` | 加入 WPA3 网络用。本机热点是 WPA2_PSK，用不到；需要时再加 |
| `-btleadvnodupfilter` | 蓝牙发现加速（提前约 10 秒）。属于实验组，一并移除以减少变量 |

> 除 `-btleadv` 外，其余 `-itlawdl*` 参数**不加也是驱动的默认行为**（上游文档明确说明），保留它们只是把默认值写清楚，便于日后比对。

### 关键配置

```
csr-active-config     = 0x0A43
音频 layout-id         = 11
Misc/Boot/LauncherOption = Disabled
PlatformInfo/UpdateSMBIOSMode = Custom
```

### ACPI（启用 9 张）

```
SSDT-SBUS.aml      SSDT-GPI0.aml      SSDT-MCHC.aml
SSDT-PLUG-ALT.aml  SSDT-RTCAWAC.aml   SSDT-USB-Reset.aml
SSDT-USBX.aml      SSDT-XOSI.aml      SSDT-I2CTM.aml
```

### ACPI 补丁（共 51 条）

```
49 条：隐藏未启用的处理器 PR16–PR63
 1 条：GPI0 _STA → XSTA
 1 条：_OSI → XOSI（配合 SSDT-XOSI.aml）
 1 条：ACAD._PSR → Return(One)    ← 本仓库核心改动
```

### Kernel（启用 32 个）

```
Lilu 1.7.3                      IntelBluetoothFirmware 2.5.2
BlueToolFixup 2.7.3 (Fork)      BTLEAdvFixup 0.9.8
ForbiddenItlwm 0.7.0-alpha.4    AMFIPass 1.4.1
AppleALC 1.9.9                  BrightnessKeys
CpuTopologyRebuild 2.0.2        CpuTscSync 1.1.3
CPUFriend 1.3.0                 CPUFriendDataProvider 1.0.1
NVMeFix 1.1.4                   RealtekRTL8111 2.4.2
VirtualSMC 1.3.9                SMCBatteryManager 1.3.9
SMCLightSensor 1.3.9            SMCProcessor 1.3.9
SMCSuperIO 1.3.9                USBToolBox
UTBDefault 1.0                  VoodooI2C 2.9.1 (+ VoodooGPIO / VoodooI2CServices / VoodooInput)
VoodooI2CHID 1.0                VoodooPS2Controller 2.3.8
WhateverGreen 1.7.2             XHCI-unsupported 0.9.2
```

> ⚠️ **`BlueToolFixup` 用的是 Fork 版**：[hexxyan/BlueToolFixup-FixA2DP](https://github.com/hexxyan/BlueToolFixup-FixA2DP)。
> 它的 bundle ID 与版本号（`as.acidanthera.BlueToolFixup` 2.7.3）和官方版**完全相同**，可以直接替换，但**多一个 A2DP 补丁 —— 这是 AirPods 能正常播放的前提**。
>
> | | 二进制大小 | 是否认 `-btlfxa2dpcheck` |
> |---|---|---|
> | 官方版 | 41336 字节 | ❌ 参数被忽略 |
> | **Fork 版（本仓库）** | **42464 字节** | ✅ |
>
> 换成官方版会让 AirPods 重新变成「播几秒就断」，详见 §七-13。

### Kernel（禁用 4 个）

```
IntelBTPatcher.kext      ← 与 BTLEAdvFixup 冲突
RestrictEvents.kext      ← 会弄坏「关于本机」，必须保持禁用（见 §七-11）
itlwm.kext               ← 已被 ForbiddenItlwm 取代（保留作回退）
VoodooPS2Controller.kext/Contents/PlugIns/VoodooInput.kext
```

### Misc/Tools（启动菜单里的显卡救援入口）

| 菜单项 | Path | Arguments |
|---|---|---|
| `1401: Remove NVIDIA driver` | `NullMothSafe.efi` | — |
| `1401: Start once without NVIDIA driver` | `NullMothSafe.efi` | `once` |

### 关键 Quirks

```
Booter：AllowRelocationBlock  AvoidRuntimeDefrag  EnableSafeModeSlide
        FixupAppleEfiImages  ProtectUefiServices  ProvideCustomSlide
        RebuildAppleMemoryMap  SetupVirtualMap  SyncRuntimePermissions

UEFI：  ReleaseUsbOwnership  RequestBootVarRouting  ResizeGpuBars

Misc/Boot：Timeout 5 · ShowPicker true · HideAuxiliary false
```

---

## 六、已知限制

| 问题 | 状态 | 原因 |
|---|---|---|
| 睡眠唤醒 | ❌ 不可用 | 睡着后键鼠无反应，硬件似断电。已用 `disablesleep` 规避 |
| Instant Hotspot | ❌ 不支持 | 驱动未实现；用手动加入替代（§四-3） |
| 无线 Sidecar / 通用控制 | ❌ 不支持 | 同上 |
| AirDrop 多设备并行 | ⚠️ 可接受 | 已用 `-itlawdlpeerhandoff` 消除「干等一段时间」；但**两个设备同时传输时，后一个仍会慢一些**——AWDL 只有一条 Block Ack 会话（上游 [#81](https://github.com/retropineaple/ForbiddenItlwm/issues/81) / [#45](https://github.com/retropineaple/ForbiddenItlwm/issues/45) 仍在追踪）。Mac ↔ iPhone 来回传完全不受影响 |
| H.264 硬解 | ❌ 不支持 | VideoToolbox 检测 `H.264 = NO`（`HEVC = YES`）→ 网页视频走 CPU 软解 |
| 网页渲染卡顿 | ⚠️ 部分 | 网页光栅化走 CPU，一个持续重绘的页面固定吃 1.5~2 个核。**换浏览器无效**（Chromium 一样），165 Hz 与 60 Hz 差别不到 4%，不是刷新率问题 |

---

## 七、踩坑记录（给后来者）

### 1. 不要照抄别人 EFI 的 ACPI 补丁字节

参考的那份 EFI 来自**另一台机器**（HP Victus 16-r0445tx）：它的 DSDT 是 **655 KB**，本机是 **541 KB**，`_PSR` 实现完全不同。

这提醒我们——**硬件平台相同（同 CPU、同平台代号、同 BIOS 厂商）不代表 ACPI 表相同**，更不代表可以直接套用别人的补丁字节。

正确做法是从自己机器导出真实 DSDT：

1. `config.plist` 里设 `Misc/Debug/SysReport = true`
2. 重启一次，OpenCore 会把所有 ACPI 表 dump 到 **卷根目录**（不是 `EFI/OC/`）：
   ```
   <你的EFI分区>:\SysReport\ACPI\DSDT.aml
   ```
3. 拿这份 DSDT 去比对、定位、生成补丁
4. 记得把 `SysReport` 改回 `false`

### 2. `LauncherOption = Full` 会导致启动循环报错

设置为 `Full` 后 OpenCore 会把自己写进固件启动项，但它记录的是**当时启动的那个设备**：

- 从 U 盘启动时它记成 U 盘 → 拔掉 U 盘后 F9 菜单里看不到 OpenCore
- 插回 U 盘后固件里同时存在两条指向 OC 的路径 → 报
  ```
  OCM: Failed to start image - Already started
  OC: Failed to start OpenCore image - Already started
  Halting on critical error
  ```

**保持 `Disabled`。**

### 3. `rsync -a` 会跳过内容不同但大小、时间相同的文件

本仓库的 `OpenCore.efi` 在多个副本里**大小完全相同（872448）、修改时间也完全相同**，导致 `rsync -a` 判定「没变」直接跳过。

**跨盘复制 EFI 一律用 `rsync -a --checksum`，并做全量哈希比对。**

### 4. macOS 15 的 FAT32 驱动（fskit）会静默丢数据

往 FAT32 的 U 盘写文件后，偶尔出现**大小相同、内容不同**的坏文件。`mount` 输出里能看到是新的用户态驱动：

```
/dev/disk2s1 on /Volumes/1401 (msdos, ..., fskit)
```

40 MB 随机数据读写测试正常 → 不是坏块，是写入路径的问题。**删掉重写就恢复正常**（`cp` 直接覆盖也无效）。

仓库里的 `scripts/check-usb.sh` 就是为此写的：校验并自动「删除 + 重写」修复。

### 5. `UTBDefault.kext` 是纯 plist，没有二进制

手工添加 `Kernel/Add` 条目时，如果给它填了 `ExecutablePath`，OpenCore 会报：

```
OC: Image Kexts/UTBDefault.kext/Contents/MacOS/UTBDefault is missing for injected kext
Halting on critical error
```

**它的 `ExecutablePath` 必须是空字符串。**

### 6. 用 Windows 资源管理器整份拷贝 EFI 会拷不全

会导致卡在苹果 logo。在 macOS 下用 `rsync -a --checksum --delete` 覆写并校验后才正常。

### 7. 定位 ESP 不能只看 `/` 的分区

APFS 下 `diskutil info /` 的 `Part of Whole` 是**合成盘**（如 `disk1`），顺着它取 `disk1s1` 会误写进系统卷。要顺着 `APFS Physical Store`（如 `disk0s6`）取物理盘，再取同盘第一个分区。

### 8. `pmset -a disablesleep 1` 不跨重启保留

而且开机早期 `powerd` 会覆盖它。本仓库的守护脚本因此带重试（见 §八）。

### 9. 系统设置里那几个 `bash` 千万别关

系统设置 → 通用 → 登录项 → **「允许在后台」**里会出现三个名为 `bash`、标注「项目来自身份不明的开发者」的条目。**它们是 NullMoth 显卡驱动的核心脚本**：

| 界面显示 | 实际文件 |
|---|---|
| `bash` | `/Library/NullMoth/bootguard.sh` |
| `bash` | `/Library/NullMoth/backlight.sh` |
| `bash` | `/Library/NullMoth/nullmoth-recover.sh` |

关掉的后果：显卡驱动可能加载失败 → 显存退回 8 MB → 系统极度卡顿甚至进不了桌面。
「身份不明」是正常的（NullMoth 未经 Apple 签名）。点击条目右侧的 ⓘ 图标可以看到真实路径。

### 10. macOS 重启不像 Windows 那样关闭所有程序

macOS 有「恢复窗口」机制，重启后会把上次开着的 App 全部重新打开。永久关闭：

```bash
sudo defaults write /Library/Preferences/com.apple.loginwindow TALLogoutSavesState -bool false
```

### 11. `RestrictEvents` 会让「关于本机」变成一片空白

**现象**：点  → 关于本机，窗口打开了，但里面**什么都不显示**。

**排查过程**（方法可复用，值得一读）：

1. 先看崩溃日志，发现 `AboutExtension` 和 `System Information` 在反复崩溃：

   ```bash
   ls -t ~/Library/Logs/DiagnosticReports/AboutExtension-*.ips | head
   ```

2. 解析报告，异常类型是：

   ```
   EXC_BAD_ACCESS (SIGBUS)   "FS pagein error: 94 Bad message"
     IOKit            IORegistryEntryFromPath
     AppleSystemInfo  ASI_IsPlatformFeatureEnabled
     AppleSystemInfo  ASI_PhysicalMemoryIsUpgradable
     AboutSettings    -[ASPlatformInfo init]
   ```

   `FS pagein error` = **文件分页失败**：系统要读某个代码页，但读不出来。

3. **关键在崩溃报告的 `vmRegionInfo` 字段**，它直接写明是哪个文件的哪一段：

   ```
   --->  __TEXT  7ff81918b000-0x7ff819190000  [20K]  r-x/r-x  SM=COW
         /System/Library/PrivateFrameworks/AppleSystemInfo.framework/Versions/A/AppleSystemInfo
   ```

4. **10 次崩溃全部落在 `AppleSystemInfo` 这一个框架里**——而 `RestrictEvents` 恰好就是专门 patch 它的 kext（二进制里有 `memtab`、`_cs_validate_page`、`_vnode_pager_ops` 等符号）。

**原因**：`RestrictEvents` 按**编译时的偏移量**去改 `AppleSystemInfo` 的内存页。本机装的是 1.1.7（编译于 2025-07-13），系统是 macOS 15.8.3，函数位置已变 → 改坏了该页的代码签名哈希 → 系统读这一页时校验失败 → 崩溃。

**解决**：`RestrictEvents.kext` 设为 `Enabled = false`，并清掉 NVRAM 残留：

```bash
sudo nvram -d revpatch
sudo nvram -d revcpuname
sudo nvram -d revcpu
```

**副作用**：「关于本机」里的处理器名称会显示成 `十六核 Intel Xeon W` 这类错误值（`revpatch=cpuname` 不再生效）。这是**纯显示问题**，不影响性能与实际使用。

> **排查要点**：
> - `vmRegionInfo` 是定位「哪个文件分页失败」的关键字段，很多人会漏掉。
> - 「所有崩溃都聚集在同一个框架」这种模式，几乎一定指向一个**专门 patch 该框架的 kext**。
> - 注意 `RestrictEvents` 的版本号可能是**官方没有发布的构建**（本机是 1.1.7，而上游 release 只到 1.1.6），这类版本与系统版本错配的风险更高。

### 12. `itlawdlsched=1` 会让 Wi-Fi 连不上任何网络

**现象**：按上游 release notes 的「推荐参数」加上 `itlawdlsched=1` 后，Wi-Fi **能扫到**一堆网络，但**一个都连不上**——连 iPhone 热点用「其他...」手动加入也失败。

**原因**：`itlawdlsched=1` 是「AirDrop 调度器」，让驱动跟随 macOS 的 AirDrop 信道计划。它会操控信道，结果把**正常关联**也带偏了。

**判断射频是否正常**（能扫到 = 射频和驱动没问题，故障在关联环节）：

```bash
system_profiler SPAirPortDataType | sed -n '/Other Local Wi-Fi Networks/,$p' | grep -c "Security"
```

**解决**：从 `boot-args` 移除这 4 个实验性参数：

```
itlawdlsched=1   -itlawdlmultipeer   -itlwmwpa3   -btleadvnodupfilter
```

移除后热点立即恢复（`WPA2_PSK` / `status: active`）。

> **教训**：上游 release notes 里的「推荐参数集」是作者在**自己的卡和系统**上验证的，照抄到不同硬件未必成立。实验性参数应当**一个一个加**，出问题才容易定位。

### 13. AirPods 播几秒就断 —— 官方 `BlueToolFixup` 不含 A2DP 补丁

**现象**：AirPods 在蓝牙里显示已连接（甚至能读到电池），但**音乐/视频播几秒就暂停**，持续卡顿；系统提示音偶尔能播完，造成「有时能响」的错觉。

**定性过程**：

1. **关掉 Wi-Fi 测试 → 仍然卡顿**。这一步排除了「Wi-Fi 与蓝牙抢射频」。
2. 对照上游 [issue #100](https://github.com/retropineaple/ForbiddenItlwm/issues/100)（标题即 *AirPods Pro 2 (USB-C) audio stuttering and unstable Bluetooth connection on Intel AX211*）——报告者硬件与本机高度一致：`MacBookPro16,2` + AX211 + AirPods Pro 2 (USB-C)。
3. 作者在该 issue 给出的判断方法：**Wi-Fi 关了还卡 → 蓝牙栈问题**；Wi-Fi 关了就好 → 射频共存问题。
4. 作者对「蓝牙栈问题」的处方：用 **BlueToolFixup-FixA2DP 分支** + `-btlfxa2dpcheck`（另见 [issue #52](https://github.com/retropineaple/ForbiddenItlwm/issues/52)，另一位 AX211 用户实测有效）。

**根本原因**：Intel 蓝牙控制器与 AirPods 建立 A2DP 连接时存在**蓝牙时钟检查**问题，需要 `BlueToolFixup` 里的对应补丁。但官方版**根本没有这段代码**：

| | 支持的参数 | 二进制大小 |
|---|---|---|
| 官方版 2.7.3 | `-btlfxallowanyaddr` `-btlfxbeta` `-btlfxboardid` `-btlfxdbg` `-btlfxnvramcheck` `-btlfxoff` | 41336 字节 |
| **Fork 版 2.7.3** | 上面全部 **+ `-btlfxa2dpcheck`** | **42464 字节** |

**所以光加启动参数无效，必须换 kext。**

**解决**：

1. 从 [hexxyan/BlueToolFixup-FixA2DP](https://github.com/hexxyan/BlueToolFixup-FixA2DP) 下载 `BrcmPatchRAM-2.7.3-RELEASE.zip`
2. 取其中的 `BlueToolFixup.kext` 替换 `EFI/OC/Kexts/BlueToolFixup.kext`
3. `boot-args` 末尾加 `-btlfxa2dpcheck`
4. 重启

**验证是否装对**：

```bash
echo "二进制大小（应 42464，官方版是 41336）:"
stat -f%z /Volumes/MAC-EFI/EFI/OC/Kexts/BlueToolFixup.kext/Contents/MacOS/BlueToolFixup

echo "补丁代码（应 ≥1）:"
strings -a /Volumes/MAC-EFI/EFI/OC/Kexts/BlueToolFixup.kext/Contents/MacOS/BlueToolFixup | grep -c btlfxa2dpcheck

echo "参数是否生效:"
nvram boot-args | grep -o btlfxa2dpcheck
```

**验证听感**（连续 20 次提示音，应无中断）：

```bash
for i in $(seq 20); do afplay /System/Library/Sounds/Tink.aiff; done
```

然后用音乐/视频确认。

> - 这个 kext 与 `BTLEAdvFixup` **不冲突**（上游作者确认）。
> - `IntelBTPatcher` 仍应保持禁用，**不要**为了恢复这个补丁而重新启用它。
> - Fork 与官方版的 bundle ID / 版本号完全相同，可直接替换，不需要改 `config.plist` 里的条目。

### 14. AirDrop 多设备：用 `-itlawdlpeerhandoff`，别用 `-itlawdlmultipeer`

**现象**：iPhone 和 iPad 都在旁边时，一个设备传完，另一个要**等一段时间**才能传。

**原因**：驱动只维持**一条 Block Ack（块确认）会话**。第一个设备占着，第二个设备只能干等它空闲。

**上游两个方案对比**：

| 参数 | 做法 | 评估 |
|---|---|---|
| `-itlawdlmultipeer` | 每个设备各给一条独立会话（最多 12 个，AX211 上 11 个） | ❌ 上游有未修复 BUG [#103](https://github.com/retropineaple/ForbiddenItlwm/issues/103)：第二个设备的 Block Ack 有时永远不启动 |
| **`-itlawdlpeerhandoff`** | 共享一条会话，但**空闲时立刻交接** | ✅ 官方推荐用它代替上面那个，实现更简单（PR #50） |

**解决**：加 `-itlawdlpeerhandoff`，**不要**同时加 `-itlawdlmultipeer`。

**效果验证**：AWDL 对端数量会变多——

```bash
ioreg -l -w0 | grep ITLAWDLPeerChannels
# 加参数前: "nearby now: 149 1"
# 加参数后: "nearby now: 149 2"    ← 同时看到 iPhone 和 iPad
```

**残余限制**：两个设备**同时**传输时，后一个仍会慢一些（单会话架构的固有限制，上游 [#81](https://github.com/retropineaple/ForbiddenItlwm/issues/81) / [#45](https://github.com/retropineaple/ForbiddenItlwm/issues/45) 仍在追踪）。但「干等一段时间」的体验问题已消除。

---

## 八、安装与回滚

### 安装到 U 盘（推荐先这样验证）

1. 准备一个 FAT32 分区，把 `EFI/` 整个目录拷进去（**保持 `EFI/BOOT`、`EFI/OC` 两层结构**）
2. 拷完**务必校验**（见 §七-3、§七-4）：

   ```bash
   bash scripts/check-usb.sh          # 只检查
   bash scripts/check-usb.sh --fix    # 检查并修复
   ```

3. 开机按 `F9` 选择该 U 盘启动

### 安装到内置硬盘 ESP

```bash
sudo diskutil mount disk0s1        # 分区号按实际情况
sudo rsync -a --checksum /Volumes/U盘/EFI/ /Volumes/ESP/EFI/
```

> 内置 ESP 通常只有 100 MB 左右，Windows 会占掉 26 MB，注意留出空间。

### 禁用睡眠（必需）

```bash
sudo pmset -a disablesleep 1
```

让它开机自动生效（`scripts/` 里提供了带重试的守护脚本）：

```bash
sudo cp scripts/dsh-nosleep.sh /usr/local/bin/ && sudo chmod 755 /usr/local/bin/dsh-nosleep.sh
sudo cp scripts/local.disablesleep.plist /Library/LaunchDaemons/
sudo chown root:wheel /Library/LaunchDaemons/local.disablesleep.plist
sudo launchctl bootstrap system /Library/LaunchDaemons/local.disablesleep.plist
```

### 体检

```bash
bash scripts/verify.sh
```

### 喇叭没声时切换 layout

```bash
sudo bash scripts/set-layout.sh 12    # 候选：11 → 12 → 13
```

### 回滚

升级前请备份整个 `EFI` 目录。回退时把备份改名回 `EFI` 覆盖即可。

---

## 九、参考资料

| 来源 | 用途 |
|---|---|
| [findbaicha/victus16-2023-r0445tx-1401-macos15-sequoia-efi](https://github.com/findbaicha/victus16-2023-r0445tx-1401-macos15-sequoia-efi) | HP Victus 16-r0445tx 的 EFI，本项目的起点（**不同机型**，仅硬件平台相同） |
| [ForbiddenItlwm](https://github.com/retropineaple/ForbiddenItlwm) | AX211 原生 Wi-Fi / AirDrop 驱动 |
| ↳ [#100](https://github.com/retropineaple/ForbiddenItlwm/issues/100) | AirPods Pro 2 (USB-C) 音频卡顿 / 蓝牙不稳（**上游未修复**，本机在 §七-13 绕过） |
| ↳ [#52](https://github.com/retropineaple/ForbiddenItlwm/issues/52) | AirPods A2DP 修复的原始报告（`-btlfxa2dpcheck`） |
| ↳ [#103](https://github.com/retropineaple/ForbiddenItlwm/issues/103) | `-itlawdlmultipeer` 的已知 BUG（所以改用 `-itlawdlpeerhandoff`） |
| ↳ [#81](https://github.com/retropineaple/ForbiddenItlwm/issues/81) / [#45](https://github.com/retropineaple/ForbiddenItlwm/issues/45) | 多设备 AirDrop 单会话限制的追踪 issue |
| [hexxyan/BlueToolFixup-FixA2DP](https://github.com/hexxyan/BlueToolFixup-FixA2DP) | **含 A2DP 补丁的 Fork 版 BlueToolFixup（本仓库使用）** |
| ↳ [A2DP 技术说明](https://github.com/hexxyan/BlueToolFixup-A2DP-Documentation) | 该补丁的原理文档 |
| [acidanthera/RestrictEvents](https://github.com/acidanthera/RestrictEvents) | 本机**保持禁用**——它会弄坏「关于本机」（见 §七-11） |
| [OpenCorePkg](https://github.com/acidanthera/OpenCorePkg) | 引导 |
| [AppleALC](https://github.com/acidanthera/AppleALC) | 音频布局 |
| [VoodooI2C](https://github.com/VoodooI2C/VoodooI2C) | 触控板 |
| [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) | 生成 SMBIOS |

---

## 十、开源前清理记录

### 已移除的个人信息

| 字段 | 原值 | 现为 |
|---|---|---|
| `PlatformInfo/Generic/SystemSerialNumber` | 真实序列号 | `SERIAL-HERE` |
| `PlatformInfo/Generic/MLB` | 真实主板序列 | `MLB-HERE` |
| `PlatformInfo/Generic/SystemUUID` | 真实 UUID | 全零 |
| `PlatformInfo/Generic/ROM` | 网卡 MAC（6 字节） | 全零 |

### 已移除的文件

- `config.plist.bak-*` / `config.plist.before-*`：历史备份，含真实序列号
- `opencore-*.txt`：OpenCore 调试日志，含硬件路径与序列号
- `SysReport/`：ACPI 表 dump（含机器专属信息）
- `config-debug.plist`：调试用变体

### 关于 `.kext` 与许可证

仓库内的 kext 来自各自的上游项目，**版权与许可证归原作者所有**，此处仅为方便分发。使用前请阅读对应项目的许可证。

---

## ⚖️ 免责声明

黑苹果违反 Apple 的最终用户许可协议。本项目仅供**学习与技术研究**，请勿用于商业用途。

刷写 EFI 有风险，可能导致无法开机。请务必**保留一个可启动的 U 盘**并备份原有 EFI，任何操作后果自负。
