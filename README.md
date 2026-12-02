<h1 align="center">NekoNotch</h1>

<p align="center"><img src="docs/images/icon.png" alt="NekoNotch 图标" width="128"></p>

<p align="center">简体中文 · <a href="README.en.md">English</a></p>

<p align="center">
  <b>让 Mac 的刘海多一点生气，也多一点用处。</b><br>
  一只随 CPU 负载奔跑、伴着音乐唱歌的钢琴猫。<br>
  一个集系统监测、通知、AI 用量统计和应用混音器于一体的桌面工具。
</p>

<p align="center"><img src="docs/images/notch-hero.gif" alt="收起的刘海：钢琴猫从空闲加速，经感叹号和加速圈进入跃迁，急停后播放媒体" width="612"></p>

---

NekoNotch 基于 [Boring Notch](https://github.com/TheBoredTeam/boring.notch) v2.8-rc.2 开发，现为独立项目。音乐播放、日历、文件暂存区等继承自上游的功能，详见 [README.upstream.md](README.upstream.md)。

## 下载与安装

**系统要求：macOS 14 及以上。**

### 首次安装

1. 前往 [Releases](https://github.com/1zumiii/NekoNotch/releases) 下载最新版本，解压后将 `NekoNotch.app` 移至“应用程序”文件夹。
2. NekoNotch 尚未经过 Apple 公证。若系统阻止打开，请尝试在 Finder 中右键选择“打开”，或在终端执行：

   ```bash
   xattr -dr com.apple.quarantine /Applications/NekoNotch.app
   ```

3. 根据所需功能授予相应权限，详见下文“权限”一节。

### 更新

发现新版本时，菜单栏菜单及设置中的“关于”页面会提供下载入口。NekoNotch 不会自动下载或安装更新。

更新时直接替换“应用程序”文件夹中的旧版本即可。自 1.1.1 起，发布版采用固定证书签名，更新后无须重新授权。

从 1.1.0 升级，或在自行编译的版本与发布版之间切换时，可能需要重新授予权限。若已授权的功能无法正常使用，请在系统设置中移除对应权限列表里的 NekoNotch，再重新添加。

## 功能

### 钢琴猫

住在刘海里的像素钢琴猫，随着 Mac 的运行状态改变自己的步伐。

<div align="center">
<table>
  <tr>
    <td align="center"><img src="docs/images/cat-speedup.gif" alt="钢琴猫：从空闲加速到跃迁之前的最高速度" width="306"><br>加速</td>
    <td align="center"><img src="docs/images/cat-warp-in.gif" alt="钢琴猫：从中等负载进入跃迁，感叹号闪烁后穿过蓝色加速圈" width="306"><br>进入跃迁</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/images/cat-brake.gif" alt="钢琴猫：负载回落到中等，从跃迁后仰急停，星星分三次滑停" width="306"><br>退出跃迁（急停）</td>
    <td align="center"><img src="docs/images/cat-singing.gif" alt="钢琴猫：播放媒体时唱歌" width="306"><br>播放媒体</td>
  </tr>
</table>
</div>

- **随负载加速**：CPU 负载越高，钢琴猫跑得越快。达到设定阈值时进入跃迁状态，负载回落后急停并恢复奔跑。
- **动态星空**：多层景深的星空，伴随闪烁的星星与偶尔划过的流星。
- **伴乐而行**：播放音乐时，钢琴猫可以替代传统音频波形，伴随彩色音符奔跑。音符数量也可随音量变化。
- **通知陪伴**：收到通知时，钢琴猫会出现在通知图标旁。
- **菜单避让**：当刘海遮挡应用菜单时，将指针移至遮挡区域即可让出菜单，操作结束后自动恢复。
- **自由定制**：独立调整钢琴猫与星空的速度，自定义跃迁阈值及音符效果，并在设置中预览不同动画状态。

<p align="center"><img src="docs/images/menu-avoidance.gif" alt="指针移到星空翼上时，星空翼收起，露出被盖住的 Help 菜单" width="420"><br>菜单避让</p>

动画采用轻量化设计，在丰富视觉效果的同时尽量减少资源占用。

### 系统监测

悬停或点击钢琴猫，即可了解 Mac 当前的运行状态。

<p align="center"><img src="docs/images/screenshot-system-monitor.png" alt="系统监测面板" width="602"></p>

- 实时查看 CPU、内存及网络用量，支持点击展开详细信息。
- 展示最近 60 秒的用量趋势，打开面板即可查看，无须等待。
- 查看存储空间、电池健康度、循环次数及温度。
- 查看高耗电应用，快速了解系统资源消耗情况。

网络流量仅统计 Wi-Fi 和以太网接口，避免重复计算 VPN 流量。系统监测入口可在设置中关闭。

### 通知

让通知融入刘海，减少系统通知横幅对桌面的干扰。

<p align="center"><img src="docs/images/notification.gif" alt="收到通知时，刘海自动展开，停留后收起" width="425"></p>

- **通知接管**：收到通知时自动展开刘海，支持自定义停留时间。
- **独立通知展示**：启用通知数据库读取后，即使关闭应用的系统通知横幅，也能在刘海中接收通知。
- **优先提醒**：时间敏感及紧急通知带有动态彩虹描边，并延长展示时间。
- **应用规则**：自由选择需要接管的应用，也可将指定应用设为仅显示通知图标。
- **全屏适配**：刘海隐藏时，通知正文以滚动文字的形式展示。
- **通知交互**：点击来自系统横幅的通知，直接跳转至对应会话或内容。
- **通知历史**：在独立标签页中查看和管理最近 50 条通知。
- **专注模式**：默认遵循系统专注模式的通知策略，也可自定义展示行为。

目前暂不支持识别按计划自动开启的专注模式。通知设置中提供服务状态、测试通知及重启入口。

<div align="center">
<table>
  <tr>
    <td align="center"><img src="docs/images/notification-time-sensitive.gif" alt="时间敏感通知的旋转彩虹描边" width="424"><br>时间敏感通知</td>
    <td align="center"><img src="docs/images/notification-full-screen.gif" alt="全屏时，通知正文在刘海下方滚动" width="315"><br>全屏时的滚动通知</td>
  </tr>
</table>
</div>

<p align="center"><img src="docs/images/screenshot-notifications.png" alt="通知标签页" width="602"><br>通知标签页</p>

### 仪表盘与 AI 用量

将常用信息集中在刘海中，打造自己的仪表盘。

<p align="center"><img src="docs/images/screenshot-dashboard.png" alt="仪表盘：Claude 额度与 AI 用量热力图" width="602"></p>

- **自由布局**：基于网格自由调整卡片的位置与尺寸。
- **额度监测**：查看 Claude 和 Codex 的额度使用情况，支持在 Claude 的 App 与 CLI 账户之间切换。
- **AGY 上下文监测**：额度卡的 AGY 页签显示最新一个 Antigravity 会话的上下文占用、所用模型和压缩次数。
- **AI 用量统计**：汇总 Claude、Codex 和 Antigravity（AGY）的 Token 用量，通过热力图直观展示每日使用趋势。
- **用量筛选**：点击图例查看指定服务的用量，悬停于热力图查看每日用量及各服务的占比。

热力图的颜色代表当天用量最高的服务，颜色深浅反映总用量。

Token 统计包含缓存用量，自动去除重复记录，并在删除会话记录后保留已统计的历史数据。统计仅覆盖本机可读取的会话，日期以 UTC 为准。

额度采集与配置方法见 [采集脚本说明](scripts/AI_USAGE.md)。

### 应用混音器

让每个应用拥有独立的音量控制，不必再为单个应用反复调整系统音量。

<p align="center"><img src="docs/images/screenshot-mixer.png" alt="混音器" width="602"></p>

- **独立音量控制**：支持应用音量、静音、独奏、左右声道平衡及单声道。
- **独立音频路由**：为不同应用指定输出设备。设备断开时自动切换至系统默认设备，重新连接后恢复原有设置。
- **输入与输出管理**：统一管理系统音频输出和麦克风输入。
- **音频场景**：自动记忆各应用的音频设置，支持保存场景并一键恢复。
- **实时电平**：直观展示各应用的音频电平，仅在混音器页面可见时进行计算。

应用混音器需要 macOS 14.2 或更高版本。

### 更多功能

**剪贴板历史**

在暂存区中查看、复制或删除最近 20 条文本剪贴板记录。记录仅保存在内存中，自动排除密码管理器等应用标记为保密的内容。

**电池提醒**

支持自定义多级低电量提醒，并在刘海下方显示动态电量线。充电时伴有流光效果，低电量时以红色光晕提醒。

<div align="center">
<table>
  <tr>
    <td align="center"><img src="docs/images/battery-charging.gif" alt="充电时，电量线上有光扫过" width="306"><br>充电时的电量线</td>
    <td align="center"><img src="docs/images/battery-low.png" alt="低电量时，电量线显示红色光晕" width="306"><br>低电量时的红色光晕</td>
  </tr>
</table>
</div>

**炫彩波形**

为音乐播放添加动态炫彩波形，支持自定义颜色变化速度。

<p align="center"><img src="docs/images/waveform.gif" alt="播放音乐时，专辑封面旁的炫彩波形" width="272"><br>炫彩波形</p>

**简体中文**

提供简体中文界面，所有新增功能均已完成本地化。

## 权限

根据启用的功能，NekoNotch 可能需要以下系统权限。

| 权限 | 用途 |
| --- | --- |
| 辅助功能 | 接管系统通知横幅 |
| 完全磁盘访问 | 读取通知数据库及专注模式状态 |
| 系统音频录制 | 独立应用音量控制及实时音频电平 |
| 日历、提醒事项、相机等 | Boring Notch 的原有功能 |

## 隐私

- 通知历史及剪贴板记录仅保存在内存中，退出应用后自动清除。
- AI 额度与用量通过本机采集脚本获取，NekoNotch 不上传相关数据。
- 应用通过 GitHub API 检查版本更新，默认每天最多检查一次，可在“关于”页面关闭。

## 从源码编译

**构建要求：macOS 15.6 及以上，Xcode 26 及以上。**

克隆仓库并使用 Xcode 打开项目，即可构建和运行。

默认构建使用 ad-hoc 签名，重新编译后可能需要重新授予辅助功能、完全磁盘访问等权限。

### 固定签名

如需在重新编译后保留已授予的权限，可使用固定的代码签名证书，自签名证书亦可。

在“钥匙串访问”中创建证书，并通过 `Configuration/LocalSigning.xcconfig` 配置签名信息。该文件仅用于本地构建，已加入 `.gitignore`。

```
CODE_SIGN_IDENTITY = <证书名称或 SHA-1>
CODE_SIGN_IDENTITY[sdk=macosx*] = <证书名称或 SHA-1>
CODE_SIGN_STYLE = Manual
DEVELOPMENT_TEAM =
```

应用与 XPC 助手使用相同的签名证书，以便 macOS 在重新构建后保留已有授权。

## 参与开发

欢迎提交 Issue 和 Pull Request。

各版本的更新内容见 [CHANGELOG.md](CHANGELOG.md)。

## 致谢

感谢 [Boring Notch](https://github.com/TheBoredTeam/boring.notch) 及其贡献者为本项目奠定的基础。

同时感谢 [MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)、[NotchDrop](https://github.com/Lakr233/NotchDrop) 等依赖的作者，以及图标设计者 [@maxtron95](https://github.com/maxtron95)。

## 许可证

NekoNotch 沿用上游项目的 GPL-3.0 许可证。

详见 [LICENSE](LICENSE) 和 [THIRD_PARTY_LICENSES](THIRD_PARTY_LICENSES)。
