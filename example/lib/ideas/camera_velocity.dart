import 'dart:ui';

/// Estimates pan velocity in world units per second from displayed viewports.
///
/// Sample once per display tick, even if the pointer hasn't moved. Use the
/// display timestamp or the simulation clock, consistently across samples.
class CameraVelocity {
  Rect? _previous;
  int _timeUs = 0;
  int _heldUs = 0;
  Offset _velocity = Offset.zero;

  /// End a gesture or explicitly jump to another part of the map.
  void reset() {
    _previous = null;
    _stop();
  }

  Offset _stop() {
    _heldUs = 0;
    return _velocity = Offset.zero;
  }

  /// Zoom, jumps of half a viewport on either axis and gaps over 100 ms
  /// establish a new baseline. They do not predict continued movement.
  Offset sample(Rect viewport, Duration time) {
    if (viewport.isEmpty || !viewport.isFinite) {
      reset();
      return Offset.zero;
    }
    final previous = _previous;
    final dt = time.inMicroseconds - _timeUs;
    _previous = viewport;
    _timeUs = time.inMicroseconds;
    if (previous == null ||
        dt <= 0 ||
        dt + _heldUs > 100000 ||
        (viewport.width - previous.width).abs() > 1e-9 ||
        (viewport.height - previous.height).abs() > 1e-9) {
      return _stop();
    }

    final delta = viewport.center - previous.center;
    if (delta.dx.abs() >= viewport.width / 2 ||
        delta.dy.abs() >= viewport.height / 2) {
      return _stop();
    }
    if (delta.distanceSquared < 1e-18) {
      // A 60 Hz pointer can repeat a position once on a 120 Hz display.
      // Include that interval when the next real position arrives.
      if (_velocity != Offset.zero && _heldUs == 0 && dt <= 20000) {
        _heldUs = dt;
        return _velocity;
      }
      return _stop();
    }

    final rate = Duration.microsecondsPerSecond / (dt + _heldUs);
    _heldUs = 0;
    // Smooth speed jitter, but immediately discard the old direction on
    // each axis when turning, reversing or reaching the edge of the world.
    double axis(double distance, double old) {
      if (distance.abs() < 1e-9) return 0;
      final speed = distance * rate;
      return old * speed > 0 ? (old + speed) / 2 : speed;
    }

    return _velocity = Offset(
      axis(delta.dx, _velocity.dx),
      axis(delta.dy, _velocity.dy),
    );
  }
}
