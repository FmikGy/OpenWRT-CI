# OpenWRT-CI

本仓库以 Link NN6000 V2 的现有 ImmortalWrt 固件配置为基础，新增 Super Gateway S20P 设备支持。新增 S20P 不另建插件体系，不改变原有通用插件和系统设置。

## 支持设备

| 设备 | SoC / 平台 | 编译入口 | 上游源码（分支） |
|---|---|---|---|
| Link NN6000 V2 | Qualcomm IPQ60XX | `QCA-ALL` | `VIKINGYFY/immortalwrt`（`main`） |
| Super Gateway S20P | MediaTek MT7986A / Filogic | `MTK-ALL` | `padavanonly/immortalwrt-mt798x-6.6`（`openwrt-24.10-6.6`） |

## 共用设置（保持 NN6000 V2 原样）

NN6000 V2 和新增的 S20P 共用仓库原有的配置与脚本：

- `Config/GENERAL.txt`：通用插件、内核模块及系统组件配置
- `Scripts/Packages.sh`：原有第三方插件和主题下载
- `Scripts/Settings.sh`：默认主题、LAN IP、主机名、Wi-Fi 名称和密码、LuCI 语言及 SSH 设置
- `Scripts/Handles.sh`：原有插件资源预置和兼容性修复

默认设置保持不变：

- LAN：`192.168.1.1`
- 主机名：`Openwrt`
- Wi-Fi 名称：`Openwrt`
- Wi-Fi 密码：`12345678`
- 主题：Aurora
- LuCI：简体中文
- SSH：OpenSSH

S20P 配置文件只选择 MediaTek Filogic 平台上的 `supergateway_s20p` 设备，并按需移除该设备的 Wi-Fi 驱动；不会选择其他 MediaTek 设备，也不会引入另一套默认插件或系统设置。

## S20P 设备配置

- Device ID：`supergateway_s20p`
- SoC：MediaTek MT7986A
- Target：`mediatek`
- Subtarget：`filogic`
- DTS：`mt7986a-supergateway-s20p`
- 上游源码：`padavanonly/immortalwrt-mt798x-6.6`，分支 `openwrt-24.10-6.6`

设备配置文件：

- `Config/S20P-WIFI-YES.txt`：S20P Wi-Fi 版本
- `Config/S20P-WIFI-NO.txt`：S20P 无 Wi-Fi 版本

## 编译

### Link NN6000 V2

进入 **Actions → QCA-ALL → Run workflow**：

- `TEST=false`：正式编译
- `TEST=true`：只生成配置文件

### Super Gateway S20P

进入 **Actions → MTK-ALL → Run workflow**：

- `TEST=false`：正式编译
- `TEST=true`：只生成配置文件
- 一次运行分别编译 S20P Wi-Fi 和无 Wi-Fi 两个配置。

两个设备都复用同一套 `GENERAL.txt` 和 `Scripts`；平台所需的设备选择及硬件驱动差异放在各自设备配置文件中。

S20P 专用兼容处理位于 `Scripts/S20P.sh`：修正已知 Kconfig 自依赖和 Mihomo 重复互斥关系、设置 WPA2-PSK、应用 OpenSSH 登录策略，并检查 defconfig 中的关键驱动和软件包。Actions 保留配置诊断 artifact，工具链缓存与完整固件缓存分别保存。CPUFreq 继续禁用。

## 目录说明

- `.github/workflows`：CI 工作流
- `Config`：设备及通用插件配置
- `Scripts`：插件下载、系统设置及兼容性处理

## 上游项目

- OpenWRT-CI：https://github.com/VIKINGYFY/OpenWRT-CI
- NN6000 V2 上游源码：https://github.com/VIKINGYFY/immortalwrt
- S20P 上游源码：https://github.com/padavanonly/immortalwrt-mt798x-6.6
