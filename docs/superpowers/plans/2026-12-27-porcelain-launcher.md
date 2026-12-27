# 蓝瓷手账启动图标 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将已选的 B 稿用于顺手记 Android 和 iOS 桌面图标。

**Architecture:** 用同一张 1024 × 1024 的无透明通道原图生成两端位图。Android 8.0 及以上以矢量前景配蓝底，由启动器裁切；Android 7.x 保留旧图标圆角蒙版。iOS 沿用原 AppIcon 资源清单与系统蒙版。

**Tech Stack:** PNG、Android VectorDrawable、iOS Asset Catalog、Pillow、Flutter 3.47.8、Android SDK 36。

## Global Constraints

- 保持包名、版本、签名配置、主题、分类、账本数据和原安装包不变。仅验证文件，不覆盖安装到实际设备。
- 背景 `#4568EF`，白色手账逆时针旋转 8°，橙色书签 `#FF9142`。不混入 A 稿或旧黑底。不要自动提交或推送。

---

### Task 1: 替换启动资源

**Files:** `android/app/src/main/res/mipmap-{m,h,xh,xxh,xxxh}dpi/ic_launcher.png`、`mipmap-anydpi-v26/ic_launcher.xml`、`drawable/ic_launcher_foreground.xml`、`values/ic_launcher_colors.xml`，以及 `ios/Runner/Assets.xcassets/AppIcon.appiconset/` 下 `Contents.json` 列出的 15 张 PNG。

**Interfaces:** 输入 B 稿，输出同名的 `@mipmap/ic_launcher` 和 `AppIcon`；无需改动清单和 Flutter 代码。打包后的 iOS 1024 图也可作为后续重采样的源图。

- [x] 比较旧图与 B 原图；替换前 20 张均不同。按 `size × scale` 核对每个 iOS 槽位，Android 五档为 48、72、96、144、192 像素。
- [x] 按 `source.resize((size, size), Image.Resampling.LANCZOS)` 从母图直接缩放，iOS 保持 RGB，不预裁圆角；仅 Android 旧版用 `image.putalpha(previous.getchannel('A'))` 保留轮廓。
- [x] Android 自适应图层为 108 dp，矢量视口 270 × 270；将 B 的 180 × 180 原始设计平移 (45,45) 居中。所有手账像素均在半径 33 dp 的安全区内。
- [x] 19 个 iOS 引用、五档 Android 资源均已核对。20 张位图与对应尺寸的 B 稿逐像素一致；自适应矢量合成图通过圆形、圆角方形、水滴形、超椭圆遮罩检查。Windows 未执行 iOS 构建。

### Task 2: 安装包验证

**Files:** `tool/check_apk.py`（只读），`artifacts/shunshou-ledger-1.1.0-porcelain.apk`（新安装包）。

**Interfaces:** 读取 Task 1 的资源，输出可本机验证的 APK。

- [x] `flutter build apk --release --no-pub` 生成 `build/app/outputs/flutter-apk/app-release.apk`（54,418,690 字节）。Flutter 默认测试 121 项全部通过，静态分析未发现问题。
- [x] `tool/check_apk.py` 验证 APK 完整性、v2 签名、三种 ABI 与包名。包名、版本 `1.1.0+4` 和本地签名证书与原包一致。
- [x] 用 `aapt2` 回读资源表和应用清单，五档 PNG 与 B 稿一致，Android 8+ 自适应图标含八条矢量路径，未发现其他图标覆盖。新包已另存，SHA-256 为 `06f84d3204c2f53fb14125f2b0af3f6859829951b5b32ee01469a1be1aac78e5`。旧包哈希未变。未在设备上安装。
