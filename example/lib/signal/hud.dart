part of '../signal_isle.dart';

const _navy = Color(0xff101f30);
const _amber = Color(0xffffd24c);
const _mint = Color(0xff6bf4c5);
const _cream = Color(0xfffff5db);
const _names = ['FINN', 'BO', 'ROOK', 'KIT'];

String _clock(double seconds) {
  String pair(int n) => n.toString().padLeft(2, '0');
  return '${pair(seconds ~/ 60)}:${pair(seconds.floor() % 60)}';
}

Text _label(String s, {double size = 13, Color color = _cream}) => Text(
      s,
      maxLines: 1,
      style: TextStyle(
        fontWeight: FontWeight.w900,
        letterSpacing: .7,
        fontSize: size,
        height: 1.12,
        color: color,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
      ),
    );

BoxDecoration _plate({
  Color color = _navy,
  Color border = const Color(0xff46616a),
}) =>
    BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: border, width: 1.5),
      boxShadow: const [
        BoxShadow(color: Color(0x70122033), offset: Offset(0, 4)),
      ],
    );

Widget _button(
  String hint,
  VoidCallback? action,
  Widget child, {
  bool active = false,
}) {
  return Semantics(
    button: true,
    selected: active,
    label: hint,
    child: Tooltip(
      message: hint,
      excludeFromSemantics: true,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: action,
          borderRadius: BorderRadius.circular(9),
          child: Ink(
            decoration: _plate(
              color: active ? const Color(0xff17445a) : _navy,
              border: active ? _amber : const Color(0xff496579),
            ),
            child: child,
          ),
        ),
      ),
    ),
  );
}

extension _Controls on _SignalIsleState {
  Widget _icon(
    IconData icon,
    String hint,
    VoidCallback action, {
    bool on = false,
  }) =>
      _button(
        hint,
        action,
        SizedBox.square(
          dimension: 42,
          child: Icon(icon, color: on ? _amber : _cream, size: 24),
        ),
        active: on,
      );

  Widget _objectives(bool compact) {
    final back = _game.destroyed == 2;
    return DecoratedBox(
      decoration: _plate(),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              back ? Icons.flight_takeoff_rounded : Icons.cell_tower_rounded,
              size: compact ? 21 : 30,
              color: _amber,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _label('SIGNAL ISLE', size: compact ? 14 : 17),
                const SizedBox(height: 4),
                _label(
                  back
                      ? 'Return to the beach'
                      : 'Destroy relays  ${_game.destroyed}/2',
                  color: _amber,
                  size: compact ? 10 : 12,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _member(Soldier s, bool compact) {
    final active = _game.selected == s.index;
    final name = _names[s.index];
    final iconSize = compact ? 25.0 : 36.0;
    final hp = s.hp.clamp(0, s.maxHp) / s.maxHp;
    final health = hp > .55
        ? _mint
        : hp > .25
            ? _amber
            : const Color(0xffff7155);
    return _button(
      '$name · ${s.hp.ceil()} HP · ${s.index + 1}',
      s.alive ? () => _select(active ? null : s.index) : null,
      active: active,
      SizedBox(
        width: compact ? 46 : 66,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (s.alive)
                CustomPaint(
                  size: Size.square(iconSize),
                  painter: _Portrait(s.index),
                )
              else
                Icon(
                  Icons.close_rounded,
                  size: iconSize,
                  color: Colors.white30,
                ),
              const SizedBox(height: 3),
              _label(
                name,
                size: compact ? 9 : 11,
                color: s.alive ? _cream : Colors.white30,
              ),
              const SizedBox(height: 5),
              Row(
                children: [
                  for (var i = 0; i < 6; i++)
                    Expanded(
                      child: Container(
                        margin: const EdgeInsets.symmetric(horizontal: .65),
                        height: 4,
                        color: hp * 6 > i ? health : const Color(0xff334658),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _team(bool compact) => Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          _button(
            'Select squad · A',
            () => _select(null),
            SizedBox(
              width: compact ? 44 : 62,
              height: compact ? 59 : 74,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.groups_rounded,
                    size: compact ? 23 : 33,
                    color: _amber,
                  ),
                  _label('ALL', size: compact ? 10 : 12),
                ],
              ),
            ),
            active: _game.selected == null,
          ),
          for (final unit in _game.squad) ...[
            const SizedBox(width: 5),
            _member(unit, compact),
          ],
        ],
      );

  Widget _bombButton(bool compact) => _button(
        'Grenade · G',
        _game.grenades > 0 ? _arm : null,
        SizedBox(
          width: compact ? 65 : 115,
          height: compact ? 59 : 70,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CustomPaint(
                    size: Size(25, 30),
                    painter: _GrenadeIcon(),
                  ),
                  const SizedBox(width: 6),
                  _label('${_game.grenades}', size: 20, color: _amber),
                ],
              ),
              const SizedBox(height: 4),
              _label(_grenade ? 'CANCEL' : 'GRENADE', size: compact ? 9 : 12),
            ],
          ),
        ),
        active: _grenade,
      );

  String? _hint(bool narrow) {
    if (_warningUntil > _game.time) return 'Out of range — move closer';
    if (_lightHintUntil > _game.time) {
      return 'Combat lights · ${_lightMode.label}';
    }
    if (_grenade) return 'Tap inside a circle to throw';
    if (_overview) return 'Choose a destination';
    if (_game.started) return null;
    return narrow
        ? 'Tap a trail to move'
        : 'Tap to move   •   Tap a target to attack';
  }

  Widget _turnButtons() => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _icon(Icons.rotate_left_rounded, 'Rotate left · Q', () => _turn(-1)),
          const SizedBox(width: 7),
          _button(
            'Face north · N',
            () => _turn(0),
            SizedBox.square(
              dimension: 42,
              child: ValueListenableBuilder(
                valueListenable: _rotation,
                builder: (_, angle, child) => Transform.rotate(
                  angle: angle,
                  child: child,
                ),
                child: const Icon(Icons.navigation_rounded, color: _amber),
              ),
            ),
          ),
          const SizedBox(width: 7),
          _icon(Icons.rotate_right_rounded, 'Rotate right · E', () => _turn(1)),
        ],
      );

  List<Widget> _cameraControls(double pad) {
    final w = _area.width;
    return [
      Positioned(
        top: pad,
        right: pad,
        child: Row(
          children: [
            if (w >= 600) ...[
              DecoratedBox(
                decoration: _plate(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(15, 13, 15, 13),
                  child: _label(_clock(_game.elapsed), size: 16),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (!_overview && w >= 540) ...[
              _turnButtons(),
              const SizedBox(width: 7),
            ],
            _icon(
              _overview ? Icons.center_focus_strong : Icons.map_outlined,
              _overview ? 'Follow squad' : 'Map · M',
              _map,
              on: _overview,
            ),
            const SizedBox(width: 7),
            _icon(Icons.pause_rounded, 'Pause · Space', _pause),
          ],
        ),
      ),
      if (!_overview && w < 540)
        Positioned(top: pad + 52, right: pad, child: _turnButtons()),
    ];
  }

  List<Widget> _hud() {
    final w = _area.width;
    final compact = w < 700 || _area.height < 510;
    final pad = compact ? 9.0 : 18.0;
    final help = _hint(w < 540);
    return [
      Positioned(
        top: pad,
        left: pad,
        child: Row(
          children: [
            if (Navigator.canPop(context)) ...[
              _icon(
                Icons.arrow_back_rounded,
                'Gallery',
                () => Navigator.pop(context),
              ),
              const SizedBox(width: 7),
            ],
            _objectives(compact),
          ],
        ),
      ),
      ..._cameraControls(pad),
      Positioned(
        left: pad,
        right: pad,
        bottom: pad,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: FittedBox(fit: BoxFit.scaleDown, child: _team(compact)),
            ),
            const SizedBox(width: 6),
            _bombButton(compact),
          ],
        ),
      ),
      if (help != null)
        Positioned(
          bottom: compact
              ? 83
              : w >= 1050
                  ? 32
                  : 117,
          left: w >= 1050 ? 250 : 0,
          right: 0,
          child: Center(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: _plate(),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  child: _label(
                    help,
                    color: _grenade ? _amber : _cream,
                    size: compact ? 10 : 13,
                  ),
                ),
              ),
            ),
          ),
        ),
    ];
  }

  Widget _debrief() {
    final title = _game.won
        ? 'EXTRACTED'
        : _game.lost
            ? 'SQUAD LOST'
            : 'PAUSED';
    return Stack(
      children: [
        const ModalBarrier(color: Color(0xb8111929), dismissible: false),
        Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: Container(
              constraints: const BoxConstraints(maxWidth: 405),
              decoration: _plate(border: _amber),
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _label('SIGNAL ISLE', color: _amber),
                  const SizedBox(height: 8),
                  _label(title, size: 28),
                  const SizedBox(height: 12),
                  _label(
                    '${_game.survivors}/4 ALIVE     ${_game.destroyed}/2 RELAYS     ${_clock(_game.elapsed)}',
                    size: 12,
                    color: _mint,
                  ),
                  if (!_finished)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: Text(
                        'Destroy both radio towers and return all '
                        'survivors to the beach landing circle.\n\n'
                        'Tap ground to move or a target to attack. '
                        'Hold right mouse to aim and fire. Grenades fly '
                        'over cover and can hurt your squad.\n\n'
                        'Drag to pan and scroll to zoom. Turn the view '
                        'with the arrows or Q and E. Shift-drag to turn '
                        'freely. Tap the compass or press N for north. '
                        'M opens the map.\n\n'
                        'Select a portrait or use 1–4. A selects all. '
                        'G arms a grenade.',
                        style: TextStyle(color: _cream, height: 1.4),
                      ),
                    ),
                  if (!_finished) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _cycleLights,
                      icon: const Icon(Icons.flare_rounded, size: 18),
                      label: Text('Combat lights · ${_lightMode.label}  [L]'),
                      style: OutlinedButton.styleFrom(foregroundColor: _mint),
                    ),
                  ],
                  const SizedBox(height: 19),
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      if (!_finished)
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: _amber,
                            foregroundColor: _navy,
                          ),
                          onPressed: _pause,
                          child: const Text('Resume'),
                        ),
                      OutlinedButton(
                        onPressed: _restart,
                        style:
                            OutlinedButton.styleFrom(foregroundColor: _cream),
                        child: const Text('Restart'),
                      ),
                      if (Navigator.canPop(context))
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Gallery'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// Pixel portraits in squad order. The scarf and helmet stripe stay visible
// even when the control strip shrinks to fit a portrait phone.
class _Portrait extends CustomPainter {
  _Portrait(this.slot);
  final int slot;

  @override
  void paint(Canvas c, Size size) {
    final ink = Paint()..isAntiAlias = false;
    void pixel(double x, double y, double w, double h, int rgb) {
      c.drawRect(
        Rect.fromLTWH(x, y, w, h),
        ink..color = Color(0xff000000 | rgb),
      );
    }

    final stripe = [0xffffff, 0xffc74c, 0x67f8ca, 0xff9178][slot];
    final skin = [0xf9b675, 0xa86849, 0xe1965f, 0xf6ce9c][slot];
    c.scale(size.width / 16);
    pixel(2, 12, 12, 4, 0x207ad3);
    pixel(4, 5, 8, 9, skin);
    pixel(2, 6, 12, 5, 0x24344b);
    pixel(3, 7, 10, 3, 0x071629);
    for (final x in [4.0, 9.0]) {
      pixel(x, 7, 3, 1, 0x70eaff);
    }
    // Helmet dome, central stripe and brim.
    const blue = 0x269cf5;
    pixel(3, 2, 10, 4, blue);
    pixel(5, 1, 6, 4, 0x57d4ff);
    pixel(2, 4, 12, 2, blue);
    pixel(7, 1, 2, 5, stripe);
    pixel(1, 5, 14, 2, 0x1263ac);
    pixel(3, 5, 9, 1, 0x81e7ff);
    pixel(6, 12, 4, 1, 0x55303d);
    pixel(5, 14, 6, 1, stripe);
    if (slot == 2) pixel(5, 11, 6, 1, 0x44302b);
    if (slot == 3) pixel(1, 9, 2, 4, 0xcf6954);
  }

  @override
  bool shouldRepaint(_Portrait oldDelegate) => oldDelegate.slot != slot;
}

class _GrenadeIcon extends CustomPainter {
  const _GrenadeIcon();

  @override
  void paint(Canvas c, Size size) {
    final ink = Paint()..isAntiAlias = false;
    c
      ..drawRect(const Rect.fromLTWH(8, 1, 12, 7), ink..color = _cream)
      ..drawRect(const Rect.fromLTWH(18, 4, 4, 10), ink)
      ..drawOval(
        const Rect.fromLTWH(2, 6, 19, 23),
        ink..color = const Color(0xff63924d),
      );
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 2; j++) {
        c.drawRect(
          Rect.fromLTWH(6.0 + j * 6, 9.0 + i * 6, 5, 5),
          ink
            ..color =
                j == 0 ? const Color(0xffcbdd6a) : const Color(0xff91b849),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_GrenadeIcon oldDelegate) => false;
}
