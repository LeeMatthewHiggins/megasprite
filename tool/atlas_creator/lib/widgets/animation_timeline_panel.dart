import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:atlas_creator/widgets/animation_preview.dart';
import 'package:atlas_creator/widgets/animation_timeline_track.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';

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
  static const List<double> _fpsOptions = [6, 8, 10, 12, 15, 24, 30, 60];
  static const double _previewHeight = 120;
  static const double _minHeightForPreview = 300;

  int? _selectedAnimationIndex;
  bool _isPreviewPlaying = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialSelectedIndex;
    if (initial != null && initial >= 0 && initial < widget.animations.length) {
      _selectedAnimationIndex = initial;
    }
  }

  AnimationEntry? get _selectedAnimation {
    if (_selectedAnimationIndex == null) return null;
    if (_selectedAnimationIndex! >= widget.animations.length) return null;
    return widget.animations[_selectedAnimationIndex!];
  }

  void _createAnimation() {
    final name = _generateUniqueName();
    widget.animations.add(
      AnimationEntry(name: name),
    );
    setState(() {
      _selectedAnimationIndex = widget.animations.length - 1;
    });
    widget.onAnimationsChanged();
  }

  String _generateUniqueName() {
    var index = 1;
    while (widget.animations.any((a) => a.name == 'animation_$index')) {
      index++;
    }
    return 'animation_$index';
  }

  void _deleteSelectedAnimation() {
    if (_selectedAnimationIndex == null) return;
    widget.animations.removeAt(_selectedAnimationIndex!);
    setState(() {
      if (widget.animations.isEmpty) {
        _selectedAnimationIndex = null;
      } else {
        _selectedAnimationIndex =
            _selectedAnimationIndex!.clamp(0, widget.animations.length - 1);
      }
    });
    widget.onAnimationsChanged();
  }

  void _renameAnimation(String newName) {
    final anim = _selectedAnimation;
    if (anim == null) return;
    anim.name = newName;
    widget.onAnimationsChanged();
  }

  void _addFrame(String spriteIdentifier) {
    final anim = _selectedAnimation;
    if (anim == null) return;
    anim.frames.add(AnimationFrameEntry(spriteIdentifier: spriteIdentifier));
    widget.onAnimationsChanged();
    setState(() {});
  }

  void _removeFrame(int index) {
    final anim = _selectedAnimation;
    if (anim == null) return;
    if (index < 0 || index >= anim.frames.length) return;
    anim.frames.removeAt(index);
    widget.onAnimationsChanged();
    setState(() {});
  }

  void _reorderFrames(int oldIndex, int newIndex) {
    final anim = _selectedAnimation;
    if (anim == null) return;
    final frame = anim.frames.removeAt(oldIndex);
    anim.frames.insert(newIndex, frame);
    widget.onAnimationsChanged();
    setState(() {});
  }

  void _updateFrameDuration(int index, int? durationMs) {
    final anim = _selectedAnimation;
    if (anim == null) return;
    if (index < 0 || index >= anim.frames.length) return;
    anim.frames[index].durationMs = durationMs;
    widget.onAnimationsChanged();
    setState(() {});
  }

  void _updateFrameRate(double frameRate) {
    final anim = _selectedAnimation;
    if (anim == null) return;
    anim.frameRate = frameRate;
    widget.onAnimationsChanged();
    setState(() {});
  }

  void _updateLoopMode(LoopMode loopMode) {
    final anim = _selectedAnimation;
    if (anim == null) return;
    anim.loopMode = loopMode;
    widget.onAnimationsChanged();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return Column(
      children: [
        _buildHeader(context, colorScheme, textTheme),
        const Divider(height: 1),
        Expanded(
          child: _selectedAnimation == null
              ? _buildEmptyState(context, colorScheme)
              : _buildAnimationEditor(context, colorScheme),
        ),
      ],
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ColorScheme colorScheme,
    TextTheme textTheme,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Animations',
              style: textTheme.titleSmall,
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add, size: 18),
            onPressed: _createAnimation,
            tooltip: 'New Animation',
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18),
            onPressed: widget.onClose,
            tooltip: 'Close',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, ColorScheme colorScheme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.movie_creation_outlined,
            size: 48,
            color: colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No animations',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _createAnimation,
            icon: const Icon(Icons.add),
            label: const Text('Create Animation'),
          ),
        ],
      ),
    );
  }

  Widget _buildAnimationEditor(BuildContext context, ColorScheme colorScheme) {
    final anim = _selectedAnimation!;

    return LayoutBuilder(
      builder: (context, constraints) {
        final showPreview = widget.result != null &&
            anim.frames.isNotEmpty &&
            constraints.maxHeight >= _minHeightForPreview;

        return Column(
          children: [
            _buildAnimationSelector(context, colorScheme),
            const Divider(height: 1),
            _buildAnimationSettings(context, colorScheme, anim),
            const Divider(height: 1),
            Expanded(
              child: AnimationTimelineTrack(
                animation: anim,
                sprites: widget.sprites,
                onFrameAdded: _addFrame,
                onFrameRemoved: _removeFrame,
                onFramesReordered: _reorderFrames,
                onFrameDurationChanged: _updateFrameDuration,
              ),
            ),
            if (showPreview) ...[
              const Divider(height: 1),
              SizedBox(
                height: _previewHeight,
                child: AnimationPreview(
                  animation: anim,
                  result: widget.result!,
                  isPlaying: _isPreviewPlaying,
                  onPlayPauseToggle: () {
                    setState(() => _isPreviewPlaying = !_isPreviewPlaying);
                  },
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildAnimationSelector(
    BuildContext context,
    ColorScheme colorScheme,
  ) {
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        children: [
          Expanded(
            child: DropdownButton<int>(
              value: _selectedAnimationIndex,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              items: [
                for (var i = 0; i < widget.animations.length; i++)
                  DropdownMenuItem(
                    value: i,
                    child: Text(widget.animations[i].name),
                  ),
              ],
              onChanged: (value) {
                setState(() {
                  _selectedAnimationIndex = value;
                  _isPreviewPlaying = false;
                });
              },
            ),
          ),
          IconButton(
            icon: const Icon(Icons.edit, size: 18),
            onPressed: _showRenameDialog,
            tooltip: 'Rename',
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 18),
            onPressed: _deleteSelectedAnimation,
            tooltip: 'Delete',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }

  Widget _buildAnimationSettings(
    BuildContext context,
    ColorScheme colorScheme,
    AnimationEntry anim,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          Text(
            'FPS:',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(width: 4),
          SizedBox(
            width: 60,
            child: DropdownButton<double>(
              value: anim.frameRate,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              isDense: true,
              items: _fpsOptions.map((fps) {
                return DropdownMenuItem(
                  value: fps,
                  child: Text(fps.toInt().toString()),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) _updateFrameRate(value);
              },
            ),
          ),
          const SizedBox(width: 16),
          Text(
            'Loop:',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(width: 4),
          Expanded(
            child: DropdownButton<LoopMode>(
              value: anim.loopMode,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              isDense: true,
              items: LoopMode.values.map((mode) {
                return DropdownMenuItem(
                  value: mode,
                  child: Text(mode.label),
                );
              }).toList(),
              onChanged: (value) {
                if (value != null) _updateLoopMode(value);
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showRenameDialog() async {
    final anim = _selectedAnimation;
    if (anim == null) return;

    final controller = TextEditingController(text: anim.name);

    final newName = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rename Animation'),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Animation name',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      ),
    );

    controller.dispose();

    if (newName != null && newName.isNotEmpty && newName != anim.name) {
      _renameAnimation(newName);
      setState(() {});
    }
  }
}
