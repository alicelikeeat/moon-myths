# Pure

逐段读懂哲学经典：至高动画、形式化公式、历代注疏，以及和全世界的读者一起讨论每一段。免费开源。

- **网页版**：<https://alicelikeeat.github.io/moon-myths/>（书库、阅读、至高动画、全球讨论）
- **iPhone 版**：在 AltStore / SideStore 里添加源 `https://alicelikeeat.github.io/moon-myths/altstore.json`，或到 [Releases](https://github.com/alicelikeeat/moon-myths/releases/latest) 下载 IPA 自签安装（iOS 26）
- **安卓版**：暂停发布中。安卓外壳的代码和签名密钥都还在，恢复方法见 `.github/workflows/android.yml` 开头
- **全球讨论**：基于 [Nostr](https://nostr.com) 公开网络（NIP-22 评论），App 与网页互通，不经过任何自有服务器
- **许可**：代码以 MIT 许可开源；原典均为公有领域文本

用 SwiftUI 动画把哲学经典的模型可视化的 iOS App。

按“人物 → 书籍 → 章节”浏览。每章一页：核心观点、数学化公式、一段动画和要点。动画中的圆和方框都使用 iOS 26 原生 Liquid Glass，背景可在“外观”里自定义（内置样式、相册照片、暗度）。

| 人物 | 书籍 | 章节 |
| --- | --- | --- |
| 康德 | 《纯粹理性批判》 | 24 |
| 黑格尔 | 《精神现象学》 | 6 |
| 黑格尔 | 《逻辑学》 | 5 |
| 罗素 | 《论指称》 | 2 |
| 罗素 | 《数学原理》 | 3 |
| 罗素 | 《哲学问题》 | 3 |

## 构建

App 代码有改动并推送到 `main` 时，GitHub Actions 自动编译并在 Releases 发布 `Pure-vX.Y-unsigned.ipa`。版本号每次发布自动加 0.1（从 v1.1 开始）；要跳大版本，把 `VERSION` 文件改成例如 `2.0`。需要自行签名后安装（TrollStore、AltStore、Sideloadly 等）。

安卓版 `Pure-vX.Y.apk` 目前暂停发布（Release 里只有 IPA），恢复时在仓库 Variables 里加 `RELEASE_ANDROID = true`，并把 `web/js/app.js` 的 `ANDROID_DOWNLOAD` 改回 `true`。`android/` 下是一个只装网页版的轻量外壳（WebView），构建时把 `web/` 和 texts / anims / comments / plain 一起打包进去，见 `.github/workflows/android.yml`。改动安卓壳或网页的 PR 也会编译一次 APK，放在那次运行的 Artifacts 里。安卓版的固定签名密钥由 `android-keygen.yml` 生成一次，用 secret `ANDROID_KEYSTORE_PASSWORD` 加密后存成 `android/signing/pure.keystore.enc`，之后的 APK 都用它签名，可以直接覆盖安装。

最低 iOS 26。界面全部使用 Liquid Glass（`glassEffect`、`GlassEffectContainer`、`.glass` 按钮），动画也用玻璃质感绘制；图标为纯白玻璃设计。
