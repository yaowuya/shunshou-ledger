# 顺手记组件与主题 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 把三项组件优化与四套配色集成到 Flutter，交付 MuMu 验证结果和独立可校验的 APK。

**Architecture:** 沿用 LedgerStore 的串行账本变更，UI 状态由页面持有。沿用现有账本筛选缓存、主题扩展和 AppearancePreference。

**Tech Stack:** Flutter 3.47.8、Dart 3.13.7、Android SDK 36、MuMu Android 15。

## Global Constraints

保留正式包名、签名方式和账本兼容性。只在专用验收包中写入合成数据。不得加入未选中的原型或无关的工作区改动。

### 分类与已记回执

- [x] 在 `test/entry_components_test.dart` 验证浏览、搜索、回填恢复原草稿、修改沿用 ID、撤销与跨账本隔离。先用原代码运行 `flutter test --no-pub test/entry_components_test.dart` 确认缺少这些行为。
- [x] 在 `lib/presentation/entry/entry_page.dart` 接入搜索和回执组件，把 `TextEditingValue`、日期、方向、分类和备注保存在页面内存。删除和恢复在 `lib/application/ledger_store.dart` 的 `_change` 中检查目标，再写入文件。
- [x] 重跑录入与布局测试，检查保存前后 `expect(store.book.rows.single.id, original.id)`，验证撤销不会覆盖同编号。

### 搜索筛选与外观

- [x] 在 `lib/presentation/bills/bills_page.dart` 把搜索移到展开条件外，标签分别重置所属条件。用组合查询验证清除单项后 `expect(search.text, '饭')` 及结果金额。
- [x] 在 `lib/application/appearance.dart`、`lib/app/ledger_app.dart`、`lib/presentation/shared/palette.dart` 和设置主题选择区接入原型配色。用 `flutter test --no-pub test/appearance_test.dart test/theme_test.dart` 验证现有偏好兼容，并覆盖四项新选择、重启和系统切换。

### 发布与可复查证据

- [x] 从本次变更对应的 Git 树离线解析锁文件，执行 `dart format --output=none --set-exit-if-changed lib test`、`flutter analyze --no-pub`、`flutter test --no-pub` 和受影响的扩展验收。同步与新组件冲突的旧操作步骤，保留历史报告。
- [x] 核对独立包的包名再安装。用 MuMu 验证搜索、回执、明细、四项主题和重启，保存界面与逐步结果。执行 `flutter build apk --release --no-pub` 生成通用包，运行 `python -I -X utf8 tool/check_apk.py` 指定日志位置校验。
- [x] 在 `docs/verification/1.3.0/` 汇总日志与截图。核对 APK 哈希及 Git 提交范围后提交。
