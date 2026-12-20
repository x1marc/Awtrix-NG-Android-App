import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'l10n.dart';
import 'version.dart';

const _repo = 'x1marc/Awtrix-NG-Android-App';
const _ch = MethodChannel('awtrix/native');
const _skipKey = 'update_skip';

class _Release {
  final String version; // ohne "v"
  final String notes;
  final String apkUrl;
  final int size;
  _Release(this.version, this.notes, this.apkUrl, this.size);
}

/// true, wenn a < b (3.1.52 < 3.1.53).
bool _older(String a, String b) {
  List<int> p(String v) => v
      .replaceFirst(RegExp(r'^[vV]'), '')
      .split(RegExp(r'[.\-+]'))
      .map((e) => int.tryParse(e) ?? 0)
      .toList();
  final x = p(a), y = p(b);
  for (var i = 0; i < 3; i++) {
    final m = i < x.length ? x[i] : 0, n = i < y.length ? y[i] : 0;
    if (m != n) return m < n;
  }
  return false;
}

Future<_Release?> _latest() async {
  final r = await http
      .get(Uri.parse('https://api.github.com/repos/$_repo/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json'})
      .timeout(const Duration(seconds: 12));
  if (r.statusCode != 200) return null;
  final j = jsonDecode(r.body) as Map;
  final assets = ((j['assets'] as List?) ?? const []).whereType<Map>();
  final apk = assets.firstWhere(
      (a) => '${a['name']}'.endsWith('.apk'),
      orElse: () => const {});
  if (apk.isEmpty) return null;
  return _Release(
    '${j['tag_name'] ?? ''}'.replaceFirst(RegExp(r'^[vV]'), ''),
    '${j['body'] ?? ''}',
    '${apk['browser_download_url']}',
    (apk['size'] as num?)?.toInt() ?? 0,
  );
}

/// Prüft auf ein neues Release. [manual] = vom Nutzer ausgelöst (zeigt auch
/// „aktuell“/Fehler an und ignoriert „Version überspringen“).
Future<void> checkForUpdate(BuildContext context, {bool manual = false}) async {
  if (kAppVersion.contains('dev')) {
    if (manual && context.mounted) _snack(context, tr('upd_dev_build'));
    return;
  }
  _Release? found;
  try {
    found = await _latest();
  } catch (_) {}
  if (!context.mounted) return;
  if (found == null) {
    if (manual) _snack(context, tr('upd_check_failed'));
    return;
  }
  final rel = found;
  if (!_older(kAppVersion, rel.version)) {
    if (manual) _snack(context, trp('upd_up_to_date', {'v': kAppVersion}));
    return;
  }
  final p = await SharedPreferences.getInstance();
  if (!manual && p.getString(_skipKey) == rel.version) return;
  if (!context.mounted) return;

  final notes = rel.notes.trim();
  final choice = await showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      icon: const Icon(Icons.system_update, size: 36),
      title: Text(tr('upd_title')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(trp('upd_text', {'old': kAppVersion, 'new': rel.version})),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(notes.length > 1500 ? '${notes.substring(0, 1500)} …' : notes,
                  style: const TextStyle(fontSize: 13)),
            ],
          ],
        ),
      ),
      actions: [
        if (!manual)
          TextButton(
              onPressed: () => Navigator.pop(context, 'skip'),
              child: Text(tr('upd_skip'))),
        TextButton(
            onPressed: () => Navigator.pop(context, 'later'),
            child: Text(tr('upd_later'))),
        FilledButton(
            onPressed: () => Navigator.pop(context, 'install'),
            child: Text(tr('upd_install'))),
      ],
    ),
  );
  if (choice == 'skip') await p.setString(_skipKey, rel.version);
  if (choice == 'install' && context.mounted) {
    await _downloadAndInstall(context, rel);
  }
}

Future<void> _downloadAndInstall(BuildContext context, _Release rel) async {
  // Erlaubnis „Unbekannte Apps installieren“ für diese App
  final can = await _ch.invokeMethod<bool>('canInstall') ?? true;
  if (!can) {
    if (!context.mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('upd_perm_title')),
        content: Text(tr('upd_perm_text')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('upd_perm_open'))),
        ],
      ),
    );
    if (ok == true) await _ch.invokeMethod('openInstallSettings');
    return; // nach Rückkehr erneut „Installieren“ tippen
  }
  if (!context.mounted) return;

  final progress = ValueNotifier<double?>(null);
  var cancelled = false;
  final client = http.Client();
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => AlertDialog(
      title: Text(trp('upd_downloading', {'v': rel.version})),
      content: ValueListenableBuilder<double?>(
        valueListenable: progress,
        builder: (_, v, __) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: v),
            const SizedBox(height: 8),
            Text(v == null ? '…' : '${(v * 100).round()} %'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            cancelled = true;
            client.close();
            Navigator.pop(context);
          },
          child: Text(tr('cancel')),
        ),
      ],
    ),
  );

  try {
    final dir = await _ch.invokeMethod<String>('updateDir');
    final file = File('$dir/awtrix-ng-${rel.version}.apk');
    final resp = await client.send(http.Request('GET', Uri.parse(rel.apkUrl)));
    if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
    final total = resp.contentLength ?? rel.size;
    final sink = file.openWrite();
    var got = 0;
    await for (final chunk in resp.stream) {
      sink.add(chunk);
      got += chunk.length;
      if (total > 0) progress.value = got / total;
    }
    await sink.close();
    if (cancelled) return;
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
    await _ch.invokeMethod('installApk', {'path': file.path});
  } catch (_) {
    if (cancelled) return;
    if (context.mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      _snack(context, tr('upd_failed'));
    }
  } finally {
    client.close();
  }
}

void _snack(BuildContext context, String m) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
}

/// Zeigt einen beim letzten Lauf aufgezeichneten Absturz (zum Kopieren).
Future<void> showLastCrash(BuildContext context) async {
  String? txt;
  try {
    txt = await _ch.invokeMethod<String>('lastCrash');
  } catch (_) {}
  if (txt == null || txt.isEmpty || !context.mounted) return;
  final full = 'Awtrix NG App $kAppVersion\n$txt';
  await showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      icon: const Icon(Icons.bug_report_outlined, size: 36),
      title: Text(tr('crash_title')),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('crash_text')),
              const SizedBox(height: 10),
              SelectableText(
                full.length > 4000 ? full.substring(0, 4000) : full,
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: full));
            if (context.mounted) Navigator.pop(context);
          },
          child: Text(tr('crash_copy')),
        ),
        FilledButton(
            onPressed: () => Navigator.pop(context),
            child: Text(tr('ok'))),
      ],
    ),
  );
}
