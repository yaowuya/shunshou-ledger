# 顺手记 1.1.0（4）验证记录

2026-12-26 至 12-27，Windows 11、Flutter 3.47.8 stable、Dart 3.13.7、Android SDK 36。系统跟随和卡通版在 MuMu 7 的独立 Release 包上完成验证。真实数据仅在电脑内存中核对，设备上用的是三笔合成账目。

[三套主题四页截图](compare.png) · [33 张原图及摘要](mumu/README.md) · [性能与真实数据核验](optimization.md) · [完整验收结果](../../用户体验验收/05-验收执行记录/release-110-verified/逐项结果.md)

## Android 安装包

[顺手记 1.1.0 APK（本机产物）](../../../artifacts/shunshou-ledger-1.1.0.apk) · [构建日志](logs/build-release.log) · [签名及清单](logs/release-apk.log) · [与验收包和旧版的核对](logs/parity.log)

- 包名 `com.shunshou.shunshou_ledger`，版本 `1.1.0+4`，54,409,374 字节（51.89 MiB）。最低 API 24，目标 API 36。三种架构为 `armeabi-v7a`、`arm64-v8a` 和 `x86_64`。
- SHA-256：`92dfe8567140b3d8703f52af24bf16f4021b9a2fa0a87e152b6aa8169b2d2c3f`。
- 设备验证结束后重新构建。归档完整，APK v2 签名校验通过。签名证书和本机 1.0.2 成品一致，仍为本地调试证书，不是上架签名。APK 按项目约定不进 Git。
- 隔离包与交付包的 25 份 Flutter 源码、资源及依赖文件逐字节一致。19 份 Android 输入在统一换行、移除隔离包名与显示名称差异后相同。两次编译的 `libapp.so` 哈希不同，未将两包当作相同二进制文件。
- 本轮未用原包覆盖安装，未验证实体机和 iOS。Gradle 提示原生访问、`file_picker` 的 Kotlin 插件未来兼容性警告，本次构建退出码为 0。

## 如何检查主题

打开「设置」，向上滑过「分类与图标管理」，点击[主题外观](mumu/15-settings.png)。默认[跟随系统](mumu/16-picker-light.png)，手机使用浅色时显示原版白瓷，使用深色时显示黑夜。选择[卡通版](mumu/28-picker-cartoon.png)后保持亮黄色，不随系统变动。更换主题不更换账本，也不影响备份。

![同一套布局实测，左至右为原版白瓷、黑夜、卡通](compare.png)

上图按原比例缩放，标题位于截图之外。卡通版记账页在保存样本之后重新打开，常用分类按实际使用频率重排。不是更换了网格或交互。

## MuMu 验证

设备为 MuMu 7，Android 15（API 35），x86_64，1080 × 1920，480 dpi，逻辑尺寸 360 × 640。本机连接 `127.0.0.1:16608`。独立包为 `com.shunshou.shunshou_ledger.uatskin110b`，名称「顺手记验收」。未覆盖或清除原应用。`pilot/` 仅是此前候选包的试跑，不计入本轮。

| 检查 | 结果及证据 |
|---|---|
| 首次启动 | 新账本 0 笔，未设预算。[白瓷](mumu/01-first.png)切换到[黑夜](mumu/02-first-dark.png)，进程不变。 |
| 前台切换 | [已填中餐 18 元](mumu/03-entry-light.png)后切深色，[金额与选中分类不变](mumu/04-entry-dark.png)。打开备注填 `Lunch`，[深色](mumu/05-note-dark.png)切回[浅色](mumu/06-note-light.png)后草稿仍在。 |
| 记账与核算 | 中餐 18 元、买菜 10 元、工资 200 元。[明细](mumu/11-bills-dark.png)共 3 笔。预算 100 元，[剩余 72 元](mumu/09-home-light.png)，[净结余 172 元、储蓄率 86%](mumu/12-stats-dark.png)。 |
| 固定卡通 | 选择卡通后切换[系统深色](mumu/19-home-cartoon-dark.png)和[系统浅色](mumu/20-home-cartoon-light.png)，再于深色下[杀进程重启](mumu/21-restart-cartoon.png)。三张原图的 SHA-256 完全相同。 |
| 详情、删除与分类 | [中餐详情](mumu/24-detail-cartoon.png)与[删除确认](mumu/25-delete-cancel.png)显示金额、日期和备注，取消后仍为 3 笔。分类管理的[卡通](mumu/27-categories-cartoon.png)与[黑夜](mumu/30-categories-dark.png)显示相同使用次数。 |
| 恢复跟随 | 深色下切回跟随系统，[当前页立即变暗](mumu/29-settings-dark.png)。[重启仍为黑夜](mumu/32-restart-dark.png)，恢复系统原来的浅色后[显示白瓷](mumu/33-restored.png)。 |

[构建](logs/build-uat-verified.log) · [安装](mumu/install.txt) · [逐步操作](mumu/actions.txt) · [Android 系统模式读回、进程和颜色像素](mumu/mode.txt) · [截图完整性与复现对比](logs/screens.log)

通过 Android 的 `cmd uimode night` 切换并读回。每次切换前后检查前台包名和进程，结束恢复到 `no`。24 张页面统计了背景和卡片的精确色值。对比 5 组同主题概览图，去掉系统栏后像素差均为 0。9 次检查当前进程日志未见 Flutter 或 AndroidRuntime 常见异常标记。一次 ADB 读取屏幕密度失败，驱动在输入前停止。重新确认前台、已记 1 笔和空金额后继续，未重复保存。

## 自动化回归

- [格式检查](logs/format-verified.log)：51 份 Dart 文件无需更改。[全仓静态分析](logs/analyze-verified.log)：无问题。
- [默认测试](logs/test-verified.log) 121 条全部通过。最终[机器结果](../../用户体验验收/05-验收执行记录/release-110-verified/flutter.json)包含这 121 条和 864 条扩展测试，共 985 条，全部通过，0 跳过。Flutter 退出码为 0。复核源文件指纹与运行记录一致。
- [用例索引](../../用户体验验收/05-验收执行记录/release-110-verified/验收索引.html)按检查点统计，1,207 项中 1,125 项自动通过，0 项失败。82 项手工场景未逐项签收，所以[汇总脚本](logs/acceptance-verified.log)按约定返回 2。MuMu 的本轮主题走查单独记录，没有把它当作所有手工场景都已完成。

### 首轮问题与复测

[首轮](../../用户体验验收/05-验收执行记录/release-110/逐项结果.md)为 975 通过、7 失败、1 跳过。E59 暴露恢复前台时沿用旧预算进度，已修复缓存刷新。C35 改用受控月初时钟，增加前台跨月份校时检查，不再等每月第一天。补测了混合本地日期和夏令时缺口记录的排序，见[日历测试](logs/calendar-check.log)和[跨月测试](logs/month-check.log)。

其余 6 项的旧预期与[现行交互规则](../../设计与交互.md)冲突。B135 核对生僻字按可见字符保存及回填；B181、B184、B186 核对继续填写或确认放弃；C154 区分「生活＋购物」与「生活开支」；E191 同时检查界面不可误选和存储层拒绝错配。相应用例表与断言同步更新，保留历次报告。

[第二轮](../../用户体验验收/05-验收执行记录/release-110-final/逐项结果.md)的 F109 未等到导入成功提示。原断言和等待时间未改，[单独复跑](logs/import-retry.log)及最终整轮均通过。未将这一次波动改写为成功。
