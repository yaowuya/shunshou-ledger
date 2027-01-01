# 顺手记 1.4.3（13）· Android 打包与验证

2027-01-01 · [应用介绍](../../../README.md) · [使用手册](../../guide.md) · [开发说明](../../development.md)

本版升级统计分析，实现 6 项推荐能力：一级分类「看大类明细」改为「看二级分析」并先进入二级标签柱状图（含按金额 / 按笔数 / 按笔均、均值参考线与表格视图，单子类显示简洁卡，保留「看大类全部明细」入口）；单自然月 1 日起算且已设预算时展示预算消耗节奏与月底预测；提供一键排除单笔 `≥ ¥1,000` 大额支出开关（保留收入并联动明细下钻，全被排除时保留恢复入口，隐藏金额时顶部笔数改显未过滤总数）；消费洞察新增每日消费热力图（单色蓝 6 阶分位色阶，浅/深色文案分别适配并支持跨月切换）、星期分布（按当期实际出现天数计算日均，并将 `blueCoast` 与 `weekendReceipt` 的 `chart[1]` 调暗至 `#e05818` 以满足 ≥ 3:1 对比度）、金额分档分布及基于 `BigInt` 的二八集中度（超 12 项可展开至 80% 节点）。明细页同步支持金额区间与星期筛选胶囊、移除和重置。未实现未推荐的消费时段偏好与月度环比/周期账单识别。

## 安装包

[顺手记 1.4.3 APK（本机）](../../../artifacts/shunshou-ledger-1.4.3.apk) · [APK 校验记录](apk.txt)

| 项目 | 核验结果 |
|---|---|
| 版本、包名 | `1.4.3+13` · `com.shunshou.shunshou_ledger` |
| 大小 | 58,158,212 字节（55.46 MiB） |
| SHA-256 | `83118841cffe6869cdb6d05a05f16d31491a6bfd783aa4c2fa00ceaf60c8ea5c` |
| 兼容性 | min API 24，target API 36；`arm64-v8a`、`armeabi-v7a`、`x86_64` |
| 安装与权限 | APK v2 验签、ZIP 完整性、16 KiB ZIP 及 6 个 64 位原生库 `PT_LOAD` 页对齐通过。签名证书（`eea69711...dbb8b5`）和权限与 1.4.2 相同。 |
| 内容 | 8 项随包资源与源码逐字节一致。清单、DEX 和三种 ABI 的 `libapp.so` 均无百度网盘/夸克残留，并包含新统计分析文案。 |

在 Windows 上使用 Flutter 3.47.8、Dart 3.13.7 和 Android SDK 36 执行 `flutter build apk --release --no-pub`。沿用本机调试证书，非商店分发签名。APK 按惯例留在本机（不入库）；已存档的 1.4.2 APK SHA-256 未变。`file_picker` 的 Kotlin 插件兼容性提示未阻止构建。

## 自动测试与静态检查

`dart format --output=none --set-exit-if-changed lib test docs/用户体验验收/04-自动化验收脚本` 检查 98 个文件零改动；`flutter analyze --no-pub` 零问题。最终验收从 `2027-01-01T18:39:05+08:00` 开始，对应 `pubspec.yaml` `1.4.3+13`。

| 检查 | 结果 |
|---|---|
| 默认套件 | 38 个文件，279 项 |
| 扩展验收 | 9 个文件，864 项 |
| Flutter 合计 | **1,143 项：1,137 通过，0 失败，6 跳过**（6 条为 `home_test.dart` 在 2027-01-01 的日期条件跳过）；退出码 0 |
| [用户验收用例](../../用户体验验收/README.md) | 1,220 项中 1,133 通过，0 失败，87 未验证；报告状态码 2 |

[输入摘要清单](inputs.sha256)记录测试、原生工程和构建所用的 183 项工作区文件。验收脚本的 Dart、资源及依赖输入指纹为 `d55d4347a81ea2be604fe85ec39ee7f4466681de0f847577b4ee937dbb9dc8b5`。

## MuMu 独立验收包复核

在 `127.0.0.1:16416`（Android 15，`1080×1920 @ 480dpi`）上仅部署单一验收包 `com.shunshou.shunshou_ledger.uatpolish133`（未安装或覆盖正式包 `com.shunshou.shunshou_ledger`），通过 `adb install -r` 覆盖更新并保留 34 笔合成账单与 ¥4,500 预算（构建 SHA-256 `37105a91745e6be39851fe4849bb80f11ed1aabac435ff0390cd3ab0d5b0640f`，对应同源码 `1.4.2+12` 升版前的验收快照；升版后仅改动 `pubspec.yaml` 版本号及文档）。首轮实拍发现 360px 下「一日三餐」4 根柱子触发横向滚动裁切 `均值` 标签及预算行换行问题，修复并补加回归测试后次轮复拍确认无裁切、无重叠，进程 `logcat` 错误标记均为 `0`（`pid=4460` / `pid=7259`）。

## 验证范围

本次未安装正式 APK 到设备、未推送到远程、未发布 GitHub Release、未开新 PR，也未在 macOS/Xcode 上构建 iOS。其余 5 套主题（`night`、`cartoon`、`mintSpace`、`blueCoast`、`weekendReceipt`）与 320px 窄屏由 `test/analytics_test.dart` 自动覆盖，未在 MuMu 逐一实拍；首轮 `10-heatmap-jan.png` 未单独打开目视查看。
