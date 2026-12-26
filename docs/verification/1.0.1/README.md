# 顺手记 1.0.1 · 新装、升级与记账页验证

2026-12-26 在两台 MuMu Android 15 实例上验证。全新安装为 0 笔，1.0.0 覆盖升级后原始六笔样例移入可恢复的本地快照。已验证新增、编辑、查看和删除一笔带备注的测试流水，并在删除后冷启动确认没有重新生成示例。

![旧版、新版和连续记账对比](compare.jpg)

## 页面变化

使用 1080 × 1920、480 dpi 的同尺寸设备原图，在横坐标 118 处测量首行数字键白色区域上缘至最后一排下缘，含按键间隔，未计外边框。数字区从 606 减至 495 个物理像素，缩短约 18.3%。常用分类从 8 项上限调整到 12 项，按当前账本支出频率排列。此设备首屏和保存一笔之后均可直接点到四列三行，日期快捷键和「备注」入口合用一行。[测量记录](logs/layout.log) · [旧页](../screenshots/58-final-entry.png) · [新页](screenshots/02-categories.png) · [连续记账](screenshots/05-queue.png)

## 安装与交互

| 场景 | 结果与证据 |
|---|---|
| 7 号全新安装 | [安装前无同名应用](logs/clean-device.log)，[安装成功](logs/fresh-install.log)。[首页](screenshots/01-empty-home.png)显示空账本、收支为 0，未设置预算。 |
| 1 号覆盖升级 | [保留应用数据覆盖安装](logs/upgrade-install.log)后，[家庭账本 0 笔](screenshots/upgrade-home.png)，原预算保留。打开[升级前快照](screenshots/upgrade-snapshot.png)，[预览可恢复 6 笔](screenshots/upgrade-restore-preview.png)。取消后重启仍为 0 笔。 |
| 补记和备注 | 7 号选择第 12 个「手机话费」、昨天和 12 元。[点开备注](screenshots/03-note.png)填写 `MuMuNote`，完成后显示[已备注](screenshots/04-note-ready.png)。保存后队列能[回填备注](screenshots/06-note-edit.png)。 |
| 重启及常用排序 | 冷启动后[明细](screenshots/07-stored-note.png)和[详情](screenshots/08-detail.png)均保留金额、日期和备注。再次进入记账页时，[手机话费排在首位](screenshots/09-reordered.png)。仅删除这笔测试流水后[重启仍为空](screenshots/10-restart-empty.png)。 |

## 构建与测试

- 本地交付包 `artifacts/shunshou-ledger-1.0.1.apk`，版本 1.0.1+2，Release 构建，使用本机调试证书。包含 armeabi-v7a、arm64-v8a 与 x86_64。两台设备端安装包的 SHA-256 与交付包一致。[构建](logs/android-release.log) · [签名和版本](logs/release-apk.log) · [设备核验](logs/installed-sha256.log) · [文件指纹](SHA256SUMS.txt)
- [旧版复现摘要](logs/before-summary.log) · [静态分析无问题](logs/analyze.log) · [66 项测试全部通过](logs/tests.log)。自动化覆盖新装、混合流水、升级失败保护、快照恢复、日期、已备注回填、窄屏及常用分类上限。
- [操作与断言](logs/mumu-actions.log)保留了三次过程异常。7 号实例曾离线，重启时旧连接已不存在，因此两次启动检查未成功。重新连接并确认没有已安装包后完成全新安装。编辑备注时第一次系统返回只关闭输入法，过早检查「已备注」未通过。确认面板仍在，第二次返回关闭面板后复查通过，原备注完好。[运行日志](logs/mumu-app.log)中六次按应用进程采样均未发现 Flutter 或 AndroidRuntime 错误标记。
- 本次设备验证仅覆盖 Android 15 模拟器。未在 iOS 或实体手机上安装。此版本升级后本地存储为版本 2，旧版应用不支持直接读取该格式。导出 JSON 仍使用原有版本 1 格式。
