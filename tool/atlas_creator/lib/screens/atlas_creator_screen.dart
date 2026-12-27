import 'dart:typed_data';

import 'package:atlas_creator/controllers/atlas_selection_controller.dart';
import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/services/atlas_creator_service.dart';
import 'package:atlas_creator/widgets/animation_timeline_panel.dart';
import 'package:atlas_creator/widgets/atlas_preview_panel.dart';
import 'package:atlas_creator/widgets/atlas_settings_dialog.dart';
import 'package:atlas_creator/widgets/export_dialog.dart';
import 'package:atlas_creator/widgets/sprite_file_tree.dart';
import 'package:atlas_creator/widgets/sprite_info_panel.dart';
import 'package:atlas_creator/widgets/sprite_sheet_import_wizard.dart';
import 'package:atlas_creator/widgets/sprite_sheet_prompt_dialog.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';

/// Applies a vertical drag delta to the animation panel's height, clamped
/// between [minHeight] and [maxHeight].
///
/// Dragging the resize handle up (negative [deltaY]) grows the panel;
/// dragging down shrinks it. Guards against [maxHeight] dropping below
/// [minHeight] (e.g. a very short window), which would otherwise make
/// `clamp` throw.
double clampAnimationPanelHeight({
  required double current,
  required double deltaY,
  required double minHeight,
  required double maxHeight,
}) {
  final effectiveMax = maxHeight < minHeight ? minHeight : maxHeight;
  return (current - deltaY).clamp(minHeight, effectiveMax);
}

class AtlasCreatorScreen extends StatefulWidget {
  const AtlasCreatorScreen({super.key});

  @override
  State<AtlasCreatorScreen> createState() => _AtlasCreatorScreenState();
}

class _AtlasCreatorScreenState extends State<AtlasCreatorScreen> {
  static const double _defaultAnimationPanelHeight = 380;
  static const double _minAnimationPanelHeight = 150;
  static const double _minTopAreaHeight = 200;
  static const double _resizeHandleHeight = 8;
  static const double _bottomToolbarHeightEstimate = 56;

  double _animationPanelHeight = _defaultAnimationPanelHeight;

  final _service = AtlasCreatorService();
  final _sprites = <SpriteEntry>[];
  final _emptyFolders = <String>{};
  final _selectionController = AtlasSelectionController();
  final _animations = <AnimationEntry>[];
  AtlasResult? _result;
  bool _isBuilding = false;
  String? _error;
  AtlasBuildProgress? _buildProgress;
  bool _showAnimationPanel = false;
  int? _timelineFocusIndex;
  int _timelineSession = 0;

  AtlasSizePreset _sizePreset = AtlasSizePreset.size4k;
  int _padding = 1;
  bool _allowRotation = true;
  int _trimTolerance = 0;
  PackingAlgorithm _packingAlgorithm = PackingAlgorithm.maxRectsBssf;
  double _scalePercent = 100;

  Future<void> _onSpritesAdded(List<SpriteEntry> entries) async {
    if (entries.length == 1) {
      final entry = entries.single;
      final fileName = entry.identifier.split('/').last;
      final isSpriteSheet = await showSpriteSheetPrompt(context, fileName);
      if (!mounted) return;
      if (isSpriteSheet) {
        await _importSpriteSheet(entry);
        return;
      }
    }
    _addSprites(entries);
  }

  void _addSprites(List<SpriteEntry> entries) {
    setState(() {
      _sprites.addAll(entries);
      _error = null;
      for (final entry in entries) {
        final parts = entry.identifier.split('/');
        if (parts.length > 1) {
          final folder = parts.sublist(0, parts.length - 1).join('/');
          _emptyFolders.remove(folder);
        }
      }
    });
  }

  Future<void> _importSpriteSheet(SpriteEntry entry) async {
    final import = await showDialog<SpriteSheetImportResult>(
      context: context,
      builder: (context) => SpriteSheetImportWizard(entry: entry),
    );
    if (import == null || !mounted) return;

    _addSprites(import.entries);

    if (!import.createAnimation) return;

    await _buildAtlas();
    if (!mounted || _error != null) return;

    final animation = AnimationEntry(
      name: _uniqueAnimationName(import.animationName),
      frames: [
        for (final sliced in import.entries)
          AnimationFrameEntry(spriteIdentifier: sliced.identifier),
      ],
    );

    setState(() {
      _animations.add(animation);
      _timelineFocusIndex = _animations.length - 1;
      _timelineSession++;
      _showAnimationPanel = true;
    });
  }

  String _uniqueAnimationName(String baseName) {
    if (!_animations.any((a) => a.name == baseName)) return baseName;
    var index = 2;
    while (_animations.any((a) => a.name == '${baseName}_$index')) {
      index++;
    }
    return '${baseName}_$index';
  }

  void _onFolderCreated(String folderName) {
    setState(() {
      _emptyFolders.add(folderName);
    });
  }

  void _onFolderDeleted(String folderName, List<SpriteEntry> spritesInFolder) {
    setState(() {
      _emptyFolders.remove(folderName);
      for (final sprite in spritesInFolder) {
        _sprites.remove(sprite);
      }
    });
  }

  void _onSpriteRemoved(SpriteEntry entry) {
    setState(() {
      _sprites.remove(entry);
    });
  }

  void _clearSprites() {
    _selectionController.clear();
    setState(() {
      _sprites.clear();
      _emptyFolders.clear();
      _animations.clear();
      _result?.dispose();
      _result = null;
      _error = null;
      _showAnimationPanel = false;
    });
  }

  Future<void> _buildAtlas() async {
    if (_sprites.isEmpty || _isBuilding) return;

    setState(() {
      _isBuilding = true;
      _error = null;
      _buildProgress = null;
    });

    try {
      final sourceSprites = _sprites
          .map(
            (e) => SourceSprite(identifier: e.identifier, imageBytes: e.bytes),
          )
          .toList();

      final progressStream = _service.buildAtlasWithProgress(
        sprites: sourceSprites,
        sizePreset: _sizePreset,
        padding: _padding,
        allowRotation: _allowRotation,
        trimTolerance: _trimTolerance,
        packingAlgorithm: _packingAlgorithm,
        scalePercent: _scalePercent,
      );

      await for (final progress in progressStream) {
        if (!mounted) continue;
        setState(() {
          _buildProgress = progress;
        });
      }

      final result = _service.getResult();
      if (!mounted) {
        result.dispose();
        return;
      }

      _result?.dispose();
      setState(() {
        _result = result;
        _isBuilding = false;
        _buildProgress = null;
      });
    } on AtlasBuildException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _isBuilding = false;
        _buildProgress = null;
      });
    } on Exception catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _isBuilding = false;
        _buildProgress = null;
      });
    }
  }

  Future<void> _exportAtlas() async {
    if (_result == null) return;

    final settings = await showDialog<ExportSettings>(
      context: context,
      builder: (context) => const ExportDialog(),
    );

    if (!mounted || settings == null || _result == null) return;

    final animationDescriptors = _animations
        .where((a) => a.frames.isNotEmpty)
        .map((a) => a.toDescriptor())
        .toList();

    await _service.exportAtlas(
      _result!,
      settings,
      animations: animationDescriptors,
    );
  }

  @override
  void initState() {
    super.initState();
    _selectionController.addListener(_onSelectionChanged);
  }

  @override
  void dispose() {
    _selectionController
      ..removeListener(_onSelectionChanged)
      ..dispose();
    _result?.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    setState(() {});
  }

  Future<void> _showSettingsDialog() async {
    final settings = await showDialog<AtlasSettings>(
      context: context,
      builder: (context) => AtlasSettingsDialog(
        sizePreset: _sizePreset,
        padding: _padding,
        allowRotation: _allowRotation,
        trimTolerance: _trimTolerance,
        packingAlgorithm: _packingAlgorithm,
        scalePercent: _scalePercent,
      ),
    );

    if (mounted && settings != null) {
      setState(() {
        _sizePreset = settings.sizePreset;
        _padding = settings.padding;
        _allowRotation = settings.allowRotation;
        _trimTolerance = settings.trimTolerance;
        _packingAlgorithm = settings.packingAlgorithm;
        _scalePercent = settings.scalePercent;
      });
    }
  }

  void _onAnimationPanelResize(double deltaY, double maxHeight) {
    setState(() {
      _animationPanelHeight = clampAnimationPanelHeight(
        current: _animationPanelHeight,
        deltaY: deltaY,
        minHeight: _minAnimationPanelHeight,
        maxHeight: maxHeight,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final showAnimationPanel = _showAnimationPanel && _result != null;

    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final maxAnimationPanelHeight = constraints.maxHeight -
              _minTopAreaHeight -
              _resizeHandleHeight -
              _bottomToolbarHeightEstimate;
          final animationPanelHeight = _animationPanelHeight.clamp(
            _minAnimationPanelHeight,
            maxAnimationPanelHeight < _minAnimationPanelHeight
                ? _minAnimationPanelHeight
                : maxAnimationPanelHeight,
          );

          return Column(
            children: [
              Expanded(
                child: Row(
                  children: [
                    SizedBox(
                      width: 320,
                      child: Column(
                        children: [
                          Expanded(
                            child: SpriteFileTree(
                              sprites: _sprites,
                              selectionController: _selectionController,
                              onSpriteRemoved: _onSpriteRemoved,
                              onSpritesAdded: _onSpritesAdded,
                              emptyFolders: _emptyFolders,
                              onFolderCreated: _onFolderCreated,
                              onFolderDeleted: _onFolderDeleted,
                            ),
                          ),
                          if (_sprites.isNotEmpty || _emptyFolders.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.all(8),
                              child: Row(
                                children: [
                                  TextButton.icon(
                                    onPressed:
                                        _isBuilding ? null : _clearSprites,
                                    icon: const Icon(Icons.clear_all),
                                    label: const Text('Clear'),
                                  ),
                                  const Spacer(),
                                  Text('${_sprites.length} sprites'),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: Stack(
                        children: [
                          if (_isBuilding)
                            _BuildProgressView(progress: _buildProgress)
                          else if (_error != null)
                            Center(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  _error!,
                                  style: TextStyle(
                                    color: colorScheme.error,
                                  ),
                                ),
                              ),
                            )
                          else
                            AtlasPreviewPanel(
                              result: _result,
                              selectionController: _selectionController,
                            ),
                          Positioned(
                            top: 16,
                            right: 16,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FloatingActionButton.small(
                                  heroTag: 'settings',
                                  onPressed: _showSettingsDialog,
                                  tooltip: 'Atlas Settings',
                                  child: const Icon(Icons.settings),
                                ),
                                const SizedBox(width: 8),
                                FloatingActionButton.small(
                                  heroTag: 'build',
                                  onPressed: _sprites.isNotEmpty && !_isBuilding
                                      ? _buildAtlas
                                      : null,
                                  tooltip: 'Build Atlas',
                                  backgroundColor:
                                      _sprites.isNotEmpty && !_isBuilding
                                          ? null
                                          : colorScheme.surfaceContainerHighest,
                                  child: const Icon(Icons.build),
                                ),
                                const SizedBox(width: 8),
                                FloatingActionButton.small(
                                  heroTag: 'export',
                                  onPressed: _result != null && !_isBuilding
                                      ? _exportAtlas
                                      : null,
                                  tooltip: 'Export Atlas',
                                  backgroundColor:
                                      _result != null && !_isBuilding
                                          ? null
                                          : colorScheme.surfaceContainerHighest,
                                  child: const Icon(Icons.download),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_selectionController.selectedSpriteId != null) ...[
                      const VerticalDivider(width: 1),
                      SizedBox(
                        width: 280,
                        child: SpriteInfoPanel(
                          sprites: _sprites,
                          selectionController: _selectionController,
                          result: _result,
                          atlasSizePreset: _sizePreset,
                          onClose: _selectionController.clear,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (showAnimationPanel) ...[
                _AnimationPanelResizeHandle(
                  onDragDelta: (deltaY) => _onAnimationPanelResize(
                    deltaY,
                    maxAnimationPanelHeight,
                  ),
                ),
                SizedBox(
                  height: animationPanelHeight,
                  child: AnimationTimelinePanel(
                    key: ValueKey('timeline_$_timelineSession'),
                    animations: _animations,
                    sprites: _sprites,
                    result: _result,
                    initialSelectedIndex: _timelineFocusIndex,
                    onAnimationsChanged: () => setState(() {}),
                    onClose: () => setState(() => _showAnimationPanel = false),
                  ),
                ),
              ],
              _BottomToolbar(
                showAnimationPanel: _showAnimationPanel,
                hasResult: _result != null,
                onToggleAnimationPanel: () => setState(
                  () => _showAnimationPanel = !_showAnimationPanel,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _AnimationPanelResizeHandle extends StatelessWidget {
  const _AnimationPanelResizeHandle({required this.onDragDelta});

  static const double height = 8;

  final ValueChanged<double> onDragDelta;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (details) => onDragDelta(details.delta.dy),
        child: Container(
          height: height,
          color: colorScheme.surfaceContainer,
          alignment: Alignment.center,
          child: Container(
            width: 32,
            height: 3,
            decoration: BoxDecoration(
              color: colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomToolbar extends StatelessWidget {
  const _BottomToolbar({
    required this.showAnimationPanel,
    required this.hasResult,
    required this.onToggleAnimationPanel,
  });

  final bool showAnimationPanel;
  final bool hasResult;
  final VoidCallback onToggleAnimationPanel;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        border: Border(
          top: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      child: Row(
        children: [
          TextButton.icon(
            onPressed: hasResult ? onToggleAnimationPanel : null,
            icon: Icon(
              showAnimationPanel
                  ? Icons.keyboard_arrow_down
                  : Icons.keyboard_arrow_up,
            ),
            label: Text(
              showAnimationPanel ? 'Hide Animations' : 'Show Animations',
            ),
            style: TextButton.styleFrom(
              foregroundColor: showAnimationPanel ? colorScheme.primary : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _BuildProgressView extends StatelessWidget {
  const _BuildProgressView({required this.progress});

  final AtlasBuildProgress? progress;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final prog = progress;

    if (prog == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 200,
              height: 200,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 160,
                    height: 160,
                    child: CircularProgressIndicator(
                      value: prog.progress,
                      strokeWidth: 8,
                      backgroundColor: colorScheme.surfaceContainerHighest,
                    ),
                  ),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${(prog.progress * 100).toInt()}%',
                        style: Theme.of(context).textTheme.headlineLarge,
                      ),
                      Text(
                        '${prog.current} / ${prog.total}',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Text(
              prog.phaseLabel,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (prog.message != null) ...[
              const SizedBox(height: 8),
              Text(
                prog.message!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class SpriteEntry {
  SpriteEntry({
    required this.identifier,
    required this.bytes,
  });

  final String identifier;
  final Uint8List bytes;
}
