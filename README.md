# 顺手记

用 Flutter 实现的离线个人记账应用。打开后可以直接试用含六条示例流水的「家庭账本」。要开始自己的记录，进入「设置 → 当前账本 → 新建」。新账本从零开始，预算、流水、分类和备份独立保存。

[设计与交互](docs/设计与交互.md) · [Stitch 设计归档](docs/stitch/README.md) · [验证记录与截图](docs/verification/README.md)

## 操作

- 点底栏中间的「＋ 记一笔」。输入金额，选择分类和日期，按「保存」。可以连续记录，点上方已记条目即可修改。输入加减算式时先按等号。
- 在概览或明细点一笔记录查看详情，左滑可编辑或删除。分类、备注、金额和日期条件可叠加筛选。
- 在统计选择支出结构、收支结余、收入来源或消费洞察。点分类、柱图和明细链接可以追溯到对应流水。
- 在设置中维护两级分类、144 项预置图标及月度预算。重置示例只作用于家庭账本，操作前会生成快照。

## 数据和备份

账本保存在应用私有目录，按人民币分存储，使用设备本地时间。应用不需要联网、账户或 Stitch 凭证。账本文件和导出的快照为明文，请妥善保管。**卸载或清除应用数据前，请把 JSON 快照另存到应用目录之外。**

在「设置 → 生成本地备份」中选择格式和范围。Android 10 及以上点「另存到下载目录」后，可在系统下载目录下的 `Shunshou` 文件夹中找到文件。旧版 Android 与 iOS 使用系统文件选择器。JSON 备份含预算、分类顺序、图标和流水，适合完整恢复。CSV 使用 UTF-8 BOM，适合表格交换。选择「仅本年」会限制导出流水，覆盖恢复时也只会保留该文件中的记录。

「从本地文件导入」支持本应用的版本 1 JSON 和 UTF-8 CSV。支持逗号分隔的中文收支表，示例见下。导入前检查日期和列名。转账不计作收入或支出，含转账或坏行的文件会被整批拒绝。CSV 不包含月预算和分类图标，恢复时保留当前配置并按名称补充缺失分类。

```csv
交易类型,日期,分类,子分类,金额,备注,流水编号
支出,2026-12-26 08:35:00,一日三餐,早餐,12.50,鸡蛋和牛奶,example-1
收入,2026-12-26 10:00:00,职业收入,工资收入,6800.00,工资,example-2
```

合并时保留本地记录。带编号的相同记录跳过，金额、时间或备注不同的同编号记录会作为冲突副本保留。无编号的 CSV 按收支、分类、时间、金额和备注判重，相同内容的不同交易应保留唯一流水编号。覆盖需再次确认并先生成完整快照。

## 本地开发

本机使用 Flutter 3.47.8 stable、Dart 3.13.7、Android SDK 36。入口为 [lib/main.dart](lib/main.dart)，主题与通用组件在 [lib/ui.dart](lib/ui.dart)。生成的 Android 包名为 `com.shunshou.shunshou_ledger`。iOS 工程需在 macOS 与 Xcode 上单独构建。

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

```powershell
flutter build apk --release --no-pub
```

APK 输出在 `build/app/outputs/flutter-apk/`。本地验收使用 Flutter 模板的调试签名，商店发布前需单独设置正式签名。Windows 上 Flutter 依赖缓存和项目位于不同盘符时会影响 Kotlin 增量编译，因此本项目在 Android Gradle 配置中关闭了 Kotlin 增量编译。

## 资源

分类 SVG 来自指定的 Stitch 专属图标库，静态资源收录于 [assets/categories.json](assets/categories.json)。数字与时间字体随应用提供，授权见 [Plus Jakarta Sans](assets/fonts/plusjakartasans-OFL.txt) 和 [DM Mono](assets/fonts/dmmono-OFL.txt)。中文使用系统简体中文字体。
