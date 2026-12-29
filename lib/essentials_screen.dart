import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:sqflite/sqflite.dart';

import 'haptics.dart';

void _toast(BuildContext context, String msg) {
  final m = ScaffoldMessenger.of(context);
  m.clearSnackBars();
  m.showSnackBar(
    SnackBar(
      content: Text(msg),
      duration: const Duration(milliseconds: 1400),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
  );
}

/// Escape special characters for the Wi-Fi QR payload format.
String _qrWifiEscape(String value) =>
    value.replaceAllMapped(RegExp(r'[\\;:,"]'), (m) => '\\${m[0]}');

class EssentialsScreen extends StatelessWidget {
  const EssentialsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const items = [
      (
        'QR Generator',
        'Text, URL, Wi-Fi, email & phone QR codes — save as PNG',
        Icons.qr_code_2_rounded,
        'qr',
      ),
      (
        'Notes',
        'Searchable offline notes with pin & SQLite persistence',
        Icons.sticky_note_2_outlined,
        'notes',
      ),
      (
        'Unit Converter',
        'Length, mass, temp, area, volume, speed, time, data, energy & pressure',
        Icons.swap_horiz_rounded,
        'units',
      ),
      (
        'Speed Test',
        'Live ping, jitter, download & upload Mbps gauge',
        Icons.speed_rounded,
        'speed',
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('Essentials')),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 10),
          itemBuilder: (context, i) {
            final item = items[i];
            return Card(
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                leading: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.onSurface.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(item.$3, color: cs.onSurface, size: 22),
                ),
                title: Text(
                  item.$1,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurface,
                  ),
                ),
                subtitle: Text(
                  item.$2,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  color: cs.onSurfaceVariant,
                ),
                onTap: () {
                  Haptics.tap();
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => switch (item.$4) {
                        'qr' => const _QrGeneratorScreen(),
                        'notes' => const _NotesScreen(),
                        'units' => const _UnitConverterScreen(),
                        _ => const _SpeedTestScreen(),
                      },
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 1. QR CODE GENERATOR
// ---------------------------------------------------------------------------
class _QrGeneratorScreen extends StatefulWidget {
  const _QrGeneratorScreen();
  @override
  State<_QrGeneratorScreen> createState() => _QrGeneratorScreenState();
}

class _QrGeneratorScreenState extends State<_QrGeneratorScreen> {
  String _type = 'Text'; // Text, Wi-Fi, Email, Phone
  int _ecLevel = QrErrorCorrectLevel.M;
  bool _smooth = false;
  bool _saving = false;

  final _textCtrl = TextEditingController(text: 'https://flutter.dev');
  final _wifiNameCtrl = TextEditingController();
  final _wifiPassCtrl = TextEditingController();
  String _wifiAuth = 'WPA';

  @override
  void dispose() {
    _textCtrl.dispose();
    _wifiNameCtrl.dispose();
    _wifiPassCtrl.dispose();
    super.dispose();
  }

  String get _payload {
    return switch (_type) {
      'Wi-Fi' =>
        'WIFI:T:$_wifiAuth;S:${_qrWifiEscape(_wifiNameCtrl.text.trim())};P:${_qrWifiEscape(_wifiPassCtrl.text)};;',
      'Email' =>
        _textCtrl.text.trim().startsWith('mailto:')
            ? _textCtrl.text.trim()
            : 'mailto:${_textCtrl.text.trim()}',
      'Phone' =>
        _textCtrl.text.trim().startsWith('tel:')
            ? _textCtrl.text.trim()
            : 'tel:${_textCtrl.text.trim()}',
      _ => _textCtrl.text.trim(),
    };
  }

  Future<void> _savePng() async {
    final data = _payload;
    if (data.isEmpty) {
      Haptics.error();
      _toast(context, 'Enter content first');
      return;
    }
    Haptics.confirm();
    setState(() => _saving = true);
    try {
      final painter = QrPainter(
        data: data,
        version: QrVersions.auto,
        errorCorrectionLevel: _ecLevel,
        gapless: true,
        eyeStyle: QrEyeStyle(
          eyeShape: _smooth ? QrEyeShape.circle : QrEyeShape.square,
          color: Colors.black,
        ),
        dataModuleStyle: QrDataModuleStyle(
          dataModuleShape: _smooth
              ? QrDataModuleShape.circle
              : QrDataModuleShape.square,
          color: Colors.black,
        ),
      );
      final byteData = await painter.toImageData(800);
      if (byteData == null) throw StateError('Could not render QR image');
      final dir = await getApplicationDocumentsDirectory();
      final file = File(
        '${dir.path}/All1_QR_${DateTime.now().millisecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(byteData.buffer.asUint8List(), flush: true);
      if (!mounted) return;
      _toast(context, 'Saved QR PNG');
      OpenFilex.open(file.path);
    } catch (e) {
      Haptics.error();
      if (mounted) _toast(context, 'Save failed: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final payload = _payload;

    return Scaffold(
      appBar: AppBar(
        title: const Text('QR Generator'),
        actions: [
          IconButton(
            tooltip: 'Copy payload',
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: payload.isEmpty
                ? null
                : () {
                    Haptics.tap();
                    Clipboard.setData(ClipboardData(text: payload));
                    _toast(context, 'Payload copied');
                  },
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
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
                children: ['Text', 'Wi-Fi', 'Email', 'Phone'].map((t) {
                  return ChoiceChip(
                    label: Text(t),
                    selected: _type == t,
                    onSelected: (_) {
                      Haptics.tick();
                      setState(() => _type = t);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
              // High-contrast white QR preview so any camera reads it in dark mode
              Center(
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: cs.outline, width: 1),
                  ),
                  child: payload.isEmpty
                      ? const SizedBox(
                          width: 210,
                          height: 210,
                          child: Center(
                            child: Text(
                              'Enter content below',
                              style: TextStyle(color: Colors.black54),
                            ),
                          ),
                        )
                      : QrImageView(
                          data: payload,
                          size: 210,
                          version: QrVersions.auto,
                          errorCorrectionLevel: _ecLevel,
                          backgroundColor: Colors.white,
                          eyeStyle: QrEyeStyle(
                            eyeShape: _smooth
                                ? QrEyeShape.circle
                                : QrEyeShape.square,
                            color: Colors.black,
                          ),
                          dataModuleStyle: QrDataModuleStyle(
                            dataModuleShape: _smooth
                                ? QrDataModuleShape.circle
                                : QrDataModuleShape.square,
                            color: Colors.black,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 18),
              if (_type == 'Wi-Fi') ...[
                TextField(
                  controller: _wifiNameCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Network name (SSID)',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _wifiPassCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Password'),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: ['WPA', 'WEP', 'nopass'].map((a) {
                    return ChoiceChip(
                      label: Text(a == 'nopass' ? 'Open' : a),
                      selected: _wifiAuth == a,
                      onSelected: (_) {
                        Haptics.tick();
                        setState(() => _wifiAuth = a);
                      },
                    );
                  }).toList(),
                ),
              ] else ...[
                TextField(
                  controller: _textCtrl,
                  maxLines: _type == 'Text' ? 3 : 1,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: switch (_type) {
                      'Email' => 'Email address',
                      'Phone' => 'Phone number',
                      _ => 'Text or URL',
                    },
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      children:
                          [
                            (QrErrorCorrectLevel.L, 'L'),
                            (QrErrorCorrectLevel.M, 'M'),
                            (QrErrorCorrectLevel.Q, 'Q'),
                            (QrErrorCorrectLevel.H, 'H'),
                          ].map((ec) {
                            return ChoiceChip(
                              label: Text(
                                'EC ${ec.$2}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              visualDensity: VisualDensity.compact,
                              selected: _ecLevel == ec.$1,
                              onSelected: (_) {
                                Haptics.tick();
                                setState(() => _ecLevel = ec.$1);
                              },
                            );
                          }).toList(),
                    ),
                  ),
                  FilterChip(
                    label: const Text('Dots'),
                    selected: _smooth,
                    onSelected: (v) {
                      Haptics.tick();
                      setState(() => _smooth = v);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _saving || payload.isEmpty ? null : _savePng,
                icon: const Icon(Icons.download_rounded),
                label: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _saving ? 'Saving...' : 'Save QR as PNG',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 2. NOTES (SQLITE PERSISTENT)
// ---------------------------------------------------------------------------
class _NotesScreen extends StatefulWidget {
  const _NotesScreen();
  @override
  State<_NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<_NotesScreen> {
  Database? _db;
  List<Map<String, Object?>> _notes = [];
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _initDb();
  }

  Future<void> _initDb() async {
    try {
      final path = p.join(await getDatabasesPath(), 'all1_notes.db');
      _db = await openDatabase(
        path,
        version: 1,
        onCreate: (db, v) async {
          await db.execute('''
            CREATE TABLE notes (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT,
              body TEXT,
              pinned INTEGER DEFAULT 0,
              updated_at TEXT
            )
          ''');
        },
      );
      await _reload();
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _toast(context, 'Notes DB error: $e');
      }
    }
  }

  Future<void> _reload() async {
    final db = _db;
    if (db == null) return;
    final rows = await db.query('notes', orderBy: 'pinned DESC, id DESC');
    if (!mounted) return;
    setState(() {
      _notes = rows;
      _loading = false;
    });
  }

  Future<void> _openEditor([Map<String, Object?>? note]) async {
    Haptics.tap();
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => _NoteEditorScreen(db: _db, existing: note),
      ),
    );
    if (saved == true) await _reload();
  }

  Future<void> _togglePin(Map<String, Object?> note) async {
    Haptics.tick();
    final id = note['id'] as int;
    final pinned = (note['pinned'] as int? ?? 0) == 1 ? 0 : 1;
    await _db?.update(
      'notes',
      {'pinned': pinned},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _reload();
  }

  Future<void> _deleteNote(int id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete note?'),
        content: const Text('This cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    Haptics.clear();
    await _db?.delete('notes', where: 'id = ?', whereArgs: [id]);
    await _reload();
  }

  @override
  void dispose() {
    _db?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final filtered = _query.trim().isEmpty
        ? _notes
        : _notes.where((n) {
            final q = _query.toLowerCase();
            return (n['title']?.toString().toLowerCase().contains(q) ??
                    false) ||
                (n['body']?.toString().toLowerCase().contains(q) ?? false);
          }).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Notes')),
      floatingActionButton: FloatingActionButton(
        backgroundColor: cs.onSurface,
        foregroundColor: cs.surfaceContainerLowest,
        onPressed: _db == null ? null : () => _openEditor(),
        child: const Icon(Icons.add_rounded),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search notes...',
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? Center(
                      child: CircularProgressIndicator(color: cs.onSurface),
                    )
                  : filtered.isEmpty
                  ? Center(
                      child: Text(
                        _notes.isEmpty
                            ? 'Tap + to create your first note.'
                            : 'No matching notes.',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 88),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final n = filtered[i];
                        final pinned = (n['pinned'] as int? ?? 0) == 1;
                        final title = (n['title']?.toString() ?? '').trim();
                        final body = (n['body']?.toString() ?? '').trim();
                        return Card(
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            title: Row(
                              children: [
                                if (pinned)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Icon(
                                      Icons.push_pin_rounded,
                                      size: 14,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                Expanded(
                                  child: Text(
                                    title.isEmpty ? 'Untitled' : title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (body.isNotEmpty)
                                  Text(
                                    body,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                const SizedBox(height: 4),
                                Text(
                                  n['updated_at']?.toString() ?? '',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: cs.onSurfaceVariant.withValues(
                                      alpha: 0.75,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  icon: Icon(
                                    pinned
                                        ? Icons.push_pin_rounded
                                        : Icons.push_pin_outlined,
                                    size: 18,
                                  ),
                                  onPressed: () => _togglePin(n),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                  ),
                                  onPressed: () => _deleteNote(n['id'] as int),
                                ),
                              ],
                            ),
                            onTap: () => _openEditor(n),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NoteEditorScreen extends StatefulWidget {
  final Database? db;
  final Map<String, Object?>? existing;
  const _NoteEditorScreen({required this.db, this.existing});

  @override
  State<_NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends State<_NoteEditorScreen> {
  late final _titleCtrl = TextEditingController(
    text: widget.existing?['title']?.toString() ?? '',
  );
  late final _bodyCtrl = TextEditingController(
    text: widget.existing?['body']?.toString() ?? '',
  );

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleCtrl.text.trim();
    final body = _bodyCtrl.text.trim();
    if (title.isEmpty && body.isEmpty) {
      Navigator.pop(context, false);
      return;
    }
    Haptics.confirm();
    final now = DateTime.now();
    final ts =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

    if (widget.existing != null) {
      await widget.db?.update(
        'notes',
        {'title': title, 'body': body, 'updated_at': ts},
        where: 'id = ?',
        whereArgs: [widget.existing!['id']],
      );
    } else {
      await widget.db?.insert('notes', {
        'title': title,
        'body': body,
        'pinned': 0,
        'updated_at': ts,
      });
    }
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final words = _bodyCtrl.text.trim().isEmpty
        ? 0
        : _bodyCtrl.text.trim().split(RegExp(r'\s+')).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'New Note' : 'Edit Note'),
        actions: [
          IconButton(
            tooltip: 'Copy note',
            icon: const Icon(Icons.copy_rounded, size: 20),
            onPressed: () {
              Haptics.tap();
              Clipboard.setData(
                ClipboardData(
                  text: '${_titleCtrl.text}\n${_bodyCtrl.text}'.trim(),
                ),
              );
              _toast(context, 'Note copied');
            },
          ),
          TextButton(
            onPressed: _save,
            child: Text(
              'Save',
              style: TextStyle(
                color: cs.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            6,
            16,
            12 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            children: [
              TextField(
                controller: _titleCtrl,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
                decoration: const InputDecoration(
                  hintText: 'Title',
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  fillColor: Colors.transparent,
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: TextField(
                  controller: _bodyCtrl,
                  maxLines: null,
                  expands: true,
                  textAlignVertical: TextAlignVertical.top,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: cs.onSurface,
                  ),
                  decoration: const InputDecoration(
                    hintText: 'Start writing...',
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    fillColor: Colors.transparent,
                  ),
                ),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  '$words words • ${_bodyCtrl.text.length} chars',
                  style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3. UNIT CONVERTER
// ---------------------------------------------------------------------------
class UnitConverterEngine {
  /// Unit factor maps to each category's base unit (Temp handled separately).
  static const Map<String, Map<String, double>> categories = {
    'Length': {
      'mm': 0.001,
      'cm': 0.01,
      'm': 1.0,
      'km': 1000.0,
      'in': 0.0254,
      'ft': 0.3048,
      'yd': 0.9144,
      'mi': 1609.344,
    },
    'Mass': {
      'mg': 0.000001,
      'g': 0.001,
      'kg': 1.0,
      't': 1000.0,
      'oz': 0.028349523125,
      'lb': 0.45359237,
    },
    'Temp': {'°C': 1, '°F': 1, 'K': 1},
    'Area': {
      'mm²': 1e-6,
      'cm²': 1e-4,
      'm²': 1.0,
      'km²': 1e6,
      'ha': 1e4,
      'ac': 4046.8564224,
      'ft²': 0.09290304,
      'mi²': 2589988.110336,
    },
    'Volume': {
      'mL': 0.001,
      'L': 1.0,
      'm³': 1000.0,
      'tsp': 0.00492892159375,
      'tbsp': 0.01478676478125,
      'fl oz': 0.0295735295625,
      'cup': 0.2365882365,
      'gal': 3.785411784,
    },
    'Speed': {
      'm/s': 1.0,
      'km/h': 1 / 3.6,
      'mph': 0.44704,
      'kn': 0.5144444444444445,
      'ft/s': 0.3048,
    },
    'Time': {
      'ms': 0.001,
      's': 1.0,
      'min': 60.0,
      'hr': 3600.0,
      'day': 86400.0,
      'wk': 604800.0,
    },
    'Data': {
      'B': 1.0,
      'KB': 1000.0,
      'MB': 1e6,
      'GB': 1e9,
      'TB': 1e12,
      'KiB': 1024.0,
      'MiB': 1048576.0,
      'GiB': 1073741824.0,
    },
    'Energy': {
      'J': 1.0,
      'kJ': 1000.0,
      'cal': 4.184,
      'kcal': 4184.0,
      'Wh': 3600.0,
      'kWh': 3600000.0,
    },
    'Pressure': {
      'Pa': 1.0,
      'kPa': 1000.0,
      'bar': 100000.0,
      'atm': 101325.0,
      'psi': 6894.757293168,
      'mmHg': 133.322387415,
    },
  };

  static double convert(String category, String from, String to, double value) {
    if (from == to) return value;
    if (category == 'Temp') {
      final c = switch (from) {
        '°F' => (value - 32) * 5 / 9,
        'K' => value - 273.15,
        _ => value,
      };
      return switch (to) {
        '°F' => c * 9 / 5 + 32,
        'K' => c + 273.15,
        _ => c,
      };
    }
    final map = categories[category]!;
    final inBase = value * map[from]!;
    return inBase / map[to]!;
  }

  static String format(double v) {
    if (v.isNaN || v.isInfinite) return '—';
    if (v.abs() < 1e-12) return '0';
    if (v.abs() >= 1e10 || v.abs() < 1e-5) {
      return v.toStringAsExponential(5).replaceAll(RegExp(r'\.?0+e'), 'e');
    }
    if ((v - v.roundToDouble()).abs() < 1e-10) {
      return v.round().toString();
    }
    return v
        .toStringAsPrecision(8)
        .replaceFirst(RegExp(r'(\.\d*?[1-9])0+$'), r'$1')
        .replaceFirst(RegExp(r'\.0+$'), '');
  }
}

class _UnitConverterScreen extends StatefulWidget {
  const _UnitConverterScreen();
  @override
  State<_UnitConverterScreen> createState() => _UnitConverterScreenState();
}

class _UnitConverterScreenState extends State<_UnitConverterScreen> {
  String _category = 'Length';
  String _from = 'km';
  String _to = 'mi';
  final _valCtrl = TextEditingController(text: '1');

  @override
  void dispose() {
    _valCtrl.dispose();
    super.dispose();
  }

  void _selectCategory(String cat) {
    Haptics.tick();
    final units = UnitConverterEngine.categories[cat]!.keys.toList();
    setState(() {
      _category = cat;
      _from = units.first;
      _to = units.length > 1 ? units[1] : units.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final units = UnitConverterEngine.categories[_category]!.keys.toList();
    final inputVal = double.tryParse(_valCtrl.text.trim()) ?? 0;
    final converted = UnitConverterEngine.convert(
      _category,
      _from,
      _to,
      inputVal,
    );
    final outText = UnitConverterEngine.format(converted);

    return Scaffold(
      appBar: AppBar(title: const Text('Unit Converter')),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            16,
            6,
            16,
            24 + MediaQuery.of(context).viewInsets.bottom,
          ),
          children: [
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: UnitConverterEngine.categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 6),
                itemBuilder: (_, i) {
                  final cat = UnitConverterEngine.categories.keys.elementAt(i);
                  return ChoiceChip(
                    label: Text(cat),
                    selected: _category == cat,
                    onSelected: (_) => _selectCategory(cat),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _valCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              signed: true,
                              decimal: true,
                            ),
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Value',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        DropdownButton<String>(
                          value: _from,
                          items: units
                              .map(
                                (u) =>
                                    DropdownMenuItem(value: u, child: Text(u)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              Haptics.tick();
                              setState(() => _from = v);
                            }
                          },
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: IconButton.filledTonal(
                        icon: const Icon(Icons.swap_vert_rounded),
                        onPressed: () {
                          Haptics.tap();
                          setState(() {
                            final tmp = _from;
                            _from = _to;
                            _to = tmp;
                          });
                        },
                      ),
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              Haptics.tap();
                              Clipboard.setData(ClipboardData(text: outText));
                              _toast(context, 'Copied $outText $_to');
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'RESULT (TAP TO COPY)',
                                  style: TextStyle(
                                    fontSize: 10,
                                    letterSpacing: 1.0,
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    outText,
                                    style: TextStyle(
                                      fontSize: 34,
                                      fontWeight: FontWeight.w800,
                                      color: cs.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        DropdownButton<String>(
                          value: _to,
                          items: units
                              .map(
                                (u) =>
                                    DropdownMenuItem(value: u, child: Text(u)),
                              )
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              Haptics.tick();
                              setState(() => _to = v);
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            Padding(
              padding: const EdgeInsets.only(left: 4, bottom: 8),
              child: Text(
                'ALL $_category UNITS'.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            Card(
              child: Column(
                children: units.asMap().entries.map((e) {
                  final u = e.value;
                  final v = UnitConverterEngine.format(
                    UnitConverterEngine.convert(_category, _from, u, inputVal),
                  );
                  return Column(
                    children: [
                      if (e.key > 0) const Divider(height: 1),
                      ListTile(
                        dense: true,
                        title: Text(
                          u,
                          style: TextStyle(color: cs.onSurfaceVariant),
                        ),
                        trailing: Text(
                          v,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: cs.onSurface,
                          ),
                        ),
                        onTap: () {
                          Haptics.tap();
                          setState(() => _to = u);
                        },
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 4. INTERNET SPEED TEST
// ---------------------------------------------------------------------------
class _SpeedRunRecord {
  final String time;
  final double pingMs;
  final double downMbps;
  final double upMbps;
  const _SpeedRunRecord({
    required this.time,
    required this.pingMs,
    required this.downMbps,
    required this.upMbps,
  });
}

class _SpeedTestScreen extends StatefulWidget {
  const _SpeedTestScreen();
  @override
  State<_SpeedTestScreen> createState() => _SpeedTestScreenState();
}

class _SpeedTestScreenState extends State<_SpeedTestScreen> {
  static final List<_SpeedRunRecord> _recent = [];

  bool _running = false;
  int _runId = 0;
  String _phase = 'Ready';
  double _gaugeMbps = 0;
  double _pingMs = 0;
  double _jitterMs = 0;
  double _downMbps = 0;
  double _upMbps = 0;
  double _peakMbps = 0;
  String? _error;

  void _cancel() {
    Haptics.clear();
    _runId++;
    setState(() {
      _running = false;
      _phase = 'Cancelled';
    });
  }

  Future<void> _startTest() async {
    Haptics.confirm();
    final myRun = ++_runId;
    bool isStale() => myRun != _runId;
    setState(() {
      _running = true;
      _error = null;
      _phase = 'Testing ping...';
      _gaugeMbps = 0;
      _pingMs = 0;
      _jitterMs = 0;
      _downMbps = 0;
      _upMbps = 0;
      _peakMbps = 0;
    });

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      // 1. Ping & jitter (4 probes)
      final pings = <double>[];
      for (var i = 0; i < 4; i++) {
        if (isStale()) return;
        final sw = Stopwatch()..start();
        final req = await client
            .getUrl(Uri.parse('https://speed.cloudflare.com/__down?bytes=0'))
            .timeout(const Duration(seconds: 6));
        final res = await req.close().timeout(const Duration(seconds: 6));
        await res.drain<void>();
        sw.stop();
        pings.add(sw.elapsedMicroseconds / 1000.0);
      }
      pings.sort();
      final medianPing = pings[pings.length ~/ 2];
      var jitterSum = 0.0;
      for (var i = 1; i < pings.length; i++) {
        jitterSum += (pings[i] - pings[i - 1]).abs();
      }
      if (!mounted || isStale()) return;
      setState(() {
        _pingMs = medianPing;
        _jitterMs = pings.length > 1 ? jitterSum / (pings.length - 1) : 0;
        _phase = 'Testing download...';
      });

      // 2. Download throughput (10 MB stream)
      const downBytesTarget = 10000000;
      final dlSw = Stopwatch()..start();
      var received = 0;
      final dlReq = await client
          .getUrl(
            Uri.parse(
              'https://speed.cloudflare.com/__down?bytes=$downBytesTarget',
            ),
          )
          .timeout(const Duration(seconds: 10));
      final dlRes = await dlReq.close().timeout(const Duration(seconds: 10));
      var lastUiMs = 0;
      await for (final chunk in dlRes) {
        if (isStale()) break;
        received += chunk.length;
        final elapsedMs = dlSw.elapsedMilliseconds;
        if (elapsedMs - lastUiMs > 100 && elapsedMs > 0) {
          lastUiMs = elapsedMs;
          final mbps = (received * 8) / (elapsedMs * 1000.0);
          if (mbps > _peakMbps) _peakMbps = mbps;
          if (mounted) {
            setState(() {
              _gaugeMbps = mbps;
              _downMbps = mbps;
            });
          }
        }
      }
      dlSw.stop();
      if (isStale()) return;
      final finalDown = dlSw.elapsedMilliseconds > 0
          ? (received * 8) / (dlSw.elapsedMilliseconds * 1000.0)
          : 0.0;
      if (finalDown > _peakMbps) _peakMbps = finalDown;
      if (!mounted) return;
      setState(() {
        _downMbps = finalDown;
        _gaugeMbps = finalDown;
        _phase = 'Testing upload...';
      });

      // 3. Upload throughput (2 MB payload)
      final payload = Uint8List(2 * 1024 * 1024);
      final upSw = Stopwatch()..start();
      final upReq = await client
          .postUrl(Uri.parse('https://speed.cloudflare.com/__up'))
          .timeout(const Duration(seconds: 10));
      upReq.headers.contentType = ContentType.binary;
      upReq.contentLength = payload.length;
      upReq.add(payload);
      final upRes = await upReq.close().timeout(const Duration(seconds: 20));
      await upRes.drain<void>();
      upSw.stop();
      if (isStale()) return;
      final finalUp = upSw.elapsedMilliseconds > 0
          ? (payload.length * 8) / (upSw.elapsedMilliseconds * 1000.0)
          : 0.0;

      final now = DateTime.now();
      final time =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      Haptics.confirm();
      if (!mounted) return;
      setState(() {
        _upMbps = finalUp;
        _gaugeMbps = finalUp;
        _phase = 'Complete';
        _running = false;
        _recent.insert(
          0,
          _SpeedRunRecord(
            time: time,
            pingMs: _pingMs,
            downMbps: _downMbps,
            upMbps: _upMbps,
          ),
        );
        if (_recent.length > 10) _recent.removeLast();
      });
    } on SocketException {
      if (isStale()) return;
      Haptics.error();
      if (mounted) {
        setState(() {
          _running = false;
          _phase = 'Offline';
          _error = 'No internet connection detected.';
        });
      }
    } catch (e) {
      if (isStale()) return;
      Haptics.error();
      if (mounted) {
        setState(() {
          _running = false;
          _phase = 'Error';
          _error = e.toString();
        });
      }
    } finally {
      client.close(force: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Speed Test')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 18),
                child: Column(
                  children: [
                    SizedBox(
                      height: 170,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _SpeedGaugePainter(
                          mbps: _gaugeMbps,
                          fg: cs.onSurface,
                          track: cs.outline,
                        ),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 52),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _gaugeMbps.toStringAsFixed(1),
                                  style: TextStyle(
                                    fontSize: 44,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -1.5,
                                    color: cs.onSurface,
                                  ),
                                ),
                                Text(
                                  'Mbps • $_phase',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 18),
                    Row(
                      children: [
                        _stat('PING', '${_pingMs.toStringAsFixed(0)} ms', cs),
                        _stat(
                          'JITTER',
                          '${_jitterMs.toStringAsFixed(1)} ms',
                          cs,
                        ),
                        _stat('DOWN', _downMbps.toStringAsFixed(1), cs),
                        _stat('UP', _upMbps.toStringAsFixed(1), cs),
                      ],
                    ),
                    if (_peakMbps > 0) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Peak download: ${_peakMbps.toStringAsFixed(1)} Mbps',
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
            if (_error != null) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    _error!,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: _running ? _cancel : _startTest,
              icon: Icon(
                _running ? Icons.stop_rounded : Icons.play_arrow_rounded,
              ),
              label: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Text(
                  _running ? 'Stop Test' : 'Start Speed Test',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            if (_recent.isNotEmpty) ...[
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  'RECENT RUNS',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
              ..._recent.map(
                (r) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      dense: true,
                      leading: Text(
                        r.time,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      title: Text(
                        '↓ ${r.downMbps.toStringAsFixed(1)} Mbps   ↑ ${r.upMbps.toStringAsFixed(1)} Mbps',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                      trailing: Text(
                        '${r.pingMs.toStringAsFixed(0)} ms',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value, ColorScheme cs) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedGaugePainter extends CustomPainter {
  final double mbps;
  final Color fg;
  final Color track;

  _SpeedGaugePainter({
    required this.mbps,
    required this.fg,
    required this.track,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.85);
    final radius = math.min(size.width * 0.42, size.height * 0.72);
    final rect = Rect.fromCircle(center: center, radius: radius);
    const start = math.pi;
    const sweep = math.pi;

    // Non-linear scale up to 500 Mbps so low speeds stay clearly visible
    final norm = (math.log(1 + math.max(0.0, mbps)) / math.log(501)).clamp(
      0.0,
      1.0,
    );

    canvas.drawArc(
      rect,
      start,
      sweep,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round,
    );

    if (norm > 0) {
      canvas.drawArc(
        rect,
        start,
        sweep * norm,
        false,
        Paint()
          ..color = fg
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpeedGaugePainter old) =>
      old.mbps != mbps || old.fg != fg || old.track != track;
}
