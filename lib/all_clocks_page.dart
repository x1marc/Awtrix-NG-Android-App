import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api.dart';
import 'color_picker.dart';
import 'favorites.dart';
import 'l10n.dart';
import 'widgets.dart';

/// Alle Uhren gleichzeitig steuern.
class AllClocksPage extends StatefulWidget {
  final List<AwtrixDevice> devices;
  const AllClocksPage({super.key, required this.devices});

  @override
  State<AllClocksPage> createState() => _AllClocksPageState();
}

class _AllClocksPageState extends State<AllClocksPage> {
  late final Set<String> _sel = widget.devices.map((d) => d.host).toSet();
  double _bright = 120;
  double _moodBright = 120;
  final _text = TextEditingController(text: 'Hallo!');
  List<Map<String, dynamic>> _presets = [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    FavStore.notifyPresets().then((p) {
      if (mounted) setState(() => _presets = p);
    });
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _all(Future<http.Response> Function(AwtrixApi a) f) async {
    final targets =
        widget.devices.where((d) => _sel.contains(d.host)).toList();
    if (targets.isEmpty) {
      snack(context, tr('all_none_selected'));
      return;
    }
    setState(() => _busy = true);
    final res = await Future.wait(targets.map((d) async {
      try {
        final r = await f(AwtrixApi(d));
        return r.statusCode >= 200 && r.statusCode < 300;
      } catch (_) {
        return false;
      }
    }));
    if (!mounted) return;
    setState(() => _busy = false);
    snack(
        context,
        trp('broadcast_result', {
          'n': '${res.where((e) => e).length}',
          'total': '${targets.length}'
        }));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr('all_title'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          SectionCard(
            title: tr('all_clocks'),
            icon: Icons.watch,
            children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final d in widget.devices)
                  FilterChip(
                    label: Text(d.name),
                    selected: _sel.contains(d.host),
                    onSelected: (v) => setState(
                        () => v ? _sel.add(d.host) : _sel.remove(d.host)),
                  ),
              ]),
            ],
          ),
          SectionCard(
            title: tr('all_display'),
            icon: Icons.power_settings_new,
            children: [
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _all((a) => a.power(true)),
                    icon: const Icon(Icons.power),
                    label: Text(tr('on')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _all((a) => a.power(false)),
                    icon: const Icon(Icons.power_off),
                    label: Text(tr('off')),
                  ),
                ),
              ]),
              const SizedBox(height: 8),
              Row(children: [
                const Icon(Icons.brightness_6, size: 20),
                Expanded(
                  child: Slider(
                    value: _bright,
                    min: 0,
                    max: 255,
                    divisions: 51,
                    label: _bright.round().toString(),
                    onChanged: (v) => setState(() => _bright = v),
                    onChangeEnd: (v) =>
                        _all((a) => a.setBrightness(v.round())),
                  ),
                ),
                SizedBox(width: 34, child: Text(_bright.round().toString())),
              ]),
              Row(children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _all((a) => a.nextApp()),
                    child: Text(tr('all_next_app')),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _all((a) => a.dismiss()),
                    child: Text(tr('all_dismiss')),
                  ),
                ),
              ]),
            ],
          ),
          SectionCard(
            title: tr('all_mood'),
            icon: Icons.lightbulb_outline,
            children: [
              Row(children: [
                const Icon(Icons.brightness_6, size: 20),
                Expanded(
                  child: Slider(
                    value: _moodBright,
                    min: 1,
                    max: 255,
                    onChanged: (v) => setState(() => _moodBright = v),
                  ),
                ),
              ]),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in kColors.entries)
                  ActionChip(
                    avatar: CircleAvatar(backgroundColor: rgb(e.value)),
                    label: Text(colorLabel(e.key)),
                    onPressed: () => _all((a) => a.moodlight(e.value,
                        brightness: _moodBright.round())),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.colorize, size: 18),
                  label: Text(tr('own')),
                  onPressed: () async {
                    final hex = await pickColor(context);
                    if (hex == null) return;
                    _all((a) => a.moodlight(rgbFromHex(hex),
                        brightness: _moodBright.round()));
                  },
                ),
                ActionChip(
                  avatar: const Icon(Icons.lightbulb_outline, size: 18),
                  label: Text(tr('off')),
                  onPressed: () => _all((a) => a.moodlightOff()),
                ),
              ]),
            ],
          ),
          SectionCard(
            title: tr('all_text'),
            icon: Icons.campaign,
            children: [
              PlainField(controller: _text, hint: tr('text')),
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: () {
                  final t = _text.text.trim();
                  if (t.isNotEmpty) _all((a) => a.notify(t));
                },
                icon: const Icon(Icons.send),
                label: Text(tr('send')),
              ),
              if (_presets.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(tr('all_favorites'),
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final p in _presets)
                    ActionChip(
                      avatar: const Icon(Icons.star, size: 18),
                      label: Text('${p['text'] ?? ''}',
                          overflow: TextOverflow.ellipsis),
                      onPressed: () =>
                          _all((a) => a.sendNotification(presetToBody(p))),
                    ),
                ]),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
