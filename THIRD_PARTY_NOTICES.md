# 依赖与来源 / Dependencies and provenance

SpokenFlow 使用所在平台的系统接口和所选模型服务。程序包不包含模型权重、Office 或 Java 运行环境。

SpokenFlow uses platform APIs and the selected model service. Packages do not include model weights, Office or a Java runtime.

| 组件 / Component | 使用方式 / Use | 分发情况 / Distribution |
|---|---|---|
| macOS AppKit, Foundation, Accessibility, Core Graphics, Carbon, OSLog | 原生窗口、网络、选区、快捷键及诊断 / Native windows, networking, selections, shortcuts and diagnostics | 由 macOS 提供 / Provided by macOS |
| macOS Natural Language, Security | 语种判断、分句及钥匙串 / Language identification, sentence segmentation and Keychain | 由 macOS 提供 / Provided by macOS |
| Swift, Xcode Command Line Tools | macOS 编译和打包 / macOS build and packaging | 不附带工具链 / Toolchain not bundled |
| .NET Framework 4.8, WinForms, UI Automation, DPAPI, Windows APIs | 系统运行库和接口 / System runtime and APIs | 不附带微软运行库 / Not bundled |
| Microsoft Office native object model | 已安装 Office 提供的 COM 接口 / COM supplied by installed Office | 不附带 Office / Not bundled |
| Scintilla interface | 向已安装 Notepad++ 的控件发送标准消息 / Messages to an installed control | 不附带 Scintilla 源码或二进制 / Not bundled |
| Java Access Bridge | 加载用户系统或 PyCharm JBR 中已有的桥接组件 / Uses an existing bridge | 不附带 JBR、JDK 或桥接 DLL / Not bundled |
| Chat Completions 服务 / Services | 可配置模型接口，默认 DeepSeek / Configurable model endpoint, DeepSeek by default | 不附带模型或服务额度 / No model or service credits bundled |
| GitHub Actions checkout / upload-artifact | 仓库 CI 构建工作流 / CI workflow | 运行时由 Actions 获取，不随程序包分发 / Not bundled in app |

项目自有的图标、飞鸟与红点图案及截图内容采用 [MIT 许可证](LICENSE)。见[素材说明](BRANDING.md)。第三方系统组件和外部服务各自适用原有条款。

The [MIT License](LICENSE) covers the project's own icons, bird and red-dot artwork and screenshot content. See [artwork details](BRANDING.md). Third-party system components and external services remain under their own terms.

## 接口参考 / Primary technical references

- [Microsoft AccessibleObjectFromWindow](https://learn.microsoft.com/en-us/windows/win32/api/oleacc/nf-oleacc-accessibleobjectfromwindow)
- [Microsoft UI Automation text patterns](https://learn.microsoft.com/en-us/dotnet/framework/ui-automation/ui-automation-textpattern-overview)
- [Scintilla documentation](https://scintilla.org/ScintillaDoc.html)
- [Oracle Java Access Bridge API](https://docs.oracle.com/en/java/javase/17/access/java-access-bridge-api.html)
- [JetBrains accessibility](https://www.jetbrains.com/help/pycharm/accessibility.html)
- [DeepSeek API documentation](https://api-docs.deepseek.com/)

这些链接说明所用接口，不表示把第三方文档的许可证套用于本代码，也不构成相关厂商背书。未来引入代码、字体、模型或运行库时，必须补充其来源、版本与许可，不能只在此列一个链接。

References describe APIs, not a transfer of their documentation licenses onto this code or endorsement. Any future bundled third-party code, fonts, models or runtime must have versioned provenance and license notices.
