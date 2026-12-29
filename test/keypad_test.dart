import 'package:flutter_test/flutter_test.dart';
import 'package:shunshou_ledger/presentation/entry/keypad.dart';

void main() {
  test('保留零作为算式首项，不把负结果翻为正金额', () {
    for (final (expression, cents) in [
      ('0-12', 0),
      ('0.0+50', 5000),
      ('0.00-5', 0),
    ]) {
      final k = Keypad();
      for (final key in expression.split('')) {
        k.press(key);
      }
      expect(k.pending, isTrue);
      k.press('=');
      expect(k.cents, cents);
    }
  });
  test('第二项还未输入时反复更换符号保留零和运算方向', () {
    for (final zero in ['0', '0.0', '0.00']) {
      final k = Keypad();
      addTearDown(k.dispose);
      for (final key in '$zero+-+5'.split('')) {
        k.press(key);
      }
      expect(k.pending, isTrue);
      k.press('=');
      expect(k.cents, 500);
      k.clear();
      for (final key in '$zero-+-5'.split('')) {
        k.press(key);
      }
      expect(k.pending, isTrue);
      k.press('=');
      expect(k.text, isEmpty);
    }
  });
  test('零开头换减号后退格，与直接输入再退格一致', () {
    final k = Keypad();
    addTearDown(k.dispose);
    for (final key in ['0', '+', '-', 'back', '5']) {
      k.press(key);
    }
    expect(k.text, '5');
  });
  test('逐分加减和连续求值没有浮点舍入', () {
    final k = Keypad();
    for (final key in '0.1+0.2-0.04='.split('')) {
      k.press(key);
    }
    expect(k.cents, 26);
    expect(k.pending, false);
    k.press('清零');
    for (final key in '12.345'.split('')) {
      k.press(key);
    }
    expect(k.cents, 1234);
    k.press('back');
    expect(k.cents, 1230);
  });
  test('编辑自动替换初始金额，变更运算符，无法保存负数或超限金额', () {
    final k = Keypad(1900);
    k.press('8');
    expect(k.cents, 800);
    for (final key in '+-9='.split('')) {
      k.press(key);
    }
    expect(k.cents, 0);
    k.press('清零');
    for (final key in '999999999+1'.split('')) {
      k.press(key);
    }
    expect(() => k.press('='), throwsFormatException);
  });
}
