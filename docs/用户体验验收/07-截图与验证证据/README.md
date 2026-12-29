# 截图与验证证据

## Android 1.4.0 应用截图

[当前应用介绍](../../../README.md)使用独立 Android 17 模拟器和 37 笔示例流水。[操作记录和原图](../../verification/1.4.0/README.md) · [13 张截图的 SHA-256](../../verification/1.4.0/screenshots.sha256)。

## Flutter 本地渲染

[四款交互主题：原型、旧版与本次实装对比](StudioNative/README.md) · [点开四个首页](StudioNative/interaction.png)。使用合成账本，独立于下方 Android 现场记录，不作为真机签收。

## Android 现场证据

以下 Android 记录使用独立验收包和合成数据。每次 `shot` 在对应动作日志中都有同名 PNG 的 SHA-256。操作成功仅说明命令已执行，判定还要核对画面、数据和断言。

## P1 修复复验

- [P1 安装记录](P1/install.txt) · [动作日志](P1/actions.txt) · [更换减号后等待求值](P1/05-minus-five.png) · [恢复 CSV 后再合并](P1/24-dedup.png) · [两笔共 17 元](P1/25-result.png)。这个包在预算连点时暴露了退场期间误触下层按钮的问题。
- [P1Budget 安装记录](P1Budget/install.txt) · [动作日志](P1Budget/actions.txt) · [连续点击后](P1Budget/04-after-double.png) · [重启后重开预算](P1Budget/08-confirmed.png)。含退场保护，只用这组图判定预算。两次走查及中途停步见 [P1 现场判定](../05-验收执行记录/20261226-p1-recheck/现场判定.md)。

## 首轮验收的两次构建

首轮的截图、断言和实际数据见 [首轮现场判定](../05-验收执行记录/20261226-final/现场判定.md)。

- [Android 安装记录](Android/install.txt) · [动作日志](Android/actions.txt) · [下载副本校验](Android/exports.txt) — 1.0.2+3，包名后缀 `uat1226`。主走查，四笔家庭账本与独立 Trip。JSON 和 CSV 另存至模拟器公共下载目录 `Shunshou`，校验仅针对当轮两个确切文件名，未导出真账。
- [Focus 安装记录](Focus/install.txt) · [动作日志](Focus/actions.txt) — 同版本、包名后缀 `uatfocus26`。验收中工作区出现 Android 启动焦点改动，按最新源码重新构建并补测首个输入框和中断。第二次走查没有重复第一轮所有步骤。两次构建均是 Android 15 x86_64，1080×1920、480 dpi，约 360×640 逻辑像素。构建时只在副本里更换 applicationId 和桌面名称。

## 1.3.1 与 1.3.2 的独立验收包

- [Brand131 安装记录](Brand131/install.txt) · [动作日志](Brand131/actions.txt) · [概览](Brand131/01-launch.png) · [六种外观](Brand131/themes.png) — 1.3.1，包名后缀 `uatbrand131`。记账入口与账本标识换成桌面图标同款的蓝瓷手账。428 步，93 张截图。
- [Brand132 安装记录](Brand132/install.txt) · [动作日志](Brand132/actions.txt) — 1.3.2，包名后缀 `uatbrand132`。默认预选早餐、分类块收小、数字键盘加高。63 步，16 张截图。
- [空账本首屏](Brand132/01-empty-top.png) → [上滑后](Brand132/02-empty-scrolled.png) | 两张逐字节相同，引导无需滚动。
- [记账页](Brand132/03-entry-default.png) → [键入 8 元](Brand132/04-amount.png) → [已记回执](Brand132/05-receipt.png) | 早餐默认带勾，十二格常用与四排按键同屏。
- [概览](Brand132/06-overview.png) → [明细](Brand132/07-detail.png) → [设置](Brand132/08-settings.png) | 1 笔、¥8.00、记录 1 天。
- [重启后](Brand132/09-after-restart.png) → [草稿 12](Brand132/10-draft-12.png) → [重启后](Brand132/11-restart-draft-12.png) → [重进记账页](Brand132/12-entry-queue-empty.png) | 未保存的 12 元不入账，回执为空。
- [草稿 20](Brand132/13-draft-20.png) → [重启后](Brand132/14-restart-draft-20.png) | 未保存的 20 元不入账。
- [待删除](Brand132/15-pending-delete.png) → [重启后](Brand132/16-kept.png) | 停在确认框结束进程，早餐仍在。

## 按任务读图

| 画面 | 对照要点 |
|---|---|
| [初装](Android/01-home.png) → [上滑](Android/02-first.png) → [明细空态](Android/03-empty-bills.png) | 首屏底栏主入口可达，但概览空态说明截断。明细同一任务的按钮完整 |
| [无流水设置](Android/04-settings.png) · [无快照](Android/05-history.png) · [空统计](Android/06-stats.png) | 家庭账本 144 子类，未设置预算，无虚构统计 |
| [打开记账](Android/07-entry.png) → [编辑备注](Android/08-note.png) → [已备注](Android/09-draft.png) → [返回](Android/10-lost.png) → [重进](Android/11-reopen.png) | 系统返回丢弃未保存金额及已确认备注；与已保存流水丢失区分 |
| [已记 8 元](Android/12-saved.png) → [草稿 12](Android/13-incomplete.png) → [重开](Android/14-restart.png) → [明细](Android/15-bills.png) → [新队列](Android/16-new.png) | 只有已保存的 8 元 |
| [买菜](Android/17-grocery.png) → [切收入](Android/18-income.png) → [连记](Android/19-queue.png) → [四笔](Android/20-sum.png) → [设预算](Android/21-budget.png) → [概览](Android/22-home.png) | 支出 8 + 10 + 10，工资 200，预算 100 |
| [两笔生活开支](Android/23-group.png) → [横滑](Android/24-labels.png) → [一笔生活开支](Android/25-label-change.png) | 两种口径同名，购物那笔消失 |
| [详情](Android/26b-detail.png) → [确认](Android/27-confirm.png) → [取消](Android/28-cancel.png) | 删除不误触，金额时间仍在 |
| [结构](Android/29-structure.png) · [结余](Android/30-flow.png) → [支出明细](Android/31-drill.png) → [返回](Android/32-return.png) · [来源](Android/33-income.png) · [洞察](Android/34-insight.png) | 期间为 12 月 1–26 日，支出 28、收入 200、净结余 172、储蓄率 86%，日均 1.08 |
| [搜索](Android/35-search.png) → [收起](Android/36-collapsed.png) | 10.00 命中两笔，收起后摘要保留。该模拟器未弹出软键盘 |
| [备份范围](Android/37-backup.png) → [隐私提醒](Android/38-generated.png) → [改预算](Android/39-edited.png) → [快照](Android/40-stored.png) → [合并](Android/41b-preview.png) → [覆盖](Android/42-replace.png) → [确认](Android/43-safety.png) → [取消](Android/44-cancelled.png) | 合并预览跳过四笔，覆盖预览和最终确认给出 6000 → 100。取消后 6000 仍在 |
| [确认恢复后重启](Android/45-restored.png) → [设置](Android/46-settings.png) → [保护快照](Android/47-safety-copy.png) → [反向预览](Android/48-safety-preview.png) | 恢复后预算 100；新增快照仍能预览覆盖前的 6000 |
| [JSON 另存](Android/49-json.png) · [CSV](Android/50-csv.png) · [最近快照](Android/51-saved.png) | 以下载目录文件解析结果为准，不只看成功提示 |
| [支出分类](Android/52-categories.png) → [已用保护](Android/54-protected.png) → [收入分类](Android/55-income-categories.png) | 16/127 与 3/17，早餐已用 1 笔不可删 |
| [切换面板](Android/56-picker.png) → [Trip](Android/57-trip.png) → [空统计](Android/58-empty-stat.png) → [空概览](Android/59-trip-home.png) → [空快照](Android/60-trip-files.png) | 新账本不继承家庭预算或快照 |
| [编辑](Android/61-trip-income.png) → [删除未用大类确认](Android/62b-confirm-group.png) → [删空](Android/63-no-income.png) → [错误网格](Android/64-wrong-grid.png) → [未选分类](Android/65-unselected.png) → [误选拦截](Android/66-mismatch.png) → [仍为零笔](Android/67-no-rows.png) → [原账本](Android/68-family.png) → [原概览](Android/69-home.png) | 仅对 Trip 测试账本执行清空收入组。未写入错误流水 |
| [冷启](Focus/01-cold.png) → [首次键入](Focus/02-keys.png) → [备注](Focus/03-memo.png) → [保存](Focus/04-save.png) → [明细](Focus/05-note-bill.png) → [核对删除](Focus/06-delete-memo.png) | 首次 18.5 → 中餐 18.50，备注 Lunch，随后确认删除测试账 |
| [第一笔](Focus/07-breakfast.png) → [设置](Focus/08-settings.png) → [重开](Focus/09-reopen.png) → [未存 20](Focus/10-pending.png) → [重开](Focus/11-not-saved.png) → [待删除](Focus/12-delete-pending.png) → [重开](Focus/13-not-deleted.png) | 分别结束应用进程再启动，8 元始终只出现一次 |
| [已有一份](Focus/14-history.png) → [未确认覆盖](Focus/15-pending.png) → [重启](Focus/16-restart.png) | 本轮直接在确认框中结束进程，未确认不产生新快照 |
| [概览](Focus/17-before-back.png) → [重新打开](Focus/18-from-root.png) | 系统返回后重启仍为早餐 8 元 |
| [输入首个 9](Focus/19-no-match.png) → [第二个 9](Focus/20-second-key.png) → [再点框补输](Focus/21-refocused.png) | 零命中后再次按键没有生效，重新点框才变成 99。详见 Focus 动作日志 |
| [预算 6000](Focus/22-current.png) → [覆盖预览](Focus/23-lower.png) → [未确认退出](Focus/24-before-stop.png) → [重启](Focus/25-later.png) | 原快照没有预算，重启仍保留当前预算，未自动覆盖 |
| [0+](Focus/26-zero.png) → [换减号](Focus/27-minus.png) → [5](Focus/28-result.png) · [正常减法](Focus/29-direct.png) → [等号](Focus/30-equals.png) → [明细](Focus/31-no-extra.png) | 换运算符后出现可保存的正数 5，直接做 0−5 则正常，本次未误入账 |

## 如何解读停步

第一次点流水时坐标在行下方，第一次点快照名时 Android 将整张卡片合并成一个节点，点击中心未打开预览。脚本未找到预期动作即停止，校正位置后用 26b、41b 留图。26、41、53 记录未切页的尝试，不作为详情、预览或编辑成功的证据。测试期间前台切换时，应用包名保护使脚本停止，重新打开验收包后从 62-resume 继续。日志 `errors` 仅扫描当时进程的 Flutter 和 AndroidRuntime 错误关键字，不代表全程没有崩溃。
