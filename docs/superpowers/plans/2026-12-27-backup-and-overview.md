# 本月统计与每日备份 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 两项概览和统计修正、按账本每天一份可恢复的 JSON、网盘客户端手动保存和 WebDAV 上传。

**Architecture:** 分类序号作为稳定标识，新增显示顺序。独立的自动快照目录和备份控制器挂在应用生命周期上，不把网络状态写进交易。按账本保存 WebDAV 配置，云端只有用户明确授权后才写入。

**Tech Stack:** Flutter / Dart、dart:io、xml、flutter_secure_storage、原生只读文件分享（Android FileProvider、iOS UIActivityViewController）。

## Global Constraints

- 见 `docs/superpowers/specs/2026-12-27-backup-and-overview-design.md`。仅轮换本机每本最近 7 个自动文件。禁止删除网盘、手动、升级前或覆盖前文件。无云配置时不联网。不更换页面主题、布局、分类或图标。
- 不提交，不推送，不切分支，不操作现有设备或真实数据。测试使用合成账本、临时目录、测试替身和本机测试端点。

### Task 1: 排序和统计入口

- [ ] 在 `test/overview_test.dart`、`test/journey_test.dart` 先以乱序和同额合成支出验证顺序和点击映射，验证本月、年度入口和下钻返回。运行 `flutter test --no-pub test/overview_test.dart test/journey_test.dart` 先复现旧顺序和本年默认值。
- [ ] 在 `lib/overview_summary.dart` 保持 `buckets` 原索引，按 `buckets[b].compareTo(buckets[a])` 排序序号，同额用 `a.compareTo(b)`；`lib/overview.dart` 的图例和 `_Donut` 共用序号，分类颜色仍用原索引。在 `lib/main.dart` 和 `lib/analytics.dart` 将默认 `initialPeriod` 和壳初始值改为 0，保留显式年度入口。
- [ ] 调整 `docs/用户体验验收/04-自动化验收脚本/{home_test,stats_test}.dart` 旧默认口径；年度测试显式选择本年。运行默认及扩展测试确认。

### Task 2: 本地每日快照

- [ ] `test/daily_backup_test.dart` 检查重复触发、跨日、并发、损坏、写入失败、跨账本、七份上限及手动快照不变。先运行 `flutter test --no-pub test/daily_backup_test.dart` 复现缺少自动保存。
- [ ] `lib/backup.dart` 复用编码后的账本目录键，`lib/daily_backup.dart` 增加 `DailyBackup(Directory directory)`、`Future<File> ensure(Book book, DateTime day)` 和 `Future<List<File>> history(Book book)`。完整 JSON 用 `Backup.encode(book, csv: false)`；先写入临时文件，再检查并改名。只按严格的完整日期文件名清理本目录中的旧文件。重跑测试全部通过。
- [ ] `lib/backup_controller.dart` 处理初始化、重复触发与状态；`lib/main.dart` 仅在首帧已进入前台或从后台返回前台时触发。离开前台阻止后续自动请求；切换账本、写账、定时器不触发。`lib/settings.dart` 增加备份入口；自动历史复用已有预览及另存，原手动历史保持独立。

### Task 3: 客户端和 WebDAV

- [ ] `pubspec.yaml` 增加安全存储、XML；文件交接用系统原生分享，Android 声明网络权限，iOS 配置 Keychain。`flutter pub get` 检查依赖。
- [ ] `test/webdav_test.dart` 以合成字节检查 HTTPS 校验、非集合、重定向、错误状态和成功；`lib/webdav.dart` 实现 `WebDavAccount`、`WebDavClient.test` 和 `WebDavClient.upload`，限制超时，PROPFIND 深度 0 且仅接收有效目录，PUT `If-None-Match: *`，禁止覆盖或删除。
- [ ] `lib/backup_controller.dart` 隔离每本的授权和每日成功标记。`lib/backup_page.dart` 提供接收文件的网盘客户端选择、WebDAV 连接测试、明确授权、手动上传和断开操作。分享不报告云端成功；仅设备安全存储保存 WebDAV 配置。增加 `test/backup_controller_test.dart` 和 `test/backup_page_test.dart` 检查主动操作、失败重试和隔离。

### Task 4: 集成验证

- [ ] 更新 `README.md` 和 `docs/设计与交互.md`。核对未设置时零联网、四种统计视图、恢复、重启与凭据保护；运行 `flutter analyze --no-pub`、`flutter test --no-pub -r expanded` 及受影响的扩展测试。
- [ ] `flutter build apk --release --no-pub`；通过 `tool/check_apk.py` 核验仅本机调试签名版本，单独归档，不覆盖上一版本，不替用户登录或上传。
