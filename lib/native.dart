import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'favorites.dart';

/// Brücke zum nativen Android-Teil (Widget, Schnellkacheln, Teilen,
/// Benachrichtigungs-Weiterleitung, Zeitpläne).
///
/// Der native Teil liest seine Konfiguration aus dem SharedPreferences-Schlüssel
/// `native_cfg` (ein JSON-String, nativ: `flutter.native_cfg`).
class NativeBridge {
  static const _ch = MethodChannel('awtrix/native');

  static Future<T?> _call<T>(String m, [Object? args]) async {
    try {
      return await _ch.invokeMethod<T>(m, args);
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isListenerEnabled() async =>
      (await _call<bool>('isListenerEnabled')) ?? false;
  static Future<void> openListenerSettings() => _call('openListenerSettings');
  static Future<void> openAppSettings() => _call('openAppSettings');
  static Future<void> requestPinWidget() => _call('requestPinWidget');
  static Future<void> refresh() => _call('refresh');

  // --- Health Connect ---
  /// {status: 0 ok | 1 fehlt/Update | 2 nicht unterstützt, granted: [...],
  ///  perms: {key: permission}, bgPerm: ...}
  static Future<Map<String, dynamic>> healthStatus() async {
    final m = await _call<Map<dynamic, dynamic>>('healthStatus');
    return m == null ? {'status': 2} : m.map((k, v) => MapEntry('$k', v));
  }

  static Future<List<String>> healthRequest(List<String> keys) async {
    final l = await _call<List<dynamic>>('healthRequest', {'keys': keys});
    return (l ?? const []).map((e) => '$e').toList();
  }

  /// Aktuelle Werte der gewählten Metriken: {key: {text, time}}.
  static Future<Map<String, dynamic>> healthRead() async {
    final s = await _call<String>('healthRead');
    try {
      final m = jsonDecode(s ?? '{}');
      if (m is Map) return m.cast<String, dynamic>();
    } catch (_) {}
    return {};
  }

  static Future<int> healthSendNow() async =>
      (await _call<int>('healthSendNow')) ?? 0;
  static Future<void> openHealthConnect() => _call('openHealthConnect');

  /// Installierte Apps mit Launcher-Eintrag: [{pkg, label}].
  static Future<List<Map<String, String>>> getApps() async {
    final l = await _call<List<dynamic>>('getApps');
    if (l == null) return [];
    return l
        .whereType<Map>()
        .map((e) => {'pkg': '${e['pkg']}', 'label': '${e['label']}'})
        .toList()
      ..sort((a, b) =>
          a['label']!.toLowerCase().compareTo(b['label']!.toLowerCase()));
  }
}

/// Einstellungen der Android-Extras (Ziel-Uhr, Weiterleitung, Zeitpläne).
class ExtrasStore {
  static const _key = 'extras_cfg';

  static Future<Map<String, dynamic>> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final m = jsonDecode(p.getString(_key) ?? '{}');
      if (m is Map) return m.cast<String, dynamic>();
    } catch (_) {}
    return {};
  }

  static Future<void> save(Map<String, dynamic> cfg) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(cfg));
    await syncNativeConfig();
  }
}

/// Schreibt alles, was der native Teil braucht, nach `native_cfg` und stößt
/// Widget/Zeitpläne an. Nach jeder relevanten Änderung aufrufen.
Future<void> syncNativeConfig() async {
  final devices = await DeviceStore.load();
  final extras = await ExtrasStore.load();
  final presets = await FavStore.notifyPresets();
  final cfg = {
    'devices': devices.map((d) => d.toJson()).toList(),
    // Ziel für Widget, Kacheln und Teilen: 'all' oder Host einer Uhr.
    'target': extras['target'] ?? 'all',
    'favorites': [
      for (final p in presets.take(6))
        {'name': '${p['text'] ?? ''}', 'body': presetToBody(p)},
    ],
    'forward': extras['forward'] ?? {},
    'schedules': extras['schedules'] ?? [],
    'health': extras['health'] ?? {},
  };
  final p = await SharedPreferences.getInstance();
  await p.setString('native_cfg', jsonEncode(cfg));
  await NativeBridge.refresh();
}
