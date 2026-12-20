import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api.dart';
import 'l10n.dart';
import 'theme.dart';
import 'widgets.dart';

/// Firmware-Update: aktuelle Version der Uhr vs. neuestes GitHub-Release,
/// Download des passenden Images und Upload per POST /update.
class FirmwarePage extends StatefulWidget {
  final AwtrixDevice device;
  const FirmwarePage({super.key, required this.device});

  @override
  State<FirmwarePage> createState() => _FirmwarePageState();
}

class _FirmwarePageState extends State<FirmwarePage> {
  late final AwtrixApi api = AwtrixApi(widget.device);
  String? _current; // Version auf der Uhr
  String? _image; // updateImage der Uhr (Dateiname des passenden Images)
  String? _latest; // neuestes Release-Tag
  String? _notes;
  List<Map<String, dynamic>> _assets = [];
  String? _asset; // gewähltes Asset
  bool _loading = true;
  bool _busy = false;
  String _status = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  static String _norm(String v) => v.trim().replaceFirst(RegExp(r'^[vV]'), '');

  /// true, wenn a < b (Versionen wie 1.2.10).
  static bool _older(String a, String b) {
    final pa = _norm(a).split(RegExp(r'[.\-+]')).map(int.tryParse).toList();
    final pb = _norm(b).split(RegExp(r'[.\-+]')).map(int.tryParse).toList();
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? (pa[i] ?? 0) : 0;
      final y = i < pb.length ? (pb[i] ?? 0) : 0;
      if (x != y) return x < y;
    }
    return false;
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final d = await api.getDeviceQuick();
      if (d != null) {
        _current = d['version']?.toString();
        final img = d['updateImage']?.toString();
        _image = (img == null || img.isEmpty) ? null : img;
      }
      final r = await http
          .get(Uri.parse(
              'https://api.github.com/repos/Blueforcer/awtrix-ng/releases/latest'))
          .timeout(const Duration(seconds: 15));
      if (r.statusCode == 200) {
        final j = jsonDecode(r.body) as Map;
        _latest = '${j['tag_name'] ?? ''}';
        _notes = '${j['body'] ?? ''}';
        _assets = ((j['assets'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => e.cast<String, dynamic>())
            .where((e) {
          final n = '${e['name']}';
          // nur OTA-fähige Images (keine usb-*.bin/zip)
          return !n.startsWith('usb') &&
              (n.endsWith('.bin') || n.endsWith('.awup'));
        }).toList();
        _asset = _guessAsset();
      } else {
        _error = trp('rejected', {'code': '${r.statusCode}'});
      }
    } catch (_) {
      _error = tr('fw_no_github');
    }
    if (mounted) setState(() => _loading = false);
  }

  String? _guessAsset() {
    final names = _assets.map((e) => '${e['name']}').toList();
    if (_image != null) {
      for (final n in names) {
        if (n == _image || n.contains(_image!) || _image!.contains(n)) return n;
      }
    }
    // Standard: ESP32 (Ulanzi TC001)
    if (names.contains('firmware-awtrix-ng.bin')) {
      return 'firmware-awtrix-ng.bin';
    }
    return names.isEmpty ? null : names.first;
  }

  Future<void> _install() async {
    final a = _assets.firstWhere((e) => e['name'] == _asset,
        orElse: () => <String, dynamic>{});
    if (a.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('fw_install')),
        content: Text(trp('fw_confirm', {
          'file': '${a['name']}',
          'ver': _latest ?? '',
          'clock': widget.device.name,
        })),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('fw_install'))),
        ],
      ),
    );
    if (ok != true) return;
    setState(() {
      _busy = true;
      _status = tr('fw_downloading');
    });
    try {
      final r = await http
          .get(Uri.parse('${a['browser_download_url']}'))
          .timeout(const Duration(minutes: 3));
      if (r.statusCode != 200 || r.bodyBytes.isEmpty) {
        throw Exception('download ${r.statusCode}');
      }
      if (!mounted) return;
      setState(() => _status = tr('fw_uploading'));
      final u = await api.uploadFirmware('${a['name']}', r.bodyBytes);
      if (!mounted) return;
      if (u.statusCode >= 200 && u.statusCode < 300) {
        setState(() => _status = tr('fw_done'));
      } else {
        var reason = '';
        try {
          final j = jsonDecode(u.body);
          if (j is Map) reason = '${j['error'] ?? j['message'] ?? ''}';
        } catch (_) {}
        setState(() => _status = trp('fw_failed',
            {'code': '${u.statusCode}', 'reason': reason}));
      }
    } catch (_) {
      if (mounted) setState(() => _status = tr('fw_error'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final newer = _current != null &&
        _latest != null &&
        _latest!.isNotEmpty &&
        _older(_current!, _latest!);
    return Scaffold(
      appBar: AppBar(title: Text(tr('fw_title'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _assets.isEmpty
              ? ErrorRetry(message: _error!, onRetry: _load)
              : ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    SectionCard(
                      title: tr('fw_versions'),
                      icon: Icons.memory,
                      children: [
                        _row(tr('fw_on_clock'), _current ?? '–'),
                        _row(tr('fw_latest'), _latest ?? '–'),
                        const SizedBox(height: 10),
                        Row(children: [
                          Icon(
                              newer
                                  ? Icons.system_update
                                  : Icons.check_circle_outline,
                              color: newer ? AppColors.amber : Colors.green),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _current == null
                                  ? tr('notReachable')
                                  : newer
                                      ? tr('fw_update_available')
                                      : tr('fw_up_to_date'),
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ]),
                      ],
                    ),
                    SectionCard(
                      title: tr('fw_image'),
                      icon: Icons.inventory_2_outlined,
                      children: [
                        Text(tr('fw_image_hint'),
                            style: TextStyle(
                                color: cs.onSurfaceVariant, fontSize: 13)),
                        const SizedBox(height: 8),
                        for (final a in _assets)
                          RadioListTile<String>(
                            contentPadding: EdgeInsets.zero,
                            value: '${a['name']}',
                            groupValue: _asset,
                            onChanged: _busy
                                ? null
                                : (v) => setState(() => _asset = v),
                            title: Text('${a['name']}',
                                style: const TextStyle(fontSize: 14)),
                            subtitle: Text(_assetHint('${a['name']}')),
                          ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed:
                              (_busy || _asset == null) ? null : _install,
                          icon: const Icon(Icons.system_update_alt),
                          label: Text(tr('fw_install')),
                        ),
                        if (_busy) ...[
                          const SizedBox(height: 12),
                          const LinearProgressIndicator(),
                        ],
                        if (_status.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(_status),
                        ],
                      ],
                    ),
                    if ((_notes ?? '').isNotEmpty)
                      SectionCard(
                        title: tr('fw_notes'),
                        icon: Icons.notes,
                        children: [
                          Text(
                            _notes!.length > 3000
                                ? '${_notes!.substring(0, 3000)} …'
                                : _notes!,
                            style: const TextStyle(fontSize: 13),
                          ),
                        ],
                      ),
                  ],
                ),
    );
  }

  String _assetHint(String n) {
    if (n.endsWith('.awup')) return 'Ulanzi TC002';
    if (n.contains('s3-octal')) return 'ESP32-S3 (Octal-PSRAM)';
    if (n.contains('s3-quad')) return 'ESP32-S3 (Quad-PSRAM)';
    if (n == 'firmware-awtrix-ng.bin') return 'ESP32 · Ulanzi TC001';
    return '';
  }

  Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(k)),
          Text(v, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );
}
