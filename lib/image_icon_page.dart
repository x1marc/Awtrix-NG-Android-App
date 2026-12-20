import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

import 'api.dart';
import 'l10n.dart';
import 'widgets.dart';

/// Foto aus der Galerie -> quadratisch zuschneiden -> auf 8x8 verkleinern ->
/// als Icon auf die Uhr laden.
class ImageIconPage extends StatefulWidget {
  final AwtrixDevice device;
  const ImageIconPage({super.key, required this.device});

  @override
  State<ImageIconPage> createState() => _ImageIconPageState();
}

class _ImageIconPageState extends State<ImageIconPage> {
  late final AwtrixApi api = AwtrixApi(widget.device);
  img.Image? _src;
  Uint8List? _preview;
  double _zoom = 1; // 1 = ganzes Quadrat, größer = enger zuschneiden
  double _cx = 0.5, _cy = 0.5; // Mittelpunkt des Ausschnitts (0..1)
  double _sat = 1.2; // Sättigung (kleine Icons wirken sonst blass)
  final _name = TextEditingController(text: 'foto');
  img.Image? _icon;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final x = await ImagePicker()
        .pickImage(source: ImageSource.gallery, maxWidth: 1024);
    if (x == null) return;
    final bytes = await x.readAsBytes();
    final d = img.decodeImage(bytes);
    if (d == null) {
      if (mounted) snack(context, tr('imgicon_bad'));
      return;
    }
    final o = img.bakeOrientation(d);
    final prev = Uint8List.fromList(
        img.encodeJpg(img.copyResize(o, width: 400), quality: 80));
    setState(() {
      _src = o;
      _preview = prev;
      _zoom = 1;
      _cx = 0.5;
      _cy = 0.5;
    });
    _render();
  }

  void _render() {
    final s = _src;
    if (s == null) return;
    final side = (s.width < s.height ? s.width : s.height) / _zoom;
    final maxX = (s.width - side).floor();
    final maxY = (s.height - side).floor();
    final x = (s.width * _cx - side / 2).round().clamp(0, maxX < 0 ? 0 : maxX).toInt();
    final y = (s.height * _cy - side / 2).round().clamp(0, maxY < 0 ? 0 : maxY).toInt();
    var c = img.copyCrop(s,
        x: x, y: y, width: side.floor(), height: side.floor());
    c = img.copyResize(c,
        width: 8, height: 8, interpolation: img.Interpolation.average);
    if (_sat != 1) c = img.adjustColor(c, saturation: _sat);
    setState(() => _icon = c);
  }

  Future<void> _upload() async {
    final i = _icon;
    final n = _name.text.trim().replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    if (i == null || n.isEmpty) return;
    setState(() => _busy = true);
    try {
      final r = await uploadIcon(api, n, img.encodeGif(i));
      if (!mounted) return;
      if (r.statusCode >= 200 && r.statusCode < 300) {
        snack(context, trp('imgicon_saved', {'name': n}));
        await api.notify(n, icon: n, durationS: 5);
      } else {
        snack(context, trp('rejected', {'code': '${r.statusCode}'}));
      }
    } catch (_) {
      if (mounted) snack(context, tr('notReachable'));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: Text(tr('imgicon_title'))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          SectionCard(
            title: tr('imgicon_photo'),
            icon: Icons.photo_library_outlined,
            children: [
              FilledButton.icon(
                onPressed: _pick,
                icon: const Icon(Icons.photo),
                label: Text(tr('imgicon_pick')),
              ),
              if (_src != null) ...[
                const SizedBox(height: 12),
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(
                      _preview!,
                      height: 180,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
                _slider(tr('imgicon_zoom'), _zoom, 1, 5, (v) => _zoom = v),
                _slider(tr('imgicon_x'), _cx, 0, 1, (v) => _cx = v),
                _slider(tr('imgicon_y'), _cy, 0, 1, (v) => _cy = v),
                _slider(tr('imgicon_sat'), _sat, 0.5, 2, (v) => _sat = v),
              ],
            ],
          ),
          if (_icon != null)
            SectionCard(
              title: tr('imgicon_result'),
              icon: Icons.grid_on,
              children: [
                Center(
                  child: Container(
                    color: const Color(0xFF0A0A0A),
                    padding: const EdgeInsets.all(6),
                    child: CustomPaint(
                      size: const Size(160, 160),
                      painter: _IconPainter(_icon!),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(tr('imgicon_name'),
                    style: TextStyle(color: cs.onSurfaceVariant)),
                const SizedBox(height: 6),
                PlainField(controller: _name),
                const SizedBox(height: 10),
                FilledButton.icon(
                  onPressed: _busy ? null : _upload,
                  icon: const Icon(Icons.upload),
                  label: Text(tr('imgicon_upload')),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _slider(String label, double v, double min, double max,
          void Function(double) set) =>
      Row(children: [
        SizedBox(width: 90, child: Text(label)),
        Expanded(
          child: Slider(
            value: v.clamp(min, max),
            min: min,
            max: max,
            onChanged: (x) => setState(() => set(x)),
            onChangeEnd: (_) => _render(),
          ),
        ),
      ]);
}

class _IconPainter extends CustomPainter {
  final img.Image icon;
  _IconPainter(this.icon);

  @override
  void paint(Canvas canvas, Size size) {
    final cw = size.width / icon.width;
    final ch = size.height / icon.height;
    for (var y = 0; y < icon.height; y++) {
      for (var x = 0; x < icon.width; x++) {
        final p = icon.getPixel(x, y);
        canvas.drawRect(
          Rect.fromLTWH(x * cw, y * ch, cw, ch).deflate(1),
          Paint()
            ..color = Color.fromARGB(
                255, p.r.toInt(), p.g.toInt(), p.b.toInt()),
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _IconPainter old) => old.icon != icon;
}
