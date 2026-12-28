import 'package:atlas_creator/widgets/editor_controls.dart';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class EditorBar extends StatelessWidget {
  const EditorBar({
    required this.onLibrary,
    required this.onImport,
    required this.onSettings,
    required this.onBuild,
    required this.onExport,
    required this.hasSprites,
    required this.hasResult,
    super.key,
  });

  final VoidCallback? onLibrary;
  final VoidCallback onImport;
  final VoidCallback onSettings;
  final VoidCallback? onBuild;
  final VoidCallback? onExport;
  final bool hasSprites;
  final bool hasResult;

  Widget _action(
    String label,
    IconData icon,
    VoidCallback? action, {
    required bool primary,
  }) {
    return ShadButton.raw(
      variant: primary ? ShadButtonVariant.primary : ShadButtonVariant.outline,
      enabled: action != null,
      onPressed: action,
      leading: Icon(icon, size: 16),
      child: Text(label),
    );
  }

  Widget _tool(
    String label,
    IconData icon,
    VoidCallback action, {
    required bool compact,
  }) {
    if (compact) {
      return EditorIconButton(tooltip: label, onPressed: action, icon: icon);
    }
    return ShadButton.ghost(
      leading: Icon(icon, size: 16),
      onPressed: action,
      child: Text(label),
    );
  }

  List<Widget> _actions(double width) {
    final compact = width < 670;
    final pending = hasSprites && !hasResult;
    return [
      if (hasSprites)
        _tool(
          'Import sprites',
          LucideIcons.imagePlus,
          onImport,
          compact: width < 980,
        ),
      _tool(
        'Settings',
        LucideIcons.settings2,
        onSettings,
        compact: width < 825,
      ),
      if (!compact || pending)
        _action(
          compact ? 'Build' : 'Build atlas',
          LucideIcons.boxes,
          onBuild,
          primary: pending,
        ),
      if (!compact || hasResult)
        _action('Export', LucideIcons.download, onExport, primary: hasResult),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return LayoutBuilder(
      builder: (context, limits) {
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final width = limits.maxWidth / (scale < 1 ? 1 : scale);
        final compact = width < 670;
        final mini = width < 350;
        return SizedBox(
          height: compact ? 56 : 66,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 20),
            child: Row(
              spacing: compact ? 4 : 10,
              children: [
                if (onLibrary != null)
                  EditorIconButton(
                    tooltip: 'Sprites',
                    icon: LucideIcons.panelLeft,
                    onPressed: onLibrary,
                  )
                else
                  const _BrandMark(),
                if (width >= 1160) ...[
                  Text(
                    'MegaSprite',
                    style: theme.textTheme.large.copyWith(
                      letterSpacing: -.55,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 5),
                    child: SizedBox(
                      height: 20,
                      child: VerticalDivider(width: 1),
                    ),
                  ),
                ],
                Expanded(
                  child: Text(
                    mini && hasSprites ? 'Atlas' : 'Atlas Creator',
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.small.copyWith(
                      fontSize: compact ? 14 : 16,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -.35,
                    ),
                  ),
                ),
                ..._actions(width),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BrandMark extends StatelessWidget {
  const _BrandMark();
  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size.square(31), painter: _Logo());
}

class _Logo extends CustomPainter {
  const _Logo();
  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint();
    canvas.scale(size.width / 40);
    for (final (y, color) in const [
      (25.0, 0xff699fff),
      (17.0, 0xff38bfae),
      (9.0, 0xff6cf1d4),
    ]) {
      final path = Path()
        ..moveTo(2, y)
        ..relativeLineTo(18, 9)
        ..relativeLineTo(18, -9)
        ..relativeLineTo(0, 5)
        ..relativeLineTo(-18, 9)
        ..relativeLineTo(-18, -9)
        ..close();
      canvas.drawPath(path, pen..color = Color(color));
    }
    canvas.drawPath(
      Path()
        ..moveTo(2, 10)
        ..lineTo(20, 1)
        ..lineTo(38, 10)
        ..lineTo(20, 19)
        ..close(),
      pen..color = const Color(0xffb7ffea),
    );
  }

  @override
  bool shouldRepaint(_Logo oldDelegate) => false;
}

class EditorStatus extends StatelessWidget {
  const EditorStatus({
    required this.message,
    required this.settings,
    required this.ready,
    super.key,
  });
  final String message;
  final String settings;
  final bool ready;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final style = theme.textTheme.muted.copyWith(
      fontSize: 12,
      color: theme.colorScheme.mutedForeground,
    );
    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: LayoutBuilder(
        builder: (context, limits) => Row(
          spacing: 9,
          children: [
            Icon(
              ready ? LucideIcons.circleCheck : LucideIcons.info,
              size: 14,
              color: ready
                  ? theme.colorScheme.primary
                  : theme.colorScheme.mutedForeground,
            ),
            Expanded(
              child: Text(
                message,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            if (limits.maxWidth >= 700)
              Expanded(
                child: Text(
                  settings,
                  textAlign: TextAlign.end,
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
