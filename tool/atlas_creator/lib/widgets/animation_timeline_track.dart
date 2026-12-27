import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:flutter/material.dart';

class AnimationTimelineTrack extends StatefulWidget {
  const AnimationTimelineTrack({
    required this.animation,
    required this.sprites,
    required this.onFrameAdded,
    required this.onFrameRemoved,
    required this.onFramesReordered,
    required this.onFrameDurationChanged,
    super.key,
  });

  final AnimationEntry animation;
  final List<SpriteEntry> sprites;
  final void Function(String spriteIdentifier) onFrameAdded;
  final void Function(int index) onFrameRemoved;
  final void Function(int oldIndex, int newIndex) onFramesReordered;
  final void Function(int index, int? durationMs) onFrameDurationChanged;

  @override
  State<AnimationTimelineTrack> createState() => _AnimationTimelineTrackState();
}

class _AnimationTimelineTrackState extends State<AnimationTimelineTrack> {
  static const double _frameMinWidth = 60;
  static const double _frameHeight = 60;
  static const double _msPerPixel = 2;

  int? _selectedFrameIndex;
  bool _isDragOver = false;

  double _getFrameWidth(AnimationFrameEntry frame) {
    final durationMs =
        frame.durationMs ?? widget.animation.defaultFrameDurationMs;
    return (durationMs / _msPerPixel).clamp(_frameMinWidth, double.infinity);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    if (widget.animation.frames.isEmpty) {
      return _buildEmptyDropZone(context, colorScheme);
    }

    return Column(
      children: [
        Expanded(
          child: DragTarget<String>(
            onWillAcceptWithDetails: (details) => true,
            onAcceptWithDetails: (details) {
              widget.onFrameAdded(details.data);
            },
            onMove: (_) {
              if (!_isDragOver) setState(() => _isDragOver = true);
            },
            onLeave: (_) {
              if (_isDragOver) setState(() => _isDragOver = false);
            },
            builder: (context, candidateData, rejectedData) {
              return Container(
                decoration: BoxDecoration(
                  border: _isDragOver
                      ? Border.all(color: colorScheme.primary, width: 2)
                      : null,
                ),
                child: SingleChildScrollView(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.all(8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTimeline(context, colorScheme),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        if (_selectedFrameIndex != null)
          _buildFrameEditor(context, colorScheme),
      ],
    );
  }

  Widget _buildEmptyDropZone(BuildContext context, ColorScheme colorScheme) {
    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => true,
      onAcceptWithDetails: (details) {
        widget.onFrameAdded(details.data);
      },
      onMove: (_) {
        if (!_isDragOver) setState(() => _isDragOver = true);
      },
      onLeave: (_) {
        if (_isDragOver) setState(() => _isDragOver = false);
      },
      builder: (context, candidateData, rejectedData) {
        return Container(
          margin: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            border: Border.all(
              color: _isDragOver ? colorScheme.primary : colorScheme.outline,
              width: _isDragOver ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(8),
            color:
                _isDragOver ? colorScheme.primary.withValues(alpha: 0.1) : null,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.add_photo_alternate_outlined,
                  size: 32,
                  color: _isDragOver
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                const SizedBox(height: 8),
                Text(
                  'Drag sprites here to add frames',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: _isDragOver
                            ? colorScheme.primary
                            : colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildTimeline(BuildContext context, ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildTimeRuler(context, colorScheme),
        const SizedBox(height: 4),
        SizedBox(
          height: _frameHeight,
          child: ReorderableListView.builder(
            shrinkWrap: true,
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: false,
            itemCount: widget.animation.frames.length,
            onReorderItem: widget.onFramesReordered,
            proxyDecorator: (child, index, animation) {
              return Material(
                elevation: 4,
                color: Colors.transparent,
                child: child,
              );
            },
            itemBuilder: (context, index) {
              final frame = widget.animation.frames[index];
              return ReorderableDragStartListener(
                key: ValueKey('frame_$index'),
                index: index,
                child: _buildFrameBlock(context, colorScheme, frame, index),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTimeRuler(BuildContext context, ColorScheme colorScheme) {
    var totalMs = 0;
    final markers = <Widget>[];

    for (final frame in widget.animation.frames) {
      final durationMs =
          frame.durationMs ?? widget.animation.defaultFrameDurationMs;
      final width = _getFrameWidth(frame);

      markers.add(
        SizedBox(
          width: width,
          child: Text(
            '${totalMs}ms',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
        ),
      );

      totalMs += durationMs;
    }

    markers.add(
      Text(
        '${totalMs}ms',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
      ),
    );

    return Row(children: markers);
  }

  Widget _buildFrameBlock(
    BuildContext context,
    ColorScheme colorScheme,
    AnimationFrameEntry frame,
    int index,
  ) {
    final isSelected = _selectedFrameIndex == index;
    final width = _getFrameWidth(frame);
    final spriteEntry = widget.sprites
        .where(
          (s) => s.identifier == frame.spriteIdentifier,
        )
        .firstOrNull;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedFrameIndex = isSelected ? null : index;
        });
      },
      child: Container(
        width: width,
        height: _frameHeight,
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          border: Border.all(
            color: isSelected ? colorScheme.primary : colorScheme.outline,
            width: isSelected ? 2 : 1,
          ),
          borderRadius: BorderRadius.circular(4),
        ),
        child: spriteEntry != null
            ? Padding(
                padding: const EdgeInsets.all(4),
                child: Image.memory(
                  spriteEntry.bytes,
                  fit: BoxFit.contain,
                  gaplessPlayback: true,
                  filterQuality: FilterQuality.none,
                ),
              )
            : Icon(
                Icons.broken_image_outlined,
                size: 24,
                color: colorScheme.onSurfaceVariant,
              ),
      ),
    );
  }

  Widget _buildFrameEditor(BuildContext context, ColorScheme colorScheme) {
    final index = _selectedFrameIndex!;
    if (index >= widget.animation.frames.length) return const SizedBox.shrink();

    final frame = widget.animation.frames[index];
    final durationMs =
        frame.durationMs ?? widget.animation.defaultFrameDurationMs;

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        border: Border(top: BorderSide(color: colorScheme.outline)),
      ),
      child: Row(
        children: [
          Text(
            'Frame ${index + 1}:',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              frame.spriteIdentifier,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          Text(
            'Duration:',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 80,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.remove, size: 16),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: durationMs > 16
                      ? () => widget.onFrameDurationChanged(
                            index,
                            (durationMs - 16).clamp(16, 10000),
                          )
                      : null,
                ),
                Expanded(
                  child: Text(
                    '${durationMs}ms',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.add, size: 16),
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints(minWidth: 24, minHeight: 24),
                  onPressed: () => widget.onFrameDurationChanged(
                    index,
                    (durationMs + 16).clamp(16, 10000),
                  ),
                ),
              ],
            ),
          ),
          if (frame.durationMs != null)
            IconButton(
              icon: const Icon(Icons.restart_alt, size: 16),
              onPressed: () => widget.onFrameDurationChanged(index, null),
              tooltip: 'Reset to default',
              visualDensity: VisualDensity.compact,
            ),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 18),
            onPressed: () {
              widget.onFrameRemoved(index);
              setState(() => _selectedFrameIndex = null);
            },
            tooltip: 'Remove frame',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}
