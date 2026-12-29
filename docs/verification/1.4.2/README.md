# 顺手记 1.4.2（12）· Android 打包与验证

2026-12-29 · [应用介绍](../../../README.md) · [使用手册](../../guide.md) · [开发说明](../../development.md)

本版取消与百度网盘的对接，移除了设置页百度卡片、授权与直传代码、专用构建脚本、Android/iOS 原生回调配置以及直接依赖 `crypto` 和 `http`（仍作为间接依赖保留在锁文件中）。应用保留本地自动与手动备份、WebDAV 直传、系统文件分享以及 1.4.1 的明细筛选布局。

## 安装包

[顺手记 1.4.2 APK（本机）](../../../artifacts/shunshou-ledger-1.4.2.apk) · [APK 校验记录](apk.txt)

| 项目 | 核验结果 |
|---|---|
| 版本、包名 | `1.4.2+12` · `com.shunshou.shunshou_ledger` |
| 大小 | 57,715,800 字节（55.04 MiB） |
| SHA-256 | `9ca5464f3736b23a5d475e2755aa515c2258949c20c2bcd3e1dac02282d786b3` |
| 兼容性 | min API 24，target API 36；`arm64-v8a`、`armeabi-v7a`、`x86_64` |
| 安装与权限 | APK v2 验签、ZIP 完整性、16 KiB ZIP 及 6 个 64 位原生库页对齐通过。证书和权限与 1.4.0、1.4.1 相同。 |
| 内容 | 8 项随包资源与源码逐字节一致。清单、DEX 和三种 ABI 的 `libapp.so` 均无百度网盘登录、回调或夸克占位文案，保留本地备份、WebDAV、系统分享和明细筛选文案。 |

在 Windows 上使用 Flutter 3.47.8、Dart 3.13.7 和 Android SDK 36 执行 `flutter build apk --release --no-pub`。沿用本机调试证书，非商店分发签名。APK 未入库；已存档的 1.4.0 和 1.4.1 APK 内容不变。`file_picker` 的 Kotlin 插件兼容性提示没有阻止构建。

## 自动测试

最终回归从 `2026-12-29T19:02:14+08:00` 开始。`dart format` 检查 97 个 Dart 文件，无需改写；`flutter analyze --no-pub` 无问题。

| 检查 | 结果 |
|---|---|
| 默认套件 | 38 个文件，264 项通过 |
| 扩展验收 | 9 个文件，864 项通过 |
| Flutter 合计 | **1,128 项通过，0 失败，0 跳过**；退出码 0 |
| [用户验收用例](../../用户体验验收/README.md) | 1,220 项中 1,139 项通过，81 项待人工确认。报告状态码 2，未全部签收。 |

原生混合测试中的三项非百度检查已迁入 [platform_backup_test.dart](../../../test/platform_backup_test.dart)（WebDAV 安全存储 `resetOnError=false` 及原异常透传、Android 硬件键盘聚焦与通用分享/另存及 `FileProvider`、iOS 基础钥匙串权限及场景代理注册）；跨日挂起上传字节级核对和失焦前挂起凭据读取已迁为纯 WebDAV 测试留在 [backup_controller_test.dart](../../../test/backup_controller_test.dart)；小屏展开七份自动备份记录后滚动查看 WebDAV 与分享的检查保留在 [backup_page_test.dart](../../../test/backup_page_test.dart)。

[输入摘要清单](inputs.sha256)记录测试、原生工程和构建所用的 182 项工作区文件。验收脚本的 Dart、资源及依赖输入指纹为 `d5f160d0d78bda3fbc0d4c042cd07315cf6e88bc5b30ef701d039f18d290ac53`。两种摘要都按原始文件字节计算，换行符变化也会改变摘要。

## 验证范围

本次未安装 APK、未更新 MuMu、未推送或发布 GitHub Release，也未在 macOS/Xcode 上构建 iOS。历史上的百度模拟验证记录和旧版 APK 保留作存档，不再代表当前应用功能。
