import 'dart:ui' as ui;

import 'package:atlas_creator/controllers/atlas_selection_controller.dart';
import 'package:atlas_creator/models/sprite_entry.dart';
import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class SpriteInfoPanel extends StatelessWidget {
  const SpriteInfoPanel({
    required this.sprites,
    required this.selectionController,
    required this.result,
    required this.atlasSizePreset,
    required this.onClose,
    super.key,
  });

  final List<SpriteEntry> sprites;
  final AtlasSelectionController selectionController;
  final AtlasResult? result;
  final AtlasSizePreset atlasSizePreset;
  final VoidCallback onClose;

  _Placement? _findPlacement(String identifier) {
    final atlas = result;
    if (atlas == null) return null;
    for (final page in atlas.pages) {
      for (final packed in page.packedSprites) {
        if (packed.identifier == identifier) {
          return (page: page, sprite: packed);
        }
      }
      for (final alias in page.aliases) {
        if (alias.identifier == identifier) {
          return (page: page, sprite: alias.packedSprite);
        }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: selectionController,
      builder: (context, _) {
        final id = selectionController.selectedSpriteId;
        if (id == null) return const SizedBox.shrink();
        final entry = sprites
            .where((sprite) => sprite.identifier == id)
            .firstOrNull;
        return CustomScrollView(
          key: ValueKey(id),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Sprite details',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ),
                    EditorIconButton(
                      tooltip: 'Close',
                      icon: LucideIcons.x,
                      onPressed: onClose,
                    ),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(child: Divider(height: 1)),
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverToBoxAdapter(
                child: entry == null
                    ? const Text('Sprite unavailable')
                    : _Details(
                        key: ObjectKey(entry),
                        entry: entry,
                        placement: _findPlacement(id),
                        pageSize: atlasSizePreset.dimension,
                      ),
              ),
            ),
          ],
        );
      },
    );
  }
}

typedef _Placement = ({AtlasPage page, PackedSprite sprite});

class _Details extends StatefulWidget {
  const _Details({
    required this.entry,
    required this.pageSize,
    required this.placement,
    super.key,
  });

  final SpriteEntry entry;
  final int pageSize;
  final _Placement? placement;

  @override
  State<_Details> createState() => _DetailsState();
}

class _DetailsState extends State<_Details> {
  ui.Image? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _loadThumbnail();
  }

  Future<void> _loadThumbnail() async {
    ui.Codec? codec;
    try {
      codec = await ui.instantiateImageCodec(widget.entry.bytes);
      final frame = await codec.getNextFrame();
      if (mounted) {
        setState(() => _image = frame.image);
      } else {
        frame.image.dispose();
      }
    } on Exception {
      if (mounted) setState(() => _failed = true);
    } finally {
      codec?.dispose();
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final id = widget.entry.identifier;
    final image = _image;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.border),
          ),
          child: Padding(
            padding: const EdgeInsets.all(1),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Checkerboard(
                child: SizedBox(
                  height: 150,
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: _thumbnail(image),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Tooltip(
                message: id,
                child: Text(
                  id,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
            _CopyButton(label: 'identifier', value: id),
          ],
        ),
        if (image != null)
          _SourceDetails(width: image.width, height: image.height),
        if (image != null || widget.placement != null)
          _AtlasDetails(
            pageSize: widget.pageSize,
            image: image,
            placement: widget.placement,
          ),
      ],
    );
  }

  Widget _thumbnail(ui.Image? image) {
    if (_failed) {
      return const Center(
        child: Text('Preview unavailable', textAlign: TextAlign.center),
      );
    }
    if (image == null) {
      return const Center(
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator.adaptive(strokeWidth: 2),
        ),
      );
    }
    return RawImage(
      image: image,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.none,
    );
  }
}

class _SourceDetails extends StatelessWidget {
  const _SourceDetails({required this.width, required this.height});

  final int width;
  final int height;

  @override
  Widget build(BuildContext context) {
    final bytes = width * height * 4;
    final kb = bytes / 1024;
    return _Section(
      title: 'Source image',
      properties: {
        'Dimensions': '$width × $height px',
        'Decoded size': kb >= 1024
            ? '${(kb / 1024).toStringAsFixed(2)} MB'
            : '${kb.toStringAsFixed(1)} KB',
        'Bytes': bytes.toString().replaceAllMapped(
          RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
          (match) => '${match[1]},',
        ),
      },
    );
  }
}

class _AtlasDetails extends StatelessWidget {
  const _AtlasDetails({
    required this.pageSize,
    required this.image,
    required this.placement,
  });

  final int pageSize;
  final ui.Image? image;
  final _Placement? placement;

  @override
  Widget build(BuildContext context) {
    final page = placement?.page;
    final sprite = placement?.sprite;
    final trim = sprite?.frame.trimRect;
    final occupied = sprite == null
        ? image!.width * image!.height
        : sprite.packedWidth * sprite.packedHeight;
    final width = page?.width ?? pageSize;
    final height = page?.height ?? pageSize;
    final coverage = occupied * 100 / (width * height);
    final percentage = coverage > 0 && coverage < 0.01
        ? '<0.01%'
        : '${coverage.toStringAsFixed(2)}%';
    return _Section(
      title: page == null
          ? 'Atlas estimate'
          : 'Atlas page ${page.pageIndex + 1}',
      action: sprite == null
          ? null
          : _CopyButton(
              label: 'packed rectangle',
              value:
                  '${sprite.x}, ${sprite.y}, ${sprite.packedWidth}, ${sprite.packedHeight}',
            ),
      properties: {
        'Page size': '$width × $height',
        'Coverage': percentage,
        if (sprite != null) ...{
          'Position': '${sprite.x}, ${sprite.y}',
          'Packed size': '${sprite.packedWidth} × ${sprite.packedHeight}',
          'Rotated': sprite.rotated ? 'Yes' : 'No',
          'Trimmed': trim!.isTrimmed ? 'Yes' : 'No',
          if (trim.isTrimmed) ...{
            'Trimmed size': '${trim.width} × ${trim.height}',
            'Trim offset': '${trim.offsetX}, ${trim.offsetY}',
          },
        },
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.properties, this.action});

  final String title;
  final Map<String, String> properties;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      children: [
        const Divider(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            if (action != null) action!,
          ],
        ),
        const SizedBox(height: 6),
        for (final property in properties.entries)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Text(
                    property.key,
                    style: text.bodySmall?.copyWith(
                      color: colors.mutedForeground,
                    ),
                  ),
                ),
                Flexible(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      property.value,
                      textAlign: TextAlign.right,
                      style: text.bodySmall?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _CopyButton extends StatelessWidget {
  const _CopyButton({required this.label, required this.value});

  final String label;
  final String value;

  Future<void> _copy(BuildContext context) async {
    final toaster = ShadToaster.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (!context.mounted) return;
      toaster.show(
        const ShadToast(
          title: Text('Copied to clipboard'),
          duration: Duration(seconds: 2),
        ),
      );
    } on PlatformException {
      if (!context.mounted) return;
      toaster.show(
        const ShadToast.destructive(title: Text('Clipboard unavailable')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return EditorIconButton(
      icon: LucideIcons.copy,
      size: 28,
      tooltip: 'Copy $label',
      onPressed: () => _copy(context),
    );
  }
}
