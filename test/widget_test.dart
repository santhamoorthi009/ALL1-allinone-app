import 'package:flutter_test/flutter_test.dart';

import 'package:my_first_app/calculator_screen.dart';
import 'package:my_first_app/main.dart';

void main() {
  testWidgets('All1App renders monotone home with active tools', (tester) async {
    await tester.pumpWidget(const All1App());
    expect(find.text('All1'), findsOneWidget);
    expect(find.text('PDF Suite'), findsOneWidget);
    expect(find.text('Calculator'), findsOneWidget);
    expect(find.text('Device Doctor'), findsOneWidget);
    // Non-working modules removed from HomeScreen
    expect(find.text('VPN Shield'), findsNothing);
    expect(find.text('Code Compiler'), findsNothing);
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
    // Parenthesis and distinct CLEAR button are visible
    expect(find.text('('), findsOneWidget);
    expect(find.text(')'), findsOneWidget);
    expect(find.text('CLEAR'), findsOneWidget);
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
}
