import 'dart:math' as math;

class MathExpression {
  static String normalize(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return '';
    s = s.replaceFirst(RegExp(r'^(?:[yf]\s*\(\s*x\s*\)|y)\s*=\s*', caseSensitive: false), '');
    return s
        .replaceAll('−', '-')
        .replaceAll('×', '*')
        .replaceAll('·', '*')
        .replaceAll('÷', '/')
        .replaceAll('π', 'pi')
        .replaceAll('²', '^2')
        .replaceAll('³', '^3');
  }

  static double? evaluate(String rawExpr, double x) {
    final cleaned = normalize(rawExpr);
    if (cleaned.isEmpty) return null;
    try {
      final tokens = _tokenize(cleaned);
      final parser = _Parser(tokens, x);
      final val = parser.parse();
      if (!val.isFinite) return null;
      return val;
    } catch (_) {
      return null;
    }
  }

  static const Set<String> _fnNames = {
    'sin',
    'cos',
    'tan',
    'asin',
    'acos',
    'atan',
    'abs',
    'sqrt',
    'ln',
    'log',
    'exp',
    'floor',
    'ceil',
    'pow',
  };

  static List<_Tok> _tokenize(String expr) {
    final raw = <_Tok>[];
    var i = 0;
    while (i < expr.length) {
      final ch = expr[i];
      if (ch.trim().isEmpty) {
        i += 1;
        continue;
      }
      if (RegExp(r'[0-9.]').hasMatch(ch)) {
        final buf = StringBuffer();
        var dots = 0;
        while (i < expr.length && RegExp(r'[0-9.]').hasMatch(expr[i])) {
          if (expr[i] == '.') dots += 1;
          if (dots > 1) throw const FormatException('Invalid number');
          buf.write(expr[i]);
          i += 1;
        }
        raw.add(_Tok(_TokKind.num, numVal: double.parse(buf.toString())));
        continue;
      }
      if (RegExp(r'[a-zA-Z]').hasMatch(ch)) {
        final buf = StringBuffer();
        while (i < expr.length && RegExp(r'[a-zA-Z0-9_]').hasMatch(expr[i])) {
          buf.write(expr[i]);
          i += 1;
        }
        raw.add(_Tok(_TokKind.id, id: buf.toString().toLowerCase()));
        continue;
      }
      if ('+-*/^%(),'.contains(ch)) {
        raw.add(_Tok(_TokKind.op, id: ch));
        i += 1;
        continue;
      }
      throw FormatException('Unsupported char: $ch');
    }

    final expanded = <_Tok>[];
    for (final curr in raw) {
      if (expanded.isNotEmpty) {
        final prev = expanded.last;
        final prevIsVal = prev.kind == _TokKind.num ||
            (prev.kind == _TokKind.op && prev.id == ')') ||
            (prev.kind == _TokKind.id && !_fnNames.contains(prev.id));
        final currStartsVal = curr.kind == _TokKind.num ||
            curr.kind == _TokKind.id ||
            (curr.kind == _TokKind.op && curr.id == '(');
        if (prevIsVal && currStartsVal) {
          expanded.add(const _Tok(_TokKind.op, id: '*'));
        }
      }
      expanded.add(curr);
    }
    return expanded;
  }
}

enum _TokKind { num, id, op }

class _Tok {
  const _Tok(this.kind, {this.numVal = 0, this.id = ''});
  final _TokKind kind;
  final double numVal;
  final String id;
}

class _Parser {
  _Parser(this.tokens, this.x);
  final List<_Tok> tokens;
  final double x;
  int pos = 0;

  _Tok? get _peek => pos < tokens.length ? tokens[pos] : null;
  _Tok _consume() => tokens[pos++];

  double parse() {
    final val = _parseExpr();
    if (pos < tokens.length) throw const FormatException('Trailing tokens');
    return val;
  }

  double _parseExpr() {
    var left = _parseTerm();
    while (_peek != null && _peek!.kind == _TokKind.op && (_peek!.id == '+' || _peek!.id == '-')) {
      final op = _consume().id;
      final right = _parseTerm();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  double _parseTerm() {
    var left = _parsePower();
    while (_peek != null &&
        _peek!.kind == _TokKind.op &&
        (_peek!.id == '*' || _peek!.id == '/' || _peek!.id == '%')) {
      final op = _consume().id;
      final right = _parsePower();
      if (op == '*') {
        left *= right;
      } else if (op == '/') {
        left /= right;
      } else {
        left %= right;
      }
    }
    return left;
  }

  double _parsePower() {
    final base = _parseUnary();
    if (_peek != null && _peek!.kind == _TokKind.op && _peek!.id == '^') {
      _consume();
      final exp = _parsePower();
      return math.pow(base, exp).toDouble();
    }
    return base;
  }

  double _parseUnary() {
    if (_peek != null && _peek!.kind == _TokKind.op && (_peek!.id == '+' || _peek!.id == '-')) {
      final op = _consume().id;
      final inner = _parseUnary();
      return op == '-' ? -inner : inner;
    }
    return _parsePrimary();
  }

  double _parsePrimary() {
    final tok = _peek;
    if (tok == null) throw const FormatException('Unexpected end');
    if (tok.kind == _TokKind.num) {
      _consume();
      return tok.numVal;
    }
    if (tok.kind == _TokKind.op && tok.id == '(') {
      _consume();
      final inner = _parseExpr();
      if (_peek == null || _peek!.id != ')') throw const FormatException('Missing )');
      _consume();
      return inner;
    }
    if (tok.kind == _TokKind.id) {
      _consume();
      switch (tok.id) {
        case 'x':
          return x;
        case 'pi':
          return math.pi;
        case 'e':
          return math.e;
      }
      if (_peek == null || _peek!.id != '(') throw FormatException('Expected ( after ${tok.id}');
      _consume();
      final args = <double>[_parseExpr()];
      while (_peek != null && _peek!.id == ',') {
        _consume();
        args.add(_parseExpr());
      }
      if (_peek == null || _peek!.id != ')') throw const FormatException('Missing )');
      _consume();
      final a = args[0];
      switch (tok.id) {
        case 'sin':
          return math.sin(a);
        case 'cos':
          return math.cos(a);
        case 'tan':
          return math.tan(a);
        case 'asin':
          return math.asin(a);
        case 'acos':
          return math.acos(a);
        case 'atan':
          return math.atan(a);
        case 'abs':
          return a.abs();
        case 'sqrt':
          return math.sqrt(a);
        case 'ln':
          return math.log(a);
        case 'log':
          return math.log(a) / math.ln10;
        case 'exp':
          return math.exp(a);
        case 'floor':
          return a.floorToDouble();
        case 'ceil':
          return a.ceilToDouble();
        case 'pow':
          return math.pow(a, args.length > 1 ? args[1] : 1).toDouble();
        default:
          throw FormatException('Unknown fn: ${tok.id}');
      }
    }
    throw FormatException('Unexpected token ${tok.id}');
  }
}
