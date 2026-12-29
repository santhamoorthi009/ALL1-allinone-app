import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'calculator_screen.dart';
import 'haptics.dart';

class ExecResult {
  final String stdout;
  final String stderr;
  final int exitCode;
  final int elapsedMs;
  const ExecResult({
    required this.stdout,
    required this.stderr,
    required this.exitCode,
    required this.elapsedMs,
  });
}

class _LangSpec {
  final String id;
  final String label;
  final int judge0Id;
  final bool offline;
  final String starter;
  const _LangSpec({
    required this.id,
    required this.label,
    this.judge0Id = 0,
    this.offline = false,
    required this.starter,
  });
}

class CodeCompilerScreen extends StatefulWidget {
  const CodeCompilerScreen({super.key});
  @override
  State<CodeCompilerScreen> createState() => _CodeCompilerScreenState();
}

class _CodeCompilerScreenState extends State<CodeCompilerScreen> {
  static const List<_LangSpec> _offlineLangs = [
    _LangSpec(
      id: 'all1',
      label: 'All1 Script',
      offline: true,
      starter: '''// Offline JS-like interpreter
function fib(n) {
  if (n <= 1) { return n; }
  return fib(n - 1) + fib(n - 2);
}

print("Fibonacci sequence:");
for (let i = 0; i < 10; i = i + 1) {
  print("fib(" + i + ") = " + fib(i));
}''',
    ),
    _LangSpec(
      id: 'bf',
      label: 'Brainfuck',
      offline: true,
      starter:
          '++++++++[>++++[>++>+++>+++>+<<<<-]>+>+>->>+[<]<-]>>.>---.+++++++..+++.>>.<-.<.+++.------.--------.>>+.>++.',
    ),
    _LangSpec(
      id: 'math',
      label: 'Math Script',
      offline: true,
      starter: '''// One expression per line
sin(30) + cos(60)
2^10
nCr(10, 3)
sqrt(144) * pi''',
    ),
  ];

  static const List<_LangSpec> _onlineLangs = [
    _LangSpec(
      id: 'py',
      label: 'Python',
      judge0Id: 109,
      starter: '''def fib(n):
    a, b = 0, 1
    for _ in range(n):
        print(a, end=" ")
        a, b = b, a + b

fib(10)
print()''',
    ),
    _LangSpec(
      id: 'c',
      label: 'C',
      judge0Id: 103,
      starter: '''#include <stdio.h>

int main() {
    printf("Hello from C!\\n");
    for (int i = 1; i <= 5; i++) {
        printf("%d^2 = %d\\n", i, i * i);
    }
    return 0;
}''',
    ),
    _LangSpec(
      id: 'cpp',
      label: 'C++',
      judge0Id: 105,
      starter: '''#include <iostream>
using namespace std;

int main() {
    cout << "Hello from C++!" << endl;
    int sum = 0;
    for (int i = 1; i <= 10; i++) sum += i;
    cout << "Sum 1..10 = " << sum << endl;
    return 0;
}''',
    ),
    _LangSpec(
      id: 'java',
      label: 'Java',
      judge0Id: 62,
      starter: '''public class Main {
    public static void main(String[] args) {
        System.out.println("Hello from Java!");
        for (int i = 0; i < 5; i++) {
            System.out.println("i = " + i);
        }
    }
}''',
    ),
    _LangSpec(
      id: 'js',
      label: 'JavaScript',
      judge0Id: 102,
      starter: '''const nums = [1, 2, 3, 4, 5];
const squares = nums.map(n => n * n);
console.log("Squares:", squares.join(", "));''',
    ),
    _LangSpec(
      id: 'dart',
      label: 'Dart',
      judge0Id: 90,
      starter: '''void main() {
  print('Hello from Dart!');
  final sum = List.generate(10, (i) => i + 1).reduce((a, b) => a + b);
  print('Sum 1..10 = \$sum');
}''',
    ),
    _LangSpec(
      id: 'rust',
      label: 'Rust',
      judge0Id: 108,
      starter: '''fn main() {
    println!("Hello from Rust!");
    let sum: i32 = (1..=10).sum();
    println!("Sum 1..10 = {}", sum);
}''',
    ),
    _LangSpec(
      id: 'go',
      label: 'Go',
      judge0Id: 107,
      starter: '''package main
import "fmt"

func main() {
    fmt.Println("Hello from Go!")
    for i := 1; i <= 5; i++ {
        fmt.Println(i, i*i)
    }
}''',
    ),
  ];

  static bool _onlineConsent = false;
  bool _onlineMode = false;
  late _LangSpec _lang = _offlineLangs.first;
  late final TextEditingController _codeCtrl = TextEditingController(
    text: _offlineLangs.first.starter,
  );
  final _stdinCtrl = TextEditingController();
  bool _showStdin = false;
  bool _running = false;
  ExecResult? _result;

  @override
  void dispose() {
    _codeCtrl.dispose();
    _stdinCtrl.dispose();
    super.dispose();
  }

  List<_LangSpec> get _langs => _onlineMode ? _onlineLangs : _offlineLangs;

  void _switchMode(bool online) {
    if (_onlineMode == online) return;
    Haptics.tick();
    setState(() {
      _onlineMode = online;
      _lang = _langs.first;
      _codeCtrl.text = _lang.starter;
      _result = null;
    });
  }

  void _selectLang(_LangSpec spec) {
    Haptics.tick();
    setState(() {
      _lang = spec;
      _codeCtrl.text = spec.starter;
      _result = null;
    });
  }

  void _insertSymbol(String sym) {
    Haptics.tap();
    final sel = _codeCtrl.selection;
    final val = sym == 'TAB' ? '  ' : sym;
    if (sel.isValid && sel.start >= 0) {
      _codeCtrl.text = _codeCtrl.text.replaceRange(sel.start, sel.end, val);
      _codeCtrl.selection = TextSelection.collapsed(
        offset: sel.start + val.length,
      );
    } else {
      _codeCtrl.text = '${_codeCtrl.text}$val';
      _codeCtrl.selection = TextSelection.collapsed(
        offset: _codeCtrl.text.length,
      );
    }
  }

  Future<bool?> _askOnlineConsent() {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Use online compiler?'),
        content: const Text(
          'Your code is sent to ce.judge0.com, a public third-party service, to run it. Do not run private or secret code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send and run'),
          ),
        ],
      ),
    );
  }

  Future<void> _run() async {
    Haptics.confirm();
    FocusScope.of(context).unfocus();
    if (!_lang.offline && !_onlineConsent) {
      final ok = await _askOnlineConsent();
      if (ok != true || !mounted) return;
      _onlineConsent = true;
    }
    setState(() => _running = true);
    final sw = Stopwatch()..start();
    ExecResult res;

    try {
      if (_lang.offline) {
        res = switch (_lang.id) {
          'bf' => _runBrainfuck(_codeCtrl.text, _stdinCtrl.text, sw),
          'math' => _runMathScript(_codeCtrl.text, sw),
          _ => All1ScriptInterpreter.run(_codeCtrl.text, sw),
        };
      } else {
        res = await _runJudge0(
          languageId: _lang.judge0Id,
          code: _codeCtrl.text,
          stdin: _stdinCtrl.text,
          sw: sw,
        );
      }
    } catch (e) {
      sw.stop();
      res = ExecResult(
        stdout: '',
        stderr: e.toString(),
        exitCode: 1,
        elapsedMs: sw.elapsedMilliseconds,
      );
    }

    if (res.exitCode != 0) Haptics.error();
    if (!mounted) return;
    setState(() {
      _result = res;
      _running = false;
    });
  }

  ExecResult _runMathScript(String code, Stopwatch sw) {
    final out = StringBuffer();
    final err = StringBuffer();
    var ans = 0.0;
    final lines = code.split('\n');
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty || line.startsWith('//')) continue;
      try {
        final v = AdvancedMathEngine.evaluate(line, useDegrees: true, ans: ans);
        if (v.isFinite) ans = v;
        out.writeln('$line = ${AdvancedMathEngine.format(v)}');
      } catch (e) {
        err.writeln('Line ${i + 1}: $e');
      }
    }
    sw.stop();
    return ExecResult(
      stdout: out.toString().trimRight(),
      stderr: err.toString().trimRight(),
      exitCode: err.isEmpty ? 0 : 1,
      elapsedMs: sw.elapsedMilliseconds,
    );
  }

  ExecResult _runBrainfuck(String code, String stdin, Stopwatch sw) {
    final program = code.replaceAll(RegExp(r'[^><+\-.,\[\]]'), '');
    final brackets = <int, int>{};
    final stack = <int>[];
    for (var i = 0; i < program.length; i++) {
      if (program[i] == '[') {
        stack.add(i);
      } else if (program[i] == ']') {
        if (stack.isEmpty) {
          sw.stop();
          return ExecResult(
            stdout: '',
            stderr: 'Unmatched "]" at instruction $i',
            exitCode: 1,
            elapsedMs: sw.elapsedMilliseconds,
          );
        }
        final open = stack.removeLast();
        brackets[open] = i;
        brackets[i] = open;
      }
    }
    if (stack.isNotEmpty) {
      sw.stop();
      return ExecResult(
        stdout: '',
        stderr: 'Unmatched "[" at instruction ${stack.last}',
        exitCode: 1,
        elapsedMs: sw.elapsedMilliseconds,
      );
    }

    final tape = List<int>.filled(30000, 0);
    var ptr = 0;
    var ip = 0;
    var inIdx = 0;
    var steps = 0;
    const maxSteps = 200000;
    final out = StringBuffer();

    while (ip < program.length && steps < maxSteps) {
      steps++;
      switch (program[ip]) {
        case '>':
          ptr = (ptr + 1) % tape.length;
          break;
        case '<':
          ptr = (ptr - 1 + tape.length) % tape.length;
          break;
        case '+':
          tape[ptr] = (tape[ptr] + 1) & 0xFF;
          break;
        case '-':
          tape[ptr] = (tape[ptr] - 1) & 0xFF;
          break;
        case '.':
          out.writeCharCode(tape[ptr]);
          break;
        case ',':
          tape[ptr] = inIdx < stdin.length ? stdin.codeUnitAt(inIdx++) & 0xFF : 0;
          break;
        case '[':
          if (tape[ptr] == 0) ip = brackets[ip]!;
          break;
        case ']':
          if (tape[ptr] != 0) ip = brackets[ip]!;
          break;
      }
      ip++;
    }
    sw.stop();
    final timedOut = steps >= maxSteps;
    return ExecResult(
      stdout: out.toString(),
      stderr: timedOut ? 'Step limit reached ($maxSteps steps).' : '',
      exitCode: timedOut ? 1 : 0,
      elapsedMs: sw.elapsedMilliseconds,
    );
  }

  Future<ExecResult> _runJudge0({
    required int languageId,
    required String code,
    required String stdin,
    required Stopwatch sw,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    try {
      final req = await client
          .postUrl(
            Uri.parse(
              'https://ce.judge0.com/submissions?base64_encoded=false&wait=true',
            ),
          )
          .timeout(const Duration(seconds: 15));
      req.headers.contentType = ContentType.json;
      req.write(
        jsonEncode({
          'language_id': languageId,
          'source_code': code,
          if (stdin.isNotEmpty) 'stdin': stdin,
        }),
      );
      final res = await req.close().timeout(const Duration(seconds: 25));
      final body = await utf8.decoder.bind(res).join();
      sw.stop();

      if (res.statusCode >= 400) {
        final hint = res.statusCode == 429
            ? 'Judge0 rate limit reached (429). Wait a while, or switch to Offline mode.'
            : res.statusCode >= 500
            ? 'Judge0 is busy (${res.statusCode}). Try again later, or switch to Offline mode.'
            : 'Judge0 API error (${res.statusCode}).';
        final detail = body.trim().replaceAll(RegExp(r'\s+'), ' ');
        final shortDetail = detail.length > 200
            ? '${detail.substring(0, 200)}...'
            : detail;
        return ExecResult(
          stdout: '',
          stderr: shortDetail.isEmpty ? hint : '$hint\n$shortDetail',
          exitCode: 1,
          elapsedMs: sw.elapsedMilliseconds,
        );
      }

      final json = jsonDecode(body) as Map<String, dynamic>;
      final status = json['status'] as Map<String, dynamic>?;
      final statusId = (status?['id'] as num?)?.toInt() ?? 0;
      final statusDesc = status?['description']?.toString() ?? '';
      final stdout = (json['stdout']?.toString() ?? '').trimRight();
      final compileOut = (json['compile_output']?.toString() ?? '').trim();
      final runErr = (json['stderr']?.toString() ?? '').trim();
      final msg = (json['message']?.toString() ?? '').trim();
      final stderr = [
        if (compileOut.isNotEmpty) compileOut,
        if (runErr.isNotEmpty) runErr,
        if (msg.isNotEmpty) msg,
        if (compileOut.isEmpty && runErr.isEmpty && msg.isEmpty && statusId > 3)
          statusDesc,
      ].join('\n').trim();

      final apiTimeSec = double.tryParse(json['time']?.toString() ?? '');
      final elapsedMs = apiTimeSec != null
          ? (apiTimeSec * 1000).round()
          : sw.elapsedMilliseconds;

      return ExecResult(
        stdout: stdout,
        stderr: stderr,
        exitCode: statusId == 3 ? 0 : 1,
        elapsedMs: elapsedMs,
      );
    } on SocketException {
      sw.stop();
      return ExecResult(
        stdout: '',
        stderr: 'No internet connection. Switch to Offline mode for All1 Script, Brainfuck, or Math Script.',
        exitCode: 1,
        elapsedMs: sw.elapsedMilliseconds,
      );
    } finally {
      client.close(force: true);
    }
  }

  void _copy(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text('$label copied'),
          duration: const Duration(milliseconds: 1000),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lineCount = '\n'.allMatches(_codeCtrl.text).length + 1;
    const symbols = ['TAB', '{', '}', '(', ')', '[', ']', ';', ':', '=', '"', "'", '+', '-', '*'];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Code Compiler'),
        actions: [
          IconButton(
            tooltip: 'Toggle STDIN',
            icon: Icon(
              _showStdin ? Icons.input_rounded : Icons.keyboard_tab_rounded,
            ),
            onPressed: () => setState(() => _showStdin = !_showStdin),
          ),
          IconButton(
            tooltip: 'Copy code',
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () => _copy(_codeCtrl.text, 'Code'),
          ),
          IconButton(
            tooltip: 'Clear code',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => setState(() => _codeCtrl.clear()),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Mode toggle: Offline vs Online
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outline, width: 0.8),
                ),
                child: Row(
                  children: [
                    _modeBtn('Offline Interpreter', !_onlineMode, () => _switchMode(false), cs),
                    _modeBtn('Online Compiler', _onlineMode, () => _switchMode(true), cs),
                  ],
                ),
              ),
            ),
            // Language selector chips
            SizedBox(
              height: 40,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: _langs.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final l = _langs[i];
                  return ChoiceChip(
                    label: Text(l.label, style: const TextStyle(fontSize: 12.5)),
                    selected: _lang.id == l.id,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => _selectLang(l),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            // Editor card
            Expanded(
              flex: 5,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Card(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                        child: Row(
                          children: [
                            Text(
                              '${_lang.label.toUpperCase()} • $lineCount lines',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              _onlineMode ? 'REMOTE (JUDGE0 CE)' : 'ON-DEVICE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.9,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: TextField(
                          controller: _codeCtrl,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          onChanged: (_) => setState(() {}),
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 13,
                            height: 1.45,
                            color: cs.onSurface,
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            fillColor: Colors.transparent,
                            contentPadding: EdgeInsets.all(12),
                            hintText: 'Write code here...',
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      // Quick symbol bar
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          scrollDirection: Axis.horizontal,
                          itemCount: symbols.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 4),
                          itemBuilder: (_, i) => InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _insertSymbol(symbols[i]),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: cs.surfaceContainer,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: cs.outline,
                                  width: 0.6,
                                ),
                              ),
                              child: Text(
                                symbols[i],
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_showStdin)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: TextField(
                  controller: _stdinCtrl,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                  decoration: const InputDecoration(
                    labelText: 'STDIN (optional input)',
                    isDense: true,
                  ),
                ),
              ),
            // Run bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _running ? null : _run,
                  icon: _running
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: cs.surfaceContainerLowest,
                          ),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 22),
                  label: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    child: Text(
                      _running ? 'Running...' : 'RUN ${_lang.label.toUpperCase()}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            // Output console
            Expanded(
              flex: 3,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  12 + MediaQuery.of(context).viewInsets.bottom,
                ),
                child: Card(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 6, 4),
                        child: Row(
                          children: [
                            Text(
                              _result == null
                                  ? 'OUTPUT'
                                  : 'EXIT ${_result!.exitCode} • ${_result!.elapsedMs} ms',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            const Spacer(),
                            if (_result != null)
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.copy_rounded, size: 16),
                                onPressed: () => _copy(
                                  [_result!.stdout, _result!.stderr]
                                      .where((s) => s.isNotEmpty)
                                      .join('\n'),
                                  'Output',
                                ),
                              ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(12),
                          child: _result == null
                              ? Text(
                                  'Tap RUN to execute your code.',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                )
                              : SelectableText(
                                  [
                                    if (_result!.stdout.isNotEmpty)
                                      _result!.stdout,
                                    if (_result!.stderr.isNotEmpty)
                                      '[stderr]\n${_result!.stderr}',
                                    if (_result!.stdout.isEmpty &&
                                        _result!.stderr.isEmpty)
                                      '(no output)',
                                  ].join('\n\n'),
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 12.5,
                                    height: 1.4,
                                    color: cs.onSurface,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeBtn(String label, bool active, VoidCallback onTap, ColorScheme cs) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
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
              fontSize: 12,
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
              color: active ? cs.surfaceContainerLowest : cs.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Pure-Dart offline interpreter for All1 Script (JS-like syntax).
/// Supports variables, arithmetic/logic, strings, arrays, if/else,
/// while/for loops, functions with recursion, print/console.log, and math built-ins.
class All1ScriptInterpreter {
  static ExecResult run(String source, Stopwatch sw) {
    final stdout = StringBuffer();
    try {
      final tokens = _tokenize(source);
      final interp = _Interp(tokens, stdout);
      interp.executeProgram();
      sw.stop();
      return ExecResult(
        stdout: stdout.toString().trimRight(),
        stderr: '',
        exitCode: 0,
        elapsedMs: sw.elapsedMilliseconds,
      );
    } catch (e) {
      sw.stop();
      return ExecResult(
        stdout: stdout.toString().trimRight(),
        stderr: e.toString().replaceFirst('FormatException: ', ''),
        exitCode: 1,
        elapsedMs: sw.elapsedMilliseconds,
      );
    }
  }

  static List<String> _tokenize(String src) {
    final out = <String>[];
    var i = 0;
    while (i < src.length) {
      final c = src[i];
      if (c == ' ' || c == '\t' || c == '\r' || c == '\n') {
        i++;
        continue;
      }
      if (c == '/' && i + 1 < src.length && src[i + 1] == '/') {
        while (i < src.length && src[i] != '\n') {
          i++;
        }
        continue;
      }
      if (c == '"' || c == "'") {
        final q = c;
        i++;
        final sb = StringBuffer('"');
        while (i < src.length && src[i] != q) {
          if (src[i] == '\\' && i + 1 < src.length) {
            i++;
            sb.write(switch (src[i]) {
              'n' => '\n',
              't' => '\t',
              _ => src[i],
            });
          } else {
            sb.write(src[i]);
          }
          i++;
        }
        if (i >= src.length) throw const FormatException('Unterminated string');
        i++;
        out.add(sb.toString());
        continue;
      }
      if (i + 1 < src.length) {
        final two = src.substring(i, i + 2);
        if (const ['==', '!=', '<=', '>=', '&&', '||', '**'].contains(two)) {
          out.add(two);
          i += 2;
          continue;
        }
      }
      if ('+-*/%<>!=(){}[];,.'.contains(c)) {
        out.add(c);
        i++;
        continue;
      }
      if (RegExp(r'[0-9]').hasMatch(c)) {
        final s = i;
        while (i < src.length && RegExp(r'[0-9.]').hasMatch(src[i])) {
          i++;
        }
        out.add(src.substring(s, i));
        continue;
      }
      if (RegExp(r'[a-zA-Z_]').hasMatch(c)) {
        final s = i;
        while (i < src.length && RegExp(r'[a-zA-Z0-9_]').hasMatch(src[i])) {
          i++;
        }
        out.add(src.substring(s, i));
        continue;
      }
      throw FormatException('Unexpected character "$c"');
    }
    return out;
  }
}

class _ReturnSignal {
  final Object? value;
  const _ReturnSignal(this.value);
}

class _FuncDef {
  final List<String> params;
  final int bodyStart;
  final int bodyEnd;
  const _FuncDef(this.params, this.bodyStart, this.bodyEnd);
}

class _Interp {
  final List<String> t;
  final StringBuffer out;
  int pos = 0;
  int _steps = 0;
  int _suppress = 0;
  static const int _maxSteps = 100000;
  final List<Map<String, Object?>> _scopes = [{}];
  final Map<String, _FuncDef> _funcs = {};

  _Interp(this.t, this.out);

  void _tick() {
    if (++_steps > _maxSteps) {
      throw const FormatException('Execution limit exceeded (possible infinite loop)');
    }
  }

  bool get _eof => pos >= t.length;
  String get _cur => t[pos];

  bool _match(String s) {
    if (!_eof && _cur == s) {
      pos++;
      return true;
    }
    return false;
  }

  void _expect(String s) {
    if (!_match(s)) {
      throw FormatException('Expected "$s"${_eof ? " at end" : " got $_cur"}');
    }
  }

  Object? _getVar(String name) {
    for (var i = _scopes.length - 1; i >= 0; i--) {
      if (_scopes[i].containsKey(name)) return _scopes[i][name];
    }
    if (_suppress > 0) return null;
    throw FormatException('Undefined variable "$name"');
  }

  void _setVar(String name, Object? value, {bool declare = false}) {
    if (declare) {
      _scopes.last[name] = value;
      return;
    }
    for (var i = _scopes.length - 1; i >= 0; i--) {
      if (_scopes[i].containsKey(name)) {
        _scopes[i][name] = value;
        return;
      }
    }
    _scopes.last[name] = value;
  }

  int _findMatching(int openPos, String open, String close) {
    var depth = 0;
    for (var i = openPos; i < t.length; i++) {
      if (t[i] == open) depth++;
      if (t[i] == close) {
        depth--;
        if (depth == 0) return i;
      }
    }
    throw FormatException('Unclosed "$open"');
  }

  void executeProgram() {
    while (!_eof) {
      _execStmt();
    }
  }

  void _execRange(int start, int end) {
    final saved = pos;
    pos = start;
    try {
      while (pos < end) {
        _execStmt();
      }
    } finally {
      pos = saved;
    }
  }

  void _execStmt() {
    _tick();
    if (_eof) return;
    if (_match(';')) return;

    if (_match('{')) {
      final end = _findMatching(pos - 1, '{', '}');
      while (pos < end) {
        _execStmt();
      }
      pos = end + 1;
      return;
    }

    if (_match('function')) {
      final name = t[pos++];
      _expect('(');
      final params = <String>[];
      if (!_match(')')) {
        params.add(t[pos++]);
        while (_match(',')) {
          params.add(t[pos++]);
        }
        _expect(')');
      }
      final bodyOpen = pos;
      _expect('{');
      final bodyEnd = _findMatching(bodyOpen, '{', '}');
      _funcs[name] = _FuncDef(params, bodyOpen + 1, bodyEnd);
      pos = bodyEnd + 1;
      return;
    }

    if (_match('let') || _match('var') || _match('const')) {
      final name = t[pos++];
      Object? val;
      if (_match('=')) val = _parseExpr();
      _match(';');
      _setVar(name, val, declare: true);
      return;
    }

    if (_match('return')) {
      Object? val;
      if (!_eof && _cur != ';' && _cur != '}') {
        val = _parseExpr();
      }
      _match(';');
      throw _ReturnSignal(val);
    }

    if (_match('if')) {
      _expect('(');
      final cond = _truthy(_parseExpr());
      _expect(')');
      final thenOpen = pos;
      _expect('{');
      final thenEnd = _findMatching(thenOpen, '{', '}');
      pos = thenEnd + 1;

      if (cond) {
        _execRange(thenOpen + 1, thenEnd);
        while (_match('else')) {
          if (_match('if')) {
            final pOpen = pos;
            _expect('(');
            pos = _findMatching(pOpen, '(', ')') + 1;
          }
          final skipOpen = pos;
          _expect('{');
          pos = _findMatching(skipOpen, '{', '}') + 1;
        }
      } else {
        while (_match('else')) {
          if (_match('if')) {
            _expect('(');
            final ec = _truthy(_parseExpr());
            _expect(')');
            final eOpen = pos;
            _expect('{');
            final eEnd = _findMatching(eOpen, '{', '}');
            pos = eEnd + 1;
            if (ec) {
              _execRange(eOpen + 1, eEnd);
              while (_match('else')) {
                if (_match('if')) {
                  final pOpen = pos;
                  _expect('(');
                  pos = _findMatching(pOpen, '(', ')') + 1;
                }
                final skipOpen = pos;
                _expect('{');
                pos = _findMatching(skipOpen, '{', '}') + 1;
              }
              break;
            }
          } else {
            final eOpen = pos;
            _expect('{');
            final eEnd = _findMatching(eOpen, '{', '}');
            pos = eEnd + 1;
            _execRange(eOpen + 1, eEnd);
            break;
          }
        }
      }
      return;
    }

    if (_match('while')) {
      final condStart = pos;
      _expect('(');
      final condEnd = _findMatching(condStart, '(', ')');
      final bodyOpen = condEnd + 1;
      pos = bodyOpen;
      _expect('{');
      final bodyEnd = _findMatching(bodyOpen, '{', '}');
      while (true) {
        _tick();
        pos = condStart + 1;
        final cond = _truthy(_parseExpr());
        if (!cond) break;
        _execRange(bodyOpen + 1, bodyEnd);
      }
      pos = bodyEnd + 1;
      return;
    }

    if (_match('for')) {
      final forOpen = pos;
      _expect('(');
      final parenClose = _findMatching(forOpen, '(', ')');
      _scopes.add({});
      if (!_match(';')) {
        _execStmt();
      }
      final condStart = pos;
      final semi2 = t.indexOf(';', condStart);
      final stepStart = semi2 + 1;
      final bodyOpen = parenClose + 1;
      pos = bodyOpen;
      _expect('{');
      final bodyEnd = _findMatching(bodyOpen, '{', '}');

      try {
        while (true) {
          _tick();
          if (condStart < semi2) {
            pos = condStart;
            if (!_truthy(_parseExpr())) break;
          }
          _execRange(bodyOpen + 1, bodyEnd);
          if (stepStart < parenClose) {
            _execRange(stepStart, parenClose);
          }
        }
      } finally {
        _scopes.removeLast();
        pos = bodyEnd + 1;
      }
      return;
    }

    // Handle assignment: name = expr
    if (pos + 1 < t.length && t[pos + 1] == '=' && _isIdent(_cur)) {
      final name = t[pos++];
      pos++; // '='
      final val = _parseExpr();
      _match(';');
      _setVar(name, val);
      return;
    }

    _parseExpr();
    _match(';');
  }

  Object? _parseExpr() => _parseOr();

  Object? _parseOr() {
    var l = _parseAnd();
    while (!_eof && _cur == '||') {
      pos++;
      if (_truthy(l)) {
        _suppress++;
        try {
          _parseAnd();
        } finally {
          _suppress--;
        }
        l = true;
      } else {
        l = _truthy(_parseAnd());
      }
    }
    return l;
  }

  Object? _parseAnd() {
    var l = _parseEq();
    while (!_eof && _cur == '&&') {
      pos++;
      if (!_truthy(l)) {
        _suppress++;
        try {
          _parseEq();
        } finally {
          _suppress--;
        }
        l = false;
      } else {
        l = _truthy(_parseEq());
      }
    }
    return l;
  }

  Object? _parseEq() {
    var l = _parseCmp();
    while (!_eof && (_cur == '==' || _cur == '!=')) {
      final op = t[pos++];
      final r = _parseCmp();
      l = op == '==' ? l == r : l != r;
    }
    return l;
  }

  Object? _parseCmp() {
    var l = _parseAdd();
    while (!_eof && const ['<', '<=', '>', '>='].contains(_cur)) {
      final op = t[pos++];
      final r = _parseAdd();
      final a = _toNum(l);
      final b = _toNum(r);
      l = switch (op) {
        '<' => a < b,
        '<=' => a <= b,
        '>' => a > b,
        _ => a >= b,
      };
    }
    return l;
  }

  Object? _parseAdd() {
    var l = _parseMul();
    while (!_eof && (_cur == '+' || _cur == '-')) {
      final op = t[pos++];
      final r = _parseMul();
      if (op == '+' && (l is String || r is String)) {
        l = '${_stringify(l)}${_stringify(r)}';
      } else {
        l = op == '+' ? _toNum(l) + _toNum(r) : _toNum(l) - _toNum(r);
      }
    }
    return l;
  }

  Object? _parseMul() {
    var l = _parseUnary();
    while (!_eof && (_cur == '*' || _cur == '/' || _cur == '%' || _cur == '**')) {
      final op = t[pos++];
      final r = _parseUnary();
      l = switch (op) {
        '*' => _toNum(l) * _toNum(r),
        '/' => _toNum(l) / _toNum(r),
        '%' => _toNum(l) % _toNum(r),
        _ => math.pow(_toNum(l), _toNum(r)).toDouble(),
      };
    }
    return l;
  }

  Object? _parseUnary() {
    if (_match('!')) return !_truthy(_parseUnary());
    if (_match('-')) return -_toNum(_parseUnary());
    if (_match('+')) return _toNum(_parseUnary());
    return _parsePrimary();
  }

  Object? _parsePrimary() {
    if (_eof) throw const FormatException('Unexpected end of input');
    final tok = t[pos++];

    if (tok == '(') {
      final v = _parseExpr();
      _expect(')');
      return v;
    }
    if (tok == '[') {
      final list = <Object?>[];
      if (!_match(']')) {
        list.add(_parseExpr());
        while (_match(',')) {
          if (_match(']')) return list;
          list.add(_parseExpr());
        }
        _expect(']');
      }
      return list;
    }
    if (tok.startsWith('"')) return tok.substring(1);
    if (tok == 'true') return true;
    if (tok == 'false') return false;
    if (tok == 'null') return null;

    final n = double.tryParse(tok);
    if (n != null) return n;

    // Support console.log(...)
    if (tok == 'console' && _match('.') && _match('log')) {
      final args = _parseArgs();
      if (_suppress == 0) out.writeln(args.map(_stringify).join(' '));
      return null;
    }

    if (!_eof && _cur == '(') {
      final args = _parseArgs();
      return _call(tok, args);
    }

    Object? val = _getVar(tok);
    while (_match('[')) {
      final idx = _parseExpr();
      _expect(']');
      if (_suppress > 0) continue;
      final i = _toNum(idx).round();
      if (val is List) {
        if (i < 0 || i >= val.length) {
          throw FormatException('Index $i out of range (length ${val.length})');
        }
        val = val[i];
      } else if (val is String) {
        if (i < 0 || i >= val.length) {
          throw FormatException('Index $i out of range (length ${val.length})');
        }
        val = val[i];
      }
    }
    return val;
  }

  List<Object?> _parseArgs() {
    _expect('(');
    final args = <Object?>[];
    if (!_match(')')) {
      args.add(_parseExpr());
      while (_match(',')) {
        args.add(_parseExpr());
      }
      _expect(')');
    }
    return args;
  }

  Object? _call(String name, List<Object?> args) {
    if (_suppress > 0) return null;
    double numArg(int i) {
      if (i >= args.length) {
        throw FormatException('Missing argument ${i + 1} for $name()');
      }
      return _toNum(args[i]);
    }

    switch (name) {
      case 'print':
        out.writeln(args.map(_stringify).join(' '));
        return null;
      case 'sqrt':
        return math.sqrt(numArg(0));
      case 'sin':
        return math.sin(numArg(0));
      case 'cos':
        return math.cos(numArg(0));
      case 'tan':
        return math.tan(numArg(0));
      case 'abs':
        return numArg(0).abs();
      case 'floor':
        return numArg(0).floorToDouble();
      case 'ceil':
        return numArg(0).ceilToDouble();
      case 'round':
        return numArg(0).roundToDouble();
      case 'pow':
        return math.pow(numArg(0), numArg(1)).toDouble();
      case 'min':
        return math.min(numArg(0), numArg(1));
      case 'max':
        return math.max(numArg(0), numArg(1));
      case 'len':
        final v = args.isNotEmpty ? args[0] : null;
        if (v is List) return v.length.toDouble();
        if (v is String) return v.length.toDouble();
        return 0.0;
      case 'push':
        if (args.length < 2) {
          throw const FormatException('push(list, value) needs 2 arguments');
        }
        final list = args[0];
        if (list is List) {
          list.add(args[1]);
          return list.length.toDouble();
        }
        return null;
      case 'str':
        return _stringify(args.isNotEmpty ? args[0] : null);
      case 'num':
        return args.isEmpty ? 0.0 : _toNum(args[0]);
    }

    final fn = _funcs[name];
    if (fn == null) throw FormatException('Unknown function "$name"');
    final scope = <String, Object?>{};
    for (var i = 0; i < fn.params.length; i++) {
      scope[fn.params[i]] = i < args.length ? args[i] : null;
    }
    _scopes.add(scope);
    try {
      _execRange(fn.bodyStart, fn.bodyEnd);
    } on _ReturnSignal catch (r) {
      _scopes.removeLast();
      return r.value;
    }
    _scopes.removeLast();
    return null;
  }

  static bool _isIdent(String s) => RegExp(r'^[a-zA-Z_][a-zA-Z0-9_]*$').hasMatch(s);

  static bool _truthy(Object? v) {
    if (v == null || v == false || v == 0 || v == 0.0 || v == '') return false;
    return true;
  }

  double _toNum(Object? v) {
    if (_suppress > 0) return 0;
    if (v is num) return v.toDouble();
    if (v is bool) return v ? 1 : 0;
    if (v is String) return double.parse(v);
    throw FormatException('Cannot convert $v to number');
  }

  static String _stringify(Object? v) {
    if (v == null) return 'null';
    if (v is double) {
      return (v - v.roundToDouble()).abs() < 1e-12 && v.abs() < 1e15
          ? v.round().toString()
          : v.toString();
    }
    if (v is List) return '[${v.map(_stringify).join(', ')}]';
    return v.toString();
  }
}
