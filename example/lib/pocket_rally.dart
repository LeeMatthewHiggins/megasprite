import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:megasprite_example/pocket_rally/art.dart';
import 'package:megasprite_example/pocket_rally/course.dart';
import 'package:megasprite_example/pocket_rally/models.dart';
import 'package:megasprite_example/pocket_rally/race.dart';

part 'pocket_rally/garage.dart';

/// Run the standalone tabletop racer.
void main() => runApp(
      MaterialApp(
        title: 'Pocket Rally',
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(),
        home: const PocketRally(),
      ),
    );

const _ink = Color(0xff111e31);
const _gold = Color(0xffffd23e);
const _paper = Color(0xfffff9e8);

enum _Phase { garage, lights, racing, paused, finished }

enum _Action { left, right, brake, gas, drift }

/// A three-lap miniature race for keyboard and multi-touch controls.
class PocketRally extends StatefulWidget {
  /// The gallery owns navigation. Render resources belong to this page.
  const PocketRally({super.key});

  @override
  State<PocketRally> createState() => _PocketRallyState();
}

class _PocketRallyState extends State<PocketRally>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _focus = FocusNode(debugLabel: 'Pocket Rally');
  final _keys = <LogicalKeyboardKey>{};
  final _touches = <int, _Action>{};
  final _frame = ValueNotifier(0);
  late final Ticker _ticker;
  var _phase = _Phase.garage;
  var _view = RallyView(Race(Course.breakfast));
  RallyArt? _art;
  Object? _error;
  Duration? _last;
  bool _loading = true;
  bool _touch = defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;
  double _lights = 0;
  Race get _race => _view.race;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _ticker = createTicker(_tick);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final art = await RallyArt.load(_race.course);
      if (!mounted) {
        art.dispose();
        return;
      }
      setState(() {
        _art = art;
        _loading = false;
      });
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _newRace({Course? course, int? model}) {
    _view = RallyView(
      Race(course ?? _race.course, playerModel: model ?? _race.player.model),
    )..night = _view.night;
    _frame.value++;
    _focus.requestFocus();
  }

  Future<void> _track() async {
    if (_loading) return;
    setState(() => _loading = true);
    final course = _race.course.desk ? Course.breakfast : Course.studio;
    try {
      await _art!.setTable(course);
      if (!mounted) return;
      _newRace(course: course);
      setState(() => _loading = false);
    } on Object catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _cycle(int delta) {
    if (_loading) return;
    setState(() => _newRace(model: (_race.player.model + delta) % 4));
  }

  void _night() {
    setState(() => _view.night = !_view.night);
    _frame.value++;
    _focus.requestFocus();
  }

  void _start() {
    if (_loading) return;
    if (_ticker.isActive) _ticker.stop();
    _newRace();
    _last = null;
    _lights = 2.55;
    setState(() => _phase = _Phase.lights);
    unawaited(_ticker.start());
  }

  void _release() {
    _keys.clear();
    _touches.clear();
    _last = null;
  }

  void _pause() {
    if (_phase == _Phase.paused) {
      _focus.requestFocus();
      setState(() => _phase = _lights > 0 ? _Phase.lights : _Phase.racing);
      unawaited(_ticker.start());
    } else if (_phase == _Phase.racing || _phase == _Phase.lights) {
      _release();
      _ticker.stop();
      setState(() => _phase = _Phase.paused);
    }
  }

  void _garage() {
    if (_ticker.isActive) _ticker.stop();
    _release();
    _newRace();
    setState(() => _phase = _Phase.garage);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) return;
    _release();
    if (_phase == _Phase.racing || _phase == _Phase.lights) _pause();
  }

  bool _held(
    _Action action,
    LogicalKeyboardKey key, [
    LogicalKeyboardKey? alt,
  ]) =>
      _keys.contains(key) ||
      _keys.contains(alt) ||
      _touches.containsValue(action);

  void _tick(Duration now) {
    final dt = ((now - (_last ?? now)).inMicroseconds / 1e6).clamp(0.0, .1);
    _last = now;
    if (_phase == _Phase.lights) {
      _lights -= dt;
      if (_lights <= 0) {
        _view.grid = false;
        setState(() => _phase = _Phase.racing);
      }
    } else if (_phase == _Phase.racing) {
      final gas = _held(
        _Action.gas,
        LogicalKeyboardKey.keyW,
        LogicalKeyboardKey.arrowUp,
      );
      final brake = _held(
        _Action.brake,
        LogicalKeyboardKey.keyS,
        LogicalKeyboardKey.arrowDown,
      );
      final left = _held(
        _Action.left,
        LogicalKeyboardKey.keyA,
        LogicalKeyboardKey.arrowLeft,
      );
      final right = _held(
        _Action.right,
        LogicalKeyboardKey.keyD,
        LogicalKeyboardKey.arrowRight,
      );
      _view.advance(
        dt,
        DriveInput(
          steer: left == right
              ? 0
              : left
                  ? -1
                  : 1,
          throttle: brake
              ? -1
              : gas
                  ? 1
                  : 0,
          handbrake: _held(_Action.drift, LogicalKeyboardKey.space),
        ),
      );
      if (_race.finished) {
        _release();
        _ticker.stop();
        setState(() => _phase = _Phase.finished);
      }
    }
    _frame.value++;
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyUpEvent) {
      _keys.remove(key);
      return KeyEventResult.ignored;
    }
    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.keyL) {
        _night();
      } else if (key == LogicalKeyboardKey.escape ||
          key == LogicalKeyboardKey.keyP) {
        if (_phase == _Phase.garage) return KeyEventResult.ignored;
        if (_phase == _Phase.finished) {
          _garage();
        } else {
          _pause();
        }
      } else if (_phase == _Phase.garage &&
          (key == LogicalKeyboardKey.arrowLeft ||
              key == LogicalKeyboardKey.arrowRight)) {
        _cycle(key == LogicalKeyboardKey.arrowLeft ? -1 : 1);
      } else if (_phase == _Phase.garage && key == LogicalKeyboardKey.keyT) {
        unawaited(_track());
      } else if (key == LogicalKeyboardKey.enter ||
          (key == LogicalKeyboardKey.space && _phase == _Phase.garage)) {
        if (_phase == _Phase.paused) {
          _pause();
        } else if (_phase == _Phase.garage || _phase == _Phase.finished) {
          _start();
        }
      } else if (key == LogicalKeyboardKey.keyR && _phase == _Phase.racing) {
        _race.recover();
      } else if (_driveKeys.contains(key)) {
        if (_phase == _Phase.garage &&
            (key == LogicalKeyboardKey.keyW ||
                key == LogicalKeyboardKey.arrowUp)) {
          _start();
        }
        _keys.add(key);
      } else {
        return KeyEventResult.ignored;
      }
    }
    return KeyEventResult.handled;
  }

  static final _driveKeys = {
    LogicalKeyboardKey.keyW,
    LogicalKeyboardKey.keyS,
    LogicalKeyboardKey.keyA,
    LogicalKeyboardKey.keyD,
    LogicalKeyboardKey.arrowUp,
    LogicalKeyboardKey.arrowDown,
    LogicalKeyboardKey.arrowLeft,
    LogicalKeyboardKey.arrowRight,
    LogicalKeyboardKey.space,
  };

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker.dispose();
    _frame.dispose();
    _focus.dispose();
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final art = _art;
    if (_error != null) {
      return Scaffold(
        body: Center(child: Text('Could not load the circuit. $_error')),
      );
    }
    if (art == null) {
      return const Scaffold(
        backgroundColor: _ink,
        body: Center(child: CircularProgressIndicator(color: _gold)),
      );
    }
    final garage = _phase == _Phase.garage;
    return Scaffold(
      backgroundColor: _ink,
      body: Focus(
        autofocus: true,
        focusNode: _focus,
        onKeyEvent: _key,
        onFocusChange: (focused) {
          if (!focused) _release();
        },
        child: Listener(
          onPointerDown: (e) {
            if (e.kind == ui.PointerDeviceKind.touch && !_touch) {
              setState(() => _touch = true);
            }
            _focus.requestFocus();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onPanUpdate: garage
                    ? (event) {
                        _view.orbit(event.delta);
                        _frame.value++;
                      }
                    : null,
                child: RepaintBoundary(
                  child: CustomPaint(painter: _Field(art, _view, _frame)),
                ),
              ),
              if (garage)
                const IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0x38111c2d),
                          Color(0x00111c2d),
                          Color(0x00111c2d),
                          Color(0x8c111726),
                        ],
                        stops: [
                          0,
                          .23,
                          .63,
                          1,
                        ],
                      ),
                    ),
                  ),
                ),
              SafeArea(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final compact = box.maxWidth < 640 || box.maxHeight < 520;
                    final inset = compact ? 12.0 : 26.0;
                    return Stack(
                      children: [
                        if (garage) ...[
                          Positioned(
                            left: inset,
                            top: inset,
                            child: _Logo(small: compact),
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: _Garage(
                              view: _view,
                              onCycle: _cycle,
                              onTrack: _track,
                              onRace: _start,
                              busy: _loading,
                              touch: _touch,
                            ),
                          ),
                        ] else ...[
                          Positioned(
                            top: inset,
                            left: inset,
                            child: ValueListenableBuilder<int>(
                              valueListenable: _frame,
                              builder: (_, __, ___) =>
                                  _Readout(_race, small: compact),
                            ),
                          ),
                          if (_phase == _Phase.lights ||
                              _phase == _Phase.racing)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: ValueListenableBuilder<int>(
                                  valueListenable: _frame,
                                  builder: (_, __, ___) => _signals(compact),
                                ),
                              ),
                            ),
                          if (_touch) _pads(compact),
                        ],
                        Positioned(
                          right: inset,
                          top: inset,
                          child: Row(
                            children: [
                              if (garage && Navigator.canPop(context))
                                _circle(
                                  Icons.close_rounded,
                                  'Gallery',
                                  () => Navigator.pop(context),
                                ),
                              _circle(
                                _view.night
                                    ? Icons.light_mode_rounded
                                    : Icons.dark_mode_rounded,
                                _view.night ? 'Day mode' : 'Night mode',
                                _night,
                              ),
                              if (garage)
                                _circle(
                                  Icons.question_mark_rounded,
                                  'Controls',
                                  _help,
                                )
                              else ...[
                                if (!compact || _touch)
                                  _circle(Icons.restore_rounded, 'Recover', () {
                                    if (_phase == _Phase.racing) {
                                      _race.recover();
                                    }
                                  }),
                                _circle(Icons.pause_rounded, 'Pause', _pause),
                              ],
                            ],
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
              if (_phase == _Phase.paused || _phase == _Phase.finished)
                _results(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _signals(bool compact) {
    final go = _phase == _Phase.racing;
    final count = (_lights / .85).ceil().clamp(1, 3);
    return Stack(
      children: [
        if (!go || _race.elapsed < .65)
          Align(
            alignment: const Alignment(0, -.5),
            child: _panel(
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                child: Text(
                  go ? 'GO!' : '$count',
                  style: _type(
                    44,
                    color: go ? const Color(0xff64ebc8) : _gold,
                    slant: true,
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          right: 17,
          bottom: _touch ? 98 : 16,
          child: _panel(
            Padding(
              padding: const EdgeInsets.all(8),
              child: CustomPaint(
                size: compact ? const Size(90, 59) : const Size(144, 95),
                painter: _Map(_race),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _pads(bool compact) {
    Widget pad(_Action action, IconData icon) {
      final d = compact ? 54.0 : 68.0;
      return Listener(
        onPointerDown: (e) => _touches[e.pointer] = action,
        onPointerCancel: (e) => _touches.remove(e.pointer),
        onPointerUp: (e) => _touches.remove(e.pointer),
        child: Container(
          width: d,
          height: d,
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: action == _Action.gas ? _gold : const Color(0xcd142033),
            shape: BoxShape.circle,
            border: Border.all(color: _paper, width: 1.5),
          ),
          child: Icon(
            icon,
            size: 32,
            color: action == _Action.gas ? _ink : _paper,
          ),
        ),
      );
    }

    return Positioned(
      left: 6,
      right: 6,
      bottom: 12,
      child: Row(
        children: [
          pad(_Action.left, Icons.arrow_back_rounded),
          pad(_Action.right, Icons.arrow_forward_rounded),
          const Spacer(),
          pad(_Action.drift, Icons.gesture_rounded),
          pad(_Action.brake, Icons.arrow_downward_rounded),
          pad(_Action.gas, Icons.arrow_upward_rounded),
        ],
      ),
    );
  }

  Future<void> _help() async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _ink,
        title: Text(
          'HOW TO RACE',
          style: _type(23, slant: true, color: _gold),
        ),
        content: const SingleChildScrollView(
          child: Text(
            'Follow the chevrons for three laps. Keep the tyres on the road '
            'and watch for spills.\n\n'
            'W / ↑   Accelerate\nS / ↓   Brake or reverse\n'
            'A D / ← →   Steer\nSpace   Handbrake\n'
            'R   Return to track\nP / Esc   Pause\nL   Day or night\n\n'
            'Drag the table on the grid to orbit and tilt the camera. '
            'Use ← → to choose a car, T to switch tables and '
            'Enter to race. On touchscreens hold the steering and pedal '
            'buttons together.',
            style: TextStyle(color: _paper, height: 1.45),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Got it', style: _type(16, color: _gold)),
          ),
        ],
      ),
    );
    if (mounted) _focus.requestFocus();
  }

  Widget _results() {
    final finish = _phase == _Phase.finished;
    return ColoredBox(
      color: const Color(0x9905101c),
      child: Center(
        child: SingleChildScrollView(
          child: _panel(
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 34),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    finish ? 'FINISH  •  ${_race.place} / 4' : 'PAUSED',
                    style: _type(32, slant: true, color: _gold),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_race.course.title}   ${_time(_race.elapsed)}',
                    style: _type(16),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _gold,
                      foregroundColor: _ink,
                    ),
                    onPressed: finish ? _start : _pause,
                    child: Text(finish ? 'Race again' : 'Resume'),
                  ),
                  if (!finish)
                    TextButton(
                      onPressed: _start,
                      child: const Text(
                        'Restart race',
                        style: TextStyle(color: _paper),
                      ),
                    ),
                  TextButton(
                    onPressed: _garage,
                    child: const Text(
                      'Back to grid',
                      style: TextStyle(color: _paper),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends CustomPainter {
  _Field(this.art, this.view, ValueNotifier<int> frame) : super(repaint: frame);
  final RallyArt art;
  final RallyView view;
  @override
  void paint(Canvas c, Size size) => art.paint(c, size, view);
  @override
  bool shouldRepaint(_Field oldDelegate) =>
      view != oldDelegate.view || art != oldDelegate.art;
}
