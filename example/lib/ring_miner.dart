import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dentity/dentity.dart' as ecs;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:megasprite_example/ring/art.dart';
import 'package:megasprite_example/ring/rock.dart';
import 'package:megasprite_example/ring/ship.dart';
import 'package:megasprite_example/ring/simulation.dart';

part 'ring/effects.dart';
part 'ring/hud.dart';

/// Launch this example by itself with flutter run -t lib/ring_miner.dart.
void main() => runApp(
      MaterialApp(
        title: 'Ring Miner • MegaSprite',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: const RingMiner(),
      ),
    );

const _amber = Color(0xffffaa44);
const _aqua = Color(0xff5df6ee);
const _paper = Color(0xffedfaff);
const _ink = Color(0xff080e21);
const _ores = {
  Ore.ice: _aqua,
  Ore.gold: Color(0xffffb53a),
  Ore.amethyst: Color(0xffc285ff),
};

/// Fly and cut editable sprite stacks in a ring around a glass giant.
class RingMiner extends StatefulWidget {
  /// Uses a standalone route so input capture lasts only during play.
  const RingMiner({super.key});

  @override
  State<RingMiner> createState() => _RingMinerState();
}

enum _Touch { steering, thrust, laser }

class _RingMinerState extends State<RingMiner>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _frame = ValueNotifier<int>(0);
  final _keys = <LogicalKeyboardKey>{};
  final _touches = <int, _Touch>{};
  late final Ticker _ticker;
  late RingScene _scene;
  RingFlight get _flight => _scene.flight;
  RingArt? _art;
  Object? _error;
  Duration? _previous;
  Offset? _pointer;
  Size _size = Size.zero;
  double _zoom = 1;
  int _buttons = 0;
  bool _paused = false;
  bool _touch = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  final _restoreMenu = kIsWeb && BrowserContextMenu.enabled;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    WidgetsBinding.instance.addObserver(this);
    if (_restoreMenu) unawaited(BrowserContextMenu.disableContextMenu());
    unawaited(_launch());
  }

  Future<void> _launch() async {
    _art?.dispose();
    _art = null;
    _error = null;
    _paused = false;
    _zoom = 1;
    _pointer = null;
    _scene = RingScene(RingFlight(), (_) {
      unawaited(_art!.refresh(_flight).catchError(_fail));
    });
    final flight = _flight;
    try {
      final art = await RingArt.load(flight);
      if (!mounted || flight != _flight) {
        art.dispose();
        return;
      }
      setState(() => _art = art);
      unawaited(_ticker.start());
    } on Object catch (e) {
      _fail(e);
    }
  }

  void _fail(Object error) {
    if (!mounted) return;
    _ticker.stop();
    setState(() => _error = error);
  }

  void _tick(Duration now) {
    final seconds =
        ((now - (_previous ?? now)).inMicroseconds / 1e6).clamp(0.0, .1);
    _previous = now;
    _scene.advance(seconds);
    _frame.value++;
  }

  void _resetControls() {
    _buttons = 0;
    _keys.clear();
    _touches.clear();
    _flight.release();
    _previous = null;
  }

  void _pause() {
    if (_art == null || _error != null) return;
    _resetControls();
    setState(() => _paused = !_paused);
    if (_paused) {
      _ticker.stop();
    } else {
      unawaited(_ticker.start());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _resetControls();
  }

  void _controls() {
    _flight
      ..thrust = _buttons & kPrimaryMouseButton != 0 ||
          _keys.contains(LogicalKeyboardKey.keyW) ||
          _touches.containsValue(_Touch.thrust)
      ..brake = _keys.contains(LogicalKeyboardKey.space)
      ..firing = _buttons & kSecondaryMouseButton != 0 ||
          _keys.contains(LogicalKeyboardKey.keyF) ||
          _touches.containsValue(_Touch.laser);
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.keyP) {
      if (event is KeyDownEvent) _pause();
    } else if (!_paused &&
        (key == LogicalKeyboardKey.keyW ||
            key == LogicalKeyboardKey.keyF ||
            key == LogicalKeyboardKey.space)) {
      if (event is KeyUpEvent) {
        _keys.remove(key);
      } else {
        _keys.add(key);
      }
      _controls();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _aim(Offset at) {
    _pointer = at;
    final delta = at - _size.center(Offset.zero);
    if (delta.distance > 3) {
      _flight.aim = math.atan2(delta.dy / pitch, delta.dx);
    }
  }

  void _point(PointerEvent event) {
    if (_paused) return;
    final touch = event.kind == PointerDeviceKind.touch;
    if (_touch != touch) setState(() => _touch = touch);
    final p = event.localPosition;
    if (touch) {
      if (event is PointerDownEvent) {
        _touches[event.pointer] = (p - _thrustPad(_size)).distance <= 42
            ? _Touch.thrust
            : (p - _laserPad(_size)).distance <= 42
                ? _Touch.laser
                : _Touch.steering;
      }
      if (_touches[event.pointer] == _Touch.steering) _aim(p);
      if (event is PointerUpEvent || event is PointerCancelEvent) {
        _touches.remove(event.pointer);
        if (!_touches.containsValue(_Touch.steering)) _pointer = null;
      }
    } else {
      _buttons = event.buttons;
      if (event is! PointerCancelEvent) _aim(p);
    }
    _controls();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frame.dispose();
    _art?.dispose();
    if (_restoreMenu) unawaited(BrowserContextMenu.enableContextMenu());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: _ink,
        body: SafeArea(child: _game(context)),
      );

  Widget _game(BuildContext context) {
    final art = _art;
    if (_error != null) {
      return Center(child: Text('Could not load Ring Miner\n$_error'));
    }
    if (art == null) {
      return const Center(child: CircularProgressIndicator(color: _aqua));
    }
    return Focus(
      autofocus: true,
      onKeyEvent: _key,
      onFocusChange: (hasFocus) {
        if (!hasFocus) _resetControls();
      },
      child: LayoutBuilder(
        builder: (context, box) {
          _size = box.biggest;
          return Stack(
            fit: StackFit.expand,
            children: [
              _playfield(art),
              if (_paused) _pauseMenu(context) else _pauseButton(),
            ],
          );
        },
      ),
    );
  }

  Widget _playfield(RingArt art) => MouseRegion(
        cursor: _paused ? MouseCursor.defer : SystemMouseCursors.none,
        onExit: (_) {
          _buttons = 0;
          _pointer = null;
          _controls();
        },
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _point,
          onPointerHover: _point,
          onPointerMove: _point,
          onPointerUp: _point,
          onPointerCancel: _point,
          onPointerSignal: (event) {
            if (event is PointerScrollEvent && !_paused) {
              _zoom = (_zoom *
                      math.exp(
                        -event.scrollDelta.dy * .001,
                      ))
                  .clamp(.64, 1.65);
            }
          },
          child: CustomPaint(
            painter: _FlightPainter(this, art),
          ),
        ),
      );

  Widget _pauseButton() => Positioned(
        top: 14,
        right: 14,
        child: IconButton(
          style: IconButton.styleFrom(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(
                color: Color(0x486cb2cd),
              ),
            ),
            backgroundColor: const Color(0xdd101c32),
            foregroundColor: _paper,
          ),
          tooltip: 'Pause',
          onPressed: _pause,
          icon: const Icon(Icons.pause_rounded),
        ),
      );

  Widget _pauseMenu(BuildContext context) {
    final back = Navigator.canPop(context);
    return ColoredBox(
      color: const Color(0xb8050919),
      child: Center(
        child: SingleChildScrollView(
          child: Container(
            margin: const EdgeInsets.all(18),
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: const Color(0xf90c172c),
              border: Border.all(
                color: const Color(0xff3f6d85),
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'FLIGHT PAUSED',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 21,
                    letterSpacing: 3,
                    color: _paper,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  _touch
                      ? 'Drag to aim. Hold the engine or laser pad.'
                      : 'Move to aim  •  Left click to thrust  •  '
                          'Right click to mine\n'
                          'W thrust   /   F laser   /   Space brake   /   Scroll to zoom',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: _paper,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Hold the beam through a rock to split it.\n'
                  'Ice, gold and amethyst go straight into your hold.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Color(0xff9cbad0),
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: _aqua,
                    foregroundColor: _ink,
                  ),
                  onPressed: _pause,
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Resume'),
                ),
                TextButton(
                  onPressed: () {
                    unawaited(_launch());
                    setState(() {});
                  },
                  child: const Text(
                    'Restart flight',
                    style: TextStyle(color: _paper),
                  ),
                ),
                if (back)
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text(
                      'Back to gallery',
                      style: TextStyle(color: _paper),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FlightPainter extends CustomPainter {
  _FlightPainter(this.state, this.art) : super(repaint: state._frame);

  final _RingMinerState state;
  final RingArt art;

  @override
  void paint(Canvas canvas, Size size) {
    state._scene.paint(
      canvas,
      size,
      art,
      zoom: state._zoom,
      touch: state._touch,
      pointer: state._pointer,
    );
  }

  @override
  bool shouldRepaint(_FlightPainter oldDelegate) => true;
}

/// Game and benchmark share the full scene, including the particles and HUD.
class RingScene {
  /// Notify the owner after each strike so it can refresh the edited stacks.
  RingScene(this.flight, void Function(Strike) onStrike) {
    flight
      ..onStrike = (strike) {
        _effects.hit(strike);
        onStrike(strike);
      }
      ..onCollision = _effects.collision;
  }

  /// Current simulation and controls.
  final RingFlight flight;
  final _effects = _Particles();

  /// Live particles in draw order. Expired IDs can be reused by the next puff.
  @visibleForTesting
  Iterable<int> get particleIds => _effects._motion.view;

  /// Step both the flight and the gas, exhaust and mining effects.
  void advance(double seconds) {
    flight.advance(seconds);
    _effects.advance(seconds, flight);
  }

  /// Submit a complete game frame and return its camera and draw counts.
  ({Rect view, int drawn, int lit, int centres}) paint(
    Canvas canvas,
    Size size,
    RingArt art, {
    required double zoom,
    bool touch = false,
    Offset? pointer,
    bool dynamicLights = true,
    bool shadows = true,
  }) {
    final scale =
        math.min(size.width / 625, size.height / 675).clamp(.42, 1.9) * zoom;
    final centre = size.center(Offset.zero);
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    art.sky(canvas, size, flight);
    canvas
      ..save()
      ..translate(centre.dx, centre.dy)
      ..scale(scale);
    final view = Rect.fromCenter(
      center: Offset.zero,
      width: size.width / scale,
      height: size.height / scale,
    );
    _effects.dust(canvas, flight, view);
    final stats = art.debris(
      canvas,
      flight,
      view,
      dynamicLights: dynamicLights,
      shadows: shadows,
    );
    _effects.paint(canvas, flight);
    art.ship(canvas, flight.heading);
    _beam(canvas, flight);
    canvas.restore();
    _hud(canvas, size, flight, _effects, touch, pointer);
    canvas.restore();
    return (
      view: view,
      drawn: stats.drawn,
      lit: stats.lit,
      centres: stats.centres
    );
  }
}
