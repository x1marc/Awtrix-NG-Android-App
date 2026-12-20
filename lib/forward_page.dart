import 'package:flutter/material.dart';

import 'api.dart';
import 'l10n.dart';
import 'native.dart';
import 'widgets.dart';

/// Auswahl der Ziel-Uhr: 'all' oder Host einer Uhr.
class TargetDropdown extends StatelessWidget {
  final List<AwtrixDevice> devices;
  final String value;
  final ValueChanged<String> onChanged;
  const TargetDropdown(
      {super.key,
      required this.devices,
      required this.value,
      required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final hosts = devices.map((d) => d.host).toSet();
    final v = (value == 'all' || hosts.contains(value)) ? value : 'all';
    return DropdownButton<String>(
      isExpanded: true,
      value: v,
      borderRadius: BorderRadius.circular(14),
      items: [
        DropdownMenuItem(value: 'all', child: Text(tr('target_all'))),
        for (final d in devices)
          DropdownMenuItem(value: d.host, child: Text(d.name)),
      ],
      onChanged: (x) {
        if (x != null) onChanged(x);
      },
    );
  }
}

/// Handy-Benachrichtigungen an die Uhr weiterleiten.
class ForwardPage extends StatefulWidget {
  final List<AwtrixDevice> devices;
  const ForwardPage({super.key, required this.devices});

  @override
  State<ForwardPage> createState() => _ForwardPageState();
}

class _ForwardPageState extends State<ForwardPage>
    with WidgetsBindingObserver {
  Map<String, dynamic> _cfg = {};
  Map<String, dynamic> get _fw =>
      (_cfg['forward'] as Map?)?.cast<String, dynamic>() ?? {};
  bool _granted = false;
  List<Map<String, String>> _apps = [];
  bool _loadingApps = true;
  String _q = '';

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
    // Nach Rückkehr aus den Android-Einstellungen Berechtigung neu prüfen.
    if (s == AppLifecycleState.resumed) _checkPerm();
  }

  Future<void> _checkPerm() async {
    final g = await NativeBridge.isListenerEnabled();
    if (mounted) setState(() => _granted = g);
  }

  Future<void> _init() async {
    _cfg = await ExtrasStore.load();
    await _checkPerm();
    if (mounted) setState(() {});
    final apps = await NativeBridge.getApps();
    if (mounted) {
      setState(() {
        _apps = apps;
        _loadingApps = false;
      });
    }
  }

  Future<void> _set(String k, dynamic v) async {
    final fw = Map<String, dynamic>.from(_fw)..[k] = v;
    setState(() => _cfg['forward'] = fw);
    await ExtrasStore.save(_cfg);
  }

  List<String> get _sel =>
      ((_fw['apps'] as List?) ?? const []).map((e) => '$e').toList();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = _fw['enabled'] == true;
    final sel = _sel;
    final apps = _apps
        .where((a) =>
            _q.isEmpty ||
            a['label']!.toLowerCase().contains(_q.toLowerCase()) ||
            a['pkg']!.toLowerCase().contains(_q.toLowerCase()))
        .toList()
      // gewählte Apps nach oben
      ..sort((a, b) {
        final sa = sel.contains(a['pkg']) ? 0 : 1;
        final sb = sel.contains(b['pkg']) ? 0 : 1;
        return sa != sb
            ? sa - sb
            : a['label']!.toLowerCase().compareTo(b['label']!.toLowerCase());
      });

    return Scaffold(
      appBar: AppBar(title: Text(tr('fwd_title'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SectionCard(
            title: tr('fwd_perm'),
            icon: Icons.verified_user_outlined,
            children: [
              Row(children: [
                Icon(_granted ? Icons.check_circle : Icons.error_outline,
                    color: _granted ? Colors.green : cs.error),
                const SizedBox(width: 8),
                Expanded(
                    child: Text(
                        _granted ? tr('fwd_granted') : tr('fwd_not_granted'))),
              ]),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: NativeBridge.openListenerSettings,
                icon: const Icon(Icons.settings),
                label: Text(tr('fwd_open_settings')),
              ),
              const SizedBox(height: 8),
              Text(tr('fwd_restricted_hint'),
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
              TextButton(
                onPressed: NativeBridge.openAppSettings,
                child: Text(tr('fwd_app_info')),
              ),
            ],
          ),
          SectionCard(
            title: tr('fwd_options'),
            icon: Icons.tune,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('fwd_enable')),
                value: enabled,
                onChanged: (v) => _set('enabled', v),
              ),
              Text(tr('target_clock')),
              TargetDropdown(
                devices: widget.devices,
                value: '${_fw['target'] ?? 'all'}',
                onChanged: (v) => _set('target', v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('fwd_show_app')),
                value: _fw['showApp'] != false,
                onChanged: (v) => _set('showApp', v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(tr('fwd_show_text')),
                subtitle: Text(tr('fwd_show_text_sub')),
                value: _fw['showText'] != false,
                onChanged: (v) => _set('showText', v),
              ),
              Text(tr('fwd_icon')),
              const SizedBox(height: 6),
              PlainField(
                fieldKey: const ValueKey('fwdIcon'),
                initialValue: '${_fw['icon'] ?? ''}',
                hint: tr('fwd_icon_hint'),
                onChanged: (v) => _set('icon', v.trim()),
              ),
              const SizedBox(height: 10),
              Row(children: [
                Text(tr('fwd_duration')),
                Expanded(
                  child: Slider(
                    value: ((_fw['durationS'] as num?) ?? 8)
                        .toDouble()
                        .clamp(3, 30),
                    min: 3,
                    max: 30,
                    divisions: 27,
                    label: '${(_fw['durationS'] as num?) ?? 8} s',
                    onChanged: (v) => _set('durationS', v.round()),
                  ),
                ),
                Text('${(_fw['durationS'] as num?) ?? 8} s'),
              ]),
            ],
          ),
          SectionCard(
            title: trp('fwd_apps', {'n': '${sel.length}'}),
            icon: Icons.apps,
            children: [
              PlainField(
                hint: tr('search'),
                onChanged: (v) => setState(() => _q = v.trim()),
              ),
              const SizedBox(height: 6),
              if (_loadingApps)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                for (final a in apps)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: sel.contains(a['pkg']),
                    title: Text(a['label']!),
                    subtitle: Text(a['pkg']!,
                        style: const TextStyle(fontSize: 11)),
                    onChanged: (v) {
                      final l = List<String>.from(sel);
                      v == true ? l.add(a['pkg']!) : l.remove(a['pkg']);
                      _set('apps', l);
                    },
                  ),
            ],
          ),
        ],
      ),
    );
  }
}
