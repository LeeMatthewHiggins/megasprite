import 'package:atlas_creator/controllers/atlas_selection_controller.dart';
import 'package:atlas_creator/models/animation_entry.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/services/atlas_creator_service.dart';
import 'package:atlas_creator/services/sprite_drop_handler.dart';
import 'package:atlas_creator/widgets/animation_timeline_panel.dart';
import 'package:atlas_creator/widgets/atlas_preview_panel.dart';
import 'package:atlas_creator/widgets/atlas_settings_dialog.dart';
import 'package:atlas_creator/widgets/editor_bar.dart';
import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:atlas_creator/widgets/export_dialog.dart';
import 'package:atlas_creator/widgets/sprite_drop_zone.dart';
import 'package:atlas_creator/widgets/sprite_file_tree.dart';
import 'package:atlas_creator/widgets/sprite_info_panel.dart';
import 'package:atlas_creator/widgets/sprite_sheet_import_wizard.dart';
import 'package:atlas_creator/widgets/sprite_sheet_prompt_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

// A short viewport can push the upper limit below the minimum.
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

  double _animationPanelHeight = _defaultAnimationPanelHeight;

  final _scaffold = GlobalKey<ScaffoldState>();
  bool _drawerOpen = false;
  bool _isExporting = false;
  bool _importing = false;
  bool get _busy => _isBuilding || _importing || _isExporting;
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

  AtlasSettings _settings = const AtlasSettings(
    sizePreset: AtlasSizePreset.size4k,
    padding: 1,
    allowRotation: true,
    trimTolerance: 0,
    packingAlgorithm: PackingAlgorithm.maxRectsBssf,
    scalePercent: 100,
  );
  AtlasSettings? _beforeSample;

  void _restoreSettings() {
    if (_beforeSample != null) _settings = _beforeSample!;
    _beforeSample = null;
  }

  void _notify(String message) {
    if (!mounted) return;
    ShadToaster.of(context).show(ShadToast(title: Text(message)));
  }

  Future<void> _readFiles(Future<List<SpriteEntry>?> Function() read) async {
    if (_busy) return;
    setState(() => _importing = true);
    try {
      final entries = await read();
      if (!mounted || entries == null) return;
      if (entries.isEmpty) {
        _notify('No supported images found. Try a PNG or a ZIP of images.');
        return;
      }
      await _onSpritesAdded(entries);
    } on Exception catch (e) {
      _notify('Could not import images. $e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _sample() async {
    if (_busy || _sprites.isNotEmpty) return;
    setState(() => _importing = true);
    try {
      const names = [
        'chest',
        'coin',
        'crystal',
        'heart',
        'potion',
        'star',
        'slime_1',
        'slime_2',
        'slime_3',
      ];
      final entries = await Future.wait(
        names.map((name) async {
          final bytes = await rootBundle.load('assets/sample/$name.png');
          return SpriteEntry(
            identifier: '$name.png',
            bytes: Uint8List.sublistView(bytes),
          );
        }),
      );
      if (!mounted) return;
      _beforeSample = _settings;
      _settings = const AtlasSettings(
        sizePreset: AtlasSizePreset.size512,
        padding: 4,
        allowRotation: false,
        trimTolerance: 0,
        packingAlgorithm: PackingAlgorithm.maxRectsBssf,
        scalePercent: 100,
      );
      _addSprites(entries);
      _animations.add(
        AnimationEntry(
          name: 'Idle',
          frameRate: 6,
          loopMode: LoopMode.pingPong,
          frames: [
            for (final name in names.skip(6))
              AnimationFrameEntry(spriteIdentifier: '$name.png'),
          ],
        ),
      );
      await _buildAtlas();
    } on Exception catch (e) {
      _notify('Could not load the sample. $e');
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _invalidate() {
    _result?.dispose();
    _result = null;
    _error = null;
  }

  Future<void> _onSpritesAdded(List<SpriteEntry> entries) async {
    if (entries.length == 1) {
      final entry = entries.single;
      final fileName = entry.identifier.split('/').last;
      final isSpriteSheet = await chooseSpriteSheetImport(context, fileName);
      if (!mounted || isSpriteSheet == null) return;
      if (isSpriteSheet) {
        await _importSpriteSheet(entry);
        return;
      }
    }
    _addSprites(entries);
  }

  bool _addSprites(List<SpriteEntry> entries) {
    final ids = _sprites.map((sprite) => sprite.identifier).toSet();
    for (final entry in entries) {
      if (!ids.add(entry.identifier)) {
        _notify(
          'Already in use: ${entry.identifier}. Rename the duplicate and import again.',
        );
        return false;
      }
    }
    setState(() {
      _invalidate();
      _sprites.addAll(entries);
      for (final entry in entries) {
        final parts = entry.identifier.split('/');
        if (parts.length > 1) {
          final folder = parts.sublist(0, parts.length - 1).join('/');
          _emptyFolders.remove(folder);
        }
      }
    });
    return true;
  }

  Future<void> _importSpriteSheet(SpriteEntry entry) async {
    final import = await showDialog<SpriteSheetImportResult>(
      context: context,
      builder: (context) => SpriteSheetImportWizard(entry: entry),
    );
    if (import == null || !mounted) return;

    if (!_addSprites(import.entries)) return;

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

  void _remove(List<SpriteEntry> entries, {String? folder}) {
    final ids = entries.map((e) => e.identifier).toSet();
    if (ids.contains(_selectionController.selectedSpriteId)) {
      _selectionController.clear();
    }
    setState(() {
      if (folder != null) _emptyFolders.remove(folder);
      if (ids.isEmpty) return;
      _invalidate();
      _sprites.removeWhere((sprite) => ids.contains(sprite.identifier));
      for (final animation in _animations) {
        animation.frames.removeWhere(
          (frame) => ids.contains(frame.spriteIdentifier),
        );
      }
      if (_sprites.isEmpty) {
        _restoreSettings();
        _animations.clear();
        _showAnimationPanel = false;
        _timelineFocusIndex = null;
      }
    });
  }

  Future<void> _clearSprites() async {
    final clear = await showDialog<bool>(
      context: context,
      builder: (context) => EditorDialog(
        title: 'Clear workspace?',
        icon: LucideIcons.trash2,
        action: ShadButton.destructive(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Clear workspace'),
        ),
        child: const Text(
          'This removes all sprites, folders and animations from the editor. Your original files stay on disk.',
        ),
      ),
    );
    if (!mounted || clear != true) return;
    _scaffold.currentState?.closeDrawer();
    _selectionController.clear();
    setState(() {
      _restoreSettings();
      _sprites.clear();
      _emptyFolders.clear();
      _animations.clear();
      _invalidate();
      _timelineFocusIndex = null;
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
        sizePreset: _settings.sizePreset,
        padding: _settings.padding,
        allowRotation: _settings.allowRotation,
        trimTolerance: _settings.trimTolerance,
        packingAlgorithm: _settings.packingAlgorithm,
        scalePercent: _settings.scalePercent,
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

    setState(() => _isExporting = true);
    try {
      if (await _service.exportAtlas(
        _result!,
        settings,
        animations: animationDescriptors,
      )) {
        _notify('Exported ${settings.baseName}.');
      }
    } on Exception catch (e) {
      _notify('Could not export the atlas. $e');
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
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
    if (_selectionController.selectedSpriteId != null) {
      _scaffold.currentState?.closeDrawer();
    }
    setState(() {});
  }

  Future<void> _showSettingsDialog() async {
    final settings = await showDialog<AtlasSettings>(
      context: context,
      builder: (context) => AtlasSettingsDialog(
        sizePreset: _settings.sizePreset,
        padding: _settings.padding,
        allowRotation: _settings.allowRotation,
        trimTolerance: _settings.trimTolerance,
        packingAlgorithm: _settings.packingAlgorithm,
        scalePercent: _settings.scalePercent,
      ),
    );

    if (mounted && settings != null) {
      if (_settings.sizePreset == settings.sizePreset &&
          _settings.padding == settings.padding &&
          _settings.allowRotation == settings.allowRotation &&
          _settings.trimTolerance == settings.trimTolerance &&
          _settings.packingAlgorithm == settings.packingAlgorithm &&
          _settings.scalePercent == settings.scalePercent) {
        return;
      }
      setState(() {
        _invalidate();
        _settings = settings;
        _beforeSample = null;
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

  void _openFiles() {
    _scaffold.currentState?.closeDrawer();
    _readFiles(pickSprites);
  }

  Widget _tree() => SpriteFileTree(
    sprites: _sprites,
    selectionController: _selectionController,
    onSpriteRemoved: (entry) => _remove([entry]),
    onSpritesAdded: (entries) {
      if (_busy) return;
      _scaffold.currentState?.closeDrawer();
      _onSpritesAdded(entries);
    },
    emptyFolders: _emptyFolders,
    onFolderCreated: _onFolderCreated,
    onFolderDeleted: (folder, sprites) => _remove(sprites, folder: folder),
    onImport: _openFiles,
    onClear: _clearSprites,
  );

  Widget _inspector() => SpriteInfoPanel(
    sprites: _sprites,
    selectionController: _selectionController,
    result: _result,
    atlasSizePreset: _settings.sizePreset,
    onClose: () {
      _scaffold.currentState?.closeEndDrawer();
      _selectionController.clear();
    },
  );

  Widget _preview(bool inlineInspector) {
    final selected = _selectionController.selectedSpriteId;
    if (_isBuilding) return _BuildProgressView(progress: _buildProgress);
    return SpriteDropZone(
      onDrop: _busy || _drawerOpen || ModalRoute.isCurrentOf(context) == false
          ? null
          : (files) =>
                _readFiles(() => SpriteDropHandler().processDropDetails(files)),
      child: AtlasPreviewPanel(
        result: _result,
        selectionController: _selectionController,
        onInspect: !inlineInspector && selected != null
            ? () => _scaffold.currentState?.openEndDrawer()
            : null,
        animationActive: _showAnimationPanel,
        onAnimations: _result == null
            ? null
            : () => setState(() => _showAnimationPanel = !_showAnimationPanel),
        empty: _sprites.isEmpty,
        placeholder: _sprites.isEmpty
            ? ImportArtwork(onImport: _openFiles, onSample: _sample)
            : SourceGallery(
                sprites: _sprites,
                selected: selected,
                onSelect: _selectionController.toggle,
              ),
      ),
    );
  }

  Widget _layout(BoxConstraints space, bool sidebar, bool inlineInspector) {
    final maxHeight = space.maxHeight - _minTopAreaHeight - _resizeHandleHeight;
    final show = _showAnimationPanel && _result != null && !_isBuilding;
    final stacked = !sidebar || maxHeight < _minAnimationPanelHeight;
    final timelineHeight = show
        ? stacked
              ? (space.maxHeight - 50).clamp(0.0, space.maxHeight)
              : _animationPanelHeight.clamp(_minAnimationPanelHeight, maxHeight)
        : 0.0;
    return Column(
      children: [
        Expanded(
          child: Row(
            children: [
              if (sidebar) ...[
                SizedBox(
                  width: space.maxWidth >= 1040 ? 266 : 222,
                  child: _tree(),
                ),
                const VerticalDivider(width: 1),
              ],
              Expanded(child: _preview(inlineInspector)),
              if (inlineInspector &&
                  _selectionController.selectedSpriteId != null) ...[
                const VerticalDivider(width: 1),
                SizedBox(width: 268, child: _inspector()),
              ],
            ],
          ),
        ),
        if (show) ...[
          if (!stacked)
            _AnimationPanelResizeHandle(
              onDragDelta: (delta) => _onAnimationPanelResize(delta, maxHeight),
            ),
          SizedBox(
            height: timelineHeight,
            child: AnimationTimelinePanel(
              key: ValueKey(_timelineSession),
              animations: _animations,
              sprites: _sprites,
              result: _result,
              initialSelectedIndex: _timelineFocusIndex,
              onAnimationsChanged: () => setState(() {}),
              onClose: () => setState(() => _showAnimationPanel = false),
            ),
          ),
        ],
      ],
    );
  }

  String get _status {
    if (_isBuilding) return 'Building atlas…';
    if (_isExporting) return 'Exporting…';
    if (_importing) return 'Reading images…';
    if (_sprites.isEmpty) return 'Ready to import';
    final count = _sprites.length;
    final sprites = '$count ${count == 1 ? 'sprite' : 'sprites'}';
    final atlas = _result;
    if (atlas == null) {
      return '$sprites  ·  Build the atlas to animate or export';
    }
    final efficiency = (atlas.overallEfficiency * 100).toStringAsFixed(1);
    final duplicates = atlas.duplicateCount;
    final unique = duplicates > 0
        ? '  ·  ${atlas.uniqueSpriteCount} unique  ·  $duplicates duplicate${duplicates == 1 ? "" : "s"}'
        : '';
    return '$sprites$unique  ·  $efficiency% packed';
  }

  void _drawerChanged(bool open) => setState(() => _drawerOpen = open);

  Widget _header(bool sidebar) {
    final hasSprites = _sprites.isNotEmpty;
    final active = _result != null;
    return EditorBar(
      onLibrary: sidebar ? null : () => _scaffold.currentState?.openDrawer(),
      onSettings: _showSettingsDialog,
      onImport: _openFiles,
      onBuild: hasSprites && !_busy ? _buildAtlas : null,
      onExport: active && !_busy ? _exportAtlas : null,
      hasSprites: hasSprites,
      hasResult: active,
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final sidebar = size.width >= 760;
    final inlineInspector = size.width >= 1040;
    final active = _result != null;
    final scale =
        _settings.scalePercent == _settings.scalePercent.roundToDouble()
        ? _settings.scalePercent.round().toString()
        : _settings.scalePercent.toString();
    return Scaffold(
      key: _scaffold,
      onDrawerChanged: _drawerChanged,
      onEndDrawerChanged: _drawerChanged,
      drawerEnableOpenDragGesture: !_busy,
      endDrawerEnableOpenDragGesture: !_busy,
      drawer: sidebar ? null : Drawer(child: SafeArea(child: _tree())),
      endDrawer:
          inlineInspector || _selectionController.selectedSpriteId == null
          ? null
          : Drawer(child: SafeArea(child: _inspector())),
      body: SafeArea(
        child: AbsorbPointer(
          absorbing: _busy,
          child: Column(
            children: [
              _header(sidebar),
              const Divider(height: 1),
              if (_isExporting || _importing && !_isBuilding)
                const LinearProgressIndicator(minHeight: 2),
              if (_error != null)
                Container(
                  color: Theme.of(context).colorScheme.errorContainer,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _error!,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onErrorContainer,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Dismiss',
                        icon: const Icon(LucideIcons.x),
                        onPressed: () => setState(() => _error = null),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, space) =>
                      _layout(space, sidebar, inlineInspector),
                ),
              ),
              if (size.height > 520)
                EditorStatus(
                  ready: active,
                  message: _status,
                  settings:
                      '${_settings.packingAlgorithm.label}  ·  ${_settings.sizePreset.dimension} × ${_settings.sizePreset.dimension}  ·  ${_settings.padding} px padding  ·  $scale% scale',
                ),
            ],
          ),
        ),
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

class _BuildProgressView extends StatelessWidget {
  const _BuildProgressView({required this.progress});
  final AtlasBuildProgress? progress;

  @override
  Widget build(BuildContext context) {
    final p = progress;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: SizedBox(
          width: 300,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                p?.phaseLabel ?? 'Building atlas',
                style: ShadTheme.of(context).textTheme.large,
              ),
              const SizedBox(height: 14),
              LinearProgressIndicator(value: p?.progress),
              if (p != null) ...[
                const SizedBox(height: 10),
                Text(
                  '${p.current} / ${p.total}   ·   ${(p.progress * 100).round()}%',
                  style: ShadTheme.of(context).textTheme.muted,
                ),
                if (p.message != null)
                  Text(
                    p.message!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
