# 顺手记

用 Flutter 实现的离线个人记账应用。首次打开会创建空的「家庭账本」，收支均为零，月预算未设置。可以直接开始记录，或进入「设置 → 当前账本 → 新建」另建账本。预算、流水、分类和备份按账本独立保存。

[1.3.3 记一笔版面精修与 WebDAV 诊断验证](docs/verification/1.3.3/README.md) · [1.3.2 记一笔默认餐别与版面验证](docs/verification/1.3.2/README.md) · [1.3.1 记账入口与账本标识验证](docs/verification/1.3.1/README.md) · [1.3.0 组件、主题与 MuMu 验证](docs/verification/1.3.0/README.md) · [1.2.0 分层、统计与备份验证](docs/verification/1.2.0/README.md) · [设计与交互](docs/设计与交互.md) · [1.1.0 主题、性能与 MuMu 验证](docs/verification/1.1.0/README.md) · [1.0.2 操作走查和验证](docs/verification/1.0.2/README.md) · [Stitch 设计归档](docs/stitch/README.md) · [1.0.1 验证与截图](docs/verification/1.0.1/README.md) · [1.0.0 历史记录](docs/verification/README.md)

## 操作

- 点底栏中间的「＋ 记一笔」，直接在金额处定位光标、选中或粘贴，也可用页面数字键盘输入。一次只粘贴一行金额或算式，含换行的内容会被整次拒绝。加减算式先按等号，选好分类和日期后按「保存」。点分类栏右侧「搜索」可跨组按分类名查找，浏览大类不会改掉已选的分类。
- 连续记账时点「已记 N 笔」查看本次收支合计和完整列表。点「修改」更正一笔，保存或取消后回到原来的草稿。「…」可再记一笔或核对后删除。离开记账页前，右上角「撤销」能恢复最近一次从回执删除的流水。
- 新记支出时默认预选「早餐」，与打开时间无关。可以直接改选为其他餐别或分类。编辑或「再记一笔」仍沿用原账单分类。
- 支出「常用」最多 12 项，按当前账本的使用次数和最近记录排序。预选的餐别没排进前 12 项时，会放在最后一格。点日期旁的「备注」打开居中编辑框，点「完成」后可从「已备注」修改或清空。关闭弹窗会保留上次确认的内容。确认新备注后，如果账单还没保存就返回，可以选择继续填写或放弃。
- 在概览或明细点一笔记录查看详情，左滑可编辑或删除。删除前可核对金额、分类、时间和备注。明细可直接搜索分类、金额或备注。点「筛选」选择日期，收起后保留搜索词和当前条件。点带 × 的标签可单独移除日期、收支或分类限制，「重置筛选」恢复全部记录。
- 概览环图从正上方顺时针按当月支出金额从大到小排列，图例按行同步，颜色与分类绑定。点图例可查看该组明细。
- 底栏「统计」默认显示本月 1 日至今天，概览的年度支出卡仍打开本年。统计提供支出结构、收支结余、收入来源和消费洞察四个视角。点分类、柱图或汇总金额可查看对应明细，返回后保留原来的视角和时间范围。
- 在「设置 → 主题外观」选择「跟随系统」「卡通版」「薄荷留白」「午夜节拍」「蓝调海岸」或「周末小票」。默认随手机切换白瓷和黑夜，其余五项固定配色。重启和切换账本会保留选择，备份与导入不会覆盖主题。
- 在设置中维护两级分类、144 项预置图标及月度预算。

## 从 1.0.0 升级

直接覆盖安装即可，保留应用数据。首次升级会核对原始家庭账本中每笔示例的编号、分类、日期时间、金额、备注、收支方向和冲突标记。只有与旧版原始样例匹配的记录才会被移出流水，操作前会生成名为「升级前」开头的 JSON 快照。可在「设置 → 最近本地快照」里预览和恢复。已有预算、其他账本以及自己改过的记录会保留，之后手动导入的记录不会因重启被再次清理。

## 数据和备份

账本保存在应用私有目录，按人民币分存储，使用设备本地时间。日常记账和本地备份无需联网或注册。账本文件和导出的快照为明文，含金额、分类及备注。**卸载或清除应用数据前，请把 JSON 快照另存到应用目录之外。**

### 设置 → 备份与网盘

- **本地自动备份**：只在打开应用或从后台返回前台时检查所有账本。每个账本在本地日期当天首次检查时保存一份完整 JSON，不在后台、午夜或每次记账时执行。当天再打开不会改写已验证的快照；需要保存当天后续变更，请手动备份。未打开的日期不补建。失败时保留旧文件，下次打开再试。
- **自动备份记录**：每个账本单独保留最近 7 份。展开后可以点日期预览恢复，或点右侧按钮另存。手动、升级前和覆盖前的快照仍在「最近本地快照」，不参与轮换，设置顶部「快照数」只统计这组。卸载会删除两类本地快照。
- **百度网盘直传（需开发者配置）**：在已开通的版本中点「绑定百度网盘」，通过系统浏览器登录百度并在顺手记核对账号。点「立即备份」会把当前完整账本直接上传至本人网盘的「我的应用数据」目录，收到文件回执后显示时间及文件 ID，不需要再用网盘客户端接收。可为本账本单独开启「每日自动上传」。纯 App 授权通常有效 30 天，失效后需重新绑定。解除绑定只清除此账本的本机凭据，不删除网盘文件。未配置的构建不会发起百度授权或上传。[开发者接入和验证](docs/网盘直传接入.md)
- **夸克网盘**：暂未取得适用于第三方移动应用的正式授权及写入接口，不能直接绑定或上传。
- **分享文件**：在「导出当前账本」中生成最新的 JSON，通过系统分享面板交给其他应用。需要在接收方确认保存；这不是账号绑定，也不是网盘上传回执。
- **WebDAV**：在要上传的账本内填入已有的 HTTPS 目录（例如 `https://example.com/dav/backup/`，使用标准域名或 Punycode）、用户名和应用密码。服务器需支持 Basic 认证、`PROPFIND` 和 `PUT`，证书须受系统信任。使用最终目录地址，不跟随重定向。「测试并保存」只验证目录，连接信息存入设备安全存储，不写进账本或快照。手动「立即上传」发送最新完整账本。可按账本开启「每日自动上传」，只在下次打开或返回前台时上传当日自动快照；已记录当天上传成功时不再自动上传。断开连接移除本机凭据，**不会自动删除云端文件**。
- **恢复云端备份**：从网盘下载 JSON 后，使用「从本地文件导入」预览。HTTPS 只保护传输，云端文件本身没有额外加密，请使用可信的私有目录。

### 手动备份和导入

在「设置 → 生成本地备份」中选择格式和范围。Android 10 及以上点「另存到下载目录」后，可在系统下载目录下的 `Shunshou` 文件夹中找到文件。旧版 Android 与 iOS 使用系统文件选择器。JSON 备份含预算、分类顺序、图标和流水，适合完整恢复。CSV 使用 UTF-8 BOM，适合表格交换。所选范围没有流水时，只能备份 JSON。选择「仅本年」会限制导出流水，覆盖恢复时也只会保留该文件中的记录。

「从本地文件导入」支持本应用的版本 1 JSON 和 UTF-8 CSV。支持逗号分隔的中文收支表，示例见下。导入前检查日期和列名。转账不计作收入或支出，含转账或坏行的文件会被整批拒绝。CSV 不包含月预算和分类图标，恢复时保留当前配置并按名称补充缺失分类。

```csv
交易类型,日期,分类,子分类,金额,备注,流水编号
支出,2026-12-26 08:35:00,一日三餐,早餐,12.50,鸡蛋和牛奶,example-1
收入,2026-12-26 10:00:00,职业收入,工资收入,6800.00,工资,example-2
```

合并时保留本地记录和预算。带编号的相同记录跳过，金额、时间或备注不同的同编号记录会作为冲突副本保留。导出范围内有冲突副本时，CSV 会在上面七列后增加「冲突来源编号」，用于恢复后再次合并原文件时去重。没有冲突副本时仍为七列。旧 CSV 仍可导入，但已丢失的冲突来源无法从金额等信息可靠还原，完整迁移请优先用 JSON。无编号的 CSV 按收支、分类、时间、金额和备注判重，相同内容的不同交易应保留唯一流水编号。预览会分别列出新增流水、跳过的重复项和新增分类，即使没有新流水也可能补入分类。覆盖前请核对目标账本、流水数和 JSON 中的预算变化。再次确认后，应用会先保存当前账本的完整快照。

## 核心代码分层

`lib/` 是 Dart 核心源码，Android 与 iOS 工程提供系统交接和安装配置。项目采用一个 Flutter 包，按职责分目录。页面不直接读写文件、发送网络请求或保存网盘密码。

| 目录 | 职责 | 阅读入口 |
|---|---|---|
| `app/` | 组装应用、主题、路由及前台生命周期 | [启动](lib/app/ledger_app.dart)、[导航](lib/app/app_shell.dart) |
| `presentation/` | 以功能组织页面、输入控制和通用控件 | [概览](lib/presentation/overview/overview_page.dart)、[统计](lib/presentation/analytics/analytics_page.dart)、[设置](lib/presentation/settings/settings_page.dart) |
| `application/` | 串行提交、手动备份与恢复、前台备份和授权管理 | [账本](lib/application/ledger_store.dart)、[恢复](lib/application/backup_actions.dart)、[自动备份](lib/application/backup_controller.dart)、[百度绑定与上传](lib/application/baidu_backup.dart) |
| `domain/` | 纯 Dart 账本校验、查询、统计和导入规则 | [账本](lib/domain/ledger.dart)、[统计](lib/domain/report.dart)、[备份格式](lib/domain/backup.dart) |
| `data/` | 读写设备文件、系统分享、安全存储和直传协议 | [持久化](lib/data/local/ledger_file.dart)、[每日快照](lib/data/local/daily_backup.dart)、[分享](lib/data/platform/backup_transfer.dart)、[百度授权](lib/data/platform/baidu_auth.dart)、[百度网盘](lib/data/remote/baidu_api.dart)、[WebDAV](lib/data/remote/webdav.dart) |

[分层测试](test/layers_test.dart)检查依赖方向、循环引用和未接入的源码。表现层只使用应用层和领域层，应用层组合数据层和领域层，数据层不引用页面或应用控制器。无需 Flutter 运行时即可在命令行核对领域计算。

## 本地开发

本机使用 Flutter 3.47.8 stable、Dart 3.13.7、Android SDK 36。入口为 [lib/main.dart](lib/main.dart)，配色在 [palette.dart](lib/presentation/shared/palette.dart)，通用组件在 [ui.dart](lib/presentation/shared/ui.dart)。[概览汇总](lib/domain/overview_summary.dart)与[明细查询](lib/domain/filter.dart)基于只读账本快照，按实际日期、筛选和账本变更更新。生成的 Android 包名为 `com.shunshou.shunshou_ledger`。iOS 工程需在 macOS 与 Xcode 上单独构建。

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

另有两个可选的本机检查：[大账本基准](tool/ledger_benchmark_test.dart)只使用合成数据；[只读对账脚本](tool/check_ledger_sample.dart)通过当前进程的 `LEDGER_SAMPLE_CSV` 读取 UTF-8 解析明细，要求「交易ID、日期时间、日期、收支类型、金额、币种、一级分类、二级分类、备注」列。后者只在内存中映射列、单独核验零金额拒绝并对账正金额记录，不是应用的直接导入入口。不要把实际源文件放入仓库。

```powershell
flutter test --no-pub -r expanded tool/ledger_benchmark_test.dart
```

```powershell
dart --packages=.dart_tool/package_config.json tool/check_ledger_sample.dart
```

```powershell
flutter build apk --release --no-pub
```

APK 输出在 `build/app/outputs/flutter-apk/`。本地验收使用 Flutter 模板的调试签名，商店发布前需单独设置正式签名。Windows 上 Flutter 依赖缓存和项目位于不同盘符时会影响 Kotlin 增量编译，因此本项目在 Android Gradle 配置中关闭了 Kotlin 增量编译。

## 资源

分类 SVG 来自指定的 Stitch 专属图标库，静态资源收录于 [assets/categories.json](assets/categories.json)。数字与时间字体随应用提供，授权见 [Plus Jakarta Sans](assets/fonts/plusjakartasans-OFL.txt) 和 [DM Mono](assets/fonts/dmmono-OFL.txt)。中文使用系统简体中文字体。
