import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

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
  final _scroll = ScrollController();
  AnimationFrameEntry? _selection;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _append(String id) {
    widget.onFrameAdded(id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _chooseSprite() async {
    final id = await showDialog<String>(
      context: context,
      builder: (_) => _FramePicker(sprites: widget.sprites),
    );
    if (mounted && id != null) _append(id);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final frames = widget.animation.frames;
    final selected = _selection == null ? -1 : frames.indexOf(_selection!);
    final count = frames.length;

    return DragTarget<String>(
      onAcceptWithDetails: (details) => _append(details.data),
      builder: (context, candidates, _) {
        final dropping = candidates.isNotEmpty;
        return DecoratedBox(
          decoration: BoxDecoration(
            color: dropping ? colors.primary.withValues(alpha: .08) : null,
            border: dropping ? Border.all(color: colors.primary) : null,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '$count ${count == 1 ? 'frame' : 'frames'}  ·  ${widget.animation.totalDuration.inMilliseconds} ms',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      height: 32,
                      enabled: widget.sprites.isNotEmpty,
                      leading: const Icon(LucideIcons.plus, size: 15),
                      onPressed: _chooseSprite,
                      child: const Text('Add frame'),
                    ),
                  ],
                ),
                Expanded(
                  child: frames.isEmpty ? _dropZone(dropping) : _strip(),
                ),
                if (frames.isNotEmpty)
                  SizedBox(
                    height: 36,
                    child: selected < 0
                        ? Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              'Select a frame to edit timing',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.mutedForeground),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          )
                        : _editor(selected),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _dropZone(bool dropping) {
    final colors = ShadTheme.of(context).colorScheme;
    final canChoose = widget.sprites.isNotEmpty;
    final prompt = switch ((dropping, canChoose)) {
      (true, _) => 'Release to add frame',
      (_, false) => 'Import sprites to add frames',
      _ => 'Drop sprites here or tap to choose',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Material(
        color: colors.muted.withValues(alpha: .4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: colors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: canChoose ? _chooseSprite : null,
          child: Center(
            child: Text(
              prompt,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: dropping ? colors.primary : colors.mutedForeground,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ),
    );
  }

  Widget _strip() {
    final animation = widget.animation;
    final frames = animation.frames;
    final sprites = {for (final s in widget.sprites) s.identifier: s};
    final starts = <int>[];
    var elapsed = 0;
    for (final frame in frames) {
      starts.add(elapsed);
      elapsed += frame.durationMs ?? animation.defaultFrameDurationMs;
    }

    return Scrollbar(
      controller: _scroll,
      child: ReorderableListView.builder(
        scrollController: _scroll,
        scrollDirection: Axis.horizontal,
        buildDefaultDragHandles: false,
        itemCount: frames.length,
        onReorderItem: widget.onFramesReordered,
        itemBuilder: (context, i) {
          final frame = frames[i];
          final block = _FrameBlock(
            sprite: sprites[frame.spriteIdentifier],
            frame: frame,
            start: starts[i],
            duration: frame.durationMs ?? animation.defaultFrameDurationMs,
            selected: _selection == frame,
            onTap: () =>
                setState(() => _selection = _selection == frame ? null : frame),
          );
          // Let a swipe scroll the strip on touch devices. Hold a frame to move it.
          return switch (Theme.of(context).platform) {
            TargetPlatform.iOS ||
            TargetPlatform.android ||
            TargetPlatform.fuchsia => ReorderableDelayedDragStartListener(
              key: ObjectKey(frame),
              index: i,
              child: block,
            ),
            _ => ReorderableDragStartListener(
              key: ObjectKey(frame),
              index: i,
              child: block,
            ),
          };
        },
      ),
    );
  }

  Widget _editor(int index) {
    final frame = widget.animation.frames[index];
    final duration =
        frame.durationMs ?? widget.animation.defaultFrameDurationMs;
    void changeBy(int delta) => widget.onFrameDurationChanged(
      index,
      (duration + delta).clamp(16, 10000),
    );
    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: frame.spriteIdentifier,
            child: Text(
              '${index + 1}  ${frame.spriteIdentifier}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        ),
        EditorIconButton(
          tooltip: 'Shorten frame',
          icon: LucideIcons.minus,
          onPressed: duration <= 16 ? null : () => changeBy(-16),
        ),
        Text('$duration ms', style: Theme.of(context).textTheme.labelMedium),
        EditorIconButton(
          tooltip: 'Lengthen frame',
          icon: LucideIcons.plus,
          onPressed: duration >= 10000 ? null : () => changeBy(16),
        ),
        EditorIconButton(
          tooltip: 'Reset to default',
          icon: LucideIcons.rotateCcw,
          onPressed: frame.durationMs == null
              ? null
              : () => widget.onFrameDurationChanged(index, null),
        ),
        EditorIconButton(
          tooltip: 'Remove frame',
          icon: LucideIcons.trash2,
          onPressed: () {
            setState(() => _selection = null);
            widget.onFrameRemoved(index);
          },
        ),
      ],
    );
  }
}

class _FrameBlock extends StatelessWidget {
  const _FrameBlock({
    required this.sprite,
    required this.frame,
    required this.start,
    required this.duration,
    required this.selected,
    required this.onTap,
  });

  final SpriteEntry? sprite;
  final AnimationFrameEntry frame;
  final int start;
  final int duration;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final label = Theme.of(context).textTheme.labelSmall;
    return LayoutBuilder(
      builder: (context, bounds) {
        final details = bounds.maxHeight >= 128;
        final minimum = (bounds.maxHeight * .7).clamp(72.0, 136.0);
        return SizedBox(
          width: (duration / 2).clamp(minimum, 260.0),
          child: Padding(
            padding: const EdgeInsets.only(right: 5, bottom: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '$start ms',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: label?.copyWith(
                    color: selected ? colors.primary : colors.mutedForeground,
                  ),
                ),
                const SizedBox(height: 3),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: selected,
                    label: '${frame.spriteIdentifier}, $duration ms',
                    child: Tooltip(
                      // A tooltip long press would claim the mobile reorder gesture.
                      triggerMode: TooltipTriggerMode.manual,
                      message: '${frame.spriteIdentifier} · $duration ms',
                      child: Material(
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(6),
                          side: BorderSide(
                            color: selected ? colors.primary : colors.border,
                            width: selected ? 2 : 1,
                          ),
                        ),
                        child: InkWell(
                          onTap: onTap,
                          child: Checkerboard(
                            child: Padding(
                              padding: const EdgeInsets.all(6),
                              child: _thumbnail(sprite),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (details) ...[
                  const SizedBox(height: 5),
                  Text(
                    frame.spriteIdentifier.split('/').last,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: label,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

Widget _thumbnail(SpriteEntry? sprite) {
  const missing = Center(child: Icon(LucideIcons.imageOff, size: 18));
  if (sprite == null) return missing;
  return Image.memory(
    sprite.bytes,
    fit: BoxFit.contain,
    gaplessPlayback: true,
    filterQuality: FilterQuality.none,
    errorBuilder: (_, _, _) => missing,
  );
}

class _FramePicker extends StatefulWidget {
  const _FramePicker({required this.sprites});
  final List<SpriteEntry> sprites;

  @override
  State<_FramePicker> createState() => _FramePickerState();
}

class _FramePickerState extends State<_FramePicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final matches = widget.sprites
        .where((s) => s.identifier.toLowerCase().contains(_query))
        .toList(growable: false);
    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      backgroundColor: ShadTheme.of(context).colorScheme.background,
      child: SizedBox(
        width: 420,
        height: 480,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Add frame',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  EditorIconButton(
                    tooltip: 'Close picker',
                    icon: LucideIcons.x,
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ShadInput(
                leading: const Icon(LucideIcons.search, size: 16),
                placeholder: const Text('Find a sprite'),
                onChanged: (query) =>
                    setState(() => _query = query.trim().toLowerCase()),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: matches.isEmpty
                    ? const Center(child: Text('No matching sprites'))
                    : ListView.builder(
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        itemCount: matches.length,
                        itemBuilder: (context, index) {
                          final sprite = matches[index];
                          return ListTile(
                            leading: SizedBox.square(
                              dimension: 36,
                              child: _thumbnail(sprite),
                            ),
                            title: Text(
                              sprite.identifier,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () =>
                                Navigator.pop(context, sprite.identifier),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
