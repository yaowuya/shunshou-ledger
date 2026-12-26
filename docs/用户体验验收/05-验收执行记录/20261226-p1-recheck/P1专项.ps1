$env:NO_PROXY = "$env:NO_PROXY,127.0.0.1,localhost,::1"
$suite = 'docs/用户体验验收/04-自动化验收脚本'
$cases = @(
  '两行数字不能', '金额框拒绝多行粘贴',
  '冲突账单经CSV', 'CSV 覆盖恢复后重导同号冲突', '冲突 CSV 经设置页导出覆盖和重开后', '无来源列的旧 CSV 覆盖前提示',
  '零开头切换运算符后仍须求值', '第二项还未输入时反复更换符号',
  'E196 预算写盘未完成时连点保存', '预算键盘完成与保存同时触发', '预算写入返回前手动关闭', '预算写入期间输入和快捷金额', '预算弹窗退场时第二次点击'
)
flutter test --no-pub --concurrency=1 -r expanded --name ($cases -join '|') test/entry_input_test.dart test/keypad_test.dart test/backup_test.dart test/settings_test.dart "$suite/boundary_test.dart" "$suite/files_test.dart" "$suite/books_test.dart"
exit $LASTEXITCODE
