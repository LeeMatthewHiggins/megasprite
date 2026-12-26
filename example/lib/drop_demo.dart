import 'dart:async';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';

void main() => runApp(const MaterialApp(home: DropDemo()));

/// Desktop drop target for a trusted local image or atlas archive.
class DropDemo extends StatefulWidget {
  /// Animates 50 instances using one atlas painter.
  const DropDemo({super.key});

  @override
  State<DropDemo> createState() => _DropDemoState();
}

class _DropDemoState extends State<DropDemo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _clock;
  MegaSpriteAtlasPainter? _painter;
  bool _dragging = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _clock =
        AnimationController(vsync: this, duration: const Duration(seconds: 12));
  }

  Future<void> _load(DropDoneDetails details) async {
    if (details.files.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
      _dragging = false;
    });
    SpriteAtlas? atlas;
    try {
      final file = details.files.first;
      var bytes = await file.readAsBytes();
      final sources = <Sprite>[];
      if (file.name.toLowerCase().endsWith('.zip')) {
        try {
          final result = await ZipAtlasLoader().load(bytes);
          atlas = result.atlas;
          sources.addAll(result.spriteLocations.map((item) => item.sprite));
        } on ZipAtlasException {
          // Preserve the plain image ZIP shortcut without masking a bad atlas.
          final files = ZipDecoder().decodeBytes(bytes).files;
          if (files.any((f) => f.name.endsWith('.json'))) rethrow;
          final image = files.firstWhere(
            (f) =>
                f.isFile &&
                RegExp(r'\.(png|jpe?g|webp)$', caseSensitive: false)
                    .hasMatch(f.name),
          );
          bytes = Uint8List.fromList(image.content as List<int>);
        }
      }
      atlas ??= await SpriteAtlas.fromBytes(bytes);
      if (!mounted) return;
      if (sources.isEmpty) {
        final image = atlas.image;
        final rect = Rect.fromLTWH(
          0,
          0,
          image.width.toDouble(),
          image.height.toDouble(),
        );
        sources.add(Sprite(rect: rect, sourceRect: rect));
      }
      final sprites = <Sprite>[];
      final next = MegaSpriteAtlasPainter(
        atlas: atlas,
        sprites: sprites,
        repaint: _clock,
        onBeforePaint: () {
          sprites.clear();
          for (var i = 0; i < 50; i++) {
            final src = sources[i % sources.length];
            final region = src.sourceRect;
            if (region.isEmpty) continue;
            final w = src.rotated ? region.height : region.width;
            final h = src.rotated ? region.width : region.height;
            final scale = 42 / max(w, h);
            final angle = 2 * pi * _clock.value;
            sprites.add(
              Sprite(
                sourceRect: region,
                rotated: src.rotated,
                rect: Rect.fromLTWH(
                  295 + 290 * cos(i * 3.57 + (1 + i % 3) * angle),
                  160 + 155 * sin(i * 1.33 + (1 + i % 4) * angle),
                  w * scale,
                  h * scale,
                ),
              ),
            );
          }
        },
      );
      _clear();
      _painter = next;
      atlas = null; // Ownership passes to this state.
      unawaited(_clock.repeat());
    } on Object catch (error) {
      _error = 'Could not load file\n$error';
    } finally {
      atlas?.dispose();
      if (mounted) setState(() => _loading = false);
    }
  }

  void _clear() {
    _clock.stop();
    _painter?.dispose();
    _painter?.atlas.dispose();
    _painter = null;
    _error = null;
  }

  @override
  void dispose() {
    _clear();
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('Drop a file'),
          actions: [
            if (_painter != null)
              IconButton(
                onPressed: () => setState(_clear),
                tooltip: 'Clear sprites',
                icon: const Icon(Icons.close),
              ),
          ],
        ),
        body: DropTarget(
          onDragEntered: (_) => setState(() => _dragging = true),
          onDragExited: (_) => setState(() => _dragging = false),
          onDragDone: (details) => unawaited(_load(details)),
          child: ColoredBox(
            color: _dragging ? const Color(0x3355eacc) : Colors.transparent,
            child: Center(
              child: _loading
                  ? const CircularProgressIndicator()
                  : _error != null || _painter == null || _dragging
                      ? Text(
                          _error ??
                              'Drop an image or single-page atlas ZIP here',
                          textAlign: TextAlign.center,
                        )
                      : FittedBox(
                          child: CustomPaint(
                            painter: _painter,
                            size: const Size(640, 360),
                          ),
                        ),
            ),
          ),
        ),
      );
}
