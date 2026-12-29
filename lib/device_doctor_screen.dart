import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:battery_plus/battery_plus.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'haptics.dart';

class DeviceDoctorScreen extends StatefulWidget {
  const DeviceDoctorScreen({super.key});
  @override
  State<DeviceDoctorScreen> createState() => _DeviceDoctorScreenState();
}

class _DeviceDoctorScreenState extends State<DeviceDoctorScreen> {
  static const _channel = MethodChannel('all1/device_metrics');

  Database? _db;
  Timer? _liveTimer;
  int _tab = 0; // 0: Overview, 1: Hardware, 2: History
  bool _loading = true;
  bool _liveMode = false;
  String? _dbNote;

  // Device basics
  String _deviceName = 'Unknown';
  String _osText = '';
  String _sdkText = '';
  String _network = 'unknown';

  // Battery
  int _batteryLevel = -1;
  String _batteryState = 'unknown';
  double? _batteryTempC;
  int? _batteryVoltageMv;
  String _batteryHealth = 'Unknown';
  String _batteryTech = '';
  String _batteryPlugged = 'Battery';

  // Native CPU / GPU / RAM / Storage / Display telemetry
  String _cpuName = 'Unknown Processor';
  String _cpuVendor = '';
  String _abi = '';
  int _cores = Platform.numberOfProcessors;
  String _kernel = '';
  String _securityPatch = '';
  int _uptimeMs = 0;
  double? _cpuTempC;
  List<({int core, double curMhz, double maxMhz})> _coreFreqs = [];
  List<({String type, double tempC})> _thermals = [];

  String _gpuRenderer = 'Unavailable';
  String _gpuVendor = '';
  String _gpuVersion = '';

  int _ramTotal = 0;
  int _ramAvail = 0;
  bool _ramLow = false;
  int _storageTotal = 0;
  int _storageAvail = 0;

  int _displayW = 0;
  int _displayH = 0;
  int _displayDpi = 0;
  double _refreshRate = 0;

  List<Map<String, Object?>> _history = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final dbPath = p.join(
        await getDatabasesPath(),
        'all1_device_history.db',
      );
      _db = await openDatabase(
        dbPath,
        version: 2,
        onCreate: (db, v) async {
          await db.execute('''
            CREATE TABLE logs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              timestamp TEXT,
              battery INTEGER,
              battery_state TEXT,
              network TEXT,
              cpu_temp REAL,
              ram_pct REAL
            )
          ''');
        },
        onUpgrade: (db, oldV, newV) async {
          if (oldV < 2) {
            try {
              await db.execute('ALTER TABLE logs ADD COLUMN cpu_temp REAL');
            } catch (_) {}
            try {
              await db.execute('ALTER TABLE logs ADD COLUMN ram_pct REAL');
            } catch (_) {}
          }
        },
      );
    } catch (e) {
      _dbNote = 'History DB unavailable: $e';
    }
    await _runSnapshot(saveLog: true);
  }

  void _toggleLive() {
    Haptics.tick();
    setState(() => _liveMode = !_liveMode);
    _liveTimer?.cancel();
    if (_liveMode) {
      _liveTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        _runSnapshot(saveLog: false, silent: true);
      });
    }
  }

  Future<void> _runSnapshot({bool saveLog = false, bool silent = false}) async {
    if (!mounted) return;
    if (!silent) setState(() => _loading = true);

    String model = 'Unknown';
    String brand = '';
    String osVer = Platform.operatingSystem;
    String sdk = '';
    try {
      final deviceInfo = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        final info = await deviceInfo.androidInfo;
        model = info.model;
        brand = info.brand;
        osVer = 'Android ${info.version.release}';
        sdk = 'API ${info.version.sdkInt}';
      } else if (Platform.isIOS) {
        final info = await deviceInfo.iosInfo;
        model = info.utsname.machine;
        brand = 'Apple';
        osVer = '${info.systemName} ${info.systemVersion}';
      }
    } catch (_) {}

    int level = -1;
    String state = 'unknown';
    try {
      final battery = Battery();
      level = await battery.batteryLevel;
      state = (await battery.batteryState).name;
    } catch (_) {}

    String net = 'unknown';
    try {
      final conn = await Connectivity().checkConnectivity();
      net = conn.isNotEmpty ? conn.map((e) => e.name).join(', ') : 'none';
    } catch (_) {}

    // Native Android metrics
    String cpuName = _cpuName;
    String cpuVendor = _cpuVendor;
    String abi = _abi;
    int cores = Platform.numberOfProcessors;
    String kernel = _kernel;
    String patch = _securityPatch;
    int uptimeMs = _uptimeMs;
    double? cpuTempC;
    final coreFreqs = <({int core, double curMhz, double maxMhz})>[];
    final thermals = <({String type, double tempC})>[];
    String gpuRenderer = _gpuRenderer;
    String gpuVendor = _gpuVendor;
    String gpuVersion = _gpuVersion;
    int ramTotal = _ramTotal;
    int ramAvail = _ramAvail;
    bool ramLow = _ramLow;
    int storageTotal = _storageTotal;
    int storageAvail = _storageAvail;
    double? batTemp = _batteryTempC;
    int? batMv = _batteryVoltageMv;
    String batHealth = _batteryHealth;
    String batTech = _batteryTech;
    String batPlug = _batteryPlugged;
    int dW = _displayW;
    int dH = _displayH;
    int dDpi = _displayDpi;
    double hz = _refreshRate;

    if (Platform.isAndroid) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>('getMetrics');
        if (raw != null) {
          final socMfg = (raw['socManufacturer'] as String? ?? '').trim();
          final socMod = (raw['socModel'] as String? ?? '').trim();
          final cpuInfoMod = (raw['cpuInfoModel'] as String? ?? '').trim();
          final hw = (raw['hardware'] as String? ?? '').trim();
          cpuVendor = socMfg;
          cpuName = [
            if (socMod.isNotEmpty && socMod.toLowerCase() != 'unknown') socMod,
            if (cpuInfoMod.isNotEmpty) cpuInfoMod,
            if (hw.isNotEmpty) hw,
          ].firstOrNull ?? 'Unknown Processor';

          abi = raw['abi'] as String? ?? '';
          cores = (raw['cores'] as num?)?.toInt() ?? cores;
          kernel = raw['kernel'] as String? ?? '';
          patch = raw['securityPatch'] as String? ?? '';
          uptimeMs = (raw['uptimeMs'] as num?)?.toInt() ?? 0;
          cpuTempC = (raw['cpuTempC'] as num?)?.toDouble();

          final rawCores = raw['coreFreqs'] as List<dynamic>? ?? [];
          for (final c in rawCores) {
            if (c is Map) {
              coreFreqs.add((
                core: (c['core'] as num?)?.toInt() ?? 0,
                curMhz: (c['curMhz'] as num?)?.toDouble() ?? 0,
                maxMhz: (c['maxMhz'] as num?)?.toDouble() ?? 0,
              ));
            }
          }

          final rawThermals = raw['thermals'] as List<dynamic>? ?? [];
          for (final t in rawThermals) {
            if (t is Map) {
              thermals.add((
                type: t['type']?.toString() ?? 'sensor',
                tempC: (t['tempC'] as num?)?.toDouble() ?? 0,
              ));
            }
          }

          gpuRenderer = raw['gpuRenderer'] as String? ?? 'Unknown';
          gpuVendor = raw['gpuVendor'] as String? ?? '';
          gpuVersion = raw['gpuVersion'] as String? ?? '';

          ramTotal = (raw['ramTotalBytes'] as num?)?.toInt() ?? 0;
          ramAvail = (raw['ramAvailBytes'] as num?)?.toInt() ?? 0;
          ramLow = raw['ramLowMemory'] as bool? ?? false;
          storageTotal = (raw['storageTotalBytes'] as num?)?.toInt() ?? 0;
          storageAvail = (raw['storageAvailBytes'] as num?)?.toInt() ?? 0;

          batTemp = (raw['batteryTempC'] as num?)?.toDouble();
          batMv = (raw['batteryVoltageMv'] as num?)?.toInt();
          batHealth = raw['batteryHealth'] as String? ?? 'Unknown';
          batTech = raw['batteryTech'] as String? ?? '';
          batPlug = raw['batteryPlugged'] as String? ?? 'Battery';

          dW = (raw['displayWidth'] as num?)?.toInt() ?? 0;
          dH = (raw['displayHeight'] as num?)?.toInt() ?? 0;
          dDpi = (raw['displayDpi'] as num?)?.toInt() ?? 0;
          hz = (raw['refreshRate'] as num?)?.toDouble() ?? 0;
        }
      } catch (_) {}
    }

    final ramPct = ramTotal > 0 ? ((ramTotal - ramAvail) / ramTotal * 100) : 0.0;

    if (saveLog && _db != null && level >= 0) {
      try {
        final now = DateTime.now();
        final ts =
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')} '
            '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
        await _db!.insert('logs', {
          'timestamp': ts,
          'battery': level,
          'battery_state': state,
          'network': net,
          'cpu_temp': cpuTempC ?? batTemp,
          'ram_pct': ramPct,
        });
      } catch (_) {}
    }

    List<Map<String, Object?>> rows = <Map<String, Object?>>[];
    if (_db != null) {
      try {
        rows = await _db!.query('logs', orderBy: 'id DESC', limit: 40);
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      _deviceName = '$brand $model'.trim();
      _osText = osVer;
      _sdkText = sdk;
      _network = net;
      _batteryLevel = level;
      _batteryState = state;
      _batteryTempC = batTemp;
      _batteryVoltageMv = batMv;
      _batteryHealth = batHealth;
      _batteryTech = batTech;
      _batteryPlugged = batPlug;
      _cpuName = cpuName;
      _cpuVendor = cpuVendor;
      _abi = abi;
      _cores = cores;
      _kernel = kernel;
      _securityPatch = patch;
      _uptimeMs = uptimeMs;
      _cpuTempC = cpuTempC;
      _coreFreqs = coreFreqs;
      _thermals = thermals;
      _gpuRenderer = gpuRenderer;
      _gpuVendor = gpuVendor;
      _gpuVersion = gpuVersion;
      _ramTotal = ramTotal;
      _ramAvail = ramAvail;
      _ramLow = ramLow;
      _storageTotal = storageTotal;
      _storageAvail = storageAvail;
      _displayW = dW;
      _displayH = dH;
      _displayDpi = dDpi;
      _refreshRate = hz;
      _history = rows;
      _loading = false;
    });
  }

  Future<void> _clearHistory() async {
    await _db?.delete('logs');
    if (!mounted) return;
    setState(() => _history = []);
  }

  @override
  void dispose() {
    _liveTimer?.cancel();
    _db?.close();
    super.dispose();
  }

  String _formatBytesGb(int bytes) {
    if (bytes <= 0) return '--';
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  String _formatUptime(int ms) {
    if (ms <= 0) return '--';
    final d = Duration(milliseconds: ms);
    final hrs = d.inHours;
    final mins = d.inMinutes.remainder(60);
    final secs = d.inSeconds.remainder(60);
    if (hrs > 0) return '${hrs}h ${mins}m';
    return '${mins}m ${secs}s';
  }

  String _tempStatus(double? c) {
    if (c == null) return 'N/A';
    if (c >= 65) return 'HIGH';
    if (c >= 45) return 'WARM';
    return 'COOL';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Device Health'),
        actions: [
          IconButton(
            tooltip: _liveMode ? 'Stop live polling' : 'Live 2s monitor',
            icon: Icon(
              _liveMode ? Icons.pause_circle_outline : Icons.bolt_rounded,
            ),
            onPressed: _toggleLive,
          ),
          IconButton(
            tooltip: 'Log snapshot',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : () => _runSnapshot(saveLog: true),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Monotone 3-tab selector
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: cs.surfaceContainer,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: cs.outline, width: 0.8),
                ),
                child: Row(
                  children: [
                    _tabChip(0, 'Overview', cs),
                    _tabChip(1, 'Hardware', cs),
                    _tabChip(2, 'History', cs),
                  ],
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? Center(
                      child: CircularProgressIndicator(color: cs.onSurface),
                    )
                  : _tab == 0
                  ? _buildOverview(cs)
                  : _tab == 1
                  ? _buildHardware(cs)
                  : _buildHistory(cs),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabChip(int idx, String label, ColorScheme cs) {
    final active = _tab == idx;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          Haptics.tick();
          setState(() => _tab = idx);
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

  Widget _buildOverview(ColorScheme cs) {
    final ramUsed = _ramTotal - _ramAvail;
    final ramFrac = _ramTotal > 0 ? (ramUsed / _ramTotal).clamp(0.0, 1.0) : 0.0;
    final storUsed = _storageTotal - _storageAvail;
    final storFrac =
        _storageTotal > 0 ? (storUsed / _storageTotal).clamp(0.0, 1.0) : 0.0;

    final activeFreqs = _coreFreqs.where((f) => f.curMhz > 0).toList();
    final avgMhz = activeFreqs.isNotEmpty
        ? activeFreqs.map((f) => f.curMhz).reduce((a, b) => a + b) /
              activeFreqs.length
        : 0.0;

    final displayTemp = _cpuTempC ?? _batteryTempC;
    final tempLabel = _cpuTempC != null ? 'CPU' : 'THERMAL';

    final chipTag = _cpuVendor.isNotEmpty
        ? _cpuVendor.toUpperCase()
        : (_abi.isNotEmpty ? _abi.toUpperCase() : 'SOC');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
      children: [
        if (_liveMode)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: cs.onSurface,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  'LIVE MONITORING • EVERY 2S',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w700,
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        // PROCESSOR HERO CARD WITH SILICON DIE ART
        _sectionTitle('PROCESSOR', cs),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    SizedBox(
                      width: 92,
                      height: 92,
                      child: CustomPaint(
                        painter: _CpuDiePainter(
                          fg: cs.onSurface,
                          muted: cs.onSurfaceVariant,
                          bg: cs.surfaceContainer,
                          outline: cs.outline,
                          cores: _cores,
                          chipLabel: '${_cores}C',
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            chipTag,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _cpuName,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: cs.onSurface,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '$_cores Cores${_abi.isNotEmpty ? ' • $_abi' : ''}',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _metricTile(
                        label: '$tempLabel TEMP',
                        value: displayTemp != null
                            ? '${displayTemp.toStringAsFixed(1)} °C'
                            : '--',
                        sub: _tempStatus(displayTemp),
                        cs: cs,
                      ),
                    ),
                    Container(width: 1, height: 34, color: cs.outline),
                    Expanded(
                      child: _metricTile(
                        label: 'AVG CLOCK',
                        value: avgMhz > 0
                            ? (avgMhz >= 1000
                                  ? '${(avgMhz / 1000).toStringAsFixed(2)} GHz'
                                  : '${avgMhz.round()} MHz')
                            : '--',
                        sub: activeFreqs.isNotEmpty
                            ? '${activeFreqs.length} active'
                            : 'Sensor locked',
                        cs: cs,
                      ),
                    ),
                    Container(width: 1, height: 34, color: cs.outline),
                    Expanded(
                      child: _metricTile(
                        label: 'UPTIME',
                        value: _formatUptime(_uptimeMs),
                        sub: 'Since boot',
                        cs: cs,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        // GPU CARD WITH SHADER DIE ART
        _sectionTitle('GRAPHICS (GPU)', cs),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                SizedBox(
                  width: 82,
                  height: 82,
                  child: CustomPaint(
                    painter: _GpuDiePainter(
                      fg: cs.onSurface,
                      muted: cs.onSurfaceVariant,
                      bg: cs.surfaceContainer,
                      outline: cs.outline,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_gpuVendor.isNotEmpty)
                        Text(
                          _gpuVendor.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      const SizedBox(height: 3),
                      Text(
                        _gpuRenderer,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: cs.onSurface,
                        ),
                      ),
                      if (_gpuVersion.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          _gpuVersion,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        // MEMORY & STORAGE GAUGES
        _sectionTitle('MEMORY & STORAGE', cs),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _progressRow(
                  label: 'RAM',
                  trailing: _ramTotal > 0
                      ? '${_formatBytesGb(ramUsed)} / ${_formatBytesGb(_ramTotal)} (${(ramFrac * 100).round()}%)'
                      : '--',
                  value: ramFrac,
                  sub: _ramLow ? 'Low memory warning' : 'Free: ${_formatBytesGb(_ramAvail)}',
                  cs: cs,
                ),
                const SizedBox(height: 16),
                _progressRow(
                  label: 'Storage',
                  trailing: _storageTotal > 0
                      ? '${_formatBytesGb(storUsed)} / ${_formatBytesGb(_storageTotal)} (${(storFrac * 100).round()}%)'
                      : '--',
                  value: storFrac,
                  sub: 'Free: ${_formatBytesGb(_storageAvail)}',
                  cs: cs,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        // BATTERY HEALTH CARD
        _sectionTitle('BATTERY HEALTH', cs),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _progressRow(
                  label: _batteryLevel >= 0
                      ? '$_batteryLevel% • ${_batteryState.toUpperCase()}'
                      : 'Battery Unavailable',
                  trailing: _batteryPlugged,
                  value: _batteryLevel >= 0 ? _batteryLevel / 100 : 0,
                  sub: _batteryTech.isNotEmpty
                      ? 'Tech: $_batteryTech • Health: $_batteryHealth'
                      : 'Health: $_batteryHealth',
                  cs: cs,
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _metricTile(
                        label: 'TEMP',
                        value: _batteryTempC != null
                            ? '${_batteryTempC!.toStringAsFixed(1)} °C'
                            : '--',
                        sub: _tempStatus(_batteryTempC),
                        cs: cs,
                      ),
                    ),
                    Container(width: 1, height: 34, color: cs.outline),
                    Expanded(
                      child: _metricTile(
                        label: 'VOLTAGE',
                        value: _batteryVoltageMv != null
                            ? '${(_batteryVoltageMv! / 1000).toStringAsFixed(2)} V'
                            : '--',
                        sub: _batteryVoltageMv != null
                            ? '$_batteryVoltageMv mV'
                            : '',
                        cs: cs,
                      ),
                    ),
                    Container(width: 1, height: 34, color: cs.outline),
                    Expanded(
                      child: _metricTile(
                        label: 'NETWORK',
                        value: _network.toUpperCase(),
                        sub: 'Active link',
                        cs: cs,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHardware(ColorScheme cs) {
    final sysRows = <(String, String)>[
      ('Device', _deviceName),
      ('OS', _osText),
      if (_sdkText.isNotEmpty) ('SDK', _sdkText),
      if (_securityPatch.isNotEmpty) ('Security Patch', _securityPatch),
      if (_kernel.isNotEmpty) ('Kernel', _kernel),
      if (_displayW > 0)
        ('Display', '$_displayW × $_displayH px • $_displayDpi dpi'),
      if (_refreshRate > 0)
        ('Refresh Rate', '${_refreshRate.toStringAsFixed(0)} Hz'),
      ('Network', _network.toUpperCase()),
      ('Uptime', _formatUptime(_uptimeMs)),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
      children: [
        _sectionTitle('CPU CORES ($_cores)', cs),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: _coreFreqs.isEmpty
                ? Text(
                    'Core frequency telemetry unavailable on this platform.',
                    style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                  )
                : Column(
                    children: _coreFreqs.map((c) {
                      final frac = c.maxMhz > 0
                          ? (c.curMhz / c.maxMhz).clamp(0.0, 1.0)
                          : 0.0;
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 52,
                              child: Text(
                                'CPU ${c.core}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: cs.onSurface,
                                ),
                              ),
                            ),
                            Expanded(
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: frac,
                                  minHeight: 7,
                                  backgroundColor: cs.surfaceContainer,
                                  valueColor: AlwaysStoppedAnimation(
                                    cs.onSurface,
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 90,
                              child: Text(
                                c.curMhz > 0
                                    ? '${c.curMhz.round()} MHz'
                                    : 'Restricted',
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ),
        const SizedBox(height: 18),
        _sectionTitle('THERMAL ZONES (°C)', cs),
        Card(
          child: _thermals.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Thermal zone sysfs is restricted by the OS. Battery temperature is shown in Overview.',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                )
              : Column(
                  children: _thermals.asMap().entries.map((entry) {
                    final i = entry.key;
                    final z = entry.value;
                    return Column(
                      children: [
                        if (i > 0) const Divider(height: 1),
                        ListTile(
                          dense: true,
                          title: Text(
                            z.type,
                            style: TextStyle(
                              fontSize: 13,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                          trailing: Text(
                            '${z.tempC.toStringAsFixed(1)} °C  •  ${_tempStatus(z.tempC)}',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: cs.onSurface,
                            ),
                          ),
                        ),
                      ],
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 18),
        _sectionTitle('SYSTEM', cs),
        Card(
          child: Column(
            children: sysRows.asMap().entries.map((entry) {
              final i = entry.key;
              final r = entry.value;
              return Column(
                children: [
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    dense: true,
                    title: Text(
                      r.$1,
                      style: TextStyle(
                        fontSize: 13,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    trailing: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 200),
                      child: Text(
                        r.$2,
                        textAlign: TextAlign.right,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: cs.onSurface,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildHistory(ColorScheme cs) {
    final chartBat = _history.reversed
        .map((r) => ((r['battery'] as num?)?.toDouble() ?? 0).clamp(0.0, 100.0))
        .toList();
    final chartRam = _history.reversed
        .map((r) => ((r['ram_pct'] as num?)?.toDouble() ?? 0).clamp(0.0, 100.0))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 24),
      children: [
        if (_dbNote != null) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _dbNote!,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (chartBat.length >= 2) ...[
          _sectionTitle('TREND (BATTERY SOLID • RAM DASHED)', cs),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: SizedBox(
                height: 110,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _HistoryChartPainter(
                    battery: chartBat,
                    ram: chartRam,
                    fg: cs.onSurface,
                    muted: cs.onSurfaceVariant,
                    grid: cs.outline,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],
        Row(
          children: [
            Expanded(child: _sectionTitle('SNAPSHOT LOGS (${_history.length})', cs)),
            if (_history.isNotEmpty)
              TextButton.icon(
                icon: const Icon(Icons.delete_outline_rounded, size: 16),
                label: const Text('Clear'),
                onPressed: _clearHistory,
              ),
          ],
        ),
        if (_history.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'No snapshots logged yet. Tap the refresh icon to log one.',
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.onSurfaceVariant),
              ),
            ),
          )
        else
          ..._history.map((row) {
            final temp = (row['cpu_temp'] as num?)?.toDouble();
            final ramPct = (row['ram_pct'] as num?)?.toDouble();
            final extras = [
              if (temp != null) '${temp.toStringAsFixed(1)}°C',
              if (ramPct != null && ramPct > 0) 'RAM ${ramPct.round()}%',
            ].join(' • ');

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  dense: true,
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: cs.onSurface.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(
                      Icons.battery_std_rounded,
                      color: cs.onSurface,
                      size: 18,
                    ),
                  ),
                  title: Text(
                    '${row['battery']}% (${row['battery_state']}) • ${row['network'].toString().toUpperCase()}',
                    style: TextStyle(
                      color: cs.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  subtitle: Text(
                    extras.isNotEmpty
                        ? '${row['timestamp']}  •  $extras'
                        : row['timestamp'].toString(),
                    style: TextStyle(
                      color: cs.onSurfaceVariant,
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _sectionTitle(String text, ColorScheme cs) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
          color: cs.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _metricTile({
    required String label,
    required String value,
    required String sub,
    required ColorScheme cs,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: cs.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
          ),
          if (sub.isNotEmpty)
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10, color: cs.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  Widget _progressRow({
    required String label,
    required String trailing,
    required double value,
    required String sub,
    required ColorScheme cs,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: cs.onSurface,
                ),
              ),
            ),
            Text(
              trailing,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 8,
            backgroundColor: cs.surfaceContainer,
            valueColor: AlwaysStoppedAnimation(cs.onSurface),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          sub,
          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Custom monotone silicon CPU / SoC package illustration with dynamic core grid.
class _CpuDiePainter extends CustomPainter {
  final Color fg;
  final Color muted;
  final Color bg;
  final Color outline;
  final int cores;
  final String chipLabel;

  _CpuDiePainter({
    required this.fg,
    required this.muted,
    required this.bg,
    required this.outline,
    required this.cores,
    required this.chipLabel,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final pinLen = w * 0.10;
    final bodyRect = Rect.fromLTRB(pinLen, pinLen, w - pinLen, h - pinLen);

    // Metallic IC pins on all 4 sides
    final pinPaint = Paint()
      ..color = muted.withValues(alpha: 0.7)
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;

    const pinCount = 6;
    for (var i = 0; i < pinCount; i++) {
      final frac = (i + 0.5) / pinCount;
      final px = bodyRect.left + bodyRect.width * frac;
      final py = bodyRect.top + bodyRect.height * frac;
      canvas.drawLine(Offset(px, 2), Offset(px, bodyRect.top), pinPaint);
      canvas.drawLine(Offset(px, bodyRect.bottom), Offset(px, h - 2), pinPaint);
      canvas.drawLine(Offset(2, py), Offset(bodyRect.left, py), pinPaint);
      canvas.drawLine(Offset(bodyRect.right, py), Offset(w - 2, py), pinPaint);
    }

    // Outer substrate
    final outerRR = RRect.fromRectAndRadius(bodyRect, const Radius.circular(9));
    canvas.drawRRect(outerRR, Paint()..color = bg);
    canvas.drawRRect(
      outerRR,
      Paint()
        ..color = fg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Corner orientation marker (pin 1 dot)
    canvas.drawCircle(
      Offset(bodyRect.left + 7, bodyRect.top + 7),
      2.2,
      Paint()..color = fg,
    );

    // Inner silicon die
    final dieRect = bodyRect.deflate(bodyRect.width * 0.16);
    final dieRR = RRect.fromRectAndRadius(dieRect, const Radius.circular(4));
    canvas.drawRRect(dieRR, Paint()..color = fg.withValues(alpha: 0.08));
    canvas.drawRRect(
      dieRR,
      Paint()
        ..color = outline
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Dynamic core grid inside die
    final cols = cores <= 1
        ? 1
        : cores <= 4
        ? 2
        : cores <= 6
        ? 3
        : 4;
    final rows = math.max(1, (cores / cols).ceil()).clamp(1, 3);
    final cellW = (dieRect.width - (cols + 1) * 2.5) / cols;
    final cellH = (dieRect.height * 0.52 - (rows + 1) * 2.5) / rows;
    var drawn = 0;
    for (var r = 0; r < rows; r++) {
      for (var c = 0; c < cols; c++) {
        if (drawn >= cores) break;
        final cr = Rect.fromLTWH(
          dieRect.left + 2.5 + c * (cellW + 2.5),
          dieRect.top + 3.0 + r * (cellH + 2.5),
          cellW,
          cellH,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(cr, const Radius.circular(1.5)),
          Paint()..color = fg.withValues(alpha: 0.72),
        );
        drawn++;
      }
    }

    // Etched core count label
    final tp = TextPainter(
      text: TextSpan(
        text: chipLabel,
        style: TextStyle(
          color: fg,
          fontSize: w * 0.12,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(
        dieRect.center.dx - tp.width / 2,
        dieRect.bottom - tp.height - 2,
      ),
    );
  }

  @override
  bool shouldRepaint(covariant _CpuDiePainter old) =>
      old.fg != fg || old.cores != cores || old.chipLabel != chipLabel;
}

/// Custom monotone GPU parallel shader array illustration.
class _GpuDiePainter extends CustomPainter {
  final Color fg;
  final Color muted;
  final Color bg;
  final Color outline;

  _GpuDiePainter({
    required this.fg,
    required this.muted,
    required this.bg,
    required this.outline,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final pad = w * 0.08;
    final board = Rect.fromLTRB(pad, pad + 6, w - pad, h - pad - 4);
    final rr = RRect.fromRectAndRadius(board, const Radius.circular(8));

    // PCB card body
    canvas.drawRRect(rr, Paint()..color = bg);
    canvas.drawRRect(
      rr,
      Paint()
        ..color = fg
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Top bus traces
    final tracePaint = Paint()
      ..color = muted.withValues(alpha: 0.6)
      ..strokeWidth = 1.8;
    for (var i = 0; i < 4; i++) {
      final x = board.left + 12 + i * (board.width - 24) / 3;
      canvas.drawLine(Offset(x, pad - 1), Offset(x, board.top), tracePaint);
    }

    // Bottom PCI-style contact pins
    final contactPaint = Paint()
      ..color = fg.withValues(alpha: 0.7)
      ..strokeWidth = 2.6;
    for (var i = 0; i < 8; i++) {
      final x = board.left + 9 + i * (board.width - 18) / 7;
      canvas.drawLine(
        Offset(x, board.bottom),
        Offset(x, board.bottom + 5),
        contactPaint,
      );
    }

    // Dual cooling fan rings (iconic GPU visual)
    final fanR = board.height * 0.28;
    final cy = board.top + board.height * 0.44;
    for (final cx in [board.left + board.width * 0.31, board.left + board.width * 0.69]) {
      canvas.drawCircle(
        Offset(cx, cy),
        fanR,
        Paint()
          ..color = fg.withValues(alpha: 0.14)
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        Offset(cx, cy),
        fanR,
        Paint()
          ..color = fg.withValues(alpha: 0.78)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      // Blades
      final bladePaint = Paint()
        ..color = fg.withValues(alpha: 0.65)
        ..strokeWidth = 1.2;
      for (var b = 0; b < 5; b++) {
        final a = b * 2 * math.pi / 5;
        canvas.drawLine(
          Offset(cx, cy),
          Offset(cx + math.cos(a) * fanR * 0.85, cy + math.sin(a) * fanR * 0.85),
          bladePaint,
        );
      }
      canvas.drawCircle(Offset(cx, cy), 2.5, Paint()..color = fg);
    }

    // GPU label bar
    final bar = Rect.fromLTWH(
      board.left + 6,
      board.bottom - 14,
      board.width - 12,
      10,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(bar, const Radius.circular(2)),
      Paint()..color = outline.withValues(alpha: 0.5),
    );
    final tp = TextPainter(
      text: TextSpan(
        text: 'GPU',
        style: TextStyle(
          color: fg,
          fontSize: 7.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.5,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(
      canvas,
      Offset(bar.center.dx - tp.width / 2, bar.center.dy - tp.height / 2),
    );
  }

  @override
  bool shouldRepaint(covariant _GpuDiePainter old) => old.fg != fg;
}

/// Clean monotone trend sparkline for Battery % and RAM % history.
class _HistoryChartPainter extends CustomPainter {
  final List<double> battery;
  final List<double> ram;
  final Color fg;
  final Color muted;
  final Color grid;

  _HistoryChartPainter({
    required this.battery,
    required this.ram,
    required this.fg,
    required this.muted,
    required this.grid,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.5)
      ..strokeWidth = 0.8;
    for (final frac in [0.0, 0.5, 1.0]) {
      final y = size.height * frac;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    void drawSeries(List<double> values, Color color, {bool dashed = false}) {
      if (values.length < 2) return;
      final path = Path();
      for (var i = 0; i < values.length; i++) {
        final x = size.width * (i / (values.length - 1));
        final y = size.height * (1 - (values[i] / 100));
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round;

      if (!dashed) {
        canvas.drawPath(path, paint);
      } else {
        for (final metric in path.computeMetrics()) {
          var dist = 0.0;
          while (dist < metric.length) {
            final end = math.min(dist + 5, metric.length);
            canvas.drawPath(metric.extractPath(dist, end), paint);
            dist += 9;
          }
        }
      }
    }

    drawSeries(ram, muted, dashed: true);
    drawSeries(battery, fg);
  }

  @override
  bool shouldRepaint(covariant _HistoryChartPainter old) =>
      old.battery != battery || old.ram != ram || old.fg != fg;
}
