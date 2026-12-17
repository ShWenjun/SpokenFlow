<p align="center"><img src="assets/SpokenFlow.png" width="88" alt="SpokenFlow speech bubbles"></p>
<h1 align="center">SpokenFlow</h1>
<p align="center"><a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-146B52" alt="MIT License"></a></p>
<p align="center">Translate as you type or select text. See the result in a floating window without leaving your app.</p>
<p align="center"><a href="README.md">简体中文</a> · <strong>English</strong> · <a href="docs/COMPATIBILITY.md">Compatibility</a> · <a href="PRIVACY.md">Privacy</a> · <a href="SUPPORT.md">Support</a></p>

## Download

| Platform | Package | Release and checksum |
| --- | --- | --- |
| **macOS 13+** · Apple Silicon (M series) | [Download DMG](https://github.com/ShWenjun/SpokenFlow/releases/download/macos-v1.0.0-beta.2/SpokenFlow-1.0.0-beta.2-macos-arm64.dmg) | [1.0.0 Beta 2](https://github.com/ShWenjun/SpokenFlow/releases/tag/macos-v1.0.0-beta.2) · [SHA-256](https://github.com/ShWenjun/SpokenFlow/releases/download/macos-v1.0.0-beta.2/SpokenFlow-1.0.0-beta.2-macos-arm64.dmg.sha256) |
| **Windows 10 / 11** · x64 · .NET Framework 4.8 | [Download portable ZIP](https://github.com/ShWenjun/SpokenFlow/releases/download/v0.1.0-alpha.2/SpokenFlow-0.1.0-alpha.2-windows-x64.zip) | [0.1.0 Alpha 2](https://github.com/ShWenjun/SpokenFlow/releases/tag/v0.1.0-alpha.2) · [SHA-256](https://github.com/ShWenjun/SpokenFlow/releases/download/v0.1.0-alpha.2/SHA256SUMS.txt) |

Both builds are prereleases. The Mac app is for Apple Silicon only. It uses an ad hoc signature and has no Apple notarization. The Windows executable is unsigned. Review the [MIT License](LICENSE) and [compatibility notes](docs/COMPATIBILITY.md) before use.

## Typing and selection

Choose any two of **Chinese, English, French, German, Russian, Korean and Japanese**. SpokenFlow uses the same pair for typing and selection and infers the direction from the source. Names, short words and mixed-language passages can be ambiguous.

| macOS · Preview in click mode | macOS · Result in automatic mode |
| :---: | :---: |
| <img src="assets/screenshots/macos-manual.png" width="410" alt="A Chinese selection awaiting a click on Translate"> | <img src="assets/screenshots/macos-panel.png" width="410" alt="English translation with a Copy button"> |

- **Write with your usual input method.** Results stream into a floating window after you pause. A shortcut can replace verified input once the translation is complete.
- **Select text to translate it.** Capture, replacement and undo depend on the target app. Images and scanned pages require separate OCR software.
- **Control when text leaves your Mac.** Click mode lets you revise the preview before pressing Translate. Typing translation can reuse sentences already translated in the current session.

> Online models require your own API key. Translation sends the relevant text to your chosen service and may incur charges. The default is DeepSeek with `deepseek-flash`. Local services compatible with OpenAI Chat Completions are supported. Read about [model setup](docs/PROVIDERS.md) and [data handling](PRIVACY.md).

## macOS

The Mac interface is in Chinese. The labels below match the controls in the app.

1. Download the DMG and the checksum to the same folder. Run `shasum -a 256 -c SpokenFlow-1.0.0-beta.2-macos-arm64.dmg.sha256` there. Open the verified image, drag **SpokenFlow** to Applications, eject the image and launch the installed copy. If macOS cannot verify the developer, review [Apple’s guidance](https://support.apple.com/en-us/102445) and verify that you trust the source.
2. Click **检测兼容性** (Check compatibility). For cross-app capture, allow SpokenFlow under System Settings → Privacy & Security → Accessibility or Device Control & Data Access. Return and run the check using a nonsensitive sample. It shows character counts without calling the model.
3. Enter the endpoint, model and key. Choose two languages and enable **输入翻译** (typing) or **划词双向翻译** (selection). Choose **自动翻译** (automatic) or **点击翻译** (click to translate), then **保存并开启** (Save and enable). Cross-app translation starts paused on each launch. The practice area works without cross-app permission.

<details>
<summary>Settings and practice example</summary>

<p align="center"><img src="assets/screenshots/macos-settings.png" width="624" alt="Settings and practice with an empty API key field and a sample translation"></p>

</details>

<img src="assets/screenshots/macos-bubble.png" width="40" align="left" alt="Bubble in automatic mode">

Click **−** to dock the bubble at a screen edge and stop cross-app capture and automatic requests. Click it to recall the last completed result without resending the text. **Press `⌥⌘B` to find it** or choose **找回悬浮球** in the menu bar or settings. The **×** dismisses just the current result.

[Mac guide in Chinese](macos/README.md) · [Mac privacy details](PRIVACY.md#macos)

## Windows

1. Extract the ZIP and run `SpokenFlow.exe`. The portable app offers seven interface languages and defaults to English.
2. Use **Check compatibility** in the practice area or a nonsensitive document to check the readable scope.
3. Enter your provider and language settings. Select **Save and enable**. Enable selection separately in the floating window.
4. Move or resize the popup and adjust its background and opacity. Collapsing pauses requests. Restoring reads the latest input.

[Windows guide](docs/USAGE.md) · [Languages](docs/LANGUAGES.md) · [Compatibility matrix](docs/COMPATIBILITY.md#windows)

## Shortcuts

| Action | macOS | Windows |
| --- | --- | --- |
| Replace verified input with a completed translation | `⌥⌘E` | `Ctrl+Alt+E` |
| Try to restore the last original | `⌥⌘Z` | `Ctrl+Alt+Z` |
| Read current input / selection | `⌥⌘R` / `⌥⌘S` | `Ctrl+Alt+R` retries the current translation |
| Find the bubble | `⌥⌘B`, configurable | — |
| Enable or pause | Menu bar | `Ctrl+Alt+Space` |

## Troubleshooting

**No response in Word, Excel or Preview?**

On a Mac, expand the bubble and enable selection translation. Select copyable text or cells and press `⌥⌘S`. Protected documents and scans may be unreadable. Office and Preview capture may temporarily copy the selection and attempt to restore the clipboard.

**Permission still missing after a Mac update?**

Check that you launched the copy in Applications. If macOS still associates the permission with an older signature, remove only the old SpokenFlow entry, add the installed copy and click Save and enable again.

**How can I avoid sending a whole draft?**

Inspect the readable scope first. An ordinary field may expose all its contents. On Mac, disable typing translation, enable selection only and use click mode. Pause before handling sensitive text.

## Build from source

Run from the repository root. Builds and offline self-tests need no API key.

**Apple Silicon Mac** · Xcode Command Line Tools

```sh
./macos/build.sh
open artifacts/macos/SpokenFlow.app
# Build and verify the DMG and checksum
./macos/package.sh
```

**Windows** · Windows PowerShell

```powershell
.\build.ps1
.\scripts\test.ps1 -NoBuild
.\artifacts\bin\SpokenFlow.exe
# Create portable and source archives with checksums
.\scripts\package.ps1
```

[Changelog](CHANGELOG.md) · [Development](docs/DEVELOPMENT.md) · [Testing](docs/TESTING.md) · [Contributing](CONTRIBUTING.md) · [Support](SUPPORT.md)

## Open source license

SpokenFlow for Windows and macOS uses the [MIT License](LICENSE). It covers the applications, source code, build scripts, documentation and the project’s own [icons, bird artwork and screenshot content](BRANDING.md) in this version.

Individuals and businesses may use, modify, redistribute, integrate into proprietary products and sell copies. Include the copyright and permission notices in all copies or substantial portions. Model providers set their own terms and prices.

Release packages include MIT starting with Windows 0.1.0 Alpha 2 and macOS 1.0.0 Beta 2. For a historical version, see the license in its tag.
