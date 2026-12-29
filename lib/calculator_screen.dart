import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'haptics.dart';

/// Pure-Dart advanced mathematical expression engine.
/// Supports DEG/RAD trig, hyperbolic, inverse trig, log/ln/log2,
/// sqrt/cbrt, factorial/gamma, combinatorics (nCr/nPr), gcd/lcm,
/// implicit multiplication, postfix %, Ans/x variables, and numerical calculus.
class AdvancedMathEngine {
  static double evaluate(
    String raw, {
    bool useDegrees = true,
    double ans = 0,
    double? xValue,
  }) {
    final cleaned = _normalize(raw);
    if (cleaned.isEmpty) return 0;
    final parser = _Parser(
      cleaned,
      useDegrees: useDegrees,
      ans: ans,
      xValue: xValue,
    );
    return parser.parse();
  }

  static String _normalize(String raw) {
    var s = raw
        .replaceAll('×', '*')
        .replaceAll('·', '*')
        .replaceAll('÷', '/')
        .replaceAll('−', '-')
        .replaceAll('–', '-')
        .replaceAll('π', 'pi')
        .replaceAll('φ', 'phi')
        .replaceAll('√(', 'sqrt(')
        .replaceAll('∛(', 'cbrt(')
        .replaceAll('√', 'sqrt')
        .replaceAll('∛', 'cbrt')
        .replaceAll('²', '^2')
        .replaceAll('³', '^3')
        .replaceAll('mod', '%')
        .replaceAll(' ', '');

    // Auto-close unmatched parentheses
    final opens = '('.allMatches(s).length;
    final closes = ')'.allMatches(s).length;
    if (opens > closes) {
      s = s + (')' * (opens - closes));
    }
    return s;
  }

  /// 5-point central difference numerical derivative at [x0].
  static double derivative(
    String expr,
    double x0, {
    bool useDegrees = false,
    double ans = 0,
  }) {
    final h = math.max(1e-5, x0.abs() * 1e-5);
    double f(double x) =>
        evaluate(expr, useDegrees: useDegrees, ans: ans, xValue: x);
    return (-f(x0 + 2 * h) +
            8 * f(x0 + h) -
            8 * f(x0 - h) +
            f(x0 - 2 * h)) /
        (12 * h);
  }

  /// Composite Simpson's rule definite integral over [a, b].
  static double integrate(
    String expr,
    double a,
    double b, {
    int segments = 1000,
    bool useDegrees = false,
    double ans = 0,
  }) {
    if (a == b) return 0;
    var n = segments.clamp(20, 4000);
    if (n.isOdd) n += 1;
    final h = (b - a) / n;
    double f(double x) =>
        evaluate(expr, useDegrees: useDegrees, ans: ans, xValue: x);

    var sum = f(a) + f(b);
    for (var i = 1; i < n; i++) {
      final val = f(a + i * h);
      sum += (i.isOdd ? 4 : 2) * val;
    }
    return sum * h / 3;
  }

  /// Newton-Raphson root finder with damped fallback.
  static ({double root, int iterations, double residual}) findRoot(
    String expr,
    double x0, {
    bool useDegrees = false,
    double ans = 0,
    int maxIterations = 80,
    double tolerance = 1e-10,
  }) {
    double f(double x) =>
        evaluate(expr, useDegrees: useDegrees, ans: ans, xValue: x);

    var x = x0;
    for (var i = 1; i <= maxIterations; i++) {
      final fx = f(x);
      if (fx.isNaN || fx.isInfinite) {
        throw const FormatException('Function undefined during iteration');
      }
      if (fx.abs() < tolerance) {
        return (root: x, iterations: i, residual: fx);
      }
      final dfx = derivative(expr, x, useDegrees: useDegrees, ans: ans);
      if (dfx.isNaN || dfx.isInfinite || dfx.abs() < 1e-12) {
        x += 0.1;
        continue;
      }
      var next = x - fx / dfx;
      // Keep step damped if diverging wildly
      if ((next - x).abs() > 1e4) {
        next = x - (fx / dfx).sign * 10;
      }
      if ((next - x).abs() < tolerance) {
        final res = f(next);
        return (root: next, iterations: i, residual: res);
      }
      x = next;
    }
    final res = f(x);
    if (res.abs() > 1e-4) {
      throw const FormatException('Did not converge; try another guess');
    }
    return (root: x, iterations: maxIterations, residual: res);
  }

  /// Discrete summation sum_{k=start}^{end} expr(k).
  static double summation(
    String expr,
    int start,
    int end, {
    bool useDegrees = false,
    double ans = 0,
  }) {
    if (end < start) {
      throw const FormatException('End must be ≥ Start');
    }
    if ((end - start) > 100000) {
      throw const FormatException('Range too large (max 100,000 terms)');
    }
    var sum = 0.0;
    for (var k = start; k <= end; k++) {
      sum += evaluate(
        expr,
        useDegrees: useDegrees,
        ans: ans,
        xValue: k.toDouble(),
      );
    }
    return sum;
  }

  static String format(double v, {int precision = 10}) {
    if (v.isNaN) return 'Undefined';
    if (v.isInfinite) return v.isNegative ? '-∞' : '∞';
    if (v.abs() < 1e-12) return '0';
    if (v.abs() >= 1e12 || v.abs() < 1e-8) {
      return v.toStringAsExponential(6).replaceAll(RegExp(r'\.?0+e'), 'e');
    }
    if ((v - v.roundToDouble()).abs() < 1e-11 && v.abs() < 1e15) {
      return v.round().toString();
    }
    return v
        .toStringAsPrecision(precision)
        .replaceFirst(RegExp(r'(\.\d*?[1-9])0+$'), r'$1')
        .replaceFirst(RegExp(r'\.0+$'), '');
  }

  static double gamma(double z) {
    // Lanczos approximation
    if (z < 0.5) {
      return math.pi / (math.sin(math.pi * z) * gamma(1 - z));
    }
    const p = [
      676.5203681218851,
      -1259.1392167224028,
      771.32342877765313,
      -176.61502916214059,
      12.507343278686905,
      -0.13857109526572012,
      9.9843695780195716e-6,
      1.5056327351493116e-7,
    ];
    final zm = z - 1;
    var x = 0.99999999999980993;
    for (var i = 0; i < p.length; i++) {
      x += p[i] / (zm + i + 1);
    }
    final t = zm + p.length - 0.5;
    return math.sqrt(2 * math.pi) * math.pow(t, zm + 0.5) * math.exp(-t) * x;
  }

  static double factorial(double n) {
    if (n < 0 && (n - n.roundToDouble()).abs() < 1e-12) {
      throw const FormatException('Factorial undefined for negative integers');
    }
    if ((n - n.roundToDouble()).abs() < 1e-12 && n >= 0) {
      final k = n.round();
      if (k > 170) return double.infinity;
      var res = 1.0;
      for (var i = 2; i <= k; i++) {
        res *= i;
      }
      return res;
    }
    return gamma(n + 1);
  }

  static double nCr(double n, double r) {
    if (r < 0 || n < 0 || r > n) return 0;
    return (factorial(n) / (factorial(r) * factorial(n - r))).roundToDouble();
  }

  static double nPr(double n, double r) {
    if (r < 0 || n < 0 || r > n) return 0;
    return (factorial(n) / factorial(n - r)).roundToDouble();
  }

  static int gcd(int a, int b) {
    a = a.abs();
    b = b.abs();
    while (b != 0) {
      final t = b;
      b = a % b;
      a = t;
    }
    return a;
  }

  static int lcm(int a, int b) {
    if (a == 0 || b == 0) return 0;
    return (a.abs() ~/ gcd(a, b)) * b.abs();
  }
}

class _Parser {
  final String input;
  final bool useDegrees;
  final double ans;
  final double? xValue;
  int pos = 0;

  _Parser(
    this.input, {
    required this.useDegrees,
    required this.ans,
    required this.xValue,
  });

  double parse() {
    final result = _parseAddSub();
    if (pos < input.length) {
      throw FormatException('Unexpected "${input[pos]}" at position $pos');
    }
    return result;
  }

  bool get _atEnd => pos >= input.length;
  String get _peek => input[pos];

  double _parseAddSub() {
    var left = _parseMulDiv();
    while (!_atEnd && (_peek == '+' || _peek == '-')) {
      final op = input[pos++];
      final right = _parseMulDiv();
      left = op == '+' ? left + right : left - right;
    }
    return left;
  }

  bool _startsImplicitFactor() {
    if (_atEnd) return false;
    final ch = _peek;
    return ch == '(' || _isAlpha(ch) || _isDigit(ch) || ch == '.';
  }

  double _parseMulDiv() {
    var left = _parseUnary();
    while (!_atEnd) {
      if (_peek == '*') {
        pos++;
        left *= _parseUnary();
      } else if (_peek == '/') {
        pos++;
        left /= _parseUnary();
      } else if (_peek == '%') {
        // Distinguish binary mod vs postfix percentage
        if (_isModOperandStart(pos + 1)) {
          pos++;
          left %= _parseUnary();
        } else {
          break;
        }
      } else if (_startsImplicitFactor()) {
        left *= _parseUnary();
      } else {
        break;
      }
    }
    return left;
  }

  bool _isModOperandStart(int nextPos) {
    if (nextPos >= input.length) return false;
    final ch = input[nextPos];
    return _isDigit(ch) || ch == '.' || ch == '(' || _isAlpha(ch) || ch == '-';
  }

  double _parseUnary() {
    if (!_atEnd && _peek == '+') {
      pos++;
      return _parseUnary();
    }
    if (!_atEnd && _peek == '-') {
      pos++;
      return -_parseUnary();
    }
    return _parsePower();
  }

  double _parsePower() {
    final base = _parsePostfix();
    if (!_atEnd && _peek == '^') {
      pos++;
      final exp = _parseUnary();
      return math.pow(base, exp).toDouble();
    }
    return base;
  }

  double _parsePostfix() {
    var value = _parsePrimary();
    while (!_atEnd) {
      if (_peek == '!') {
        pos++;
        value = AdvancedMathEngine.factorial(value);
      } else if (_peek == '%' && !_isModOperandStart(pos + 1)) {
        pos++;
        value /= 100;
      } else {
        break;
      }
    }
    return value;
  }

  double _parsePrimary() {
    if (_atEnd) {
      throw const FormatException('Incomplete expression');
    }

    if (_peek == '(') {
      pos++;
      final value = _parseAddSub();
      if (_atEnd || _peek != ')') {
        throw const FormatException('Missing closing parenthesis');
      }
      pos++;
      return value;
    }

    if (_isDigit(_peek) || _peek == '.') {
      return _parseNumber();
    }

    if (_isAlpha(_peek)) {
      final ident = _parseIdentifier();
      if (!_atEnd && _peek == '(') {
        return _parseFunctionCall(ident);
      }
      switch (ident.toLowerCase()) {
        case 'pi':
          return math.pi;
        case 'e':
          return math.e;
        case 'phi':
          return (1 + math.sqrt(5)) / 2;
        case 'ans':
          return ans;
        case 'x':
          if (xValue == null) {
            throw const FormatException('Set x in Calculus tab');
          }
          return xValue!;
        default:
          // Handle implicit multiplication when identifier is e.g. '2x' or 'sinx'
          if (ident == 'ex' && xValue != null) {
            return math.e * xValue!;
          }
          throw FormatException('Unknown symbol "$ident"');
      }
    }

    throw FormatException('Unexpected character "$_peek"');
  }

  double _parseNumber() {
    final start = pos;
    while (!_atEnd && (_isDigit(_peek) || _peek == '.')) {
      pos++;
    }
    // Scientific notation: e.g. 1.5e-3 (avoid consuming Euler constant e)
    if (!_atEnd && (_peek == 'e' || _peek == 'E')) {
      final save = pos;
      pos++;
      if (!_atEnd && (_peek == '+' || _peek == '-')) {
        pos++;
      }
      if (!_atEnd && _isDigit(_peek)) {
        while (!_atEnd && _isDigit(_peek)) {
          pos++;
        }
      } else {
        pos = save;
      }
    }
    final text = input.substring(start, pos);
    return double.parse(text);
  }

  String _parseIdentifier() {
    final start = pos;
    while (!_atEnd && (_isAlpha(_peek) || _isDigit(_peek))) {
      pos++;
    }
    return input.substring(start, pos);
  }

  double _parseFunctionCall(String name) {
    pos++; // skip '('
    final args = <double>[];
    if (!_atEnd && _peek != ')') {
      args.add(_parseAddSub());
      while (!_atEnd && _peek == ',') {
        pos++;
        args.add(_parseAddSub());
      }
    }
    if (_atEnd || _peek != ')') {
      throw FormatException('Missing ")" for $name(...)');
    }
    pos++; // skip ')'

    double toRad(double v) => useDegrees ? v * math.pi / 180 : v;
    double fromRad(double v) => useDegrees ? v * 180 / math.pi : v;

    final fn = name.toLowerCase();
    double need1() {
      if (args.length != 1) {
        throw FormatException('$name expects 1 argument');
      }
      return args[0];
    }

    double need2() {
      if (args.length != 2) {
        throw FormatException('$name expects 2 arguments');
      }
      return 0;
    }

    switch (fn) {
      case 'sin':
        return math.sin(toRad(need1()));
      case 'cos':
        return math.cos(toRad(need1()));
      case 'tan':
        return math.tan(toRad(need1()));
      case 'csc':
        return 1 / math.sin(toRad(need1()));
      case 'sec':
        return 1 / math.cos(toRad(need1()));
      case 'cot':
        return 1 / math.tan(toRad(need1()));
      case 'asin':
        return fromRad(math.asin(need1()));
      case 'acos':
        return fromRad(math.acos(need1()));
      case 'atan':
        return fromRad(math.atan(need1()));
      case 'sinh':
        final v = need1();
        return (math.exp(v) - math.exp(-v)) / 2;
      case 'cosh':
        final v = need1();
        return (math.exp(v) + math.exp(-v)) / 2;
      case 'tanh':
        final v = need1();
        final ep = math.exp(v);
        final em = math.exp(-v);
        return (ep - em) / (ep + em);
      case 'asinh':
        final v = need1();
        return math.log(v + math.sqrt(v * v + 1));
      case 'acosh':
        final v = need1();
        return math.log(v + math.sqrt(v * v - 1));
      case 'atanh':
        final v = need1();
        return 0.5 * math.log((1 + v) / (1 - v));
      case 'ln':
        return math.log(need1());
      case 'log':
        if (args.length == 2) {
          return math.log(args[0]) / math.log(args[1]);
        }
        return math.log(need1()) / math.ln10;
      case 'log2':
        return math.log(need1()) / math.ln2;
      case 'sqrt':
        return math.sqrt(need1());
      case 'cbrt':
        final v = need1();
        return v < 0
            ? -math.pow(-v, 1 / 3).toDouble()
            : math.pow(v, 1 / 3).toDouble();
      case 'abs':
        return need1().abs();
      case 'exp':
        return math.exp(need1());
      case 'floor':
        return need1().floorToDouble();
      case 'ceil':
        return need1().ceilToDouble();
      case 'round':
        return need1().roundToDouble();
      case 'fact':
        return AdvancedMathEngine.factorial(need1());
      case 'gamma':
        return AdvancedMathEngine.gamma(need1());
      case 'ncr':
        need2();
        return AdvancedMathEngine.nCr(args[0], args[1]);
      case 'npr':
        need2();
        return AdvancedMathEngine.nPr(args[0], args[1]);
      case 'gcd':
        need2();
        return AdvancedMathEngine.gcd(args[0].round(), args[1].round())
            .toDouble();
      case 'lcm':
        need2();
        return AdvancedMathEngine.lcm(args[0].round(), args[1].round())
            .toDouble();
      case 'pow':
        need2();
        return math.pow(args[0], args[1]).toDouble();
      case 'min':
        if (args.isEmpty) throw const FormatException('min needs arguments');
        return args.reduce(math.min);
      case 'max':
        if (args.isEmpty) throw const FormatException('max needs arguments');
        return args.reduce(math.max);
      default:
        throw FormatException('Unknown function "$name"');
    }
  }

  static bool _isDigit(String c) {
    final u = c.codeUnitAt(0);
    return u >= 48 && u <= 57;
  }

  static bool _isAlpha(String c) {
    final u = c.codeUnitAt(0);
    return (u >= 65 && u <= 90) || (u >= 97 && u <= 122) || c == '_';
  }
}

class CalculatorScreen extends StatefulWidget {
  const CalculatorScreen({super.key});
  @override
  State<CalculatorScreen> createState() => _CalculatorScreenState();
}

class _CalculatorScreenState extends State<CalculatorScreen> {
  int _tab = 0; // 0: Calc, 1: Calculus, 2: Solve

  // Scientific calculator state
  String _expression = '';
  String _result = '0';
  String? _error;
  double _ans = 0;
  double _memory = 0;
  bool _useDegrees = true;
  bool _second = false;
  bool _showSci = false;
  String _preview = '';
  final List<String> _history = [];

  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('Copied $text'),
          duration: const Duration(milliseconds: 1000),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
  }

  void _updatePreview() {
    if (_expression.trim().isEmpty) {
      _preview = '';
      return;
    }
    try {
      final val = AdvancedMathEngine.evaluate(
        _expression,
        useDegrees: _useDegrees,
        ans: _ans,
      );
      if (val.isFinite) {
        _preview = AdvancedMathEngine.format(val);
      } else {
        _preview = '';
      }
    } catch (_) {
      _preview = '';
    }
  }

  void _onKey(String key) {
    if (key == 'C') {
      Haptics.clear();
    } else if (key == '=') {
      Haptics.confirm();
    } else if (key == '⌫') {
      Haptics.tick();
    } else {
      Haptics.tap();
    }
    setState(() {
      _error = null;
      switch (key) {
        case 'C':
          _expression = '';
          _result = '0';
          _preview = '';
          return;
        case '⌫':
          if (_expression.isNotEmpty) {
            _expression = _expression.substring(0, _expression.length - 1);
          }
          break;
        case '=':
          _evaluate();
          return;
        case 'MC':
          _memory = 0;
          return;
        case 'MR':
          _expression += AdvancedMathEngine.format(_memory);
          break;
        case 'M+':
          _memory += _currentNumericValue();
          return;
        case 'M-':
          _memory -= _currentNumericValue();
          return;
        case 'x²':
          _expression += '^2';
          break;
        case 'x³':
          _expression += '^3';
          break;
        case '1/x':
          _expression = _expression.isEmpty ? '1/(' : '1/($_expression)';
          break;
        case 'eˣ':
          _expression += 'exp(';
          break;
        case '10ˣ':
          _expression += '10^(';
          break;
        case 'x!':
          _expression += '!';
          break;
        default:
          _expression += key;
      }
      _updatePreview();
    });
  }

  double _currentNumericValue() {
    try {
      return AdvancedMathEngine.evaluate(
        _expression.isEmpty ? _result : _expression,
        useDegrees: _useDegrees,
        ans: _ans,
      );
    } catch (_) {
      return double.tryParse(_result) ?? 0;
    }
  }

  void _evaluate() {
    if (_expression.trim().isEmpty) return;
    try {
      final val = AdvancedMathEngine.evaluate(
        _expression,
        useDegrees: _useDegrees,
        ans: _ans,
      );
      final out = AdvancedMathEngine.format(val);
      if (val.isFinite) _ans = val;
      _history.insert(0, '$_expression = $out');
      if (_history.length > 40) _history.removeLast();
      _result = out;
      _preview = '';
    } catch (e) {
      Haptics.error();
      _error = e.toString().replaceFirst('FormatException: ', '');
      _result = 'Error';
      _preview = '';
    }
  }

  void _showHistorySheet() {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.55,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'History',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                    if (_history.isNotEmpty)
                      TextButton(
                        onPressed: () {
                          setState(_history.clear);
                          Navigator.pop(context);
                        },
                        child: Text(
                          'Clear',
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_history.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Text(
                    'No calculations yet',
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                )
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: _history.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, i) {
                      final entry = _history[i];
                      final parts = entry.split(' = ');
                      return ListTile(
                        title: Text(
                          parts.first,
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        subtitle: Text(
                          parts.length > 1 ? parts.last : entry,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        onTap: () {
                          setState(() {
                            _expression = parts.first;
                            _result = parts.length > 1 ? parts.last : _result;
                            _error = null;
                          });
                          Navigator.pop(context);
                        },
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMoreFunctionsSheet() {
    final cs = Theme.of(context).colorScheme;
    const groups = <(String, List<(String, String)>)>[
      (
        'MEMORY',
        [
          ('MC', 'Clear memory'),
          ('MR', 'Recall memory'),
          ('M+', 'Add to memory'),
          ('M-', 'Subtract from memory'),
        ],
      ),
      (
        'HYPERBOLIC & INVERSE TRIG',
        [
          ('sinh(', 'Hyperbolic sin'),
          ('cosh(', 'Hyperbolic cos'),
          ('tanh(', 'Hyperbolic tan'),
          ('asinh(', 'Inverse sinh'),
          ('acosh(', 'Inverse cosh'),
          ('atanh(', 'Inverse tanh'),
          ('csc(', 'Cosecant'),
          ('sec(', 'Secant'),
          ('cot(', 'Cotangent'),
        ],
      ),
      (
        'ALGEBRA & NUMBER THEORY',
        [
          ('log2(', 'Base-2 log'),
          ('abs(', 'Absolute value'),
          ('gamma(', 'Gamma function'),
          ('nCr(', 'Combinations nCr(n,r)'),
          ('nPr(', 'Permutations nPr(n,r)'),
          ('gcd(', 'GCD(a, b)'),
          ('lcm(', 'LCM(a, b)'),
          ('floor(', 'Floor'),
          ('ceil(', 'Ceiling'),
          ('min(', 'Minimum'),
          ('max(', 'Maximum'),
          ('1/x', 'Reciprocal'),
          ('φ', 'Golden ratio'),
          ('mod', 'Modulo'),
          (',', 'Argument separator'),
          ('e', 'Euler number'),
        ],
      ),
    ];
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.65,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Functions & Memory',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 14),
                ...groups.map((g) => Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            g.$1,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: g.$2
                                .map(
                                  (item) => ActionChip(
                                    label: Text(
                                      item.$1 == ','
                                          ? ','
                                          : item.$1.replaceAll('(', ''),
                                    ),
                                    tooltip: item.$2,
                                    onPressed: () {
                                      Navigator.pop(context);
                                      _onKey(item.$1);
                                    },
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    )),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // Compact top bar
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
              child: Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: () => Navigator.pop(context),
                  ),
                  Expanded(
                    child: Text(
                      'Calculator',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'History',
                    icon: const Icon(Icons.history_rounded, size: 22),
                    onPressed: _showHistorySheet,
                  ),
                  IconButton(
                    tooltip: 'Copy result',
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    onPressed: () => _copy(_result),
                  ),
                ],
              ),
            ),
            // Monotone 3-tab selector
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outline, width: 0.8),
                ),
                child: Row(
                  children: [
                    _tabButton(0, 'Calc', cs),
                    _tabButton(1, 'Calculus', cs),
                    _tabButton(2, 'Solve', cs),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _tab == 0
                  ? _buildCalcBody(cs)
                  : _tab == 1
                  ? _CalculusPanel(
                      useDegrees: _useDegrees,
                      ans: _ans,
                      onCopy: _copy,
                      onUseAsAns: (v) => setState(() {
                        _ans = v;
                        _result = AdvancedMathEngine.format(v);
                        _expression = _result;
                        _tab = 0;
                      }),
                    )
                  : _SolvePanel(onCopy: _copy),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label, ColorScheme cs) {
    final active = _tab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          Haptics.tick();
          setState(() => _tab = index);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? cs.onSurface : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? cs.surfaceContainerLowest : cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalcBody(ColorScheme cs) {
    final sciRows = <List<String>>[
      [
        _second ? 'asin(' : 'sin(',
        _second ? 'acos(' : 'cos(',
        _second ? 'atan(' : 'tan(',
        _second ? 'eˣ' : 'ln(',
        _second ? '10ˣ' : 'log(',
      ],
      [
        _second ? '∛(' : '√(',
        _second ? 'x³' : 'x²',
        '^',
        'x!',
        'e',
      ],
    ];

    final mainRows = <List<String>>[
      ['(', ')', '⌫', 'C'],
      ['7', '8', '9', '÷'],
      ['4', '5', '6', '×'],
      ['1', '2', '3', '−'],
      ['%', '0', '.', '+'],
    ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
      child: Column(
        children: [
          // Clean minimalist top controls
          Row(
            children: [
              _miniToggle(
                label: _useDegrees ? 'DEG' : 'RAD',
                active: false,
                onTap: () {
                  Haptics.tick();
                  setState(() {
                    _useDegrees = !_useDegrees;
                    _updatePreview();
                  });
                },
                cs: cs,
              ),
              const SizedBox(width: 8),
              _miniToggle(
                label: _showSci ? 'Basic' : 'Sci',
                active: _showSci,
                onTap: () {
                  Haptics.tick();
                  setState(() => _showSci = !_showSci);
                },
                cs: cs,
              ),
              if (_showSci) ...[
                const SizedBox(width: 8),
                _miniToggle(
                  label: '2nd',
                  active: _second,
                  onTap: () {
                    Haptics.tick();
                    setState(() => _second = !_second);
                  },
                  cs: cs,
                ),
              ],
              const SizedBox(width: 8),
              _miniToggle(
                label: 'fn+',
                active: false,
                onTap: () {
                  Haptics.tick();
                  _showMoreFunctionsSheet();
                },
                cs: cs,
              ),
              const Spacer(),
              if (_memory != 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainer,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'M ${AdvancedMathEngine.format(_memory, precision: 4)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          // Spacious, ultra-clean flagship display
          Expanded(
            flex: _showSci ? 26 : 34,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              alignment: Alignment.bottomRight,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (_history.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _history.first,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.75),
                        ),
                      ),
                    ),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Text(
                      _expression.isEmpty ? '' : _expression,
                      style: TextStyle(
                        fontSize: _expression.length > 14 ? 26 : 34,
                        fontWeight: FontWeight.w500,
                        letterSpacing: -0.5,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        _preview.isNotEmpty ? '= $_preview' : _result,
                        style: TextStyle(
                          fontSize: _preview.isNotEmpty ? 38 : 62,
                          fontWeight: _preview.isNotEmpty
                              ? FontWeight.w600
                              : FontWeight.w700,
                          letterSpacing: -2.0,
                          color: _preview.isNotEmpty
                              ? cs.onSurfaceVariant
                              : cs.onSurface,
                        ),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        _error!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          // Collapsible scientific strip
          if (_showSci) ...[
            Expanded(
              flex: 15,
              child: Column(
                children: sciRows
                    .map(
                      (row) => Expanded(
                        child: Row(
                          children: row
                              .map(
                                (label) => Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: _calcButton(
                                      label,
                                      cs,
                                      compact: true,
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 6),
          ],
          // Main spacious pill keypad (C unmistakably distinct at top-right!)
          Expanded(
            flex: _showSci ? 59 : 66,
            child: Column(
              children: [
                ...mainRows.map(
                  (row) => Expanded(
                    child: Row(
                      children: row
                          .map(
                            (label) => Expanded(
                              child: Padding(
                                padding: const EdgeInsets.all(4.5),
                                child: _calcButton(label, cs),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                ),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(4.5),
                          child: _calcButton('Ans', cs),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.all(4.5),
                          child: _calcButton('π', cs),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsets.all(4.5),
                          child: _calcButton('=', cs),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniToggle({
    required String label,
    required bool active,
    required VoidCallback onTap,
    required ColorScheme cs,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
        decoration: BoxDecoration(
          color: active ? cs.onSurface : cs.surfaceContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: active ? cs.surfaceContainerLowest : cs.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _calcButton(String label, ColorScheme cs, {bool compact = false}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isClear = label == 'C';
    final isEq = label == '=';
    final isOp = const ['÷', '×', '−', '+'].contains(label);
    final isUtil = const ['(', ')', '⌫', '%', 'Ans', 'π'].contains(label);
    final isParen = label == '(' || label == ')';
    final isDigit = const [
      '0',
      '1',
      '2',
      '3',
      '4',
      '5',
      '6',
      '7',
      '8',
      '9',
      '.',
    ].contains(label);

    // Flagship borderless pill/stadium tonal hierarchy
    final Color bg;
    final Color fg;
    Border? border;
    if (isClear) {
      // Unmistakable All Clear at top-right: high-contrast outlined monotone pill
      bg = isDark ? const Color(0xFF3D3D3D) : const Color(0xFFD1D1D1);
      fg = cs.onSurface;
      border = Border.all(color: cs.onSurface, width: 2.0);
    } else if (isEq) {
      bg = cs.onSurface;
      fg = cs.surfaceContainerLowest;
    } else if (isOp) {
      bg = isDark ? const Color(0xFF2B2B2B) : const Color(0xFFE0E0E0);
      fg = cs.onSurface;
    } else if (isDigit) {
      bg = isDark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
      fg = cs.onSurface;
    } else if (isUtil) {
      bg = isDark ? const Color(0xFF232323) : const Color(0xFFE8E8E8);
      fg = cs.onSurface;
    } else {
      bg = cs.surfaceContainer;
      fg = cs.onSurface;
    }

    // Keep literal "(" and ")" visible! Only strip trailing "(" from function keys.
    final display = isParen ? label : label.replaceAll('(', '');
    final keyToInsert = label == '−' ? '-' : label;
    final radius = BorderRadius.circular(compact ? 14 : 28);

    final double fontSize;
    if (compact) {
      fontSize = 13.5;
    } else if (isDigit) {
      fontSize = 31;
    } else if (isEq) {
      fontSize = 32;
    } else if (isOp) {
      fontSize = 28;
    } else if (isClear) {
      fontSize = 22;
    } else if (isParen) {
      fontSize = 24;
    } else {
      fontSize = 18;
    }

    return Material(
      color: bg,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        splashColor: cs.onSurface.withValues(alpha: 0.14),
        highlightColor: cs.onSurface.withValues(alpha: 0.08),
        onTap: () => _onKey(keyToInsert),
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(borderRadius: radius, border: border),
          child: isClear
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'C',
                      style: TextStyle(
                        fontSize: fontSize,
                        height: 1.0,
                        fontWeight: FontWeight.w900,
                        color: fg,
                      ),
                    ),
                    Text(
                      'CLEAR',
                      style: TextStyle(
                        fontSize: 7.5,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w800,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Text(
                      display,
                      style: TextStyle(
                        fontSize: fontSize,
                        fontWeight: isDigit
                            ? FontWeight.w600
                            : isEq || isOp || isParen
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

/// Numerical calculus panel: f(x), d/dx, definite integral, root finder, sum.
class _CalculusPanel extends StatefulWidget {
  final bool useDegrees;
  final double ans;
  final ValueChanged<String> onCopy;
  final ValueChanged<double> onUseAsAns;
  const _CalculusPanel({
    required this.useDegrees,
    required this.ans,
    required this.onCopy,
    required this.onUseAsAns,
  });

  @override
  State<_CalculusPanel> createState() => _CalculusPanelState();
}

class _CalculusPanelState extends State<_CalculusPanel> {
  final _exprCtrl = TextEditingController(text: 'x^2');
  final _aCtrl = TextEditingController(text: '0');
  final _bCtrl = TextEditingController(text: '2');
  String _mode = '∫'; // f(x), d/dx, ∫, Root, Σ
  String? _output;
  String? _detail;
  double? _numericResult;
  double? _tangentSlope;
  double? _rootX;
  double? _scrubX;
  double? _scrubY;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _compute());
  }

  @override
  void dispose() {
    _exprCtrl.dispose();
    _aCtrl.dispose();
    _bCtrl.dispose();
    super.dispose();
  }

  void _insertToken(String token) {
    final ctrl = _exprCtrl;
    if (token == 'C') {
      ctrl.clear();
    } else if (token == '⌫') {
      if (ctrl.text.isNotEmpty) {
        final sel = ctrl.selection;
        if (sel.isValid && sel.start > 0) {
          final end = sel.end > sel.start ? sel.end : sel.start;
          final start = sel.end > sel.start ? sel.start : sel.start - 1;
          ctrl.text = ctrl.text.replaceRange(start, end, '');
          ctrl.selection = TextSelection.collapsed(offset: start);
        } else {
          ctrl.text = ctrl.text.substring(0, ctrl.text.length - 1);
          ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
        }
      }
    } else {
      final sel = ctrl.selection;
      final insert = switch (token) {
        'x²' => 'x^2',
        'x³' => 'x^3',
        _ => token,
      };
      if (sel.isValid && sel.start >= 0) {
        ctrl.text = ctrl.text.replaceRange(sel.start, sel.end, insert);
        ctrl.selection = TextSelection.collapsed(
          offset: sel.start + insert.length,
        );
      } else {
        ctrl.text = '${ctrl.text}$insert';
        ctrl.selection = TextSelection.collapsed(offset: ctrl.text.length);
      }
    }
    setState(() {});
  }

  void _applyExample(String expr, String mode, String a, String b) {
    setState(() {
      _exprCtrl.text = expr;
      _mode = mode;
      _aCtrl.text = a;
      _bCtrl.text = b;
      _scrubX = null;
      _scrubY = null;
    });
    _compute();
  }

  String _notationPreview() {
    final f = _exprCtrl.text.trim().isEmpty ? 'f(x)' : _exprCtrl.text.trim();
    final a = _aCtrl.text.trim().isEmpty ? '0' : _aCtrl.text.trim();
    final b = _bCtrl.text.trim().isEmpty ? '1' : _bCtrl.text.trim();
    return switch (_mode) {
      '∫' => '∫ [$a → $b]  ($f) dx',
      'd/dx' => 'd/dx [ $f ]  at x = $a',
      'Root' => 'Solve  $f = 0  (guess x₀ = $a)',
      'Σ' => 'Σ (x = $a → $b)  [ $f ]',
      _ => 'f($a)  =  $f',
    };
  }

  (double xMin, double xMax) _graphBounds() {
    final a = double.tryParse(_aCtrl.text.trim()) ?? 0;
    final b = double.tryParse(_bCtrl.text.trim()) ?? 2;
    if (_mode == '∫' || _mode == 'Σ') {
      final lo = math.min(a, b);
      final hi = math.max(a, b);
      final span = math.max(2.0, hi - lo);
      final pad = span * 0.4;
      return (lo - pad, hi + pad);
    }
    final center = _rootX ?? a;
    return (center - 4, center + 4);
  }

  void _compute() {
    FocusScope.of(context).unfocus();
    final expr = _exprCtrl.text.trim();
    if (expr.isEmpty) {
      setState(() {
        _output = 'Enter f(x)';
        _detail = null;
        _numericResult = null;
        _tangentSlope = null;
        _rootX = null;
      });
      return;
    }
    try {
      final a = double.tryParse(_aCtrl.text.trim()) ?? 0;
      final b = double.tryParse(_bCtrl.text.trim()) ?? 0;
      double val;
      String detail;
      double? slope;
      double? root;
      switch (_mode) {
        case 'f(x)':
          val = AdvancedMathEngine.evaluate(
            expr,
            useDegrees: widget.useDegrees,
            ans: widget.ans,
            xValue: a,
          );
          detail = 'Evaluated at x = ${_aCtrl.text.trim()}';
          break;
        case 'd/dx':
          val = AdvancedMathEngine.derivative(
            expr,
            a,
            useDegrees: widget.useDegrees,
            ans: widget.ans,
          );
          slope = val;
          detail = 'Tangent slope at x = $a (5-point stencil)';
          break;
        case '∫':
          val = AdvancedMathEngine.integrate(
            expr,
            a,
            b,
            useDegrees: widget.useDegrees,
            ans: widget.ans,
          );
          detail = 'Shaded area on [$a, $b] • Simpson rule (n = 1000)';
          break;
        case 'Root':
          final r = AdvancedMathEngine.findRoot(
            expr,
            a,
            useDegrees: widget.useDegrees,
            ans: widget.ans,
          );
          val = r.root;
          root = r.root;
          detail =
              'Newton-Raphson • ${r.iterations} iter • f(x) = ${AdvancedMathEngine.format(r.residual, precision: 4)}';
          break;
        default: // Σ
          final start = a.round();
          final end = b.round();
          val = AdvancedMathEngine.summation(
            expr,
            start,
            end,
            useDegrees: widget.useDegrees,
            ans: widget.ans,
          );
          detail = 'Discrete sum for x = $start to $end';
      }
      setState(() {
        _numericResult = val.isFinite ? val : null;
        _output = AdvancedMathEngine.format(val);
        _detail = detail;
        _tangentSlope = slope;
        _rootX = root;
      });
    } catch (e) {
      setState(() {
        _numericResult = null;
        _output = 'Error';
        _detail = e.toString().replaceFirst('FormatException: ', '');
        _tangentSlope = null;
        _rootX = null;
      });
    }
  }

  void _onScrub(Offset localPos, double width) {
    final expr = _exprCtrl.text.trim();
    if (expr.isEmpty || width <= 0) return;
    final bounds = _graphBounds();
    final t = (localPos.dx / width).clamp(0.0, 1.0);
    final x = bounds.$1 + (bounds.$2 - bounds.$1) * t;
    double? y;
    try {
      final v = AdvancedMathEngine.evaluate(
        expr,
        useDegrees: widget.useDegrees,
        ans: widget.ans,
        xValue: x,
      );
      if (v.isFinite) y = v;
    } catch (_) {}
    setState(() {
      _scrubX = x;
      _scrubY = y;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final modes = const [
      ('f(x)', 'Evaluate'),
      ('d/dx', 'Derivative'),
      ('∫', 'Integral'),
      ('Root', 'Find Root'),
      ('Σ', 'Sum Σ'),
    ];
    final examples = const [
      ('Area x²', 'x^2', '∫', '0', '2'),
      ('Area sin', 'sin(x)', '∫', '0', '3.14159'),
      ('Slope x³', 'x^3 - 2*x', 'd/dx', '2', '4'),
      ('Root', 'x^3 - 2*x - 5', 'Root', '2', '5'),
      ('Bell e⁻ˣ²', 'exp(-x^2)', '∫', '-2', '2'),
      ('Σ k²', 'x^2', 'Σ', '1', '10'),
    ];
    final mathKeys = const [
      'x', 'x²', 'x³', '^', '√(', 'π', 'e', '(', ')', '⌫',
      'sin(', 'cos(', 'tan(', 'ln(', 'log(', 'exp(', 'abs(', '+', '-', 'C',
    ];

    final labelA = switch (_mode) {
      '∫' => 'Lower (a)',
      'Σ' => 'Start (k)',
      'Root' => 'Guess (x₀)',
      _ => 'x₀',
    };
    final aVal = double.tryParse(_aCtrl.text.trim()) ?? 0;
    final bVal = double.tryParse(_bCtrl.text.trim()) ?? 2;
    final bounds = _graphBounds();

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        14,
        4,
        14,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Interactive mode cards strip
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: modes.length,
              separatorBuilder: (_, _) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final m = modes[i];
                final active = _mode == m.$1;
                return ChoiceChip(
                  label: Text('${m.$1}  ${m.$2}'),
                  selected: active,
                  onSelected: (_) {
                    setState(() {
                      _mode = m.$1;
                      _tangentSlope = null;
                      _rootX = null;
                    });
                    _compute();
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          // Live mathematical notation preview card
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _notationPreview(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  if (_output != null) ...[
                    const SizedBox(height: 6),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: SelectableText(
                            '= $_output',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                              letterSpacing: -0.6,
                            ),
                          ),
                        ),
                        if (_numericResult != null) ...[
                          IconButton(
                            tooltip: 'Copy',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.copy_rounded, size: 18),
                            onPressed: () => widget.onCopy(_output!),
                          ),
                          TextButton(
                            onPressed: () => widget.onUseAsAns(_numericResult!),
                            child: const Text('→ Ans'),
                          ),
                        ],
                      ],
                    ),
                    if (_detail != null)
                      Text(
                        _detail!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Interactive touch-to-scrub function graph
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'GRAPH (DRAG TO INSPECT)',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.0,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        _scrubX != null
                            ? 'x=${AdvancedMathEngine.format(_scrubX!, precision: 4)}  y=${_scrubY != null ? AdvancedMathEngine.format(_scrubY!, precision: 4) : '—'}'
                            : (widget.useDegrees ? 'DEG' : 'RAD'),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (context, constraints) => GestureDetector(
                      onPanDown: (d) =>
                          _onScrub(d.localPosition, constraints.maxWidth),
                      onPanUpdate: (d) =>
                          _onScrub(d.localPosition, constraints.maxWidth),
                      onPanEnd: (_) => setState(() {
                        _scrubX = null;
                        _scrubY = null;
                      }),
                      child: SizedBox(
                        height: 145,
                        width: double.infinity,
                        child: CustomPaint(
                          painter: _MathGraphPainter(
                            expr: _exprCtrl.text.trim(),
                            mode: _mode,
                            xMin: bounds.$1,
                            xMax: bounds.$2,
                            a: aVal,
                            b: bVal,
                            tangentSlope: _tangentSlope,
                            rootX: _rootX,
                            scrubX: _scrubX,
                            scrubY: _scrubY,
                            useDegrees: widget.useDegrees,
                            ans: widget.ans,
                            fg: cs.onSurface,
                            muted: cs.onSurfaceVariant,
                            grid: cs.outline,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Function input + limits row
          TextField(
            controller: _exprCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              labelText: 'Function f(x)',
              hintText: 'e.g. x^2 + sin(x)',
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _aCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                  decoration: InputDecoration(labelText: labelA),
                ),
              ),
              if (_mode == '∫' || _mode == 'Σ') ...[
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _bCtrl,
                    keyboardType: const TextInputType.numberWithOptions(
                      signed: true,
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      labelText: _mode == '∫' ? 'Upper (b)' : 'End (k)',
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _compute,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                  child: Text('Go', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // One-tap interactive math keypad (no fighting the OS keyboard!)
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: mathKeys.map((k) {
              final isClear = k == 'C';
              final display = (k == '(' || k == ')')
                  ? k
                  : k.replaceAll('(', '');
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _insertToken(k),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: isClear
                        ? cs.outline
                        : cs.surfaceContainer,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isClear ? cs.onSurface : cs.outline,
                      width: isClear ? 1.2 : 0.7,
                    ),
                  ),
                  child: Text(
                    display,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Text(
            'TRY AN EXAMPLE',
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: examples
                .map(
                  (ex) => ActionChip(
                    label: Text(ex.$1, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _applyExample(ex.$2, ex.$3, ex.$4, ex.$5),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

/// Interactive monotone function graph supporting shaded integrals,
/// tangent lines, root markers, discrete sum bars, and scrub crosshair.
class _MathGraphPainter extends CustomPainter {
  final String expr;
  final String mode;
  final double xMin;
  final double xMax;
  final double a;
  final double b;
  final double? tangentSlope;
  final double? rootX;
  final double? scrubX;
  final double? scrubY;
  final bool useDegrees;
  final double ans;
  final Color fg;
  final Color muted;
  final Color grid;

  _MathGraphPainter({
    required this.expr,
    required this.mode,
    required this.xMin,
    required this.xMax,
    required this.a,
    required this.b,
    required this.tangentSlope,
    required this.rootX,
    required this.scrubX,
    required this.scrubY,
    required this.useDegrees,
    required this.ans,
    required this.fg,
    required this.muted,
    required this.grid,
  });

  double? _eval(double x) {
    if (expr.isEmpty) return null;
    try {
      final v = AdvancedMathEngine.evaluate(
        expr,
        useDegrees: useDegrees,
        ans: ans,
        xValue: x,
      );
      if (v.isNaN || v.isInfinite || v.abs() > 1e6) return null;
      return v;
    } catch (_) {
      return null;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (xMax <= xMin) return;

    const samples = 140;
    final xs = <double>[];
    final ys = <double?>[];
    final validYs = <double>[];
    for (var i = 0; i <= samples; i++) {
      final x = xMin + (xMax - xMin) * (i / samples);
      final y = _eval(x);
      xs.add(x);
      ys.add(y);
      if (y != null) validYs.add(y);
    }

    if (validYs.isEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: 'Enter a valid expression in x',
          style: TextStyle(color: muted, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset((w - tp.width) / 2, (h - tp.height) / 2));
      return;
    }

    validYs.sort();
    // Clip extreme asymptote spikes using percentiles
    var yMin = validYs[(validYs.length * 0.03).floor()];
    var yMax = validYs[(validYs.length * 0.97).floor()];
    if (mode == '∫' || mode == 'Σ' || mode == 'Root') {
      yMin = math.min(yMin, 0);
      yMax = math.max(yMax, 0);
    }
    if ((yMax - yMin).abs() < 1e-6) {
      yMin -= 1;
      yMax += 1;
    }
    final padY = (yMax - yMin) * 0.14;
    yMin -= padY;
    yMax += padY;

    double toX(double x) => (x - xMin) / (xMax - xMin) * w;
    double toY(double y) => (1 - (y - yMin) / (yMax - yMin)) * h;

    // Subtle grid border
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = grid.withValues(alpha: 0.45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.7,
    );

    // Axes
    final axisPaint = Paint()
      ..color = muted.withValues(alpha: 0.55)
      ..strokeWidth = 1.0;
    if (yMin <= 0 && yMax >= 0) {
      final y0 = toY(0);
      canvas.drawLine(Offset(0, y0), Offset(w, y0), axisPaint);
    }
    if (xMin <= 0 && xMax >= 0) {
      final x0 = toX(0);
      canvas.drawLine(Offset(x0, 0), Offset(x0, h), axisPaint);
    }

    // Mode-specific overlays
    if (mode == '∫') {
      final lo = math.min(a, b);
      final hi = math.max(a, b);
      final yBase = toY(0).clamp(0.0, h);
      final areaPath = Path();
      var started = false;
      for (var i = 0; i <= samples; i++) {
        final x = xs[i];
        final y = ys[i];
        if (x < lo || x > hi || y == null) continue;
        final px = toX(x);
        final py = toY(y).clamp(0.0, h);
        if (!started) {
          areaPath.moveTo(px, yBase);
          areaPath.lineTo(px, py);
          started = true;
        } else {
          areaPath.lineTo(px, py);
        }
      }
      if (started) {
        areaPath.lineTo(toX(hi), yBase);
        areaPath.close();
        canvas.drawPath(areaPath, Paint()..color = fg.withValues(alpha: 0.16));
      }
    } else if (mode == 'Σ') {
      final lo = math.min(a.round(), b.round());
      final hi = math.max(a.round(), b.round());
      final count = (hi - lo + 1).clamp(1, 60);
      final yBase = toY(0).clamp(0.0, h);
      final barW = (w / math.max(count * 1.8, 10)).clamp(2.0, 12.0);
      for (var k = lo; k <= lo + count - 1; k++) {
        final y = _eval(k.toDouble());
        if (y == null) continue;
        final px = toX(k.toDouble());
        final py = toY(y).clamp(0.0, h);
        canvas.drawRect(
          Rect.fromLTRB(
            px - barW / 2,
            math.min(py, yBase),
            px + barW / 2,
            math.max(py, yBase),
          ),
          Paint()..color = fg.withValues(alpha: 0.25),
        );
      }
    }

    // Main curve
    final curvePath = Path();
    var drawing = false;
    for (var i = 0; i <= samples; i++) {
      final y = ys[i];
      if (y == null || y < yMin - (yMax - yMin) || y > yMax + (yMax - yMin)) {
        drawing = false;
        continue;
      }
      final px = toX(xs[i]);
      final py = toY(y).clamp(-10.0, h + 10.0);
      if (!drawing) {
        curvePath.moveTo(px, py);
        drawing = true;
      } else {
        curvePath.lineTo(px, py);
      }
    }
    canvas.drawPath(
      curvePath,
      Paint()
        ..color = fg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.1
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Tangent line for derivative mode
    if (mode == 'd/dx' && tangentSlope != null && tangentSlope!.isFinite) {
      final y0 = _eval(a);
      if (y0 != null) {
        final span = (xMax - xMin) * 0.35;
        final x1 = a - span;
        final x2 = a + span;
        final y1 = y0 + tangentSlope! * (x1 - a);
        final y2 = y0 + tangentSlope! * (x2 - a);
        canvas.drawLine(
          Offset(toX(x1), toY(y1)),
          Offset(toX(x2), toY(y2)),
          Paint()
            ..color = muted
            ..strokeWidth = 1.6,
        );
        canvas.drawCircle(Offset(toX(a), toY(y0)), 4.5, Paint()..color = fg);
      }
    }

    // Point marker for f(x) mode
    if (mode == 'f(x)') {
      final y0 = _eval(a);
      if (y0 != null) {
        canvas.drawCircle(Offset(toX(a), toY(y0)), 4.5, Paint()..color = fg);
      }
    }

    // Root marker
    if (mode == 'Root' && rootX != null && rootX!.isFinite) {
      canvas.drawCircle(Offset(toX(rootX!), toY(0)), 5, Paint()..color = fg);
    }

    // Interactive scrub crosshair
    if (scrubX != null) {
      final sx = toX(scrubX!);
      canvas.drawLine(
        Offset(sx, 0),
        Offset(sx, h),
        Paint()
          ..color = fg.withValues(alpha: 0.45)
          ..strokeWidth = 1.0,
      );
      if (scrubY != null && scrubY!.isFinite) {
        final sy = toY(scrubY!).clamp(0.0, h);
        canvas.drawCircle(Offset(sx, sy), 5, Paint()..color = fg);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MathGraphPainter old) =>
      old.expr != expr ||
      old.mode != mode ||
      old.xMin != xMin ||
      old.xMax != xMax ||
      old.a != a ||
      old.b != b ||
      old.tangentSlope != tangentSlope ||
      old.rootX != rootX ||
      old.scrubX != scrubX ||
      old.useDegrees != useDegrees ||
      old.fg != fg;
}

/// Solvers & utilities panel: Quadratic, 2×2 Linear System, Statistics, Base Converter.
class _SolvePanel extends StatefulWidget {
  final ValueChanged<String> onCopy;
  const _SolvePanel({required this.onCopy});

  @override
  State<_SolvePanel> createState() => _SolvePanelState();
}

class _SolvePanelState extends State<_SolvePanel> {
  String _mode = 'Quadratic';
  List<(String, String)> _results = [];

  // Quadratic
  final _qa = TextEditingController(text: '1');
  final _qb = TextEditingController(text: '-5');
  final _qc = TextEditingController(text: '6');

  // 2x2 Linear
  final _a1 = TextEditingController(text: '2');
  final _b1 = TextEditingController(text: '3');
  final _c1 = TextEditingController(text: '8');
  final _a2 = TextEditingController(text: '1');
  final _b2 = TextEditingController(text: '-1');
  final _c2 = TextEditingController(text: '1');

  // Stats
  final _statsCtrl = TextEditingController(text: '4, 8, 15, 16, 23, 42');

  // Base converter
  final _baseCtrl = TextEditingController(text: '255');
  int _fromBase = 10;

  @override
  void dispose() {
    for (final c in [_qa, _qb, _qc, _a1, _b1, _c1, _a2, _b2, _c2, _statsCtrl, _baseCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  double _num(TextEditingController c) => double.tryParse(c.text.trim()) ?? 0;

  void _solve() {
    FocusScope.of(context).unfocus();
    switch (_mode) {
      case 'Quadratic':
        final a = _num(_qa);
        final b = _num(_qb);
        final c = _num(_qc);
        if (a == 0) {
          setState(() {
            _results = b == 0
                ? [('Status', c == 0 ? 'Infinite solutions' : 'No solution')]
                : [('x', AdvancedMathEngine.format(-c / b))];
          });
          return;
        }
        final d = b * b - 4 * a * c;
        final vx = -b / (2 * a);
        final vy = a * vx * vx + b * vx + c;
        if (d > 0) {
          final r1 = (-b + math.sqrt(d)) / (2 * a);
          final r2 = (-b - math.sqrt(d)) / (2 * a);
          setState(() => _results = [
                ('x₁', AdvancedMathEngine.format(r1)),
                ('x₂', AdvancedMathEngine.format(r2)),
                ('Discriminant Δ', AdvancedMathEngine.format(d)),
                ('Vertex (h, k)', '(${AdvancedMathEngine.format(vx)}, ${AdvancedMathEngine.format(vy)})'),
              ]);
        } else if (d == 0) {
          setState(() => _results = [
                ('x (double root)', AdvancedMathEngine.format(vx)),
                ('Discriminant Δ', '0'),
                ('Vertex (h, k)', '(${AdvancedMathEngine.format(vx)}, ${AdvancedMathEngine.format(vy)})'),
              ]);
        } else {
          final real = AdvancedMathEngine.format(vx);
          final imag = AdvancedMathEngine.format(math.sqrt(-d) / (2 * a));
          setState(() => _results = [
                ('x₁', '$real + ${imag}i'),
                ('x₂', '$real - ${imag}i'),
                ('Discriminant Δ', AdvancedMathEngine.format(d)),
                ('Vertex (h, k)', '(${AdvancedMathEngine.format(vx)}, ${AdvancedMathEngine.format(vy)})'),
              ]);
        }
        break;
      case '2×2 System':
        final a1 = _num(_a1), b1 = _num(_b1), c1 = _num(_c1);
        final a2 = _num(_a2), b2 = _num(_b2), c2 = _num(_c2);
        final det = a1 * b2 - a2 * b1;
        if (det.abs() < 1e-12) {
          final detX = c1 * b2 - c2 * b1;
          setState(() => _results = [
                ('Determinant D', '0'),
                (
                  'Status',
                  detX.abs() < 1e-12 ? 'Infinite solutions' : 'No solution',
                ),
              ]);
        } else {
          final x = (c1 * b2 - c2 * b1) / det;
          final y = (a1 * c2 - a2 * c1) / det;
          setState(() => _results = [
                ('x', AdvancedMathEngine.format(x)),
                ('y', AdvancedMathEngine.format(y)),
                ('Determinant D', AdvancedMathEngine.format(det)),
              ]);
        }
        break;
      case 'Stats':
        final vals = _statsCtrl.text
            .split(RegExp(r'[\s,;]+'))
            .where((s) => s.isNotEmpty)
            .map(double.tryParse)
            .whereType<double>()
            .toList();
        if (vals.isEmpty) {
          setState(() => _results = [('Error', 'Enter valid numbers')]);
          return;
        }
        vals.sort();
        final n = vals.length;
        final sum = vals.reduce((a, b) => a + b);
        final mean = sum / n;
        final median = n.isOdd
            ? vals[n ~/ 2]
            : (vals[n ~/ 2 - 1] + vals[n ~/ 2]) / 2;
        final freq = <double, int>{};
        for (final v in vals) {
          freq[v] = (freq[v] ?? 0) + 1;
        }
        final maxF = freq.values.reduce(math.max);
        final modes = maxF > 1
            ? freq.entries
                .where((e) => e.value == maxF)
                .map((e) => AdvancedMathEngine.format(e.key))
                .join(', ')
            : 'None';
        final varPop = vals
                .map((v) => (v - mean) * (v - mean))
                .reduce((a, b) => a + b) /
            n;
        final varSample = n > 1
            ? vals
                    .map((v) => (v - mean) * (v - mean))
                    .reduce((a, b) => a + b) /
                (n - 1)
            : 0.0;
        setState(() => _results = [
              ('Count', '$n'),
              ('Sum', AdvancedMathEngine.format(sum)),
              ('Mean', AdvancedMathEngine.format(mean)),
              ('Median', AdvancedMathEngine.format(median)),
              ('Mode', modes),
              ('Min / Max', '${AdvancedMathEngine.format(vals.first)} / ${AdvancedMathEngine.format(vals.last)}'),
              ('Range', AdvancedMathEngine.format(vals.last - vals.first)),
              ('Std Dev (σ)', AdvancedMathEngine.format(math.sqrt(varPop))),
              ('Std Dev (s)', AdvancedMathEngine.format(math.sqrt(varSample))),
              ('Variance (σ²)', AdvancedMathEngine.format(varPop)),
            ]);
        break;
      case 'Base':
        final raw = _baseCtrl.text.trim();
        final parsed = int.tryParse(raw, radix: _fromBase);
        if (parsed == null) {
          setState(() => _results = [('Error', 'Invalid base-$_fromBase number')]);
          return;
        }
        setState(() => _results = [
              ('DEC (10)', parsed.toRadixString(10)),
              ('HEX (16)', parsed.toRadixString(16).toUpperCase()),
              ('BIN (2)', parsed.toRadixString(2)),
              ('OCT (8)', parsed.toRadixString(8)),
            ]);
    }
  }

  Widget _numField(TextEditingController ctrl, String label) {
    return Expanded(
      child: TextField(
        controller: ctrl,
        keyboardType: const TextInputType.numberWithOptions(
          signed: true,
          decimal: true,
        ),
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const modes = ['Quadratic', '2×2 System', 'Stats', 'Base'];

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        24 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: modes
                .map(
                  (m) => ChoiceChip(
                    label: Text(m),
                    selected: _mode == m,
                    onSelected: (_) => setState(() {
                      _mode = m;
                      _results = [];
                    }),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 14),
          if (_mode == 'Quadratic') ...[
            Text(
              'ax² + bx + c = 0',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _numField(_qa, 'a'),
                const SizedBox(width: 8),
                _numField(_qb, 'b'),
                const SizedBox(width: 8),
                _numField(_qc, 'c'),
              ],
            ),
          ] else if (_mode == '2×2 System') ...[
            Text(
              'a₁x + b₁y = c₁  •  a₂x + b₂y = c₂',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _numField(_a1, 'a₁'),
                const SizedBox(width: 8),
                _numField(_b1, 'b₁'),
                const SizedBox(width: 8),
                _numField(_c1, 'c₁'),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _numField(_a2, 'a₂'),
                const SizedBox(width: 8),
                _numField(_b2, 'b₂'),
                const SizedBox(width: 8),
                _numField(_c2, 'c₂'),
              ],
            ),
          ] else if (_mode == 'Stats') ...[
            TextField(
              controller: _statsCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Numbers (comma or space separated)',
                hintText: '4, 8, 15, 16, 23, 42',
              ),
            ),
          ] else ...[
            Wrap(
              spacing: 8,
              children: [
                (10, 'DEC'),
                (16, 'HEX'),
                (2, 'BIN'),
                (8, 'OCT'),
              ]
                  .map(
                    (b) => ChoiceChip(
                      label: Text(b.$2),
                      selected: _fromBase == b.$1,
                      onSelected: (_) => setState(() => _fromBase = b.$1),
                    ),
                  )
                  .toList(),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _baseCtrl,
              decoration: InputDecoration(
                labelText: 'Value (base $_fromBase)',
              ),
            ),
          ],
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _solve,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('Solve', style: TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
          const SizedBox(height: 16),
          if (_results.isNotEmpty)
            Card(
              child: Column(
                children: _results.asMap().entries.map((entry) {
                  final i = entry.key;
                  final row = entry.value;
                  return Column(
                    children: [
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        dense: true,
                        title: Text(
                          row.$1,
                          style: TextStyle(
                            fontSize: 12,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        trailing: SelectableText(
                          row.$2,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        onTap: () => widget.onCopy(row.$2),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}
