import 'dart:math' as math;
import 'dart:ui';

/// Reuses one local drawing across placements, camera turns and frames.
///
/// Keep one cache per distinct design, such as a shop sign shared by several
/// buildings. Paint moving parts separately and call [dispose] at teardown.
class SpriteSurfaceCache {
  /// Records a resolution-independent [Picture] and replays it at any zoom.
  SpriteSurfaceCache() : _limit = null;

  /// Also caches one raster image, with each axis limited to [maxDimension].
  ///
  /// Resolution grows in powers of two as the surface gets larger, retaining
  /// the highest resolution until the drawing changes or [clear] is called.
  /// Choose a limit between 1 and 8192 pixels that fits the target device.
  /// Perspective and views beyond the limit use the original picture.
  /// Rasterize self-contained art that blends over a transparent background.
  SpriteSurfaceCache.raster({int maxDimension = 2048}) : _limit = maxDimension {
    RangeError.checkValueInInterval(maxDimension, 1, 8192, 'maxDimension');
  }

  final int? _limit;
  Picture? _picture;
  Image? _image;
  Size? _size;
  Object? _revision;
  bool _disposed = false;
  bool _recording = false;
  static final _filter = Paint()..filterQuality = FilterQuality.medium;

  /// Pixel dimensions of the retained image, if any.
  Size? get rasterSize {
    final image = _image;
    if (image == null) return null;
    return Size(image.width.toDouble(), image.height.toDouble());
  }

  /// Paints at the current canvas origin, clipped to [size].
  ///
  /// [draw] receives an untransformed local canvas. It runs only on the first
  /// paint, after [clear], or when [size] or [revision] changes by equality.
  /// Use an immutable revision that includes every input to the drawing.
  /// Callback identity is ignored. For raster caching, pass [devicePixelRatio]
  /// only if the canvas transform does not already include device scaling.
  void paint(
    Canvas canvas,
    Size size,
    void Function(Canvas, Size) draw, {
    Object? revision,
    double devicePixelRatio = 1,
  }) {
    if (_disposed) throw StateError('SpriteSurfaceCache has been disposed');
    if (!size.isFinite || size.isEmpty) throw ArgumentError.value(size, 'size');
    if (!devicePixelRatio.isFinite || devicePixelRatio <= 0) {
      throw ArgumentError.value(devicePixelRatio, 'devicePixelRatio');
    }
    _ensurePicture(size, revision, draw);
    final limit = _limit;
    final image =
        limit == null ? null : _raster(canvas, size, devicePixelRatio, limit);
    if (image == null) {
      canvas.drawPicture(_picture!);
    } else {
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        _filter,
      );
    }
  }

  void _ensurePicture(
    Size size,
    Object? revision,
    void Function(Canvas, Size) draw,
  ) {
    if (_recording) throw StateError('Recursive surface drawing');
    if (_size == size && _revision == revision) return;
    final recorder = PictureRecorder();
    final local = Canvas(recorder)..clipRect(Offset.zero & size);
    _recording = true;
    try {
      draw(local, size);
    } catch (_) {
      recorder.endRecording().dispose();
      rethrow;
    } finally {
      _recording = false;
    }
    final next = recorder.endRecording();
    clear();
    _picture = next;
    _size = size;
    _revision = revision;
  }

  Image? _raster(Canvas canvas, Size size, double ratio, int limit) {
    // Ignore float32 round-off at bucket boundaries during camera rotation.
    final scale = _stretch(canvas) * ratio * (1 - 1e-6);
    if (!scale.isFinite || scale <= 0 || scale * size.longestSide > limit) {
      return null;
    }
    final previous = _image;
    if (previous != null &&
        previous.width >= size.width * scale &&
        previous.height >= size.height * scale) {
      return previous;
    }
    final level = (math.log(scale) / math.ln2).ceil();
    final density = math.min(math.pow(2.0, level), limit / size.longestSide);
    if (!density.isFinite) return null;
    int pixels(double length) => (length * density).ceil().clamp(1, limit);
    final width = pixels(size.width);
    final height = pixels(size.height);
    final recorder = PictureRecorder();
    Canvas(recorder)
      ..scale(width / size.width, height / size.height)
      ..drawPicture(_picture!);
    final picture = recorder.endRecording();
    try {
      _image = picture.toImageSync(width, height);
      previous?.dispose();
      return _image;
    } finally {
      picture.dispose();
    }
  }

  static double _stretch(Canvas canvas) {
    final m = canvas.getTransform();
    if (m[3] != 0 || m[7] != 0 || m[15] != 1) return double.infinity;
    // Largest singular value of the 2D transform, including shear.
    double length(double x, double y) => math.sqrt(x * x + y * y);
    return (length(m[0] + m[5], m[1] - m[4]) +
            length(m[0] - m[5], m[1] + m[4])) /
        2;
  }

  /// Releases the current drawing so the next paint records it again.
  void clear() {
    if (_recording) throw StateError('Cannot clear a surface while drawing');
    _image?.dispose();
    _image = null;
    _picture?.dispose();
    _picture = null;
    _revision = null;
    _size = null;
  }

  /// Releases the cached drawing and any raster image. Safe to repeat.
  void dispose() {
    clear();
    _disposed = true;
  }
}
