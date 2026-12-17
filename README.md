<p align="center"><img src="assets/SpokenFlow.png" width="88" alt="SpokenFlow 双语对话气泡"></p>
<h1 align="center">SpokenFlow</h1>
<p align="center"><a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-146B52" alt="MIT License"></a></p>
<p align="center">在当前应用里输入或划词，直接在浮窗中查看双向译文。</p>
<p align="center"><strong>简体中文</strong> · <a href="README.en.md">English</a> · <a href="docs/COMPATIBILITY.md">兼容性</a> · <a href="PRIVACY.md">隐私</a> · <a href="SUPPORT.md">问题反馈</a></p>

## 下载

| 平台 | 安装包 | 版本与校验 |
| --- | --- | --- |
| **macOS 13+** · Apple Silicon（M 系列） | [下载 DMG](https://github.com/ShWenjun/SpokenFlow/releases/download/macos-v1.0.0-beta.2/SpokenFlow-1.0.0-beta.2-macos-arm64.dmg) | [1.0.0 Beta 2](https://github.com/ShWenjun/SpokenFlow/releases/tag/macos-v1.0.0-beta.2) · [SHA-256](https://github.com/ShWenjun/SpokenFlow/releases/download/macos-v1.0.0-beta.2/SpokenFlow-1.0.0-beta.2-macos-arm64.dmg.sha256) |
| **Windows 10 / 11** · x64 · .NET Framework 4.8 | [下载便携版 ZIP](https://github.com/ShWenjun/SpokenFlow/releases/download/v0.1.0-alpha.2/SpokenFlow-0.1.0-alpha.2-windows-x64.zip) | [0.1.0 Alpha 2](https://github.com/ShWenjun/SpokenFlow/releases/tag/v0.1.0-alpha.2) · [SHA-256](https://github.com/ShWenjun/SpokenFlow/releases/download/v0.1.0-alpha.2/SHA256SUMS.txt) |

两个平台均为预发布版。Mac 版仅支持 Apple Silicon，采用本地签名，未经 Apple 公证。Windows 版未签名。使用前请查看[MIT 许可证](LICENSE)和[兼容范围](docs/COMPATIBILITY.md)。

## 输入与划词

从**中文、英语、法语、德语、俄语、韩语、日语**中任选两种。输入和划词共用这对语言，程序根据文字判断方向。短词、人名和混合语言可能判断不准。

| macOS · 手动模式预览原文 | macOS · 自动模式显示译文 |
| :---: | :---: |
| <img src="assets/screenshots/macos-manual.png" width="410" alt="手动模式预览选中的中文，点击翻译才发送"> | <img src="assets/screenshots/macos-panel.png" width="410" alt="自动模式展示英文译文，可复制"> |

- **边写边译**　保留原有输入法，停笔后在浮窗查看流式结果。确认原文仍匹配后，可以用快捷键替换输入。
- **划词翻译**　在支持的应用里选择文字即可查看或预览。能否读取、替换和恢复，取决于目标应用。暂不提供 OCR。
- **控制请求次数**　Mac 上选择「点击翻译」，可反复修改原文，点浮窗「翻译」才会提交。输入翻译会复用当前会话中已经译过的句子。

> 使用在线模型需自备 API Key。翻译时，相关文字会发送到你选择的服务，可能产生费用。默认服务是 DeepSeek，预设模型为 `deepseek-flash`，也支持兼容 OpenAI Chat Completions 的本机服务。请先了解[模型配置](docs/PROVIDERS.md)和[数据如何处理](PRIVACY.md)。

## macOS

1. 打开 DMG，将 **SpokenFlow** 拖入「应用程序」，推出磁盘映像，从「应用程序」启动。若 macOS 无法验证开发者，请先核对下载来源和校验值，再参考 [Apple 的打开指引](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)。
2. 点击「检测兼容性」。如需跨应用翻译，请在「系统设置 → 隐私与安全」的「辅助功能」或「设备控制和数据访问」中允许 SpokenFlow。返回应用再次检测，用示例文字核对可读取的字符数。检测不会调用模型。
3. 填写服务地址、模型和密钥，选择语言，勾选输入或划词，选择自动或点击翻译，然后点「保存并开启」。每次启动默认暂停。只使用内置练习区时，无需跨应用权限。

<details>
<summary>查看设置与练习区截图</summary>

<p align="center"><img src="assets/screenshots/macos-settings.png" width="624" alt="SpokenFlow 设置与练习区，API Key 留空，使用示例译文"></p>

</details>

<img src="assets/screenshots/macos-bubble.png" width="40" align="left" alt="自动模式悬浮球">

点「−」可收起为贴边悬浮球。收起时停止跨应用读取和自动请求，单击展开只恢复上次完成的译文。**找不到时按 `⌥⌘B`**，或用菜单栏和设置页的「找回悬浮球」。点「×」只关闭本次结果。

[安装、权限与 Office 划词指南](macos/README.md) · [Mac 数据处理](PRIVACY.md#macos)

## Windows

1. 解压 ZIP，运行 `SpokenFlow.exe`。程序为便携版。界面支持七种语言，首次启动为英语。
2. 选择 **Check compatibility**，在练习框或无敏感信息的文档里检查读取范围。
3. 填写服务和语言设置，点击 **Save and enable**。划词需在浮窗中单独开启。
4. 拖动或缩放浮窗，按需调整背景和透明度。收起时暂停请求，展开时重新读取最新输入。

[Windows 使用指南](docs/USAGE.md) · [语言设置](docs/LANGUAGES.md) · [兼容性矩阵](docs/COMPATIBILITY.md#windows)

## 常用快捷键

| 操作 | macOS | Windows |
| --- | --- | --- |
| 用完整译文替换已核对的输入 | `⌥⌘E` | `Ctrl+Alt+E` |
| 尝试恢复上次替换的原文 | `⌥⌘Z` | `Ctrl+Alt+Z` |
| 读取当前输入 / 选区 | `⌥⌘R` / `⌥⌘S` | `Ctrl+Alt+R` 重试当前翻译 |
| 找回悬浮球 | `⌥⌘B`，可改键 | — |
| 开启或暂停 | 菜单栏 | `Ctrl+Alt+Space` |

## 常见问题

**在 Word、Excel 或「预览」里划词没反应？**

Mac 上先展开悬浮球，确认已开启「划词双向翻译」。选择可复制的文字或单元格后按 `⌥⌘S`。受保护文档和扫描图片可能无法读取。Office 和「预览」中可能临时复制选区，并尝试恢复剪贴板。

**Mac 更新后，权限已开仍提示授权？**

确认打开的是「应用程序」里的版本。若旧签名的权限记录失效，在对应权限列表移除旧的 SpokenFlow，重新添加当前应用，再点「保存并开启」。

**怎样避免误发文档？**

先用检测模式确认读取范围。普通输入框可能整段读取。Mac 可关闭「输入翻译」，只开启划词并选择「点击翻译」。处理敏感内容前请暂停。

## 从源码构建

从仓库根目录运行。构建和离线自测无需 API Key。

**Apple Silicon Mac** · 安装 Xcode Command Line Tools

```sh
./macos/build.sh
open artifacts/macos/SpokenFlow.app
# 构建并验证 DMG 和 SHA-256
./macos/package.sh
```

**Windows** · Windows PowerShell

```powershell
.\build.ps1
.\scripts\test.ps1 -NoBuild
.\artifacts\bin\SpokenFlow.exe
# 生成便携包、源码包和 SHA-256
.\scripts\package.ps1
```

[更新记录](CHANGELOG.md) · [开发指南](docs/DEVELOPMENT.md) · [测试说明](docs/TESTING.md) · [贡献指南](CONTRIBUTING.md) · [报告问题](SUPPORT.md)

## 开源许可

Windows 和 macOS 版本均采用 [MIT 许可证](LICENSE)。许可覆盖本版本的程序、源码、构建脚本、文档，以及项目自有的[图标、飞鸟标识和截图内容](BRANDING.md)。

允许个人和企业使用、修改、分发、闭源集成和销售。分发副本或实质性部分时，须保留版权与许可声明。外部模型服务按各自的条款和价格提供。

自 Windows 0.1.0 Alpha 2、macOS 1.0.0 Beta 2 起，发布包随附 MIT 许可证。查看历史版本时，请参阅相应标签中的许可文件。
