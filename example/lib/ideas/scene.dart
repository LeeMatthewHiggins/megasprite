import 'dart:math' as math;
import 'dart:ui';

import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/textures.dart';

/// Shader indices match the modes in shaders/ideas.frag.
enum Idea {
  /// Moonlight, warm windows and a sweeping cone.
  watch(
    'Night watch',
    Subject.beacon,
    Color(0xff63e4d5),
    'Sweep a beam across the island and watch the trees catch the light.',
    'The lamp has a position in the model. Each slice tests its angle to the '
        'beam and uses the field gradient for rim lighting. The sky, '
        'water, haze '
        'and lantern halo are drawn separately. This is a lighting '
        'approximation '
        'without cast shadows.',
    'Beam width',
    'Nightfall',
    .47,
    .82,
    -.48,
    .48,
  ),

  /// Open a window in a shell without moving the rest of the animal.
  anatomy(
    'Under the shell',
    Subject.turtle,
    Color(0xff79e5b5),
    'Peel back the shell. Fade the ribs to see the lungs and beating heart.',
    'Every occupied sample has a material ID. An expanding oval removes the '
        'shell and soft tissue above the body cavity while preserving '
        'bones and '
        'organs. Move the ribs slider to see through the skeleton. The colors '
        'and anatomy are stylized for this experiment.',
    'Opening',
    'Ribs',
    .88,
    .57,
    -.36,
    .81,
  ),

  /// Model-space spherical subtraction with reversible edits.
  carve(
    'Shell damage',
    Subject.turtle,
    Color(0xffffb661),
    'Tap to carve a crater. Rotate the shell to see how deep the cut goes.',
    'Each tap searches the projected slices from front to back for a solid '
        'pixel. A sphere centered there subtracts material through '
        'several slices '
        'and adds a bright cut rim. Tap inside a hole to drill deeper. The six '
        'most recent cuts stay attached as you orbit. Repair shrinks them '
        'away.',
    'Radius',
    'Depth',
    .48,
    .6,
    -.33,
    .71,
  ),

  /// Sweep a translucent slice through the animal.
  scan(
    'Pulse scan',
    Subject.turtle,
    Color(0xff69cbff),
    'Send a wave through the skeleton and light up the organs in its path.',
    'The shell is almost transparent here. Distance bands outline each layer '
        'and a moving plane lights the embedded skeleton and organs. The '
        'shader '
        'accumulates transparent samples until the ray becomes opaque. '
        'Pause to '
        'inspect the current scan.',
    'Scan width',
    'Shell glow',
    .43,
    .48,
    -.48,
    .61,
  ),

  /// Transition from edge guides to solid paint.
  print(
    'Light printer',
    Subject.roadster,
    Color(0xff8eafff),
    'Build the roadster from the tyres up, leaving a blueprint above it.',
    'The signed distance to each contour becomes a translucent guide. A '
        'moving band interpolates from outlines to finished paint across the '
        'chosen layers. Pause and scrub the build to inspect one height. '
        'A final '
        'scanline pass affects the assembled stack.',
    'Build',
    'Guides',
    .52,
    .70,
    .60,
    .52,
  ),

  /// Correlated erosion through the model, with an emissive cut boundary.
  ember(
    'Ember drift',
    Subject.roadster,
    Color(0xffff9176),
    'Burn through the bodywork with a rippling, white-hot edge.',
    'A wave through model space perturbs a cutting plane in all three axes. '
        'The field softens its edge near the bodywork. A thin band emits '
        'yellow '
        'and red light. Pause and scrub the front to examine the interior. '
        'The floating sparks are a separate screen effect.',
    'Burn',
    'Turbulence',
    .44,
    .6,
    .46,
    .50,
  ),

  /// Project a light through a destructible archway.
  shadows(
    'Shadow play',
    Subject.temple,
    Color(0xffffcd78),
    'Drag the light. Cut a hole in the arch and watch the shadow change.',
    'Up to four long-range lamps cast shadows directly. A 2D map stores the '
        'lowest and highest solid layer at each pixel. Between those '
        'limits the '
        'shadow ray samples actual voxels, so openings transmit light. Ambient '
        'occlusion measures nearby blockers across slices. Cuts rebuild '
        'the maps. Thousands of short-range lights can share a single RGB '
        'map. They always cast local shadows, even when Live shadows is off.',
    'Lamp height',
    'Cut radius',
    .47,
    .46,
    -.44,
    .53,
  ),

  /// Touch-driven spring deformation and translucent gel.
  jelly(
    'Jelly',
    Subject.beacon,
    Color(0xffff90c9),
    'Pull the tower sideways and let go. Tap to send a ripple up the stack.',
    'Higher slices move further than the base. A damped spring pulls them '
        'back after a drag. Translucent colour builds up through overlapping '
        'slices and the distance field catches highlights along the rim.',
    'Wobble',
    'Translucency',
    .58,
    .62,
    -.45,
    .50,
  ),

  /// Snow settles on the exposed surfaces of the island.
  frost(
    'Winter',
    Subject.beacon,
    Color(0xff9ce7ff),
    'Turn up Frost to bury the footpath and freeze the shoreline.',
    'The shader checks the layer above each surface to find places where '
        'snow can settle. Cold shadows under the firs and warm light from '
        'the cottage tint the snow. Glints sparkle on snow and sea ice.',
    'Frost',
    'Glints',
    .70,
    .65,
    .48,
    .45,
  ),

  /// Build up from a stack of distance contours.
  blueprint(
    'Blueprint',
    Subject.beacon,
    Color(0xff5ee9ff),
    'Scrub the build plane to turn glowing plans into solid layers.',
    'Each slice contributes a cyan contour above the construction plane. '
        'Below it, solid paint replaces the lines. The moving seam lights '
        'the boundary in model space, even as you rotate the island.',
    'Build',
    'Outlines',
    .40,
    .76,
    -.45,
    .53,
  ),

  /// Erode and scatter fragments in object space.
  scatter(
    'Disintegration',
    Subject.beacon,
    Color(0xffffac68),
    'Break the island into glowing fragments. Scrub backwards to rebuild it.',
    'A coherent noise field advances the break across neighbouring layers. '
        'Detached pieces lift away in groups. The exposed edge glows, '
        'then cools as the fragments disappear.',
    'Breakup',
    'Drift',
    .42,
    .72,
    -.4,
    .49,
  ),

  /// Volumetric, translucent outlines disrupted by signal noise.
  hologram(
    'Hologram',
    Subject.beacon,
    Color(0xffb096ff),
    'Look through the tower. Turn up interference to split the signal.',
    'Signed distances pick out translucent edges on every slice. A moving '
        'scan band brightens a range of heights, while short bursts of '
        'interference displace neighbouring rows together.',
    'Signal',
    'Glitch',
    .65,
    .50,
    -.49,
    .53,
  );

  const Idea(
    this.title,
    this.subject,
    this.accent,
    this.caption,
    this.detail,
    this.first,
    this.second,
    this.a,
    this.b,
    this.yaw,
    this.pitch,
  );

  /// Short scene title, shown with the illustrated selector.
  final String title;

  /// Source art and sheet dimensions.
  final Subject subject;

  /// Highlight used on controls.
  final Color accent;

  /// What to try.
  final String caption;

  /// Technique and limitations.
  final String detail;

  /// First control.
  final String first;

  /// Second control.
  final String second;

  /// Initial first control, normalized.
  final double a;

  /// Initial second control, normalized.
  final double b;

  /// View azimuth in radians.
  final double yaw;

  /// Foreshortening of the horizontal plane.
  final double pitch;
}

/// A cut in the original, unrotated voxel coordinates.
typedef Cut = ({double x, double y, double z, double radius, double depth});

/// Each moving source can be pinned independently while the scene is paused.
class Lamp {
  /// Start in orbit with a chosen colour and normalized height.
  Lamp(this.colour, this.height);

  /// RGB contribution at full intensity.
  Color colour;

  /// Normalized height slider.
  double height;

  /// Manual placement, or null to follow the light's orbit.
  Offset? position;

  /// Height above the base in source pixels.
  double get z => 8 + height * 40;
}

/// One editable view, retained independently when switching experiments.
class Scene {
  /// Start at the recommended view for this effect.
  Scene(this.idea)
      : yaw = idea.yaw,
        pitch = idea.pitch,
        _a = idea.a,
        b = idea.b;

  /// Selected material and controls.
  final Idea idea;

  /// Horizontal angle in radians.
  double yaw;

  /// Vertical compression of the ground plane.
  double pitch;

  double _a;

  /// The first slider controls the selected light in Shadow play.
  double get a => idea == Idea.shadows ? lamps[activeLamp].height : _a;
  set a(double value) {
    if (idea == Idea.shadows) {
      lamps[activeLamp].height = value;
    } else {
      _a = value;
    }
  }

  /// Second slider.
  double b;

  /// Playback position in seconds.
  double time = 0;

  /// Animate effects independently of camera rotation.
  bool playing = true;

  /// Cut history in chronological order.
  final cuts = <Cut>[];

  /// The first slider is a timeline for these materials.
  bool get scrubs =>
      idea == Idea.print ||
      idea == Idea.ember ||
      idea == Idea.blueprint ||
      idea == Idea.scatter;

  /// Elapsed seconds since the last jelly impulse.
  double kick = 5;

  /// Lateral displacement at the tip of the jelly lighthouse.
  double bend = 0;

  /// Velocity in source pixels per second.
  double bendVelocity = 0;

  /// Hold the spring while the pointer is dragging it.
  bool pulling = false;

  /// Analytic underdamped spring, so frame rate does not affect stiffness.
  void relax(double dt) {
    kick = math.min(5, kick + dt);
    if (pulling) return;
    final decay = math.exp(-3.8 * dt);
    final phase = 13 * dt;
    final c = math.cos(phase);
    final s = math.sin(phase);
    final v = (bendVelocity + 3.8 * bend) / 13;
    final derivative = 13 * (v * c - bend * s) * decay;
    bend = (bend * c + v * s) * decay;
    bendVelocity = derivative - 3.8 * bend;
  }

  /// Direction of automatic timeline playback.
  double direction = 1;

  /// Direct light visibility.
  bool shadows = true;

  /// Indirect light visibility.
  bool occlusion = true;

  /// Enable the metallic-roughness shader on a material-enabled light volume.
  bool pbr = false;

  /// Trace reflections against the stack in the lit PBR view.
  bool traceReflections = false;

  /// The gallery and benchmark use the same reflection view and lamps.
  void configureReflectionDemo() {
    polishGold();
    lampCount = 2;
    time = 6.7;
    // The gate post lines up with the existing gold compass ring.
    pitch = .52;
    yaw = .33;
  }

  /// Polish the gold inlays and clear any layer override. Picking another
  /// finish leaves the inlays, camera and lights in place.
  void polishGold() {
    assert(idea == Idea.shadows, 'The reflection demo needs the temple');
    pbr = true;
    traceReflections = true;
    materialView = MaterialView.lit;
    selectedMaterial = TempleMaterial.gold;
    materialBand = null;
    materials[TempleMaterial.gold] =
        materials[TempleMaterial.gold]!.copyWith(roughness: .14);
  }

  /// Select a single channel to inspect the stack without direct lighting.
  MaterialView materialView = MaterialView.lit;

  /// Hide light marker overlays while reading raw channel values.
  bool get inspectingMaterial => pbr && materialView != MaterialView.lit;

  /// The material inspector changes uniforms without invalidating shadows.
  late final materials = Map.of(templeFinishes);

  /// Finish currently being edited.
  TempleMaterial selectedMaterial = TempleMaterial.sandstone;

  /// Apply the selected palette entry across these inclusive, zero-based
  /// slices. The authored IDs and albedo are preserved under the override.
  ({int first, int last})? materialBand;

  /// Overlay moving local lamp centres, including lamps behind stone.
  bool showSources = false;

  /// Shadow-casting sources. Entries above [lampCount] keep their settings.
  late final lamps = [
    Lamp(const Color(0xffffc770), Idea.shadows.a),
    Lamp(const Color(0xff29bcff), .34),
    Lamp(const Color(0xffff397c), .61),
    Lamp(const Color(0xff50ff9c), .26),
  ];

  /// Number of moving lights in use, up to four.
  int lampCount = 1;

  /// Source selected for dragging and editing.
  int activeLamp = 0;

  /// Position of the selected light when dragged.
  Offset? get manualLamp => lamps[activeLamp].position;
  set manualLamp(Offset? value) => lamps[activeLamp].position = value;

  /// Lamp position on a horizontal plane in the model.
  Offset lampPosition(int index) {
    final lamp = lamps[index];
    final angle = time * .46 - 1.23 + const [0, 3.0, 1.45, 4.60][index];
    return lamp.position ??
        Offset(
          48 + 43 * math.cos(angle),
          46 + 42 * math.sin(angle),
        );
  }

  /// Height in slices above the ground.
  double get lampZ => lamps[activeLamp].z;

  /// Size of a subtractive sphere for the arch.
  double get brush => 3 + 11 * b;

  /// Camera-independent beam direction in the horizontal plane.
  double get lamp => .24 + time * .95;

  /// Half-angle of the light cone.
  double get spread => .085 + a * .45;

  /// Add a cut at the actual nearest surviving sample, if there is one.
  bool carve(IdeaTextures texture, Offset point, Projection projection) {
    if (idea != Idea.carve || texture.subject != Subject.turtle) return false;
    final p = (point - projection.origin) / projection.scale;
    final s = math.sin(projection.yaw);
    final c = math.cos(projection.yaw);
    for (var z = idea.subject.layers - 1; z >= 0; z--) {
      final v = (p.dy + z * projection.lift) / projection.pitch;
      final x = (c * p.dx + s * v + 48).floor();
      final y = (c * v - s * p.dx + 48).floor();
      if (texture.materialAt(x, y, z) == 0) continue;
      if (cuts.any((cut) {
        final dx = x + .5 - cut.x;
        final dy = y + .5 - cut.y;
        final dz = (z - cut.z) / cut.depth;
        return dx * dx + dy * dy + dz * dz < cut.radius * cut.radius;
      })) {
        continue;
      }
      if (cuts.length == maxCuts) cuts.removeAt(0);
      cuts.add(
        (
          x: x + .5,
          y: y + .5,
          z: z.toDouble(),
          radius: 4 + 13 * a,
          depth: .32 + 1.68 * b
        ),
      );
      return true;
    }
    return false;
  }

  /// Six cuts fit in the shader's fixed uniform budget.
  static const maxCuts = 6;
}

/// Shared object-to-screen transform for lighting, painting and hit tests.
class Projection {
  /// Fit the silhouette to the available stage, including room for controls.
  Projection(Size size, Scene scene, {bool thumbnail = false})
      : yaw = scene.yaw,
        pitch = scene.pitch,
        lift =
            scene.idea.subject.step * math.sqrt(1 - scene.pitch * scene.pitch) {
    final subject = scene.idea.subject;
    final height = switch (subject) {
      Subject.temple => 42 * lift + 92 * pitch,
      Subject.beacon => 48 * lift + 52 * pitch + 6,
      Subject.turtle => 37 * lift + 80 * pitch,
      Subject.roadster => 32 * lift + 72 * pitch,
    };
    final room = thumbnail ? 0.0 : math.min(size.height * .19, 66);
    scale = math.min(
      size.width / (thumbnail ? 94 : 106),
      (size.height - room) / (height * (thumbnail ? .97 : 1.02)),
    );
    final center = switch (subject) {
      Subject.temple => 16 * lift,
      Subject.beacon => 21 * lift + 3 * pitch,
      Subject.turtle => 16 * lift,
      Subject.roadster => 14 * lift,
    };
    origin = Offset(size.width * .5, size.height * .5 + center * scale);
  }

  /// Azimuth in radians.
  final double yaw;

  /// Vertical compression.
  final double pitch;

  /// Screen height per layer, in model units.
  final double lift;

  /// Position of the bottom tile's centre.
  late final Offset origin;

  /// Logical pixels per model pixel.
  late final double scale;

  /// Map a pointer to a given horizontal plane.
  Offset unproject(Offset position, double z) {
    final p = (position - origin) / scale;
    final v = (p.dy + z * lift) / pitch;
    final c = math.cos(yaw);
    final s = math.sin(yaw);
    return Offset(48 + p.dx * c + v * s, 48 + v * c - p.dx * s);
  }

  /// Project a point in the voxel grid onto the stage.
  Offset project(double x, double y, double z) {
    final s = math.sin(yaw);
    final c = math.cos(yaw);
    return origin +
        Offset(
              (x - 48) * c - (y - 48) * s,
              ((x - 48) * s + (y - 48) * c) * pitch - z * lift,
            ) *
            scale;
  }
}
