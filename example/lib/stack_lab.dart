import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:megasprite_example/stacks/renderer.dart';
import 'package:megasprite_example/stacks/sheets.dart';

void main() => runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: StackLabPage(),
      ),
    );

const _mint = Color(0xff65ebce);
const _muted = Color(0xff96aabe);
const _panel = Color(0xff151e2b);
const _background = Color(0xff0a111e);

/// Explore the same stack with an ordinary atlas and a per-layer SDF shader.
class StackLabPage extends StatefulWidget {
  /// No files or network access are needed.
  const StackLabPage({super.key});

  @override
  State<StackLabPage> createState() => _StackLabPageState();
}

class _StackLabPageState extends State<StackLabPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _turn;
  final _renderers = <StackModel, StackRenderer>{};
  StackModel _model = StackModel.beacon;
  StackStyle _style = StackStyle.bevel;
  int _count = StackModel.beacon.layers;
  double _spacing = 1;
  double _width = 1;
  double _pitch = .53;
  bool _solo = false;
  bool _crt = false;
  bool _playing = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _turn = AnimationController(
      vsync: this,
      value: .08,
      duration: const Duration(seconds: 24),
    );
    unawaited(_prepare());
  }

  Future<void> _prepare() async {
    try {
      final program = await StackRenderer.loadProgram();
      for (final model in StackModel.values) {
        if (!mounted) return;
        final sheets = await StackSheets.bake(model);
        if (!mounted) {
          sheets.dispose();
          return;
        }
        _renderers[model] = StackRenderer(sheets, program);
      }
      if (mounted) setState(_syncClock);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  void _syncClock() {
    if (_playing && !_solo) {
      unawaited(_turn.repeat());
    } else {
      _turn.stop();
    }
  }

  void _select(StackModel model) {
    setState(() {
      _model = model;
      _count = model.layers;
      _turn.value = .08;
      _spacing = 1;
      _width = 1;
      _pitch = model == StackModel.beacon ? .53 : .44;
      _solo = false;
      _syncClock();
    });
  }

  @override
  void dispose() {
    _turn.dispose();
    for (final renderer in _renderers.values) {
      renderer.dispose();
      renderer.sheets.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      brightness: Brightness.dark,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _mint,
        brightness: Brightness.dark,
        primary: _mint,
      ),
      scaffoldBackgroundColor: _background,
      sliderTheme: const SliderThemeData(
        trackHeight: 3,
        thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
      ),
    );
    return Theme(
      data: theme,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: _panel,
          title: const Row(
            children: [
              Icon(Icons.layers_outlined, color: _mint),
              SizedBox(width: 10),
              Text('Stack lab', style: TextStyle(fontWeight: FontWeight.w600)),
            ],
          ),
          actions: [
            IconButton(
              tooltip: _playing ? 'Pause' : 'Play',
              onPressed: _solo
                  ? null
                  : () => setState(() {
                        _playing = !_playing;
                        _syncClock();
                      }),
              icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
            ),
            IconButton(
              tooltip: 'Reset view',
              icon: const Icon(Icons.replay),
              onPressed: () => _select(_model),
            ),
            const SizedBox(width: 10),
          ],
        ),
        body: SafeArea(child: _body()),
      ),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(child: Text('Could not prepare stack\n$_error'));
    }
    if (_renderers.length != StackModel.values.length) {
      return const Center(child: CircularProgressIndicator());
    }
    final view = StackView(
      layers: _count,
      style: _style,
      pitch: _pitch,
      spacing: _spacing,
      width: _width,
      solo: _solo,
      crt: _crt,
    );
    final stage = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: _solo
          ? null
          : (details) => setState(() {
                _playing = false;
                _turn.value = (_turn.value + details.delta.dx / 480) % 1;
                _pitch = (_pitch - details.delta.dy / 300).clamp(.18, .94);
              }),
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _Stage(_renderers[_model]!, view, _turn),
            ),
          ),
          Positioned(
            top: 16,
            left: 20,
            child: Text(
              '${_model.label}   /   ${_solo ? "Slice" : "Layers"} $_count'
              ' of ${_model.layers}',
              style: const TextStyle(color: _mint, fontWeight: FontWeight.w600),
            ),
          ),
          Positioned(
            bottom: 14,
            left: 20,
            child: Text(
              _solo ? 'Top view   ·   96 × 96 px' : 'Drag to rotate and tilt',
              style: const TextStyle(color: _muted, fontSize: 12),
            ),
          ),
        ],
      ),
    );
    final controls = ColoredBox(
      color: _panel,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 24),
        children: [
          SegmentedButton<StackModel>(
            showSelectedIcon: false,
            selected: {_model},
            onSelectionChanged: (v) => _select(v.single),
            segments: [
              for (final model in StackModel.values)
                ButtonSegment(value: model, label: Text(model.label)),
            ],
          ),
          const SizedBox(height: 18),
          const _Label('Layer shader'),
          Wrap(
            spacing: 6,
            children: [
              for (final style in StackStyle.values)
                ChoiceChip(
                  showCheckmark: false,
                  label: Text(style.label),
                  selected: _style == style,
                  onSelected: (_) => setState(() {
                    _style = style;
                    if (style == StackStyle.atlas) _crt = false;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            switch (_style) {
              StackStyle.atlas => 'MegaSprite Atlas draws the original slices.',
              StackStyle.plain => 'Stack shader with the original colours.',
              StackStyle.bevel => 'The field gradient lights each edge.',
              StackStyle.contour => 'Translucent edges reveal hidden layers.',
              StackStyle.field => 'Coral inside, blue outside. Try solo.',
            },
            style: const TextStyle(color: _muted, fontSize: 13),
          ),
          const Divider(height: 30),
          _slider(
            'Slice',
            _count.toDouble(),
            1,
            _model.layers.toDouble(),
            (v) => _count = v.round(),
            divisions: _model.layers - 1,
          ),
          _toggle('Solo slice', _solo, (v) {
            _solo = v;
            _syncClock();
          }),
          if (!_solo) _slider('Spacing', _spacing, 0, 3.5, (v) => _spacing = v),
          if (_style.index >= StackStyle.bevel.index)
            _slider('Edge width', _width, .4, 3, (v) => _width = v),
          const Divider(height: 24),
          _toggle(
            'CRT after composition',
            _crt,
            _style == StackStyle.atlas ? null : (v) => _crt = v,
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        if (box.maxWidth >= 730) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: stage),
              SizedBox(width: 302, child: controls),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 11, child: stage),
            Expanded(flex: 10, child: controls),
          ],
        );
      },
    );
  }

  Widget _slider(
    String name,
    double value,
    double min,
    double max,
    ValueChanged<double> update, {
    int? divisions,
  }) =>
      Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(name),
              Text(
                value.toStringAsFixed(divisions == null ? 1 : 0),
                style: const TextStyle(color: _mint),
              ),
            ],
          ),
          Slider(
            value: value,
            min: min,
            max: max,
            divisions: divisions,
            onChanged: (v) => setState(() => update(v)),
          ),
        ],
      );

  Widget _toggle(String name, bool value, ValueChanged<bool>? update) =>
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        dense: true,
        title: Text(name),
        value: value,
        onChanged: update == null ? null : (v) => setState(() => update(v)),
      );
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Text(
        text,
        style: const TextStyle(color: _muted, fontWeight: FontWeight.w600),
      );
}

class _Stage extends CustomPainter {
  _Stage(this.renderer, this.view, this.turn) : super(repaint: turn);

  final StackRenderer renderer;
  final StackView view;
  final Animation<double> turn;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final model = renderer.sheets.model;
    final yaw = turn.value * math.pi * 2;
    final elevation = view.lift(model) * (model.layers - 1);
    final height = view.solo ? 100.0 : 100 * view.pitch + elevation;
    final scale = math.min(size.width / 117, (size.height - 82) / height);
    if (scale <= 0) return;
    canvas
      ..save()
      ..clipRect(Offset.zero & size)
      ..translate(size.width / 2, size.height / 2 + 4)
      ..scale(scale)
      ..translate(0, elevation / 2);
    if (!view.solo) {
      canvas
        ..save()
        ..scale(1, view.pitch);
      const pad = Rect.fromLTWH(-70, -70, 140, 140);
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          70,
          const [Color(0xff1b4256), _background],
        );
      canvas.drawOval(pad, paint);
      paint
        ..shader = null
        ..style = PaintingStyle.stroke
        ..strokeWidth = .16
        ..color = const Color(0x50448097);
      canvas
        ..save()
        ..rotate(math.pi / 4);
      for (var i = -12; i <= 12; i++) {
        final p = i * 8.0;
        canvas
          ..drawLine(Offset(-110, p), Offset(110, p), paint)
          ..drawLine(Offset(p, -110), Offset(p, 110), paint);
      }
      canvas
        ..restore()
        ..drawCircle(
          Offset.zero,
          48,
          paint..color = const Color(0x997ccddd),
        );
      for (var i = 0; i < 60; i++) {
        canvas
          ..drawLine(
            const Offset(49, 0),
            Offset(i % 5 == 0 ? 52 : 50, 0),
            paint,
          )
          ..rotate(math.pi / 30);
      }
      canvas
        ..rotate(yaw)
        ..drawOval(
          Rect.fromCenter(
            center: const Offset(1, 3),
            width: 82,
            height: model == StackModel.beacon ? 64 : 38,
          ),
          paint
            ..style = PaintingStyle.fill
            ..color = const Color(0x81000a17),
        )
        ..restore();
    }
    renderer.draw(canvas, view, yaw);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Stage oldDelegate) => true;
}
