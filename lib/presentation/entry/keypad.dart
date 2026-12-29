import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show TextEditingController;

import '../../domain/ledger.dart';

/// 金额输入框与页面键盘共用一份文本和选区，计算时才换算成分。
class Keypad extends TextEditingController {
  Keypad([int? initial]) {
    if (initial != null) load(initial);
  }

  static final _operator = RegExp('[+-]');
  static final _expression = RegExp(
    r'^\d{1,9}(?:\.\d{0,2})?(?:[+-](?:\d{1,9}(?:\.\d{0,2})?)?)?$',
  );
  static final formatter = TextInputFormatter.withFunction(_format);

  bool get pending => text.contains(_operator);
  int get cents => parseCents(text) ?? 0;

  /// 回填时选中整段，下一次按数字可以直接替换，点入后则按光标位置改。
  void load(int cents) {
    final amount = decimal(cents);
    value = TextEditingValue(
      text: amount,
      selection: TextSelection(baseOffset: 0, extentOffset: amount.length),
    );
  }

  // 不把非法粘贴截断为另一个金额。允许输入中的小数点和末尾运算符。
  static TextEditingValue _format(TextEditingValue old, TextEditingValue next) {
    if (next.text.isEmpty) return next;
    var input = next.text.replaceAll('−', '-');
    var caret = next.selection.isValid
        ? next.selection.extentOffset
        : input.length;
    var selectZero = false;
    if (input.length > 25) return old;
    for (final match in RegExp(
      r'(^|[+-])\.',
    ).allMatches(input).toList().reversed) {
      final at = match.end - 1;
      input = input.replaceRange(at, at, '0');
      // 退格删掉最后一个整数位后，下一位应替换补出的 0。
      if (caret == at) selectZero = true;
      if (caret > at) caret++;
    }
    if (!_expression.hasMatch(input)) return old;
    if (input == next.text) return next;
    return TextEditingValue(
      text: input,
      selection: selectZero
          ? TextSelection(baseOffset: caret, extentOffset: caret + 1)
          : TextSelection.collapsed(offset: caret),
    );
  }

  void _show(String amount) {
    value = TextEditingValue(
      text: amount,
      selection: TextSelection.collapsed(offset: amount.length),
    );
  }

  void press(String key) {
    if (key == '清零') {
      clear();
      return;
    }
    final editingOperator =
        selection.isValid &&
        selection.end == selection.start + 1 &&
        _operator.hasMatch(selection.textInside(text));
    if (key == '=' || ((key == '+' || key == '-') && !editingOperator)) {
      var amount = text;
      if (pending) {
        final parts = text.split(_operator);
        final left = parseCents(parts.first)!;
        // 第二项还没输入时只换符号，不能把首项 0 当成计算结果清空。
        if (key != '=' && parts.last.isEmpty && left == 0) {
          _show('${parts.first}$key');
          return;
        }
        final right = parseCents(parts.last) ?? 0;
        final total = left + (text.contains('+') ? right : -right);
        if (total > maxCents) throw const FormatException('金额超出上限');
        amount = total > 0 ? decimal(total) : '';
      }
      _show(key != '=' && amount.isNotEmpty ? '$amount$key' : amount);
      return;
    }
    var start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    if (key == 'back') {
      if (start == end) {
        if (start == 0) return;
        start--;
      }
      key = '';
    } else if (start == end &&
        end == text.length &&
        key != '.' &&
        text.split(_operator).last == '0') {
      start--;
    }
    final amount = text.replaceRange(start, end, key);
    value = _format(
      value,
      TextEditingValue(
        text: amount,
        selection: TextSelection.collapsed(offset: start + key.length),
      ),
    );
  }
}
