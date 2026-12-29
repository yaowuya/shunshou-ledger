# 顺手记开发与验证

[返回应用介绍](../README.md) · [设计与交互](设计与交互.md) · [使用手册](guide.md) · [验收用例与脚本](用户体验验收/README.md)

## 核心代码分层

顺手记采用单个 Flutter 包。Android 和 iOS 工程承担系统交接和安装配置，页面不直接读写文件、发送网络请求或保存网盘密码。验收使用独立包名，不能覆盖日常使用的应用。

原版与卡通版沿用原布局。四款交互主题通过[共享外观与金额显示](../lib/presentation/shared/studio.dart)、[仪表与预算组件](../lib/presentation/shared/studio_finance.dart)和[底栏](../lib/presentation/shared/studio_dock.dart)统一样式。[主题首页](../lib/presentation/overview/studio_overview.dart)和[月度统计](../lib/presentation/analytics/studio_report.dart)复用同一套日历与分组查询。

| 目录 | 职责 | 阅读入口 |
|---|---|---|
| `app/` | 组装应用、主题、路由及前台生命周期 | [启动](../lib/app/ledger_app.dart)、[导航](../lib/app/app_shell.dart) |
| `presentation/` | 以功能组织页面、输入控制和通用控件 | [概览](../lib/presentation/overview/overview_page.dart)、[统计](../lib/presentation/analytics/analytics_page.dart)、[设置](../lib/presentation/settings/settings_page.dart) |
| `application/` | 串行提交、手动备份与恢复、前台备份和授权管理 | [账本](../lib/application/ledger_store.dart)、[恢复](../lib/application/backup_actions.dart)、[自动备份](../lib/application/backup_controller.dart)、[百度绑定与上传](../lib/application/baidu_backup.dart) |
| `domain/` | 纯 Dart 账本校验、查询、统计和导入规则 | [账本](../lib/domain/ledger.dart)、[统计](../lib/domain/report.dart)、[备份格式](../lib/domain/backup.dart) |
| `data/` | 读写设备文件、系统分享、安全存储和直传协议 | [持久化](../lib/data/local/ledger_file.dart)、[每日快照](../lib/data/local/daily_backup.dart)、[分享](../lib/data/platform/backup_transfer.dart)、[百度授权](../lib/data/platform/baidu_auth.dart)、[百度网盘](../lib/data/remote/baidu_api.dart)、[WebDAV](../lib/data/remote/webdav.dart) |

[分层测试](../test/layers_test.dart)检查依赖方向、循环引用和未接入的源码。表现层只使用应用层和领域层，应用层组合数据层和领域层，数据层不引用页面或应用控制器。无需 Flutter 运行时即可在命令行核对领域计算。

## 本地开发

本机使用 Flutter 3.47.8 stable、Dart 3.13.7、Android SDK 36。入口为 [lib/main.dart](../lib/main.dart)，配色在 [palette.dart](../lib/presentation/shared/palette.dart)，通用组件在 [ui.dart](../lib/presentation/shared/ui.dart)。[概览汇总](../lib/domain/overview_summary.dart)与[明细查询](../lib/domain/filter.dart)基于只读账本快照，按实际日期、筛选和账本变更更新。生成的 Android 包名为 `com.shunshou.shunshou_ledger`。iOS 工程需在 macOS 与 Xcode 上单独构建。

```powershell
flutter pub get
```

```powershell
flutter analyze --no-pub
```

本机有全局网络代理时，运行测试前把回环地址加进当前终端的直连列表，避免拦截 Flutter 测试进程的 WebSocket。

```powershell
$env:NO_PROXY = "$env:NO_PROXY,127.0.0.1,localhost,::1"
```

```powershell
flutter test --no-pub -r expanded
```

另有两个可选的本机检查：[大账本基准](../tool/ledger_benchmark_test.dart)只使用合成数据；[只读对账脚本](../tool/check_ledger_sample.dart)通过当前进程的 `LEDGER_SAMPLE_CSV` 读取 UTF-8 解析明细，要求「交易ID、日期时间、日期、收支类型、金额、币种、一级分类、二级分类、备注」列。后者只在内存中映射列、单独核验零金额拒绝并对账正金额记录，不是应用的直接导入入口。不要把实际源文件放入仓库。

```powershell
flutter test --no-pub -r expanded tool/ledger_benchmark_test.dart
```

```powershell
dart --packages=.dart_tool/package_config.json tool/check_ledger_sample.dart
```

**百度登录版**：先按[接入指南](网盘直传接入.md#纯-app-构建配置开发者一次性完成)完成平台登记、域名关联，在仓库根目录准备不入库的 `baidu-public.local.json`。设置 `ANDROID_HOME` 并安装 Android SDK Command-line Tools（latest）。使用[专用打包命令](../tool/build_baidu_apk.dart)，配置缺失、填入文档示例或 APK 没有预期回调时命令失败，不得发布。

```powershell
dart run tool/build_baidu_apk.dart
```

**离线版**：以下普通构建不会读取上述文件，不启用百度网盘登录。

```powershell
flutter build apk --release --no-pub
```

APK 输出在 `build/app/outputs/flutter-apk/`。本地验收使用 Flutter 模板的调试签名，商店发布前需单独设置正式签名。Windows 上 Flutter 依赖缓存和项目位于不同盘符时会影响 Kotlin 增量编译，因此本项目在 Android Gradle 配置中关闭了 Kotlin 增量编译。

## 资源

分类 SVG 来自指定的 Stitch 专属图标库，静态资源收录于 [assets/categories.json](../assets/categories.json)。数字与时间字体随应用提供，授权见 [Plus Jakarta Sans](../assets/fonts/plusjakartasans-OFL.txt) 和 [DM Mono](../assets/fonts/dmmono-OFL.txt)。中文使用系统简体中文字体。

## 版本验证

- [1.4.1：明细筛选、网盘改动与本地 Android 安装包](verification/1.4.1/README.md)
- [1.4.0：交互主题、应用截图与 Android 安装包](verification/1.4.0/README.md) · [交互测试和用例索引](用户体验验收/05-验收执行记录/studio-native-final/README.md) · [设计对照](用户体验验收/07-截图与验证证据/StudioNative/README.md)
- [1.3.3：录入与 WebDAV](verification/1.3.3/README.md) · [1.3.2：默认餐别与布局](verification/1.3.2/README.md) · [1.3.1：记账入口与标识](verification/1.3.1/README.md) · [1.3.0：组件与主题](verification/1.3.0/README.md)
- [1.2.0：分层、统计与备份](verification/1.2.0/README.md) · [1.1.0：主题与性能](verification/1.1.0/README.md) · [1.0.2](verification/1.0.2/README.md) · [1.0.1](verification/1.0.1/README.md) · [1.0.0](verification/README.md)
- [Stitch 设计归档](stitch/README.md) · [五款设计试用](theme-demo/studio/README.md) · [网盘直传接入](网盘直传接入.md)
