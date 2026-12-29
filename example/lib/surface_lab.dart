import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:megasprite_example/surfaces/kiosk.dart';

/// Run with `flutter run -t lib/surface_lab.dart` from the example app.
void main() => runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: SurfaceLabPage(),
      ),
    );

const _mint = Color(0xff70ead1);
const _panel = Color(0xff151e2b);

enum _Layer {
  surfaces('Faces'),
  sign('Sign'),
  light('Light');

  const _Layer(this.label);
  final String label;
}

/// Explore a slice stack, independent surface artwork and a roof attachment.
class SurfaceLabPage extends StatefulWidget {
  /// No bundled images are needed.
  const SurfaceLabPage({super.key});

  @override
  State<SurfaceLabPage> createState() => _SurfaceLabPageState();
}

class _SurfaceLabPageState extends State<SurfaceLabPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  Kiosk? _kiosk;
  Object? _error;
  double _yaw = .48;
  double _pitch = .48;
  double _zoom = 1;
  final _visible = _Layer.values.toSet();

  @override
  void initState() {
    super.initState();
    _clock = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 32),
    );
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final model = await Kiosk.load();
      if (!mounted) return model.dispose();
      setState(() => _kiosk = model);
      unawaited(_clock.repeat());
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    _kiosk?.dispose();
    super.dispose();
  }

  void _reset() {
    _clock.value = 0;
    setState(() {
      _yaw = .48;
      _pitch = .48;
      _zoom = 1;
      _visible.addAll(_Layer.values);
      _clock.repeat();
    });
  }

  @override
  Widget build(BuildContext context) => Theme(
        data: ThemeData(
          brightness: Brightness.dark,
          colorScheme: ColorScheme.fromSeed(
            seedColor: _mint,
            brightness: Brightness.dark,
          ),
          scaffoldBackgroundColor: const Color(0xff0a1220),
        ),
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Surface lab'),
            backgroundColor: _panel,
            actions: [
              IconButton(
                tooltip: _clock.isAnimating ? 'Pause' : 'Play',
                onPressed: () => setState(() {
                  if (_clock.isAnimating) {
                    _clock.stop();
                  } else {
                    _clock.repeat();
                  }
                }),
                icon: Icon(_clock.isAnimating ? Icons.pause : Icons.play_arrow),
              ),
              IconButton(
                tooltip: 'Reset view',
                onPressed: _reset,
                icon: const Icon(Icons.replay),
              ),
            ],
          ),
          body: SafeArea(child: _body()),
        ),
      );

  Widget _body() {
    if (_error != null) {
      return Center(child: Text('Could not build the kiosk\n$_error'));
    }
    final model = _kiosk;
    if (model == null) return const Center(child: CircularProgressIndicator());
    final stage = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanUpdate: (event) => setState(() {
        _clock.stop();
        _yaw += event.delta.dx * .012;
        _pitch = (_pitch - event.delta.dy * .004).clamp(.15, .95);
      }),
      child: Column(
        children: [
          Expanded(
            child: ClipRect(
              child: CustomPaint(
                size: Size.infinite,
                painter: _KioskPainter(
                  model,
                  _clock,
                  yaw: _yaw,
                  pitch: _pitch,
                  zoom: _zoom,
                  visible: _visible,
                ),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Drag to rotate and tilt',
              style: TextStyle(color: Color(0xffaebcd1), fontSize: 13),
            ),
          ),
        ],
      ),
    );
    final controls = ColoredBox(
      color: _panel,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Column(
          children: [
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final layer in _Layer.values)
                  FilterChip(
                    label: Text(layer.label),
                    selected: _visible.contains(layer),
                    onSelected: (v) => setState(() {
                      if (v) {
                        _visible.add(layer);
                      } else {
                        _visible.remove(layer);
                      }
                    }),
                  ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 340),
              child: Row(
                children: [
                  const Icon(Icons.zoom_in, color: _mint),
                  Expanded(
                    child: Slider(
                      value: _zoom,
                      min: .75,
                      max: 2.5,
                      onChanged: (v) => setState(() => _zoom = v),
                    ),
                  ),
                  Text('${_zoom.toStringAsFixed(1)}×'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, bounds) {
        if (bounds.maxWidth > 580 && bounds.maxHeight < 450) {
          return Row(
            children: [
              Expanded(child: stage),
              SizedBox(width: 188, child: controls),
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: stage),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: bounds.maxHeight * .45),
              child: SizedBox(width: double.infinity, child: controls),
            ),
          ],
        );
      },
    );
  }
}

class _KioskPainter extends CustomPainter {
  _KioskPainter(
    this.model,
    this.clock, {
    required this.yaw,
    required this.pitch,
    required this.zoom,
    required this.visible,
  }) : super(repaint: clock);

  final Kiosk model;
  final Animation<double> clock;
  final double yaw;
  final double pitch;
  final double zoom;
  final Set<_Layer> visible;

  @override
  void paint(Canvas canvas, Size size) {
    final phase = clock.value * 2 * math.pi;
    final scale = zoom * math.min(size.width / 212, size.height / 220);
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2)
      ..scale(scale);
    model.paint(
      canvas,
      yaw: yaw + phase,
      pitch: pitch,
      phase: phase,
      surfaces: visible.contains(_Layer.surfaces),
      sign: visible.contains(_Layer.sign),
      lit: visible.contains(_Layer.light),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_KioskPainter oldDelegate) => true;
}
