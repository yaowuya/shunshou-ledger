# 顺手记

用 Flutter 实现的离线个人记账应用。首次打开会创建空的「家庭账本」，收支均为零，月预算未设置。可以直接开始记录，或进入「设置 → 当前账本 → 新建」另建账本。预算、流水、分类和备份按账本独立保存。

[设计与交互](docs/设计与交互.md) · [1.1.0 主题、性能与 MuMu 验证](docs/verification/1.1.0/README.md) · [1.0.2 操作走查和验证](docs/verification/1.0.2/README.md) · [Stitch 设计归档](docs/stitch/README.md) · [1.0.1 验证与截图](docs/verification/1.0.1/README.md) · [1.0.0 历史记录](docs/verification/README.md)

## 操作

- 点底栏中间的「＋ 记一笔」，直接在金额处定位光标、选中或粘贴，也可用页面数字键盘输入。一次只粘贴一行金额或算式，含换行的内容会被整次拒绝。加减算式先按等号，选好分类和日期后按「保存」。可以连续记录，点上方已记条目即可修改。
- 新记支出时，按设备本地时间预选三餐。11 点前选「早餐」，11 点起选「中餐」（午餐），17 点起选「晚餐」。可以直接改选。编辑或「再记一笔」仍沿用原账单分类。
- 支出「常用」最多 12 项，按当前账本的使用次数和最近记录排序。预选的餐别没排进前 12 项时，会放在最后一格。点日期旁的「备注」打开居中编辑框，点「完成」后可从「已备注」修改或清空。关闭弹窗会保留上次确认的内容。确认新备注后，如果账单还没保存就返回，可以选择继续填写或放弃。
- 在概览或明细点一笔记录查看详情，左滑可编辑或删除。删除前可核对金额、分类、时间和备注。明细默认只展开分类栏，点右侧「筛选」显示搜索和时间选项。「收起」保留条件，「重置筛选」恢复全部记录。
- 统计提供支出结构、收支结余、收入来源和消费洞察四个视角。点分类、柱图或汇总金额可查看对应明细，返回后保留原来的视角和时间范围。
- 在「设置 → 主题外观」选择「跟随系统」或「卡通版」。默认随手机切换白瓷和黑夜；卡通版保持亮黄配色。重启和切换账本会保留选择，备份与导入不会覆盖主题。
- 在设置中维护两级分类、144 项预置图标及月度预算。

## 从 1.0.0 升级

直接覆盖安装即可，保留应用数据。首次升级会核对原始家庭账本中每笔示例的编号、分类、日期时间、金额、备注、收支方向和冲突标记。只有与旧版原始样例匹配的记录才会被移出流水，操作前会生成名为「升级前」开头的 JSON 快照。可在「设置 → 最近本地快照」里预览和恢复。已有预算、其他账本以及自己改过的记录会保留，之后手动导入的记录不会因重启被再次清理。

## 数据和备份

账本保存在应用私有目录，按人民币分存储，使用设备本地时间。应用不需要联网、账户或 Stitch 凭证。账本文件和导出的快照为明文，请妥善保管。**卸载或清除应用数据前，请把 JSON 快照另存到应用目录之外。**

在「设置 → 生成本地备份」中选择格式和范围。Android 10 及以上点「另存到下载目录」后，可在系统下载目录下的 `Shunshou` 文件夹中找到文件。旧版 Android 与 iOS 使用系统文件选择器。JSON 备份含预算、分类顺序、图标和流水，适合完整恢复。CSV 使用 UTF-8 BOM，适合表格交换。所选范围没有流水时，只能备份 JSON。选择「仅本年」会限制导出流水，覆盖恢复时也只会保留该文件中的记录。

「从本地文件导入」支持本应用的版本 1 JSON 和 UTF-8 CSV。支持逗号分隔的中文收支表，示例见下。导入前检查日期和列名。转账不计作收入或支出，含转账或坏行的文件会被整批拒绝。CSV 不包含月预算和分类图标，恢复时保留当前配置并按名称补充缺失分类。

```csv
交易类型,日期,分类,子分类,金额,备注,流水编号
支出,2026-12-26 08:35:00,一日三餐,早餐,12.50,鸡蛋和牛奶,example-1
收入,2026-12-26 10:00:00,职业收入,工资收入,6800.00,工资,example-2
```

合并时保留本地记录和预算。带编号的相同记录跳过，金额、时间或备注不同的同编号记录会作为冲突副本保留。导出范围内有冲突副本时，CSV 会在上面七列后增加「冲突来源编号」，用于恢复后再次合并原文件时去重。没有冲突副本时仍为七列。旧 CSV 仍可导入，但已丢失的冲突来源无法从金额等信息可靠还原，完整迁移请优先用 JSON。无编号的 CSV 按收支、分类、时间、金额和备注判重，相同内容的不同交易应保留唯一流水编号。预览会分别列出新增流水、跳过的重复项和新增分类，即使没有新流水也可能补入分类。覆盖前请核对目标账本、流水数和 JSON 中的预算变化。再次确认后，应用会先保存当前账本的完整快照。

## 本地开发

本机使用 Flutter 3.47.8 stable、Dart 3.13.7、Android SDK 36。入口为 [lib/main.dart](lib/main.dart)，配色在 [lib/palette.dart](lib/palette.dart)，通用组件在 [lib/ui.dart](lib/ui.dart)。[概览汇总](lib/overview_summary.dart)与[明细查询](lib/filter.dart)基于只读账本快照，按实际日期、筛选和账本变更更新。生成的 Android 包名为 `com.shunshou.shunshou_ledger`。iOS 工程需在 macOS 与 Xcode 上单独构建。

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
