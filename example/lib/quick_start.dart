import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';

/// From the example directory, run `flutter run -t lib/quick_start.dart`.
void main() => runApp(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: const QuickStartPage(),
      ),
    );

const _count = 2048;
const _world = Size(512, 320);
const _colors = [
  Color(0xff5eead4),
  Color(0xff8eaaff),
  Color(0xfff790b5),
  Color(0xffffc96b),
];
final _tiles = List.generate(
  _colors.length,
  (i) => Rect.fromLTWH(i * 5.0, 0, 5, 5),
);

// Four five-pixel stars on a transparent strip. An existing sprite sheet
// can replace this step with SpriteAtlas.fromAsset and its tile rectangles.
SpriteAtlas _makeAtlas() {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint()..isAntiAlias = false;
  for (final color in _colors) {
    paint.color = color;
    canvas
      ..drawRect(const Rect.fromLTWH(0, 2, 5, 1), paint)
      ..drawRect(const Rect.fromLTWH(2, 0, 1, 5), paint)
      ..drawRect(const Rect.fromLTWH(1, 1, 3, 3), paint)
      ..drawRect(const Rect.fromLTWH(2, 2, 1, 1), paint..color = Colors.white)
      ..translate(5, 0);
  }
  final picture = recorder.endRecording();
  try {
    return SpriteAtlas(image: picture.toImageSync(5 * _colors.length, 5));
  } finally {
    picture.dispose();
  }
}

/// The same orbit animation rendered with a sprite list or a reusable batch.
class QuickStartPage extends StatefulWidget {
  /// Creates the self-contained MegaSprite example.
  const QuickStartPage({super.key});

  @override
  State<QuickStartPage> createState() => _QuickStartPageState();
}

class _QuickStartPageState extends State<QuickStartPage>
    with SingleTickerProviderStateMixin {
  final _atlas = _makeAtlas();
  final _sprites = <Sprite>[];
  late final AnimationController _clock;
  late final MegaSpriteAtlasPainter _atlasPainter;
  MegaSpriteShaderPainter? _shaderPainter;
  var _useShader = false;
  Object? _loadError;

  @override
  void initState() {
    super.initState();
    _clock =
        AnimationController(vsync: this, duration: const Duration(seconds: 24))
          ..repeat();
    // Keep both painters alive. Only the mounted one listens to the clock.
    _atlasPainter = MegaSpriteAtlasPainter(
      atlas: _atlas,
      sprites: _sprites,
      repaint: _clock,
      onBeforePaint: _update,
    );
    unawaited(_prepareShader());
  }

  Future<void> _prepareShader() async {
    try {
      final program = await MegaSpriteShaderPainter.loadProgram();
      if (!mounted) return;
      final batch = SpriteBatch(_count);
      setState(() {
        _shaderPainter = MegaSpriteShaderPainter.batch(
          atlas: _atlas,
          batch: batch,
          shader: program.fragmentShader(),
          cellSize: 16,
          repaint: _clock,
          onBeforePaint: () => _update(batch),
        );
      });
    } on Object catch (error) {
      if (mounted) setState(() => _loadError = error);
    }
  }

  // Time drives both paths. The shader displays the last completed upload.
  void _update([SpriteBatch? batch]) {
    final phase = _clock.value * 2 * math.pi;
    if (batch == null) _sprites.clear();
    for (var i = 0; i < _count; i++) {
      final arm = i % _tiles.length;
      final radius = 20 + 210 * math.sqrt(i / _count);
      final angle = phase +
          arm * math.pi / 2 +
          radius / 36 +
          0.35 * math.sin(2.4 * i + phase);
      final x =
          ((_world.width - 5) / 2 + radius * math.cos(angle)).roundToDouble();
      final y = ((_world.height - 5) / 2 + 0.62 * radius * math.sin(angle))
          .roundToDouble();
      if (batch == null) {
        _sprites.add(
          Sprite(rect: Rect.fromLTWH(x, y, 5, 5), sourceRect: _tiles[arm]),
        );
      } else {
        batch.setSprite(
          i,
          x: x,
          y: y,
          width: 5,
          height: 5,
          sourceRect: _tiles[arm],
        );
      }
    }
  }

  @override
  void dispose() {
    _clock.dispose();
    _atlasPainter.dispose();
    _shaderPainter?.dispose();
    _shaderPainter?.shader.dispose(); // The caller owns the shader and atlas.
    _atlas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Orbit · 2,048 sprites')),
        backgroundColor: const Color(0xff0b1022),
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: FittedBox(
                  child: CustomPaint(
                    size: _world,
                    painter: _useShader ? _shaderPainter : _atlasPainter,
                  ),
                ),
              ),
              if (_loadError != null) Text('Shader unavailable: $_loadError'),
              Padding(
                padding: const EdgeInsets.all(16),
                child: SegmentedButton<bool>(
                  segments: [
                    const ButtonSegment(value: false, label: Text('Atlas')),
                    ButtonSegment(
                      value: true,
                      label: const Text('Shader'),
                      enabled: _shaderPainter != null,
                    ),
                  ],
                  selected: {_useShader},
                  onSelectionChanged: (choice) =>
                      setState(() => _useShader = choice.single),
                ),
              ),
            ],
          ),
        ),
      );
}
