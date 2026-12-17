# 发布流程 / Release procedure

## 中文

发布由项目维护者执行。构建和打包脚本只生成本地文件，不创建仓库或上传 Release。核对两端安装包内的 MIT 许可文本、版权声明和第三方声明。保留历史版本的原始附件和标签。

### macOS

1. 核对 `macos/Info.plist` 的 `SpokenFlowReleaseVersion`、更新记录和标签。此版为 `1.0.0-beta.2`，标签为 `macos-v1.0.0-beta.2`。Windows 版本号单独维护。
2. 对拟发布的源码提交运行仓库检查。在已安装 Xcode Command Line Tools 的 Apple Silicon Mac 上，从干净的源码目录运行 `./macos/package.sh`。脚本会构建、本地签名并自测，随后只读挂载 DMG，检查 arm64 架构、签名、声明文件和应用程序目录链接，再从镜像运行自测。
3. 在 `artifacts/macos/` 中运行 `shasum -a 256 -c SpokenFlow-1.0.0-beta.2-macos-arm64.dmg.sha256`。检查安装包和源码不含密钥、个人设置或私人截图。
4. 为通过检查的提交打标签。创建 GitHub 预发布版，附上 `SpokenFlow-1.0.0-beta.2-macos-arm64.dmg` 和同名的 `.dmg.sha256` 校验文件。在同一发布页提供该标签的完整源码，确认解压后可重新构建。发布说明注明系统要求、此版使用本地签名且未经 Apple 公证、跨应用授权步骤及已知限制。发布后核对中英文 README 链接和下载文件。

### Windows

1. 核对 `VERSION`、`source/AssemblyInfo.cs`、`source/app.manifest` 和更新记录。此版为 `0.1.0-alpha.2`，程序集和清单版本为 `0.1.0.2`，标签为 `v0.1.0-alpha.2`。
2. 确认许可和文档的最终文本，并核对仓库所有者、版本地址和下载文件名。
3. 对待发布的源码提交运行 CI。不要使用尚未通过检查的提交制作版本标签。
4. 运行 scripts/package.ps1，检查生成的程序包、源码包与 SHA-256。源码包应能在独立目录中重新构建并通过自测。
5. 核对包内文件，不包含用户配置、密钥、私人截图或无关文件。检查解压后的许可及声明文件。
6. 创建与源码提交对应的版本标签。早期版本使用 GitHub pre-release，并上传程序包、对应源码包和 SHA256SUMS.txt。
7. 使用 [RELEASE_NOTES.md](RELEASE_NOTES.md) 填写发布说明。发布后确认 README 的下载链接和所有附件可访问。

仓库设置应按实际维护需要配置私密漏洞报告、分支审阅规则和可用的密钥保护功能。账号和访问令牌不写入项目文件。

## English

The maintainer performs releases. Local scripts build and package files without creating a repository or publishing a release. Verify the bundled MIT license, copyright and third-party notices on both platforms. Preserve existing release assets and tags.

### macOS

1. Match `SpokenFlowReleaseVersion` in `macos/Info.plist` to the changelog and tag. This build uses `1.0.0-beta.2` and tag `macos-v1.0.0-beta.2`. Windows versions are tracked separately.
2. Run repository checks on the intended source commit. From a clean copy on an Apple Silicon Mac with Xcode Command Line Tools, run `./macos/package.sh`. The script builds, signs locally and runs offline tests. It mounts the DMG read-only, verifies the arm64 architecture, signature, notices and Applications link, then repeats the tests from the image.
3. In `artifacts/macos/`, run `shasum -a 256 -c SpokenFlow-1.0.0-beta.2-macos-arm64.dmg.sha256`. Check the image and source for secrets, personal settings and private screenshots.
4. Tag the verified commit. Create a GitHub prerelease with `SpokenFlow-1.0.0-beta.2-macos-arm64.dmg` and its `.dmg.sha256` checksum. Provide the complete tagged source on the same release page and verify a rebuild from the extracted archive. Document system requirements, ad hoc signing, lack of Apple notarization, cross-app permissions and known limitations. Verify both README files’ links and the published downloads.

### Windows

1. Check `VERSION`, `source/AssemblyInfo.cs`, `source/app.manifest` and the changelog. Release `0.1.0-alpha.2` uses assembly and manifest version `0.1.0.2` and tag `v0.1.0-alpha.2`.
2. Approve the final documentation and terms. Verify the repository owner, release URL and asset names.
3. Run CI against the exact source commit to be released.
4. Run scripts/package.ps1. Verify binary/source archives and checksums, then rebuild and test from the extracted source archive.
5. Exclude settings, credentials, private screenshots and unrelated files. Retain licensing and attribution documents.
6. Tag the verified source commit. Publish early versions as GitHub prereleases with both archives and SHA256SUMS.txt.
7. Use [RELEASE_NOTES.md](RELEASE_NOTES.md) for the release description. After publication, verify the README download links and all release assets.

Configure private vulnerability reporting, review rules and available credential protections according to maintenance needs. Keep account credentials and access tokens outside the project.
