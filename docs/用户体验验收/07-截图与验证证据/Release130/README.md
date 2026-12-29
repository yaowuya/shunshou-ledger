# MuMu 设备证据 · 1.3.0（6）

[汇总报告](../../../verification/1.3.0/README.md) · [逐步操作](actions.txt) · [截图 SHA-256](screens.sha256) · [初次安装](install.txt) · [同一验收包更新](final-install.txt)

2026-12-27，MuMu Android 15，x86_64，360 × 640 逻辑像素。原始 PNG 尺寸均为 1080 × 1920。本轮在 `com.shunshou.shunshou_ledger.uatux130` 中操作，模拟流水由界面逐笔录入。程序在操作前及截屏后核对前台窗口，重启只针对这个包。没有操作日常使用的正式包。

## 先看这几组

| 操作 | 设备原图 |
|---|---|
| 更新后仍有早餐 8 元，搜索无结果可继续输入 | [概览](14-after-update.png) · [9](15-none.png) · [续输成 99](16-still-focused.png) |
| 选地铁、输入算式、浏览大类、搜索再选择 | [常用网格](17-entry.png) · [浏览](18-group.png) · [结果](19-results.png) · [勾选](20-selected.png) |
| 先记 23，再填 7，回填前一笔改为 21 | [保存](21-saved.png) · [修改中](22-edit.png) · [恢复 7 元草稿](23-restored-draft.png) |
| 取消删除、再确认、撤销及连记 | [菜单](24-more.png) · [核对](25-delete.png) · [已删](26-removed.png) · [撤销](27-undone.png) · [另记晚餐](28-dinner.png) · [三笔合计](29-receipts.png) |
| 收起后逐个解除条件 | [原始四笔](30-ledger.png) · [组合条件](31-filtered.png) · [输入 7](32-search.png) · [去日期](33-without-date.png) · [去关键词](34-cleared-word.png) · [去分类](35-expenses.png) · [去方向](36-all.png) |
| 明细中取消删除，不影响原账 | [确认弹窗](37-details-confirm.png) · [回到详情](38-kept.png) |
| 统计下钻再返回 | [收支结余](40-net.png) · [三笔支出](41-expenses.png) · [返回](42-return.png) · [概览](43-overview.png) |
| 薄荷留白 | [选择](50-mint-picker.png) · [已选](51-mint-settings.png) · [冷启动](52-mint.png) · [记账](53-mint-entry.png) |
| 午夜节拍 | [选择](54-midnight-picker.png) · [已选](55-midnight-settings.png) · [冷启动](56-midnight.png) · [记账](57-midnight-entry.png) |
| 蓝调海岸 | [选择](58-coast-picker.png) · [已选](59-coast-settings.png) · [冷启动](60-coast.png) · [记账](61-coast-entry.png) |
| 周末小票 | [选择](62-receipt-picker.png) · [已选](63-receipt-settings.png) · [冷启动](64-receipt.png) · [记账](65-receipt-entry.png) |
| 恢复原偏好 | [周末小票勾选](66-receipt-picker.png) · [深色明细](67-midnight-filter.png) · [跟随系统](68-system.png) · [结束时的概览](69-finish.png) |

共 62 张设备原图。编号按走查阶段分段，39 和 44–49 未使用。初测包 13 张，最终包 49 张。[校验记录](../../../verification/1.3.0/logs/mumu-checks.txt)包括四个主题的背景与强调色像素、主要入口坐标和 19 次进程日志扫描。

## 如何看日志

`tap` 按设备当前的可访问性节点点击，方括号是像素边界。`p` 使用 360 × 640 的逻辑坐标。`see` 和 `absent` 检查 Android 节点的文字，`field` 点当前输入节点，`input` 用模拟器键盘输入。`shot` 后记下保存时的文件摘要。`errors` 只检查该时刻验收应用进程中的异常、崩溃和溢出标记。屏幕判断同时核对图片与数据。

01–13 来自初测包。日志有两次查找「没有符合条件的账单」中止，第一次点击落在合并后的页头，第二次屏幕已有空状态但系统节点未单独报告。分离语义区域后重新构建，先核验安装包哈希再保留数据覆盖同一验收包。截图 14 起属于最终包，同一输入动作的复测见 15、16。

另一次「共 4 笔」检查时，系统将下拉手柄与关闭按钮都报告为「关闭」。点到手柄后按一次返回，只收起了本次列表。核对仍在记账页后点左上角返回，完整 4 笔和收支合计见 30。保留上述中止记录，方便复核。
