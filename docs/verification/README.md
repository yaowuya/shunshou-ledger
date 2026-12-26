# 顺手记 1.0.0 · MuMu 验证报告

**最终结果**　Android 安装包已在 MuMu 的 Android 15 实例上通过本次关键路径验证。53 项 Flutter 测试通过，静态分析无问题。应用在验证结束时停留于「家庭账本」概览。若要查看测试使用的收支数据，请点「设置 → 当前账本 → MuMuQA」。

[八屏速览](preview.jpg) · [操作与断言日志](logs/mumu-actions.log) · [应用运行日志](logs/mumu-app.log) · [按文件排列的 53 项测试](logs/all-tests-by-file.log) · [设计文档](../设计与交互.md)

![最终 APK 的八个 MuMu 画面](preview.jpg)

## 交付物与环境

| 核对项 | 实际记录 |
|---|---|
| 测试日期 | 2026-12-26，UTC+8。设备验证从 18:27 到 18:56。 |
| 主机与 SDK | Windows 11，[Flutter 3.47.8 / Dart 3.13.7](logs/flutter-version.log)，Android compile/target SDK 36，最低 API 24。 |
| 模拟器 | MuMu 1 号，Android 15 / API 35，x86_64，1080 × 1920，480 dpi，相当于 360 × 640 逻辑像素。[运行前设备检查](logs/mumu-device.log) |
| 安装包 | 工作区 `artifacts/shunshou-ledger-1.0.0.apk`，54,064,858 字节。保留于本机，Git 忽略二进制。包名 `com.shunshou.shunshou_ledger`，版本 1.0.0+1。 |
| SHA-256 | `8aa1866748a7da9da46822f64e9e5b626ce07c3c63136213a644c53ffe5941e0`。已在 MuMu 设备端读取已安装的 `base.apk` 计算并[对比相同](logs/installed-sha256.log)。 |
| 构建与签名 | [最终构建](logs/release-export.log) · [APK 校验](logs/release-apk.log) · [最终安装](logs/mumu-final-install.log)。通用 Release 构建含 armeabi-v7a、arm64-v8a、x86_64。APK Signature Scheme v2 验签通过。签名使用本机调试证书，供安装验收。 |
| 静态与回归 | [静态分析](logs/analysis-final.log)无问题，[并行回归](logs/regression-final.log)和[串行回归](logs/all-tests-by-file.log)均 53/53。11 个测试文件覆盖数据、交互、日期、筛选、备份、统计、窄屏和错误处理。 |

## 设备验证路径

每个编号对应一张设备原始 PNG。`debug-` 前缀的 10 张记录早期排查，01–37 为第一轮 Release，38–60 为最后一次安装后的复测。日志中的 `ACTION` 记录实际点击，`PASS visible` 表示在本应用 Android 可访问性树中查到指定文本。截图和操作日志共同构成证据。最终一轮共 42 次启动和文本核验通过，所采样进程的 Flutter 与 AndroidRuntime 日志未命中错误标记。

| 操作 | 核实的结果 | 画面 |
|---|---|---|
| 首次启动和新建 | 家庭账本仅有 6 笔样例，共 ¥519.90。新建 MuMuQA，从 0 笔开始。 | [初始概览](screenshots/01-home.png) · [切换账本](screenshots/03-ledgers.png) · [空账本](screenshots/04-empty.png) |
| 连续记账 | 键盘输入 12.3 + 0.05，等号得 12.35，保存早餐，接着录入工资 200 元，本次已记 2 笔。 | [算式](screenshots/06-expression.png) · [首笔](screenshots/07-first-save.png) · [两笔](screenshots/08-two-saved.png) |
| 冷启动和过滤 | 强制停止应用再启动，账本选择、支出与收入保留。只看支出后显示 1 笔。 | [重启后](screenshots/10-restarted.png) · [明细](screenshots/11-bills.png) · [筛选](screenshots/12-filtered.png) |
| 编辑和统计 | 早餐从 ¥12.35 改为 ¥20.00。收入 ¥200.00，结余 ¥180.00，储蓄率 90%。收入和洞察可追溯到明细。 | [改前](screenshots/14-detail.png) · [改后](screenshots/15-edited.png) · [支出](screenshots/16-structure.png) · [结余](screenshots/52-final-stats.png) · [收入](screenshots/19-income.png) · [洞察](screenshots/20-habits.png) |
| 预算与分类 | 月预算改为 ¥6,000，剩余 ¥5,980。支出 127 个子类、收入 17 个。已使用的早餐分类无法直接删除。 | [预算](screenshots/22-budget.png) · [分类](screenshots/59-final-categories.png) · [引用保护](screenshots/27-in-use.png) · [收入分类](screenshots/28-income-cats.png) |
| 本机快照和删除 | JSON 备份预览跳过 2 笔重复。删除先取消、再确认后只剩 1 笔。合并时新增 1 笔、跳过 1 笔。重启后恢复到账单 2 笔、预算剩余 ¥5,980。 | [去重](screenshots/29-duplicates.png) · [确认](screenshots/30-confirm.png) · [删除后](screenshots/31-deleted.png) · [合并](screenshots/32-merge.png) · [重启](screenshots/34-restored-restart.png) |
| 下载和系统文件导入 | 新 APK 保留了升级前的两种快照。另存成功后，在 `Download/Shunshou` 实际读回 CSV 253 字节、JSON 15,234 字节，校验收支、分类与预算。系统选择器导入 CSV 跳过 2 笔，实际左滑删除支出后，从下载目录的 JSON 导入补回 1 笔。 | [文件回读日志](logs/mumu-file-roundtrip.log) · [另存成功](screenshots/40-csv-download.png) · [CSV 预览](screenshots/42-file-import.png) · [左滑](screenshots/43-swipe.png) · [JSON 恢复](screenshots/44-json-recover.png) · [账目](screenshots/45-bills-restored.png) |
| 负值处理和覆盖保护 | 输入 0−12，求值后显示 0.00。新增 ¥1.50 后测试账本有 3 笔，使用旧快照覆盖为 2 笔。预览自动生成的覆盖前快照，显示 1 笔可补回、2 笔重复。 | [减法](screenshots/46-minus.png) · [新增](screenshots/47-new-tx.png) · [二次确认](screenshots/49-overwrite-confirm.png) · [自动快照](screenshots/50-safety-copy.png) · [快照核验](screenshots/51-verified-copy.png) |
| 日期和账本隔离 | 再次切回家庭账本，冷启动仍为 ¥519.90。自定义选择 12 月 25 日，重新打开直接确认仍只统计 25 日。明细和统计同为 3 笔、¥467.00。 | [日期选择](screenshots/56-custom-reopen.png) · [单日统计](screenshots/55-custom-day.png) · [下钻](screenshots/57-custom-bills.png) · [结束页](screenshots/60-delivery.png) |

## 问题和复测轨迹

保留了失败与修复两侧的证据。检查最新版本时以最终日志为准。

- 初次 Gradle 构建中，Windows 的 Pub 缓存与工程分属 C、D 两个盘符，Kotlin 增量编译报 `different roots`。项目内关闭 Kotlin 增量编译后通过。[首次失败](logs/android-debug.log) · [调试重建](logs/android-debug-retry.log)
- 中文界面的返回测试曾尝试寻找英文 `Back`。改为定位实际 `BackButton` 后通过。统计模块还在实现时的首次静态分析出现缺失方法，完整集成后已通过。[旧测试](logs/flow-first.log) · [复测](logs/flow.log) · [最终静态分析](logs/analysis-final.log)
- 初版小屏截图 [debug-categories](screenshots/debug-categories.png) 记录了点分类卡中心误入记账页。修复时在底部浮栏上方单独保留内容区域。最终版已从设置页滚动后进入[分类管理](screenshots/59-final-categories.png)。
- 18:45 首次向系统下载目录另存时，MuMu 的 DocumentsUI 返回的写入权限不可用，插件没有处理 `SecurityException`，进程退出并留下 0 字节测试文件。18:46 的 `FAIL logs` 对应这个已退出的进程。重启确认[两份私有快照和账目完好](screenshots/37-after-error.png)，仅移除了那份空文件。Android 10 以上改为通过 MediaStore 写入下载目录，复制成功后才发布，系统拒绝时保留私有快照。18:50 后已在最终 APK 中完成两种格式的实际另存和导入。[原始崩溃栈](logs/mumu-export-before-fix.log) · [导出前后对照](logs/mumu-file-roundtrip.log) · [进程日志](logs/mumu-app.log)
- 整合复核还发现分类改名后重复合并、冲突流水号、零值算式、同日第 12 笔截断、过期预览及极端储蓄率计算问题。针对性回归已经纳入最终测试。分类测试覆盖按钮排序，拖动手势未在模拟器逐一验证。

## 复查说明

运行 [MuMu 取证脚本](../../tool/mumu_check.py) 时须指定本地模拟器端口。下例仅启动应用并查看当前界面，输出到 `build` 下的独立目录，不覆盖本次证据。`restart` 会停止并重新启动顺手记，`tap` 使用当前可访问性文本，`point` 和 `swipe` 坐标按 360 × 640 比例换算。

```powershell
python -I -X utf8 tool/mumu_check.py --adb D:/ProgramFiles/Android/Sdk/platform-tools/adb.exe --serial 127.0.0.1:16416 --out build/recheck launch list shot=home logs
```

[APK 校验工具](../../tool/check_apk.py) 检查构建产物及签名。[文件校验工具](../../tool/verify_download.py) 只针对本次 MuMuQA 样例文件。`logs` 中本机目录前缀已替换为占位符，应用日志仅取顺手记进程相关标签。没有清空系统日志或其他应用数据。

**范围**　实际安装验证使用 MuMu 1 号实例。未在 iOS、实体手机、旧版 Android 的系统另存分支、其他厂商文件管理器上运行。未做商店发布、签名托管或大规模设备兼容性测试。当前 Flutter 对 `file_picker` 的后续内置 Kotlin 迁移有兼容性警告，当前版本可正常构建。账本和备份文件没有单独加密。模拟器中保留 MuMuQA 测试账本和导出的两份测试文件，安装包本身不含验证数据。
