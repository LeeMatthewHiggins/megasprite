import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:megasprite/src/cell_binner.dart';
import 'package:megasprite/src/sprite.dart';
import 'package:megasprite/src/sprite_atlas.dart';
import 'package:megasprite/src/sprite_batch.dart';
import 'package:megasprite/src/sprite_metrics.dart';
import 'package:megasprite/src/texture_buffer.dart';
import 'package:megasprite/src/texture_encoder.dart';
import 'package:megasprite/src/texture_layout.dart';

/// Experimental sprite renderer that uploads a grid of atlas references.
///
/// Keep one painter and shader per canvas. The first paint starts an upload
/// and draws nothing. Further paints draw the latest completed generation.
/// Supply a ticking `repaint` listenable for animation. For a static scene,
/// keep a stable [frameId] and repaint after [pendingUpload] completes.
///
/// On Flutter web, rasterize any recorded [ui.Picture] before reusing the
/// shader with a new layout. Skwasm shares the shader's mutable uniforms
/// with earlier recordings.
///
/// ```dart
/// final program = await MegaSpriteShaderPainter.loadProgram();
/// final shader = program.fragmentShader();
/// final painter = MegaSpriteShaderPainter(
///   atlas: atlas,
///   shader: shader,
///   sprites: sprites,
///   cellSize: 16,
///   repaint: clock,
/// );
/// ```
///
/// Each cell retains its first 255 references. Later retained sprites draw
/// over earlier ones. Use [onFrameDrawn] to check [SpriteMetrics.coverage].
/// Supply integer coordinates. Destination dimensions must be 1–255 pixels,
/// and the destination origin relative to **each** intersecting cell must
/// fit in −128…127 on both axes. Atlas region dimensions must be 1–8191
/// pixels. Coverage reports cell capacity loss only.
///
/// When replacing or unmounting this painter, call [dispose] and then
/// dispose your [shader]. The caller also manages the lifetime of [atlas].
class MegaSpriteShaderPainter extends CustomPainter {
  /// Reads [sprites] on each upload. Use [MegaSpriteShaderPainter.batch]
  /// for reusable buffers when updating many sprites per frame.
  MegaSpriteShaderPainter({
    required this.sprites,
    required this.atlas,
    required this.shader,
    required this.cellSize,
    this.onBeforePaint,
    this.onMetricsUpdate,
    this.frameId,
    this.onFrameDrawn,
    super.repaint,
  })  : _batch = null,
        assert(cellSize > 0, 'cellSize must be positive');

  /// Read a reusable batch during paint. It is safe to change the batch once
  /// paint returns, even while the previous upload is pending. Advance
  /// [frameId] when changing data if using explicit frame IDs.
  MegaSpriteShaderPainter.batch({
    required SpriteBatch batch,
    required this.atlas,
    required this.shader,
    required this.cellSize,
    this.onBeforePaint,
    this.onMetricsUpdate,
    this.frameId,
    this.onFrameDrawn,
    super.repaint,
  })  : sprites = const [],
        _batch = batch,
        assert(cellSize > 0, 'cellSize must be positive');

  /// Loads the shader bundled with the MegaSprite package.
  ///
  /// A program can be shared. Call [ui.FragmentProgram.fragmentShader] for
  /// each painter so each has its own mutable uniforms and samplers.
  static Future<ui.FragmentProgram> loadProgram() =>
      ui.FragmentProgram.fromAsset(
        'packages/megasprite/${SpriteTextureLayout.shaderAsset}',
      );

  /// Whether the grid fits the shader's position texture layout.
  /// This checks dimensions only. Individual cells can still overflow.
  static bool supportsGrid(Size size, int cellSize) {
    if (size.isEmpty || !size.isFinite || cellSize <= 0) return false;
    final totalCells =
        (size.width / cellSize).ceil() * (size.height / cellSize).ceil();
    return totalCells <= SpriteTextureLayout.maxCells;
  }

  /// The input list. Empty when constructed with [MegaSpriteShaderPainter.batch].
  final List<Sprite> sprites;
  final SpriteBatch? _batch;
  int get _length => _batch?.length ?? sprites.length;

  /// The caller-owned image page sampled by every sprite.
  final SpriteAtlas atlas;

  /// A caller-owned instance created from [loadProgram].
  final ui.FragmentShader shader;

  /// Positive cell side length in logical pixels. Check [supportsGrid]
  /// before painting. Larger cells reduce grid size but increase occupancy.
  final int cellSize;

  /// Runs synchronously before reading the input, even during a pending upload.
  final void Function()? onBeforePaint;

  /// Reports a newly encoded frame, before its asynchronous upload completes.
  final void Function(SpriteMetrics)? onMetricsUpdate;

  /// Returns the scene version after [onBeforePaint]. Change this ID whenever
  /// sprite data changes. An unchanged ID reuses the completed upload.
  ///
  /// Without this callback every idle paint initiates an upload, numbered
  /// consecutively from zero. While busy, later requests wait for another paint.
  final int Function()? frameId;

  /// Called after issuing a canvas draw, including repeated draws of the same
  /// upload. Both arguments describe the texture used for that draw, which may
  /// lag the latest [frameId]. This does not signal GPU presentation.
  final void Function(int frameId, SpriteMetrics metrics)? onFrameDrawn;

  /// Resolves when the current upload settles. This does not schedule a paint.
  /// To draw a static scene, paint once, await this future, then paint again.
  Future<void> get pendingUpload => _pendingUpload ?? Future<void>.value();

  Future<void>? _pendingUpload;
  _UploadedFrame? _current;
  int _nextId = 0;
  bool _disposed = false;
  SpriteTextureEncoder? _encoder;
  final _paint = Paint();

  @override
  void paint(Canvas canvas, Size size) {
    if (_disposed) return;
    onBeforePaint?.call();

    if (_length == 0 || size.isEmpty || _disposed) {
      _reset();
      return;
    }

    _ensureUpload(size);
    final current = _current;
    if (current != null) _draw(canvas, size, current);
  }

  void _ensureUpload(Size size) {
    final encoder = _encoder;
    if (encoder != null &&
        (encoder.binner.canvasWidth != size.width ||
            encoder.binner.canvasHeight != size.height)) {
      _reset();
    }

    final requestedId = frameId?.call();
    if (_pendingUpload == null &&
        (requestedId == null || _current?.id != requestedId)) {
      final encoder = _encoder ??= _createEncoder(size);
      _pendingUpload = _upload(encoder, requestedId ?? _nextId++).whenComplete(
        () {
          _pendingUpload = null;
        },
      );
    }
  }

  void _draw(Canvas canvas, Size size, _UploadedFrame current) {
    final positions = current.texture;
    _paint.shader = shader
      ..setFloat(0, _encoder!.binner.gridColumns.toDouble())
      ..setFloat(1, atlas.image.width.toDouble())
      ..setFloat(2, atlas.image.height.toDouble())
      ..setFloat(3, positions.width.toDouble())
      ..setFloat(4, positions.height.toDouble())
      ..setFloat(5, cellSize.toDouble())
      ..setFloat(6, current.layout.source.width)
      ..setFloat(7, current.layout.source.height)
      ..setFloat(8, current.layout.destination.width)
      ..setFloat(9, current.layout.destination.height)
      ..setImageSampler(0, atlas.image)
      ..setImageSampler(1, positions);

    canvas.drawRect(Offset.zero & size, _paint);
    onFrameDrawn?.call(current.id, current.metrics!);
  }

  SpriteTextureEncoder _createEncoder(Size size) {
    final columns = (size.width / cellSize).ceil();
    final rows = (size.height / cellSize).ceil();
    final totalCells = columns * rows;
    if (totalCells > SpriteTextureLayout.maxCells) {
      throw UnsupportedError(
        'Grid needs $totalCells cells but the position texture supports '
        '${SpriteTextureLayout.maxCells}. Increase cellSize.',
      );
    }
    return SpriteTextureEncoder(
      binner: SpriteCellBinner(
        canvasWidth: size.width,
        canvasHeight: size.height,
        spriteCount: _length,
        cellSize: cellSize,
        trackCoverage: onMetricsUpdate != null || onFrameDrawn != null,
      ),
    );
  }

  Future<void> _upload(SpriteTextureEncoder encoder, int id) async {
    final binner = encoder.binner;
    final batch = _batch;
    final pixels =
        batch == null ? encoder.encode(sprites) : encoder.encodeBatch(batch);
    final actualCounts = encoder.counts;

    SpriteMetrics? metrics;
    if (onMetricsUpdate != null || onFrameDrawn != null) {
      final totalSprites = actualCounts.reduce((a, b) => a + b);
      metrics = SpriteMetrics(
        avgSpritesPerCell: totalSprites / actualCounts.length,
        maxSpritesPerCell: encoder.peak,
        positionTextureWidth: binner.totalCells,
        positionTextureHeight: encoder.height,
        gridColumns: binner.gridColumns,
        gridRows: binner.gridRows,
        cellCounts: List<int>.unmodifiable(actualCounts),
        coverage: binner.coverage,
      );
      onMetricsUpdate?.call(metrics);
    }

    final texture =
        await uploadTexture(pixels, binner.totalCells, encoder.height);

    // Reset detaches the encoder on resize, clear or disposal. Its outstanding
    // upload must never replace the next viewport's texture.
    if (!identical(_encoder, encoder)) {
      texture.dispose();
      return;
    }
    final previous = _current;
    _current = _UploadedFrame(id, texture, metrics, encoder.layout);
    previous?.texture.dispose();
  }

  void _reset() {
    _paint.shader = null;
    _current?.texture.dispose();
    _current = null;
    _encoder = null;
  }

  /// Releases the current texture and discards any upload completing later.
  ///
  /// The caller retains ownership of [atlas], [shader] and the input buffers.
  void dispose() {
    _disposed = true;
    _reset();
  }

  @override
  bool shouldRepaint(MegaSpriteShaderPainter oldDelegate) =>
      oldDelegate.sprites != sprites ||
      oldDelegate._batch != _batch ||
      oldDelegate.cellSize != cellSize ||
      oldDelegate.atlas != atlas ||
      oldDelegate.shader != shader ||
      oldDelegate.frameId != frameId;
}

class _UploadedFrame {
  const _UploadedFrame(this.id, this.texture, this.metrics, this.layout);

  final int id;
  final ui.Image texture;
  final SpriteTextureLayout layout;
  final SpriteMetrics? metrics;
}
