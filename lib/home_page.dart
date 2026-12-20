import 'dart:async';

import 'package:flutter/material.dart';

import 'all_clocks_page.dart';
import 'extras_page.dart';
import 'forward_page.dart';
import 'health_page.dart';
import 'schedules_page.dart';

import 'api.dart';
import 'app_update.dart';
import 'device_shell.dart';
import 'l10n.dart';
import 'native.dart';
import 'main.dart' show LanguageButton, ThemeToggleButton;
import 'support.dart';
import 'theme.dart';
import 'version.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  List<AwtrixDevice> _devices = [];
  bool _scanning = false;

  @override
  void initState() {
    super.initState();
    _load();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await showLastCrash(context); // Absturz vom letzten Lauf melden
      if (!mounted) return;
      await checkForUpdate(context); // neues Release auf GitHub?
      Future.delayed(const Duration(seconds: 2), () {
        if (mounted) maybeShowSupportSheet(context);
      });
    });
  }

  Future<void> _load() async {
    _devices = await DeviceStore.load();
    syncNativeConfig(); // native Teile (Widget, Zeitpläne …) aktuell halten
    if (mounted) setState(() {});
  }

  Future<void> _persist() async {
    await DeviceStore.save(_devices);
    await syncNativeConfig();
  }

  Future<void> _discover() async {
    setState(() => _scanning = true);
    final found = await discoverAwtrix();
    var added = 0;
    for (final d in found) {
      if (!_devices.any((x) => x.host == d.host)) {
        _devices.add(d);
        added++;
      }
    }
    await _persist();
    if (!mounted) return;
    setState(() => _scanning = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(found.isEmpty
          ? tr('discover_none')
          : added > 0
              ? trp('discover_found_new',
                  {'n': '${found.length}', 'a': '$added'})
              : trp('discover_found_known', {'n': '${found.length}'})),
    ));
  }

  Future<void> _deviceDialog({AwtrixDevice? existing}) async {
    final editing = existing != null;
    final ipC = TextEditingController(text: existing?.host ?? '');
    final nameC = TextEditingController(
        text: (editing && existing.name != existing.host) ? existing.name : '');
    final userC = TextEditingController(text: existing?.user ?? '');
    final passC = TextEditingController(text: existing?.pass ?? '');
    var showPass = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(editing ? tr('edit_clock') : tr('add_clock')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ipC,
                  autofocus: !editing,
                  decoration: InputDecoration(
                    labelText: tr('ip_or_host'),
                    hintText: '192.168.1.111',
                    filled: false,
                  ),
                ),
                TextField(
                  controller: nameC,
                  decoration: InputDecoration(
                      labelText: tr('name_optional'), filled: false),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(tr('login_hint'),
                      style: const TextStyle(fontSize: 12)),
                ),
                TextField(
                  controller: userC,
                  decoration: InputDecoration(
                      labelText: tr('user_optional'), filled: false),
                ),
                TextField(
                  controller: passC,
                  obscureText: !showPass,
                  decoration: InputDecoration(
                    labelText: tr('password_optional'),
                    filled: false,
                    suffixIcon: IconButton(
                      icon: Icon(showPass
                          ? Icons.visibility_off
                          : Icons.visibility),
                      onPressed: () => setLocal(() => showPass = !showPass),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(tr('cancel'))),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(editing ? tr('save') : tr('add'))),
          ],
        ),
      ),
    );
    if (ok != true || ipC.text.trim().isEmpty) return;
    final host = ipC.text.trim();
    final name = nameC.text.trim();
    final user = userC.text.trim();
    final pass = passC.text;
    if (editing) {
      existing.host = host;
      existing.name = name.isEmpty ? host : name;
      existing.user = user.isEmpty ? null : user;
      existing.pass = pass.isEmpty ? null : pass;
    } else {
      _devices.add(AwtrixDevice(
        host: host,
        name: name,
        user: user.isEmpty ? null : user,
        pass: pass.isEmpty ? null : pass,
      ));
    }
    await _persist();
    setState(() {});
  }

  Future<void> _broadcast() async {
    final c = TextEditingController(text: 'Hallo!');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('broadcast_title')),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(
              labelText: tr('text'),
              filled: false,
              border: const OutlineInputBorder()),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('send'))),
        ],
      ),
    );
    if (ok != true || c.text.trim().isEmpty) return;
    var n = 0;
    for (final d in _devices) {
      try {
        await AwtrixApi(d).notify(c.text.trim());
        n++;
      } catch (_) {}
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(trp('broadcast_result',
              {'n': '$n', 'total': '${_devices.length}'}))));
    }
  }

  void _showHelp() {
    showDialog<void>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('help_title')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr('help_1')),
              const SizedBox(height: 8),
              Text(tr('help_2')),
              const SizedBox(height: 8),
              Text(tr('help_3')),
              const SizedBox(height: 8),
              Text(tr('help_4')),
              const SizedBox(height: 8),
              Text(tr('help_5')),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              showSupportSheet(context);
            },
            child: Text(tr('help_projects')),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              checkForUpdate(this.context, manual: true);
            },
            child: Text(tr('upd_check')),
          ),
          FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(tr('ok'))),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: ShaderMask(
          shaderCallback: (r) => AppColors.gradient.createShader(r),
          child: const Text('Awtrix NG',
              style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 24,
                  letterSpacing: -0.5)),
        ),
        actions: [
          IconButton(
            tooltip: tr('help'),
            icon: const Icon(Icons.help_outline),
            onPressed: _showHelp,
          ),
          if (_devices.isNotEmpty)
            IconButton(
              tooltip: tr('broadcast'),
              icon: const Icon(Icons.campaign),
              onPressed: _broadcast,
            ),
          const BmcButton(),
          const LanguageButton(),
          const ThemeToggleButton(),
        ],
      ),
      body: _devices.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GradientIcon(Icons.watch, size: 88),
                    const SizedBox(height: 12),
                    const SizedBox(height: 8),
                    Text(tr('no_clock_title'),
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 6),
                    Text(
                      tr('no_clock_hint'),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 28),
                    Text(trp('version', {'v': kAppVersion}),
                        style: TextStyle(color: cs.outline, fontSize: 12)),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 96),
              children: [
                _Hero(count: _devices.length),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(children: [
                    _QuickTile(
                      icon: Icons.select_all,
                      label: tr('all_title'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                AllClocksPage(devices: _devices)),
                      ),
                    ),
                    _QuickTile(
                      icon: Icons.notifications_active_outlined,
                      label: tr('fwd_title'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                ForwardPage(devices: _devices)),
                      ),
                    ),
                    _QuickTile(
                      icon: Icons.event_repeat,
                      label: tr('sch_title'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                SchedulesPage(devices: _devices)),
                      ),
                    ),
                    _QuickTile(
                      icon: Icons.monitor_heart_outlined,
                      label: tr('hc_short'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => HealthPage(devices: _devices)),
                      ),
                    ),
                    _QuickTile(
                      icon: Icons.widgets_outlined,
                      label: tr('ext_title'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) =>
                                ExtrasPage(devices: _devices)),
                      ),
                    ),
                  ]),
                ),
                for (var i = 0; i < _devices.length; i++)
                  _DeviceCard(
                    key: ValueKey(_devices[i].host),
                    device: _devices[i],
                    onOpen: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => DeviceShell(device: _devices[i])),
                    ),
                    onEdit: () => _deviceDialog(existing: _devices[i]),
                    onDelete: () async {
                      _devices.removeAt(i);
                      await _persist();
                      setState(() {});
                    },
                  ),
                const SizedBox(height: 6),
                const BmcCard(),
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 14),
                  child: Center(
                    child: Text('Awtrix NG App · v$kAppVersion',
                        style: TextStyle(color: cs.outline, fontSize: 12)),
                  ),
                ),
              ],
            ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.small(
            heroTag: 'ip',
            onPressed: () => _deviceDialog(),
            child: const Icon(Icons.add),
          ),
          const SizedBox(width: 12),
          FloatingActionButton.extended(
            heroTag: 'scan',
            onPressed: _scanning ? null : _discover,
            icon: _scanning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.wifi_find),
            label: Text(_scanning ? tr('searching') : tr('find_clock')),
          ),
        ],
      ),
    );
  }
}

/// Verlaufs-Kopfbereich der Startseite.
class _Hero extends StatelessWidget {
  final int count;
  const _Hero({required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      decoration: BoxDecoration(
        gradient: AppColors.gradient,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: AppColors.violet.withValues(alpha: 0.30),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count',
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 40,
                      height: 1,
                      fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  tr('hero_clocks'),
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 15,
                      fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(18),
            ),
            child: const Icon(Icons.grid_view_rounded,
                color: Colors.white, size: 34),
          ),
        ],
      ),
    );
  }
}

/// Karte für eine Uhr in der Liste, mit Live-Status (online, WLAN, Laufzeit).
class _DeviceCard extends StatefulWidget {
  final AwtrixDevice device;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _DeviceCard({
    super.key,
    required this.device,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  State<_DeviceCard> createState() => _DeviceCardState();
}

class _DeviceCardState extends State<_DeviceCard> {
  Map<String, dynamic>? _st; // null = offline
  bool _loaded = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    _poll();
    _t = Timer.periodic(const Duration(seconds: 20), (_) => _poll());
  }

  @override
  void didUpdateWidget(_DeviceCard old) {
    super.didUpdateWidget(old);
    if (old.device.host != widget.device.host) _poll();
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _poll() async {
    final d = await AwtrixApi(widget.device).getDeviceQuick();
    if (mounted) {
      setState(() {
        _st = d;
        _loaded = true;
      });
    }
  }

  static String _uptime(num s) {
    final d = s ~/ 86400, h = (s % 86400) ~/ 3600, m = (s % 3600) ~/ 60;
    if (d > 0) return '${d}d ${h}h';
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  static IconData _wifiIcon(num rssi) => rssi >= -60
      ? Icons.signal_wifi_4_bar
      : rssi >= -70
          ? Icons.network_wifi_3_bar
          : rssi >= -80
              ? Icons.network_wifi_2_bar
              : Icons.network_wifi_1_bar;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final device = widget.device;
    final host =
        '${device.host}${device.port == 80 ? '' : ':${device.port}'}';
    final online = _st != null;
    final authErr = _st?['_auth'] == true;
    final dot = !_loaded
        ? cs.outline
        : authErr
            ? AppColors.amber
            : online
                ? const Color(0xFF22C55E)
                : cs.error;
    final rssi = _st?['wifiRssi'];
    final up = _st?['uptimeSeconds'];
    final ver = _st?['version'];
    final power = _st?['matrixPower'];
    final small = TextStyle(color: cs.onSurfaceVariant, fontSize: 12);

    return Card(
      child: InkWell(
        onTap: widget.onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 4, 14),
          child: Row(
            children: [
              Stack(clipBehavior: Clip.none, children: [
                const GradientIcon(Icons.watch, size: 46),
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                      border: Border.all(color: cs.surface, width: 2.5),
                    ),
                  ),
                ),
              ]),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(device.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Row(children: [
                      Icon(Icons.lan_outlined,
                          size: 14, color: cs.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(host,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: cs.onSurfaceVariant, fontSize: 13)),
                      ),
                      if (device.user != null) ...[
                        const SizedBox(width: 8),
                        Icon(Icons.lock_outline,
                            size: 14, color: cs.onSurfaceVariant),
                      ],
                    ]),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (!_loaded)
                          Text(tr('st_checking'), style: small)
                        else if (authErr)
                          Text(tr('st_auth'), style: small)
                        else if (!online)
                          Text(tr('st_offline'),
                              style: small.copyWith(color: cs.error))
                        else ...[
                          if (rssi is num)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(_wifiIcon(rssi),
                                  size: 13, color: cs.onSurfaceVariant),
                              const SizedBox(width: 3),
                              Text('$rssi dBm', style: small),
                            ]),
                          if (up is num)
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.schedule,
                                  size: 13, color: cs.onSurfaceVariant),
                              const SizedBox(width: 3),
                              Text(_uptime(up), style: small),
                            ]),
                          if (ver != null) Text('v$ver', style: small),
                          if (power == false)
                            Text(tr('st_display_off'), style: small),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<int>(
                icon: Icon(Icons.more_vert, color: cs.onSurfaceVariant),
                onSelected: (v) =>
                    v == 0 ? widget.onEdit() : widget.onDelete(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 0,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.edit_outlined),
                      title: Text(tr('edit_login')),
                    ),
                  ),
                  PopupMenuItem(
                    value: 1,
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_outline, color: cs.error),
                      title: Text(tr('remove'),
                          style: TextStyle(color: cs.error)),
                    ),
                  ),
                ],
              ),
              Icon(Icons.chevron_right, color: cs.onSurfaceVariant),
              const SizedBox(width: 6),
            ],
          ),
        ),
      ),
    );
  }
}

/// Schnellzugriff-Kachel unter dem Kopfbereich.
class _QuickTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _QuickTile(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        margin: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 2),
            child: Column(children: [
              GradientIcon(icon, size: 34),
              const SizedBox(height: 8),
              Text(label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: const TextStyle(
                      fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      ),
    );
  }
}
