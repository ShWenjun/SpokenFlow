# 参与贡献 / Contributing

欢迎使用中文或英文提交 Issue 与 Pull Request。项目代码、文档和自有美术素材均采用 [MIT 许可证](LICENSE)。

Issues and pull requests are welcome in Chinese or English. The project’s code, documentation and original artwork use the [MIT License](LICENSE).

## 从小任务开始 / Start small

最需要的贡献是可复现的兼容性报告、无真实用户数据的测试、文档校正，以及修复明确的焦点、替换范围或流式结果问题。大型架构变更、新依赖和新的应用适配，先开 Issue 说明目的和验收范围。

Useful first contributions include reproducible compatibility reports, synthetic tests, documentation corrections and focused fixes. Discuss large redesigns, new dependencies and application adapters before implementation.

1. Fork 或克隆项目，创建工作分支。Fork or clone the repository and create a branch.
2. 使用固定例句验证；不要把真实聊天、密钥或账号配置加入测试。Use synthetic fixtures only.
3. 根据平台执行构建和测试，并检查提交内容。Build, test and check for private data on the affected platform.
   - macOS (Apple Silicon) — `./macos/package.sh`
   - Windows — `build.ps1`, `scripts/test.ps1`, `scripts/check-source.ps1`
4. PR 说明问题、最终行为、如何验证及未覆盖的情况。State the problem, resulting behavior, validation and gaps.
5. 修改用户可见行为时同步更新中文和英文文档；未实测的软件标为待验证。Update both languages and distinguish unverified adapters.

## 界面翻译 / UI translations

Windows 界面文案位于 source/Locales.json，包含 en、zh、fr、de、ru、ko、ja。修改译文时保留资源键、快捷键、数值和首尾空格。先运行离线自测，再切换到对应语言检查按钮、提示和较长文字。报告翻译问题时请区分界面文案与模型生成的译文。

Windows UI strings are in source/Locales.json for en, zh, fr, de, ru, ko and ja. Preserve resource keys, shortcuts, numbers and surrounding spaces. Run offline tests and inspect the affected language in the UI. Distinguish bundled UI wording from model-generated translations when reporting problems.

## 提交权利 / Rights in contributions

向项目提交贡献时，请确认你有权按 [MIT 许可证](LICENSE) 提供所提交的代码、文档和素材。你保留自己的版权。请在提交前核对雇主或第三方的权利，并列明第三方内容的来源、许可和必要声明。

By submitting a contribution for inclusion, you agree to provide it under the [MIT License](LICENSE) and confirm you have the right to do so. You retain your copyright. Check employer and third-party rights before submitting. Identify any third-party content, its source, license and required notices.

若使用 AI 辅助，请说明重要生成部分并自行检查行为、来源和测试；不要提交你无法解释或没有权利提交的内容。If AI assistance is used, disclose substantial generated portions and verify behavior, provenance and tests yourself.

## 兼容性报告 / Compatibility reports

附上系统 / 软件 / 输入法版本、可复现步骤、固定例句、期望范围、实际结果。只用脱敏截图，不附真实对话。读到文字不等于替换、恢复和焦点切换也通过。

Provide versions, steps, a fixed example, expected scope and observed result. Reading alone does not establish safe replacement, restoration or focus behavior.

## 维护方式 / Maintenance

维护者会按复现质量、影响和可验证性审阅，不承诺响应时限。参与者须遵守 [行为准则](CODE_OF_CONDUCT.md)。真实密钥或安全漏洞请按 [SECURITY.md](SECURITY.md) 处理。

Review is based on reproducibility, impact and verifiability, without a promised response time. Follow the conduct and security policies.
