import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:megasprite/megasprite.dart' show GridCell;
import 'package:megasprite_example/ideas/island_grid.dart';
import 'package:megasprite_example/ideas/scene.dart';

const _sea = Color(0xff091525);
const _ink = Color(0xff09111e);
const _mint = Color(0xff68ebd6);
const _mist = Color(0xffadc0d5);
const _gold = Color(0xffffcb7b);
const _blue = Color(0xff709dff);
const _start = Offset(2, 2);
const _initialSpan = 2.0;
const _mapTile = 36.0;

/// Direct entry point for the grid sample.
void main() => runApp(
      const MaterialApp(
        debugShowCheckedModeBanner: false,
        home: ShadowGridPage(),
      ),
    );

/// Pan between independently lit, editable islands. The map shows residency.
class ShadowGridPage extends StatefulWidget {
  /// The grid loads only what the current view needs.
  const ShadowGridPage({this.autoPan = false, super.key});

  /// Start with the same horizontal sweep as the native benchmark.
  final bool autoPan;

  @override
  State<ShadowGridPage> createState() => _ShadowGridState();
}

class _ShadowGridState extends State<ShadowGridPage>
    with SingleTickerProviderStateMixin {
  final _world = IslandWorld(
    predictive: true,
    sharePhases: true,
    reuseShadows: true,
  );
  late final Ticker _clock;
  Offset _focus = _start;
  double _span = _initialSpan;
  Offset _anchor = Offset.zero;
  double _startSpan = _initialSpan;
  Rect? _scheduled;
  Duration? _sampled;
  int? _sweep;

  @override
  void initState() {
    super.initState();
    if (widget.autoPan) _startPan();
    _clock = createTicker((_) {
      // Leave the paint pass free to draw the last complete images.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_clock.isActive) return;
        final step = _sweep;
        if (step != null && _world.grid.loaded.isNotEmpty) {
          setState(() {
            _sweep = step + 1;
            _focus = sweepFocus(step + 1);
            _scheduled = Rect.fromCenter(center: _focus, width: 2, height: 2);
          });
        }
        _track();
        _world.advance();
      });
    })
      ..start();
  }

  void _track() {
    final viewport = _scheduled;
    final now = SchedulerBinding.instance.currentSystemFrameTimeStamp;
    if (_sampled == now || viewport == null) return;
    _sampled = now;
    _world.track(viewport, now);
  }

  void _stopPrediction() {
    _world.resetForecast();
    final viewport = _scheduled;
    if (viewport != null) _world.grid.update(viewport);
  }

  void _startPan() {
    _sweep = 0;
    _focus = sweepFocus(0);
    _span = _initialSpan;
  }

  void _togglePan() => setState(() {
        _stopPrediction();
        if (_sweep == null) {
          _startPan();
          if (!_clock.isActive) _clock.start();
        } else {
          _sweep = null;
        }
      });

  @override
  void dispose() {
    _clock.dispose();
    _world.dispose();
    super.dispose();
  }

  void _window(Rect viewport) {
    if (_scheduled == viewport) return;
    _scheduled = viewport;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // The first frame and paused camera moves have no animation callback.
      if (mounted && viewport == _scheduled) _track();
    });
  }

  void _move(Offset focus, double span, {bool drag = false}) => setState(() {
        if (!drag || _sweep != null) _stopPrediction();
        _sweep = null;
        _focus = focus;
        _span = span;
      });

  void _zoom(IslandCamera camera, Offset anchor, Offset point, double span) {
    final next = span.clamp(.85, 4.0);
    _move(camera.focusFor(anchor, point, next), next, drag: next == _span);
  }

  void _toggle() => setState(() {
        _stopPrediction();
        if (_clock.isActive) {
          _clock.stop();
        } else {
          _clock.start();
        }
      });

  @override
  Widget build(BuildContext context) => Theme(
        data: ThemeData.dark().copyWith(
          scaffoldBackgroundColor: _ink,
          iconTheme: const IconThemeData(color: _mist),
        ),
        child: Scaffold(
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final compact = box.maxHeight < 520;
                return Column(
                  children: [
                    SizedBox(
                      height: compact ? 44 : 58,
                      child: _header(context),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (_, area) => _layout(area.biggest),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

  Widget _header(BuildContext context) => Row(
        children: [
          if (Navigator.canPop(context))
            const BackButton()
          else
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14),
              child: Icon(Icons.grid_view_rounded, color: _mint),
            ),
          const Expanded(
            child: Text(
              'Shadow grid',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                letterSpacing: -.5,
              ),
            ),
          ),
          ListenableBuilder(
            listenable: _world,
            builder: (_, __) => IconButton(
              tooltip: 'Undo cut',
              onPressed: _world.canUndo ? _world.undo : null,
              icon: const Icon(Icons.undo_rounded),
            ),
          ),
          IconButton(
            tooltip: _clock.isActive ? 'Pause' : 'Play',
            icon: Icon(
              _clock.isActive ? Icons.pause_rounded : Icons.play_arrow_rounded,
            ),
            onPressed: _toggle,
          ),
          IconButton(
            tooltip: 'Reset camera',
            icon: const Icon(Icons.center_focus_strong_rounded),
            onPressed: () => _move(_start, _initialSpan),
          ),
          const SizedBox(width: 6),
        ],
      );

  Widget _layout(Size available) {
    final wide = available.width > available.height;
    final controls = wide ? 238.0 : 228.0;
    final side = math.min(
      available.shortestSide,
      math.max(available.longestSide - controls, available.longestSide * .57),
    );
    if (side <= 0) {
      _window(Rect.zero);
      return const SizedBox.shrink();
    }
    final camera = IslandCamera(Size.square(side), _focus, _span);
    _window(camera.viewport);
    return ListenableBuilder(
      listenable: _world,
      builder: (_, __) => Flex(
        direction: wide ? Axis.horizontal : Axis.vertical,
        children: [
          SizedBox.square(
            dimension: side,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _stage(camera),
            ),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Flex(
                    mainAxisSize: MainAxisSize.min,
                    direction: wide ? Axis.vertical : Axis.horizontal,
                    children: [
                      _map(camera),
                      const SizedBox.square(dimension: 24),
                      _status(camera),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _stage(IslandCamera camera) => Stack(
        fit: StackFit.expand,
        children: [
          Listener(
            onPointerSignal: (event) {
              if (event is PointerScrollEvent) {
                final p = event.localPosition;
                _zoom(
                  camera,
                  camera.world(p),
                  p,
                  _span * math.exp(event.scrollDelta.dy * .0015),
                );
              }
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _world.cut(camera, d.localPosition),
              onScaleStart: (d) {
                if (_sweep != null) _togglePan();
                _anchor = camera.world(d.localFocalPoint);
                _startSpan = _span;
              },
              onScaleEnd: (_) => _stopPrediction(),
              onScaleUpdate: (d) => _zoom(
                camera,
                _anchor,
                d.localFocalPoint,
                _startSpan / d.scale,
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Cache the grid, labels and background between light ticks.
                  for (final background in [true, false])
                    RepaintBoundary(
                      child: CustomPaint(
                        painter: IslandPainter(
                          _world,
                          camera,
                          background: background,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (_world.failed)
            Center(
              child: FilledButton.icon(
                onPressed: _world.retry,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry lighting'),
              ),
            )
          else if (_world.grid.visible.any(
            (cell) => !_world.grid.loaded.containsKey(cell),
          ))
            const Align(
              alignment: Alignment.topCenter,
              child: LinearProgressIndicator(color: _mint, minHeight: 2),
            ),
        ],
      );

  Widget _status(IslandCamera camera) {
    final grid = _world.grid;
    final n = grid.loaded.length;
    final visible = grid.visible.where(grid.loaded.containsKey).length;
    final lights = (visible * IslandWorld.lights).toString();
    final count =
        lights.length < 4 ? lights : '${lights[0]},${lights.substring(1)}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '$n / 16 islands loaded',
          style: const TextStyle(
            color: _mint,
            fontSize: 18,
            fontWeight: FontWeight.bold,
            letterSpacing: -.3,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Text(
          '$count of 6,144 lights',
          style: const TextStyle(fontSize: 14, height: 1.6),
        ),
        Text(
          '$visible visible  ·  ${n - visible} prefetched',
          style: const TextStyle(color: _blue, fontSize: 13, height: 1.5),
        ),
        const SizedBox(height: 10),
        const Text(
          'Drag to pan · Tap stone to cut\nTap a map square to focus',
          style: TextStyle(color: _mist, fontSize: 13, height: 1.45),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton.icon(
              onPressed: _togglePan,
              icon: Icon(
                _sweep == null ? Icons.fast_forward : Icons.stop_rounded,
              ),
              label: Text(_sweep == null ? 'Fast pan' : 'Stop pan'),
              style: TextButton.styleFrom(foregroundColor: _mint),
            ),
            TextButton.icon(
              onPressed: () => setState(() {
                _world.predictive = !_world.predictive;
                _stopPrediction();
              }),
              icon: Icon(
                _world.predictive
                    ? Icons.check_box_rounded
                    : Icons.check_box_outline_blank_rounded,
              ),
              label: const Text('Predict'),
              style: TextButton.styleFrom(foregroundColor: _blue),
            ),
          ],
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final zoom in [false, true]) ...[
              if (zoom)
                SizedBox(
                  width: 72,
                  child: Text(
                    '${(200 / _span).round()}%',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              IconButton.filledTonal(
                tooltip: zoom ? 'Zoom in' : 'Zoom out',
                icon: Icon(zoom ? Icons.add : Icons.remove),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xff1b3249),
                  foregroundColor: _mint,
                ),
                onPressed: (zoom ? _span <= .85 : _span >= 4)
                    ? null
                    : () => _move(
                          camera.viewport.center,
                          (_span * (zoom ? .7 : 1 / .7)).clamp(.85, 4.0),
                        ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _map(IslandCamera camera) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final p = d.localPosition / _mapTile;
          _move(Offset(p.dx.floor() + .5, p.dy.floor() + .5), 1);
        },
        child: Semantics(
          label: 'Island map. Tap a square to focus on that island.',
          child: CustomPaint(
            painter: _Overview(_world, camera.viewport),
            size: const Size.square(4 * _mapTile),
          ),
        ),
      );
}

class _Overview extends CustomPainter {
  _Overview(this.world, this.viewport);
  final IslandWorld world;
  final Rect viewport;

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint();
    for (var y = 0; y < 4; y++) {
      for (var x = 0; x < 4; x++) {
        final cell = (x: x, y: y);
        final box =
            Rect.fromLTWH(x * _mapTile, y * _mapTile, _mapTile, _mapTile);
        pen.color = world.grid.loaded.containsKey(cell)
            ? world.grid.visible.contains(cell)
                ? const Color(0xff2e938e)
                : _blue
            : world.grid.needed.contains(cell)
                ? const Color(0xff475771)
                : const Color(0xff1b3249);
        canvas.drawRRect(
          RRect.fromRectAndRadius(box.deflate(1.5), const Radius.circular(4)),
          pen,
        );
        if (world.cuts(cell).isNotEmpty) {
          canvas.drawCircle(box.center, 3, pen..color = _gold);
        }
      }
    }
    canvas.drawRect(
      Rect.fromPoints(
        viewport.topLeft * _mapTile,
        viewport.bottomRight * _mapTile,
      ),
      pen
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = _mint,
    );
  }

  @override
  bool shouldRepaint(_Overview oldDelegate) => true;
}

/// The demo and the native camera benchmark draw the same two passes.
class IslandPainter extends CustomPainter {
  /// Draw either static labels and ocean or the animated volumes.
  IslandPainter(this.world, this.camera, {required this.background})
      : super(repaint: background ? null : world.frames);

  /// Whether to paint the static pass.
  final bool background;

  /// Island resources and edit histories.
  final IslandWorld world;

  /// Screen mapping for this paint.
  final IslandCamera camera;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    canvas
      ..save()
      ..clipRect(bounds);
    if (background) canvas.drawColor(_sea, BlendMode.src);
    final pen = Paint();
    for (final cell in camera.cells) {
      final box = camera.bounds(cell);
      if (!box.overlaps(bounds)) continue;
      canvas
        ..save()
        ..clipRect(box, doAntiAlias: false)
        ..translate(box.left, box.top);
      _paintCell(canvas, cell, box.size, pen);
      canvas.restore();
    }
    canvas.restore();
  }

  void _paintCell(Canvas canvas, GridCell cell, Size size, Paint pen) {
    final box = Offset.zero & size;
    final island = world.grid.loaded[cell];
    if (!background) {
      if (island != null) {
        final scene = island.scene;
        island.volume.draw(canvas, scene, Projection(size, scene));
      }
      return;
    }
    final center = box.center;
    const glow = RadialGradient(
      colors: [Color(0xff154e58), _sea],
      radius: .62,
    );
    final shader = glow.createShader(box);
    canvas.drawRect(box, pen..shader = shader);
    pen.shader = null;
    shader.dispose();
    pen.color = const Color(0x505b95a9);
    canvas
      ..drawLine(box.topLeft, box.topRight, pen)
      ..drawLine(box.topLeft, box.bottomLeft, pen);
    if (island != null) {
      final scene = island.scene;
      final view = Projection(size, scene);
      canvas.drawOval(
        Rect.fromCenter(
          center: view.origin,
          width: view.scale * 93,
          height: view.scale * 87 * view.pitch,
        ),
        pen..color = const Color(0x7d041127),
      );
    } else {
      canvas.drawCircle(center, 4, pen..color = _mint);
    }
    TextPainter(
      text: TextSpan(
        text: '${'ABCD'[cell.x]}${cell.y + 1}',
        style: TextStyle(
          fontSize: 13,
          color: world.cuts(cell).isEmpty ? _mist : _gold,
          fontWeight: FontWeight.w600,
          letterSpacing: 1.3,
        ),
      ),
      textDirection: TextDirection.ltr,
    )
      ..layout()
      ..paint(canvas, const Offset(12, 10))
      ..dispose();
  }

  @override
  bool shouldRepaint(IslandPainter oldDelegate) => true;
}
