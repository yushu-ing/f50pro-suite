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

### 可选功能 · 当前上网出口测速

安装下方机内服务并登录控制台后，打开「网络与卡 → 5G 卡与 Wi-Fi 中继」，在射频信息下方展开测速卡片，再点「开始测速」。iOS 原生 App 的首页和高级模式「网络」页也有同样的折叠卡片。卡片默认收起，展开不会启动测速。测速中收起卡片仍会显示进度，完成后可再次展开查看结果。进入页面只读取状态，网页与 App 共享路由器上的最近一次结果。换出口、切 SIM 通道、换上级 Wi-Fi 名称或频段后，旧线路的结果不再显示。未安装服务或没有读取权限时网页隐藏卡片，路由器重启后记录清空。

- **自动选站** 走蜂窝时优先探测当前 SIM 所在运营商的站点，再试其他国内站点，最后尝试 Cloudflare。走 Wi-Fi 中继或运营商未知时直接探测国内站点。同一组内通过小包下载和上传检查的站点，优先选 TCP 建连时间较短的一个。实际测速只在选中的站点执行，中途失败不会换站重新消耗流量。
- **手动选站** 可选中国电信、中国移动、中国联通或 Cloudflare。选项指定测速目标，保留当前 SIM 和频段设置。指定站点不可达时会提示换站。卡片右上角显示实际测速站，出口信息单独显示。
- **流量** 快速档预计约 4 MB，标准档预计约 40 MB，标准档需要再次确认。两档都可中止，同一时间只运行一项。接口流量取当前出口的收发计数器差值，包含其他设备流量、传输开销和重传，实际计费以运营商为准。
- **结果** 下载和上传分别以四路连接的有效字节数和耗时计算，上传根据小包实测时间调整数据量。延迟取三次 TCP 建连中成功样本的中位数。短连接开销、跨网路径和站点负载会影响结果，比较频段时请核对两次的实际站点。
- **出口** 测速绑定当前 IPv4 默认出口，支持蜂窝和 Wi-Fi 中继，关闭 curl 代理和重定向。选项里的优先级与实际出口可能不同。启动时重新核对用户看到的出口，测速时检测到出口或 SIM 通道变化会中止，避免把剩余流量切到另一条线路。透明代理是否放行取决于本机防火墙规则，测速进程的 curl 使用 UID/GID 65534。
- **站点** 内置国内候选站使用 HTTP 8080 的 `/speedtest/` 接口，通用站使用 [Cloudflare 测速](https://github.com/cloudflare/speedtest) 的 HTTPS 接口。仅上传随机生成的测试数据。站点可以看到出口 IP。优先使用系统解析到的公网 IPv4，部分内置站在 Fake-IP 等情况下可用备用地址。公网测速站的可用性随运营商、地区和时间变化。

#### 安装机内服务

静态网页和 Android 内置网页共用相同的控制台，安装网页不会改动路由器的 rpcd。蜂窝测速使用 F50 OpenWrt 的 `sipa_eth*` 接口和 `/run/mu300-data-sim-actual`，Wi-Fi 中继测速使用 `phy*-sta*` 或 `wlan*` 接口和 `/usr/sbin/iw`。机内服务需 Python 3.9+ 完整标准库、支持 `--max-filesize` 流式限制的 curl 8.4+、CA 证书、nslookup 和 rpcd。运营商和频段信息来自 mu300dash 和 mu300.modem，读取不到时省略。

在仓库根目录执行以下命令安装或更新后端，再按上面的步骤部署本地网页。安装前确认没有正在运行的测速任务。

```bash
COPYFILE_DISABLE=1 tar -C web/router -cf - f50pro-speed f50pro-speed.json | ssh root@192.168.77.1 '
  set -eu
  test -x /usr/bin/python3 && test -x /usr/bin/curl && command -v nslookup >/dev/null || exit 1
  dir=$(mktemp -d /tmp/f50speed.XXXXXX)
  trap "rm -f $dir/f50pro-speed $dir/f50pro-speed.json && rmdir $dir" EXIT
  tar -xf - -C "$dir"
  chmod 755 "$dir/f50pro-speed"
  chmod 644 "$dir/f50pro-speed.json"
  "$dir/f50pro-speed" list
  mv "$dir/f50pro-speed" /usr/libexec/rpcd/f50pro-speed
  mv "$dir/f50pro-speed.json" /usr/share/rpcd/acl.d/f50pro-speed.json
  /etc/init.d/rpcd reload
  sleep 2
  ubus -v list f50pro-speed
'
```

单独卸载后端时，在路由器上删除 `/usr/libexec/rpcd/f50pro-speed` 和 `/usr/share/rpcd/acl.d/f50pro-speed.json`，然后执行 `/etc/init.d/rpcd reload`。网页卸载脚本只移除静态资源。

#### 添加当地测速站（可选）

路由器管理员可在 `/etc/f50pro-speed.json` 添加最多 6 个兼容站点，下一次测速生效。此文件与 rpcd 的权限清单互相独立。用实际可用的域名替换下面的示例，`provider` 接受 `ct`（电信）、`cm`（移动）或 `cu`（联通）。网页仅传递选项 ID，不接受 URL。

```json
[{"provider":"cu","name":"本地联通","host":"speed.example.org"}]
```

域名须解析到公网 IPv4，使用 HTTP 8080。站点应在 `/speedtest/` 下提供返回 `test=test` 的 `latency.txt`、分别为 505544 和 7907740 字节的 `random500x500.jpg` 和 `random2000x2000.jpg`，以及返回 `size=接收字节数` 的 `upload.php`。不符合协议的响应会被拒绝。

### 访问与添加到手机主屏幕

1. 手机连接 `F50Pro-OpenWrt` 热点，浏览器打开 **`http://192.168.77.1/f50/`**（原版 LuCI 仍保留在 `http://192.168.77.1/`）；
2. 输入刷机生成的 OpenWrt `root` 密码登录；
3. **iPhone 设为全屏图标**：在 Safari 点底部「分享」→「添加到主屏幕」，即可从桌面直接全屏打开，告别侧载与 7 天续签。

### 无损卸载

```bash
./web/scripts/uninstall-from-f50.sh 192.168.77.1
```

---

## 文件清单

| 路径 | 说明 |
| :--- | :--- |
| `www/index.html` | 单文件零依赖 3D 网页控制台（含双灯联动、上网出口测速、5G/中继/短信、分流管理与离线二维码） |
| `router/f50pro-speed` / `router/f50pro-speed.json` | 可选的机内测速服务与 rpcd 权限清单 |
| `www/manifest.json` | PWA 主屏幕清单 |
| `www/icon.svg` / `www/apple-touch-icon.png` | 矢量图标与 180×180 iOS 桌面主屏幕图标 |
| `scripts/deploy-to-f50.sh` / `.ps1` | macOS / Linux / Windows 一键部署到 `/www/f50/` |
| `scripts/uninstall-from-f50.sh` | 一键无损移除 `/www/f50/` |

---

## 开源协议

本模块随主仓库采用 **GNU General Public License v3.0（GPL-3.0）** 开源，详见根目录 [`LICENSE`](../LICENSE)。
