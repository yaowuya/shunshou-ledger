import 'ledger.dart';

class Keypad {
  Keypad([int? initial])
    : value = initial == null ? '' : decimal(initial),
      _replace = initial != null;
  String value;
  bool _replace;
  bool get pending => value.contains(RegExp('[+-]'));
  int get cents => parseCents(value) ?? 0;
  void press(String key) {
    if (key == '清零') {
      value = '';
      _replace = false;
      return;
    }
    if (key == 'back') {
      if (value.isNotEmpty) value = value.substring(0, value.length - 1);
      _replace = false;
      return;
    }
    final operator = key == '+' || key == '-';
    if (operator || key == '=') {
      _replace = false;
      if (pending) {
        final parts = value.split(RegExp('[+-]'));
        final left = parseCents(parts.first) ?? 0;
        final right = parseCents(parts.last) ?? 0;
        final total = left + (value.contains('+') ? right : -right);
        if (total > maxCents) throw const FormatException('金额超出上限');
        value = total > 0 ? decimal(total) : '';
      }
      if (operator && value.isNotEmpty) value += key;
      return;
    }
    if (_replace) {
      value = '';
      _replace = false;
    }
    final part = value.split(RegExp('[+-]')).last;
    String next = part + key;
    if (key == '.' && part.isEmpty) next = '0.';
    if (part == '0' && key != '.') next = key;
    if (parseCents(next) != null) {
      value = value.substring(0, value.length - part.length) + next;
    }
  }
}
