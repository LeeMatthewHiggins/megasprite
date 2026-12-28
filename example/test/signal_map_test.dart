import 'package:flutter_test/flutter_test.dart';
import 'package:megasprite_example/signal/island.dart';

const _terrain = '''
coast: [[20, 20], [1400, 20], [1400, 860], [20, 860]]
capes: [[40, 200]]
landing: [200, 600]
relays: [[700, 250], [1100, 520]]
trails:
  - [[200, 600], [700, 250]]
  - [[700, 250], [1100, 520]]
''';

const _objects = '''
patrols: [[620, 320]]
barrels: [[760, 400]]
medkits: [[880, 550]]
props:
  - {model: palm, at: [150, 500]}
''';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the shipped trails join the landing, both relays and each other',
      () async {
    final island = await Island.load();
    expect(island.landing, const Offset(234, 610));
    expect(island.relays, const [Offset(708, 242), Offset(1180, 519)]);
    expect(island.inside(island.landing), isTrue);
    expect(island.inside(Offset.zero), isFalse);
    expect(island.capes, contains(const Offset(409, 735)));

    final [approach, south, north, link, ...] = island.trails;
    expect(approach.first, island.landing);
    expect(approach.last, island.relays.first);
    expect(approach, contains(south.first));
    expect(south.last, island.relays.last);
    expect(north.first, island.relays.first);
    expect(north.last, island.relays.last);
    expect(north, contains(link.first));
    expect(south, contains(link.last));

    expect(island.patrols, hasLength(8));
    expect(island.barrels, hasLength(5));
    expect(island.medkits, hasLength(3));
    final tree =
        island.props.firstWhere((p) => p.pos == const Offset(149, 542));
    expect(tree.kind, Model.palm);
    expect(tree.yaw, 1.1);
    expect(tree.scale, .9);
  });

  test('optional prop transforms default to an upright full-size model', () {
    final island = Island.parse(terrain: _terrain, objects: _objects);
    final tree = island.props.single;
    expect(tree.pos, const Offset(150, 500));
    expect(tree.yaw, 0);
    expect(tree.scale, 1);
  });

  test('map collections and individual trail points are read-only', () {
    final island = Island.parse(terrain: _terrain, objects: _objects);
    for (final list in [
      island.coast,
      island.capes,
      island.relays,
      island.trails,
      island.patrols,
      island.barrels,
      island.medkits,
      island.props,
    ]) {
      expect(list.clear, throwsUnsupportedError);
    }
    expect(() => island.trails.first[0] = Offset.zero, throwsUnsupportedError);
  });

  void invalid(
    String name, {
    String terrain = _terrain,
    String objects = _objects,
  }) {
    test('rejects $name with a map diagnostic', () {
      expect(
        () => Island.parse(terrain: terrain, objects: objects),
        throwsA(
          isA<FormatException>()
              .having((e) => e.message, 'message', isNotEmpty),
        ),
      );
    });
  }

  invalid(
    'one relay',
    terrain: _terrain.replaceFirst(', [1100, 520]', ''),
  );
  invalid(
    'an unknown model',
    objects: _objects.replaceFirst('palm', 'boulder'),
  );
  invalid(
    'a patrol outside the map',
    objects: _objects.replaceFirst('[620, 320]', '[1500, 320]'),
  );
  invalid(
    'zero prop scale',
    objects: _objects.replaceFirst('model: palm', 'model: palm, scale: 0'),
  );
  invalid(
    'a one-point trail',
    terrain: _terrain.replaceFirst('[[200, 600], [700, 250]]', '[[200, 600]]'),
  );
  invalid(
    'an offshore landing',
    terrain: _terrain.replaceFirst('landing: [200, 600]', 'landing: [2, 2]'),
  );
  test('a mistyped prop key identifies the file and the bad entry', () {
    expect(
      () => Island.parse(
        terrain: _terrain,
        objects: _objects.replaceFirst('model: palm', 'model: palm, sclae: 1'),
      ),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          allOf(
            contains('objects.yaml'),
            contains('props[0]'),
            contains('sclae'),
          ),
        ),
      ),
    );
  });
}
