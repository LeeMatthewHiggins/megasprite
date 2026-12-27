import 'package:flutter/material.dart';
import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/scene.dart';

const _palette = {
  'Amber': Color(0xffffc770),
  'Sky': Color(0xff29bcff),
  'Rose': Color(0xffff397c),
  'Mint': Color(0xff50ff9c),
  'Violet': Color(0xffac68ff),
  'White': Color(0xffffffff),
};
const _fixedCounts = [0, 16, 64, 256, 512, 1024];
const _movingCounts = [
  [64, 192, 256, 384, 416, 512, 1024],
  [2048, 4096, 6144, 8192, 9216, 10240, maxMovingLights],
];

/// A null mode selects the original static bake.
typedef LocalSettings = ({int count, LightMode? mode, bool stress});

/// Edit long-range lamps and compare local shadow map strategies.
class LightControls extends StatelessWidget {
  /// The parent serializes terrain edits and texture replacements.
  const LightControls({
    required this.scene,
    required this.local,
    required this.onChange,
    required this.onMap,
    super.key,
  });

  /// Current editable lighting parameters.
  final Scene scene;

  /// Current short-range lamp setup.
  final LocalSettings local;

  /// Number of stationary lights in the active texture.
  int get lanterns => local.mode == null ? local.count : 0;

  /// Notify the stage after selecting or editing a live lamp.
  final VoidCallback onChange;

  /// Disabled while the gallery is loading or applying a cut.
  final ValueChanged<LocalSettings>? onMap;

  LocalSettings _select(LightMode? mode) {
    if (mode == null) {
      final count = _fixedCounts.firstWhere(
        (n) => n >= local.count,
        orElse: () => _fixedCounts.last,
      );
      return (count: count, mode: null, stress: false);
    }
    final count = local.count == 0
        ? 256
        : local.count.clamp(_movingCounts.first.first, maxMovingLights);
    return (count: count, mode: mode, stress: local.stress);
  }

  void _changeCount(int delta) {
    scene.lampCount += delta;
    scene.activeLamp = scene.lampCount == 0 ? 0 : scene.lampCount - 1;
    onChange();
  }

  @override
  Widget build(BuildContext context) {
    final accent = scene.idea.accent;
    final active = scene.lamps[scene.activeLamp];
    final count = scene.lampCount;
    const label = TextStyle(fontSize: 13, color: Color(0xfff5f8ff));
    final moving = local.mode != null;
    Widget option(String name, LocalSettings next) {
      final selected = next == local;
      return Expanded(
        child: Semantics(
          selected: selected,
          child: TextButton(
            onPressed: onMap == null ? null : () => onMap!(next),
            style: TextButton.styleFrom(
              foregroundColor: selected ? accent : Colors.white70,
              backgroundColor: selected ? accent.withAlpha(32) : null,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, 33),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(name, style: const TextStyle(fontSize: 13)),
            ),
          ),
        ),
      );
    }

    const square = BoxConstraints.tightFor(width: 34, height: 36);
    final style = IconButton.styleFrom(
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      iconSize: 20,
      padding: EdgeInsets.zero,
    );
    return Column(
      children: [
        Row(
          children: [
            const SizedBox(width: 50, child: Text('Live', style: label)),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Remove last light',
                      style: style,
                      constraints: square,
                      onPressed: count > 0 ? () => _changeCount(-1) : null,
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    if (count == 0) const Text('Off', style: label),
                    for (var i = 0; i < count; i++)
                      IconButton(
                        tooltip: 'Select light ${i + 1}',
                        isSelected: scene.activeLamp == i,
                        constraints: square,
                        style: style,
                        onPressed: () {
                          scene.activeLamp = i;
                          onChange();
                        },
                        icon: Container(
                          width: 29,
                          height: 29,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: scene.activeLamp == i
                                  ? Colors.white
                                  : Colors.transparent,
                              width: 1.5,
                            ),
                          ),
                          child: CircleAvatar(
                            backgroundColor: scene.lamps[i].colour,
                            child: Text(
                              '${i + 1}',
                              style: const TextStyle(
                                color: Color(0xff060d1d),
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                    IconButton(
                      tooltip: 'Add light',
                      constraints: square,
                      style: style,
                      onPressed: count < scene.lamps.length
                          ? () => _changeCount(1)
                          : null,
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                  ],
                ),
              ),
            ),
            if (count > 0) LampColourButton(lamp: active, onChange: onChange),
          ],
        ),
        Row(
          children: [
            const SizedBox(width: 50, child: Text('Local', style: label)),
            for (final (mode, name) in const [
              (null, 'Baked'),
              (LightMode.full, 'Full'),
              (LightMode.uncached, 'Trace'),
              (LightMode.tiled, 'Cached'),
            ])
              option(name, _select(mode)),
          ],
        ),
        for (final counts in moving ? _movingCounts : const [_fixedCounts])
          Row(
            children: [
              for (final n in counts)
                option(
                  n == 0 ? 'Off' : '$n',
                  (count: n, mode: local.mode, stress: local.stress),
                ),
            ],
          ),
        if (moving)
          Row(
            children: [
              const SizedBox(width: 50, child: Text('Move', style: label)),
              for (final all in [false, true])
                option(
                  all ? 'All every tick' : 'Staggered',
                  (count: local.count, mode: local.mode, stress: all),
                ),
            ],
          ),
      ],
    );
  }
}

/// Pick a tint shared by the shader and its visible light source.
class LampColourButton extends StatelessWidget {
  /// Change the colour without invalidating the model's baked maps.
  const LampColourButton({
    required this.lamp,
    required this.onChange,
    super.key,
  });

  /// The selected live lamp or lighthouse beacon.
  final Lamp lamp;

  /// Repaint after a colour change.
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => MenuAnchor(
        menuChildren: [
          for (final entry in _palette.entries)
            MenuItemButton(
              leadingIcon: Icon(Icons.circle, color: entry.value, size: 16),
              onPressed: () {
                lamp.colour = entry.value;
                onChange();
              },
              child: Text(entry.key),
            ),
        ],
        builder: (_, menu, __) => TextButton.icon(
          onPressed: menu.isOpen ? menu.close : menu.open,
          style: TextButton.styleFrom(
            foregroundColor: lamp.colour,
            padding: const EdgeInsets.symmetric(horizontal: 5),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: const Icon(Icons.palette_outlined, size: 16),
          label: const Text('Colour', style: TextStyle(fontSize: 12)),
        ),
      );
}
