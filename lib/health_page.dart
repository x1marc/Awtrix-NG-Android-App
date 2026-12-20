import 'package:flutter/material.dart';

import 'api.dart';
import 'forward_page.dart' show TargetDropdown;
import 'l10n.dart';
import 'native.dart';
import 'widgets.dart';

/// Gesundheitswerte aus Health Connect (Blutzucker, Puls, Schritte …)
/// auswählen und regelmäßig als eigene Apps an die Uhr schicken.
class HealthPage extends StatefulWidget {
  final List<AwtrixDevice> devices;
  const HealthPage({super.key, required this.devices});

  @override
  State<HealthPage> createState() => _HealthPageState();
}

class _HealthPageState extends State<HealthPage> with WidgetsBindingObserver {
  static const keys = [
    'glucose', 'heart_rate', 'resting_hr', 'steps', 'calories',
    'weight', 'blood_pressure', 'spo2', 'temperature', 'sleep',
  ];
  static const icons = {
    'glucose': Icons.bloodtype_outlined,
    'heart_rate': Icons.favorite_border,
    'resting_hr': Icons.monitor_heart_outlined,
    'steps': Icons.directions_walk,
    'calories': Icons.local_fire_department_outlined,
    'weight': Icons.monitor_weight_outlined,
    'blood_pressure': Icons.speed,
    'spo2': Icons.air,
    'temperature': Icons.thermostat,
    'sleep': Icons.bedtime_outlined,
  };

  Map<String, dynamic> _cfg = {};
  Map<String, dynamic> get _h =>
      (_cfg['health'] as Map?)?.cast<String, dynamic>() ?? {};
  Map<String, dynamic> get _metrics =>
      (_h['metrics'] as Map?)?.cast<String, dynamic>() ?? {};
  int _status = -1; // -1 = lädt
  Set<String> _granted = {};
  Map<String, String> _perms = {};
  String _bgPerm = '';
  Map<String, dynamic> _values = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _init();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _init() async {
    _cfg = await ExtrasStore.load();
    await _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final st = await NativeBridge.healthStatus();
    if (!mounted) return;
    setState(() {
      _status = (st['status'] as num?)?.toInt() ?? 2;
      _granted =
          ((st['granted'] as List?) ?? const []).map((e) => '$e').toSet();
      _perms = ((st['perms'] as Map?) ?? const {})
          .map((k, v) => MapEntry('$k', '$v'));
      _bgPerm = '${st['bgPerm'] ?? ''}';
    });
    if (_status == 0) _readValues();
  }

  Future<void> _readValues() async {
    final v = await NativeBridge.healthRead();
    if (mounted) setState(() => _values = v);
  }

  bool _on(String k) => (_metrics[k] as Map?)?['on'] == true;
  bool _hasPerm(String k) => _granted.contains(_perms[k]);
  List<String> get _selected => keys.where(_on).toList();

  Future<void> _save() async {
    await ExtrasStore.save(_cfg);
  }

  void _setH(String k, dynamic v) {
    final h = Map<String, dynamic>.from(_h)..[k] = v;
    setState(() => _cfg['health'] = h);
  }

  void _setMetric(String key, String field, dynamic v) {
    final m = Map<String, dynamic>.from(_metrics);
    final one = Map<String, dynamic>.from((m[key] as Map?) ?? {})..[field] = v;
    m[key] = one;
    _setH('metrics', m);
  }

  Future<void> _request() async {
    final sel = _selected;
    if (sel.isEmpty) {
      snack(context, tr('hc_select_first'));
      return;
    }
    final g = await NativeBridge.healthRequest(sel);
    if (!mounted) return;
    setState(() => _granted = g.toSet());
    _readValues();
  }

  Future<void> _sendNow() async {
    setState(() => _busy = true);
    await _save();
    final n = await NativeBridge.healthSendNow();
    if (!mounted) return;
    setState(() => _busy = false);
    snack(context, trp('hc_sent', {'n': '$n'}));
    _readValues();
  }

  String _age(dynamic ms) {
    if (ms is! num) return '';
    final d = DateTime.now()
        .difference(DateTime.fromMillisecondsSinceEpoch(ms.toInt()));
    if (d.inMinutes < 1) return tr('hc_now');
    if (d.inMinutes < 60) return trp('hc_min_ago', {'n': '${d.inMinutes}'});
    if (d.inHours < 48) return trp('hc_h_ago', {'n': '${d.inHours}'});
    return trp('hc_d_ago', {'n': '${d.inDays}'});
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final small = TextStyle(color: cs.onSurfaceVariant, fontSize: 13);
    final missing = _selected.where((k) => !_hasPerm(k)).toList();
    final bgOk = _granted.contains(_bgPerm);

    return Scaffold(
      appBar: AppBar(title: Text(tr('hc_title'))),
      body: _status == -1
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (_busy) const LinearProgressIndicator(minHeight: 2),
                SectionCard(
                  title: 'Health Connect',
                  icon: Icons.health_and_safety_outlined,
                  children: [
                    if (_status == 2)
                      Text(tr('hc_unsupported'))
                    else if (_status == 1) ...[
                      Text(tr('hc_install')),
                      const SizedBox(height: 8),
                      FilledButton.icon(
                        onPressed: NativeBridge.openHealthConnect,
                        icon: const Icon(Icons.download),
                        label: Text(tr('hc_install_btn')),
                      ),
                    ] else ...[
                      Text(tr('hc_intro'), style: small),
                      const SizedBox(height: 10),
                      Row(children: [
                        Icon(
                            missing.isEmpty && _selected.isNotEmpty
                                ? Icons.check_circle
                                : Icons.error_outline,
                            color: missing.isEmpty && _selected.isNotEmpty
                                ? Colors.green
                                : cs.error),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(_selected.isEmpty
                              ? tr('hc_select_first')
                              : missing.isEmpty
                                  ? tr('hc_perm_ok')
                                  : trp('hc_perm_missing',
                                      {'n': '${missing.length}'})),
                        ),
                      ]),
                      const SizedBox(height: 4),
                      Row(children: [
                        Icon(bgOk ? Icons.check_circle : Icons.info_outline,
                            color: bgOk ? Colors.green : cs.tertiary),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(
                                bgOk ? tr('hc_bg_ok') : tr('hc_bg_missing'),
                                style: small)),
                      ]),
                      const SizedBox(height: 10),
                      Row(children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _request,
                            icon: const Icon(Icons.lock_open),
                            label: Text(tr('hc_grant')),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.outlined(
                          tooltip: tr('hc_manage'),
                          onPressed: NativeBridge.openHealthConnect,
                          icon: const Icon(Icons.settings),
                        ),
                      ]),
                    ],
                  ],
                ),
                if (_status == 0) ...[
                  SectionCard(
                    title: tr('hc_values'),
                    icon: Icons.checklist,
                    children: [
                      for (final k in keys) ...[
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          secondary: Icon(icons[k]),
                          title: Text(tr('hc_m_$k')),
                          subtitle: Text(
                            !_on(k)
                                ? tr('hc_off')
                                : !_hasPerm(k)
                                    ? tr('hc_no_perm')
                                    : _values[k] == null
                                        ? tr('hc_no_data')
                                        : '${(_values[k] as Map)['text']} · ${_age((_values[k] as Map)['time'])}',
                            style: small,
                          ),
                          value: _on(k),
                          onChanged: (v) async {
                            _setMetric(k, 'on', v);
                            await _save();
                            // abgewählte Werte von der Uhr entfernen / neue senden
                            await NativeBridge.healthSendNow();
                            _readValues();
                          },
                        ),
                        if (_on(k))
                          Padding(
                            padding: const EdgeInsets.only(left: 56, bottom: 8),
                            child: PlainField(
                              fieldKey: ValueKey('hcicon_$k'),
                              initialValue:
                                  '${(_metrics[k] as Map?)?['icon'] ?? ''}',
                              hint: tr('hc_icon_hint'),
                              onChanged: (v) {
                                _setMetric(k, 'icon', v.trim());
                                _save();
                              },
                            ),
                          ),
                      ],
                    ],
                  ),
                  if (_on('glucose'))
                    SectionCard(
                      title: tr('hc_m_glucose'),
                      icon: Icons.bloodtype_outlined,
                      children: [
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(value: 'mgdl', label: Text('mg/dl')),
                            ButtonSegment(value: 'mmol', label: Text('mmol/l')),
                          ],
                          selected: {
                            _h['glucoseUnit'] == 'mmol' ? 'mmol' : 'mgdl'
                          },
                          onSelectionChanged: (s) {
                            _setH('glucoseUnit', s.first);
                            _save();
                          },
                        ),
                        const SizedBox(height: 10),
                        Text(tr('hc_range'), style: small),
                        RangeSlider(
                          values: RangeValues(
                            ((_h['low'] as num?) ?? 70).toDouble(),
                            ((_h['high'] as num?) ?? 180).toDouble(),
                          ),
                          min: 40,
                          max: 300,
                          divisions: 52,
                          labels: RangeLabels(
                              '${((_h['low'] as num?) ?? 70).round()}',
                              '${((_h['high'] as num?) ?? 180).round()}'),
                          onChanged: (r) {
                            _setH('low', r.start.round());
                            _setH('high', r.end.round());
                          },
                          onChangeEnd: (_) => _save(),
                        ),
                        Text(
                            trp('hc_range_hint', {
                              'low': '${((_h['low'] as num?) ?? 70).round()}',
                              'high': '${((_h['high'] as num?) ?? 180).round()}'
                            }),
                            style: small),
                      ],
                    ),
                  SectionCard(
                    title: tr('hc_sending'),
                    icon: Icons.send_outlined,
                    children: [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(tr('hc_enable')),
                        subtitle: Text(tr('hc_enable_sub'), style: small),
                        value: _h['enabled'] == true,
                        onChanged: (v) async {
                          _setH('enabled', v);
                          await _save();
                          await NativeBridge.healthSendNow();
                        },
                      ),
                      Text(tr('target_clock')),
                      TargetDropdown(
                        devices: widget.devices,
                        value: '${_h['target'] ?? 'all'}',
                        onChanged: (v) {
                          _setH('target', v);
                          _save();
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Text(tr('hc_interval')),
                        Expanded(
                          child: Slider(
                            value: ((_h['intervalMin'] as num?) ?? 15)
                                .toDouble()
                                .clamp(5, 60),
                            min: 5,
                            max: 60,
                            divisions: 11,
                            label: '${(_h['intervalMin'] as num?) ?? 15} min',
                            onChanged: (v) => _setH('intervalMin', v.round()),
                            onChangeEnd: (_) => _save(),
                          ),
                        ),
                        Text('${(_h['intervalMin'] as num?) ?? 15} min'),
                      ]),
                      Text(tr('hc_interval_hint'), style: small),
                      const SizedBox(height: 10),
                      FilledButton.icon(
                        onPressed: _busy || _h['enabled'] != true
                            ? null
                            : _sendNow,
                        icon: const Icon(Icons.send),
                        label: Text(tr('hc_send_now')),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                    child: Text(tr('hc_privacy'), style: small),
                  ),
                ],
              ],
            ),
    );
  }
}
