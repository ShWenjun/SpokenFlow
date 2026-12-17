# Changelog / 更新记录

## macOS 1.0.0-beta.2 · Windows 0.1.0-alpha.2

### 中文

- 两个平台的项目自有代码、文档、图标、飞鸟与红点标识及截图统一采用 [MIT 许可证](LICENSE)。允许商用、修改、销售和闭源再分发。复制或分发软件及其重要部分时，请保留版权和许可声明。
- 两个平台重新打包并随附 MIT 许可文本。历史版本保留各自随附的许可文件。

### English

- The [MIT License](LICENSE) now covers the project's own code, documentation, icons, bird and red-dot mark, and screenshots on both platforms. Commercial use, modification, sale and closed-source redistribution are permitted. Keep the copyright and permission notices in all copies or substantial portions.
- Both platforms ship updated packages with the MIT license text. Earlier releases retain the license files they shipped with.

## macOS 1.0.0-beta.1

### 中文

首个 macOS 测试版。面向 Apple Silicon 和 macOS 13 及以上版本，使用 Swift 与 AppKit 构建，界面为中文。Windows 版本号和程序保持不变。

- 输入和划词共用七选二的语言设置，可在自动翻译和点击翻译之间切换。输入翻译复用会话内已完成的句子。
- 支持读取普通输入框的文字，并尝试获取 Word、Excel、PowerPoint 和「预览」的选区。读取能力因应用及文档权限而异。
- 独立的贴边悬浮球、菜单栏控制和可改键的 `⌥⌘B` 找回。收起停止跨应用读取，展开可复制上次译文。
- 使用钥匙串保存密钥。DMG 内应用仅作本地签名，未获 Apple 公证。[安装和权限说明](macos/README.md)

### English

First macOS beta for Apple Silicon running macOS 13 or later. Built with Swift and AppKit, with a Chinese interface. The Windows app and version are unchanged.

- Choose two of seven languages, switch between automatic and click-to-translate, and reuse completed sentences in the current typing session.
- Read supported fields and try selection capture in Word, Excel, PowerPoint and Preview. App versions and document protection can limit access.
- Dock the bubble at either screen edge, use menu bar controls or recall it with a configurable `⌥⌘B`. Collapsing stops cross-app capture. Reopening lets you copy the last result.
- Store keys in Keychain. The app in the DMG is ad hoc signed and has no Apple notarization. [Setup and permissions](README.en.md#macos)

## 0.1.0-alpha.1

### 中文

早期预览版，面向 Windows 10/11 x64。

- 输入框文字确认后自动翻译，支持流式显示、结果缓存和过期结果失效。
- 中文、英语、法语、德语、俄语、韩语和日语可任选两种双向互译。输入和划词共用语言设置。
- 七种界面语言，默认英语，语言列表使用各自的名称。
- 支持自定义 Chat Completions 服务地址、模型及密钥，默认连接 DeepSeek。
- 翻译浮窗可拖动、缩放、滚动，并可调整透明度和背景。最小化时暂停请求，恢复时重新读取当前文字。
- 快捷键替换已核对的输入范围，并可尝试恢复原文。
- 划词结果显示在可复制的临时浮窗中。辅助功能读取失败时，可使用选区复制补救。

微信和豆包桌面端不支持，其他软件的验证程度见[兼容性](docs/COMPATIBILITY.md)。程序未签名，不提供 OCR。模型输出和界面译文仍可能存在错误。

### English

Early preview for Windows 10/11 x64.

- Translate committed input with streaming output, result caching and stale-result rejection.
- Choose two of seven languages for bidirectional translation, shared by typing and selection modes.
- Seven UI languages, English by default, with native language names.
- Configurable Chat Completions endpoint, model and key. DeepSeek is the default.
- Movable, resizable, scrollable popup with opacity and background controls. Collapsing pauses requests; restoring captures current text.
- Shortcuts to replace verified input and attempt restoration.
- Copyable selection popup with an optional clipboard fallback when accessibility capture fails.

WeChat and Doubao desktop applications are unsupported. See [compatibility](docs/COMPATIBILITY.md) for other applications. The binary is unsigned and OCR is unavailable. Model output and UI translations may contain errors.
