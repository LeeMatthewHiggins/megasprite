import 'dart:ui';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;
import 'package:yaml/yaml.dart';

part 'map_reader.dart';

/// Stack models shared by the scenery and destructible objects.
enum Model {
  /// A tree with a narrow trunk.
  palm(10, 51),

  /// Granite outcrop.
  rock(32, 16),

  /// Low fortification.
  sandbag(31, 12),

  /// Fuel drum.
  barrel(13, 18),

  /// Communications mast.
  relay(30, 65),

  /// Supply shed.
  hut(53, 42),

  /// Cargo crates.
  crates(24, 20),

  /// First aid in a white field case.
  medkit.detail(8),

  /// A thrown grenade.
  grenade.detail(10),

  /// Scorched remains of a radio mast.
  wreck.detail(13),

  /// A ruptured fuel drum.
  scrap.detail(10),

  /// A landing light on a striped pedestal.
  beacon.detail(7),

  /// Low hillside foliage.
  fern.detail(9),

  /// A tuft of tropical flowers.
  flowers.detail(9),

  /// Beach pebbles and a shell.
  shingle.detail(4),

  /// A cluster of rocks breaking the surface of the lagoon.
  reef.detail(4),

  /// Temporary landing platform with a painted H.
  pad.detail(3);

  const Model(this.radius, this.layers);
  const Model.detail(this.layers) : radius = 0;

  /// Number of horizontal slices in the sprite stack.
  final int layers;

  /// Solid core in map coordinates.
  final double radius;
}

/// A fixed object. Its projected canopy can overhang the collision footprint.
class Prop {
  /// Place the model at its ground contact point.
  Prop(this.kind, double x, double y, [this.yaw = 0, this.scale = 1])
      : pos = Offset(x, y);

  /// Stack to draw.
  final Model kind;

  /// Foot of the stack.
  final Offset pos;

  /// Rotation about the vertical axis, in radians.
  final double yaw;

  /// Uniform size multiplier.
  final double scale;

  /// Collision radius.
  double get radius => kind.radius * scale;
}

/// Immutable layout shared by rendering, navigation and mission restarts.
///
/// The texture dimensions and the navigation grid use the same world bounds.
/// A map contains placements only. Mutable state belongs to the mission.
final class Island {
  Island._(_MapReader terrain, _MapReader objects)
      : landing = terrain.point('landing'),
        relays = terrain.points('relays'),
        coast = terrain.points('coast', minimum: 3),
        capes = terrain.points('capes'),
        trails = terrain.trails(),
        patrols = objects.points('patrols'),
        barrels = objects.points('barrels'),
        medkits = objects.points('medkits'),
        props = objects.props() {
    if (relays.length != 2 || relays.first == relays.last) {
      terrain.fail('relays', 'Expected two distinct relay positions');
    }
    if (!inside(landing)) terrain.fail('landing', 'The pad must be on land');
    if (!relays.every(inside)) terrain.fail('relays', 'Relays must be on land');
  }

  /// Decode both YAML documents, reporting invalid placements by field name.
  factory Island.parse({required String terrain, required String objects}) =>
      Island._(
        _MapReader('terrain.yaml', terrain, const {
          'landing',
          'relays',
          'coast',
          'capes',
          'trails',
        }),
        _MapReader('objects.yaml', objects, const {
          'patrols',
          'barrels',
          'medkits',
          'props',
        }),
      );

  /// Read the bundled example map once when entering Signal Isle.
  static Future<Island> load({AssetBundle? bundle}) async {
    final assets = bundle ?? rootBundle;
    final files = await Future.wait([
      assets.loadString('assets/signal/terrain.yaml', cache: false),
      assets.loadString('assets/signal/objects.yaml', cache: false),
    ]);
    return Island.parse(terrain: files[0], objects: files[1]);
  }

  /// East-west extent including the reef.
  static const width = 1440.0;

  /// North-south extent including the reef.
  static const height = 900.0;

  /// Insertion and extraction point.
  final Offset landing;

  /// Relay A and relay B, in objective order.
  final List<Offset> relays;

  /// Clockwise shoreline, also used for water collision.
  final List<Offset> coast;

  /// Headlands where the shoreline rises into cliffs.
  final List<Offset> capes;

  /// Connected paths between the beachhead and radio compounds.
  final List<List<Offset>> trails;

  /// Initial guard posts in spawn order.
  final List<Offset> patrols;

  /// Fuel stores near cover.
  final List<Offset> barrels;

  /// Field dressings.
  final List<Offset> medkits;

  /// Fixed scenery with collision footprints.
  final List<Prop> props;

  /// Odd-even polygon test for the navigable island.
  bool inside(Offset p) {
    var result = false;
    var a = coast.last;
    for (final b in coast) {
      if ((a.dy > p.dy) != (b.dy > p.dy) &&
          p.dx < a.dx + (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy)) {
        result = !result;
      }
      a = b;
    }
    return result;
  }
}
