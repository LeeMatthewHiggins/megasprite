import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class EditorIconButton extends StatelessWidget {
  const EditorIconButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.selected = false,
    this.size = 32,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = ShadTheme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: ShadIconButton.ghost(
        enabled: onPressed != null,
        width: size,
        height: size,
        padding: EdgeInsets.zero,
        backgroundColor: selected
            ? colors.primary.withValues(alpha: .12)
            : null,
        foregroundColor: selected ? colors.primary : colors.mutedForeground,
        icon: Icon(icon, size: 17),
        onPressed: onPressed,
      ),
    );
  }
}

class Checkerboard extends StatelessWidget {
  const Checkerboard({required this.child, super.key});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerLow,
      child: CustomPaint(
        painter: _Checks(colors.surfaceContainerHigh),
        child: child,
      ),
    );
  }
}

class _Checks extends CustomPainter {
  const _Checks(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const side = 10.0;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = false;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    for (var row = 0; row * side < size.height; row++) {
      for (var x = row % 2 * side; x < size.width; x += side * 2) {
        canvas.drawRect(Rect.fromLTWH(x, row * side, side, side), paint);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Checks oldDelegate) => oldDelegate.color != color;
}
