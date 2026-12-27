import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/textures.dart';

/// Gallery tick cadence and Flutter's whole-frame raster time.
///
/// Uses the gallery's existing ticker and refreshes twice per second.
class StageStats extends StatefulWidget {
  /// Place inside the stage, outside any post-processing pass.
  const StageStats({
    required this.scene,
    required this.frames,
    required this.lanterns,
    this.volume,
    super.key,
  });

  /// Current scene, including its live light count and playback state.
  final Scene scene;

  /// Fires once per animation tick.
  final Listenable frames;

  /// Static lights represented in the active model's lighting texture.
  final int lanterns;

  /// The active shadow volume, if the stage is showing the temple.
  final LightVolume? volume;

  @override
  State<StageStats> createState() => _StageStatsState();
}

class _StageStatsState extends State<StageStats> {
  int? _start;
  int _ticks = 0;
  double? _frameMs;
  double? _rasterMs;

  @override
  void initState() {
    super.initState();
    widget.frames.addListener(_tick);
    SchedulerBinding.instance.addTimingsCallback(_timings);
  }

  @override
  void didUpdateWidget(StageStats oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frames != widget.frames) {
      oldWidget.frames.removeListener(_tick);
      widget.frames.addListener(_tick);
    }
    if (widget.scene != oldWidget.scene ||
        widget.volume != oldWidget.volume ||
        widget.frames != oldWidget.frames ||
        !widget.scene.playing) {
      _start = null;
      _ticks = 0;
      _frameMs = null;
      _rasterMs = null;
    }
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_timings);
    widget.frames.removeListener(_tick);
    super.dispose();
  }

  void _tick() {
    if (!widget.scene.playing) return;
    final now =
        SchedulerBinding.instance.currentSystemFrameTimeStamp.inMicroseconds;
    final start = _start;
    if (start == null) {
      _start = now;
      return;
    }
    _ticks++;
    final elapsed = now - start;
    if (elapsed < 500000) return;
    setState(() {
      _frameMs = elapsed / (1000 * _ticks);
      _start = now;
      _ticks = 0;
    });
  }

  // The engine can deliver timings in batches, or none on some backends.
  // Store the latest batch mean without requesting another frame.
  void _timings(List<FrameTiming> batch) {
    if (!widget.scene.playing || batch.isEmpty) return;
    var us = 0;
    for (final frame in batch) {
      us += frame.rasterDuration.inMicroseconds;
    }
    _rasterMs = us > 0 ? us / (1000 * batch.length) : null;
  }

  @override
  Widget build(BuildContext context) {
    final scene = widget.scene;
    final subject = scene.idea.subject;
    final temple = subject == Subject.temple;
    final volume = widget.volume;
    // Active RGBA8 model textures only. Excludes CPU copies, retained
    // models from other tabs, render targets and driver allocations.
    var bytes = subject.layers * 96 * 96 * 8;
    if (temple) {
      bytes += 96 * 96 * 4;
      bytes += volume?.lightTextureBytes ?? 0;
      bytes += volume?.materialTextureBytes ?? 0;
    }
    final mib = (bytes / (1024 * 1024)).toStringAsFixed(2);
    final count = scene.lampCount + widget.lanterns + (volume?.moving ?? 0);
    final lights =
        temple ? '   ·   $count ${count == 1 ? 'light' : 'lights'}' : '';
    final ms = _frameMs;
    final cadence = ms == null
        ? '— FPS   ·   — ms/frame'
        : '${(1000 / ms).toStringAsFixed(1)} FPS   ·   '
            '${ms.toStringAsFixed(2)} ms/frame';
    final raster = _rasterMs?.toStringAsFixed(2) ?? '—';
    var update = '';
    if (volume != null && volume.moving > 0) {
      update = '\n${volume.changedLights} updated';
      if (volume.mode != LightMode.full) {
        update += '   ·   ${volume.dirtyTiles} tiles';
      }
      if (volume.mode == LightMode.tiled) {
        final cache = (volume.cacheBytes / (1024 * 1024)).toStringAsFixed(1);
        update += '\n${volume.cacheHits} hits   ·   $cache MiB cache';
      }
      final edit = volume.lastEdit;
      if (edit != null) {
        final ms = (edit.us / 1000).toStringAsFixed(2);
        update += '\nEdit  $ms ms   ·   ${edit.traced} traced';
      }
    }

    return IgnorePointer(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 205, maxHeight: 119),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xd407101f),
          borderRadius: BorderRadius.circular(11),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${scene.playing ? cadence : 'Paused'}\n'
            'Raster  $raster ms$lights\n'
            'Model  $mib MiB$update',
            style: const TextStyle(
              color: Color(0xfff5f8ff),
              fontSize: 12,
              fontWeight: FontWeight.w500,
              height: 1.4,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}
