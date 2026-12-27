import 'package:atlas_creator/screens/atlas_creator_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('clampAnimationPanelHeight', () {
    test('dragging the handle up (negative delta) grows the panel', () {
      final height = clampAnimationPanelHeight(
        current: 300,
        deltaY: -40,
        minHeight: 150,
        maxHeight: 800,
      );

      expect(height, 340);
    });

    test('dragging the handle down (positive delta) shrinks the panel', () {
      final height = clampAnimationPanelHeight(
        current: 300,
        deltaY: 40,
        minHeight: 150,
        maxHeight: 800,
      );

      expect(height, 260);
    });

    test('never shrinks below minHeight', () {
      final height = clampAnimationPanelHeight(
        current: 160,
        deltaY: 100,
        minHeight: 150,
        maxHeight: 800,
      );

      expect(height, 150);
    });

    test('never grows past maxHeight', () {
      final height = clampAnimationPanelHeight(
        current: 780,
        deltaY: -100,
        minHeight: 150,
        maxHeight: 800,
      );

      expect(height, 800);
    });

    test(
        'falls back to minHeight without crashing when maxHeight is too '
        'small (e.g. a very short window)', () {
      final height = clampAnimationPanelHeight(
        current: 300,
        deltaY: 0,
        minHeight: 150,
        maxHeight: 100,
      );

      expect(height, 150);
    });
  });
}
