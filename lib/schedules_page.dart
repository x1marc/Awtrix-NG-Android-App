import 'package:flutter/material.dart';

import 'api.dart';
import 'color_picker.dart';
import 'favorites.dart';
import 'forward_page.dart' show TargetDropdown;
import 'l10n.dart';
import 'native.dart';
import 'widgets.dart';

/// Aktionen eines Zeitplans (Schlüssel werden auch nativ ausgewertet).
const kSchedActions = [
  'power_on',
  'power_off',
  'brightness',
  'text',
  'favorite',
  'moodlight',
  'moodlight_off',
  'next_app',
];

/// Zeitpläne: zur Uhrzeit X an Wochentagen Y eine Aktion ausführen.
/// Ausgeführt vom Handy (AlarmManager), solange es im WLAN der Uhr ist.
class SchedulesPage extends StatefulWidget {
  final List<AwtrixDevice> devices;
  const SchedulesPage({super.key, required this.devices});

  @override
  State<SchedulesPage> createState() => _SchedulesPageState();
}

class _SchedulesPageState extends State<SchedulesPage> {
  Map<String, dynamic> _cfg = {};
  List<Map<String, dynamic>> get _list =>
      ((_cfg['schedules'] as List?) ?? const [])
          .whereType<Map>()
          .map((e) => e.cast<String, dynamic>())
          .toList();
  List<Map<String, dynamic>> _presets = [];

  @override
  void initState() {
    super.initState();
    ExtrasStore.load().then((c) {
      if (mounted) setState(() => _cfg = c);
    });
    FavStore.notifyPresets().then((p) {
      if (mounted) setState(() => _presets = p);
    });
  }

  Future<void> _save(List<Map<String, dynamic>> l) async {
    setState(() => _cfg['schedules'] = l);
    await ExtrasStore.save(_cfg);
  }

  String _actionLabel(Map<String, dynamic> s) {
    final a = '${s['action']}';
    final v = s['value'];
    switch (a) {
      case 'brightness':
        return '${tr('sch_a_brightness')}: $v';
      case 'text':
        return '${tr('sch_a_text')}: „$v“';
      case 'favorite':
        final i = (v as num?)?.toInt() ?? 0;
        final name =
            i < _presets.length ? '${_presets[i]['text'] ?? ''}' : '#${i + 1}';
        return '${tr('sch_a_favorite')}: $name';
      case 'moodlight':
        return '${tr('sch_a_moodlight')}: $v';
      default:
        return tr('sch_a_$a');
    }
  }

  String _days(List days) {
    final names = tr('sch_daynames').split(',');
    if (days.length == 7) return tr('sch_every_day');
    final d = days.map((e) => (e as num).toInt()).toList()..sort();
    return d.map((i) => names[(i - 1) % 7]).join(' ');
  }

  String _target(String t) {
    if (t == 'all') return tr('target_all');
    for (final d in widget.devices) {
      if (d.host == t) return d.name;
    }
    return t;
  }

  Future<void> _edit([int? index]) async {
    final src = index == null ? null : _list[index];
    final r = await Navigator.push<Map<String, dynamic>>(
      context,
      MaterialPageRoute(
        builder: (_) => _ScheduleEditor(
            devices: widget.devices, initial: src, presets: _presets),
      ),
    );
    if (r == null) return;
    final l = _list;
    if (index == null) {
      r['id'] = DateTime.now().millisecondsSinceEpoch % 1000000;
      l.add(r);
    } else {
      r['id'] = src!['id'];
      l[index] = r;
    }
    l.sort((a, b) => ((a['h'] as int) * 60 + (a['m'] as int))
        .compareTo((b['h'] as int) * 60 + (b['m'] as int)));
    await _save(l);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = _list;
    return Scaffold(
      appBar: AppBar(title: Text(tr('sch_title'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: widget.devices.isEmpty ? null : () => _edit(),
        icon: const Icon(Icons.add),
        label: Text(tr('sch_add')),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Text(tr('sch_hint'),
                style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
          ),
          if (list.isEmpty)
            Padding(
              padding: const EdgeInsets.all(32),
              child: Center(child: Text(tr('sch_empty'))),
            ),
          for (var i = 0; i < list.length; i++)
            Card(
              child: ListTile(
                contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
                onTap: () => _edit(i),
                title: Text(
                  '${list[i]['h'].toString().padLeft(2, '0')}:${list[i]['m'].toString().padLeft(2, '0')}',
                  style: const TextStyle(
                      fontSize: 26, fontWeight: FontWeight.w800),
                ),
                subtitle: Text(
                    '${_days(list[i]['days'] as List? ?? const [])} · ${_target('${list[i]['target'] ?? 'all'}')}\n${_actionLabel(list[i])}'),
                isThreeLine: true,
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Switch(
                    value: list[i]['enabled'] != false,
                    onChanged: (v) {
                      final l = _list;
                      l[i]['enabled'] = v;
                      _save(l);
                    },
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () {
                      final l = _list..removeAt(i);
                      _save(l);
                    },
                  ),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScheduleEditor extends StatefulWidget {
  final List<AwtrixDevice> devices;
  final Map<String, dynamic>? initial;
  final List<Map<String, dynamic>> presets;
  const _ScheduleEditor(
      {required this.devices, this.initial, required this.presets});

  @override
  State<_ScheduleEditor> createState() => _ScheduleEditorState();
}

class _ScheduleEditorState extends State<_ScheduleEditor> {
  late TimeOfDay _time = TimeOfDay(
      hour: (widget.initial?['h'] as int?) ?? 7,
      minute: (widget.initial?['m'] as int?) ?? 0);
  late Set<int> _days = ((widget.initial?['days'] as List?) ??
          const [1, 2, 3, 4, 5, 6, 7])
      .map((e) => (e as num).toInt())
      .toSet();
  late String _target = '${widget.initial?['target'] ?? 'all'}';
  late String _action = '${widget.initial?['action'] ?? 'power_on'}';
  late final _text = TextEditingController(
      text: widget.initial?['action'] == 'text'
          ? '${widget.initial?['value'] ?? ''}'
          : '');
  late double _bright = widget.initial?['action'] == 'brightness'
      ? ((widget.initial?['value'] as num?) ?? 120).toDouble()
      : 120;
  late int _fav = widget.initial?['action'] == 'favorite'
      ? ((widget.initial?['value'] as num?) ?? 0).toInt()
      : 0;
  late String _mood = widget.initial?['action'] == 'moodlight'
      ? '${widget.initial?['value']}'
      : '#FFA03C';

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  dynamic get _value => switch (_action) {
        'brightness' => _bright.round(),
        'text' => _text.text.trim(),
        'favorite' => _fav,
        'moodlight' => _mood,
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final names = tr('sch_daynames').split(',');
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('sch_edit')),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton(
              onPressed: _days.isEmpty ||
                      (_action == 'text' && _text.text.trim().isEmpty)
                  ? null
                  : () => Navigator.pop(context, <String, dynamic>{
                        'enabled': widget.initial?['enabled'] ?? true,
                        'h': _time.hour,
                        'm': _time.minute,
                        'days': (_days.toList()..sort()),
                        'target': _target,
                        'action': _action,
                        'value': _value,
                      }),
              child: Text(tr('save')),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          SectionCard(
            title: tr('sch_when'),
            icon: Icons.schedule,
            children: [
              Center(
                child: TextButton(
                  onPressed: () async {
                    final t = await showTimePicker(
                        context: context, initialTime: _time);
                    if (t != null) setState(() => _time = t);
                  },
                  child: Text(
                    '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                    style: const TextStyle(
                        fontSize: 44, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(names[d - 1]),
                      selected: _days.contains(d),
                      onSelected: (v) => setState(
                          () => v ? _days.add(d) : _days.remove(d)),
                    ),
                ],
              ),
            ],
          ),
          SectionCard(
            title: tr('target_clock'),
            icon: Icons.watch,
            children: [
              TargetDropdown(
                devices: widget.devices,
                value: _target,
                onChanged: (v) => setState(() => _target = v),
              ),
            ],
          ),
          SectionCard(
            title: tr('sch_what'),
            icon: Icons.bolt,
            children: [
              DropdownButton<String>(
                isExpanded: true,
                value: _action,
                borderRadius: BorderRadius.circular(14),
                items: [
                  for (final a in kSchedActions)
                    if (a != 'favorite' || widget.presets.isNotEmpty)
                      DropdownMenuItem(value: a, child: Text(tr('sch_a_$a'))),
                ],
                onChanged: (v) => setState(() => _action = v ?? _action),
              ),
              const SizedBox(height: 10),
              if (_action == 'brightness')
                Row(children: [
                  const Icon(Icons.brightness_6, size: 20),
                  Expanded(
                    child: Slider(
                      value: _bright,
                      min: 0,
                      max: 255,
                      divisions: 51,
                      label: '${_bright.round()}',
                      onChanged: (v) => setState(() => _bright = v),
                    ),
                  ),
                  SizedBox(width: 34, child: Text('${_bright.round()}')),
                ]),
              if (_action == 'text')
                PlainField(
                  controller: _text,
                  hint: tr('text'),
                  onChanged: (_) => setState(() {}),
                ),
              if (_action == 'favorite')
                DropdownButton<int>(
                  isExpanded: true,
                  value: _fav < widget.presets.length ? _fav : 0,
                  items: [
                    for (var i = 0; i < widget.presets.length; i++)
                      DropdownMenuItem(
                          value: i,
                          child: Text('${widget.presets[i]['text'] ?? ''}',
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) => setState(() => _fav = v ?? 0),
                ),
              if (_action == 'moodlight')
                Row(children: [
                  CircleAvatar(backgroundColor: hexToColor(_mood)),
                  const SizedBox(width: 12),
                  OutlinedButton(
                    onPressed: () async {
                      final h =
                          await pickColor(context, initialHex: _mood);
                      if (h != null) setState(() => _mood = h);
                    },
                    child: Text(tr('pick_color')),
                  ),
                ]),
            ],
          ),
        ],
      ),
    );
  }
}
