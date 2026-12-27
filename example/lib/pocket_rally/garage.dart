part of '../pocket_rally.dart';

TextStyle _type(
  double size, {
  Color color = _paper,
  bool slant = false,
  double spacing = 0,
}) =>
    TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w900,
      fontStyle: slant ? FontStyle.italic : FontStyle.normal,
      height: 1.08,
      letterSpacing: spacing,
      color: color,
      fontFeatures: const [ui.FontFeature.tabularFigures()],
    );

Widget _panel(Widget child) => DecoratedBox(
      decoration: BoxDecoration(
        color: _ink,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xff3b495e), width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x55101827),
            offset: Offset(0, 5),
            blurRadius: 12,
          ),
        ],
      ),
      child: child,
    );

Widget _circle(IconData icon, String label, VoidCallback tap) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: IconButton.filled(
        onPressed: tap,
        tooltip: label,
        style: IconButton.styleFrom(
          backgroundColor: _ink,
          foregroundColor: _paper,
          minimumSize: const Size.square(44),
          side: const BorderSide(color: Color(0xff455266), width: 1.4),
          elevation: 4,
        ),
        icon: Icon(icon, size: 22),
      ),
    );

class _Logo extends StatelessWidget {
  const _Logo({required this.small});
  final bool small;
  @override
  Widget build(BuildContext context) {
    Widget word(String label, double font, Color color) {
      final style = _type(font, slant: true, spacing: -2.5);
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (final dy in [5.0, 0.0])
            Transform.translate(
              offset: Offset(0, dy),
              child: Text(
                label,
                style: style.copyWith(
                  foreground: Paint()
                    ..color = _ink
                    ..strokeWidth = 10
                    ..strokeJoin = StrokeJoin.round
                    ..style = PaintingStyle.stroke,
                ),
              ),
            ),
          Text(label, style: style.copyWith(color: color)),
        ],
      );
    }

    return Transform.rotate(
      angle: -.085,
      child: SizedBox(
        width: small ? 148 : 218,
        height: small ? 78 : 114,
        child: FittedBox(
          child: SizedBox(
            width: 224,
            height: 116,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  left: 0,
                  top: 13,
                  child: Transform(
                    transform: Matrix4.skewX(-.35),
                    child: Column(
                      children: [
                        for (var i = 0; i < 3; i++)
                          Container(
                            margin: const EdgeInsets.only(bottom: 3),
                            width: 45,
                            height: 6,
                            color: i == 2 ? _gold : const Color(0xffff4736),
                          ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 40,
                  top: 0,
                  child: word('POCKET', 45, _paper),
                ),
                Positioned(
                  left: 12,
                  top: 35,
                  child: word('RALLY', 69, _gold),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Garage extends StatelessWidget {
  const _Garage({
    required this.view,
    required this.onCycle,
    required this.onTrack,
    required this.onRace,
    required this.busy,
    required this.touch,
  });
  final RallyView view;
  final ValueChanged<int> onCycle;
  final VoidCallback onTrack;
  final VoidCallback onRace;
  final bool busy;
  final bool touch;

  @override
  Widget build(BuildContext context) {
    final model = ToyCar.values[view.race.player.model];
    final size = MediaQuery.sizeOf(context);
    final vertical = size.width < 640 && size.height > 480;
    final tiny = size.height < 490;
    final small = vertical || tiny;
    final height = small ? 58.0 : 76.0;
    final card = Material(
      color: Colors.transparent,
      child: Row(
        children: [
          for (final car in [false, true]) ...[
            if (car)
              Container(
                width: 1,
                height: height * .64,
                color: const Color(0xff39455a),
              ),
            Expanded(
              flex: car ? 4 : 5,
              child: InkWell(
                onTap: busy
                    ? null
                    : car
                        ? () => onCycle(1)
                        : onTrack,
                borderRadius: BorderRadius.circular(11),
                child: SizedBox(
                  height: height,
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: small ? 8 : 16),
                    child: Row(
                      children: [
                        if (car && !vertical)
                          _swatch(model.paintColor)
                        else if (!small) ...[
                          const Icon(
                            Icons.sports_score_rounded,
                            color: _paper,
                            size: 29,
                          ),
                          const SizedBox(width: 13),
                        ],
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                car ? 'CAR' : 'CIRCUIT',
                                style: _type(
                                  small ? 10 : 11,
                                  color: const Color(0xffa5b6cc),
                                  spacing: 1.7,
                                ),
                              ),
                              const SizedBox(height: 5),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  children: [
                                    if (car && vertical)
                                      _swatch(model.paintColor),
                                    Text(
                                      car
                                          ? model.title
                                          : view.race.course.title,
                                      style: _type(
                                        small ? 16 : 21,
                                        slant: true,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(
                          Icons.chevron_right_rounded,
                          color: _gold,
                          size: 22,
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
    );
    final button = FilledButton(
      onPressed: busy ? null : onRace,
      style: FilledButton.styleFrom(
        minimumSize: Size(0, height),
        backgroundColor: _gold,
        foregroundColor: _ink,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
      ),
      child: FittedBox(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              busy ? 'LOADING' : 'RACE',
              style:
                  _type(small ? 21 : 27, slant: true, color: _ink, spacing: .5),
            ),
            const SizedBox(width: 10),
            if (!busy)
              const Icon(
                Icons.keyboard_double_arrow_right_rounded,
                color: _ink,
                size: 30,
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.fromLTRB(
        small ? 10 : 24,
        0,
        small ? 10 : 24,
        tiny ? 10 : 22,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 768),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _panel(
              Padding(
                padding: EdgeInsets.all(small ? 7 : 10),
                child: vertical
                    ? Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(height: height, child: card),
                          const SizedBox(height: 4),
                          button,
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(flex: 7, child: card),
                          const SizedBox(width: 10),
                          Expanded(flex: 3, child: button),
                        ],
                      ),
              ),
            ),
            if (!small && !touch)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Text(
                  'WASD  /  Arrows   Drive       Space   Drift       R   Recover       P   Pause',
                  style: _type(13, color: Colors.white, spacing: .35).copyWith(
                    shadows: const [
                      Shadow(blurRadius: 6, color: _ink),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _swatch(Color color) => Container(
        width: 15,
        height: 15,
        margin: const EdgeInsets.only(right: 9),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: Colors.white38),
        ),
      );
}

String _time(double t) {
  String two(int n) => n.toString().padLeft(2, '0');
  final hundredths = two((t * 100).toInt() % 100);
  return '${two(t ~/ 60)}:${two(t.toInt() % 60)}.$hundredths';
}

class _Readout extends StatelessWidget {
  const _Readout(this.race, {required this.small});
  final Race race;
  final bool small;
  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value) => Padding(
          padding: EdgeInsets.symmetric(horizontal: small ? 6 : 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: _type(10, spacing: 1, color: _gold)),
              const SizedBox(height: 4),
              Text(value, style: _type(small ? 17 : 23, slant: true)),
            ],
          ),
        );
    return _panel(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            stat('POS', '${race.place}/4'),
            stat('LAP', '${math.min(3, race.player.laps + 1)}/3'),
            if (!small || MediaQuery.sizeOf(context).width > 500)
              stat('TIME', _time(race.elapsed)),
          ],
        ),
      ),
    );
  }
}

class _Map extends CustomPainter {
  _Map(this.race);
  final Race race;
  @override
  void paint(Canvas c, Size size) {
    final scale = size.width / race.course.bounds.width;
    c
      ..save()
      ..scale(scale)
      ..drawPath(
        race.course.line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 / scale
          ..color = const Color(0xff8493a9),
      );
    for (final car in race.cars.reversed) {
      final p = car.position;
      c
        ..drawCircle(
          p,
          6 / scale,
          Paint()..color = car == race.player ? _paper : _ink,
        )
        ..drawCircle(
          p,
          4 / scale,
          Paint()..color = ToyCar.values[car.model].paintColor,
        );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(_Map oldDelegate) => true;
}
