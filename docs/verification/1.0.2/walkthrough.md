# 顺手记 1.0.2 · 首轮完整走查（整合前）

本轮使用备用 MuMu 7 号实例的 `DailyQA` 账本。测试数据为一笔 1,000 元工资收入、88 元宵夜和 23 元买菜，支出合计 111 元，结余 889 元。原有「家庭账本」用于检查空状态。没有在主实例上安装本轮包，也没有清除应用数据。

本文对应 21 时 36 分生成、SHA-256 以 `1d72ee75` 开头的走查包。其后对边界输入、草稿、空状态等做了修正。当前安装包版本与复测结果见[交付说明](README.md)。

## 明细与三餐

![原版首屏、收起与展开、晚间预选](detail.jpg)

在同一台 360 × 640 逻辑像素的模拟器上，[直接打开明细](final/screenshots/07-detail.png)后可以完整看到三笔记录。与[上轮界面](keyboard/screenshots/before-detail.png)相比，首笔卡片上移 **351 个物理像素（117 个逻辑像素）**。其中[收起搜索和时间栏](final/logs/height.log)节省 94 个逻辑像素，其余来自移除未筛选时重复的日期和笔数摘要。

- [点右侧「筛选」](final/screenshots/08-expanded.png)会显示搜索和时间栏。先选今天、一日三餐和支出，再[按金额排序并搜索备注](final/screenshots/11-search.png)，[收起后仍显示关键词和匹配的 1 笔](final/screenshots/12-retained.png)。重新展开时读取到原搜索词 `NightSnack`。
- 11 点前预选早餐，11 点起预选中餐（午餐），17 点起预选晚餐。常用排满时只借用第 12 格。点[账单详情](final/screenshots/13-bill.png)中的[再记一笔](final/screenshots/14-repeat.png)保留宵夜、88.00 元与备注，未被晚餐覆盖。

## 构建和自动化检查

| 项目 | 结果 |
|---|---|
| Android 安装包 | 走查版 1.0.2+3，54,081,542 字节。支持 arm64-v8a、armeabi-v7a、x86_64，最低 Android 7.0。Release 构建使用本机调试证书，供本地安装。[构建日志](logs/android-release.log) · [签名和版本](logs/release-apk.log) |
| 应用测试 | [15 个文件，84 项通过](logs/tests.log)。其中 24 项验证导入与备份，7 项验证新装及旧版迁移，另有[三餐时段、四列三排、编辑与筛选](logs/meal-and-filters.log)和输入法遮挡时备注居中的位置检查。 |
| 代码检查 | [31 个文件格式正确](logs/format.log)。[应用源码与测试目录](logs/analyze.log)静态分析通过。 |
| 屏宽补测 | [320、360、390、430 四种宽度](logs/filter-sizes.log)分别横滑分类、展开再收起。按钮横坐标不变，收起后首笔账单恢复原位置，均节省 94 个逻辑像素。[窄屏跨页补测](logs/cross-page.log)验证了收起时关闭输入法、从详情返回保留搜索词、切换账本清空筛选。临时补测未计入 84 项。 |
| 工作区 | [最终全仓静态分析](logs/analyze-final.log)通过。并行更新期间，[首次扫描](logs/analyze-workspace.log)和[第二次扫描](logs/analyze-retry.log)分别在 `docs/用户体验验收/04-自动化验收脚本` 报告了 47 项与 36 项。该目录随后有更新，本轮未改动这些脚本或屏蔽检查。 |
| 字体补测 | [系统字体调至 115% 和 130%](logs/font-scale.log)后，360 宽度下仍能展开与收起、重置、从空明细进入记账、关闭备注并保存。 |
| 环境记录 | 退出时中断的[引擎检查](logs/interrupted-format.log)已重新执行。构建日志包含 Gradle 原生访问与 `file_picker` 的 Kotlin 插件迁移警告，均未阻止本轮构建。 |

## 金额、备注和删除确认

![金额原位编辑及弹窗实测](entry.jpg)

21 点打开「记一笔」，[默认晚餐](final/screenshots/02-entry.png)同时出现在金额卡和常用网格里。第一次点金额直接[键入 88](final/screenshots/03-editing.png)，改选宵夜、填备注并清零，再[键入 88](final/screenshots/03-retype.png)。两次均从 Android 可编辑控件读取精确的 `88`。早餐和中餐用固定时间测试验证，没有修改模拟器的时钟。

[添加备注](final/screenshots/04-note.png)和[删除确认](final/screenshots/05-delete.png)都使用居中白卡，卡片纵向中心与安全区中心的[实测偏差](final/logs/dialogs.log)为 0.5 个物理像素。删除前能核对金额、分类、时间和备注，[点取消](final/screenshots/06-queue.png)后仍在已记队列。

## 安装包核验

[应用包名、版本和签名](logs/release-apk.log)已校验。MuMu 7 号[安装后的 APK](logs/mumu-install.log)与当时本地走查包的 SHA-256 相同，均为 `1d72ee7538b8e484636aa0ade456478833bc8f1cd9d9e74fe6d77ec5fbb7b63b`。证据目录里的 `walkthrough`、`recheck`、`keyboard`、`android-focus` 和 `filters` 为不同开发构建。`final` 只存这份走查包的结果。

## 统计与日期

[四个统计视角与返回路径实测](statistics.jpg)中，本月工资收入 1,000 元。进入工资明细后点底栏「统计」，仍为本月收入来源。季度收支结余为 889 元，支出明细只出现宵夜和买菜。系统返回恢复原季度。切换收支表、消费洞察、历年及二级分类统计也能正常操作。

按月选择 1 至 3 月再转按日，范围是 [1 月 1 日至 3 月 31 日](final/screenshots/24-month-days.png)。[无支出提示](final/screenshots/25-nodata.png)与这三个月的测试数据一致。12 月按整月或逐日选满后重开，分别保留[按月](final/screenshots/26-months.png)和[按日](final/screenshots/27-full-days.png)两种模式。

## 设备上的备份与恢复

[恢复过程截图](restore.jpg) · [修复前后对照](compare.jpg) · [系统文件回读与校验](final/logs/files.log)

| 操作 | 实测结果 |
|---|---|
| 重启 MuMu，检查设置 | `DailyQA` 保留原 3 笔、144 个子分类、15,000 元预算和 2 份快照。[预算弹窗](final/screenshots/28-budget.png)与[已用分类保护](final/screenshots/29-used.png)均可用。 |
| 另存并回读 | 在 `Download/Shunshou` 读回 15,483 字节的完整 JSON 和 352 字节的本年 CSV。两份文件的三条流水编号相同，金额、收支方向和 `NightSnack` 备注相符。 |
| 合并旧快照 | [合并预览](final/screenshots/35-merge.png)显示 0 笔新增、跳过 3 笔重复、补回 1 个分类。先切换到覆盖再取消，随后确认合并。[账本仍为 3 笔](final/screenshots/39-merged-settings.png)，子分类从 144 增至 145，预算保留 15,000 元。 |
| 覆盖旧快照 | [二次确认](final/screenshots/37-confirm.png)明确将替换流水、分类、图标与预算。确认后快照增加至 5 份，冷启动后[预算 6,000 元、剩余 5,889 元](final/screenshots/42-persisted.png)。 |
| 从系统文件选择器导入 | [CSV 合并](final/screenshots/43-import-csv.png)无重复入账，[预算与分类不变](final/screenshots/45-merged-csv.png)。选择[刚才另存的 JSON](final/screenshots/46-import-json.png)覆盖回原状态，先自动留存第 6 份快照。[恢复后](final/screenshots/47-returned.png)有 3 笔、144 个子分类，[重启后](final/screenshots/48-restored.png)预算仍为 15,000 元。 |
| 切回家庭账本 | [空账本实测](empty.jpg)显示 0 笔，可从明细直接记第一笔。空范围点 CSV 后仍选中 JSON。默认 16 个支出大类显示前 3 个及 [＋13](final/screenshots/53-group-count.png)。最后停在[重新启动的空账本](final/screenshots/54-empty-restart.png)。测试账本与其快照独立保留。 |

## 文件读写补测

在[独立临时目录](logs/local-restore.log)中建立两个账本，给 `DailyQA` 录入 3 笔，备份后删除未使用的 `Pass` 子类、调整预算。合并旧 JSON 后补回 1 个子类、跳过 3 笔重复，预算保留 15,000 元。再导入 CSV 不重复记账。覆盖旧 JSON 后冷启动的预算为 6,000 元，结余 889 元。最后用预留快照恢复到 144 个子类、预算 15,000 元，再切换账本重启，家庭账本仍为 0 笔。此项为文件读写测试，单独记录。

## 复现记录

下表记录各轮开发版中实际遇到的问题。它们与走查包的实测分开存放，方便按构建追溯。

| 场景 | 复现与处理 |
|---|---|
| 点金额还要再确认 | [1.0.1 原始面板](screenshots/before-amount.png)挡住部分分类和按键。金额卡改成行内输入框，与下方键盘共享光标、选区和金额。 |
| 删除、备注及短表单样式 | [第一次调整的删除框](walkthrough/screenshots/06-delete-confirm.png)已列出分类、金额、时间和备注，后续又修正金额右对齐。备注可[取消改动](recheck/screenshots/09-note-cancel.png)，分类编辑与预算沿用等宽操作按钮。 |
| 明细筛选占用首屏 | [旧版首屏](keyboard/screenshots/before-detail.png)上，搜索和日期始终展开。在空账本、直接进入明细或从概览、统计查看明细时，都应默认收起。 |
| 晚上进入记账 | [原先选中宵夜](keyboard/screenshots/before-meal.png)，由常用顺序决定。新记支出按打开时的本地时间选餐，编辑与再记一笔保留原分类。 |
| 切换收支及查找备注 | 原先选好[餐饮再切支出](walkthrough/screenshots/09-category-changed.png)会丢分类。[按金额排序](recheck/screenshots/05-search.png)时日期挤掉备注。现在仅清除冲突分类，按金额排序时单独显示备注。 |
| 统计返回与期间 | [系统返回跳回首页](walkthrough/screenshots/14-stats-back.png)，从[本月收入](recheck/screenshots/13-before-income.png)经明细点底栏统计会[切回本年支出](recheck/screenshots/14-before-tab.png)。现在保留来源页。按日选整月不再[自动改成按月](walkthrough/screenshots/18-mode.png)，按月选 1 至 3 月转按日不再[截止到 3 月 1 日](recheck/screenshots/15-before-days.png)。 |
| 空状态及计数 | [空明细](walkthrough/screenshots/01-empty-bills.png)原来引导重置，[无流水](walkthrough/screenshots/02-empty-backup.png)仍可选 CSV，[预览](walkthrough/screenshots/03-category-count.png)把子分类数用作大类数。现在提供首笔入口，无流水仅允许 JSON，剩余大类单独计算。 |
| 筛选重置 | 在有结果时按按钮文字操作，Android 将「重置筛选」与标题合并，点击中心会[误选其他分类](filters/screenshots/12-reset-inspect.png)。[记录的控件坐标](filters/logs/reset-before.log)与手指直接点击文字的结果不同。现在为按钮明确指定独立的语义范围和角色。 |
| 备份恢复 | 旧版[合并预览](walkthrough/screenshots/31-missing-category-notice.png)只显示新增流水数，[覆盖确认](walkthrough/screenshots/30-overwrite-risk.png)只提流水。现在明确新增分类和覆盖范围。 |
| 硬件输入 | 冷启动后[金额框已聚焦但没有收到数字](keyboard/logs/inline-focus.log)。加入硬件按键处理后，仍在[Android 首次输入](android-focus/logs/interaction.log)复现，原生页面启动时进一步为 Flutter 视图请求焦点。另修复 `2.50` 删除整数位再键入 `3` 变成 `30.50`，以及选中 `12+3` 的加号再改减号提前求值的问题。 |

## 过程证据

[走查包的设备环境](final/logs/device.log) · [操作日志](final/logs/mumu-actions.log) · [按钮、输入框与筛选状态](final/logs/interaction.log) · [应用进程日志](final/logs/mumu-app.log) · [源码指纹](logs/source-sha256.log) · [图片核验](logs/captures.log)

走查包保留 56 张原始设备截图，14 次按应用进程采样均未发现 Flutter 或 AndroidRuntime 错误标记。连同各轮复现共 146 张 PNG，已逐张核对尺寸、字节数和 SHA-256。[当前文件指纹清单](SHA256SUMS.txt)中仍可按路径核对本轮截图和日志，清单的 APK 项对应后续整合版。

走查包操作日志记录了三次中断。展开筛选时，Android 把汇总金额放进了输入框的提示文字，原脚本仅查正文，两次未找到「支出 ¥88.00」。读取提示文字并对照[组合筛选画面](final/screenshots/09-combined.png)后确认仅有一笔 88 元支出。另一次发生在打开设置前，读取页面控件超时。重新启动[同一台模拟器并核对安装包](final/logs/resume.log)后，已执行设置和备份操作。

[首页本月入口](final/screenshots/10-month.png)和统计进入明细时都默认收起筛选栏，重置可恢复原有三笔。另实测[左滑操作](final/screenshots/15-swipe.png)和[编辑回填](final/screenshots/15-edit.png)。

### 过程中的开发版本

- [旧版金额操作](logs/mumu-actions.log) · [第一轮走查](walkthrough/logs/mumu-actions.log) · [第二轮复查](recheck/logs/mumu-actions.log) · [队列补测](recheck/queue/logs/mumu-actions.log) · [冷启动排查](keyboard/logs/mumu-actions.log) · [原生焦点排查](android-focus/logs/mumu-actions.log)
- [折叠筛选首次复验](filters/logs/mumu-actions.log)保留五处中断。前台切换或控件暂时不可见时，截图、已记队列和排序各停止过一次。两次重置后的断言失败可由按钮与标题共用触控区域复现。按实际文字位置点按成功，随后为按钮单独划分语义节点。
- 第一轮按文字点「按时间」和「再记一笔」未命中，检查后为按钮和旁边文字共用可访问性节点。新按钮拥有独立节点。第二轮三次自动定位时页面已变化，中断记录保留在复查日志中。随后针对同机不同包名加入[前台校验](logs/foreground.log)。
- [分类管理](walkthrough/screenshots/19-categories.png)中实际尝试了[已用分类保护](walkthrough/screenshots/20-used-category.png)、[新建大类](walkthrough/screenshots/21-category-dialog.png)、[搜索](walkthrough/screenshots/22-lookup.png)、[增改子类和图标](walkthrough/screenshots/24-edit-child.png)、[调整大类顺序](walkthrough/screenshots/26-reorder.png)及[长按拖动](walkthrough/logs/drag.log)。早餐与中餐交换了位置，分类编号不变。
- [此前的断言失败节选](logs/regressions.log)和[本轮新增用例的失败节选](logs/new-cases.log)可对照最终测试结果。各轮有重复场景，测试总数只取最后一次全量运行。
- [上版首次安装与升级验证](../1.0.1/README.md)单独保留。本轮采用保留数据的覆盖安装。未在 iOS、实体手机或 Android 9 及以下系统上安装。
