import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

import 'api.dart';
import 'color_picker.dart';
import 'l10n.dart';
import 'widgets.dart';

/// Pixel-Editor: auf der Matrix malen und als App/Benachrichtigung senden,
/// oder im Icon-Modus (8x8) mehrere Frames zeichnen und als (animiertes)
/// GIF-Icon auf die Uhr laden.
class PixelEditorPage extends StatefulWidget {
  final AwtrixDevice device;
  final bool iconMode;
  const PixelEditorPage(
      {super.key, required this.device, this.iconMode = false});

  @override
  State<PixelEditorPage> createState() => _PixelEditorPageState();
}

class _PixelEditorPageState extends State<PixelEditorPage> {
  late final AwtrixApi api = AwtrixApi(widget.device);
  late bool _icon = widget.iconMode;
  int _mw = 32, _mh = 8; // Matrixgröße der Uhr
  int get _w => _icon ? 8 : _mw;
  int get _h => _icon ? 8 : _mh;

  // Frames (je 0xRRGGBB, 0 = aus). Matrix-Modus nutzt nur Frame 0.
  late List<List<int>> _frames = [List.filled(_w * _h, 0)];
  int _cur = 0;
  List<int> get _px => _frames[_cur];

  int _color = 0xFF0000;
  bool _erase = false;
  bool _busy = false;
  double _delay = 200; // ms pro Frame
  Timer? _play;

  @override
  void initState() {
    super.initState();
    if (!_icon) _loadScreen();
  }

  @override
  void dispose() {
    _play?.cancel();
    super.dispose();
  }

  void _setMode(bool icon) {
    _stop();
    setState(() {
      _icon = icon;
      _frames = [List.filled(_w * _h, 0)];
      _cur = 0;
    });
    if (!icon) _loadScreen();
  }

  Future<void> _loadScreen() async {
    try {
      final s = await api.getScreen();
      if (s != null && s.pixels.isNotEmpty && !_icon && mounted) {
        setState(() {
          _mw = s.width;
          _mh = s.height;
          _frames = [List<int>.from(s.pixels.map((e) => e & 0xFFFFFF))];
          _cur = 0;
        });
      }
    } catch (_) {}
  }

  void _paintAt(Offset local, double cell) {
    if (_play != null) return;
    final x = (local.dx / cell).floor();
    final y = (local.dy / cell).floor();
    if (x < 0 || x >= _w || y < 0 || y >= _h) return;
    final i = y * _w + x;
    final v = _erase ? 0 : _color;
    if (_px[i] != v) setState(() => _px[i] = v);
  }

  // --- Frames ---
  void _addFrame() => setState(() {
        _frames.insert(_cur + 1, List<int>.from(_px));
        _cur++;
      });
  void _delFrame() {
    if (_frames.length <= 1) return;
    setState(() {
      _frames.removeAt(_cur);
      if (_cur >= _frames.length) _cur = _frames.length - 1;
    });
  }

  void _togglePlay() {
    if (_play != null) {
      _stop();
      return;
    }
    if (_frames.length < 2) return;
    _play = Timer.periodic(Duration(milliseconds: _delay.round()), (_) {
      if (mounted) setState(() => _cur = (_cur + 1) % _frames.length);
    });
    setState(() {});
  }

  void _stop() {
    _play?.cancel();
    _play = null;
    if (mounted) setState(() {});
  }

  List<List<dynamic>> _draw() {
    final out = <List<dynamic>>[];
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        final v = _px[y * _w + x] & 0xFFFFFF;
        if (v != 0) {
          out.add(['pixel', x, y, '#${v.toRadixString(16).padLeft(6, '0')}']);
        }
      }
    }
    return out;
  }

  Future<void> _sendApp() async {
    setState(() => _busy = true);
    try {
      final r = await api.pushApp('pixelart', {
        'draw': _draw(),
        'durationMs': 15000,
      });
      _report(r.statusCode, tr('saved_as_app'));
    } catch (_) {
      _snack(tr('notReachable'));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _sendNotify() async {
    setState(() => _busy = true);
    try {
      final r = await api.sendNotification({
        'draw': _draw(),
        'durationMs': 8000,
      });
      _report(r.statusCode, tr('shown_briefly'));
    } catch (_) {
      _snack(tr('notReachable'));
    }
    if (mounted) setState(() => _busy = false);
  }

  img.Image _frameImage(List<int> px) {
    final im = img.Image(width: _w, height: _h);
    for (var y = 0; y < _h; y++) {
      for (var x = 0; x < _w; x++) {
        final v = px[y * _w + x];
        im.setPixelRgb(x, y, (v >> 16) & 255, (v >> 8) & 255, v & 255);
      }
    }
    return im;
  }

  Future<void> _uploadGif() async {
    _stop();
    final c = TextEditingController(text: 'pixel');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(tr('pe_upload_icon')),
        content: PlainField(controller: c, hint: tr('imgicon_name')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(tr('cancel'))),
          FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(tr('imgicon_upload'))),
        ],
      ),
    );
    final name = c.text.trim().replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');
    if (ok != true || name.isEmpty) return;
    setState(() => _busy = true);
    try {
      final enc = img.GifEncoder(
          repeat: 0,
          quantizerType: img.QuantizerType.octree,
          dither: img.DitherKernel.none);
      final hundredths = (_delay / 10).round().clamp(2, 500);
      for (final f in _frames) {
        enc.addFrame(_frameImage(f), duration: hundredths);
      }
      final bytes = enc.finish();
      if (bytes == null) throw Exception('gif');
      final r = await api.uploadFile('/ICONS', '$name.gif', bytes);
      if (r.statusCode >= 200 && r.statusCode < 300) {
        _snack(trp('imgicon_saved', {'name': name}));
        await api.notify(name, icon: name, durationS: 6);
      } else {
        _snack(trp('rejected', {'code': '${r.statusCode}'}));
      }
    } catch (_) {
      _snack(tr('notReachable'));
    }
    if (mounted) setState(() => _busy = false);
  }

  void _report(int code, String ok) => _snack(
      (code >= 200 && code < 300) ? ok : trp('rejected', {'code': '$code'}));
  void _snack(String m) {
    if (mounted) snack(context, m);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('pixel_editor')),
        actions: [
          IconButton(
            tooltip: tr('clear_all'),
            icon: const Icon(Icons.delete_sweep),
            onPressed: () =>
                setState(() => _frames[_cur] = List.filled(_w * _h, 0)),
          ),
          if (!_icon)
            IconButton(
              tooltip: tr('load_current'),
              icon: const Icon(Icons.download),
              onPressed: _loadScreen,
            ),
        ],
      ),
      body: ListView(
        children: [
          if (_busy) const LinearProgressIndicator(minHeight: 2),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.crop_landscape),
                    label: Text(tr('pe_matrix'))),
                ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.gif_box_outlined),
                    label: Text(tr('pe_icon'))),
              ],
              selected: {_icon},
              onSelectionChanged: (s) => _setMode(s.first),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: LayoutBuilder(
              builder: (context, c) {
                final maxW = _icon ? 280.0 : c.maxWidth;
                final width = maxW < c.maxWidth ? maxW : c.maxWidth;
                final cell = width / _w;
                return Center(
                  child: GestureDetector(
                    onTapDown: (d) => _paintAt(d.localPosition, cell),
                    onPanStart: (d) => _paintAt(d.localPosition, cell),
                    onPanUpdate: (d) => _paintAt(d.localPosition, cell),
                    child: CustomPaint(
                      size: Size(width, cell * _h),
                      painter: _GridPainter(_px, _w, _h, cell),
                    ),
                  ),
                );
              },
            ),
          ),
          if (_icon) ...[
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  for (var k = 0; k < _frames.length; k++)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text('${k + 1}'),
                        selected: k == _cur,
                        onSelected: (_) {
                          _stop();
                          setState(() => _cur = k);
                        },
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(children: [
                IconButton(
                    tooltip: tr('pe_add_frame'),
                    onPressed: _play == null ? _addFrame : null,
                    icon: const Icon(Icons.add_box_outlined)),
                IconButton(
                    tooltip: tr('pe_del_frame'),
                    onPressed:
                        _play == null && _frames.length > 1 ? _delFrame : null,
                    icon: const Icon(Icons.indeterminate_check_box_outlined)),
                IconButton(
                    tooltip: tr('pe_play'),
                    onPressed: _frames.length > 1 ? _togglePlay : null,
                    icon: Icon(_play == null
                        ? Icons.play_arrow_rounded
                        : Icons.stop_rounded)),
                Expanded(
                  child: Slider(
                    value: _delay,
                    min: 50,
                    max: 1000,
                    divisions: 19,
                    label: '${_delay.round()} ms',
                    onChanged: (v) => setState(() => _delay = v),
                    onChangeEnd: (_) {
                      if (_play != null) {
                        _stop();
                        _togglePlay();
                      }
                    },
                  ),
                ),
                SizedBox(
                    width: 56,
                    child: Text('${_delay.round()} ms',
                        style: TextStyle(
                            fontSize: 12, color: cs.onSurfaceVariant))),
              ]),
            ),
          ],
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final c in kPresetColors)
                  GestureDetector(
                    onTap: () => setState(() {
                      _erase = false;
                      _color = c.toARGB32() & 0xFFFFFF;
                    }),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: (!_erase &&
                                  (c.toARGB32() & 0xFFFFFF) == _color)
                              ? cs.primary
                              : Colors.black26,
                          width: (!_erase &&
                                  (c.toARGB32() & 0xFFFFFF) == _color)
                              ? 3
                              : 1,
                        ),
                      ),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.colorize, size: 18),
                  label: Text(tr('own')),
                  onPressed: () async {
                    final hex = await pickColor(context);
                    if (hex != null) {
                      setState(() {
                        _erase = false;
                        _color = hexToColor(hex).toARGB32() & 0xFFFFFF;
                      });
                    }
                  },
                ),
                ChoiceChip(
                  avatar: const Icon(Icons.cleaning_services, size: 18),
                  label: Text(tr('eraser')),
                  selected: _erase,
                  onSelected: (v) => setState(() => _erase = v),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 16),
            child: _icon
                ? FilledButton.icon(
                    onPressed: _busy ? null : _uploadGif,
                    icon: const Icon(Icons.upload),
                    label: Text(tr('pe_upload_icon')),
                  )
                : Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _busy ? null : _sendApp,
                        icon: const Icon(Icons.save),
                        label: Text(tr('as_app')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _busy ? null : _sendNotify,
                        icon: const Icon(Icons.flash_on),
                        label: Text(tr('show_briefly')),
                      ),
                    ),
                  ]),
          ),
        ],
      ),
    );
  }
}

class _GridPainter extends CustomPainter {
  final List<int> px;
  final int w, h;
  final double cell;
  _GridPainter(this.px, this.w, this.h, this.cell);

  @override
  void paint(Canvas canvas, Size size) {
    final off = Paint()..color = const Color(0xFF141414);
    final grid = Paint()
      ..color = const Color(0xFF2A2A2A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final r = Rect.fromLTWH(x * cell, y * cell, cell, cell);
        final v = px[y * w + x] & 0xFFFFFF;
        canvas.drawRect(
            r.deflate(0.5),
            v == 0 ? off : (Paint()..color = Color(0xFF000000 | v)));
        canvas.drawRect(r, grid);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GridPainter old) => true;
}
