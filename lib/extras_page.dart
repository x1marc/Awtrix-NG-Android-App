import 'package:flutter/material.dart';

import 'api.dart';
import 'forward_page.dart';
import 'health_page.dart';
import 'l10n.dart';
import 'native.dart';
import 'schedules_page.dart';
import 'widgets.dart';

/// Android-Extras: Home-Screen-Widget, Schnellkacheln, Teilen an die Uhr.
class ExtrasPage extends StatefulWidget {
  final List<AwtrixDevice> devices;
  const ExtrasPage({super.key, required this.devices});

  @override
  State<ExtrasPage> createState() => _ExtrasPageState();
}

class _ExtrasPageState extends State<ExtrasPage> {
  Map<String, dynamic> _cfg = {};

  @override
  void initState() {
    super.initState();
    ExtrasStore.load().then((c) {
      if (mounted) setState(() => _cfg = c);
    });
  }

  Widget _p(String key) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(tr(key),
          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('ext_title'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SectionCard(
            title: tr('target_clock'),
            icon: Icons.watch,
            children: [
              _p('ext_target_hint'),
              TargetDropdown(
                devices: widget.devices,
                value: '${_cfg['target'] ?? 'all'}',
                onChanged: (v) async {
                  setState(() => _cfg['target'] = v);
                  await ExtrasStore.save(_cfg);
                },
              ),
            ],
          ),
          SectionCard(
            title: tr('ext_widget'),
            icon: Icons.widgets_outlined,
            children: [
              _p('ext_widget_hint'),
              FilledButton.icon(
                onPressed: NativeBridge.requestPinWidget,
                icon: const Icon(Icons.add_to_home_screen),
                label: Text(tr('ext_widget_add')),
              ),
            ],
          ),
          SectionCard(
            title: tr('ext_tiles'),
            icon: Icons.toggle_on_outlined,
            children: [_p('ext_tiles_hint')],
          ),
          SectionCard(
            title: tr('ext_share'),
            icon: Icons.share_outlined,
            children: [_p('ext_share_hint')],
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text(tr('fwd_title')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ForwardPage(devices: widget.devices)),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.monitor_heart_outlined),
              title: Text(tr('hc_title')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => HealthPage(devices: widget.devices)),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_repeat),
              title: Text(tr('sch_title')),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => SchedulesPage(devices: widget.devices)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
