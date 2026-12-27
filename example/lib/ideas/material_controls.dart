import 'package:flutter/material.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/scene.dart';

/// Inspect one channel or edit a shared finish while leaving lighting intact.
class MaterialControls extends StatelessWidget {
  /// The scene owns the palette so navigation preserves live edits.
  const MaterialControls({
    required this.scene,
    required this.onChange,
    super.key,
  });

  /// The temple's material palette, selection and display mode.
  final Scene scene;

  /// Request a repaint even while the gallery is paused.
  final VoidCallback onChange;

  void _edit(StackMaterial finish) {
    scene.materials[scene.selectedMaterial] = finish;
    onChange();
  }

  @override
  Widget build(BuildContext context) {
    final id = scene.selectedMaterial;
    final finish = scene.materials[id]!;
    final accent = scene.idea.accent;
    final band = scene.materialBand;
    return Column(
      children: [
        Row(
          children: [
            _check('PBR', scene.pbr, (value) => scene.pbr = value),
            const Spacer(),
            Flexible(
              flex: 3,
              child: DropdownButtonHideUnderline(
                child: DropdownButton<MaterialView>(
                  isExpanded: true,
                  value: scene.materialView,
                  dropdownColor: const Color(0xff1b2a40),
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  items: [
                    for (final mode in MaterialView.values)
                      DropdownMenuItem(
                        value: mode,
                        child: Text(
                          mode.label,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                  ],
                  onChanged: !scene.pbr
                      ? null
                      : (mode) {
                          scene.materialView = mode!;
                          onChange();
                        },
                ),
              ),
            ),
          ],
        ),
        if (scene.pbr && !scene.inspectingMaterial)
          Row(
            children: [
              Expanded(
                child: _check(
                  'Trace reflections',
                  scene.traceReflections,
                  (value) => scene.traceReflections = value,
                ),
              ),
              TextButton(
                onPressed: () {
                  scene.polishFloor();
                  onChange();
                },
                style: TextButton.styleFrom(
                  foregroundColor: accent,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Polish floor'),
              ),
            ],
          ),
        Row(
          children: [
            for (final material in TempleMaterial.values)
              Expanded(
                child: _Swatch(
                  material: material,
                  selected: id == material,
                  onTap: () {
                    scene.selectedMaterial = material;
                    onChange();
                  },
                ),
              ),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                id.label,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            TextButton.icon(
              icon: const Icon(Icons.restore, size: 17),
              label: const Text('Reset finish', style: TextStyle(fontSize: 12)),
              onPressed: () => _edit(templeFinishes[id]!),
              style: TextButton.styleFrom(
                foregroundColor: accent,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
          ],
        ),
        _slider(
          'Roughness',
          finish.roughness,
          (v) => finish.copyWith(roughness: v),
        ),
        _slider(
          'Metallic',
          finish.metallic,
          (v) => finish.copyWith(metallic: v),
        ),
        _slider(
          'Emission',
          finish.emission,
          (v) => finish.copyWith(emission: v),
        ),
        Row(
          children: [
            Expanded(
              child: _check(
                'Apply ${id.label} to layers',
                band != null,
                (value) =>
                    scene.materialBand = value ? (first: 10, last: 13) : null,
              ),
            ),
            if (band != null)
              Text(
                band.first == band.last
                    ? '${band.first + 1}'
                    : '${band.first + 1}–${band.last + 1}',
                style: TextStyle(color: accent, fontSize: 13),
              ),
          ],
        ),
        if (band != null)
          SizedBox(
            height: 34,
            child: RangeSlider(
              min: 1,
              max: scene.idea.subject.layers.toDouble(),
              divisions: scene.idea.subject.layers - 1,
              values: RangeValues(band.first + 1.0, band.last + 1.0),
              onChanged: !scene.pbr
                  ? null
                  : (v) {
                      scene.materialBand =
                          (first: v.start.round() - 1, last: v.end.round() - 1);
                      onChange();
                    },
            ),
          ),
      ],
    );
  }

  Widget _check(String label, bool value, ValueChanged<bool> update) {
    void change() {
      update(!value);
      onChange();
    }

    return InkWell(
      onTap: change,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Checkbox(
            value: value,
            visualDensity: VisualDensity.compact,
            onChanged: (_) => change(),
          ),
          Flexible(
            child: Text(label, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }

  Widget _slider(
    String label,
    double value,
    StackMaterial Function(double) edit,
  ) {
    final number = '${(100 * value).round()}%';
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          SizedBox(
            width: 76,
            child: Text(label, style: const TextStyle(fontSize: 13)),
          ),
          Expanded(
            child: Slider(
              value: value,
              semanticFormatterCallback: (_) => '$label $number',
              onChanged: scene.pbr ? (v) => _edit(edit(v)) : null,
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              number,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: scene.pbr ? scene.idea.accent : Colors.white54,
                fontSize: 13,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.material,
    required this.selected,
    required this.onTap,
  });

  final TempleMaterial material;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colour = switch (material) {
      TempleMaterial.sandstone => const Color(0xffe3ad78),
      TempleMaterial.gold => const Color(0xffffb82e),
      TempleMaterial.jade => const Color(0xff149d92),
      TempleMaterial.foliage => const Color(0xff70cb72),
      TempleMaterial.crystal => const Color(0xff70ffda),
    };
    return Semantics(
      selected: selected,
      child: IconButton(
        tooltip: material.label,
        onPressed: onTap,
        padding: EdgeInsets.zero,
        icon: Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? Colors.white : Colors.transparent,
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                center: const Alignment(-.36, -.48),
                radius: .88,
                colors: [
                  Color.lerp(colour, Colors.white, .75)!,
                  colour,
                  Color.lerp(colour, Colors.black, .6)!,
                ],
                stops: const [0, .42, 1],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
