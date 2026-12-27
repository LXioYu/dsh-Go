# DSH Go · chroot 版

这是 [ccch1mneyyy/dsh-go](https://github.com/ccch1mneyyy/dsh-go) 的 chroot 分支发布版：Android 端**只通过 chroot 启动本机引擎**（需要已 Root 的手机）。

本仓库只做两件事：把上游代码同步下来，按 chroot 的方式打包装到手机上，并带上下面这些改动。这个 README 只记录本仓库相对上游做过的改动。

## 自动构建

推送/合并到 `chroot` 分支后，GitHub Actions 会自动构建并发布：

- 工作流：`.github/workflows/chroot-release.yml`（`Chroot Release APK`）
- 触发：每 30 分钟（每小时 07 分、37 分）自动同步上游 `main` 并合并进 `chroot`，有变化就重新构建；也可以手动 `gh workflow run chroot-release.yml` 立即构建
- 产物：Release `chroot-v<版本>-<构建号>`，包含 `dsh-go-<版本>-chroot-arm64.apk`、`SHA256SUMS`、`update.json`（应用内更新用）
- 应用内「检查更新」读的就是这条 Release，所以不需要再手动装 APK

## 改动内容

**1. 不打扰模式：选中的通道默认「保持」，打开 App 自动重连**

- 在「不打扰模式」里选中一个通道（Root / Shizuku / Sui / 自连 ADB）后，它默认保持；之后每次打开 App、重启手机都会自动重连，不必再手动点连接。
- 只有把「保持」开关关掉，或把通道切到关闭，才停止自动重连。
- 「保持」开着时断开，会自动重新连上。
- 使用条件一栏的文案也改了：Root 时写明锁屏也能用；重启后提示「锁屏或亮屏时会重新连上」。

**2. Root 通道下，锁屏也能用不打扰模式**

- 锁屏期间，后台屏的任务照常执行，熄屏不再中断；锁屏不再把后台屏拦住。
- 主屏（真实屏幕）和屏幕接力仍按原规则在锁屏时拒绝，不会动你的真屏幕。
- 非 Root 通道（Shizuku / 自连 ADB）行为不变：锁屏即停。

**3. Android Shell：选中的通道自动连接**

- 打开 App 时自动连上次选好的通道（Root、Shizuku）。
- 连接失败不会循环重试，下次打开 App 再试；Android Shell 页面打开时也会补一次连接。
- ADB 需要手输端口，保持手动。

**4. 其他**

- 六种语言（简体中文 / English / 日本語 / 한국어 / Русский / Español）的对应文案同步更新。
- 新增对应的自动化测试。
