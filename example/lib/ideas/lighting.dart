import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:megasprite_example/ideas/lanterns.dart';
import 'package:megasprite_example/ideas/light_motion.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/occlusion.dart';
import 'package:megasprite_example/ideas/reflection_field.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/shadow_workers.dart';
import 'package:megasprite_example/ideas/temple.dart';
import 'package:megasprite_example/ideas/tiled_lights.dart';
import 'package:megasprite_example/stacks/sheets.dart';

/// Open the left pillar, as in the gallery's Try a cut comparison.
const Cut pillarCut = (x: 32.5, y: 30.5, z: 19.0, radius: 14.0, depth: 1.0);

/// Erase in object space. Replay from the original for undo and reset.
Uint8List cutTemple(List<Cut> cuts) {
  final data = templeVoxels();
  for (final cut in cuts) {
    final r = cut.radius;
    for (var z = math.max(0, (cut.z - r).floor());
        z <= math.min(39, cut.z + r);
        z++) {
      final dz = z - cut.z;
      for (var y = math.max(0, (cut.y - r).floor());
          y < math.min(96, cut.y + r);
          y++) {
        final dy = y + .5 - cut.y;
        for (var x = math.max(0, (cut.x - r).floor());
            x < math.min(96, cut.x + r);
            x++) {
          final dx = x + .5 - cut.x;
          if (dx * dx + dy * dy + dz * dz < r * r) {
            data[((z * 96 + y) * 96 + x) * 4 + 3] = 0;
          }
        }
      }
    }
  }
  return data;
}

typedef _Bake = ({LightMaps maps, Uint8List? lights});

({_Bake bake, EditableTemple? editor, Uint8List? ids}) _prepare(
  (List<Cut>, int, bool, bool) input,
) {
  final (cuts, count, spatial, materials) = input;
  final voxels = spatial ? templeVoxels() : cutTemple(cuts);
  final editor = spatial ? EditableTemple(voxels) : null;
  final maps = editor?.maps ?? bakeLightMaps(voxels);
  if (materials) bakeReflectionField(maps.surface);
  return (
    bake: (
      maps: maps,
      lights: count == 0 ? null : bakeLanterns(maps.surface, count),
    ),
    editor: editor,
    ids: materials ? packMaterialIds(voxels) : null,
  );
}

Uint8List _relight((Uint8List, int) input) => bakeLanterns(input.$1, input.$2);

EditableTemple _editable(int _) => EditableTemple(templeVoxels());

int _bytes(Image? image) => image == null ? 0 : image.width * image.height * 4;

/// All paths follow the same trajectories and use the same radius.
enum LightMode {
  /// Recompute every source against the original 40-slice volume.
  full,

  /// Update only changed sources, tracing every new ray.
  uncached,

  /// Benchmark control. Always subtract and add, even for an all-lamp update.
  delta,

  /// Also reuse previously traced contributions for revisited source cells.
  tiled,
}

class _MovingMap {
  _MovingMap(
    Uint8List surface,
    this.count,
    this.mode,
    this.editor, {
    required this.stress,
    this.sharedMotion,
    IntactShadows? intact,
  }) : tiles = count == 0 || mode == LightMode.full
            ? null
            : TiledLights(
                surface,
                cacheEntries: mode == LightMode.uncached ? 0 : 24 * count,
                adaptive: mode != LightMode.delta,
                spatial: editor != null,
                intact: intact,
              );

  // Texture handles are borrowed for the lifetime of the island. Do not
  // allocate receiver indices, per-light caches or mutable atlas copies.
  _MovingMap.shared(IslandTemplate template, int generation)
      : count = template._count,
        mode = LightMode.tiled,
        stress = true,
        sharedMotion = template._motion,
        editor = null,
        tiles = null {
    tick = generation;
    changed = count;
    lookup = template._lookup;
    image = template._phase(generation);
  }

  final int count;
  final LightMode mode;
  final bool stress;
  final LightMotion? sharedMotion;
  late final motion = sharedMotion ?? LightMotion(count, stress: stress);
  final TiledLights? tiles;
  final EditableTemple? editor;
  ShadowWorkers? pool;
  bool syncWorkers = true;
  int splitHits = 0;
  int splitDirty = 0;
  int splitBytes = 0;
  List<Cut> publishedEdits = const [];
  List<LocalLamp>? previous;
  Image? lookup;
  Image? image;
  bool updating = false;
  bool needsUpload = true;
  int tick = -1;
  int changed = 0;
  int bytes = 0;
  int editedVoxels = 0;
  int editUs = 0;
  int uploadUs = 0;

  void edit(List<Cut> edits) {
    final model = editor!;
    final changedCells = model.edit(edits);
    tiles?.edit(model.maps.surface, changedCells);
    editedVoxels = model.changedVoxels;
    if (editedVoxels > 0) needsUpload = true;
  }

  Uint8List? combine(ShadowFrame frame) {
    syncWorkers = false;
    changed = frame.changed;
    splitHits = frame.hits;
    splitDirty = frame.dirty;
    splitBytes = frame.cacheBytes;
    if (changed > 0) needsUpload = true;
    return needsUpload ? tiles!.scatter(frame.pixels) : null;
  }

  Uint8List? evaluate(Uint8List surface, int tick) {
    if (count == 0) return null; // Live lamps only, no local map to update.
    final lamps = motion.at(tick);
    final sparse = tiles;
    if (sparse != null) {
      sparse.update(lamps);
      changed = sparse.changedLights;
      if (changed > 0) needsUpload = true;
      return needsUpload ? sparse.pixels : null;
    }
    final last = previous;
    changed = 0;
    for (var i = 0; i < lamps.length; i++) {
      if (last == null || last[i] != lamps[i]) changed++;
    }
    previous = lamps;
    return bakeLocalLights(surface, lamps);
  }

  void dispose() {
    pool?.dispose();
    lookup?.dispose();
    image?.dispose();
  }
}

/// Shared assets for a grid of independently editable temple islands.
///
/// Bake once, then [load] only the islands in view. Optionally share the
/// entire periodic shadow field until an island is cut. Each volume owns
/// its shader. Edits never modify the template.
class IslandTemplate {
  IslandTemplate._(
    this._program,
    this._model,
    this._count,
    this._motion,
    this._colour,
    this._lookup,
    this._cycle,
    this._intact,
  );

  final FragmentProgram _program;
  final EditableTemple _model;
  final int _count;
  final LightMotion _motion;
  final Image _colour;
  final Image _lookup;
  // Intact surface, heights, then one compact light texture per phase.
  final List<Image> _cycle;
  final IntactShadows? _intact;

  /// Packed pristine contributions available to edited copies.
  int get shadowBytes => _intact?.bytes ?? 0;
  bool _disposed = false;
  int _users = 0;

  /// Resident RGBA8 texture payload shared across all islands.
  late final int sharedTextureBytes = _bytes(_colour) +
      _bytes(_lookup) +
      _cycle.fold<int>(0, (sum, image) => sum + _bytes(image));

  Image _phase(int tick) => _cycle[2 + tick % (_cycle.length - 2)];

  /// Prepare [count] moving lights per island, all moving every tick.
  ///
  /// [sharePhases] trades extra preparation time and a fixed set of textures
  /// for zero light uploads on intact islands. Only the identical geometry,
  /// palette and periodic motion of this template can use these textures.
  /// [reuseShadows] also retains unaffected footprints for edited islands.
  static Future<IslandTemplate> prepare(
    int count, {
    bool sharePhases = false,
    bool reuseShadows = false,
  }) async {
    if (reuseShadows && !sharePhases) {
      throw ArgumentError('Reusable shadows require a prepared cycle');
    }
    RangeError.checkValueInInterval(count, 1, maxMovingLights, 'count');
    final program = await FragmentProgram.fromAsset('shaders/light.frag');
    final model = await compute(_editable, 0);
    final motion = LightMotion(count, stress: true);
    // All islands assign stable receiver addresses from the intact model.
    final tiles = TiledLights(
      model.maps.surface,
      spatial: true,
      cacheEntries: sharePhases ? 24 * count : 0,
    );
    final images = await Future.wait(
      [uploadStackSheet(model.maps.colour), uploadStackSheet(tiles.lookup)],
      cleanUp: (image) => image.dispose(),
    );
    final cycle = <Image>[];
    if (sharePhases) {
      try {
        cycle
          ..add(await uploadStackSheet(model.maps.surface))
          ..add(await uploadStackSheet(model.maps.heights, width: 96));
        final period = motion.period;
        for (var tick = 0; tick < period; tick++) {
          tiles.update(motion.at(tick));
          cycle.add(await uploadStackSheet(tiles.pixels, width: 256));
        }
      } on Object {
        for (final image in [...images, ...cycle]) {
          image.dispose();
        }
        rethrow;
      }
    }
    return IslandTemplate._(
      program,
      model,
      count,
      motion,
      images[0],
      images[1],
      cycle,
      reuseShadows ? tiles.snapshot() : null,
    );
  }

  /// Restore a cell directly at [tick] with its own cut history.
  Future<LightVolume> load(List<Cut> edits, {required int tick}) async {
    if (_disposed) throw StateError('Disposed island template');
    if (_cycle.isNotEmpty) {
      final volume = LightVolume._(
        _program.fragmentShader(),
        [_colour, _cycle[0], _cycle[1]],
        _model.maps.surface,
        0,
        _MovingMap.shared(this, tick),
        template: this,
      );
      _users++;
      try {
        if (edits.isNotEmpty) await volume.advance(tick, edits: edits);
        if (!kIsWeb) volume._bind();
        volume._paint.shader = volume._shader;
        return volume;
      } on Object {
        volume.dispose();
        rethrow;
      }
    }
    final map = _privateMap();
    return LightVolume._upload(
      _program,
      (maps: map.editor!.maps, lights: null),
      map,
      edits,
      tick: tick,
      template: this,
    );
  }

  _MovingMap _privateMap() {
    final editor = EditableTemple.fromIntact(_model);
    return _MovingMap(
      editor.maps.surface,
      _count,
      LightMode.tiled,
      editor,
      stress: true,
      sharedMotion: _motion,
      intact: _intact,
    );
  }

  /// Stop accepting loads and release textures when the last borrower leaves.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _releaseIfUnused();
  }

  void _releaseIfUnused() {
    if (!_disposed || _users != 0) return;
    _colour.dispose();
    _lookup.dispose();
    for (final image in _cycle) {
      image.dispose();
    }
  }
}

/// A shadow-casting volume. Geometry changes replace all maps together.
/// The four long-range lamps still change uniforms only.
class LightVolume {
  LightVolume._(
    this._primary,
    this._images,
    this._surface,
    this._lanterns,
    this._map, {
    IslandTemplate? template,
    Uint8List? ids,
    Image? materials,
    FragmentShader? reflections,
  })  : _template = template,
        _ids = ids,
        _reflections = reflections,
        _materials = materials;

  final FragmentShader _primary;
  final FragmentShader? _reflections;
  late FragmentShader _shader = _primary;
  final List<Image> _images;
  Uint8List _surface;
  _MovingMap? _map;
  final IslandTemplate? _template;
  final Uint8List? _ids;
  final Image? _materials;
  final _paint = Paint()..isAntiAlias = false;
  int _lanterns;
  bool _disposed = false;

  /// Stationary coloured sources in the current light map.
  int get lanterns => _lanterns;

  /// Moving short-range sources, independent of the four long-range lamps.
  int get moving => _map?.count ?? 0;

  /// The active update strategy.
  LightMode get mode => _map?.mode ?? LightMode.tiled;

  /// True if all sources move at every tick.
  bool get stress => _map?.stress ?? false;

  /// Last fully uploaded generation available for painting.
  int get movingTick => _map?.tick ?? 0;

  /// A single upload may be in flight per volume.
  bool get updating => _map?.updating ?? false;

  /// Number of lights that moved or needed a new shadow on the last update.
  int get changedLights => _map?.changed ?? 0;

  /// Whether edits can reuse this volume's geometry and lighting cache.
  bool get spatial => _map?.editor != null || sharedPhases;

  /// True when all maps come directly from a shared, immutable cycle.
  bool get sharedPhases => _template != null && _map?.editor == null;

  /// Resident RGBA8 textures exclusive to this volume, excluding images
  /// already counted by [IslandTemplate.sharedTextureBytes].
  int get privateTextureBytes {
    if (sharedPhases) return 0;
    final geometry = _bytes(_images[1]) + _bytes(_images[2]);
    if (_map?.sharedMotion != null) return geometry + _bytes(_map?.image);
    return geometry +
        _bytes(_images[0]) +
        lightTextureBytes +
        materialTextureBytes;
  }

  /// GPU payload of the optional three-IDs-per-texel material atlas.
  int get materialTextureBytes => _bytes(_materials);

  /// Cells whose occupancy changed on the last update.
  int get editedVoxels => _map?.editedVoxels ?? 0;

  /// Wall time and number of cache misses for the last cut or undo.
  ({int us, int traced})? get lastEdit => _lastEdit;
  ({int us, int traced})? _lastEdit;

  /// Geometry and invalidation time on the last update, in microseconds.
  int get editUs => _map?.editUs ?? 0;

  /// Decode through publication, including overlapping worker time on edits.
  int get uploadUs => _map?.uploadUs ?? 0;

  /// Tiles resolved on the last update, or the busiest partition's count.
  int get dirtyTiles =>
      _map?.pool == null ? _map?.tiles?.dirtyTiles ?? 0 : _map!.splitDirty;

  /// Number of reused source footprints on the last update.
  int get cacheHits =>
      _map?.pool == null ? _map?.tiles?.cacheHits ?? 0 : _map!.splitHits;

  /// Sparse cached contribution payload, excluding container overhead.
  int get cacheBytes =>
      _map?.pool == null ? _map?.tiles?.cacheBytes ?? 0 : _map!.splitBytes;

  /// Bytes sent to the image decoder in the last generation.
  int get uploadBytes => _map?.bytes ?? 0;

  /// Additional RGBA8 model storage for light values and indirection.
  int get lightTextureBytes {
    final lights = _map?.image ?? (_images.length > 3 ? _images[3] : null);
    final lookup = _map?.lookup;
    return _bytes(lights) + _bytes(lookup);
  }

  /// Bake the current edit history and upload packed, opaque textures.
  ///
  /// Enable [materials] to switch between classic and PBR shading with
  /// [Scene.pbr]. Grid benchmarks use the original shader and texture budget.
  /// [spatial] also supports live lamps alone so cuts need only refresh
  /// the surface and column bounds, keeping the reflection field in place.
  static Future<LightVolume> load(
    List<Cut> edits, {
    int lanterns = 0,
    int moving = 0,
    int tick = 0,
    LightMode mode = LightMode.tiled,
    bool stress = false,
    bool spatial = false,
    bool materials = false,
    int workers = 1,
  }) async {
    RangeError.checkValueInInterval(moving, 0, maxMovingLights, 'moving');
    RangeError.checkValueInInterval(
      workers,
      1,
      spatial && moving > 0 ? math.min(16, moving) : 1,
      'workers',
    );
    if (workers > 1 && (kIsWeb || mode != LightMode.tiled)) {
      throw UnsupportedError('Multiple workers require native cached lighting');
    }
    if (lanterns != 0 && moving != 0) {
      throw ArgumentError('Choose stationary or moving local lights.');
    }
    if (spatial && (lanterns != 0 || mode == LightMode.full)) {
      throw ArgumentError('Spatial edits support live or tiled lights.');
    }
    final program = await FragmentProgram.fromAsset(
      materials ? 'shaders/pbr.frag' : 'shaders/light.frag',
    );
    final reflections = materials
        ? await FragmentProgram.fromAsset('shaders/reflections.frag')
        : null;
    final prepared = await compute(
      _prepare,
      (List<Cut>.of(edits), lanterns, spatial, materials),
    );
    final bake = prepared.bake;
    final map = moving == 0 && !spatial
        ? null
        : _MovingMap(
            bake.maps.surface,
            moving,
            mode,
            prepared.editor,
            stress: stress,
          );
    return _upload(
      program,
      bake,
      map,
      edits,
      lanterns: lanterns,
      reflections: reflections,
      ids: prepared.ids,
      tick: tick,
      workers: workers,
    );
  }

  static Future<LightVolume> _upload(
    FragmentProgram program,
    _Bake bake,
    _MovingMap? map,
    List<Cut> edits, {
    required int tick,
    int lanterns = 0,
    int workers = 1,
    IslandTemplate? template,
    Uint8List? ids,
    FragmentProgram? reflections,
  }) async {
    final maps = bake.maps;
    if (map?.editor != null && edits.isNotEmpty) {
      map!
        ..edit(edits)
        ..publishedEdits = List.of(edits);
    }
    final images = <Image>[];
    Image? materials;
    LightVolume? volume;
    try {
      if (template != null) {
        // Acquire both handles before yielding to another grid update.
        images.add(template._colour.clone());
        map!.lookup = template._lookup.clone();
      } else {
        images.add(await uploadStackSheet(maps.colour));
      }
      images
        ..add(await uploadStackSheet(maps.surface))
        ..add(await uploadStackSheet(maps.heights, width: 96));
      if (bake.lights != null) images.add(await uploadStackSheet(bake.lights!));
      if (ids != null) {
        materials = await uploadStackSheet(ids, width: sheetWidth ~/ 3);
      }
      volume = LightVolume._(
        program.fragmentShader(),
        images,
        maps.surface,
        lanterns,
        map,
        ids: ids,
        materials: materials,
        reflections: reflections?.fragmentShader(),
      );
      if (map != null) {
        final tiles = map.tiles;
        if (tiles != null) map.lookup ??= await uploadStackSheet(tiles.lookup);
        if (workers > 1) {
          map.pool = await ShadowWorkers.start(
            map.count,
            workers,
            stress: map.stress,
          );
        }
        await volume.advance(tick);
      }
      if (!kIsWeb) volume._bind();
      volume._paint.shader = volume._shader;
      return volume;
    } on Object {
      if (volume != null) {
        volume.dispose();
      } else {
        materials?.dispose();
        map?.dispose();
        for (final image in images) {
          image.dispose();
        }
      }
      rethrow;
    }
  }

  void _bind() {
    for (var i = 0; i < 3; i++) {
      _shader.setImageSampler(i, _images[i]);
    }
    // Flutter requires a bound sampler even when the branch is disabled.
    _shader
      ..setImageSampler(
        3,
        _map?.image ?? (_images.length > 3 ? _images[3] : _images[0]),
      )
      ..setImageSampler(4, _map?.lookup ?? _images[0]);
    if (_materials != null) _shader.setImageSampler(5, _materials);
  }

  /// Compute a generation, then publish the image and tick together. Painting
  /// during upload continues to use the previous complete generation.
  /// With [spatial] enabled, pass the full cut history in [edits] to carve
  /// or undo. Omit it to keep the current geometry.
  Future<void> advance(int tick, {List<Cut>? edits}) async {
    final map = _map;
    if (_disposed || map == null) throw StateError('No moving light map');
    if (map.updating) throw StateError('A light upload is already in flight');
    final template = _template;
    if (template != null) {
      if (sharedPhases) {
        if (edits != null && edits.isNotEmpty) {
          return _fork(template, map, tick, List.of(edits));
        }
        final phase = template._phase(tick);
        if (!kIsWeb) _shader.setImageSampler(3, phase);
        map
          ..changed = tick == map.tick + 1
              ? map.count
              : map.motion.changedBetween(map.tick, tick)
          ..image = phase
          ..tick = tick
          ..editedVoxels = 0
          ..editUs = 0;
        return;
      }
      if (edits != null && edits.isEmpty) {
        _restore(template, map, tick);
        return;
      }
    }
    if (edits != null && map.editor == null) {
      throw StateError('Load the volume with spatial edits enabled');
    }
    map
      ..updating = true
      ..editedVoxels = 0
      ..editUs = 0
      ..uploadUs = 0;
    final history = edits == null ? null : List<Cut>.of(edits);
    final timer = Stopwatch()..start();
    try {
      final parallel = map.pool?.evaluate(
        tick,
        history ?? (map.syncWorkers ? map.publishedEdits : null),
      );
      if (history != null) {
        map
          ..edit(history)
          ..editUs = timer.elapsedMicroseconds;
      }
      if (map.editedVoxels > 0) {
        // Decode geometry while the workers trace the edited shadow field.
        // Time the interval from the first decode through atomic publication.
        timer.reset();
        await _publishEdit(map, tick, parallel);
      } else {
        final bytes = parallel == null
            ? map.evaluate(_surface, tick)
            : map.combine(await parallel);
        if (_disposed) return;
        map.bytes = bytes?.lengthInBytes ?? 0;
        timer.reset();
        if (bytes != null) {
          final next = await uploadStackSheet(
            bytes,
            width: map.tiles == null ? sheetWidth : 256,
          );
          if (_disposed) {
            next.dispose();
            return;
          }
          final old = map.image;
          if (!kIsWeb && old != null) _shader.setImageSampler(3, next);
          map
            ..image = next
            ..needsUpload = false;
          old?.dispose();
        }
      }
      if (_disposed) return;
      if (history != null) map.publishedEdits = history;
      map
        ..tick = tick
        ..uploadUs = timer.elapsedMicroseconds;
      if (map.editedVoxels > 0) {
        _lastEdit =
            (us: map.editUs + map.uploadUs, traced: map.changed - cacheHits);
      }
    } on Object {
      if (_disposed) return;
      // No partial image set was bound. Roll the CPU state back too, so a
      // retried upload or later animation uses the last published geometry.
      if (history != null) {
        map
          ..syncWorkers = true
          ..edit(map.publishedEdits);
      }
      rethrow;
    } finally {
      map.updating = false;
    }
  }

  // Keep the shared maps bound until the entire edited frame is ready.
  // Failed uploads discard only the new CPU state and any decoded images.
  Future<void> _fork(
    IslandTemplate template,
    _MovingMap previous,
    int tick,
    List<Cut> history,
  ) async {
    previous.updating = true;
    final timer = Stopwatch()..start();
    try {
      final map = template._privateMap()
        ..lookup = template._lookup
        ..edit(history)
        ..publishedEdits = history
        ..tick = tick
        ..editUs = timer.elapsedMicroseconds;
      await _publishEdit(map, tick, null);
      if (_disposed) return;
      final elapsed = timer.elapsedMicroseconds;
      map.uploadUs = elapsed - map.editUs;
      _lastEdit = (us: elapsed, traced: map.changed - cacheHits);
    } finally {
      previous.updating = false;
    }
  }

  // A full undo releases all private textures and sparse shadow data.
  void _restore(IslandTemplate template, _MovingMap previous, int tick) {
    final timer = Stopwatch()..start();
    final old = [_images[1], _images[2], previous.image!];
    final editor = previous.editor!..edit(const []);
    final map = _MovingMap.shared(template, tick)
      ..editedVoxels = editor.changedVoxels;
    _map = map;
    _surface = template._model.maps.surface;
    _images[1] = template._cycle[0];
    _images[2] = template._cycle[1];
    if (!kIsWeb) _bind();
    for (final image in old) {
      image.dispose();
    }
    map.editUs = timer.elapsedMicroseconds;
    _lastEdit = (us: map.editUs, traced: 0);
  }

  Future<void> _publishEdit(
    _MovingMap map,
    int tick,
    Future<ShadowFrame>? parallel,
  ) async {
    final maps = map.editor!.maps;
    Future<Image> lightImage() async {
      final bytes = parallel == null
          ? map.evaluate(maps.surface, tick)!
          : map.combine(await parallel)!;
      map.bytes = maps.surface.lengthInBytes +
          maps.heights.lengthInBytes +
          bytes.lengthInBytes;
      return uploadStackSheet(bytes, width: 256);
    }

    final next = await Future.wait(
      [
        uploadStackSheet(maps.surface),
        uploadStackSheet(maps.heights, width: 96),
        if (map.count > 0) lightImage(),
      ],
      cleanUp: (image) => image.dispose(),
    );
    if (_disposed) {
      for (final image in next) {
        image.dispose();
      }
      return;
    }
    final old = [
      if (!sharedPhases) ...[
        _images[1],
        _images[2],
        if (map.image != null) map.image!,
      ],
    ];
    _map = map;
    _surface = maps.surface;
    _images[1] = next[0];
    _images[2] = next[1];
    if (map.count > 0) {
      map.image = next[2];
    } else {
      map.bytes = maps.surface.lengthInBytes + maps.heights.lengthInBytes;
    }
    map.needsUpload = false;
    if (!kIsWeb) _bind();
    for (final image in old) {
      image.dispose();
    }
  }

  /// Swap only the stationary lighting, reusing geometry and ambient occlusion.
  /// The gallery serializes edits so a cut cannot race an in-flight bake.
  Future<void> setLanterns(int count) async {
    if (_map != null) throw StateError('Moving map already active');
    if (_lanterns == count || _disposed) return;
    final next = count == 0
        ? null
        : await uploadStackSheet(await compute(_relight, (_surface, count)));
    if (_disposed) {
      next?.dispose();
      return;
    }
    final old = _images.length > 3 ? _images.removeLast() : null;
    if (next != null) _images.add(next);
    _lanterns = count;
    _bind();
    old?.dispose();
  }

  /// Inspect the first surviving voxel, even inside a freshly cut opening.
  TempleMaterial? pickMaterial(Projection view, Offset position) {
    final ids = _ids;
    if (ids == null) return null;
    final hit = pick(view, position, 0);
    if (hit == null) return null;
    final z = hit.z.toInt();
    final x = hit.x.floor();
    final texel =
        (z ~/ 8 * 96 + hit.y.floor()) * (sheetWidth ~/ 3) + z % 8 * 32 + x ~/ 3;
    final id = ids[texel * 4 + x % 3];
    return TempleMaterial.values.firstWhere((m) => m.id == id);
  }

  /// Use the same occupancy samples as the shadow shader for picking.
  Cut? pick(Projection view, Offset position, double radius) {
    // Match firstSurface in first_surface.glsl. Traverse the three sets of grid
    // boundaries, including the near face of each slice.
    const top = 39.999;
    final p = view.unproject(position, top - .5);
    final slope = -view.lift / view.pitch;
    final dir = [math.sin(view.yaw) * slope, math.cos(view.yaw) * slope, -1.0];
    final axis = [for (final d in dir) d.sign.toInt()];
    final dt = [for (final d in dir) 1 / math.max(.00001, d.abs())];
    final start = [p.dx, p.dy, top];
    var entry = 0.0;
    for (var i = 0; i < 2; i++) {
      entry = math.max(entry, (48 * axis[i] - 48 - start[i] * axis[i]) * dt[i]);
    }
    for (var i = 0; i < 3; i++) {
      start[i] += dir[i] * (entry + .0001);
    }
    final cell = [for (final c in start) c.floor()];
    final edge = [
      for (var i = 0; i < 3; i++)
        (.5 + axis[i] * (cell[i] + .5 - start[i])) * dt[i],
    ];
    for (var step = 0; step < 232; step++) {
      final x = cell[0];
      final y = cell[1];
      final z = cell[2];
      if (x < 0 || x >= 96 || y < 0 || y >= 96 || z < 0) break;
      final index = (z ~/ 8 * 96 + y) * sheetWidth + z % 8 * 96 + x;
      if (_surface[index * 4 + 2] != 0) {
        return (
          x: x + .5,
          y: y + .5,
          z: z.toDouble(),
          radius: radius,
          depth: 1.0
        );
      }
      final next = math.min(edge[0], math.min(edge[1], edge[2]));
      for (var i = 0; i < 3; i++) {
        if (edge[i] <= next) {
          cell[i] += axis[i];
          edge[i] += dt[i];
        }
      }
    }
    return null;
  }

  /// Render only the visible surface into the given view.
  void draw(Canvas canvas, Scene scene, Projection view) {
    // Keep the analytic path compiled independently. The two programs have
    // identical uniforms and share all texture handles, including cut edits.
    final trace =
        scene.pbr && scene.traceReflections && !scene.inspectingMaterial;
    final program = trace ? _reflections : _primary;
    if (program == null) {
      throw StateError('Enable materials when loading this volume for PBR');
    }
    if (program != _shader) {
      _shader = program;
      if (!kIsWeb) _bind();
      _paint.shader = _shader;
    }
    final c = math.cos(view.yaw);
    final s = math.sin(view.yaw);
    _shader
      ..setFloat(0, c)
      ..setFloat(1, s)
      ..setFloat(2, view.pitch)
      ..setFloat(3, view.lift)
      ..setFloat(4, scene.shadows ? 1 : 0)
      ..setFloat(5, scene.occlusion ? 1 : 0)
      ..setFloat(6, scene.lampCount.toDouble())
      ..setFloat(7, (_lanterns + moving).toDouble())
      ..setFloat(32, _map?.lookup == null ? 0 : _map!.image!.height.toDouble());
    if (_materials != null) {
      _shader.setFloat(
        33,
        scene.pbr ? scene.materialView.index.toDouble() : -1,
      );
      if (scene.pbr) {
        for (final material in TempleMaterial.values) {
          final finish = scene.materials[material]!;
          final slot = 34 + (material.id - 1) * 3;
          _shader
            ..setFloat(slot, finish.roughness)
            ..setFloat(slot + 1, finish.metallic)
            ..setFloat(slot + 2, finish.emission);
        }
        final band = scene.materialBand;
        _shader
          ..setFloat(49, band?.first.toDouble() ?? -1)
          ..setFloat(50, band?.last.toDouble() ?? -1)
          ..setFloat(51, scene.selectedMaterial.id.toDouble());
      }
    } else if (scene.pbr) {
      throw StateError('Enable materials when loading this volume for PBR');
    }
    for (var i = 0; i < scene.lampCount; i++) {
      final lamp = scene.lamps[i];
      final p = scene.lampPosition(i);
      final slot = 8 + i * 6;
      _shader
        ..setFloat(slot, p.dx)
        ..setFloat(slot + 1, p.dy)
        ..setFloat(slot + 2, lamp.z)
        ..setFloat(slot + 3, lamp.colour.r)
        ..setFloat(slot + 4, lamp.colour.g)
        ..setFloat(slot + 5, lamp.colour.b);
    }
    if (kIsWeb) _bind();
    final r = 48 * (s.abs() + c.abs());
    canvas
      ..save()
      ..translate(view.origin.dx, view.origin.dy)
      ..scale(view.scale)
      ..drawRect(
        Rect.fromLTRB(
          -r,
          -r * view.pitch - 39 * view.lift,
          r,
          r * view.pitch,
        ),
        _paint,
      )
      ..restore();
    final map = _map;
    if (scene.showSources && map != null && !scene.inspectingMaterial) {
      _drawSources(canvas, view, map);
    }
  }

  // Diagnostic overlay. Use the published tick even during an upload.
  // Group by tint to keep thousands of point markers to six draw calls.
  void _drawSources(Canvas canvas, Projection view, _MovingMap map) {
    final groups = <int, List<Offset>>{};
    for (final lamp in map.motion.at(map.tick)) {
      (groups[lamp.rgb] ??= []).add(
        view.project(lamp.x + .5, lamp.y + .5, lamp.z.toDouble()),
      );
    }
    final paint = Paint()
      ..strokeWidth = (view.scale * .53).clamp(1.5, 4.0)
      ..strokeCap = StrokeCap.round;
    for (final entry in groups.entries) {
      paint.color = Color(0xe0000000 | entry.key);
      canvas.drawPoints(PointMode.points, entry.value, paint);
    }
  }

  /// Release shader and texture handles.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _paint.shader = null;
    _primary.dispose();
    _reflections?.dispose();
    _materials?.dispose();
    final template = _template;
    if (template != null) {
      if (!sharedPhases) {
        _images[1].dispose();
        _images[2].dispose();
        _map!.image!.dispose();
      }
      template._users--;
      template._releaseIfUnused();
      return;
    }
    _map?.dispose();
    for (final image in _images) {
      image.dispose();
    }
  }
}
