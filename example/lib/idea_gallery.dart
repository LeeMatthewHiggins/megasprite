import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:megasprite_example/crt.dart';
import 'package:megasprite_example/ideas/cut_sequence.dart';
import 'package:megasprite_example/ideas/light_controls.dart';
import 'package:megasprite_example/ideas/lighting.dart';
import 'package:megasprite_example/ideas/material_controls.dart';
import 'package:megasprite_example/ideas/materials.dart';
import 'package:megasprite_example/ideas/renderer.dart';
import 'package:megasprite_example/ideas/scene.dart';
import 'package:megasprite_example/ideas/stage.dart';
import 'package:megasprite_example/ideas/stats.dart';
import 'package:megasprite_example/ideas/textures.dart';
import 'package:megasprite_example/shadow_grid.dart';
import 'package:megasprite_example/signal_isle.dart';

void main() => runApp(
      MaterialApp(
        title: 'MegaSprite · Idea gallery',
        debugShowCheckedModeBanner: false,
        home: ideaPage(Uri.base.queryParameters['idea']) ?? const IdeaGallery(),
      ),
    );

/// Resolve the same experiment links in the gallery and standalone demo.
Widget? ideaPage(String? name) {
  switch (name) {
    case null:
      return null;
    case 'signal':
      return const SignalIsle();
    case 'grid':
      return const ShadowGridPage();
    case 'pan':
      return const ShadowGridPage(autoPan: true);
    case 'lights':
      return const IdeaGallery(showAllLights: true);
    case 'tiled':
      return const IdeaGallery(showTiledLights: true);
    case 'cuts':
      return const IdeaGallery(showCutDemo: true);
    case 'pbr':
      return const IdeaGallery(showMaterials: true);
    case 'reflections':
      return const IdeaGallery(showReflections: true);
    default:
      final idea = galleryOrder.asNameMap()[name];
      return idea == null ? null : IdeaGallery(initialIdea: idea);
  }
}

const _ink = Color(0xff090f1b);
const _panel = Color(0xff111b2b);
const _line = Color(0xff263447);
const _mist = Color(0xffaebed1);
const _white = Color(0xfff5f8ff);

enum _Tool { light, orbit, cut, material }

/// Live, editable materials in a single standalone Flutter example.
class IdeaGallery extends StatefulWidget {
  /// Start on an experiment while keeping the others available.
  const IdeaGallery({
    this.initialIdea = Idea.shadows,
    this.showAllLights = false,
    this.showTiledLights = false,
    this.showCutDemo = false,
    this.showMaterials = false,
    this.showReflections = false,
    super.key,
  });

  /// Material selected when the gallery is opened.
  final Idea initialIdea;

  /// Start Shadow play with the maximum lighting preset and timings visible.
  final bool showAllLights;

  /// Open the moving-light comparison with no long-range lights.
  final bool showTiledLights;

  /// Cycle the benchmark perforations with 6,144 lamps in motion.
  final bool showCutDemo;

  /// Open the material inspector with warm and cool orbiting lamps.
  final bool showMaterials;

  /// Compare traced and environment reflections on the floor's gold inlays.
  final bool showReflections;

  @override
  State<IdeaGallery> createState() => _GalleryState();
}

class _GalleryState extends State<IdeaGallery>
    with SingleTickerProviderStateMixin {
  final _scenes = {for (final idea in galleryOrder) idea: Scene(idea)};
  final _models = <Subject, IdeaRenderer>{};
  final _frames = ValueNotifier(0);
  final _crt = CrtFilter();
  final _strip = ScrollController();
  final _tiles = List.generate(galleryOrder.length, (_) => GlobalKey());
  final _errors = <Subject, String>{};
  final _loading = <Subject>{};
  late final Ticker _clock;
  Duration _previous = Duration.zero;
  int _index = 0;
  _Tool _tool = _Tool.light;
  LightVolume? _volume;
  Future<void>? _animation;
  int? _cycleStart;
  List<Cut> _cycleBase = const [];
  bool _expanded = false;
  bool _stats = false;
  bool _bendTool = true;
  double _repair = 1;
  Idea get _idea => galleryOrder[_index];
  Scene get _scene => _scenes[_idea]!;
  bool get _editing => _loading.contains(Subject.temple);
  bool get _isTemple => _idea == Idea.shadows;

  bool get _canCycleCuts {
    final volume = _volume;
    return volume != null && volume.spatial && volume.moving > 0;
  }

  LocalSettings get _local {
    final volume = _volume;
    if (volume == null || volume.moving == 0) {
      return (count: volume?.lanterns ?? 0, mode: null, stress: false);
    }
    return (count: volume.moving, mode: volume.mode, stress: volume.stress);
  }

  @override
  void initState() {
    super.initState();
    _clock = createTicker(_tick);
    _index = galleryOrder.indexOf(widget.initialIdea);
    if (_isTemple) _materialPreset();
    final tiled = widget.showTiledLights || widget.showCutDemo;
    if (_isTemple && (tiled || widget.showAllLights)) {
      if (widget.showCutDemo) {
        _tool = _Tool.cut;
        _cycleStart = 60;
        _scene.b = 1 / 11;
      }
      _scene.lampCount = tiled ? 0 : _scene.lamps.length;
      _stats = true;
      unawaited(
        _load(
          Subject.temple,
          local: (
            count: widget.showCutDemo ? 6144 : 1024,
            mode: tiled ? LightMode.tiled : null,
            stress: tiled
          ),
        ),
      );
    } else {
      unawaited(_load(_idea.subject));
    }
    if (_index != 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealSelection());
    }
  }

  void _materialPreset() {
    if (widget.showReflections) {
      _tool = _Tool.material;
      _scene.configureReflectionDemo();
      return;
    }
    if (!widget.showMaterials) return;
    _tool = _Tool.material;
    _scene
      ..pbr = true
      ..lampCount = 2
      ..time = 6.7;
  }

  // Load on first visit. A quick tab switch can finish in any order.
  Future<void> _load(
    Subject subject, {
    List<Cut>? edits,
    LocalSettings? local,
  }) async {
    if (_loading.contains(subject)) return;
    if (edits == null &&
        local == null &&
        (_models.containsKey(subject) ||
            (subject == Subject.temple && _volume != null))) {
      return;
    }
    _loading.add(subject);
    _errors.remove(subject);
    try {
      if (subject == Subject.temple) {
        final scene = _scenes[Idea.shadows]!;
        final setup = local ?? _local;
        final current = _volume;
        if (local == null &&
            edits != null &&
            current != null &&
            current.spatial) {
          // Hold off new animation ticks until any outstanding upload settles.
          _cycleStart = null;
          await _animation;
          if (!mounted) return;
          await current.advance(
            current.movingTick + (scene.playing ? 1 : 0),
            edits: edits,
          );
          if (!mounted) return;
          scene.cuts
            ..clear()
            ..addAll(edits);
          return;
        }
        // The live-only volume owns an editable stack. Entering or leaving
        // that mode needs a new volume, even if both have no moving lights.
        if (edits == null &&
            setup.mode == null &&
            setup.count > 0 &&
            current != null &&
            current.lanterns > 0) {
          await current.setLanterns(setup.count);
          return;
        }
        final next = await LightVolume.load(
          edits ?? scene.cuts,
          materials: true,
          lanterns: setup.mode == null ? setup.count : 0,
          moving: setup.mode == null ? 0 : setup.count,
          mode: setup.mode ?? LightMode.tiled,
          stress: setup.stress,
          spatial: setup.mode == null
              ? setup.count == 0
              : setup.mode != LightMode.full,
          workers:
              !kIsWeb && setup.mode == LightMode.tiled && setup.count >= 4096
                  ? 8
                  : 1,
          tick: _volume?.movingTick ?? 0,
        );
        if (!mounted) {
          next.dispose();
          return;
        }
        final old = _volume;
        _volume = next;
        if (edits != null) {
          scene.cuts
            ..clear()
            ..addAll(edits);
        }
        old?.dispose();
      } else {
        final next = await IdeaRenderer.load(subject);
        if (!mounted) {
          next.dispose();
          return;
        }
        _models[subject] = next;
      }
    } on Object catch (error) {
      if (mounted && _volume != null && subject == Subject.temple) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not refresh lighting. Try again.'),
          ),
        );
      } else {
        _errors[subject] = error.toString();
      }
    } finally {
      _loading.remove(subject);
      if (mounted) _changed();
    }
  }

  void _tick(Duration elapsed) {
    final dt = ((elapsed - _previous).inMicroseconds / 1e6).clamp(0.0, .05);
    _previous = elapsed;
    final scene = _scene;
    final volume = _volume;
    if (_isTemple && volume != null && volume.moving > 0) {
      if (volume.updating || _editing) return;
      // Publish one complete generation at a time, like the native benchmark.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            _isTemple &&
            !_editing &&
            scene.playing &&
            volume == _volume &&
            !volume.updating) {
          _animation = _advance(volume, scene);
        }
      });
    }
    if (scene.playing) {
      scene.time += dt;
      if (_idea == Idea.jelly) scene.relax(dt);
      if (scene.scrubs) {
        scene.a = (scene.a + scene.direction * dt * .175).clamp(0.0, 1.0);
        if (scene.a == 1 || scene.a == 0) scene.direction = -scene.direction;
      }
    }
    if (_repair < 1 && _idea == Idea.carve) {
      _repair -= dt * 1.25;
      if (_repair <= 0) {
        _repair = 1;
        scene.cuts.clear();
        _changed();
      }
    }
    _frames.value++;
  }

  Future<void> _advance(LightVolume volume, Scene scene) async {
    try {
      final tick = volume.movingTick + 1;
      final start = _cycleStart;
      List<Cut>? edits;
      if (start != null &&
          volume.spatial &&
          tick >= start &&
          (tick - start) % 60 == 0) {
        final event = (tick - start) ~/ 60;
        edits = [..._cycleBase, ...CutPattern.small.history(event)];
      }
      await volume.advance(tick, edits: edits);
      if (mounted && volume == _volume && edits != null) {
        scene.cuts
          ..clear()
          ..addAll(edits);
        setState(() {});
      }
    } on Object {
      if (!mounted || volume != _volume) return;
      scene.playing = false;
      _changed();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Lighting paused. Press Play to retry.')),
      );
    }
  }

  void _changed() {
    final ready =
        _isTemple ? _volume != null : _models.containsKey(_idea.subject);
    final animate =
        ready && (_scene.playing || (_idea == Idea.carve && _repair < 1));
    if (animate && !_clock.isActive) {
      _previous = Duration.zero;
      _clock.start();
    } else if (!animate && _clock.isActive) {
      _clock.stop();
    }
    setState(() {});
  }

  @override
  void dispose() {
    _clock.dispose();
    _crt.dispose();
    _frames.dispose();
    _strip.dispose();
    _volume?.dispose();
    for (final model in _models.values) {
      model.dispose();
    }
    super.dispose();
  }

  void _choose(int index) {
    _scene.pulling = false;
    _index = index % galleryOrder.length;
    unawaited(_load(_idea.subject));
    _changed();
    _revealSelection();
  }

  void _revealSelection() {
    final tile = _tiles[_index].currentContext;
    if (tile != null) {
      unawaited(
        Scrollable.ensureVisible(
          tile,
          alignment: .5,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        ),
      );
    }
  }

  void _play() {
    _scene.playing = !_scene.playing;
    if (_scene.playing && _isTemple) {
      for (final lamp in _scene.lamps) {
        lamp.position = null;
      }
    }
    _changed();
  }

  void _reset() {
    if (_isTemple && _editing) return;
    final rebuild = _isTemple && _scene.cuts.isNotEmpty;
    _scenes[_idea] = Scene(_idea);
    if (_isTemple) {
      _tool = _Tool.light;
      _materialPreset();
      _cycleStart = null;
    }
    if (_idea == Idea.carve) _repair = 1;
    if (_idea == Idea.jelly) _bendTool = true;
    if (rebuild || (_isTemple && _local.count > 0)) {
      unawaited(
        _load(
          Subject.temple,
          edits: rebuild ? [] : null,
          local: (count: 0, mode: null, stress: false),
        ),
      );
    }
    _changed();
  }

  void _changeMap(LocalSettings local) {
    if (_editing || local == _local) return;
    _cycleStart = null;
    if (local.mode != null) _stats = true;
    unawaited(_load(Subject.temple, local: local));
    _changed();
  }

  void _ripple() {
    _scene
      ..playing = true
      ..kick = 0;
    _changed();
  }

  void _move(Offset point, Projection view) {
    final s = _scene;
    if (s.lampCount == 0) s.lampCount = 1;
    final p = view.unproject(point, s.lampZ - .5);
    s
      ..manualLamp = Offset(p.dx.clamp(-12.0, 108.0), p.dy.clamp(-12.0, 108.0))
      ..playing = false;
    _changed();
  }

  void _tap(Offset point, Projection view) {
    if (_idea == Idea.jelly) {
      _ripple();
    } else if (_isTemple && _tool == _Tool.light) {
      _move(point, view);
    } else if (_isTemple && _tool == _Tool.material) {
      final id = _volume?.pickMaterial(view, point);
      if (id != null) setState(() => _scene.selectedMaterial = id);
    } else if (_isTemple && _tool == _Tool.cut && !_editing) {
      final hit = _volume?.pick(view, point, _scene.brush);
      if (hit != null) {
        unawaited(_load(Subject.temple, edits: [..._scene.cuts, hit]));
        _changed();
      }
    } else if (_idea == Idea.carve && _repair == 1) {
      final texture = _models[Subject.turtle]?.texture;
      if (texture != null && _scene.carve(texture, point, view)) _changed();
    }
  }

  void _drag(DragUpdateDetails details, Projection view, Size size) {
    if (_isTemple && _tool == _Tool.light) {
      _move(_crt.mapPoint(details.localPosition, size), view);
    } else if (_idea == Idea.jelly && _bendTool) {
      _scene
        ..playing = true
        ..pulling = true
        ..bendVelocity = 0
        ..bend =
            (_scene.bend + details.delta.dx / view.scale).clamp(-14.0, 14.0);
      _changed();
    } else {
      _scene
        ..yaw += details.delta.dx * .013
        ..pitch = (_scene.pitch - details.delta.dy * .0038).clamp(.32, .98);
      _changed();
    }
  }

  void _undo() {
    if (_scene.cuts.isEmpty) return;
    if (_isTemple) {
      unawaited(
        _load(
          Subject.temple,
          edits: _scene.cuts.sublist(0, _scene.cuts.length - 1),
        ),
      );
    } else {
      _scene.cuts.removeLast();
    }
    _changed();
  }

  // Reposition the lamp for the classic shadow demo only. Material and
  // moving-light comparisons need the same view before and after a cut.
  void _demoCut() {
    if (!_canCycleCuts && !_scene.pbr) {
      _scene
        ..activeLamp = 0
        ..lampCount = math.max(1, _scene.lampCount)
        ..manualLamp = const Offset(32.5, 3.5)
        ..playing = false
        ..a = .55
        ..b = 1
        ..yaw = 0
        ..pitch = .5
        ..shadows = true;
    }
    _tool = _Tool.cut;
    if (!_scene.cuts.contains(pillarCut)) {
      unawaited(_load(Subject.temple, edits: [..._scene.cuts, pillarCut]));
    }
    _changed();
  }

  @override
  Widget build(BuildContext context) {
    final accent = _idea.accent;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent,
      primary: accent,
      brightness: Brightness.dark,
      surface: _panel,
    );
    return Theme(
      data: ThemeData(
        colorScheme: scheme,
        scaffoldBackgroundColor: _ink,
        sliderTheme: SliderThemeData(
          trackHeight: 4,
          inactiveTrackColor: _line,
          activeTrackColor: accent,
          thumbColor: accent,
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        ),
      ),
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              if (_expanded) return _stage();
              final wide =
                  box.maxWidth >= 800 || box.maxWidth > box.maxHeight * 1.36;
              final compact = box.maxHeight < 600;
              final margin = compact
                  ? 8.0
                  : box.maxWidth > 800
                      ? 24.0
                      : 14.0;
              final stripH = compact
                  ? 0.0
                  : box.maxWidth < 490
                      ? 89.0
                      : 113.0;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1550),
                  child: Column(
                    children: [
                      _header(context, compact),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(horizontal: margin),
                          child: wide
                              ? Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(child: _stage()),
                                    SizedBox(width: margin),
                                    Container(
                                      width: math.min(358, box.maxWidth * .39),
                                      padding:
                                          EdgeInsets.all(compact ? 10 : 20),
                                      decoration: BoxDecoration(
                                        color: _panel,
                                        borderRadius: BorderRadius.circular(18),
                                      ),
                                      child: Center(
                                        child: SingleChildScrollView(
                                          child: _panelBody(),
                                        ),
                                      ),
                                    ),
                                  ],
                                )
                              : LayoutBuilder(
                                  builder: (_, inner) => Column(
                                    children: [
                                      Expanded(child: _stage()),
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxHeight: inner.maxHeight * .51,
                                        ),
                                        child: SingleChildScrollView(
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              4,
                                              9,
                                              4,
                                              0,
                                            ),
                                            child: _panelBody(),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ),
                      if (!compact) _selector(box.maxWidth, stripH, margin),
                      if (compact) const SizedBox(height: 8),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool compact) {
    final back = Navigator.canPop(context);
    return SizedBox(
      height: compact ? 48 : 62,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: back ? 6 : 16),
        child: Row(
          children: [
            if (back)
              const BackButton()
            else ...[
              const Icon(
                Icons.view_in_ar_rounded,
                size: 25,
                color: Color(0xff6cedda),
              ),
              const SizedBox(width: 10),
            ],
            const Expanded(
              child: Text(
                'Idea gallery',
                maxLines: 1,
                style: TextStyle(
                  color: _white,
                  fontSize: 20,
                  letterSpacing: -.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            IconButton(
              tooltip: _stats ? 'Hide performance' : 'Show performance',
              icon: const Icon(Icons.speed_rounded),
              color: _stats ? _idea.accent : _mist,
              onPressed: () => setState(() => _stats = !_stats),
            ),
            IconButton(
              tooltip: 'Previous idea',
              icon: const Icon(Icons.chevron_left_rounded),
              onPressed: () => _choose(_index - 1),
            ),
            Text(
              '${_number(_index + 1)} / ${_number(galleryOrder.length)}',
              style: const TextStyle(
                fontSize: 13,
                fontFeatures: [FontFeature.tabularFigures()],
                color: _mist,
              ),
            ),
            IconButton(
              tooltip: 'Next idea',
              icon: const Icon(Icons.chevron_right_rounded),
              onPressed: () => _choose(_index + 1),
            ),
          ],
        ),
      ),
    );
  }

  String _number(int index) => index.toString().padLeft(2, '0');

  Widget _selector(double w, double height, double margin) {
    final width = math.max(
      w < 490 ? 105.0 : 126.0,
      (w - 2 * margin - 8 * (galleryOrder.length - 1)) / galleryOrder.length,
    );
    return SizedBox(
      height: height + 24,
      child: SingleChildScrollView(
        controller: _strip,
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: margin, vertical: 12),
        child: Row(
          children: [
            for (final (i, idea) in galleryOrder.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Semantics(
                key: _tiles[i],
                selected: i == _index,
                button: true,
                child: Material(
                  clipBehavior: Clip.antiAlias,
                  color: i == _index ? const Color(0xff1b293d) : _panel,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: i == _index ? idea.accent : _line,
                      width: i == _index ? 2 : 1,
                    ),
                  ),
                  child: InkWell(
                    onTap: () => _choose(i),
                    child: SizedBox(
                      width: width,
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRect(
                              child: OverflowBox(
                                minWidth: width * galleryOrder.length,
                                maxWidth: width * galleryOrder.length,
                                alignment: Alignment(
                                  2 * i / (galleryOrder.length - 1) - 1,
                                  0,
                                ),
                                child: Image.asset(
                                  'assets/ideas.png',
                                  fit: BoxFit.fill,
                                  width: width * galleryOrder.length,
                                  height: height - 28,
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            height: 28,
                            child: Center(
                              child: Text(
                                idea.title,
                                maxLines: 1,
                                style: TextStyle(
                                  color: i == _index ? idea.accent : _mist,
                                  fontSize: width < 120 ? 11.5 : 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _stage() => LayoutBuilder(
        builder: (_, box) {
          final view = Projection(box.biggest, _scene);
          final error = _errors[_idea.subject];
          final scene = _scene;
          final ready =
              _isTemple ? _volume != null : _models.containsKey(_idea.subject);
          final hint = switch (_idea) {
            Idea.shadows when _tool == _Tool.light => scene.lampCount > 1
                ? 'Drag to move light ${scene.activeLamp + 1}'
                : scene.lampCount == 0
                    ? 'Tap to add a light'
                    : 'Drag to move the light',
            Idea.shadows when _tool == _Tool.cut =>
              'Tap to cut · Drag to rotate',
            Idea.shadows when _tool == _Tool.material =>
              'Tap to pick · Drag to rotate',
            Idea.carve => 'Tap to carve · Drag to rotate',
            Idea.jelly when _bendTool => 'Pull sideways · Tap to ripple',
            _ => 'Drag to rotate and tilt',
          };
          return ClipRRect(
            borderRadius: BorderRadius.circular(_expanded ? 0 : 18),
            child: ColoredBox(
              color: _panel,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (ready)
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanUpdate: (d) => _drag(d, view, box.biggest),
                      onPanEnd: (_) => scene.pulling = false,
                      onPanCancel: () => scene.pulling = false,
                      onTapUp: (d) => _tap(
                        _crt.mapPoint(d.localPosition, box.biggest),
                        view,
                      ),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          painter: _crt.wrap(
                            _Frame(
                              scene,
                              _frames,
                              _models[_idea.subject],
                              _volume,
                              () => _repair,
                            ),
                          ),
                        ),
                      ),
                    )
                  else if (error == null)
                    const Center(child: CircularProgressIndicator()),
                  if (error != null)
                    Center(
                      child: FilledButton(
                        onPressed: () {
                          unawaited(_load(_idea.subject));
                          _changed();
                        },
                        child: Text('Reload ${_idea.title}'),
                      ),
                    ),
                  if (box.maxWidth >= 305)
                    Positioned(
                      top: 10,
                      left: 12,
                      child: _glass(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.layers_outlined,
                              size: 16,
                              color: _idea.accent,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${_idea.subject.layers} layers',
                              style: const TextStyle(
                                color: _white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    top: 7,
                    right: 8,
                    child: _glass(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CrtControls(filter: _crt, compact: true),
                          _icon(
                            scene.playing ? 'Pause' : 'Play',
                            scene.playing
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            _play,
                          ),
                          _icon('Reset view', Icons.replay_rounded, _reset),
                        ],
                      ),
                      pad: false,
                    ),
                  ),
                  if (ready && box.maxWidth > 245 && box.maxHeight > 180)
                    Positioned(
                      left: 12,
                      bottom: 12,
                      child: IgnorePointer(
                        child: _glass(
                          Text(
                            hint,
                            style: const TextStyle(
                              fontSize: 12,
                              color: _white,
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (ready && _stats)
                    Positioned(
                      top: 46,
                      left: 12,
                      child: StageStats(
                        scene: scene,
                        frames: _frames,
                        lanterns: _volume?.lanterns ?? 0,
                        volume: _isTemple ? _volume : null,
                      ),
                    ),
                  Positioned(
                    bottom: 8,
                    right: 8,
                    child: _glass(
                      _icon(
                        _expanded ? 'Exit full screen' : 'Full screen',
                        _expanded
                            ? Icons.fullscreen_exit_rounded
                            : Icons.fullscreen_rounded,
                        () => setState(() => _expanded = !_expanded),
                      ),
                      pad: false,
                    ),
                  ),
                  if (ready && _isTemple && _editing)
                    const Positioned(
                      bottom: 0,
                      left: 0,
                      right: 0,
                      child: LinearProgressIndicator(),
                    ),
                ],
              ),
            ),
          );
        },
      );

  Widget _glass(Widget child, {bool pad = true}) => DecoratedBox(
        decoration: BoxDecoration(
          color: const Color(0xbc07101f),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: pad
              ? const EdgeInsets.symmetric(vertical: 7, horizontal: 11)
              : EdgeInsets.zero,
          child: child,
        ),
      );

  Widget _icon(String label, IconData icon, VoidCallback action) => IconButton(
        tooltip: label,
        iconSize: 21,
        color: _white,
        constraints: const BoxConstraints.tightFor(width: 40, height: 40),
        visualDensity: VisualDensity.compact,
        icon: Icon(icon),
        onPressed: action,
      );

  String get _caption {
    if (!_isTemple) return _idea.caption;
    if (_tool == _Tool.material) {
      if (widget.showReflections && _scene.pbr && !_scene.inspectingMaterial) {
        return 'Toggle Trace reflections to compare the gold inlays. '
            'Choose Cut to open a pillar.';
      }
      return 'Tap a surface to edit its finish across all 40 layers. '
          'Turn PBR off to compare the same view.';
    }
    if (_tool == _Tool.cut && _canCycleCuts) {
      return 'Tap to cut while the lights move. Cycle cuts opens and '
          'repairs four small holes, one change every 60 ticks.';
    }
    if (_tool == _Tool.cut && _scene.pbr) {
      return 'Tap a pillar or choose Try a cut. '
          'Toggle Trace reflections to compare the floor.';
    }
    return switch (_local.mode) {
      null => _idea.caption,
      LightMode.full =>
        'Rebuild every local shadow and upload the full map each tick.',
      LightMode.uncached =>
        'Trace fresh shadows for moved lights and update affected tiles.',
      _ => 'Reuse shadows when lights revisit a cell. A cut only '
          'invalidates nearby lights.',
    };
  }

  Widget _panelBody() {
    final scene = _scene;
    final idea = _idea;
    final cuts = scene.cuts.isNotEmpty;
    final inspecting = _isTemple && _tool == _Tool.material;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                inspecting ? 'Stack materials' : idea.title,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -.55,
                  color: _white,
                ),
              ),
            ),
            _icon('How it works', Icons.info_outline_rounded, _details),
          ],
        ),
        Text(
          _caption,
          style: const TextStyle(color: _mist, height: 1.35, fontSize: 13),
        ),
        const SizedBox(height: 8),
        if (_isTemple) ...[
          Row(
            children: [
              for (final (tool, icon, label) in [
                (_Tool.light, Icons.light_mode_outlined, 'Light'),
                (_Tool.orbit, Icons.threed_rotation, 'Orbit'),
                (_Tool.cut, Icons.content_cut, 'Cut'),
                (_Tool.material, Icons.bubble_chart_outlined, 'Material'),
              ]) ...[
                if (tool != _Tool.light) const SizedBox(width: 6),
                Expanded(
                  child: _button(
                    label,
                    icon,
                    () => setState(() {
                      _tool = tool;
                      if (tool == _Tool.material) {
                        scene.pbr = true;
                      } else {
                        scene.materialView = MaterialView.lit;
                      }
                    }),
                    active: tool == _tool,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          if (_tool == _Tool.light)
            LightControls(
              scene: scene,
              local: _local,
              onChange: _changed,
              onMap: _editing || _volume == null ? null : _changeMap,
            ),
          if (inspecting) MaterialControls(scene: scene, onChange: _changed),
        ],
        if (idea == Idea.jelly)
          Row(
            children: [
              Expanded(
                child: _button(
                  'Bend',
                  Icons.waves_rounded,
                  () => setState(() => _bendTool = true),
                  active: _bendTool,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _button(
                  'Orbit',
                  Icons.threed_rotation,
                  () => setState(() => _bendTool = false),
                  active: !_bendTool,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _button('Ripple', Icons.touch_app_outlined, _ripple),
              ),
            ],
          ),
        if (scene.scrubs)
          ValueListenableBuilder(
            valueListenable: _frames,
            builder: (_, __, ___) => _slider(true),
          )
        else if (!inspecting && (!_isTemple || scene.lampCount > 0))
          _slider(true),
        if (!inspecting && (!_isTemple || _tool != _Tool.light)) _slider(false),
        if (idea == Idea.watch)
          Row(
            children: [
              const Text('Beacon', style: TextStyle(fontSize: 13)),
              const Spacer(),
              LampColourButton(lamp: scene.lamps.first, onChange: _changed),
            ],
          ),
        if (_isTemple) ...[
          Wrap(
            spacing: 8,
            children: [
              if (_tool == _Tool.cut && _canCycleCuts)
                _check(
                  'Cycle cuts',
                  _cycleStart != null,
                  (value) {
                    _cycleStart = value ? _volume!.movingTick + 1 : null;
                    if (value) _cycleBase = List.of(scene.cuts);
                  },
                ),
              if (scene.lampCount > 0)
                _check(
                  _local.count > 0 ? 'Live shadows' : 'Shadows',
                  scene.shadows,
                  (v) => scene.shadows = v,
                ),
              if (_local.mode != null)
                _check(
                  'Sources',
                  scene.showSources,
                  (v) => scene.showSources = v,
                ),
              if (_tool == _Tool.cut && scene.pbr)
                _check(
                  'Trace reflections',
                  scene.traceReflections,
                  (v) => scene.traceReflections = v,
                ),
              _check(
                'Ambient occlusion',
                scene.occlusion,
                (v) => scene.occlusion = v,
              ),
            ],
          ),
          if (!inspecting)
            Row(
              children: [
                Expanded(
                  child: _button(
                    'Try a cut',
                    Icons.auto_fix_high_rounded,
                    _editing ? null : _demoCut,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _button(
                    'Undo',
                    Icons.undo_rounded,
                    cuts && !_editing ? _undo : null,
                  ),
                ),
              ],
            ),
        ] else if (idea == Idea.carve)
          Row(
            children: [
              Expanded(
                child: _button(
                  'Undo',
                  Icons.undo_rounded,
                  cuts && _repair == 1 ? _undo : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _button(
                  'Repair',
                  Icons.healing_rounded,
                  cuts && _repair == 1
                      ? () {
                          _repair = .999;
                          _changed();
                        }
                      : null,
                ),
              ),
            ],
          )
        else if (idea == Idea.anatomy || idea == Idea.scan)
          Wrap(
            spacing: 16,
            runSpacing: 3,
            children: [
              for (final (color, label) in [
                (0xfffff0c3, 'Bone'),
                (0xffff466f, 'Heart'),
                (0xffefa6a2, 'Lungs'),
                (0xffc990fa, 'Organs'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.circle, size: 9, color: Color(color)),
                    const SizedBox(width: 5),
                    Text(
                      label,
                      style: const TextStyle(color: _mist, fontSize: 12),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }

  Widget _button(
    String text,
    IconData icon,
    VoidCallback? action, {
    bool active = false,
  }) =>
      SizedBox(
        height: 38,
        child: TextButton(
          onPressed: action,
          style: TextButton.styleFrom(
            backgroundColor: active ? _idea.accent : const Color(0xff1b2a40),
            foregroundColor: active ? _ink : _white,
            disabledForegroundColor: const Color(0xff6f829b),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 17),
                const SizedBox(width: 6),
                Text(
                  text,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Widget _check(String label, bool checked, ValueChanged<bool> update) =>
      InkWell(
        onTap: () => setState(() => update(!checked)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Checkbox(
              visualDensity: VisualDensity.compact,
              value: checked,
              onChanged: (v) => setState(() => update(v!)),
            ),
            Text(label, style: const TextStyle(color: _mist, fontSize: 13)),
          ],
        ),
      );

  Widget _slider(bool first) {
    final scene = _scene;
    final value = first ? scene.a : scene.b;
    final label = first ? _idea.first : _idea.second;
    final number = switch (_idea) {
      Idea.shadows => '${(first ? scene.lampZ : scene.brush).round()} px',
      Idea.carve => first
          ? '${(4 + 13 * value).round()} px'
          : '${(.32 + value * 1.68).toStringAsFixed(1)}×',
      _ => '${(value * 100).round()}%',
    };
    return SizedBox(
      height: 39,
      child: Row(
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: const TextStyle(color: _white, fontSize: 13),
            ),
          ),
          Expanded(
            child: Slider(
              value: value,
              semanticFormatterCallback: (_) => '$label $number',
              onChanged: (v) {
                if (first) {
                  scene.a = v;
                  if (scene.scrubs) scene.playing = false;
                } else {
                  scene.b = v;
                }
                _changed();
              },
            ),
          ),
          SizedBox(
            width: 48,
            child: Text(
              number,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                color: _idea.accent,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _details() => showModalBottomSheet<void>(
        context: context,
        backgroundColor: _panel,
        showDragHandle: true,
        useSafeArea: true,
        builder: (_) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 30),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _idea.title,
                  style: TextStyle(
                    color: _idea.accent,
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  _idea.detail,
                  style: const TextStyle(
                    color: _white,
                    fontSize: 16,
                    height: 1.5,
                  ),
                ),
                if (_isTemple)
                  const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Text(
                      'In Material, tap a surface to pick the finish visible '
                      'at that depth. Roughness spreads the highlight. '
                      'Metallic tints reflections and reduces diffuse light. '
                      'Emission makes the surface glow without lighting its '
                      'neighbours. Use the Lit menu to inspect each map. '
                      'Only the live lamps produce moving highlights. '
                      'Local maps store diffuse light.\n\n'
                      'Polish gold clears the layer override and lowers '
                      'gold roughness. Choose Metallic in the Lit menu to '
                      'see the metal areas in white. Return to Lit and '
                      'turn off Trace reflections to compare '
                      'the same view with environment lighting alone. '
                      'Choose Cut, then Try a cut to open the left pillar. '
                      'Watch the tiles in front as you press Undo. '
                      'Press Play to return all live lamps to orbit.\n\n'
                      'Use + or − to change the live count. Choose a number '
                      'to move or tint one light. Baked lights stay fixed '
                      'and cost a single texture sample per visible point. '
                      'Changing the baked count or cutting stone rebuilds '
                      'their lighting.\n\n'
                      'Full rebuilds the entire map each tick. Trace only '
                      'retraces local lamps that move. Cached also reuses '
                      'shadows at previously visited cells. All three follow '
                      'the same loops. A cut invalidates nearby shadows. '
                      'Use Cycle cuts to repeat the four small holes used '
                      'in the benchmark. Choose All '
                      'every tick to move every lamp on every update. '
                      'The speedometer shows update rate, model texture '
                      'memory and raster time when available.',
                      style: TextStyle(color: _mist, height: 1.4),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
}

class _Frame extends CustomPainter {
  _Frame(this.scene, Listenable clock, this.model, this.volume, this.repair)
      : super(repaint: clock);
  final Scene scene;
  final IdeaRenderer? model;
  final LightVolume? volume;
  final double Function() repair;

  @override
  void paint(Canvas canvas, Size size) => paintStage(
        canvas,
        size,
        scene,
        renderer: model,
        volume: volume,
        repair: repair(),
      );

  @override
  bool shouldRepaint(_Frame oldDelegate) => true;
}
