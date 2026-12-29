<p align="center">
  <img src="assets/porcelain-book.svg" width="72" alt="顺手记蓝瓷手账图标">
</p>
<h1 align="center">顺手记</h1>
<p align="center">一本留在手机里的收支账本。无需注册，离线也能记账、查账和看统计。</p>
<p align="center">
  <a href="https://github.com/yaowuya/shunshou-ledger/releases">已发布版本</a> ·
  <a href="docs/guide.md">使用手册</a> ·
  <a href="docs/guide.md#数据和备份">备份与换机</a>
</p>

| 本月概览 | 记一笔 | 账单明细 |
|:---:|:---:|:---:|
| [![白瓷概览：本月支出、收入和剩余预算](docs/screenshots/overview.png)](docs/screenshots/overview.png) | [![记一笔：选中饮料酒水，输入 16.50 元](docs/screenshots/classic-entry.png)](docs/screenshots/classic-entry.png) | [![账单明细：按日期列出每笔消费和当日合计](docs/screenshots/classic-bills.png)](docs/screenshots/classic-bills.png) |

*图片来自顺手记 1.4.0 在 Android 模拟器上的实际运行画面。账目为示例，点图可看原图。*

## 从一杯拿铁开始

第一次打开，顺手记会建好一个空的「家庭账本」。点底栏中间的 **＋ 记一笔**，选「饮料酒水」，输入 `16.50`，写下备注「燕麦拿铁」，点「保存」。

- **连续记几笔**：保存后可以接着输入。两件东西一起结账，直接输入 `18 + 5`，按 `=` 再保存。记错了，在刚保存的那笔账旁点「修改」。
- **回头查一笔**：在「明细」搜索「拿铁」、金额或分类，也可以按日期和收支筛选。打开[账单详情](docs/screenshots/detail.png)就能修改、删除或再记一笔。
- **分开记不同用途的钱**：点[设置里的当前账本](docs/screenshots/settings.png)，可以为旅行另建一本账。每本都有自己的流水、两级分类和月预算。

## 同一本账，四种看法

在 **设置 → 主题外观** 切换。默认「跟随系统」会在白瓷和黑夜之间切换，卡通版保留同样的布局。下面四款各有自己的首页，换主题不会改动账目。

| 薄荷留白 | 午夜节拍 | 蓝调海岸 | 周末小票 |
|:---:|:---:|:---:|:---:|
| [![薄荷留白：钱包卡片显示本月支出和预算进度](docs/screenshots/mint.png)](docs/screenshots/mint.png) | [![午夜节拍：近七天支出柱状图，最高日突出显示](docs/screenshots/midnight.png)](docs/screenshots/midnight.png) | [![蓝调海岸：海湾上方显示平均每天可用的预算](docs/screenshots/coast.png)](docs/screenshots/coast.png) | [![周末小票：今天三笔消费按时间排成一张收据](docs/screenshots/receipt.png)](docs/screenshots/receipt.png) |

- **薄荷留白**：本月花了多少、预算还剩多少，放在同一张钱包卡里。点收入可查这个月的进账。
- **午夜节拍**：点近七天里的任意一根柱子，看那天买了什么。没有记录的日子也能直接补记。
- **蓝调海岸**：把剩余预算平分到月底，今天也算一天。图里还剩 ¥1,488.20，分给 3 天，每天可用 ¥496.06。这个数字是预算参考，不是账户余额。
- **周末小票**：把今天的流水排成一张小票。收入单列，点支出合计查全天，点条码查本月。

这四款主题都可以点页头的眼睛隐藏金额，切到明细、详情和统计时仍然生效。

## 看看钱花在了哪里

| 月度收支 | 支出结构 | 消费洞察 |
|:---:|:---:|:---:|
| [![月度统计：预算、本月结余和四组支出占比](docs/screenshots/stats.png)](docs/screenshots/stats.png) | [![支出结构：展开家庭支出可看到房租和电费](docs/screenshots/analysis.png)](docs/screenshots/analysis.png) | [![消费洞察：高频消费、支出峰值和大额支出](docs/screenshots/insights.png)](docs/screenshots/insights.png) |

示例账本里，「一日三餐」这个月花了 ¥486.80。点这组金额，就能按天查看每笔账。「消费洞察」还能告诉你哪一餐记得最多：这个月是中餐，8 笔共 ¥214.80。

「详细统计」还可以看[收支结余](docs/screenshots/cashflow.png)和收入来源，按月、季度、年或自定义日期比较。返回时会保留刚才选的时间范围。

## 数据留在哪里？

账本保存在手机的应用私有目录中。打开应用或返回前台时，顺手记会检查当天的本地备份，每本保留最近 7 份自动快照。

**换机、卸载或清除数据前，请先把备份另存到应用之外。** 在「设置 → 生成本地备份」选择「JSON 完整账本」和「全部记录」，生成后点「另存到下载目录」或「另存到文件夹」。换机后用「从本地文件导入」预览恢复。想用表格看流水，也可以导出 CSV。

- 账本和导出文件是明文。隐藏金额只影响屏幕显示，不会加密文件。
- 可按账本配置 WebDAV，手动上传或开启每日备份。启用百度网盘的版本只需登录并授权，即可将账本备份到固定的应用目录。普通离线 APK 提供本地备份和 WebDAV。[查看网盘说明](docs/guide.md#备份与网盘)

---

[使用手册](docs/guide.md) · [设计与计算规则](docs/设计与交互.md) · <a id="核心代码分层"></a>[开发、构建与验证](docs/development.md)
