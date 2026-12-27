# 百度网盘纯 App 直传 Implementation Plan

> **For agentic workers:** execute in the current feature branch, no commit or release publication. Track focused checks and review in the local build scratch directory.

**Goal:** 用户通过百度官方页面授权所选账本后，顺手记在授权期内直接把完整 JSON 上传到本人百度网盘，并核验文件回执。夸克仍缺官方第三方接入资料，单独说明，不冒充已接通。

**Architecture:** 保留 AppShell 前台入口及现有 WebDAV，拆开百度授权回调、协议、每本授权与 UI。无业务服务器，无内置 SecretKey，过期重新绑定。

**Tech Stack:** Flutter、Dart、系统浏览器、设备安全存储、HTTPS。仅用合成数据和本地测试替身。

## Global Constraints

不触碰现用模拟器及私人账本，不访问真实账号、不申请或发布。自动备份只在打开或从后台返回前台时检查；每日每本一份本地快照，最多七份；各网盘分别按账本显式同意。上传成功必须有收件凭证。账号变更或撤销时不重定向旧任务。日志、错误、导出文件中不含凭据。未配置时不发请求、不显示可用绑定。无注入 Cookie、脚本采集登录凭据或凭证粘贴。遵循五层依赖规则。现有 APK 不覆盖。

### Task 1: 百度接口与传输验证

- [ ] 比对官方用户信息、预上传、分片、完成接口。先写失败的单片、多片、错误码、回执不符、重定向与取消测试，注入本地 HTTP 客户端，不发真实网络请求。
- [ ] 完成 `lib/data/remote/baidu_api.dart` 和 `test/baidu_api_test.dart`。检查请求地址与编码、业务码、分片和回执。试验失败项须修复并重跑。

### Task 2: 官方账号授权和保存

- [ ] 为配置缺失、取消、状态不符、回调不符、过期、错误授权编写 `test/baidu_auth_test.dart`，以一次性状态保护授权流程，不信任客户端意图或链接本身。
- [ ] 实现 `lib/data/platform/baidu_auth.dart` 与原生系统浏览器交接。安全存储只保存对应账本与应用的有效连接，使用 `lib/data/remote/baidu_vault.dart`；测试清除和重启。

### Task 3: 前台检查与设置

- [ ] `test/baidu_backup_test.dart` 验证绑定、授权时机、失效、切换和去重；`test/backup_page_test.dart` 验证无配置及旧分享功能明确分开。真实数据只由手动确认或开启的每日上传发送。
- [ ] 在 `lib/application/` 编排直传，补充 `backup_controller.dart` 的前台会话、离开前台取消和授权版本。接入 `lib/presentation/settings/` 的「备份与网盘」。不更换主题、版式或存储格式。

### Task 4: 集成验证与配置说明

- [ ] 格式、分析、默认测试、三主题窄屏与 Android 本地编译；确认 APK 不覆盖旧版。复核原生回调与授权状态、重复请求和权限边界。
- [ ] 更新 `docs/网盘直传接入.md` 及现有说明，区分未配置、已实现、本地验证和网盘侧实测，列清开通与验证步骤。
