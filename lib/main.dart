import 'package:material_ui/material_ui.dart';

import 'calculator_screen.dart';
import 'code_compiler_screen.dart';
import 'device_doctor_screen.dart';
import 'doc_scanner_screen.dart';
import 'essentials_screen.dart';
import 'haptics.dart';
import 'pdf_suite_screen.dart';

void main() => runApp(const All1App());

class All1App extends StatefulWidget {
  const All1App({super.key});
  @override
  State<All1App> createState() => _All1AppState();
}

class _All1AppState extends State<All1App> {
  ThemeMode _themeMode = ThemeMode.dark;

  void _toggleTheme() => setState(
    () => _themeMode = _themeMode == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark,
  );

  ThemeData _buildTheme(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final surface = isDark ? const Color(0xFF141414) : const Color(0xFFFFFFFF);
    final surfaceHigh = isDark
        ? const Color(0xFF1F1F1F)
        : const Color(0xFFEBEBEB);
    final fg = isDark ? const Color(0xFFF5F5F5) : const Color(0xFF111111);
    final fgMuted = isDark ? const Color(0xFFA3A3A3) : const Color(0xFF525252);
    final outline = isDark ? const Color(0xFF2B2B2B) : const Color(0xFFD4D4D4);

    final scheme = ColorScheme(
      brightness: brightness,
      primary: fg,
      onPrimary: bg,
      primaryContainer: surfaceHigh,
      onPrimaryContainer: fg,
      secondary: fgMuted,
      onSecondary: bg,
      secondaryContainer: surfaceHigh,
      onSecondaryContainer: fg,
      tertiary: fg,
      onTertiary: bg,
      error: isDark ? const Color(0xFFD4D4D4) : const Color(0xFF262626),
      onError: isDark ? const Color(0xFF111111) : const Color(0xFFFFFFFF),
      surface: surface,
      onSurface: fg,
      onSurfaceVariant: fgMuted,
      surfaceContainerLowest: bg,
      surfaceContainerLow: surface,
      surfaceContainer: surfaceHigh,
      surfaceContainerHigh: surfaceHigh,
      surfaceContainerHighest: outline,
      outline: outline,
      outlineVariant: outline.withValues(alpha: 0.6),
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      dividerColor: outline,
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: fg,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        iconTheme: IconThemeData(color: fg),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: surface,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: outline, width: 1),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: fg,
          foregroundColor: bg,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          side: BorderSide(color: outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: fg, width: 1.4),
        ),
        labelStyle: TextStyle(color: fgMuted, fontSize: 13),
        hintStyle: TextStyle(color: fgMuted.withValues(alpha: 0.7)),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surface,
        selectedColor: fg,
        labelStyle: TextStyle(color: fg, fontSize: 13),
        secondaryLabelStyle: TextStyle(color: bg, fontSize: 13),
        side: BorderSide(color: outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        checkmarkColor: bg,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: fg,
        contentTextStyle: TextStyle(color: bg, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: fg,
        inactiveTrackColor: outline,
        thumbColor: fg,
        overlayColor: fg.withValues(alpha: 0.12),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? bg : fgMuted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? fg : surfaceHigh,
        ),
        trackOutlineColor: WidgetStateProperty.all(outline),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'All1',
      debugShowCheckedModeBanner: false,
      themeMode: _themeMode,
      theme: _buildTheme(Brightness.light),
      darkTheme: _buildTheme(Brightness.dark),
      home: HomeScreen(
        isDark: _themeMode == ThemeMode.dark,
        onToggleTheme: _toggleTheme,
      ),
    );
  }
}

/// Subtle, non-stacking floating toast
void showQuickToast(BuildContext context, String msg) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(msg),
      duration: const Duration(milliseconds: 1400),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
  );
}

class ToolItem {
  final String title;
  final String subtitle;
  final String meta;
  final IconData icon;
  final String category;
  const ToolItem({
    required this.title,
    required this.subtitle,
    required this.meta,
    required this.icon,
    required this.category,
  });
}

class HomeScreen extends StatelessWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;
  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
  });

  static const List<ToolItem> activeTools = [
    ToolItem(
      title: 'PDF Suite',
      subtitle: 'Merge, split, remove, rotate, watermark, number, protect, compress & extract text',
      meta: '10 working editors',
      icon: Icons.picture_as_pdf_outlined,
      category: 'pdf',
    ),
    ToolItem(
      title: 'Calculator',
      subtitle: 'Scientific keypad, DEG/RAD, calculus (d/dx, integral, roots, sum), solvers, stats & bases',
      meta: '3 math workspaces',
      icon: Icons.calculate_outlined,
      category: 'calc',
    ),
    ToolItem(
      title: 'Device Doctor',
      subtitle: 'Processor & GPU art, CPU °C, clocks, RAM, storage, battery health & SQLite history',
      meta: 'Live hardware telemetry',
      icon: Icons.monitor_heart_outlined,
      category: 'device',
    ),
    ToolItem(
      title: 'Code Compiler',
      subtitle: 'Offline interpreters (All1 Script, Brainfuck, Math) & online compiler (Python, C, C++, Java, Dart, Rust, Go)',
      meta: 'Offline + Online',
      icon: Icons.terminal_rounded,
      category: 'code',
    ),
    ToolItem(
      title: 'Doc Scanner',
      subtitle: 'Camera & gallery scan, Magic Clean / B&W / Grayscale filters, reorder pages & export to PDF',
      meta: 'Offline document scan',
      icon: Icons.document_scanner_outlined,
      category: 'scan',
    ),
    ToolItem(
      title: 'Essentials',
      subtitle: 'QR Generator (PNG export), Notes (SQLite), Unit Converter (10 categories) & Speed Test',
      meta: '4 everyday tools',
      icon: Icons.grid_view_rounded,
      category: 'utils',
    ),
  ];

  void _openTool(BuildContext context, ToolItem tool) {
    Haptics.tap();
    if (tool.category == 'pdf') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const PdfSuiteScreen()),
      );
    } else if (tool.category == 'calc') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CalculatorScreen()),
      );
    } else if (tool.category == 'device') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DeviceDoctorScreen()),
      );
    } else if (tool.category == 'code') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const CodeCompilerScreen()),
      );
    } else if (tool.category == 'scan') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DocScannerScreen()),
      );
    } else if (tool.category == 'utils') {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const EssentialsScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'All1',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.8,
                            color: cs.onSurface,
                          ),
                        ),
                        Text(
                          'Monotone utility workspace',
                          style: TextStyle(
                            fontSize: 13,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: isDark ? 'Switch to light' : 'Switch to dark',
                    onPressed: () {
                      Haptics.tick();
                      onToggleTheme();
                    },
                    icon: Icon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      color: cs.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 4, bottom: 10),
                    child: Text(
                      'ACTIVE TOOLS',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ),
                  ...activeTools.map(
                    (tool) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: () => _openTool(context, tool),
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: cs.onSurface.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    tool.icon,
                                    color: cs.onSurface,
                                    size: 24,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              tool.title,
                                              style: TextStyle(
                                                fontSize: 17,
                                                fontWeight: FontWeight.w700,
                                                color: cs.onSurface,
                                              ),
                                            ),
                                          ),
                                          Icon(
                                            Icons.arrow_forward_rounded,
                                            size: 18,
                                            color: cs.onSurfaceVariant,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(
                                        tool.subtitle,
                                        style: TextStyle(
                                          fontSize: 13,
                                          height: 1.35,
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: cs.surfaceContainer,
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          border: Border.all(
                                            color: cs.outline,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: Text(
                                          tool.meta,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: cs.onSurface,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
