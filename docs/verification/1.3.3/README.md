# 顺手记 1.3.3（9） · 记一笔版面精修、单包更新与 WebDAV 诊断验证

2026-12-28 · Android 15 · MuMu（`127.0.0.1:16608`）1080 × 1920，480 dpi，逻辑尺寸 360 × 640。按新规则，模拟器只保留并原地覆盖更新单一验收包 `com.shunshou.shunshou_ledger.uatpolish133`（未安装常规正式包，也未触碰其他模拟器实例）。

[本机通用 APK](../../../artifacts/shunshou-ledger-1.3.3.apk) · [APK 校验日志](logs/apk.txt) · [测试汇总](logs/tests.txt) · [格式检查](logs/format.txt) · [静态分析](logs/analysis.txt) · [源文件哈希](logs/source.sha256)

## 改了什么

1. **记一笔版面精修**（[entry_page.dart](../../../lib/presentation/entry/entry_page.dart)）
   - 改用扣除安全区后的可用高度 `h` 计算键高：`baseKey = (h * .069).clamp(36.0, 50.0)`，有「已记」回执时先限幅再乘 `0.9` 并重新限幅到 `36–50`，避免真机 24 dp 状态栏占高后挤压分类块。
   - 紧凑模式下格间距按网格高度缓步取 `6 / 5 / 4`（`>= 154` 保持 `6` dp），格高范围 `42–82` dp。
   - 分类格内部按高度成比例缩放：图标 `(h * .48).clamp(23, 34)`、文字 `(h * .22).clamp(11, 12.5)` 行高 `1.15`、圆角 `(h * .22).clamp(11, 14)`、间距 `2 / 3`；选中角标改为与边框/文字同色的 `14 / 15` dp 圆点加 `1` dp 底色描边与 `onAccent` 勾号。
   - 键盘圆角收为 `11`（`+`/`−` 为 `10`），数字字号随键高取 `(h * .40).clamp(17, 20)`，恢复空金额「返回」键与其他辅助键一致的细边框。
   - 对齐 [entry_layout_test.dart](../../../test/entry_layout_test.dart)（恢复 `B198` 的 `52 / 48` 格高下限）、[B-记一笔.md](../../用户体验验收/02-用户验收用例/B-记一笔.md)（明确 `B199` 的 `44` dp 为外框高）和[设计与交互.md](../../设计与交互.md)。

2. **MuMu 验收单包覆盖更新**（[install_android.py](../../用户体验验收/04-自动化验收脚本/install_android.py)、[build_android.py](../../用户体验验收/04-自动化验收脚本/build_android.py)、[验收脚本说明](../../用户体验验收/04-自动化验收脚本/README.md)）
   - 已安装的同一个 `.uat*` 验收包改为 `adb install -r` 覆盖更新，保留账目与配置；若模拟器上已存在其他 `.uat*` 副本则直接报错拦截，避免出现多个同名同图标的「顺手记验收」。常规包名 `com.shunshou.shunshou_ledger` 依然受正则保护，不会被覆盖。
   - 经用户确认已卸载 `uatbrand131` 与 `uatbrand132`，仅保留 `uatpolish133`。

3. **WebDAV 错误诊断与子目录提示**（[webdav.dart](../../../lib/data/remote/webdav.dart)、[backup_page.dart](../../../lib/presentation/settings/backup_page.dart)、[webdav_test.dart](../../../test/webdav_test.dart)）
   - `PROPFIND` 目录测试返回非 `207` 时带上 HTTP 状态码。
   - 区分 `401`（账号或应用密码不正确）与 `403`（无此目录操作权限，可能为根目录）。
   - 上传 `PUT` 失败时按状态码给出安全中文提示并附带状态码（`404`/`409`、`405`、`423`、`429`/`503`、`507` 及通用 `HTTP $status`），仍不读取错误正文、不泄露账号/密码/域名，保留 `If-None-Match: *` 防覆盖和禁重定向。
   - 配置表单提示补充填写已创建的子目录（如坚果云需先建文件夹，不能填 `/dav/` 根目录）。

## Android 安装包

`shunshou-ledger-1.3.3.apk`（随 GitHub Release `v1.3.3` 分发，按惯例不入 Git）· **57,058,755 字节（54.42 MiB）** · 包名 `com.shunshou.shunshou_ledger` · `versionName 1.3.3`、`versionCode 9` · 最低 API 24，目标 API 36 · `armeabi-v7a`、`arm64-v8a`、`x86_64`。

SHA-256：`63aa0d28ffa709f056fcb50f8942855227fdcdcb8c093e8efd3ab7c7b5ac4d44`

- [APK 校验日志](logs/apk.txt)：归档完整、三种 ABI 齐全、APK Signature Scheme v2 验签通过、16 KiB ZIP 对齐通过、含桌面图标原稿与分类资源、不含账本文件或个人配置，未新增权限。
- Release 使用本机调试签名，仅适合本地/测试安装，商店分发需另配正式签名。

## 自动与实机验证

- **静态与格式**：`dart format --output=none --set-exit-if-changed lib test` 77 个文件 0 改动；`flutter analyze --no-pub lib test` 无问题（见[格式日志](logs/format.txt)、[分析日志](logs/analysis.txt)）。
- **测试**：分三批覆盖全部 35 个默认测试文件 + 9 份扩展验收脚本共 **1,135 条全部通过，0 失败**（默认 271 条与其余 6 份扩展 582 条均在 `1.3.3+9` 版本上重跑；`record_test`/`catalog_test`/`experience_test` 282 条在 `entry_page.dart` 定稿后执行，详见[测试汇总](logs/tests.txt)）。
- **MuMu 记一笔实测**（`uatpolish133`，逻辑像素 dp，360×640 真机含 24 dp 状态栏）：
  - 空态：分类格 `73.0 × 54.3`（宽高比 `1.34`，1.3.2 为 `75.3 × 46.7` / `1.61`），行列间距恢复 `6.0 / 6.0`（1.3.2 为 `2.7`），键高外框 `44.7`、总跨度 `193.0`（1.3.1 为 `38.0 / 167.0`）。
  - 回执态：分类格 `73.0 × 50.3`，间距仍为 `6.0 / 6.0`，键高外框 `40.3`、总跨度 `176.0`。
  - 「行车交通」十二格与选中角标显示正常，25 步走查无崩溃或溢出标记（`markers=0`）。
- **MuMu 单包覆盖更新实测**：`install_android.py` 在存在多个旧包时以退出码 `2` 拦截；清理旧包后两次执行均走 `mode: update (-r)` 成功覆盖 `uatpolish133`，原有 `¥8.00` 账目与配置完整保留。
- **MuMu WebDAV 现场核实**：冷启动前台检查对坚果云根目录 `/dav/` 实际抓到 **`HTTP 404`**，页面正常显示 `上传失败（HTTP 404），请确认目标子目录已存在且不要填根目录`，配置表单新提示换行完整无溢出，`markers=0`。（未保存任何账号信息，验证截图留在本机未入库。）

## 没有验证的部分

- 未实测坚果云**子目录**的真实上传成功结果（需要用户在坚果云新建子目录并重配后重试，届时若服务器仍拒绝 `If-None-Match: *` 等请求头，新提示会直接显示确切 HTTP 状态码）。
- 未重新执行完整 `accept.py` 跨轮次汇总报表与 HTML 离线索引；未做 iOS 构建、实体设备读屏、跨午夜/跨月/跨年、旧版 Android 文件选择器与覆盖升级流程验证，也未连真实百度网盘账号。
