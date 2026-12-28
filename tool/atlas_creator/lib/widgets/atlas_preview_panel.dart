import 'package:atlas_creator/controllers/atlas_selection_controller.dart';
import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:flutter/material.dart';
import 'package:megasprite/megasprite.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class AtlasPreviewPanel extends StatefulWidget {
  const AtlasPreviewPanel({
    required this.result,
    required this.selectionController,
    required this.placeholder,
    required this.empty,
    required this.animationActive,
    required this.onAnimations,
    required this.onInspect,
    super.key,
  });

  final AtlasResult? result;
  final Widget placeholder;
  final bool empty;
  final bool animationActive;
  final VoidCallback? onAnimations;
  final VoidCallback? onInspect;
  final AtlasSelectionController selectionController;

  @override
  State<AtlasPreviewPanel> createState() => _AtlasPreviewPanelState();
}

class _AtlasPreviewPanelState extends State<AtlasPreviewPanel> {
  int _currentPage = 0;
  final _transform = TransformationController();

  @override
  void initState() {
    super.initState();
    widget.selectionController.addListener(_onSelectionChanged);
    _followSelection();
  }

  @override
  void didUpdateWidget(AtlasPreviewPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.result != oldWidget.result) {
      _currentPage = 0;
      _followSelection();
    }
    if (widget.selectionController != oldWidget.selectionController) {
      oldWidget.selectionController.removeListener(_onSelectionChanged);
      widget.selectionController.addListener(_onSelectionChanged);
    }
  }

  @override
  void dispose() {
    widget.selectionController.removeListener(_onSelectionChanged);
    _transform.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    setState(_followSelection);
  }

  void _followSelection() {
    final pages = widget.result?.pages;
    final selected = widget.selectionController.selectedSpriteId;
    if (pages == null || selected == null) return;
    final page = pages.indexWhere(
      (page) => _getSelectedRect(page, selected) != null,
    );
    if (page != -1 && page != _currentPage) {
      _currentPage = page;
      _transform.value = Matrix4.identity();
    }
  }

  Rect _bounds(PackedSprite sprite) => Rect.fromLTWH(
    sprite.x.toDouble(),
    sprite.y.toDouble(),
    sprite.packedWidth.toDouble(),
    sprite.packedHeight.toDouble(),
  );

  Rect? _getSelectedRect(AtlasPage page, String? selectedId) {
    if (selectedId == null) return null;
    for (final sprite in page.packedSprites) {
      if (sprite.identifier == selectedId) return _bounds(sprite);
    }
    for (final alias in page.aliases) {
      if (alias.identifier == selectedId) return _bounds(alias.packedSprite);
    }
    return null;
  }

  void _handleTap(TapUpDetails details, Size viewSize, AtlasPage page) {
    final point = Offset(
      details.localPosition.dx * page.width / viewSize.width,
      details.localPosition.dy * page.height / viewSize.height,
    );
    final hit = page.packedSprites
        .where((sprite) => _bounds(sprite).contains(point))
        .firstOrNull;
    final controller = widget.selectionController;
    controller.select(
      hit?.identifier == controller.selectedSpriteId ? null : hit?.identifier,
    );
  }

  void _changePage(int delta) {
    widget.selectionController.clear();
    _transform.value = Matrix4.identity();
    setState(() => _currentPage += delta);
  }

  void _zoom(double factor, Size size) {
    final current = _transform.value;
    final old = current.getMaxScaleOnAxis();
    final next = (old * factor).clamp(.1, 24.0);
    final center = size.center(Offset.zero);
    final anchor = _transform.toScene(center);
    _transform.value = Matrix4.identity()
      ..translateByDouble(
        center.dx - anchor.dx * next,
        center.dy - anchor.dy * next,
        0,
        1,
      )
      ..scaleByDouble(next, next, 1, 1);
  }

  Widget _atlas(AtlasPage page) {
    final selected = widget.selectionController.selectedSpriteId;
    final rect = _getSelectedRect(page, selected);
    return Padding(
      padding: const EdgeInsets.all(12),
      child: InteractiveViewer(
        transformationController: _transform,
        boundaryMargin: const EdgeInsets.all(double.infinity),
        maxScale: 24,
        minScale: .1,
        child: Center(
          child: AspectRatio(
            aspectRatio: page.image.width / page.image.height,
            child: LayoutBuilder(
              builder: (context, box) => GestureDetector(
                onTapUp: (tap) => _handleTap(tap, box.biggest, page),
                child: Checkerboard(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      RawImage(
                        image: page.image,
                        fit: BoxFit.contain,
                        filterQuality: FilterQuality.none,
                      ),
                      if (rect != null && selected != null)
                        _DraggableSelection(
                          spriteId: selected,
                          rect: rect,
                          imageWidth: page.width,
                          imageHeight: page.height,
                          viewSize: box.biggest,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(
    BuildContext context,
    String label,
    IconData icon, {
    required bool active,
    required bool compact,
  }) {
    final colors = ShadTheme.of(context).colorScheme;
    return Semantics(
      selected: active,
      child: ShadButton.ghost(
        size: ShadButtonSize.sm,
        height: 32,
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
        leading: compact ? null : Icon(icon, size: 15),
        backgroundColor: active ? colors.primary.withValues(alpha: .09) : null,
        foregroundColor: active ? colors.primary : colors.mutedForeground,
        onPressed: active ? null : widget.onAnimations,
        child: Text(label),
      ),
    );
  }

  Widget _pagination(AtlasResult atlas, bool compact) {
    final multiple = atlas.pageCount > 1;
    final theme = ShadTheme.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (multiple)
          EditorIconButton(
            tooltip: 'Previous page',
            icon: LucideIcons.chevronLeft,
            onPressed: _currentPage > 0 ? () => _changePage(-1) : null,
          ),
        Text(
          '${compact ? "" : "Page "}${_currentPage + 1} / ${atlas.pageCount}',
          style: theme.textTheme.muted.copyWith(
            fontSize: 12,
            color: theme.colorScheme.mutedForeground,
          ),
        ),
        if (multiple)
          EditorIconButton(
            tooltip: 'Next page',
            icon: LucideIcons.chevronRight,
            onPressed: _currentPage + 1 < atlas.pageCount
                ? () => _changePage(1)
                : null,
          ),
      ],
    );
  }

  Widget _navigation(BuildContext context, bool compact) {
    final theme = ShadTheme.of(context);
    final atlas = widget.result;
    return Container(
      height: 50,
      padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.background,
        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Row(
        spacing: 4,
        children: [
          if (atlas == null)
            Expanded(child: Text('Source images', style: theme.textTheme.small))
          else ...[
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 4,
                    children: [
                      _tab(
                        context,
                        'Atlas',
                        LucideIcons.layoutGrid,
                        active: !widget.animationActive,
                        compact: compact,
                      ),
                      _tab(
                        context,
                        'Animations',
                        LucideIcons.clapperboard,
                        active: widget.animationActive,
                        compact: compact,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!compact || atlas.pageCount > 1) _pagination(atlas, compact),
          ],
          if (widget.onInspect != null)
            EditorIconButton(
              tooltip: 'Sprite details',
              icon: LucideIcons.panelRight,
              onPressed: widget.onInspect,
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final atlas = widget.result;
    final theme = ShadTheme.of(context);
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerLowest,
      child: Column(
        children: [
          if (!widget.empty)
            LayoutBuilder(
              builder: (context, box) =>
                  _navigation(context, box.maxWidth < 510),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final hidePreview = box.maxHeight < 30;
                if (hidePreview) return const SizedBox.shrink();
                final size = Size(
                  (box.maxWidth - 24).clamp(0, box.maxWidth),
                  (box.maxHeight - 24).clamp(0, box.maxHeight),
                );
                return CustomPaint(
                  painter: _CanvasGrid(theme.colorScheme.border),
                  child: atlas == null
                      ? SizedBox.expand(child: widget.placeholder)
                      : Stack(
                          fit: StackFit.expand,
                          children: [
                            _atlas(atlas.pages[_currentPage]),
                            if (box.maxHeight > 135)
                              Positioned(
                                bottom: 14,
                                right: 16,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: theme.colorScheme.card,
                                    border: Border.all(
                                      color: theme.colorScheme.border,
                                    ),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      EditorIconButton(
                                        tooltip: 'Zoom out',
                                        icon: LucideIcons.minus,
                                        onPressed: () => _zoom(.8, size),
                                      ),
                                      ValueListenableBuilder<Matrix4>(
                                        valueListenable: _transform,
                                        builder: (context, matrix, _) => SizedBox(
                                          width: 55,
                                          child: Text(
                                            '${(matrix.getMaxScaleOnAxis() * 100).round()}%',
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.small
                                                .copyWith(fontSize: 12),
                                          ),
                                        ),
                                      ),
                                      EditorIconButton(
                                        tooltip: 'Zoom in',
                                        icon: LucideIcons.plus,
                                        onPressed: () => _zoom(1.25, size),
                                      ),
                                      const SizedBox(
                                        height: 15,
                                        child: VerticalDivider(width: 1),
                                      ),
                                      EditorIconButton(
                                        tooltip: 'Fit page',
                                        icon: LucideIcons.scan,
                                        onPressed: () => _transform.value =
                                            Matrix4.identity(),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CanvasGrid extends CustomPainter {
  const _CanvasGrid(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()..color = color.withValues(alpha: .74);
    for (var y = 12.0; y < size.height; y += 24) {
      for (var x = 12.0; x < size.width; x += 24) {
        canvas.drawCircle(Offset(x, y), .9, pen);
      }
    }
  }

  @override
  bool shouldRepaint(_CanvasGrid oldDelegate) => color != oldDelegate.color;
}

class _DraggableSelection extends StatelessWidget {
  const _DraggableSelection({
    required this.spriteId,
    required this.rect,
    required this.imageWidth,
    required this.imageHeight,
    required this.viewSize,
    required this.color,
  });

  final String spriteId;
  final Rect rect;
  final int imageWidth;
  final int imageHeight;
  final Size viewSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scaleX = viewSize.width / imageWidth;
    final scaleY = viewSize.height / imageHeight;

    final scaledRect = Rect.fromLTWH(
      rect.left * scaleX,
      rect.top * scaleY,
      rect.width * scaleX,
      rect.height * scaleY,
    );

    final spriteName = spriteId.split('/').last;

    return Positioned(
      left: scaledRect.left,
      top: scaledRect.top,
      width: scaledRect.width,
      height: scaledRect.height,
      child: Draggable<String>(
        data: spriteId,
        feedback: Material(
          elevation: 4,
          borderRadius: BorderRadius.circular(4),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.image_outlined, size: 16, color: Colors.black),
                const SizedBox(width: 8),
                Text(
                  spriteName,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: Colors.black),
                ),
              ],
            ),
          ),
        ),
        childWhenDragging: CustomPaint(
          painter: _SelectionPainter(color: color.withValues(alpha: 0.3)),
        ),
        child: CustomPaint(painter: _SelectionPainter(color: color)),
      ),
    );
  }
}

class _SelectionPainter extends CustomPainter {
  _SelectionPainter({required this.color});

  final Color color;

  static const double _strokeWidth = 2;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(0, 0, size.width, size.height);

    final fillPaint = Paint()
      ..color = color.withValues(alpha: 0.2)
      ..style = PaintingStyle.fill;

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth;

    canvas
      ..drawRect(rect, fillPaint)
      ..drawRect(rect, strokePaint);
  }

  @override
  bool shouldRepaint(_SelectionPainter oldDelegate) {
    return color != oldDelegate.color;
  }
}
