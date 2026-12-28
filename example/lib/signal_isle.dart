import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:megasprite_example/signal/camera.dart';
import 'package:megasprite_example/signal/island.dart';
import 'package:megasprite_example/signal/lighting.dart';
import 'package:megasprite_example/signal/mission.dart';
import 'package:megasprite_example/signal/models.dart';
import 'package:megasprite_example/signal/terrain.dart';

part 'signal/field.dart';
part 'signal/hud.dart';

/// Standalone entry point for the squad tactics example.
void main() => runApp(
      MaterialApp(
        title: 'Signal Isle',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: const SignalIsle(),
      ),
    );

/// Lead four scouts across a tropical island to silence two transmitters.
class SignalIsle extends StatefulWidget {
  /// Play in the example gallery or as a standalone game.
  const SignalIsle({super.key});

  @override
  State<SignalIsle> createState() => _SignalIsleState();
}

class _SignalIsleState extends State<SignalIsle>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _keyboard = FocusNode(debugLabel: 'Signal Isle');
  final _frame = ValueNotifier(0);
  final _restoreMenu = kIsWeb && BrowserContextMenu.enabled;
  late final Ticker _ticker;
  Duration? _last;
  late Mission _game;
  Terrain? _terrain;
  _Scenery? _scenery;
  FieldModels? _models;
  CombatLighting? _lighting;
  CombatLightMode _lightMode = CombatLightMode.shadows;
  Object? _error;
  bool _paused = false;
  bool _grenade = false;
  bool _overview = false;
  int? _pointer;
  bool _held = false;
  bool _dragging = false;
  bool _orbiting = false;
  Offset _anchor = Offset.zero;
  Offset? _hover;
  Offset? _pan;
  double _zoom = 1;
  final _rotation = ValueNotifier<double>(0);
  double _turnFrom = 0;
  double _turnTo = 0;
  double _turnProgress = 1;
  double _warningUntil = 0;
  double _lightHintUntil = 0;
  Size _area = Size.zero;
  static const _middle = Offset(Island.width / 2, Island.height / 2);
  static final _turnKeys = {
    LogicalKeyboardKey.keyQ: -1,
    LogicalKeyboardKey.keyE: 1,
    LogicalKeyboardKey.keyN: 0,
  };

  bool get _finished => _game.won || _game.lost;
  bool get _blocked => _models == null || _paused || _finished;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick);
    if (_restoreMenu) unawaited(BrowserContextMenu.disableContextMenu());
    unawaited(_load());
  }

  Future<void> _load() async {
    FieldModels? models;
    Terrain? terrain;
    try {
      final island = await Island.load();
      if (!mounted) return;
      _game = Mission(island);
      models = await FieldModels.load();
      if (!mounted) return models.dispose();
      terrain = await Terrain.load(models, island);
      if (!mounted) {
        terrain.dispose();
        return models.dispose();
      }
      final lights = await CombatLighting.load(models, terrain);
      if (!mounted) {
        lights.dispose();
        terrain.dispose();
        return models.dispose();
      }
      _lighting = lights;
      _terrain = terrain;
      _scenery = _Scenery(terrain);
      setState(() => _models = models);
      unawaited(_ticker.start());
    } on Object catch (error) {
      _lighting?.dispose();
      _lighting = null;
      terrain?.dispose();
      models?.dispose();
      _terrain = null;
      if (mounted) setState(() => _error = error);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (_restoreMenu) unawaited(BrowserContextMenu.enableContextMenu());
    _keyboard.dispose();
    _ticker.dispose();
    _frame.dispose();
    _rotation.dispose();
    _scenery?.dispose();
    _lighting?.dispose();
    _terrain?.dispose();
    _models?.dispose();
    _terrain = null;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && !_blocked) _pause();
  }

  void _tick(Duration now) {
    final dt = (now - (_last ?? now)).inMicroseconds / 1e6;
    _last = now;
    if (_blocked) return;
    final before = _hudState;
    if (_turnProgress < 1) {
      _turnProgress = math.min(1, _turnProgress + dt / .28);
      _rotation.value = ui.lerpDouble(
        _turnFrom,
        _turnTo,
        Curves.easeInOut.transform(_turnProgress),
      )!;
    }
    _game.step(math.min(dt, .1));
    if (_held && _hover != null) _game.fireAt(_aimAt(_hover!));
    if (_hudState != before) setState(() {});
    _frame.value++;
  }

  // Rebuild the control strip only when its contents change.
  Object get _hudState => (
        _game.started,
        _game.elapsed.floor(),
        _game.destroyed,
        _game.selected,
        _game.squad[0].hp,
        _game.squad[1].hp,
        _game.squad[2].hp,
        _game.squad[3].hp,
        _finished,
        _warningUntil > _game.time,
        _lightHintUntil > _game.time,
      );

  void _release() {
    _held = false;
    _dragging = false;
    _orbiting = false;
    _pointer = null;
    _game.ceaseFire();
  }

  void _pause() {
    _release();
    setState(() {
      _paused = !_paused;
      _last = null;
    });
    _keyboard.requestFocus();
  }

  void _cycleLights() {
    const modes = CombatLightMode.values;
    setState(() {
      _lightMode = modes[(_lightMode.index + 1) % modes.length];
      if (!_paused) _lightHintUntil = _game.time + 1.4;
    });
    _keyboard.requestFocus();
  }

  void _restart() {
    _release();
    setState(() {
      _paused = _grenade = _overview = false;
      _zoom = 1;
      _rotation.value = _turnTo = 0;
      _turnProgress = 1;
      _warningUntil = 0;
      _lightHintUntil = 0;
      _game = Mission(_game.island);
      _pan = _hover = null;
      _last = null;
    });
    _keyboard.requestFocus();
  }

  Offset get _focusPoint {
    var total = Offset.zero;
    var count = 0;
    for (final s in _game.selectedSquad) {
      total += s.pos;
      count++;
    }
    return count == 0 ? _middle : total / count.toDouble();
  }

  IslandView get _view => IslandView(
        area: _area,
        focus: _pan ?? _focusPoint,
        zoom: _zoom,
        rotation: _rotation.value,
        overview: _overview,
        relief: _terrain?.relief,
      );

  // Keep repeated taps cumulative. Reset takes the shorter route to north.
  void _turn(int direction) {
    if (_overview || _orbiting) return;
    _turnFrom = _rotation.value;
    if (direction == 0) {
      _turnFrom -= (_turnFrom / (2 * math.pi)).round() * 2 * math.pi;
      _turnTo = 0;
    } else {
      _turnTo += direction * math.pi / 4;
    }
    _turnProgress = 0;
    _keyboard.requestFocus();
  }

  void _select(int? n) {
    _release();
    setState(() {
      _game.select(n);
      _pan = null;
    });
    _keyboard.requestFocus();
  }

  void _map() {
    _release();
    setState(() {
      _pan = null;
      _overview = !_overview;
    });
    _keyboard.requestFocus();
  }

  void _arm() {
    if (_game.grenades == 0) return;
    _release();
    setState(() {
      _grenade = !_grenade;
      _warningUntil = 0;
    });
    _keyboard.requestFocus();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent || _models == null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (_overlayKey(key)) return KeyEventResult.handled;
    if (_blocked) return KeyEventResult.ignored;
    const digits = [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ];
    final turn = _turnKeys[key];
    if (key == LogicalKeyboardKey.keyG) {
      _arm();
    } else if (turn != null) {
      _turn(turn);
    } else if (key == LogicalKeyboardKey.keyM) {
      _map();
    } else if (key == LogicalKeyboardKey.keyA) {
      _select(null);
    } else if (digits.contains(key)) {
      _select(digits.indexOf(key));
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  bool _overlayKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.keyL) {
      _cycleLights();
      return true;
    }
    if (_paused || _finished) {
      if (key == LogicalKeyboardKey.keyR) {
        _restart();
        return true;
      }
      if (_finished) return false;
    }
    if (key == LogicalKeyboardKey.escape && _grenade && !_paused) {
      _arm();
      return true;
    }
    if (key != LogicalKeyboardKey.escape && key != LogicalKeyboardKey.space) {
      return false;
    }
    _pause();
    return true;
  }

  void _down(PointerDownEvent e) {
    if (_blocked || _pointer != null) return;
    _keyboard.requestFocus();
    _pointer = e.pointer;
    _hover = _anchor = e.localPosition;
    _held = e.buttons & kSecondaryMouseButton != 0;
    _orbiting = !_held &&
        (e.buttons & kMiddleMouseButton != 0 ||
            HardwareKeyboard.instance.isShiftPressed);
    if (_orbiting) {
      _turnProgress = 1;
      _turnTo = _rotation.value;
    }
    if (_held) {
      if (_grenade) setState(() => _grenade = false);
      _game.fireAt(_aimAt(_anchor));
      setState(() {});
    }
  }

  void _drag(PointerMoveEvent e) {
    if (e.pointer != _pointer || _blocked) return;
    _hover = e.localPosition;
    if (_held || _overview) return;
    if (_orbiting) {
      _turnTo += e.delta.dx * .01;
      _rotation.value = _turnTo;
      return;
    }
    if (!_dragging && (e.localPosition - _anchor).distance < 7) return;
    _dragging = true;
    final view = _view;
    _pan = view.center - view.unproject(e.delta) / view.scale;
    _pan = _view.center;
  }

  void _up(PointerUpEvent e) {
    if (e.pointer != _pointer) return;
    final issue = !_held && !_dragging && !_orbiting && !_blocked;
    _release();
    if (e.kind == ui.PointerDeviceKind.touch) _hover = null;
    if (!issue) return;
    final view = _view;
    final point = view.screenToWorld(e.localPosition);
    if (!(Offset.zero & const Size(Island.width, Island.height))
        .contains(point)) {
      return;
    }
    setState(() {
      if (_grenade) {
        if (!_game.grenade(point)) {
          _warningUntil = _game.time + 1.2;
          return;
        }
        _grenade = false;
        _warningUntil = 0;
      } else {
        // The visible antenna extends above the relay's solid ground tile.
        _game.moveTo(_aimPoint(view, point));
      }
      _overview = false;
      _pan = null;
    });
  }

  Offset _aimAt(Offset screen) {
    final view = _view;
    return _aimPoint(view, view.screenToWorld(screen));
  }

  Offset _aimPoint(IslandView view, Offset point) {
    final projected = view.ground(point);
    for (final tower in _game.relays) {
      final p = projected - view.ground(tower.pos);
      if (tower.alive && p.dx.abs() <= 31 && p.dy <= 0 && p.dy >= -145) {
        return tower.pos;
      }
    }
    for (final s in _game.enemies) {
      final p = projected - view.ground(s.pos);
      if (s.alive && (p + const Offset(0, 20)).distance < 21) {
        return s.pos;
      }
    }
    return point;
  }

  void _wheel(PointerSignalEvent e) {
    if (_blocked || e is! PointerScrollEvent || _overview) return;
    final before = _view.screenToWorld(e.localPosition);
    setState(() {
      _zoom = (_zoom * math.exp(-e.scrollDelta.dy * .0017)).clamp(1, 2.6);
      final view = _view;
      _pan = view.center + before - view.screenToWorld(e.localPosition);
      if (_zoom == 1) _pan = null;
    });
  }

  Widget _loading() {
    final error = _error;
    if (error == null) {
      return const Center(child: CircularProgressIndicator(color: _amber));
    }
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _label('Could not load Signal Isle', color: _amber),
            if (error is FormatException)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: SelectableText(error.toString()),
              ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () {
                setState(() => _error = null);
                unawaited(_load());
              },
              child: const Text('Reload island'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xff115e72),
        body: SafeArea(
          child: Focus(
            focusNode: _keyboard,
            autofocus: true,
            onKeyEvent: _key,
            child: RepaintBoundary(
              key: const ValueKey('signal-isle'),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _area = constraints.biggest;
                  if (_models == null) return _loading();
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      MouseRegion(
                        cursor: SystemMouseCursors.precise,
                        onExit: (_) => _hover = null,
                        child: Listener(
                          onPointerDown: _down,
                          onPointerUp: _up,
                          onPointerMove: _drag,
                          onPointerSignal: _wheel,
                          onPointerCancel: (e) {
                            if (e.pointer == _pointer) _release();
                          },
                          onPointerHover: (e) => _hover = e.localPosition,
                          child: RepaintBoundary(
                            child: CustomPaint(painter: _Field(this)),
                          ),
                        ),
                      ),
                      ..._hud(),
                      if (_paused || _finished) _debrief(),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      );
}
