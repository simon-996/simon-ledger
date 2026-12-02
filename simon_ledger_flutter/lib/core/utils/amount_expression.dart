import 'dart:math' as math;

/// Evaluates a bookkeeping amount expression with the four basic operations.
///
/// Accepts ASCII operators and the display variants `×`, `÷`, `−`.
double? tryEvaluateBookkeepingAmount(String raw) {
  try {
    return evaluateBookkeepingAmount(raw);
  } on FormatException {
    return null;
  }
}

double evaluateBookkeepingAmount(String raw) {
  final parser = _AmountExpressionParser(raw);
  final value = parser.parse();
  if (!value.isFinite) throw const FormatException('金额超出范围');
  final cents = (value * 100).round();
  if (cents <= 0) throw const FormatException('金额必须大于 0');
  return cents / 100;
}

String? bookkeepingExpressionPreview(String raw) {
  final text = raw.trim();
  if (text.isEmpty || !_containsOperator(text)) return null;
  final value = tryEvaluateBookkeepingAmount(text);
  if (value == null) return '$text = 算式有误';
  return '$text = ${value.toStringAsFixed(2)}';
}

bool bookkeepingAmountHasOperator(String raw) => _containsOperator(raw);

bool _containsOperator(String text) {
  var body = text.trim();
  if (body.startsWith('=')) body = body.substring(1).trim();
  if (body.startsWith('+') || body.startsWith('-') || body.startsWith('−')) {
    body = body.substring(1);
  }
  return body.contains(RegExp(r'[+\-*/×÷−]'));
}

class _AmountExpressionParser {
  _AmountExpressionParser(String raw) : _source = _normalize(raw);

  final String _source;
  int _index = 0;

  double parse() {
    if (_source.isEmpty) throw const FormatException('金额为空');
    final value = _expression();
    _skipSpaces();
    if (_index != _source.length) throw const FormatException('算式有误');
    return value;
  }

  double _expression() {
    var value = _term();
    while (true) {
      _skipSpaces();
      if (_index >= _source.length) return value;
      final op = _source[_index];
      if (op != '+' && op != '-') return value;
      _index++;
      final right = _term();
      value = op == '+' ? value + right : value - right;
    }
  }

  double _term() {
    var value = _factor();
    while (true) {
      _skipSpaces();
      if (_index >= _source.length) return value;
      final op = _source[_index];
      if (op != '*' && op != '/') return value;
      _index++;
      final right = _factor();
      if (op == '*' ? false : right.abs() < 1e-12) {
        throw const FormatException('不能除以 0');
      }
      value = op == '*' ? value * right : value / right;
    }
  }

  double _factor() {
    _skipSpaces();
    if (_index >= _source.length) throw const FormatException('算式不完整');
    if (_source[_index] == '+') {
      _index++;
      return _factor();
    }
    if (_source[_index] == '-') {
      _index++;
      return -_factor();
    }
    if (_source[_index] == '(') {
      _index++;
      final value = _expression();
      _skipSpaces();
      if (_index >= _source.length || _source[_index] != ')') {
        throw const FormatException('缺少右括号');
      }
      _index++;
      return value;
    }
    final start = _index;
    var seenDot = false;
    while (_index < _source.length) {
      final char = _source[_index];
      if (char == '.') {
        if (seenDot) throw const FormatException('小数格式有误');
        seenDot = true;
        _index++;
      } else if (_isDigit(char)) {
        _index++;
      } else {
        break;
      }
    }
    if (start == _index) throw const FormatException('算式有误');
    final text = _source.substring(start, _index);
    if (text == '.') throw const FormatException('小数格式有误');
    final value = double.tryParse(text);
    if (value == null || !value.isFinite) {
      throw const FormatException('算式有误');
    }
    return value;
  }

  void _skipSpaces() {
    while (_index < _source.length && _source[_index] == ' ') {
      _index++;
    }
  }

  bool _isDigit(String char) {
    final code = char.codeUnitAt(0);
    return code >= 48 && code <= 57;
  }

  static String _normalize(String raw) {
    var text = raw.trim();
    if (text.startsWith('=')) text = text.substring(1).trim();
    return text
        .replaceAll('×', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('（', '(')
        .replaceAll('）', ')')
        .replaceAll(',', '');
  }
}

double? roundedAmount(double? value) {
  if (value == null || !value.isFinite) return null;
  return (value * 100).round() / 100;
}

double amountWithoutFloatingNoise(double value) =>
    (value * 100).round() / 100;

bool sameAmount(double left, double right) =>
    (left - right).abs() < 1e-9 || amountWithoutFloatingNoise(left) == amountWithoutFloatingNoise(right);

int amountCents(double value) => (value * 100).round();

double safeAmount(double value) => math.max(0, amountWithoutFloatingNoise(value));
