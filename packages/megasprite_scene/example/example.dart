import 'package:megasprite_scene/megasprite_scene.dart';
import 'package:scene3d/canvas.dart';

void main() {
  final view = StackProjection(yaw: 0, pitch: .5, lift: 1);
  final crate = SceneStack(tile: 16, columns: 4, layers: 8);
  final foot = view.project(64, 32);
  final ground = view.ground(foot.x, foot.y);
  print('Ground point: ${ground.x}, ${ground.y}');
  print('Top slice: ${crate.source(crate.layers - 1)}');

  // The barrel and the first crate overlap. The far crate can move
  // earlier in the draw list without changing the visible image.
  final draws = [
    (page: 'crate', bounds: const Rect2D.fromLTWH(0, 0, 16, 16)),
    (page: 'barrel', bounds: const Rect2D.fromLTWH(8, 8, 16, 16)),
    (page: 'crate', bounds: const Rect2D.fromLTWH(64, 8, 16, 16)),
  ];
  final batcher = SceneBatcher<({String page, Rect2D bounds})>();
  final runs = batcher.reorderPages(
    draws,
    keyOf: (draw) => draw.page,
    boundsOf: (draw) => draw.bounds,
  );
  print('$runs runs: ${draws.map((draw) => draw.page).join(', ')}');
}
