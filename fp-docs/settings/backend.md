# FeaturePilot Backend Settings

## Backend Framework and Source Locations

- Framework: 无远程后端。账本逻辑随 Flutter 应用在本机运行。
- Source roots: `lib/ledger.dart`、`lib/store.dart`、`lib/backup.dart` 和 `lib/filter.dart`。
- API/router locations: 不适用。移动端入口为 `lib/main.dart`。

## Code Standards

- Built-in preset: none
- Rule resources: N/A
- Applies to: appRoot `.`，Flutter 3.47.8、Dart 3.13.7 离线应用，见 `pubspec.yaml` 和 `lib/main.dart`。
- Project rule sources: `analysis_options.yaml`（Flutter 静态检查）、`CLAUDE.md`（工作流、数据兼容与测试）、`docs/设计与交互.md`（日期、金额、交互与验收口径）。
- Confirmed overrides: none

## API / Service / Data Patterns

- 以 `Book` 的只读快照表示账本。金额按整数分保存；收支方向必须与二级分类一致。
- `LedgerStore` 串行写入，刷新并替换文件成功后发布状态。私有账本文件为 v2，单账本 JSON 备份为 v1。外观不进入账本和备份。
- 不采用网络请求或响应封装。

## Auth / Permissions / Isolation

无账户登录。延迟写入时校验原账本 ID，导入时校验预览基于的账本。覆盖前二次确认并保存完整快照。

## Jobs / Operations / Observability

大账本在后台编码，写入顺序仍由存储队列控制。设备验收使用隔离包和合成数据。请勿把原始账本或私人流水写入日志和版本库。

## Backend Validation Expectations

执行 `flutter analyze --no-pub` 和 `flutter test --no-pub -r expanded`。持久化测试使用临时目录，覆盖写入失败、重启、跨账本隔离、迁移和导入去重。

## Unknowns

暂无记录。
