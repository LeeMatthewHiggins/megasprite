import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';

void main() => runApp(const MaterialApp(home: AtlasRoundTripPage()));

Future<SourceSprite> _coin(int index) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  const colors = [Color(0xff40dfbb), Color(0xffffbe37), Color(0xffff696d)];
  const centre = Offset(20, 20);
  final paint = Paint()..color = colors[index];
  canvas
    ..drawCircle(centre, 16, paint)
    ..drawCircle(centre, 12, paint..color = const Color(0xff192441))
    ..drawCircle(centre, 9, paint..color = colors[index])
    ..drawCircle(const Offset(18, 17), 3, paint..color = Colors.white);
  final picture = recorder.endRecording();
  final image = await picture.toImage(40, 40);
  picture.dispose();
  try {
    final bytes = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    return SourceSprite(
      identifier: 'coin-$index',
      imageBytes: bytes.buffer.asUint8List(),
    );
  } finally {
    image.dispose();
  }
}

/// Build a single page from three PNGs and return a separately owned reload.
Future<ZipAtlasLoadResult> packCoins() async {
  final inputs = [for (var i = 0; i < 3; i++) await _coin(i)];
  final result = await AtlasBuilder(
    sizePreset: AtlasSizePreset.size512,
    padding: 2,
  ).build(inputs);
  try {
    final bytes = await ZipAtlasExporter().export(result);
    return await ZipAtlasLoader().load(bytes);
  } finally {
    result.dispose();
  }
}

/// Draws the ZIP contents with the original transparent margins restored.
class AtlasRoundTripPage extends StatefulWidget {
  /// The complete round trip runs in memory.
  const AtlasRoundTripPage({super.key});

  @override
  State<AtlasRoundTripPage> createState() => _AtlasRoundTripPageState();
}

class _AtlasRoundTripPageState extends State<AtlasRoundTripPage> {
  ZipAtlasLoadResult? _loaded;
  List<Sprite>? _sprites;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final loaded = await packCoins();
      if (!mounted) {
        loaded.dispose();
        return;
      }
      final sprites = [
        for (var i = 0; i < loaded.spriteLocations.length; i++)
          loaded.spriteLocations[i].sprite.copyWithPosition(40.0 * i, 0),
      ];
      setState(() {
        _loaded = loaded;
        _sprites = sprites;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    _loaded?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Pack and reload')),
        body: Center(
          child: _error != null
              ? Text('Atlas build failed\n$_error')
              : _sprites == null
                  ? const CircularProgressIndicator()
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 480,
                          height: 160,
                          child: FittedBox(
                            child: MegaSpriteLayer(
                              atlas: _loaded!.atlas,
                              sprites: _sprites!,
                              size: const Size(120, 40),
                            ),
                          ),
                        ),
                        const Text(
                          '3 PNGs  →  1 atlas page  →  ZIP  →  3 sprites',
                        ),
                      ],
                    ),
        ),
      );
}
