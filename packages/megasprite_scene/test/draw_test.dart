import 'package:megasprite_scene/megasprite_scene.dart';
import 'package:scene3d/canvas.dart';
import 'package:scene3d/gpu.dart' show Texture;
import 'package:test/test.dart';

final class _Page extends Texture {
  @override
  int get width => 64;

  @override
  int get height => 32;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

StackPanel _panel({
  Rect2D source = const Rect2D.fromLTWH(48, 16, 16, 16),
  Point3 origin = (x: 0, y: 0, z: 16),
  Point3 across = (x: 16, y: 0, z: 0),
  Point3 down = (x: 0, y: 0, z: -16),
}) => StackPanel(source: source, origin: origin, across: across, down: down);

void main() {
  final page = _Page();
  final view = StackProjection(yaw: 0, pitch: .5, lift: 1);
  final stack = SceneStack(tile: 16, columns: 4, layers: 7);

  test('page and filter keys predict the runs recorded by Scene', () {
    final other = _Page();
    final batcher = SceneBatcher<int>();
    final list = DrawList2D();
    const tile = Rect2D.fromLTWH(0, 0, 16, 16);
    final states = [
      (page, CanvasFilter.linear),
      (other, CanvasFilter.linear),
      (page, CanvasFilter.nearest),
    ];
    (Texture, CanvasFilter) key(int i) => states[i % states.length];
    for (final overlap in [false, true]) {
      Rect2D bounds(int i) =>
          Rect2D.fromLTWH(overlap && i == 3 ? 32 : i * 32.0, 0, 16, 16);
      final order = [0, 1, 2, 3, 4, 5];
      final runs = overlap
          ? batcher.reorderPages(order, keyOf: key, boundsOf: bounds)
          : batcher.groupIndependent(order, keyOf: key);
      list.reset();
      for (final i in order) {
        final (texture, filter) = key(i);
        list.drawTextureRect(texture, tile, bounds(i), filter: filter);
      }
      expect(list.length, 6);
      expect(list.runCount, overlap ? 4 : 3);
      expect(runs, list.runCount);
      if (overlap) expect(order.indexOf(1), lessThan(order.indexOf(3)));
    }
  });

  test('stacks and panels instance together until the filter changes', () {
    final list = DrawList2D()..save();
    final panel = _panel();
    stack.draw(list, page, view);
    expect(panel.draw(list, page, view, filter: CanvasFilter.linear), isTrue);
    expect(list.length, 8);
    expect(list.runCount, 1);

    panel.draw(list, page, view, filter: CanvasFilter.nearest);
    expect(list.runCount, 2);
    stack.draw(list, page, view, filter: CanvasFilter.nearest);
    expect(list.runCount, 2);
    panel.draw(list, page, view);
    expect(list.runCount, 3);
    expect(list.length, 17);
    expect(list.saveCount, 2);
  });

  test('edge-on and rear panels submit nothing', () {
    final list = DrawList2D();
    for (final z in [0.0, 16.0]) {
      final panel = _panel(down: (x: 0, y: 0, z: z));
      expect(panel.draw(list, page, view), isFalse);
    }
    expect(list.length, 0);
    expect(list.saveCount, 1);
  });

  test('invalid geometry or atlas regions leave prior draws intact', () {
    final list = DrawList2D();
    stack.draw(list, page, view);
    for (final panel in [
      _panel(origin: (x: double.nan, y: 0, z: 0)),
      _panel(across: (x: double.infinity, y: 0, z: 0)),
      _panel(down: (x: 0, y: 0, z: double.nan)),
      for (final rect in const [
        Rect2D.zero,
        Rect2D.fromLTRB(2, 0, 1, 1),
        Rect2D.fromLTRB(-1, 0, 1, 1),
        Rect2D.fromLTRB(0, -1, 1, 1),
        Rect2D.fromLTRB(0, 0, 65, 1),
        Rect2D.fromLTRB(0, 0, 1, 33),
        Rect2D.fromLTRB(0, 0, double.nan, 1),
      ])
        _panel(source: rect),
    ]) {
      expect(() => panel.draw(list, page, view), throwsArgumentError);
    }
    final oversized = SceneStack(tile: 16, columns: 4, layers: 9);
    expect(() => oversized.draw(list, page, view), throwsArgumentError);
    expect(list.length, 7);
    expect(list.runCount, 1);
    expect(list.saveCount, 1);
  });
}
