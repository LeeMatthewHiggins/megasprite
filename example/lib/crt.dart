import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Mode numbers follow WAMF/dartdoom's doom_flutter_ui/shaders/crt.frag.
enum CrtMode {
  /// Curved display with a phosphor mask.
  full(1, 'Full CRT'),

  /// Same reconstruction with straight edges.
  flat(2, 'Flat CRT'),

  /// Curved glass, reflections and colour separation.
  glass(3, 'Cheap TV');

  const CrtMode(this.uniform, this.label);

  /// Value sent to uMode.
  final double uniform;

  /// Display name from DartDoom.
  final String label;
}

/// A switchable pass over the complete scene. The owning page disposes it.
class CrtFilter extends ChangeNotifier {
  ui.FragmentShader? _shader;
  CrtMode _mode = CrtMode.full;
  int _revision = 0;

  /// True once the effect is ready to paint.
  bool get enabled => _shader != null;

  /// Retained when the switch is turned off.
  CrtMode get mode => _mode;

  /// Load on demand. A late completion must not re-enable a disabled filter.
  Future<void> enable(CrtMode mode) async {
    final revision = ++_revision;
    if (_shader == null) {
      final program = await ui.FragmentProgram.fromAsset('shaders/crt.frag');
      if (revision != _revision) return;
      _shader = program.fragmentShader();
    }
    _mode = mode;
    notifyListeners();
  }

  /// Release the shader, including its last sampled frame.
  void disable() {
    _revision++;
    _shader?.dispose();
    _shader = null;
    notifyListeners();
  }

  /// The shader samples warped UVs. Use those same UVs for object picking.
  /// For glass, use the central green channel before colour separation.
  Offset mapPoint(Offset point, Size size) {
    if (!enabled || mode == CrtMode.flat || size.isEmpty) return point;
    final x = 2 * point.dx / size.width - 1;
    final y = 2 * point.dy / size.height - 1;
    return Offset(
      point.dx + size.width * x * y * y / 64,
      point.dy + size.height * y * x * x / 48,
    );
  }

  /// Only wrap the scene painter. Controls and annotations stay sharp.
  CustomPainter wrap(CustomPainter child, {Color? background}) =>
      _CrtPainter(this, child, background);

  @override
  void dispose() {
    _revision++;
    _shader?.dispose();
    _shader = null;
    super.dispose();
  }
}

class _CrtPainter extends CustomPainter {
  _CrtPainter(this.filter, this.child, this.background)
      : super(repaint: Listenable.merge([filter, child]));

  final CrtFilter filter;
  final CustomPainter child;
  final Color? background;
  final _paint = Paint()..isAntiAlias = false;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final shader = filter._shader;
    if (shader == null) {
      child.paint(canvas, size);
      return;
    }

    // Match kDoomRes. Keep scene coordinates and aspect ratio unchanged
    // through the pair of transforms, even in a portrait viewport.
    const width = 320;
    const height = 200;
    final recorder = ui.PictureRecorder();
    final source = Canvas(recorder)
      ..scale(width / size.width, height / size.height);
    if (background != null) source.drawColor(background!, BlendMode.src);
    try {
      child.paint(source, size);
    } on Object {
      recorder.endRecording().dispose();
      rethrow;
    }
    final picture = recorder.endRecording();
    try {
      final image = picture.toImageSync(width, height);
      try {
        shader
          ..setFloat(0, size.width)
          ..setFloat(1, size.height)
          ..setFloat(2, filter.mode.uniform)
          ..setImageSampler(0, image);
        canvas.drawRect(Offset.zero & size, _paint..shader = shader);
      } finally {
        _paint.shader = null;
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  }

  @override
  bool shouldRepaint(_CrtPainter oldDelegate) =>
      oldDelegate.filter != filter ||
      oldDelegate.child != child ||
      oldDelegate.background != background;
}

/// A one-tap switch and a separate DartDoom preset picker.
class CrtControls extends StatelessWidget {
  /// Use [compact] inside the gallery's on-stage toolbar.
  const CrtControls({required this.filter, this.compact = false, super.key});

  /// The filter attached to the scene painter.
  final CrtFilter filter;

  /// Show the shorter label in a small toolbar.
  final bool compact;

  Future<void> _enable(BuildContext context, CrtMode mode) async {
    try {
      await filter.enable(mode);
    } on Object catch (error) {
      debugPrint('Failed to load the CRT shader: $error');
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load the CRT shader.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: filter,
        builder: (context, _) {
          final on = filter.enabled;
          final selected = Theme.of(context).colorScheme.primary;
          void toggle() {
            if (on) {
              filter.disable();
            } else {
              unawaited(_enable(context, filter.mode));
            }
          }

          return Row(
            mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max,
            children: [
              if (compact)
                Semantics(
                  toggled: on,
                  child: TextButton.icon(
                    onPressed: toggle,
                    style: TextButton.styleFrom(
                      foregroundColor:
                          on ? const Color(0xff07101f) : Colors.white,
                      backgroundColor: on ? selected : null,
                      minimumSize: const Size(60, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(on ? Icons.tv : Icons.tv_off, size: 16),
                    label: const Text('CRT'),
                  ),
                )
              else ...[
                const Expanded(child: Text('CRT after composition')),
                Switch(value: on, onChanged: (_) => toggle()),
              ],
              MenuAnchor(
                style: const MenuStyle(
                  backgroundColor: WidgetStatePropertyAll(Color(0xff172235)),
                ),
                menuChildren: [
                  for (final mode in CrtMode.values)
                    MenuItemButton(
                      onPressed: () => _enable(context, mode),
                      leadingIcon: on && filter.mode == mode
                          ? Icon(Icons.check, size: 18, color: selected)
                          : const SizedBox.square(dimension: 18),
                      child: Text(mode.label),
                    ),
                ],
                builder: (context, controller, _) => IconButton(
                  tooltip: 'CRT mode',
                  onPressed:
                      controller.isOpen ? controller.close : controller.open,
                  padding: EdgeInsets.zero,
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 36),
                  style: IconButton.styleFrom(
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: Icon(
                    Icons.arrow_drop_down,
                    color: on ? selected : Colors.white,
                  ),
                ),
              ),
            ],
          );
        },
      );
}
