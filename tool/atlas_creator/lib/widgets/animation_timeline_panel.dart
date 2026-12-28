import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/widgets/animation_preview.dart';
import 'package:atlas_creator/widgets/animation_timeline_track.dart';
import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AnimationTimelinePanel extends StatefulWidget {
  const AnimationTimelinePanel({
    required this.animations,
    required this.sprites,
    required this.result,
    required this.onAnimationsChanged,
    required this.onClose,
    this.initialSelectedIndex,
    super.key,
  });

  final List<AnimationEntry> animations;
  final List<SpriteEntry> sprites;
  final AtlasResult? result;
  final VoidCallback onAnimationsChanged;
  final VoidCallback onClose;
  final int? initialSelectedIndex;

  @override
  State<AnimationTimelinePanel> createState() => _AnimationTimelinePanelState();
}

class _AnimationTimelinePanelState extends State<AnimationTimelinePanel> {
  static const _rates = <double>[6, 8, 10, 12, 15, 24, 30, 60];
  int _index = 0;
  bool _playing = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSelectedIndex;
    if (initial != null && initial >= 0 && initial < widget.animations.length) {
      _index = initial;
    }
  }

  @override
  void didUpdateWidget(AnimationTimelinePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_index >= widget.animations.length) {
      _index = 0;
      _playing = false;
    }
  }

  void _select(int index) {
    setState(() {
      _index = index;
      _playing = false;
    });
  }

  void _create() {
    var id = 1;
    final names = widget.animations.map((a) => a.name).toSet();
    while (names.contains('animation_$id')) {
      id++;
    }
    widget.animations.add(AnimationEntry(name: 'animation_$id'));
    _select(widget.animations.length - 1);
    widget.onAnimationsChanged();
  }

  void _delete() {
    widget.animations.removeAt(_index);
    _select(
      _index > 0 && _index == widget.animations.length ? _index - 1 : _index,
    );
    widget.onAnimationsChanged();
  }

  void _edit(VoidCallback change) {
    setState(change);
    widget.onAnimationsChanged();
  }

  Future<void> _rename(AnimationEntry animation) async {
    var name = animation.name;
    final result = await showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final taken = widget.animations.any(
            (a) => a != animation && a.name == name,
          );
          final valid = name.isNotEmpty && !taken;
          void submit() {
            if (valid) Navigator.pop(context, name);
          }

          return EditorDialog(
            title: 'Rename animation',
            icon: LucideIcons.pencil,
            action: ShadButton(
              enabled: valid,
              onPressed: submit,
              child: const Text('Rename'),
            ),
            child: EditorField(
              label: 'Animation name',
              error: taken ? 'This name is already in use.' : null,
              child: ShadInput(
                initialValue: animation.name,
                autofocus: true,
                onChanged: (value) => update(() => name = value.trim()),
                onSubmitted: (_) => submit(),
              ),
            ),
          );
        },
      ),
    );
    if (mounted && result != null && result != animation.name) {
      _edit(() => animation.name = result);
    }
  }

  double _settingsHeight(double width) => switch (width) {
    >= 810 => 0,
    >= 470 => 48,
    _ => 90,
  };

  @override
  Widget build(BuildContext context) {
    final animation = widget.animations.isEmpty
        ? null
        : widget.animations[_index];
    final canPreview =
        animation != null &&
        animation.frames.isNotEmpty &&
        widget.result != null;
    final colors = ShadTheme.of(context).colorScheme;
    return ColoredBox(
      color: colors.background,
      child: LayoutBuilder(
        builder: (context, box) {
          final settingsHeight = _settingsHeight(box.maxWidth);
          final wide = settingsHeight == 0;
          final height = box.maxHeight - 49 - settingsHeight;
          final sidePreview = wide && height >= 210;
          final inline = canPreview && (sidePreview || height >= 238);
          final settings = animation == null
              ? null
              : _settings(animation, box.maxWidth < 470);

          return Column(
            children: [
              _header(
                animation,
                settings: wide ? settings : null,
                expand: canPreview && !inline,
              ),
              const Divider(height: 1),
              Expanded(
                child: animation == null
                    ? _empty()
                    : _editor(
                        animation,
                        settings: wide ? null : settings,
                        settingsHeight: settingsHeight,
                        height: height,
                        side: sidePreview,
                        showPreview: inline,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _header(
    AnimationEntry? animation, {
    required Widget? settings,
    required bool expand,
  }) {
    final title = Text(
      'Animations',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.titleSmall,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            Icon(
              LucideIcons.clapperboard,
              size: 17,
              color: ShadTheme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            if (settings == null)
              Expanded(child: title)
            else ...[
              title,
              const SizedBox(width: 20),
              Expanded(child: settings),
              const SizedBox(width: 16),
            ],
            if (animation != null) ...[
              if (expand)
                EditorIconButton(
                  tooltip: 'Expand',
                  icon: LucideIcons.maximize2,
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => ExpandedAnimationPreviewDialog(
                      animation: animation,
                      result: widget.result!,
                      initiallyPlaying: _playing,
                    ),
                  ),
                ),
              EditorIconButton(
                tooltip: 'New animation',
                icon: LucideIcons.plus,
                onPressed: _create,
              ),
            ],
            EditorIconButton(
              tooltip: 'Close',
              icon: LucideIcons.x,
              onPressed: widget.onClose,
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'No animations',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            ShadButton(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.plus, size: 16),
              onPressed: _create,
              child: const Text('Create animation'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _editor(
    AnimationEntry animation, {
    required Widget? settings,
    required double settingsHeight,
    required double height,
    required bool side,
    required bool showPreview,
  }) {
    final frames = animation.frames;
    final track = AnimationTimelineTrack(
      key: ObjectKey(animation),
      animation: animation,
      sprites: widget.sprites,
      onFrameAdded: (id) =>
          _edit(() => frames.add(AnimationFrameEntry(spriteIdentifier: id))),
      onFrameRemoved: (index) => _edit(() {
        frames.removeAt(index);
        if (frames.isEmpty) _playing = false;
      }),
      onFramesReordered: (from, to) =>
          _edit(() => frames.insert(to, frames.removeAt(from))),
      onFrameDurationChanged: (index, ms) =>
          _edit(() => frames[index].durationMs = ms),
    );
    final preview = showPreview
        ? AnimationPreview(
            animation: animation,
            result: widget.result!,
            isPlaying: _playing,
            onPlayPauseToggle: () => setState(() => _playing = !_playing),
          )
        : null;

    if (side && preview != null) {
      return Row(
        children: [
          Expanded(flex: 2, child: track),
          const VerticalDivider(width: 1),
          Expanded(child: preview),
        ],
      );
    }

    final previewHeight = preview == null
        ? 0.0
        : (height - 156).clamp(82.0, 180.0);
    return SingleChildScrollView(
      child: Column(
        children: [
          if (settings != null)
            SizedBox(
              height: settingsHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: settings,
              ),
            ),
          SizedBox(
            height: (height - previewHeight).clamp(156.0, double.infinity),
            child: track,
          ),
          if (preview != null) SizedBox(height: previewHeight, child: preview),
        ],
      ),
    );
  }

  Widget _settings(AnimationEntry animation, bool stacked) {
    final selector = Row(
      children: [
        Expanded(
          child: _selectMenu<int>(
            'Select animation',
            _index,
            Iterable<int>.generate(widget.animations.length),
            (index) => widget.animations[index].name,
            _select,
          ),
        ),
        const SizedBox(width: 4),
        EditorIconButton(
          tooltip: 'Rename',
          icon: LucideIcons.pencil,
          onPressed: () => _rename(animation),
        ),
        EditorIconButton(
          tooltip: 'Delete animation',
          icon: LucideIcons.trash2,
          onPressed: _delete,
        ),
      ],
    );
    final timing = Row(
      children: [
        Expanded(
          flex: 4,
          child: _selectMenu<double>(
            'Frame rate',
            animation.frameRate,
            {..._rates, animation.frameRate},
            (rate) => '${rate == rate.truncate() ? rate.toInt() : rate} fps',
            (value) => _edit(() => animation.frameRate = value),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 5,
          child: _selectMenu<LoopMode>(
            'Loop mode',
            animation.loopMode,
            LoopMode.values,
            (mode) => mode.label,
            (value) => _edit(() => animation.loopMode = value),
          ),
        ),
      ],
    );
    if (stacked) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [selector, const SizedBox(height: 6), timing],
      );
    }
    return Row(
      children: [
        Expanded(child: selector),
        const SizedBox(width: 12),
        SizedBox(width: 220, child: timing),
      ],
    );
  }

  Widget _selectMenu<T>(
    String label,
    T value,
    Iterable<T> options,
    String Function(T) display,
    ValueChanged<T> onChanged,
  ) => Tooltip(
    message: label,
    child: ShadSelect<T>(
      initialValue: value,
      minWidth: 48,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      options: options.map(
        (option) => ShadOption(
          value: option,
          child: Text(display(option), overflow: TextOverflow.ellipsis),
        ),
      ),
      selectedOptionBuilder: (_, option) =>
          Text(display(option), overflow: TextOverflow.ellipsis, maxLines: 1),
      onChanged: (next) {
        if (next != null) onChanged(next);
      },
    ),
  );
}
