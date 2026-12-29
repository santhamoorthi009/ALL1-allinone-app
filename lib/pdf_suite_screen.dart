import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'haptics.dart';

/// Supported working PDF tools (non-working placeholders removed).
enum PdfToolKind {
  merge,
  split,
  removePages,
  rotate,
  imagesToPdf,
  watermark,
  pageNumbers,
  protect,
  compress,
  extractText,
}

class _PdfToolSpec {
  final PdfToolKind kind;
  final String title;
  final String subtitle;
  final IconData icon;
  final String group;
  const _PdfToolSpec({
    required this.kind,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.group,
  });
}

String _baseName(String path) => path.split(RegExp(r'[\\/]')).last;

String _stripExt(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 ? name.substring(0, dot) : name;
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
}

Future<File> _saveOutputFile(List<int> bytes, String rawName, String ext) async {
  final dir = await getApplicationDocumentsDirectory();
  var clean = rawName.trim().replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
  if (clean.isEmpty) {
    clean = 'All1_${DateTime.now().millisecondsSinceEpoch}';
  }
  if (!clean.toLowerCase().endsWith('.$ext')) {
    clean = '$clean.$ext';
  }
  final file = File('${dir.path}/$clean');
  await file.writeAsBytes(bytes, flush: true);
  return file;
}

/// Parses 1-based range string like "1-3, 5, 7-9" into sorted 0-based indices.
List<int> _parsePageRanges(String input, int totalPages) {
  final result = <int>{};
  for (final token in input.split(',')) {
    final part = token.trim();
    if (part.isEmpty) continue;
    if (part.contains('-')) {
      final bounds = part.split('-');
      if (bounds.length != 2) continue;
      final start = int.tryParse(bounds[0].trim());
      final end = int.tryParse(bounds[1].trim());
      if (start == null || end == null) continue;
      final lo = (start < end ? start : end).clamp(1, totalPages);
      final hi = (start > end ? start : end).clamp(1, totalPages);
      for (var p = lo; p <= hi; p++) {
        result.add(p - 1);
      }
    } else {
      final p = int.tryParse(part);
      if (p != null && p >= 1 && p <= totalPages) {
        result.add(p - 1);
      }
    }
  }
  final sorted = result.toList()..sort();
  return sorted;
}

void _toast(BuildContext context, String msg) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.clearSnackBars();
  messenger.showSnackBar(
    SnackBar(
      content: Text(msg),
      duration: const Duration(milliseconds: 1600),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
  );
}

void _openToolEditor(
  BuildContext context,
  PdfToolKind kind, {
  File? initialFile,
}) {
  Haptics.tap();
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => switch (kind) {
        PdfToolKind.merge => _MergePdfScreen(initialFile: initialFile),
        PdfToolKind.split => _SplitPdfScreen(initialFile: initialFile),
        PdfToolKind.removePages =>
          _RemovePagesScreen(initialFile: initialFile),
        PdfToolKind.rotate => _RotatePdfScreen(initialFile: initialFile),
        PdfToolKind.imagesToPdf => const _ImagesToPdfScreen(),
        PdfToolKind.watermark => _WatermarkPdfScreen(initialFile: initialFile),
        PdfToolKind.pageNumbers =>
          _PageNumbersPdfScreen(initialFile: initialFile),
        PdfToolKind.protect => _ProtectPdfScreen(initialFile: initialFile),
        PdfToolKind.compress => _CompressPdfScreen(initialFile: initialFile),
        PdfToolKind.extractText =>
          _ExtractTextPdfScreen(initialFile: initialFile),
      },
    ),
  );
}

void _showPdfResultSheet(
  BuildContext context, {
  required List<File> files,
  required String title,
  String? detail,
}) {
  Haptics.confirm();
  final cs = Theme.of(context).colorScheme;
  final primaryFile = files.first;
  final isPdf = primaryFile.path.toLowerCase().endsWith('.pdf');

  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            if (detail != null) ...[
              const SizedBox(height: 4),
              Text(
                detail,
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 160),
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: files.length,
                separatorBuilder: (_, _) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final f = files[i];
                  return Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainer,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: cs.outline, width: 0.8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isPdf
                              ? Icons.picture_as_pdf_outlined
                              : Icons.description_outlined,
                          size: 18,
                          color: cs.onSurface,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _baseName(f.path),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: cs.onSurface,
                                ),
                              ),
                              Text(
                                _formatBytes(f.lengthSync()),
                                style: TextStyle(
                                  fontSize: 11,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.open_in_new_rounded, size: 18),
                          onPressed: () => OpenFilex.open(f.path),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: Text(
                  files.length == 1 ? 'Open File' : 'Open First File',
                ),
                onPressed: () {
                  Navigator.pop(context);
                  OpenFilex.open(primaryFile.path);
                },
              ),
            ),
            if (isPdf && files.length == 1) ...[
              const SizedBox(height: 14),
              Text(
                'CONTINUE EDITING IN',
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
                children: [
                  ('Rotate', PdfToolKind.rotate),
                  ('Watermark', PdfToolKind.watermark),
                  ('Numbers', PdfToolKind.pageNumbers),
                  ('Split', PdfToolKind.split),
                  ('Remove', PdfToolKind.removePages),
                  ('Compress', PdfToolKind.compress),
                  ('Protect', PdfToolKind.protect),
                  ('Text', PdfToolKind.extractText),
                ].map((item) {
                  return ActionChip(
                    label: Text(item.$1),
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      Navigator.pop(context);
                      _openToolEditor(
                        context,
                        item.$2,
                        initialFile: primaryFile,
                      );
                    },
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

class PdfSuiteScreen extends StatelessWidget {
  const PdfSuiteScreen({super.key});

  static const List<_PdfToolSpec> _tools = [
    _PdfToolSpec(
      kind: PdfToolKind.merge,
      title: 'Merge PDF',
      subtitle: 'Combine & reorder multiple PDFs',
      icon: Icons.call_merge_rounded,
      group: 'Organize',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.split,
      title: 'Split / Extract',
      subtitle: 'Ranges, presets, or single pages',
      icon: Icons.call_split_rounded,
      group: 'Organize',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.removePages,
      title: 'Remove Pages',
      subtitle: 'Tap pages or enter ranges to delete',
      icon: Icons.delete_sweep_outlined,
      group: 'Organize',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.imagesToPdf,
      title: 'Images to PDF',
      subtitle: 'Reorder photos, page size & margins',
      icon: Icons.photo_library_outlined,
      group: 'Create',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.rotate,
      title: 'Rotate PDF',
      subtitle: '90° / 180° / 270° all or selected',
      icon: Icons.rotate_right_rounded,
      group: 'Edit',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.watermark,
      title: 'Add Watermark',
      subtitle: 'Custom text, opacity, angle & shade',
      icon: Icons.branding_watermark_outlined,
      group: 'Edit',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.pageNumbers,
      title: 'Page Numbers',
      subtitle: 'Position, format, start & size',
      icon: Icons.format_list_numbered_rounded,
      group: 'Edit',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.compress,
      title: 'Compress PDF',
      subtitle: 'Optimize size with savings report',
      icon: Icons.compress_rounded,
      group: 'Optimize & Text',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.extractText,
      title: 'Extract Text',
      subtitle: 'View, copy, or export as .txt',
      icon: Icons.text_snippet_outlined,
      group: 'Optimize & Text',
    ),
    _PdfToolSpec(
      kind: PdfToolKind.protect,
      title: 'Protect PDF',
      subtitle: 'Password lock with AES encryption',
      icon: Icons.lock_outline_rounded,
      group: 'Security',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final groups = <String, List<_PdfToolSpec>>{};
    for (final t in _tools) {
      groups.putIfAbsent(t.group, () => []).add(t);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('PDF Suite')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text(
              '10 working offline editors',
              style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            ...groups.entries.map((entry) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 4, bottom: 8),
                      child: Text(
                        entry.key.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                    ...entry.value.map(
                      (tool) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Card(
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 4,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            leading: Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: cs.onSurface.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                tool.icon,
                                size: 20,
                                color: cs.onSurface,
                              ),
                            ),
                            title: Text(
                              tool.title,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: cs.onSurface,
                              ),
                            ),
                            subtitle: Text(
                              tool.subtitle,
                              style: TextStyle(
                                fontSize: 12,
                                color: cs.onSurfaceVariant,
                              ),
                            ),
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: cs.onSurfaceVariant,
                            ),
                            onTap: () => _openToolEditor(context, tool.kind),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

/// Reusable picked file metadata wrapper.
class _PdfInfo {
  final File file;
  final int pages;
  final int bytes;
  const _PdfInfo({
    required this.file,
    required this.pages,
    required this.bytes,
  });

  static Future<_PdfInfo> load(File file) async {
    final data = await file.readAsBytes();
    final doc = PdfDocument(inputBytes: data);
    final count = doc.pages.count;
    doc.dispose();
    return _PdfInfo(file: file, pages: count, bytes: data.length);
  }
}

/// Reusable shell for every PDF tool editor screen.
class _EditorScaffold extends StatelessWidget {
  final String title;
  final bool busy;
  final String actionLabel;
  final VoidCallback? onAction;
  final List<Widget> children;

  const _EditorScaffold({
    required this.title,
    required this.busy,
    required this.actionLabel,
    required this.onAction,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      20 + MediaQuery.of(context).viewInsets.bottom,
                    ),
                    children: children,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerLowest,
                    border: Border(top: BorderSide(color: cs.outline)),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: busy ? null : onAction,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          busy ? 'Processing...' : actionLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (busy)
              Container(
                color: cs.surfaceContainerLowest.withValues(alpha: 0.65),
                child: const Center(child: CircularProgressIndicator()),
              ),
          ],
        ),
      ),
    );
  }
}

class _SelectedPdfCard extends StatelessWidget {
  final _PdfInfo? info;
  final VoidCallback onPick;
  const _SelectedPdfCard({
    required this.info,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onPick,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: cs.onSurface.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  info == null
                      ? Icons.upload_file_outlined
                      : Icons.picture_as_pdf_outlined,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: info == null
                    ? Text(
                        'Choose a PDF file',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _baseName(info!.file.path),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${info!.pages} page${info!.pages == 1 ? '' : 's'} • ${_formatBytes(info!.bytes)}',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
              ),
              TextButton(
                onPressed: onPick,
                child: Text(info == null ? 'Pick' : 'Change'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;
  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8, left: 2),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

// 1. MERGE PDF
class _MergePdfScreen extends StatefulWidget {
  final File? initialFile;
  const _MergePdfScreen({this.initialFile});

  @override
  State<_MergePdfScreen> createState() => _MergePdfScreenState();
}

class _MergePdfScreenState extends State<_MergePdfScreen> {
  final List<_PdfInfo> _items = [];
  final _nameCtrl = TextEditingController(text: 'All1_Merged');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) {
      _addFiles([widget.initialFile!]);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: true,
    );
    if (res == null) return;
    final files = res.files
        .where((f) => f.path != null)
        .map((f) => File(f.path!))
        .toList();
    await _addFiles(files);
  }

  Future<void> _addFiles(List<File> files) async {
    setState(() => _busy = true);
    try {
      for (final f in files) {
        final info = await _PdfInfo.load(f);
        _items.add(info);
      }
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _items.length) return;
    setState(() {
      final item = _items.removeAt(index);
      _items.insert(target, item);
    });
  }

  Future<void> _merge() async {
    if (_items.length < 2) {
      _toast(context, 'Add at least 2 PDF files');
      return;
    }
    setState(() => _busy = true);
    try {
      final outDoc = PdfDocument();
      outDoc.pageSettings.margins.all = 0;
      var totalPages = 0;
      for (final info in _items) {
        final inDoc = PdfDocument(inputBytes: await info.file.readAsBytes());
        for (var i = 0; i < inDoc.pages.count; i++) {
          final src = inDoc.pages[i];
          final template = src.createTemplate();
          final page = outDoc.pages.add();
          final dstSize = page.getClientSize();
          page.graphics.drawPdfTemplate(
            template,
            Offset.zero,
            dstSize,
          );
          totalPages++;
        }
        inDoc.dispose();
      }
      final saved = await _saveOutputFile(
        await outDoc.save(),
        _nameCtrl.text,
        'pdf',
      );
      outDoc.dispose();
      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'PDFs Merged',
          detail: '${_items.length} files • $totalPages pages',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Merge failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final totalPages = _items.fold<int>(0, (s, i) => s + i.pages);
    return _EditorScaffold(
      title: 'Merge PDF',
      busy: _busy,
      actionLabel: 'Merge ${_items.length} PDFs',
      onAction: _items.length >= 2 ? _merge : null,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add PDF Files'),
          onPressed: _pick,
        ),
        const _SectionLabel('Order (Top to Bottom)'),
        if (_items.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Add 2 or more PDF files to merge them in order.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ),
          )
        else ...[
          Text(
            '$totalPages total pages across ${_items.length} files',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 8),
          ..._items.asMap().entries.map((e) {
            final i = e.key;
            final item = e.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  dense: true,
                  leading: Text(
                    '${i + 1}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                  title: Text(
                    _baseName(item.file.path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${item.pages} pg • ${_formatBytes(item.bytes)}',
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                        onPressed: i > 0 ? () => _move(i, -1) : null,
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 18,
                        ),
                        onPressed:
                            i < _items.length - 1 ? () => _move(i, 1) : null,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => setState(() => _items.removeAt(i)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 2. SPLIT / EXTRACT PAGES
class _SplitPdfScreen extends StatefulWidget {
  final File? initialFile;
  const _SplitPdfScreen({this.initialFile});

  @override
  State<_SplitPdfScreen> createState() => _SplitPdfScreenState();
}

class _SplitPdfScreenState extends State<_SplitPdfScreen> {
  _PdfInfo? _info;
  String _mode = 'range'; // range, individual
  final _rangeCtrl = TextEditingController(text: '1');
  final _nameCtrl = TextEditingController(text: 'All1_Extracted');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _rangeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _rangeCtrl.text = '1';
        _nameCtrl.text = '${_stripExt(_baseName(f.path))}_split';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _execute() async {
    final info = _info;
    if (info == null) return;
    setState(() => _busy = true);
    try {
      final inDoc = PdfDocument(inputBytes: await info.file.readAsBytes());
      final outputs = <File>[];

      if (_mode == 'individual') {
        for (var i = 0; i < inDoc.pages.count; i++) {
          final outDoc = PdfDocument();
          outDoc.pageSettings.margins.all = 0;
          final page = outDoc.pages.add();
          page.graphics.drawPdfTemplate(
            inDoc.pages[i].createTemplate(),
            Offset.zero,
            page.getClientSize(),
          );
          final saved = await _saveOutputFile(
            await outDoc.save(),
            '${_nameCtrl.text.trim()}_p${i + 1}',
            'pdf',
          );
          outDoc.dispose();
          outputs.add(saved);
        }
      } else {
        final indices = _parsePageRanges(_rangeCtrl.text, inDoc.pages.count);
        if (indices.isEmpty) {
          inDoc.dispose();
          if (mounted) _toast(context, 'Enter valid page numbers/ranges');
          return;
        }
        final outDoc = PdfDocument();
        outDoc.pageSettings.margins.all = 0;
        for (final idx in indices) {
          final page = outDoc.pages.add();
          page.graphics.drawPdfTemplate(
            inDoc.pages[idx].createTemplate(),
            Offset.zero,
            page.getClientSize(),
          );
        }
        final saved = await _saveOutputFile(
          await outDoc.save(),
          _nameCtrl.text,
          'pdf',
        );
        outDoc.dispose();
        outputs.add(saved);
      }
      inDoc.dispose();

      if (mounted) {
        _showPdfResultSheet(
          context,
          files: outputs,
          title: 'Split Complete',
          detail: '${outputs.length} output file${outputs.length == 1 ? '' : 's'} created',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Split failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _info?.pages ?? 0;
    return _EditorScaffold(
      title: 'Split / Extract Pages',
      busy: _busy,
      actionLabel: _mode == 'individual' ? 'Split All Pages' : 'Extract Pages',
      onAction: _info != null ? _execute : null,
      children: [
        _SelectedPdfCard(info: _info, onPick: _pick),
        const _SectionLabel('Mode'),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Page range'),
              selected: _mode == 'range',
              onSelected: (_) => setState(() => _mode = 'range'),
            ),
            ChoiceChip(
              label: const Text('One file per page'),
              selected: _mode == 'individual',
              onSelected: (_) => setState(() => _mode = 'individual'),
            ),
          ],
        ),
        if (_mode == 'range') ...[
          const _SectionLabel('Pages to Extract'),
          TextField(
            controller: _rangeCtrl,
            decoration: InputDecoration(
              hintText: total > 0 ? 'e.g. 1-$total or 1, 3, 5' : 'e.g. 1-3, 5',
            ),
          ),
          if (total > 0) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  label: const Text('First'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _rangeCtrl.text = '1'),
                ),
                ActionChip(
                  label: const Text('Last'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() => _rangeCtrl.text = '$total'),
                ),
                ActionChip(
                  label: const Text('Odd'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(
                    () => _rangeCtrl.text = [
                      for (var p = 1; p <= total; p += 2) '$p',
                    ].join(', '),
                  ),
                ),
                ActionChip(
                  label: const Text('Even'),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(
                    () => _rangeCtrl.text = [
                      for (var p = 2; p <= total; p += 2) '$p',
                    ].join(', '),
                  ),
                ),
              ],
            ),
          ],
        ],
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: InputDecoration(
            suffixText: _mode == 'individual' ? '_pN.pdf' : '.pdf',
          ),
        ),
      ],
    );
  }
}

// 3. REMOVE PAGES
class _RemovePagesScreen extends StatefulWidget {
  final File? initialFile;
  const _RemovePagesScreen({this.initialFile});

  @override
  State<_RemovePagesScreen> createState() => _RemovePagesScreenState();
}

class _RemovePagesScreenState extends State<_RemovePagesScreen> {
  _PdfInfo? _info;
  final Set<int> _toRemove = {}; // 0-based
  final _nameCtrl = TextEditingController(text: 'All1_Cleaned');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _toRemove.clear();
        _nameCtrl.text = '${_stripExt(_baseName(f.path))}_cleaned';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _execute() async {
    final info = _info;
    if (info == null) return;
    if (_toRemove.isEmpty) {
      _toast(context, 'Select at least 1 page to remove');
      return;
    }
    if (_toRemove.length >= info.pages) {
      _toast(context, 'Cannot remove every page');
      return;
    }
    setState(() => _busy = true);
    try {
      final doc = PdfDocument(inputBytes: await info.file.readAsBytes());
      final descending = _toRemove.toList()..sort((a, b) => b.compareTo(a));
      for (final idx in descending) {
        doc.pages.removeAt(idx);
      }
      final kept = doc.pages.count;
      final saved = await _saveOutputFile(
        await doc.save(),
        _nameCtrl.text,
        'pdf',
      );
      doc.dispose();
      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'Pages Removed',
          detail: 'Removed ${descending.length} • $kept pages remaining',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final info = _info;
    return _EditorScaffold(
      title: 'Remove Pages',
      busy: _busy,
      actionLabel: _toRemove.isEmpty
          ? 'Remove Selected Pages'
          : 'Remove ${_toRemove.length} Page${_toRemove.length == 1 ? '' : 's'}',
      onAction: info != null && _toRemove.isNotEmpty ? _execute : null,
      children: [
        _SelectedPdfCard(info: info, onPick: _pick),
        if (info != null) ...[
          const _SectionLabel('Tap pages to mark for removal'),
          Text(
            'Keeping ${info.pages - _toRemove.length} of ${info.pages} pages',
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: List.generate(info.pages, (i) {
              final selected = _toRemove.contains(i);
              return FilterChip(
                label: Text('Page ${i + 1}'),
                selected: selected,
                onSelected: (v) => setState(() {
                  if (v) {
                    _toRemove.add(i);
                  } else {
                    _toRemove.remove(i);
                  }
                }),
              );
            }),
          ),
        ],
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 4. ROTATE PDF
class _RotatePdfScreen extends StatefulWidget {
  final File? initialFile;
  const _RotatePdfScreen({this.initialFile});

  @override
  State<_RotatePdfScreen> createState() => _RotatePdfScreenState();
}

class _RotatePdfScreenState extends State<_RotatePdfScreen> {
  _PdfInfo? _info;
  int _angle = 90; // 90, 180, 270
  bool _allPages = true;
  final _rangeCtrl = TextEditingController(text: '1');
  final _nameCtrl = TextEditingController(text: 'All1_Rotated');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _rangeCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _nameCtrl.text = '${_stripExt(_baseName(f.path))}_rotated';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  PdfPageRotateAngle _nextAngle(PdfPageRotateAngle current, int delta) {
    final deg = switch (current) {
      PdfPageRotateAngle.rotateAngle0 => 0,
      PdfPageRotateAngle.rotateAngle90 => 90,
      PdfPageRotateAngle.rotateAngle180 => 180,
      PdfPageRotateAngle.rotateAngle270 => 270,
    };
    return switch ((deg + delta) % 360) {
      90 => PdfPageRotateAngle.rotateAngle90,
      180 => PdfPageRotateAngle.rotateAngle180,
      270 => PdfPageRotateAngle.rotateAngle270,
      _ => PdfPageRotateAngle.rotateAngle0,
    };
  }

  Future<void> _execute() async {
    final info = _info;
    if (info == null) return;
    setState(() => _busy = true);
    try {
      final doc = PdfDocument(inputBytes: await info.file.readAsBytes());
      final targets = _allPages
          ? List.generate(doc.pages.count, (i) => i)
          : _parsePageRanges(_rangeCtrl.text, doc.pages.count);
      if (targets.isEmpty) {
        doc.dispose();
        if (mounted) _toast(context, 'No valid pages selected');
        return;
      }
      for (final idx in targets) {
        doc.pages[idx].rotation = _nextAngle(doc.pages[idx].rotation, _angle);
      }
      final saved = await _saveOutputFile(
        await doc.save(),
        _nameCtrl.text,
        'pdf',
      );
      doc.dispose();
      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'PDF Rotated',
          detail: '+$_angle° on ${targets.length} page${targets.length == 1 ? '' : 's'}',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Rotate failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _EditorScaffold(
      title: 'Rotate PDF',
      busy: _busy,
      actionLabel: 'Rotate +$_angle°',
      onAction: _info != null ? _execute : null,
      children: [
        _SelectedPdfCard(info: _info, onPick: _pick),
        const _SectionLabel('Rotation Angle'),
        Wrap(
          spacing: 8,
          children: [
            (90, '90° CW'),
            (180, '180°'),
            (270, '90° CCW'),
          ].map((a) {
            return ChoiceChip(
              label: Text(a.$2),
              selected: _angle == a.$1,
              onSelected: (_) => setState(() => _angle = a.$1),
            );
          }).toList(),
        ),
        const _SectionLabel('Apply To'),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All pages'),
              selected: _allPages,
              onSelected: (_) => setState(() => _allPages = true),
            ),
            ChoiceChip(
              label: const Text('Selected range'),
              selected: !_allPages,
              onSelected: (_) => setState(() => _allPages = false),
            ),
          ],
        ),
        if (!_allPages) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _rangeCtrl,
            decoration: const InputDecoration(
              labelText: 'Pages (e.g. 1-3, 5)',
            ),
          ),
        ],
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 5. IMAGES TO PDF
class _ImagesToPdfScreen extends StatefulWidget {
  const _ImagesToPdfScreen();

  @override
  State<_ImagesToPdfScreen> createState() => _ImagesToPdfScreenState();
}

class _ImagesToPdfScreenState extends State<_ImagesToPdfScreen> {
  final List<File> _images = [];
  String _pageSize = 'A4'; // A4, Letter, Fit
  bool _landscape = false;
  double _margin = 16;
  final _nameCtrl = TextEditingController(text: 'All1_Images');
  bool _busy = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.image,
      allowMultiple: true,
    );
    if (res == null) return;
    setState(() {
      _images.addAll(
        res.files.where((f) => f.path != null).map((f) => File(f.path!)),
      );
    });
  }

  void _move(int index, int delta) {
    final target = index + delta;
    if (target < 0 || target >= _images.length) return;
    setState(() {
      final item = _images.removeAt(index);
      _images.insert(target, item);
    });
  }

  Future<void> _execute() async {
    if (_images.isEmpty) return;
    setState(() => _busy = true);
    try {
      final doc = PdfDocument();
      doc.pageSettings.margins.all = _pageSize == 'Fit' ? 0 : _margin;
      doc.pageSettings.orientation = _landscape
          ? PdfPageOrientation.landscape
          : PdfPageOrientation.portrait;
      if (_pageSize == 'A4') {
        doc.pageSettings.size = PdfPageSize.a4;
      } else if (_pageSize == 'Letter') {
        doc.pageSettings.size = PdfPageSize.letter;
      }

      for (final f in _images) {
        final bitmap = PdfBitmap(await f.readAsBytes());
        if (_pageSize == 'Fit') {
          doc.pageSettings.size = Size(
            bitmap.width.toDouble(),
            bitmap.height.toDouble(),
          );
          final page = doc.pages.add();
          page.graphics.drawImage(
            bitmap,
            Rect.fromLTWH(
              0,
              0,
              page.getClientSize().width,
              page.getClientSize().height,
            ),
          );
        } else {
          final page = doc.pages.add();
          final area = page.getClientSize();
          final scaleX = area.width / bitmap.width;
          final scaleY = area.height / bitmap.height;
          final scale = scaleX < scaleY ? scaleX : scaleY;
          final w = bitmap.width * scale;
          final h = bitmap.height * scale;
          final dx = (area.width - w) / 2;
          final dy = (area.height - h) / 2;
          page.graphics.drawImage(bitmap, Rect.fromLTWH(dx, dy, w, h));
        }
      }

      final saved = await _saveOutputFile(
        await doc.save(),
        _nameCtrl.text,
        'pdf',
      );
      doc.dispose();
      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'PDF Created',
          detail: '${_images.length} image${_images.length == 1 ? '' : 's'} • $_pageSize',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Conversion failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _EditorScaffold(
      title: 'Images to PDF',
      busy: _busy,
      actionLabel: 'Create PDF (${_images.length})',
      onAction: _images.isNotEmpty ? _execute : null,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: const Text('Add Images'),
          onPressed: _pick,
        ),
        const _SectionLabel('Images (Order)'),
        if (_images.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Add JPG, PNG, or WebP images to combine into a PDF.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ),
          )
        else
          ..._images.asMap().entries.map((e) {
            final i = e.key;
            final f = e.value;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  dense: true,
                  leading: Text(
                    '${i + 1}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  title: Text(
                    _baseName(f.path),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                        onPressed: i > 0 ? () => _move(i, -1) : null,
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 18,
                        ),
                        onPressed:
                            i < _images.length - 1 ? () => _move(i, 1) : null,
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => setState(() => _images.removeAt(i)),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        const _SectionLabel('Page Size'),
        Wrap(
          spacing: 8,
          children: ['A4', 'Letter', 'Fit'].map((s) {
            return ChoiceChip(
              label: Text(s == 'Fit' ? 'Fit to Image' : s),
              selected: _pageSize == s,
              onSelected: (_) => setState(() => _pageSize = s),
            );
          }).toList(),
        ),
        if (_pageSize != 'Fit') ...[
          const _SectionLabel('Orientation'),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Portrait'),
                selected: !_landscape,
                onSelected: (_) => setState(() => _landscape = false),
              ),
              ChoiceChip(
                label: const Text('Landscape'),
                selected: _landscape,
                onSelected: (_) => setState(() => _landscape = true),
              ),
            ],
          ),
          const _SectionLabel('Margins'),
          Wrap(
            spacing: 8,
            children: [(0.0, 'None'), (16.0, 'Small'), (36.0, 'Medium')].map((m) {
              return ChoiceChip(
                label: Text(m.$2),
                selected: _margin == m.$1,
                onSelected: (_) => setState(() => _margin = m.$1),
              );
            }).toList(),
          ),
        ],
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 6. ADD WATERMARK
class _WatermarkPdfScreen extends StatefulWidget {
  final File? initialFile;
  const _WatermarkPdfScreen({this.initialFile});

  @override
  State<_WatermarkPdfScreen> createState() => _WatermarkPdfScreenState();
}

class _WatermarkPdfScreenState extends State<_WatermarkPdfScreen> {
  _PdfInfo? _info;
  final _textCtrl = TextEditingController(text: 'CONFIDENTIAL');
  final _nameCtrl = TextEditingController(text: 'All1_Watermarked');
  double _fontSize = 42;
  double _opacity = 0.25;
  double _angle = -45;
  int _shade = 40; // 0 = black, 128 = gray, 200 = light gray
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _nameCtrl.text = '${_stripExt(_baseName(f.path))}_watermarked';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _execute() async {
    final info = _info;
    final text = _textCtrl.text.trim();
    if (info == null || text.isEmpty) {
      _toast(context, 'Pick a PDF and enter watermark text');
      return;
    }
    setState(() => _busy = true);
    try {
      final doc = PdfDocument(inputBytes: await info.file.readAsBytes());
      final font = PdfStandardFont(
        PdfFontFamily.helvetica,
        _fontSize,
        style: PdfFontStyle.bold,
      );
      final brush = PdfSolidBrush(PdfColor(_shade, _shade, _shade));
      final measured = font.measureString(text);

      for (var i = 0; i < doc.pages.count; i++) {
        final page = doc.pages[i];
        final size = page.getClientSize();
        final g = page.graphics;
        g.save();
        g.setTransparency(_opacity);
        g.translateTransform(size.width / 2, size.height / 2);
        g.rotateTransform(_angle);
        g.drawString(
          text,
          font,
          brush: brush,
          bounds: Rect.fromLTWH(
            -measured.width / 2,
            -measured.height / 2,
            measured.width,
            measured.height,
          ),
        );
        g.restore();
      }
      final saved = await _saveOutputFile(
        await doc.save(),
        _nameCtrl.text,
        'pdf',
      );
      doc.dispose();
      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'Watermark Applied',
          detail: '"$text" on ${info.pages} pages',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Watermark failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _EditorScaffold(
      title: 'Add Watermark',
      busy: _busy,
      actionLabel: 'Apply Watermark',
      onAction: _info != null ? _execute : null,
      children: [
        _SelectedPdfCard(info: _info, onPick: _pick),
        const _SectionLabel('Watermark Text'),
        TextField(
          controller: _textCtrl,
          decoration: const InputDecoration(hintText: 'e.g. CONFIDENTIAL'),
        ),
        const _SectionLabel('Angle'),
        Wrap(
          spacing: 8,
          children: [(-45.0, '-45°'), (0.0, '0°'), (45.0, '45°')].map((a) {
            return ChoiceChip(
              label: Text(a.$2),
              selected: _angle == a.$1,
              onSelected: (_) => setState(() => _angle = a.$1),
            );
          }).toList(),
        ),
        const _SectionLabel('Shade'),
        Wrap(
          spacing: 8,
          children: [(0, 'Black'), (90, 'Dark Gray'), (170, 'Light Gray')]
              .map((s) {
            return ChoiceChip(
              label: Text(s.$2),
              selected: _shade == s.$1,
              onSelected: (_) => setState(() => _shade = s.$1),
            );
          }).toList(),
        ),
        _SectionLabel('Font Size: ${_fontSize.round()} pt'),
        Slider(
          value: _fontSize,
          min: 14,
          max: 84,
          divisions: 14,
          onChanged: (v) => setState(() => _fontSize = v),
        ),
        _SectionLabel('Opacity: ${(_opacity * 100).round()}%'),
        Slider(
          value: _opacity,
          min: 0.08,
          max: 0.9,
          divisions: 16,
          onChanged: (v) => setState(() => _opacity = v),
        ),
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 7. ADD PAGE NUMBERS
class _PageNumbersPdfScreen extends StatefulWidget {
  final File? initialFile;
  const _PageNumbersPdfScreen({this.initialFile});

  @override
  State<_PageNumbersPdfScreen> createState() => _PageNumbersPdfScreenState();
}

class _PageNumbersPdfScreenState extends State<_PageNumbersPdfScreen> {
  _PdfInfo? _info;
  String _position = 'Bottom Center';
  String _format = '1 / N'; // '1', '1 / N', 'Page 1 of N'
  double _fontSize = 11;
  final _startCtrl = TextEditingController(text: '1');
  final _nameCtrl = TextEditingController(text: 'All1_Numbered');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _startCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _nameCtrl.text = '${_stripExt(_baseName(f.path))}_numbered';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _execute() async {
    final info = _info;
    if (info == null) return;
    setState(() => _busy = true);
    try {
      final doc = PdfDocument(inputBytes: await info.file.readAsBytes());
      final font = PdfStandardFont(PdfFontFamily.helvetica, _fontSize);
      final brush = PdfSolidBrush(PdfColor(40, 40, 40));
      final start = int.tryParse(_startCtrl.text.trim()) ?? 1;
      final total = doc.pages.count + start - 1;

      for (var i = 0; i < doc.pages.count; i++) {
        final num = start + i;
        final label = switch (_format) {
          '1' => '$num',
          'Page 1 of N' => 'Page $num of $total',
          _ => '$num / $total',
        };
        final page = doc.pages[i];
        final size = page.getClientSize();
        final isTop = _position.startsWith('Top');
        final align = _position.endsWith('Left')
            ? PdfTextAlignment.left
            : _position.endsWith('Right')
            ? PdfTextAlignment.right
            : PdfTextAlignment.center;

        final y = isTop ? 12.0 : size.height - _fontSize - 14.0;
        page.graphics.drawString(
          label,
          font,
          brush: brush,
          bounds: Rect.fromLTWH(20, y, size.width - 40, _fontSize + 8),
          format: PdfStringFormat(alignment: align),
        );
      }

      final saved = await _saveOutputFile(
        await doc.save(),
        _nameCtrl.text,
        'pdf',
      );
      doc.dispose();
      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'Page Numbers Added',
          detail: '$_position • $_format',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const positions = [
      'Top Left',
      'Top Center',
      'Top Right',
      'Bottom Left',
      'Bottom Center',
      'Bottom Right',
    ];
    return _EditorScaffold(
      title: 'Page Numbers',
      busy: _busy,
      actionLabel: 'Add Page Numbers',
      onAction: _info != null ? _execute : null,
      children: [
        _SelectedPdfCard(info: _info, onPick: _pick),
        const _SectionLabel('Position'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: positions.map((p) {
            return ChoiceChip(
              label: Text(p),
              selected: _position == p,
              onSelected: (_) => setState(() => _position = p),
            );
          }).toList(),
        ),
        const _SectionLabel('Format'),
        Wrap(
          spacing: 8,
          children: ['1', '1 / N', 'Page 1 of N'].map((f) {
            return ChoiceChip(
              label: Text(f),
              selected: _format == f,
              onSelected: (_) => setState(() => _format = f),
            );
          }).toList(),
        ),
        const _SectionLabel('Start Number'),
        TextField(
          controller: _startCtrl,
          keyboardType: TextInputType.number,
        ),
        _SectionLabel('Font Size: ${_fontSize.round()} pt'),
        Slider(
          value: _fontSize,
          min: 8,
          max: 24,
          divisions: 16,
          onChanged: (v) => setState(() => _fontSize = v),
        ),
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 8. PROTECT PDF
class _ProtectPdfScreen extends StatefulWidget {
  final File? initialFile;
  const _ProtectPdfScreen({this.initialFile});

  @override
  State<_ProtectPdfScreen> createState() => _ProtectPdfScreenState();
}

class _ProtectPdfScreenState extends State<_ProtectPdfScreen> {
  _PdfInfo? _info;
  final _userPwCtrl = TextEditingController();
  final _ownerPwCtrl = TextEditingController();
  final _nameCtrl = TextEditingController(text: 'All1_Protected');
  bool _aes256 = true;
  bool _obscure = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _userPwCtrl.dispose();
    _ownerPwCtrl.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _nameCtrl.text = '${_stripExt(_baseName(f.path))}_protected';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _execute() async {
    final info = _info;
    final userPw = _userPwCtrl.text;
    if (info == null || userPw.isEmpty) {
      _toast(context, 'Enter a password to lock the PDF');
      return;
    }
    setState(() => _busy = true);
    try {
      final doc = PdfDocument(inputBytes: await info.file.readAsBytes());
      final sec = doc.security;
      sec.algorithm = _aes256
          ? PdfEncryptionAlgorithm.aesx256Bit
          : PdfEncryptionAlgorithm.aesx128Bit;
      sec.userPassword = userPw;
      sec.ownerPassword =
          _ownerPwCtrl.text.isEmpty ? userPw : _ownerPwCtrl.text;

      final saved = await _saveOutputFile(
        await doc.save(),
        _nameCtrl.text,
        'pdf',
      );
      doc.dispose();
      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'PDF Protected',
          detail: 'Encrypted with ${_aes256 ? 'AES-256' : 'AES-128'}',
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Protect failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _EditorScaffold(
      title: 'Protect PDF',
      busy: _busy,
      actionLabel: 'Encrypt & Save',
      onAction: _info != null ? _execute : null,
      children: [
        _SelectedPdfCard(info: _info, onPick: _pick),
        const _SectionLabel('Passwords'),
        TextField(
          controller: _userPwCtrl,
          obscureText: _obscure,
          decoration: InputDecoration(
            labelText: 'Open password (required)',
            suffixIcon: IconButton(
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _ownerPwCtrl,
          obscureText: _obscure,
          decoration: const InputDecoration(
            labelText: 'Owner password (optional)',
          ),
        ),
        const _SectionLabel('Encryption'),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('AES-256'),
              selected: _aes256,
              onSelected: (_) => setState(() => _aes256 = true),
            ),
            ChoiceChip(
              label: const Text('AES-128'),
              selected: !_aes256,
              onSelected: (_) => setState(() => _aes256 = false),
            ),
          ],
        ),
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 9. COMPRESS PDF
class _CompressPdfScreen extends StatefulWidget {
  final File? initialFile;
  const _CompressPdfScreen({this.initialFile});

  @override
  State<_CompressPdfScreen> createState() => _CompressPdfScreenState();
}

class _CompressPdfScreenState extends State<_CompressPdfScreen> {
  static const _pdfChannel = MethodChannel('all1/pdf_tools');
  _PdfInfo? _info;
  String _level = 'Balanced'; // Light, Balanced, Extreme
  double _jpegQuality = 55;
  final _nameCtrl = TextEditingController(text: 'All1_Compressed');
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _nameCtrl.text = '${_stripExt(_baseName(f.path))}_compressed';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _selectPreset(String preset) {
    setState(() {
      _level = preset;
      _jpegQuality = switch (preset) {
        'Light' => 75,
        'Extreme' => 32,
        _ => 52,
      };
    });
  }

  Future<void> _execute() async {
    final info = _info;
    if (info == null) return;
    setState(() => _busy = true);
    Directory? tmpDir;
    try {
      final origBytes = await info.file.readAsBytes();
      final scale = switch (_level) {
        'Light' => 1.5,
        'Extreme' => 0.85,
        _ => 1.15,
      };

      // Strategy 1: Syncfusion stream compression (preserves selectable text)
      List<int> streamBytes = origBytes;
      try {
        final sDoc = PdfDocument(inputBytes: origBytes);
        sDoc.compressionLevel = PdfCompressionLevel.best;
        streamBytes = await sDoc.save();
        sDoc.dispose();
      } catch (_) {}

      // Strategy 2: Android native PdfRenderer -> JPEG -> Syncfusion DCTDecode PDF
      // Actually shrinks scanned & image-heavy PDFs significantly!
      List<int>? rasterBytes;
      if (Platform.isAndroid) {
        try {
          final cache = await getTemporaryDirectory();
          tmpDir = Directory(
            '${cache.path}/all1_cmp_${DateTime.now().millisecondsSinceEpoch}',
          );
          final pages = await _pdfChannel.invokeListMethod<dynamic>(
            'renderPagesToJpeg',
            {
              'inputPath': info.file.path,
              'outputDir': tmpDir.path,
              'scale': scale,
              'quality': _jpegQuality.round(),
            },
          );
          if (pages != null && pages.isNotEmpty) {
            final outDoc = PdfDocument();
            outDoc.compressionLevel = PdfCompressionLevel.best;
            outDoc.pageSettings.margins.all = 0;
            for (final raw in pages) {
              if (raw is! Map) continue;
              final jpgPath = raw['path'] as String?;
              final w = (raw['width'] as num?)?.toDouble() ?? 595;
              final h = (raw['height'] as num?)?.toDouble() ?? 842;
              if (jpgPath == null) continue;
              final jpgData = await File(jpgPath).readAsBytes();
              final bitmap = PdfBitmap(jpgData);
              outDoc.pageSettings.size = Size(w, h);
              final page = outDoc.pages.add();
              page.graphics.drawImage(
                bitmap,
                Rect.fromLTWH(
                  0,
                  0,
                  page.getClientSize().width,
                  page.getClientSize().height,
                ),
              );
            }
            rasterBytes = await outDoc.save();
            outDoc.dispose();
          }
        } catch (_) {}
      }

      // Pick the genuinely smallest output
      var bestBytes = streamBytes;
      var method = 'Stream';
      if (rasterBytes != null && rasterBytes.length < bestBytes.length) {
        bestBytes = rasterBytes;
        method = 'JPEG q${_jpegQuality.round()}';
      }

      final saved = await _saveOutputFile(bestBytes, _nameCtrl.text, 'pdf');
      final diff = origBytes.length - bestBytes.length;
      final pct = origBytes.isNotEmpty ? (diff / origBytes.length * 100) : 0.0;
      final summary = diff > 0
          ? '${_formatBytes(origBytes.length)} → ${_formatBytes(bestBytes.length)} (${pct.toStringAsFixed(1)}% saved • $method)'
          : '${_formatBytes(origBytes.length)} → ${_formatBytes(bestBytes.length)} (already compact • try Extreme)';

      if (mounted) {
        _showPdfResultSheet(
          context,
          files: [saved],
          title: 'Compression Done',
          detail: summary,
        );
      }
    } catch (e) {
      if (mounted) _toast(context, 'Compress failed: $e');
    } finally {
      try {
        if (tmpDir != null && tmpDir.existsSync()) {
          tmpDir.deleteSync(recursive: true);
        }
      } catch (_) {}
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _EditorScaffold(
      title: 'Compress PDF',
      busy: _busy,
      actionLabel: 'Compress & Save',
      onAction: _info != null ? _execute : null,
      children: [
        _SelectedPdfCard(info: _info, onPick: _pick),
        const _SectionLabel('Compression Preset'),
        Wrap(
          spacing: 8,
          children: [
            ('Light', 'Light (Sharp)'),
            ('Balanced', 'Balanced'),
            ('Extreme', 'Extreme (Smallest)'),
          ].map((l) {
            return ChoiceChip(
              label: Text(l.$2),
              selected: _level == l.$1,
              onSelected: (_) => _selectPreset(l.$1),
            );
          }).toList(),
        ),
        _SectionLabel('Image Quality: ${_jpegQuality.round()}%'),
        Slider(
          value: _jpegQuality,
          min: 20,
          max: 85,
          divisions: 13,
          onChanged: (v) => setState(() => _jpegQuality = v),
        ),
        Text(
          'Compares stream optimization vs native JPEG re-encoding and automatically saves the smaller file.',
          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
        ),
        const _SectionLabel('Output File Name'),
        TextField(
          controller: _nameCtrl,
          decoration: const InputDecoration(suffixText: '.pdf'),
        ),
      ],
    );
  }
}

// 10. EXTRACT TEXT
class _ExtractTextPdfScreen extends StatefulWidget {
  final File? initialFile;
  const _ExtractTextPdfScreen({this.initialFile});

  @override
  State<_ExtractTextPdfScreen> createState() => _ExtractTextPdfScreenState();
}

class _ExtractTextPdfScreenState extends State<_ExtractTextPdfScreen> {
  _PdfInfo? _info;
  final _rangeCtrl = TextEditingController();
  String _extracted = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.initialFile != null) _loadFile(widget.initialFile!);
  }

  @override
  void dispose() {
    _rangeCtrl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
    );
    if (res == null || res.files.single.path == null) return;
    await _loadFile(File(res.files.single.path!));
  }

  Future<void> _loadFile(File f) async {
    setState(() => _busy = true);
    try {
      final info = await _PdfInfo.load(f);
      setState(() {
        _info = info;
        _rangeCtrl.text = '1-${info.pages}';
        _extracted = '';
      });
    } catch (e) {
      if (mounted) _toast(context, 'Failed to read PDF: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _execute() async {
    final info = _info;
    if (info == null) return;
    setState(() => _busy = true);
    try {
      final doc = PdfDocument(inputBytes: await info.file.readAsBytes());
      final indices = _rangeCtrl.text.trim().isEmpty
          ? List.generate(doc.pages.count, (i) => i)
          : _parsePageRanges(_rangeCtrl.text, doc.pages.count);
      if (indices.isEmpty) {
        doc.dispose();
        if (mounted) _toast(context, 'Invalid page range');
        return;
      }
      final extractor = PdfTextExtractor(doc);
      final buf = StringBuffer();
      for (final idx in indices) {
        final t = extractor.extractText(
          startPageIndex: idx,
          endPageIndex: idx,
        );
        if (indices.length > 1) {
          buf.writeln('--- Page ${idx + 1} ---');
        }
        buf.writeln(t.trim());
        buf.writeln();
      }
      doc.dispose();
      setState(() => _extracted = buf.toString().trim());
      if (_extracted.isEmpty && mounted) {
        _toast(context, 'No embedded text found (may be a scanned PDF)');
      }
    } catch (e) {
      if (mounted) _toast(context, 'Extraction failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveTxt() async {
    if (_extracted.isEmpty || _info == null) return;
    final saved = await _saveOutputFile(
      utf8.encode(_extracted),
      '${_stripExt(_baseName(_info!.file.path))}_text',
      'txt',
    );
    if (mounted) {
      _showPdfResultSheet(
        context,
        files: [saved],
        title: 'Text Saved',
        detail: '${_extracted.length} characters exported',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _EditorScaffold(
      title: 'Extract Text',
      busy: _busy,
      actionLabel: 'Extract Text',
      onAction: _info != null ? _execute : null,
      children: [
        _SelectedPdfCard(info: _info, onPick: _pick),
        const _SectionLabel('Pages (blank for all)'),
        TextField(
          controller: _rangeCtrl,
          decoration: const InputDecoration(hintText: 'e.g. 1-3, 5'),
        ),
        if (_extracted.isNotEmpty) ...[
          const _SectionLabel('Extracted Output'),
          Row(
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.copy_rounded, size: 16),
                label: const Text('Copy'),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _extracted));
                  _toast(context, 'Text copied');
                },
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                icon: const Icon(Icons.save_alt_rounded, size: 16),
                label: const Text('Save .txt'),
                onPressed: _saveTxt,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SelectableText(
                _extracted,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.45,
                  fontFamily: 'monospace',
                  color: cs.onSurface,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
