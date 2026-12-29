# 四款交互主题 · 首轮回归（非最终结论）

2026-12-29，基线 `3a193ca`。本目录保留修复前的[逐项判定](逐项结果.md)、[机器记录](flutter.json)、[初次隔离 APK 检查](apk.txt)。请以[复测记录](../studio-native-final/README.md)为最终结论。

首轮输入指纹 `8c7f51a84873e97b4c1b66d3e83ba696f51e1ba46c035771198eed6a93f39e75`。1,183 条自动测试中 1,182 条通过，1 条失败。1,220 项用户验收用例中 1,138 项通过、1 项失败、81 项未验证。

失败项 [B192](../../04-自动化验收脚本/record_test.dart#L2508)：原版保存 7 元时，写入尚未完成就点左上角返回。首轮返回按钮被阻挡，测试提示 `Found 0 widgets with type "RoundBack" (considering only hit-testable widgets with a RenderBox)`。

原因是交互主题为避免编辑失败时提前退出而增加的写入保护也作用在了原版。修复只收窄了 [EntryPage](../../../../lib/presentation/entry/entry_page.dart#L444) 的保护范围，原版、卡通版保留现有返回行为，四款交互主题仍等待写入结果。没有改动 B192 的测试或验收标准。针对性复测 B191 至 B196 共 6 项及新主题写入和录入 8 项均通过。
