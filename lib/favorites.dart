import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'native.dart';

/// Persistente Favoriten: Moodlight-Farben (Hex) und Benachrichtigungs-Vorlagen.
class FavStore {
  static const _moodKey = 'fav_moodlight';
  static const _notifyKey = 'fav_notify';

  static Future<List<String>> moodColors() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_moodKey) ?? <String>[];
  }

  static Future<void> setMoodColors(List<String> hex) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_moodKey, hex);
  }

  static Future<List<String>> addMoodColor(String hex) async {
    final list = await moodColors();
    if (!list.contains(hex)) {
      list.insert(0, hex);
      while (list.length > 12) {
        list.removeLast();
      }
      await setMoodColors(list);
    }
    return list;
  }

  static Future<List<Map<String, dynamic>>> notifyPresets() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getStringList(_notifyKey) ?? <String>[];
    final out = <Map<String, dynamic>>[];
    for (final e in s) {
      try {
        final m = jsonDecode(e);
        if (m is Map) out.add(m.cast<String, dynamic>());
      } catch (_) {}
    }
    return out;
  }

  static Future<void> setNotifyPresets(List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_notifyKey, list.map(jsonEncode).toList());
    await syncNativeConfig(); // Widget/Kachel-Favoriten aktualisieren
  }

  static Future<List<Map<String, dynamic>>> addNotifyPreset(
      Map<String, dynamic> preset) async {
    final list = await notifyPresets();
    list.insert(0, preset);
    while (list.length > 20) {
      list.removeLast();
    }
    await setNotifyPresets(list);
    return list;
  }

  static Future<List<Map<String, dynamic>>> removeNotifyPreset(int i) async {
    final list = await notifyPresets();
    if (i >= 0 && i < list.length) list.removeAt(i);
    await setNotifyPresets(list);
    return list;
  }
}

/// Baut aus einer gespeicherten Vorlage (UI-Zustand der Benachrichtigungs-
/// Seite) den API-Body für POST /notifications.
Map<String, dynamic> presetToBody(Map<String, dynamic> p) {
  String s(String k) => (p[k] ?? '').toString().trim();
  double n(String k, double d) => (p[k] as num?)?.toDouble() ?? d;
  final duration = n('duration', 0);
  final progress = n('progress', -1);
  final scroll = n('scroll', 100);
  final b = <String, dynamic>{
    'text': (p['text'] ?? '').toString(),
    'stack': p['stack'] != false,
    if (s('icon').isNotEmpty) 'icon': s('icon'),
    if (duration > 0) 'durationMs': (duration * 1000).round(),
    if (p['hold'] == true) 'hold': true,
    if (p['wakeup'] == true) 'wakeup': true,
    if (p['blink'] == true) 'textBlinkMs': 800,
    if (p['fade'] == true) 'textFadeMs': 800,
    if (progress >= 0) 'progress': progress.round(),
    if (s('sound').isNotEmpty) 'soundRtttl': s('sound'),
  };
  if (p['rainbow'] == true) {
    b['textColor'] = 'palette';
    b['palette'] = 'rainbow';
    b['paletteBlend'] = true;
  } else if (p['color'] is List && (p['color'] as List).length == 3) {
    b['textColor'] =
        (p['color'] as List).map((e) => (e as num).toInt()).toList();
  }
  if (scroll != 100) b['scroll'] = {'speed': scroll.round()};
  return b;
}
