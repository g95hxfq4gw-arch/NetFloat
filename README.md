# NetFloat

桌面网速悬浮窗，支持 Windows 和 macOS。每秒显示下载、上传速率，单击展开最近约一分钟的曲线与本次累计用量。

A small desktop network meter for Windows and macOS. No account, server or VPN required.

[查看所有版本与校验值](https://github.com/g95hxfq4gw-arch/NetFloat/releases/latest) · [MIT 许可证](LICENSE)

<img src="docs/mini.png" alt="下载和上传速率" width="250">

<img src="docs/detail.png" alt="实时曲线和累计用量" width="302">

上图为 Windows 界面示例，使用模拟数据。

## 下载与安装

| 平台 | 下载 | 使用方法 |
|---|---|---|
| Windows 10 / 11，.NET Framework 4.8 | [Windows MSI](https://github.com/g95hxfq4gw-arch/NetFloat/releases/latest/download/NetFloat-1.1.0.msi) | 双击安装，打开桌面或开始菜单中的 NetFloat。可在已安装的应用中卸载。 |
| macOS 12 及以上，Apple 芯片和 Intel | [Mac 通用 DMG](https://github.com/g95hxfq4gw-arch/NetFloat/releases/latest/download/NetFloat-macOS-universal.dmg) | 打开磁盘映像，将 NetFloat 拖到 Applications 后启动。右键悬浮窗或使用菜单栏图标退出，再从应用程序中移除。 |
| Windows，已安装 PowerShell 7 | [PowerShell 版 ZIP](https://github.com/g95hxfq4gw-arch/NetFloat/releases/latest/download/NetFloat-PowerShell.zip) | 完整解压，双击 Start.cmd 运行或 Install.cmd 创建快捷方式。 |

Windows 包未经代码签名。Mac 应用使用本地临时签名，未使用 Developer ID，也未经过 Apple 公证。系统或企业策略可能阻止运行。请遵守设备安全策略，可在下方查看源码构建方式。Release 提供 SHA256SUMS.txt。

## 怎么看读数

- 绿色 ↓ 表示下载，紫色 ↑ 表示上传。1 MB/s = 8 Mbps。低读数通常意味着当前传输的数据少，最大带宽需要单独测速。
- 单击展开或收起，按住拖动，右键切换接口、统计单位和置顶状态。Mac 菜单栏也可以找回窗口。
- 采样按实际时间间隔计算。两条曲线共用纵轴并随峰值缩放。切换接口、手动清零或重启会重置累计值。
- Windows 自动模式按接口类型及名称过滤常见虚拟网卡，macOS 自动合计 en 加数字的接口。虚拟化、桥接、多个接口同时在线可能导致重复统计，建议手动选定单个接口。Mac 隧道通常显示为 utun 加数字。
- 统计包含局域网通信。应用仅读取系统网卡计数，不读取数据包内容，不改变代理、路由或 VPN 设置，不上传流量历史。监控某张网卡不会切换出口。

## 从源码构建

Windows 在 64 位 PowerShell 7 中运行，使用系统 .NET Framework 编译器、makecab 和 Windows Installer。

```powershell
./windows/release.ps1
```

macOS 安装 Xcode 或 Command Line Tools 后，在已登录的桌面会话中运行。

```sh
bash macos/build.sh
```

产物在 `dist/`。macOS 构建会检查双架构、计数器、窗口和磁盘映像。Windows 的 `windows/test.ps1` 会实际安装并卸载应用，仅在干净的测试虚拟机内执行。

GitHub Actions 在两端构建及测试，版本标签触发 Release。提交问题时请附系统版本、芯片类型及复现步骤，无需上传 IP 地址或账号信息。
