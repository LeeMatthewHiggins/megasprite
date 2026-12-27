import 'dart:math' as math;

import 'package:atlas_creator/models/animation_entry.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';

/// A small, fixed-size icon button used to pack several controls into the
/// compact preview strip without exceeding its height.
class _CompactIconButton extends StatelessWidget {
  const _CompactIconButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
  });

  static const double _size = 32;
  static const double _iconSize = 18;

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, size: _iconSize),
      onPressed: onPressed,
      tooltip: tooltip,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints(minWidth: _size, minHeight: _size),
    );
  }
}

class AnimationPreview extends StatefulWidget {
  const AnimationPreview({
    required this.animation,
    required this.result,
    required this.isPlaying,
    required this.onPlayPauseToggle,
    super.key,
  });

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
      );

      if (widget.isPlaying) {
        _controller!.play();
      }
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

  Future<void> _showExpandedPreview() async {
    await showDialog<void>(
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
    final colorScheme = Theme.of(context).colorScheme;

    if (_animatedSprite == null || _controller == null) {
      return ColoredBox(
        color: colorScheme.surfaceContainerHighest,
        child: Center(
          child: Text(
            'No valid frames',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
        ),
      );
    }

    return ColoredBox(
      color: colorScheme.surfaceContainerHighest,
      child: Stack(
        children: [
          Row(
            children: [
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _CompactIconButton(
                      icon: widget.isPlaying ? Icons.pause : Icons.play_arrow,
                      onPressed: widget.onPlayPauseToggle,
                    ),
                    _CompactIconButton(
                      icon: Icons.replay,
                      onPressed: () {
                        _controller?.stop();
                        if (widget.isPlaying) {
                          _controller?.play();
                        }
                      },
                    ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              Expanded(
                child: ListenableBuilder(
                  listenable: _controller!,
                  builder: (context, child) {
                    return FittedAnimationCanvas(
                      sprite: _controller!.currentSprite,
                      pageIndex: _animatedSprite!.currentFrame.pageIndex,
                      result: widget.result,
                    );
                  },
                ),
              ),
              const VerticalDivider(width: 1),
              Padding(
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListenableBuilder(
                      listenable: _controller!,
                      builder: (context, child) {
                        return Text(
                          'Frame: ${_controller!.currentFrameIndex + 1}/${_animatedSprite!.frameCount}',
                          style: Theme.of(context).textTheme.labelSmall,
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Duration: ${widget.animation.totalDuration.inMilliseconds}ms',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Positioned(
            top: 2,
            right: 2,
            child: _CompactIconButton(
              icon: Icons.fullscreen,
              tooltip: 'Expand',
              onPressed: _showExpandedPreview,
            ),
          ),
        ],
      ),
    );
  }
}

/// Renders the current animation frame scaled to fill the available space.
///
/// Each frame is fit independently to the same viewport (preserving aspect
/// ratio), rather than scaled relative to the other frames in the
/// animation. Real sprite atlases trim per-frame transparent padding, so
/// frame-to-frame trim rects legitimately differ in size; without
/// independent fitting, the rendered sprite would visibly grow and shrink
/// as playback moved between a tightly-trimmed frame and a loosely-trimmed
/// one. Fitting each frame to fill the viewport keeps the preview visually
/// locked instead.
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
      return const Center(child: Icon(Icons.broken_image_outlined));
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

/// Full-size view of an animation, opened via the preview's expand button.
///
/// Owns an independent controller so it can play on its own timeline
/// without disturbing the compact preview it was opened from.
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
    extends State<ExpandedAnimationPreviewDialog>
    with SingleTickerProviderStateMixin {
  static const double _maxDialogWidth = 720;
  static const double _maxDialogHeight = 600;
  static const double _screenFraction = 0.85;

  AnimatedSprite? _animatedSprite;
  AnimatedSpriteController? _controller;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();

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
      );
      _isPlaying = widget.initiallyPlaying;
      if (_isPlaying) {
        _controller!.play();
      }
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    setState(() {
      _isPlaying = !_isPlaying;
      if (_isPlaying) {
        _controller?.play();
      } else {
        _controller?.pause();
      }
    });
  }

  void _replay() {
    _controller?.stop();
    if (_isPlaying) _controller?.play();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    final width = math.min(_maxDialogWidth, screenSize.width * _screenFraction);
    final height =
        math.min(_maxDialogHeight, screenSize.height * _screenFraction);

    return Dialog(
      child: SizedBox(
        width: width,
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.animation.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: _animatedSprite == null || _controller == null
                  ? Center(
                      child: Text(
                        'No valid frames',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                      ),
                    )
                  : ColoredBox(
                      color: colorScheme.surfaceContainerHighest,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: ListenableBuilder(
                          listenable: _controller!,
                          builder: (context, child) {
                            return FittedAnimationCanvas(
                              sprite: _controller!.currentSprite,
                              pageIndex:
                                  _animatedSprite!.currentFrame.pageIndex,
                              result: widget.result,
                            );
                          },
                        ),
                      ),
                    ),
            ),
            if (_animatedSprite != null && _controller != null) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(_isPlaying ? Icons.pause : Icons.play_arrow),
                      onPressed: _togglePlayPause,
                    ),
                    IconButton(
                      icon: const Icon(Icons.replay),
                      onPressed: _replay,
                    ),
                    const Spacer(),
                    ListenableBuilder(
                      listenable: _controller!,
                      builder: (context, child) {
                        return Text(
                          'Frame ${_controller!.currentFrameIndex + 1}/'
                          '${_animatedSprite!.frameCount} • '
                          '${widget.animation.totalDuration.inMilliseconds}ms',
                          style: Theme.of(context).textTheme.bodySmall,
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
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
