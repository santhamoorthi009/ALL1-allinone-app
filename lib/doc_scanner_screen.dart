import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';

import 'haptics.dart';
import 'pdf_suite_screen.dart';

class _ScannedPage {
  final String originalPath;
  String previewPath;
  String filter; // original, magic, bw, grayscale
  int rotation = 0; // 0, 90, 180, 270
  double contrast = 1.15;
  double brightness = 10;

  _ScannedPage({
    required this.originalPath,
    required this.previewPath,
    this.filter = 'magic',
  });
}

class DocScannerScreen extends StatefulWidget {
  const DocScannerScreen({super.key});
  @override
  State<DocScannerScreen> createState() => _DocScannerScreenState();
}

class _DocScannerScreenState extends State<DocScannerScreen> {
  static const _channel = MethodChannel('all1/pdf_tools');
  final _picker = ImagePicker();
  final _pages = <_ScannedPage>[];
  final _nameCtrl = TextEditingController(text: 'All1_Scan');
  int _selected = 0;
  bool _busy = false;
  String _pageSize = 'A4'; // A4, Letter, Fit

  @override
  void dispose() {
    for (final p in _pages) {
      _deletePreview(p.previewPath, p.originalPath);
    }
    _nameCtrl.dispose();
    super.dispose();
  }

  void _deletePreview(String path, String originalPath) {
    if (path == originalPath) return;
    try {
      final f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }

  void _toast(String msg) {
    final m = ScaffoldMessenger.of(context);
    m.clearSnackBars();
    m.showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(milliseconds: 1600),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      ),
    );
  }

  Future<void> _captureCamera() async {
    Haptics.tap();
    try {
      final shot = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 92,
      );
      if (shot == null) return;
      Haptics.confirm();
      await _addImages([shot.path]);
    } catch (e) {
      Haptics.error();
      if (mounted) _toast('Camera unavailable: $e');
    }
  }

  Future<void> _pickGallery() async {
    Haptics.tap();
    try {
      final picks = await _picker.pickMultiImage(imageQuality: 92);
      if (picks.isEmpty) return;
      Haptics.confirm();
      await _addImages(picks.map((x) => x.path).toList());
    } catch (e) {
      Haptics.error();
      if (mounted) _toast('Gallery unavailable: $e');
    }
  }

  Future<void> _addImages(List<String> paths) async {
    setState(() => _busy = true);
    try {
      for (final path in paths) {
        final page = _ScannedPage(
          originalPath: path,
          previewPath: path,
          filter: 'magic',
        );
        await _applyEnhancement(page);
        _pages.add(page);
      }
      _selected = _pages.length - 1;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _applyEnhancement(_ScannedPage page) async {
    if (!Platform.isAndroid) {
      final old = page.previewPath;
      page.previewPath = page.originalPath;
      _deletePreview(old, page.originalPath);
      return;
    }
    try {
      final cache = await getTemporaryDirectory();
      final outPath =
          '${cache.path}/scan_${DateTime.now().microsecondsSinceEpoch}.jpg';
      final result = await _channel.invokeMethod<String>('enhanceScan', {
        'inputPath': page.originalPath,
        'outputPath': outPath,
        'filter': page.filter,
        'rotation': page.rotation,
        'contrast': page.contrast,
        'brightness': page.brightness,
      });
      if (result != null && File(result).existsSync()) {
        final old = page.previewPath;
        page.previewPath = result;
        _deletePreview(old, page.originalPath);
      }
    } catch (_) {
      final old = page.previewPath;
      page.previewPath = page.originalPath;
      _deletePreview(old, page.originalPath);
    }
  }

  Future<void> _updateCurrent({
    String? filter,
    int? rotationDelta,
    double? contrast,
    double? brightness,
  }) async {
    if (_pages.isEmpty) return;
    if (!Platform.isAndroid) {
      Haptics.error();
      _toast('Filters and rotation work on Android only');
      return;
    }
    final page = _pages[_selected];
    if (filter != null) page.filter = filter;
    if (rotationDelta != null) {
      page.rotation = (page.rotation + rotationDelta) % 360;
    }
    if (contrast != null) page.contrast = contrast;
    if (brightness != null) page.brightness = brightness;

    setState(() => _busy = true);
    try {
      await _applyEnhancement(page);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _moveSelected(int delta) {
    final target = _selected + delta;
    if (target < 0 || target >= _pages.length) return;
    Haptics.tick();
    setState(() {
      final item = _pages.removeAt(_selected);
      _pages.insert(target, item);
      _selected = target;
    });
  }

  void _removeSelected() {
    if (_pages.isEmpty) return;
    Haptics.clear();
    final removed = _pages[_selected];
    _deletePreview(removed.previewPath, removed.originalPath);
    setState(() {
      _pages.removeAt(_selected);
      if (_selected >= _pages.length) {
        _selected = _pages.isEmpty ? 0 : _pages.length - 1;
      }
    });
  }

  Future<void> _exportPdf() async {
    if (_pages.isEmpty) return;
    Haptics.confirm();
    setState(() => _busy = true);
    final doc = PdfDocument();
    try {
      doc.compressionLevel = PdfCompressionLevel.best;
      doc.pageSettings.margins.all = _pageSize == 'Fit' ? 0 : 12;
      if (_pageSize == 'A4') {
        doc.pageSettings.size = PdfPageSize.a4;
      } else if (_pageSize == 'Letter') {
        doc.pageSettings.size = PdfPageSize.letter;
      }

      for (final p in _pages) {
        final bytes = await File(p.previewPath).readAsBytes();
        final bmp = PdfBitmap(bytes);
        if (_pageSize == 'Fit') {
          doc.pageSettings.size = Size(
            bmp.width.toDouble(),
            bmp.height.toDouble(),
          );
          final page = doc.pages.add();
          page.graphics.drawImage(
            bmp,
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
          final sx = area.width / bmp.width;
          final sy = area.height / bmp.height;
          final scale = sx < sy ? sx : sy;
          final w = bmp.width * scale;
          final h = bmp.height * scale;
          page.graphics.drawImage(
            bmp,
            Rect.fromLTWH((area.width - w) / 2, (area.height - h) / 2, w, h),
          );
        }
      }

      final dir = await getApplicationDocumentsDirectory();
      var clean = _nameCtrl.text
          .trim()
          .replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
      if (clean.isEmpty) {
        clean = 'All1_Scan_${DateTime.now().millisecondsSinceEpoch}';
      }
      if (!clean.toLowerCase().endsWith('.pdf')) clean = '$clean.pdf';
      final file = File('${dir.path}/$clean');
      await file.writeAsBytes(await doc.save(), flush: true);

      if (!mounted) return;
      _showExportSheet(file);
    } catch (e) {
      Haptics.error();
      if (mounted) _toast('Export failed: $e');
    } finally {
      doc.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _showExportSheet(File file) {
    final cs = Theme.of(context).colorScheme;
    final name = file.path.split(RegExp(r'[\\/]')).last;
    final kb = (file.lengthSync() / 1024).toStringAsFixed(1);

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
                'Scan Saved as PDF',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '$name • ${_pages.length} page${_pages.length == 1 ? '' : 's'} • $kb KB',
                style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open PDF'),
                  onPressed: () {
                    Haptics.tap();
                    Navigator.pop(context);
                    OpenFilex.open(file.path);
                  },
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('Open PDF Suite to Edit'),
                  onPressed: () {
                    Haptics.tap();
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PdfSuiteScreen(),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final current = _pages.isNotEmpty ? _pages[_selected] : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Doc Scanner'),
        actions: [
          if (current != null)
            IconButton(
              tooltip: 'Rotate 90°',
              icon: const Icon(Icons.rotate_right_rounded),
              onPressed: _busy
                  ? null
                  : () {
                      Haptics.tick();
                      _updateCurrent(rotationDelta: 90);
                    },
            ),
          if (current != null)
            IconButton(
              tooltip: 'Remove page',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: _busy ? null : _removeSelected,
            ),
        ],
      ),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                // Preview canvas
                Expanded(
                  child: current == null
                      ? _buildEmptyState(cs)
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: Card(
                            clipBehavior: Clip.antiAlias,
                            child: Center(
                              child: Image.file(
                                File(current.previewPath),
                                key: ValueKey(
                                  '${current.previewPath}_${current.filter}_${current.rotation}',
                                ),
                                fit: BoxFit.contain,
                                cacheWidth: 1200,
                              ),
                            ),
                          ),
                        ),
                ),
                // Multi-page filmstrip
                if (_pages.isNotEmpty) ...[
                  SizedBox(
                    height: 68,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      scrollDirection: Axis.horizontal,
                      itemCount: _pages.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (_, i) {
                        final p = _pages[i];
                        final active = i == _selected;
                        return GestureDetector(
                          onTap: () {
                            Haptics.tick();
                            setState(() => _selected = i);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: active ? cs.onSurface : cs.outline,
                                width: active ? 2.2 : 0.8,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                Image.file(
                                  File(p.previewPath),
                                  fit: BoxFit.cover,
                                  cacheWidth: 160,
                                ),
                                Positioned(
                                  right: 2,
                                  bottom: 2,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: cs.onSurface,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                        color: cs.surfaceContainerLowest,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                // Controls panel
                if (current != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Filter chips
                            SizedBox(
                              height: 36,
                              child: ListView(
                                scrollDirection: Axis.horizontal,
                                children: [
                                  ('magic', 'Magic Clean'),
                                  ('bw', 'B&W Scan'),
                                  ('grayscale', 'Grayscale'),
                                  ('original', 'Original'),
                                ].map((f) {
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: ChoiceChip(
                                      label: Text(
                                        f.$2,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      visualDensity: VisualDensity.compact,
                                      selected: current.filter == f.$1,
                                      onSelected: (_) {
                                        Haptics.tick();
                                        _updateCurrent(filter: f.$1);
                                      },
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                SizedBox(
                                  width: 62,
                                  child: Text(
                                    'Contrast',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Slider(
                                    value: current.contrast,
                                    min: 0.7,
                                    max: 2.0,
                                    onChanged: (v) =>
                                        setState(() => current.contrast = v),
                                    onChangeEnd: (v) {
                                      Haptics.tick();
                                      _updateCurrent(contrast: v);
                                    },
                                  ),
                                ),
                                if (_pages.length > 1) ...[
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.arrow_back_rounded,
                                      size: 18,
                                    ),
                                    onPressed: _selected > 0
                                        ? () => _moveSelected(-1)
                                        : null,
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(
                                      Icons.arrow_forward_rounded,
                                      size: 18,
                                    ),
                                    onPressed: _selected < _pages.length - 1
                                        ? () => _moveSelected(1)
                                        : null,
                                  ),
                                ],
                              ],
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: TextField(
                                    controller: _nameCtrl,
                                    decoration: const InputDecoration(
                                      labelText: 'PDF name',
                                      isDense: true,
                                      suffixText: '.pdf',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                DropdownButton<String>(
                                  value: _pageSize,
                                  underline: const SizedBox.shrink(),
                                  items: const ['A4', 'Letter', 'Fit']
                                      .map(
                                        (s) => DropdownMenuItem(
                                          value: s,
                                          child: Text(s),
                                        ),
                                      )
                                      .toList(),
                                  onChanged: (v) {
                                    if (v != null) {
                                      Haptics.tick();
                                      setState(() => _pageSize = v);
                                    }
                                  },
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                // Bottom action bar
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    10,
                    16,
                    14 + MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.photo_library_outlined, size: 18),
                          label: const Text('Gallery'),
                          onPressed: _busy ? null : _pickGallery,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: const Text('Scan'),
                          onPressed: _busy ? null : _captureCamera,
                        ),
                      ),
                      if (_pages.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                            label: Text('PDF (${_pages.length})'),
                            onPressed: _busy ? null : _exportPdf,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            if (_busy)
              Container(
                color: cs.surfaceContainerLowest.withValues(alpha: 0.65),
                child: Center(
                  child: CircularProgressIndicator(color: cs.onSurface),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(ColorScheme cs) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: cs.surfaceContainer,
                shape: BoxShape.circle,
                border: Border.all(color: cs.outline, width: 1.2),
              ),
              child: Icon(
                Icons.document_scanner_outlined,
                size: 46,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Scan documents offline',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Capture with your camera or import pages from gallery.\nEnhance with Magic Clean, B&W, or Grayscale and export a multi-page PDF.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
