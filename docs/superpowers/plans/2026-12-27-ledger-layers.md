# 五层职责迁移 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 将 22 个平铺的 Dart 文件按已确认的模块职责拆开，保留同一份用户界面、行为和数据格式。

**Architecture:** `main.dart` 只启动应用。组装在 app；页面用 presentation；操作和状态用 application；文件、凭据、网盘用 data；规则和统计用 domain。依赖方向由测试约束。

**Tech Stack:** Dart 3.13、Flutter、ChangeNotifier、现有文件和平台插件。

## Global Constraints

不清理或安装用户设备，不读取私人数据。保留前台检查和七份本地轮换。最新用户请求授权普通本地提交，排除内部计划、临时脚本、个人信息和 APK，不推送。

### Task 1: 分层

- [ ] 记录 `flutter test --no-pub -r expanded --concurrency=3 test docs/用户体验验收/04-自动化验收脚本/*_test.dart` 的基线；在 `test/layers_test.dart` 加入层间依赖检查，先证明旧结构不符合要求。
- [ ] 移动 `lib` 文件并替换包内及外部引用。`domain/report.dart` 不再是页面的 part；`data/local/ledger_file.dart` 负责账本迁移和原子写入。`application/ledger_store.dart` 保留串行提交并在落盘后通知。
- [ ] 将 `Backup.snapshot`、`history`、`directoryFor` 迁入 `data/local/backup_files.dart`，`domain/backup.dart` 只保留解析编码与预览。`application/backup_actions.dart` 负责手动快照和恢复，`data/platform/backup_transfer.dart` 隔离系统交接；网盘和凭据细节移入 `data/remote`，界面只向应用层请求操作。

### Task 2: 验证和交付

- [ ] 修订 `CLAUDE.md`、`README.md`，检查 `test/`、`tool/` 和验收 Dart 脚本的路径；运行独立 Dart 校验、全仓分析和合并回归，验证无旧引用或行为变化。
- [ ] 运行 `flutter build apk --release --no-pub` 和 `tool/check_apk.py`；核对签名、包名、网络权限和三 ABI，另存 APK。提交合成截图和验收记录，精确暂存，审查差异并检查 `git diff --cached --check`、数据库门禁及实际提交树。
