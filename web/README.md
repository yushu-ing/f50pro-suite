# 中兴 F50 Pro 机内 3D 网页控制台（`web/`）

> **免装 App · 免 iPhone 侧载续签 · 3 秒嵌进 `/www/f50/` · 绝不覆盖原版 LuCI**

将单文件零依赖的 **3D 实机网页控制台** 直接部署到中兴 F50 Pro（OpenWrt）机内 `uhttpd` 服务中。iPhone、Android、平板或电脑连上热点后，打开 `http://192.168.77.1/f50/` 即可同源直连管理整台便携软路由；在 Safari 点击「分享 → 添加到主屏幕」即可获得接近原生 App 的全屏桌面图标体验。

---

## 核心特性

- **1:1 3D 俯仰机身模型 & 双灯实时同步**：纯代码建模方正竖纹白壳、钢琴黑视窗、红标 `5G+`、居中 `N` 与侧边可点小红键，实时同步机身 Wi-Fi / 信号双灯颜色与闪烁模式，拔电断连 2～3 秒自动熄灯并静默重连。
- **4 路 SIM 卡槽矩阵 & 5G 射频监控**：内置双卡 + 外置双卡一键切换、卡槽重新探测与基带重置；实时查看 RSRP / SINR / 频段 / 带宽 / 温控 / 内存 / 2 GiB 扩容空间与 7 日流量柱状图。
- **酒店 / 公司并发 Wi-Fi 中继（25 秒防失联守护）**：扫描并中继 2.4G / 5G 热点，支持「流量卡优先 / Wi-Fi 中继优先 / 仅 Wi-Fi 中继 / 纯 5G 流量」热切；离开酒店或密码输错约 25 秒自动拉回纯热点。
- **SIM 卡短信收发 & 验证码一键复制**：直接在网页收发和删除 SIM 卡短信，自动识别 4～8 位数字验证码并一键复制。
- **智能分流与多线路策略管理**：完整对接机内 Mihomo / OpenClash（REST `:9090`），支持一键启停（联动机身紫/绿灯）、规则 / 全局 / 直连模式切换、策略组选节点与分平台延迟测速、远程规则源更新，以及本地 `.yaml` / 标准协议配置链接的纯浏览器本地解析推送（不经任何第三方转换服务）。
- **100% 离线热点扫码 & 双系统热切**：内置纯 JS 二维码引擎，无外网也能亮码分享 Wi-Fi；独立部署于 `/www/f50/`，完整保留原版 LuCI（`http://192.168.77.1/`）。

---

## 3 秒一键部署到 F50 Pro

先将电脑通过 Wi-Fi 或 USB 连接到已刷好 OpenWrt 的 F50 Pro（默认管理地址 `192.168.77.1`）：

### macOS / Linux / Git Bash

```bash
# 在仓库根目录执行：
chmod +x web/scripts/deploy-to-f50.sh web/scripts/uninstall-from-f50.sh
./web/scripts/deploy-to-f50.sh 192.168.77.1

# 或在解压后的独立压缩包 / web 目录内执行：
./scripts/deploy-to-f50.sh 192.168.77.1
```

### Windows PowerShell（使用系统自带 OpenSSH）

```powershell
# 在仓库根目录执行：
.\web\scripts\deploy-to-f50.ps1 -RouterHost 192.168.77.1

# 或在解压后的独立压缩包 / web 目录内执行：
.\scripts\deploy-to-f50.ps1 -RouterHost 192.168.77.1
```

### 访问与添加到手机主屏幕

1. 手机连接 `F50Pro-OpenWrt` 热点，浏览器打开 **`http://192.168.77.1/f50/`**（原版 LuCI 仍保留在 `http://192.168.77.1/`）；
2. 输入刷机生成的 OpenWrt `root` 密码登录；
3. **iPhone 设为全屏图标**：在 Safari 点底部「分享」→「添加到主屏幕」，即可从桌面直接全屏打开，告别侧载与 7 天续签。

### 可选功能 · Tailscale 远程管理

在「网络与卡 → 5G 卡与 Wi-Fi 中继」下方打开 Tailscale。iOS 首页点开「Tailscale」，也可在高级模式的「网络」页使用。支持已配置的 Tailscale 或 Headscale 网络。保留路由器现有的登录信息，首次登录仍需在路由器上完成。

- **运行服务** 控制本机守护进程。**开机自启** 单独控制启动项。为防远程失联，网页和 App 只在通过局域网私有 IPv4 地址连接时提供关闭服务操作。
- **复制远程管理地址** 使用 F50 的组网 IPv4 地址和 `/f50/` 路径。访问端需要能通过组网访问 F50 的 HTTP 管理服务。
- **组网设备** 列出有组网 IPv4 的可见设备。展开后可搜索并对在线设备执行 Ping。延迟由路由器测得，显示最近一次测试的直连或中继结果。空闲设备的首选 DERP 区域不代表当前流量走中继。
- **出口节点** 仅列出当前可用的出口和已选出口，切换前须确认。选择「不使用出口节点」可取消。该操作只更新 F50 的出口节点偏好，热点客户端的转发仍由现有路由和防火墙控制。

#### 安装路由器端管理接口

需要 Python 3 完整标准库、rpcd、`/usr/bin/tailscale` 及可执行的 `/etc/init.d/tailscaled` 或 `/etc/init.d/tailscale`。在仓库根目录运行以下命令，然后部署网页。访问沿用现有登录会话和 rpcd 权限。只读账号仅授予 `status`，管理操作需要写权限。未安装接口时网页隐藏该卡片。

```sh
COPYFILE_DISABLE=1 tar -C web/router -cf - f50pro-tailnet f50pro-tailnet.json | ssh root@192.168.77.1 '
  set -eu
  dir=$(mktemp -d)
  trap "rm -f $dir/f50pro-tailnet $dir/f50pro-tailnet.json && rmdir $dir" EXIT
  tar -xf - -C "$dir"
  chmod 755 "$dir/f50pro-tailnet"
  chmod 644 "$dir/f50pro-tailnet.json"
  "$dir/f50pro-tailnet" list
  cp -p "$dir/f50pro-tailnet" /usr/libexec/rpcd/
  cp -p "$dir/f50pro-tailnet.json" /usr/share/rpcd/acl.d/
  /etc/init.d/rpcd reload
'
```

如需单独移除该接口，删除上面的两个同名安装文件并重新加载 rpcd 即可。无需删除设备的 Tailscale 状态或停用服务。

部分固件的「按键与宏」仅检测 `tailscale`，会漏掉名为 `tailscaled` 的启动脚本。`router/tailscale-keys.patch` 是这类固件的可选兼容补丁。它只涉及原固件的服务检测和按键启停。请先备份并核对两个文件的上下文，固件已兼容时跳过。网页和 App 独立识别两种服务名。

### 无损卸载

```bash
./web/scripts/uninstall-from-f50.sh 192.168.77.1
```

---

## 文件清单

| 路径 | 说明 |
| :--- | :--- |
| `www/index.html` | 单文件零依赖 3D 网页控制台（~169 KB，含双灯联动、5G/中继/短信、分流管理与离线二维码） |
| `www/manifest.json` | PWA 主屏幕清单 |
| `www/icon.svg` / `www/apple-touch-icon.png` | 矢量图标与 180×180 iOS 桌面主屏幕图标 |
| `router/f50pro-tailnet` / `router/f50pro-tailnet.json` | 可选的 Tailscale 管理接口与 rpcd 权限清单 |
| `scripts/deploy-to-f50.sh` / `.ps1` | macOS / Linux / Windows 一键部署到 `/www/f50/` |
| `scripts/uninstall-from-f50.sh` | 一键无损移除 `/www/f50/` |

---

## 开源协议

本模块随主仓库采用 **GNU General Public License v3.0（GPL-3.0）** 开源，详见根目录 [`LICENSE`](../LICENSE)。
