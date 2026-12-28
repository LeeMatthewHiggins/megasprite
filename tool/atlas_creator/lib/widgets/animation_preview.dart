import 'dart:math' as math;

import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AnimationPreview extends StatefulWidget {
  const AnimationPreview({
    required this.animation,
    required this.result,
    required this.isPlaying,
    required this.onPlayPauseToggle,
    super.key,
  }) : _expanded = false;

  const AnimationPreview._expanded({
    required this.animation,
    required this.result,
    required this.isPlaying,
    required this.onPlayPauseToggle,
  }) : _expanded = true;

  final bool _expanded;

  final AnimationEntry animation;
  final AtlasResult result;
  final bool isPlaying;
  final VoidCallback onPlayPauseToggle;

  @override
  State<AnimationPreview> createState() => _AnimationPreviewState();
}

class _AnimationPreviewState extends State<AnimationPreview>
    with TickerProviderStateMixin {
  AnimatedSprite? _animatedSprite;
  AnimatedSpriteController? _controller;
  int _lastFrameCount = 0;
  String _lastFrameSignature = '';

  @override
  void initState() {
    super.initState();
    _updateSignature();
    _initAnimation();
  }

  @override
  void didUpdateWidget(AnimationPreview oldWidget) {
    super.didUpdateWidget(oldWidget);

    final animationChanged = _hasAnimationChanged();
    final resultChanged = widget.result != oldWidget.result;

    if (animationChanged || resultChanged) {
      _updateSignature();
      _disposeAnimation();
      _initAnimation();
    }

    if (widget.isPlaying != oldWidget.isPlaying) {
      if (widget.isPlaying) {
        _controller?.play();
      } else {
        _controller?.pause();
      }
    }
  }

  void _updateSignature() {
    _lastFrameCount = widget.animation.frames.length;
    _lastFrameSignature = _computeFrameSignature();
  }

  String _computeFrameSignature() {
    final buffer = StringBuffer()
      ..write(widget.animation.name)
      ..write('|')
      ..write(widget.animation.frameRate)
      ..write('|')
      ..write(widget.animation.loopMode.index);
    for (final frame in widget.animation.frames) {
      buffer
        ..write('|')
        ..write(frame.spriteIdentifier)
        ..write(':')
        ..write(frame.durationMs ?? 0);
    }
    return buffer.toString();
  }

  bool _hasAnimationChanged() {
    if (widget.animation.frames.length != _lastFrameCount) return true;
    return _computeFrameSignature() != _lastFrameSignature;
  }

  void _initAnimation() {
    if (widget.animation.frames.isEmpty) return;

    final descriptor = widget.animation.toDescriptor();
    _animatedSprite = AnimatedSpriteLoader.fromDescriptor(
      descriptor,
      widget.result.toSpriteLocationMap(),
    );

    if (_animatedSprite!.frameCount > 0) {
      _controller = AnimatedSpriteController(
        animatedSprite: _animatedSprite!,
        vsync: this,
      )..addListener(_onPlaybackChanged);

      if (widget.isPlaying) {
        _controller!.play();
      }
    }
  }

  void _onPlaybackChanged() {
    if (widget.isPlaying && _controller!.isCompleted) {
      widget.onPlayPauseToggle();
    }
  }

  void _disposeAnimation() {
    _controller?.dispose();
    _controller = null;
    _animatedSprite = null;
  }

  @override
  void dispose() {
    _disposeAnimation();
    super.dispose();
  }

  void _expand() {
    showDialog<void>(
      context: context,
      builder: (context) => ExpandedAnimationPreviewDialog(
        animation: widget.animation,
        result: widget.result,
        initiallyPlaying: widget.isPlaying,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final colors = ShadTheme.of(context).colorScheme;
    if (controller == null) {
      return Center(
        child: Text(
          'No valid frames',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: colors.mutedForeground),
        ),
      );
    }

    final canvas = Checkerboard(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, child) => FittedAnimationCanvas(
            sprite: controller.currentSprite,
            pageIndex: controller.animatedSprite.currentFrame.pageIndex,
            result: widget.result,
          ),
        ),
      ),
    );

    return LayoutBuilder(
      builder: (context, box) {
        final compact = box.maxHeight < 156 && box.maxWidth >= 240;
        if (compact) {
          return Row(
            children: [
              Expanded(child: canvas),
              SizedBox(
                width: 144,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _position(controller),
                    const SizedBox(height: 6),
                    _controls(controller, compact: true),
                  ],
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: canvas),
            const Divider(height: 1),
            _controls(controller),
          ],
        );
      },
    );
  }

  Widget _position(AnimatedSpriteController controller) {
    final sprite = controller.animatedSprite;
    final duration = sprite.totalDuration.inMilliseconds;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, child) => Text(
        '${controller.currentFrameIndex + 1} / ${sprite.frameCount}  ·  $duration ms',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelMedium,
      ),
    );
  }

  Widget _controls(
    AnimatedSpriteController controller, {
    bool compact = false,
  }) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Tooltip(
            message: widget.isPlaying ? 'Pause' : 'Play',
            child: ShadIconButton(
              width: 32,
              height: 32,
              padding: EdgeInsets.zero,
              icon: Icon(
                widget.isPlaying ? LucideIcons.pause : LucideIcons.play,
                size: 16,
              ),
              onPressed: widget.onPlayPauseToggle,
            ),
          ),
          const SizedBox(width: 4),
          EditorIconButton(
            tooltip: 'Restart',
            icon: LucideIcons.rotateCcw,
            onPressed: controller.reset,
          ),
          if (!compact) Expanded(child: _position(controller)),
          if (!widget._expanded)
            EditorIconButton(
              tooltip: 'Expand',
              icon: LucideIcons.maximize2,
              onPressed: _expand,
            ),
        ],
      ),
    );
  }
}

// Fit each trimmed frame separately to avoid changing size during playback.
class FittedAnimationCanvas extends StatelessWidget {
  const FittedAnimationCanvas({
    required this.sprite,
    required this.pageIndex,
    required this.result,
    super.key,
  });

  final Sprite sprite;
  final int pageIndex;
  final AtlasResult result;

  static const double _minScale = 0.01;
  static const double _maxScale = 64;

  @override
  Widget build(BuildContext context) {
    final index = pageIndex;
    if (index < 0 || index >= result.pages.length) {
      return const Center(child: Icon(LucideIcons.imageOff));
    }

    final page = result.pages[index];

    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = _fitScale(constraints.biggest);
        final boxSize = Size(
          sprite.rect.width * scale,
          sprite.rect.height * scale,
        );

        return Center(
          child: _PreviewFrame(
            key: ObjectKey(page),
            page: page,
            sprite: sprite,
            size: boxSize,
          ),
        );
      },
    );
  }

  double _fitScale(Size available) {
    if (sprite.rect.width <= 0 || sprite.rect.height <= 0) return 1;
    if (!available.width.isFinite ||
        !available.height.isFinite ||
        available.width <= 0 ||
        available.height <= 0) {
      return 1;
    }

    final scale = math.min(
      available.width / sprite.rect.width,
      available.height / sprite.rect.height,
    );
    return scale.clamp(_minScale, _maxScale);
  }
}

class ExpandedAnimationPreviewDialog extends StatefulWidget {
  const ExpandedAnimationPreviewDialog({
    required this.animation,
    required this.result,
    this.initiallyPlaying = true,
    super.key,
  });

  final AnimationEntry animation;
  final AtlasResult result;
  final bool initiallyPlaying;

  @override
  State<ExpandedAnimationPreviewDialog> createState() =>
      _ExpandedAnimationPreviewDialogState();
}

class _ExpandedAnimationPreviewDialogState
    extends State<ExpandedAnimationPreviewDialog> {
  late bool _playing = widget.initiallyPlaying;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: ShadTheme.of(context).colorScheme.background,
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 720,
        height: 600,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.animation.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  EditorIconButton(
                    tooltip: 'Close preview',
                    icon: LucideIcons.x,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: AnimationPreview._expanded(
                animation: widget.animation,
                result: widget.result,
                isPlaying: _playing,
                onPlayPauseToggle: () => setState(() => _playing = !_playing),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// Keep one independent atlas handle for the visible page. Changing the frame
// on the same page only updates the draw list. Switching pages replaces the key.
class _PreviewFrame extends StatefulWidget {
  const _PreviewFrame({
    required super.key,
    required this.page,
    required this.sprite,
    required this.size,
  });

  final AtlasPage page;
  final Sprite sprite;
  final Size size;

  @override
  State<_PreviewFrame> createState() => _PreviewFrameState();
}

class _PreviewFrameState extends State<_PreviewFrame> {
  late final SpriteAtlas _atlas = widget.page.toSpriteAtlas();

  @override
  void dispose() {
    _atlas.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // The viewport fits the trimmed region. Place it flush against the origin
    // so the original transparent padding cannot push pixels out of bounds.
    return MegaSpriteLayer(
      atlas: _atlas,
      size: widget.size,
      sprites: [
        Sprite(
          rect: Offset.zero & widget.size,
          sourceRect: widget.sprite.sourceRect,
          rotated: widget.sprite.rotated,
        ),
      ],
    );
  }
}
