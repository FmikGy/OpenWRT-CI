# OpenWRT-CI

本仓库基于 [VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI) 修改，使用 VIKINGYFY 的 ImmortalWrt 源码编译 Qualcomm 和 MediaTek 平台固件。

## 已支持设备

| 平台 | 设备 | Target / Subtarget | 编译入口 | ImmortalWrt 分支 |
|---|---|---|---|---|
| Qualcomm | Link NN6000 V2 | `qualcommax / ipq60xx` | `QCA-ALL` | `main` |
| MediaTek | Super Gateway S20P | `mediatek / filogic` | `MTK-ALL` | `owrt` |

## Super Gateway S20P

S20P 已加入 MediaTek Filogic 设备配置，并由 `MTK-ALL` 工作流编译。

- SoC：MediaTek MT7986A
- Target：`mediatek`
- Subtarget：`filogic`
- Device ID：`supergateway_s20p`
- DTS：`mt7986a-supergateway-s20p`
- 上游源码：`VIKINGYFY/immortalwrt`，分支 `owrt`

设备选择分别位于：

- `Config/MEDIATEK-WIFI-YES.txt)：包含 S20P 的 Wi-Fi 驱动及固件包
- `Config/MEDIATEK-WIFI-NO.txt)：包含 S20P，并通过设备包覆盖移除 Wi-Fi 驱动及固件包

运行一次 `MTK-ALL` 会分别处理上述两套配置，并为两个配置生成独立 Release。

## 固件配置

### QCA-ALL（Link NN6000 V2）

- LAN：`192.168.1.1`
- 主机名：`Openwrt`
- Wi-Fi 名称：`Openwrt`
- Wi-Fi 密码：`12345678`
- 上游分支：`main`

### MTK-ALL（MediaTek Filogic / S20P）

- LAN：`192.168.10.1`
- 主机名：`OWRT`
- Wi-Fi 名称：`OWRT`
- Wi-Fi 密码：`12345678`
- 上游分支：`owrt`

两套固件使用 Aurora 主题、简体中文 LuCI、OpenSSH（禁用 Dropbear），并包含 OpenClash、SmartDNS、Docker、DiskMan、Samba、UPnP、DDNS、WireGuard、FTP、Node.js 22、CPUFreq、uHTTPd、ttyd、iperf3、htop，以及常用 USB 存储和 USB 网络驱动。QCA 固件保留 Qualcomm NSS 硬件加速。

## 编译

在 GitHub 仓库的 **Actions** 页面手动运行对应工作流。工作流选择的仓库分支为 `main`；上游 ImmortalWrt 分支由工作流配置决定。

### 编译 S20P

进入 **Actions → MTK-ALL → Run workflow**：

```text
PACKAGE: 留空
TEST: false
```

- 正式编译：`TEST=false`
- 仅生成并检查 .config：`TEST=true`
- 一次运行会编译 `MEDIATEK-WIFI-YES` 和 `MEDIATEK-WIFI-NO` 两套配置。

### 编译 Link NN6000 V2

进入 **Actions → QCA-ALL → Run workflow**：

```text
PACKAGE: 留空
TEST: false
```

## 目录说明

- `.github/workflows`：CI 工作流
- `Config`：设备及插件配置
- `Scripts`：自定义脚本

## 上游项目

- OpenWRT-CI：https://github.com/VIKINGYFY/OpenWRT-CI
- ImmortalWrt：https://github.com/VIKINGYFY/immortalwrt
