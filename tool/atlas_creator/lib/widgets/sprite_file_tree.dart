import 'package:atlas_creator/controllers/atlas_selection_controller.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/services/sprite_drop_handler.dart';
import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:atlas_creator/widgets/editor_dialog.dart';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class SpriteFileTree extends StatefulWidget {
  const SpriteFileTree({
    required this.sprites,
    required this.selectionController,
    required this.onSpriteRemoved,
    required this.onSpritesAdded,
    required this.emptyFolders,
    required this.onFolderCreated,
    required this.onFolderDeleted,
    required this.onImport,
    required this.onClear,
    super.key,
  });

  final List<SpriteEntry> sprites;
  final AtlasSelectionController selectionController;
  final void Function(SpriteEntry) onSpriteRemoved;
  final void Function(List<SpriteEntry>) onSpritesAdded;
  final Set<String> emptyFolders;
  final void Function(String) onFolderCreated;
  final void Function(String folderName, List<SpriteEntry> spritesInFolder)
  onFolderDeleted;
  final VoidCallback onImport;
  final VoidCallback onClear;

  @override
  State<SpriteFileTree> createState() => _SpriteFileTreeState();
}

String _folderOf(String identifier) {
  final slash = identifier.lastIndexOf('/');
  return slash < 0 ? '' : identifier.substring(0, slash);
}

typedef _TreeRow = ({String folder, SpriteEntry? sprite, int count});

class _SpriteFileTreeState extends State<SpriteFileTree> {
  static const _rowHeight = 34.0;
  final _dropHandler = SpriteDropHandler();
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _collapsed = <String>{};
  String? _dropFolder;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    widget.selectionController.addListener(_revealSelection);
  }

  @override
  void didUpdateWidget(SpriteFileTree oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectionController != oldWidget.selectionController) {
      oldWidget.selectionController.removeListener(_revealSelection);
      widget.selectionController.addListener(_revealSelection);
      _revealSelection();
    }
    if (widget.sprites.isEmpty) _search.clear();
  }

  @override
  void dispose() {
    widget.selectionController.removeListener(_revealSelection);
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _revealSelection() {
    final id = widget.selectionController.selectedSpriteId;
    setState(() {
      if (id != null) _collapsed.remove(_folderOf(id));
    });
  }

  List<_TreeRow> _rows() {
    final query = _search.text.trim().toLowerCase();
    final groups = <String, List<SpriteEntry>>{
      for (final folder in widget.emptyFolders)
        if (folder.toLowerCase().contains(query)) folder: [],
    };
    for (final sprite in widget.sprites) {
      if (query.isNotEmpty &&
          !sprite.identifier.toLowerCase().contains(query)) {
        continue;
      }
      (groups[_folderOf(sprite.identifier)] ??= []).add(sprite);
    }
    final folders = groups.keys.toList()..sort();
    return [
      for (final folder in folders) ...[
        if (folder.isNotEmpty || folders.length > 1)
          (folder: folder, sprite: null, count: groups[folder]!.length),
        if (!_collapsed.contains(folder) ||
            folders.length == 1 && folder.isEmpty)
          for (final sprite in groups[folder]!)
            (folder: folder, sprite: sprite, count: 0),
      ],
    ];
  }

  void _filter() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(_collapsed.clear);
  }

  Future<void> _importDrop(DropDoneDetails details, String folder) async {
    final toaster = ShadToaster.of(context);
    setState(() => _loading = true);
    try {
      final entries = await _dropHandler.processDropDetails(
        details,
        folderPrefix: folder,
      );
      if (!mounted) return;
      if (entries.isEmpty) {
        toaster.show(
          const ShadToast(
            title: Text(
              'No supported images found. Try a PNG or a ZIP of images.',
            ),
          ),
        );
        return;
      }
      _search.clear();
      _collapsed.remove(folder);
      widget.onSpritesAdded(entries);
    } on Exception catch (error) {
      if (mounted) {
        toaster.show(
          ShadToast.destructive(title: Text('Could not import images. $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createFolder() async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateFolderDialog(),
    );
    if (name == null || !mounted) return;
    _search.clear();
    _collapsed.remove(name);
    widget.onFolderCreated(name);
  }

  Future<void> _deleteFolder(String folder) async {
    final sprites = widget.sprites
        .where((sprite) => _folderOf(sprite.identifier) == folder)
        .toList();
    final count = sprites.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => EditorDialog(
        title: 'Delete folder',
        icon: LucideIcons.folderX,
        width: 380,
        action: ShadButton.destructive(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('Delete'),
        ),
        child: Text(switch (count) {
          0 => 'Delete “$folder”?',
          1 => 'Delete “$folder” and the sprite inside?',
          _ => 'Delete “$folder” and all $count sprites inside?',
        }),
      ),
    );
    if (!mounted || confirmed != true) return;
    _collapsed.remove(folder);
    widget.onFolderDeleted(folder, sprites);
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final hasContent =
        widget.sprites.isNotEmpty || widget.emptyFolders.isNotEmpty;
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Row(
                    spacing: 8,
                    children: [
                      Text(
                        'Sprites',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      ShadBadge.secondary(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        foregroundColor: colors.mutedForeground,
                        backgroundColor: colors.muted,
                        child: Text('${widget.sprites.length}'),
                      ),
                    ],
                  ),
                ),
              ),
              EditorIconButton(
                tooltip: 'New folder',
                icon: LucideIcons.folderPlus,
                onPressed: _createFolder,
              ),
              EditorIconButton(
                tooltip: 'Import sprites',
                icon: LucideIcons.imagePlus,
                onPressed: widget.onImport,
              ),
            ],
          ),
        ),
        if (widget.sprites.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: ShadInput(
              controller: _search,
              style: const TextStyle(fontSize: 13),
              placeholderStyle: const TextStyle(fontSize: 13),
              placeholder: const Text('Search sprites'),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              autocorrect: false,
              leading: Icon(
                LucideIcons.search,
                size: 14,
                color: colors.mutedForeground,
              ),
              trailing: _search.text.isEmpty
                  ? const SizedBox(height: 22)
                  : EditorIconButton(
                      tooltip: 'Clear search',
                      icon: LucideIcons.x,
                      size: 22,
                      onPressed: () {
                        _search.clear();
                        _filter();
                      },
                    ),
              onChanged: (_) => _filter(),
            ),
          ),
        const Divider(height: 1),
        Expanded(child: _buildList(context, _rows())),
        if (hasContent) ...[
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(8),
            child: ShadButton.ghost(
              height: 32,
              mainAxisAlignment: MainAxisAlignment.start,
              foregroundColor: colors.mutedForeground,
              hoverForegroundColor: colors.destructive,
              leading: const Icon(LucideIcons.trash2, size: 15),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              onPressed: widget.onClear,
              child: const Text('Clear all', style: TextStyle(fontSize: 13)),
            ),
          ),
        ],
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxHeight >= 200
          ? panel
          : SingleChildScrollView(child: SizedBox(height: 200, child: panel)),
    );
  }

  Widget _buildList(BuildContext context, List<_TreeRow> rows) {
    final colors = ShadTheme.of(context).colorScheme;

    // desktop_drop delivers to every overlapping target, including ancestors.
    // Use a single target so a folder drop never imports a second root copy.
    String folderAt(Offset localPosition) {
      if (!_scroll.hasClients) return '';
      final index = ((localPosition.dy + _scroll.offset) / _rowHeight).floor();
      return rows.elementAtOrNull(index)?.folder ?? '';
    }

    void highlight(DropEventDetails details) {
      final folder = folderAt(details.localPosition);
      if (_dropFolder != folder) setState(() => _dropFolder = folder);
    }

    return DropTarget(
      enable: !_loading && (ModalRoute.isCurrentOf(context) ?? true),
      onDragEntered: highlight,
      onDragUpdated: highlight,
      onDragExited: (_) => setState(() => _dropFolder = null),
      onDragDone: (details) =>
          _importDrop(details, folderAt(details.localPosition)),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          border: _dropFolder == '' ? Border.all(color: colors.primary) : null,
        ),
        child: _loading
            ? const Center(child: CircularProgressIndicator.adaptive())
            : rows.isEmpty
            ? _EmptyState(searching: _search.text.isNotEmpty)
            : ListView.builder(
                controller: _scroll,
                itemExtent: _rowHeight,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                itemCount: rows.length,
                itemBuilder: (context, index) => _buildRow(rows[index]),
              ),
      ),
    );
  }

  Widget _buildRow(_TreeRow row) {
    final (:folder, :sprite, :count) = row;
    final expanded = !_collapsed.contains(folder);
    final dropping = folder == _dropFolder;
    if (sprite == null) {
      return _TreeTile(
        label: folder.isEmpty ? 'Root' : folder,
        highlighted: dropping,
        onTap: () => setState(() {
          if (expanded) {
            _collapsed.add(folder);
          } else {
            _collapsed.remove(folder);
          }
        }),
        leading: [
          Icon(
            expanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
            size: 14,
          ),
          const SizedBox(width: 5),
          Icon(
            expanded ? LucideIcons.folderOpen : LucideIcons.folder,
            size: 16,
          ),
        ],
        trailing: [
          Text(
            '$count',
            style: TextStyle(
              fontSize: 11,
              color: ShadTheme.of(context).colorScheme.mutedForeground,
            ),
          ),
          if (folder.isNotEmpty)
            EditorIconButton(
              tooltip: 'Delete folder',
              icon: LucideIcons.trash2,
              size: 26,
              onPressed: () => _deleteFolder(folder),
            ),
        ],
      );
    }
    final id = sprite.identifier;
    final label = id.split('/').last;
    final selected = id == widget.selectionController.selectedSpriteId;
    return _DraggableSprite(
      identifier: id,
      label: label,
      child: Semantics(
        selected: selected,
        child: _TreeTile(
          label: label,
          tooltip: id,
          highlighted: selected || dropping,
          onTap: () => widget.selectionController.toggle(id),
          leading: [
            SizedBox(width: folder.isEmpty ? 4 : 19),
            const Icon(LucideIcons.image, size: 15),
          ],
          trailing: [
            EditorIconButton(
              tooltip: 'Remove sprite',
              icon: LucideIcons.x,
              size: 26,
              onPressed: () => widget.onSpriteRemoved(sprite),
            ),
          ],
        ),
      ),
    );
  }
}

class _TreeTile extends StatelessWidget {
  const _TreeTile({
    required this.label,
    required this.highlighted,
    required this.onTap,
    required this.leading,
    required this.trailing,
    this.tooltip,
  });

  final String label;
  final String? tooltip;
  final bool highlighted;
  final VoidCallback onTap;
  final List<Widget> leading;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final radius = BorderRadius.circular(6);
    return Material(
      color: highlighted
          ? colors.primary.withValues(alpha: 0.12)
          : Colors.transparent,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: IconTheme.merge(
            data: IconThemeData(
              color: highlighted ? colors.primary : colors.mutedForeground,
            ),
            child: Row(
              children: [
                ...leading,
                const SizedBox(width: 8),
                Expanded(
                  child: Tooltip(
                    message: tooltip ?? label,
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: highlighted
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: highlighted ? colors.primary : colors.foreground,
                      ),
                    ),
                  ),
                ),
                ...trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DraggableSprite extends StatelessWidget {
  const _DraggableSprite({
    required this.identifier,
    required this.label,
    required this.child,
  });

  final String identifier;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final feedback = Material(
      elevation: 4,
      color: colors.popover,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            Icon(LucideIcons.image, size: 15, color: colors.primary),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 200),
              child: Text(label, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
    );
    final ghost = Opacity(opacity: 0.5, child: child);
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.android || platform == TargetPlatform.iOS) {
      return LongPressDraggable<String>(
        data: identifier,
        feedback: feedback,
        childWhenDragging: ghost,
        child: child,
      );
    }
    return Draggable<String>(
      data: identifier,
      feedback: feedback,
      childWhenDragging: ghost,
      child: child,
    );
  }
}

class _CreateFolderDialog extends StatefulWidget {
  const _CreateFolderDialog();

  @override
  State<_CreateFolderDialog> createState() => _CreateFolderDialogState();
}

class _CreateFolderDialogState extends State<_CreateFolderDialog> {
  String _name = '';

  void _submit() {
    if (_name.isNotEmpty) Navigator.of(context).pop(_name);
  }

  @override
  Widget build(BuildContext context) {
    return EditorDialog(
      title: 'New folder',
      icon: LucideIcons.folderPlus,
      width: 380,
      action: ShadButton(
        onPressed: _submit,
        enabled: _name.isNotEmpty,
        child: const Text('Create'),
      ),
      child: EditorField(
        label: 'Folder name',
        child: ShadInput(
          autofocus: true,
          autocorrect: false,
          onChanged: (value) => setState(() => _name = value.trim()),
          onSubmitted: (_) => _submit(),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.searching});

  final bool searching;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              searching ? LucideIcons.searchX : LucideIcons.folderOpen,
              size: 28,
              color: colors.mutedForeground.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text(
              searching ? 'No matching sprites' : 'No sprites yet',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 4),
            Text(
              searching
                  ? 'Try a different search.'
                  : 'Imported artwork appears here.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: colors.mutedForeground),
            ),
          ],
        ),
      ),
    );
  }
}
