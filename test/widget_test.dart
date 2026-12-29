import 'package:flutter_test/flutter_test.dart';

import 'package:my_first_app/calculator_screen.dart';
import 'package:my_first_app/code_compiler_screen.dart';
import 'package:my_first_app/essentials_screen.dart';
import 'package:my_first_app/main.dart';

void main() {
  testWidgets('All1App renders monotone home with active tools', (tester) async {
    await tester.pumpWidget(const All1App());
    expect(find.text('All1'), findsOneWidget);
    expect(find.text('PDF Suite'), findsOneWidget);
    expect(find.text('Calculator'), findsOneWidget);
    expect(find.text('Device Doctor'), findsOneWidget);
    expect(find.text('Code Compiler'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Doc Scanner'), 200);
    expect(find.text('Doc Scanner'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Essentials'), 200);
    expect(find.text('Essentials'), findsOneWidget);
    // Non-working modules removed from HomeScreen
    expect(find.text('VPN Shield'), findsNothing);
  });

  testWidgets('EssentialsScreen opens all 4 tools', (tester) async {
    await tester.pumpWidget(const All1App());
    await tester.scrollUntilVisible(find.text('Essentials'), 300);
    await tester.tap(find.text('Essentials'));
    await tester.pumpAndSettle();

    expect(find.text('QR Generator'), findsOneWidget);
    expect(find.text('Notes'), findsOneWidget);
    expect(find.text('Unit Converter'), findsOneWidget);
    expect(find.text('Speed Test'), findsOneWidget);
  });

  test('UnitConverterEngine accuracy', () {
    expect(UnitConverterEngine.convert('Temp', '°C', '°F', 100), closeTo(212, 1e-9));
    expect(UnitConverterEngine.convert('Temp', '°C', 'K', 0), closeTo(273.15, 1e-9));
    expect(UnitConverterEngine.convert('Length', 'km', 'm', 2.5), closeTo(2500, 1e-9));
    expect(UnitConverterEngine.convert('Data', 'KiB', 'B', 1), closeTo(1024, 1e-9));
    expect(UnitConverterEngine.convert('Mass', 'kg', 'lb', 1), closeTo(2.20462262, 1e-6));
  });

  testWidgets('PdfSuiteScreen lists only working editors', (tester) async {
    await tester.pumpWidget(const All1App());
    await tester.tap(find.text('PDF Suite'));
    await tester.pumpAndSettle();

    expect(find.text('Merge PDF'), findsOneWidget);
    expect(find.text('Split / Extract'), findsOneWidget);
    expect(find.text('Remove Pages'), findsOneWidget);
    expect(find.text('Images to PDF'), findsOneWidget);
    expect(find.text('Rotate PDF'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Compress PDF'), 300);
    expect(find.text('Compress PDF'), findsOneWidget);
    // Removed non-working tools should not appear
    expect(find.text('OCR PDF'), findsNothing);
    expect(find.text('AI Summarizer'), findsNothing);
    expect(find.text('WORD to PDF'), findsNothing);
  });

  testWidgets('CalculatorScreen opens cleanly without overflow', (tester) async {
    await tester.pumpWidget(const All1App());
    await tester.tap(find.text('Calculator'));
    await tester.pumpAndSettle();

    expect(find.text('Calc'), findsOneWidget);
    expect(find.text('Calculus'), findsOneWidget);
    expect(find.text('Solve'), findsOneWidget);
    expect(find.text('('), findsOneWidget);
    expect(find.text(')'), findsOneWidget);
    expect(find.text('CLEAR'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Calculus tab renders interactive graph and math keys', (tester) async {
    await tester.pumpWidget(const All1App());
    await tester.tap(find.text('Calculator'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calculus'));
    await tester.pumpAndSettle();

    expect(find.text('GRAPH (DRAG TO INSPECT)'), findsOneWidget);
    expect(find.text('TRY AN EXAMPLE'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('AdvancedMathEngine core & calculus accuracy', () {
    expect(AdvancedMathEngine.evaluate('sin(30)', useDegrees: true), closeTo(0.5, 1e-10));
    expect(AdvancedMathEngine.evaluate('sin(pi/2)', useDegrees: false), closeTo(1.0, 1e-10));
    expect(AdvancedMathEngine.evaluate('2(3+4)'), closeTo(14.0, 1e-10));
    expect(AdvancedMathEngine.evaluate('5!'), closeTo(120.0, 1e-10));
    expect(AdvancedMathEngine.evaluate('nCr(10,3)'), closeTo(120.0, 1e-10));
    expect(AdvancedMathEngine.evaluate('nPr(5,2)'), closeTo(20.0, 1e-10));
    expect(AdvancedMathEngine.evaluate('log(1000)'), closeTo(3.0, 1e-10));
    expect(AdvancedMathEngine.evaluate('log2(16)'), closeTo(4.0, 1e-10));
    expect(AdvancedMathEngine.evaluate('cbrt(-27)'), closeTo(-3.0, 1e-10));
    expect(AdvancedMathEngine.derivative('x^2', 3), closeTo(6.0, 1e-7));
    expect(AdvancedMathEngine.integrate('x^2', 0, 1), closeTo(1 / 3, 1e-7));
    expect(AdvancedMathEngine.findRoot('x^2 - 4', 3).root, closeTo(2.0, 1e-8));
    expect(AdvancedMathEngine.summation('x', 1, 10), closeTo(55.0, 1e-10));
  });

  test('All1ScriptInterpreter runs recursion and loops', () {
    final res = All1ScriptInterpreter.run('''
      function fib(n) {
        if (n <= 1) { return n; }
        return fib(n - 1) + fib(n - 2);
      }
      print(fib(7));
      let s = 0;
      for (let i = 1; i <= 5; i = i + 1) {
        s = s + i;
      }
      print(s);
    ''', Stopwatch()..start());
    expect(res.exitCode, 0);
    expect(res.stdout, '13\n15');
  });
}
