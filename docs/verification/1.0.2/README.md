# 顺手记 1.0.2 · 交付与复测

## 明细与三餐

明细默认只显示一行分类筛选。点右侧「筛选」展开搜索框和时间，再点「收起」隐藏这两行，保留搜索词、日期、收支和分类条件。点「重置筛选」恢复全部记录。横滑分类时，筛选按钮固定在右侧。

![明细首屏对照与晚餐预选](delivery/detail.jpg)

新记支出按打开页面时的设备本地时间，11 点前预选早餐，11 点起预选中餐（午餐），17 点起预选晚餐。常用仍最多 12 项，列表已满时只给当餐留出末格。改过分类名称或排列顺序仍按原编号选择，已删除的分类不会被重建。手动改选后不会随着输入跳回。编辑与再记一笔沿用原账单分类。

## 核验范围

| 检查 | 结果与依据 |
|---|---|
| 安装包 | `artifacts/shunshou-ledger-1.0.2.apk`，1.0.2+3，54,081,542 字节，Android 7.0 及以上，包含 arm64-v8a、armeabi-v7a 和 x86_64。Release 构建使用本机调试证书，供本地验收。[构建](delivery/logs/build.log) · [验签](delivery/logs/apk.log) · [源码指纹](delivery/logs/sources.log) |
| 默认测试 | [16 个文件、105 项全部通过](delivery/logs/tests.log)。覆盖三餐时段边界、常用满 12 格、空分类、编辑回填、输入法避让、持久化和升级保护。 |
| 独立复查 | 从已有验收脚本选取[14 项边界用例](release/logs/accept-selected.log)和[4 项写入失败重试及分类联查](release/logs/disk-retry.log)，本次均通过。单列记录，未重新执行整份用户体验验收用例库。 |
| 补测 | [8 项布局和数据验证](release/logs/extra.log)全部通过。在 320、360、390、430 四种逻辑宽度下，横滑分类时按钮位置固定，收起搜索和日期栏均腾出 94 个逻辑像素。另测了 115% 和 130% 字体、搜索后跨页返回、账本隔离与文件恢复。 |
| 代码检查 | [格式检查](delivery/logs/format.log)和[全仓静态分析](delivery/logs/analyze.log)通过。构建日志保留 Gradle 原生访问和 `file_picker` 的 Kotlin 插件迁移警告。 |

**安装包 SHA-256** `bc317cf4ebbbbbff5d2d70a8bb1cc1d2437786571f794259a156c50e62bad0d9`

## MuMu 7 号交付包实测

[安装记录](delivery/logs/install.log)中的设备 SHA-256 与本地文件一致。Android 15，1080 × 1920，480 dpi，约 360 × 640 逻辑像素。原来只能看到两笔完整流水，新版[默认首屏](delivery/screenshots/09-list.png)能看到三笔。首笔卡片顶边从 y=1035 上移至 y=684，减少 351 个物理像素，即 **117 个逻辑像素**。其中单独收起搜索与日期节省 94 个逻辑像素，其余来自移除未筛选时重复的笔数和时间摘要。见[像素测量](delivery/logs/layout.log)。

![金额输入和草稿提醒](delivery/entry.jpg)

[交付包操作日志](delivery/logs/mumu-actions.log)和[控件状态](delivery/logs/interaction.log)记录了首笔入口、晚餐预选、行内输入 88、备注居中与放弃、连续无匹配搜索和两次重置。使用测试账本[连续两次点击保存预算](delivery/logs/double-tap.log)后，仍在[设置页](delivery/screenshots/07-saved.png)，可以重开预算弹窗。最后切回家庭账本，[重启后仍为 0 笔](delivery/screenshots/14-finished.png)。[13 张原图已核验](delivery/logs/captures.log)，[4 次应用日志采样](delivery/logs/mumu-app.log)均未发现 Flutter 或 AndroidRuntime 错误标记。

## 上一轮整合版补充证据

本节图片、18 项独立复查和 8 项补测使用了 `e9e0aa67…` 整合版。与交付版相比，仅差预算弹窗关闭动画期间的防误触及对应测试。[整合版源码](release/logs/sources.log) · [104 项回归](release/logs/tests.log) · [安装记录](release/logs/install.log)

- 22 点从空账本点「记录第一笔」，预选了晚餐。金额框直接键入 88，填写备注后返回，选择继续填写仍为 88 元，再次退出选择放弃后保持 0 笔。早餐和中餐在固定时间测试中验证，未修改模拟器时钟。备注与退出确认均在[可见安全区中心](release/logs/dialogs.log)。
- 依次点 `0`、`+`、`−`、`5` 后，[金额框中为 `0-5`](release/screenshots/06-zero.png)，右下角是等号。求值后[金额清空](release/screenshots/07-zero-equals.png)，没有产生正数账单。

![搜索连续输入和折叠保留](release/search.jpg)

- 一次点击搜索框，输入 `X` 无匹配，直接输入 `Y`，得到 `XY`。收起后摘要仍显示 `XY`，重开后输入框也保留 `XY`。清空搜索，选择今天、一日三餐和支出，收起后只显示 88 元宵夜。按文字点重置恢复 3 笔。概览图例跳转后显示[生活＋购物](release/screenshots/15-group.png)。
- 测试账本 `DailyQA` 重新保存预算后仍停留在设置页。使用首轮产生的 [CSV](release/screenshots/17-csv.png) 和 [JSON](release/screenshots/18-json.png) 快照合并，两次均跳过 3 笔重复。合并后仍为[3 笔、144 个子分类、预算 15,000 元、6 份快照](release/screenshots/19-settings.png)。已切回空家庭账本，[重启后仍为 0 笔](release/screenshots/20-restarted.png)。
- [操作日志](release/logs/mumu-actions.log)保留一次切换前台时主动中止的备注操作。切回目标应用后核实 88 元仍在，再完成备注验证。搜索时 Android 将无匹配提示与编辑框合并，展开状态只读到 `XY`，已用截图和收起后的独立文本核实提示。共核验[20 张整合版原图](release/logs/captures.log)，[5 次进程日志采样](release/logs/mumu-app.log)均无 Flutter 或 AndroidRuntime 错误标记。[设备断言](release/logs/interaction.log)记录了金额、时间、按钮边界与查询状态。

## 这轮补测的交互

- 第一个搜索字符就没有匹配结果时，输入框仍保留焦点，可直接续输和退格。系统键盘弹出时底栏让位。概览图例「生活开支」进入的汇总范围显示为「生活＋购物」，能与单独的「生活开支」区分。
- 金额卡可直接编辑，与页面键盘共用光标和选区。多行金额粘贴会被整次拒绝。首项是 0 时，把加号改成减号不会将第二项变成可直接保存的正金额。退格删除整数位后重输数字不会多出一个 0。
- 已确认新增或改写的非空备注后，退出未保存的记账页会提示继续填写或放弃。备注输入和存储都按可见字符计数，最多 2,000 个。空白页仍可直接返回。
- 紧凑屏首页把空状态和「记录第一笔」放在同一行。收入分类为空时提供添加分类提示。窄至 280 逻辑像素时，设置页的备份卡片仍可操作。
- 预算写入期间防止重复提交和重复返回。冲突副本导出 CSV 时保留来源编号。8 元与 9 元同编号的两笔冲突流水经过导出、覆盖恢复和重新合并后，合计仍为 17 元。普通无冲突 CSV 仍为七列。

[八项问题修复前的断言](release/logs/before.log)可对照整合版测试结果。多行粘贴用 Flutter 剪贴板模拟验证，系统键盘遮挡用模拟窗口边距验证。未在 iOS 或实体手机上安装。

## 如何复查

验收仅使用备用 MuMu 7 号实例，测试记录位于 `DailyQA`，主实例未安装本次包、未清除任何应用数据。各轮构建的版本显示均为 1.0.2+3，请用文件指纹区分。

- `delivery/` 为当前交付包证据，`release/` 为上一次整合版复测。[文件指纹](SHA256SUMS.txt)涵盖当前安装包和归档图片、日志。
- [首轮完整走查](walkthrough.md)对应 `1d72ee75…` 的较早构建。保留 56 张该包的原图、[统计与日期](statistics.jpg)、[查账与恢复对照](compare.jpg)、[备份与恢复](restore.jpg)及[系统下载目录的文件核验](final/logs/files.log)。其中的 `final/` 为首轮走查目录，历史测试数量和之后的整合版分开统计。
