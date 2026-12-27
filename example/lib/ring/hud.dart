part of '../ring_miner.dart';

const _glass = Color(0xd6091123);
const _line = Color(0x6645799a);

Offset _thrustPad(Size size) => Offset(57, size.height - 57);
Offset _laserPad(Size size) => Offset(size.width - 57, size.height - 57);

void _label(
  Canvas c,
  String text,
  double x,
  double y,
  double font,
  Color color, {
  double track = .5,
  bool centered = false,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: color,
        fontFamily: 'Roboto',
        fontSize: font,
        fontWeight: FontWeight.w800,
        letterSpacing: track,
        height: 1,
        fontFeatures: const [ui.FontFeature.tabularFigures()],
        shadows: const [
          Shadow(color: _ink, offset: Offset(0, 2), blurRadius: 2),
        ],
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  painter
    ..paint(
      c,
      Offset(x - (centered ? painter.width / 2 : 0), y - painter.height / 2),
    )
    ..dispose();
}

void _pixelArt(Canvas c, List<String> rows, List<Color> palette, double pixel) {
  final ink = Paint()..isAntiAlias = false;
  for (var y = 0; y < rows.length; y++) {
    final row = rows[y];
    for (var x = 0; x < row.length;) {
      final tone = row.codeUnitAt(x);
      final left = x++;
      while (x < row.length && row.codeUnitAt(x) == tone) {
        x++;
      }
      if (tone == 46) continue;
      c.drawRect(
        Rect.fromLTRB(left * pixel, y * pixel, x * pixel, (y + 1) * pixel),
        ink..color = palette[tone - 48],
      );
    }
  }
}

// Hand-lettered slanted title and ring insignia.
void _title(Canvas c, Size size) {
  const glyphs = {
    'R': [30, 27, 27, 30, 28, 30, 27],
    'I': [15, 6, 6, 6, 6, 6, 15],
    'N': [17, 25, 29, 31, 23, 19, 17],
    'G': [15, 24, 24, 27, 25, 25, 15],
    'M': [17, 27, 31, 31, 27, 27, 27],
    'E': [31, 24, 24, 30, 24, 24, 31],
  };
  final compact = size.width < 600;
  final scale = compact
      ? 1.95
      : size.width < 900
          ? 2.6
          : 3.2;
  final x = compact ? 14.0 : 23.0;
  c
    ..save()
    ..translate(x, compact ? 15 : 21);
  final paint = Paint()..isAntiAlias = false;
  const logo = [
    '......33333........',
    '....332222233....33',
    '...33222222113.3321',
    '...322222111113321.',
    '..32222111113221...',
    '..3221111332211....',
    '..3311333221111....',
    '.33333221111000....',
    '33222111100000.....',
    '321.110000000......',
    '3.....00000........',
  ];
  _pixelArt(
    c,
    logo,
    const [Color(0xffb03725), Color(0xfff46329), _amber, Color(0xffffe693)],
    scale * .84,
  );
  var x0 = 17.0;
  for (final ch in 'RING MINER'.split('')) {
    if (ch == ' ') {
      x0 += 2.2;
      continue;
    }
    final rows = glyphs[ch]!;
    final w = ch == 'I' ? 4 : 5;
    for (var y = 0; y < 7; y++) {
      for (var col = 0; col < w; col++) {
        if (rows[y] & (1 << (w - 1 - col)) == 0) continue;
        final l = (x0 + col + (6 - y) * .18) * scale;
        final t = y * scale;
        paint.color = x0 < 40 ? _paper : _amber;
        c.drawRect(Rect.fromLTWH(l, t, scale + .12, scale + .16), paint);
      }
    }
    x0 += w + 1;
  }
  _label(
    c,
    'GLASS GIANT',
    17 * scale,
    10.6 * scale,
    compact ? 9 : 11,
    const Color(0xffa1c1d9),
    track: compact ? 2 : 3.4,
  );
  c.restore();
}

void _cargo(Canvas c, Size size, RingFlight flight, _Particles particles) {
  const gems = [
    [
      '....4....',
      '...343...',
      '..34432..',
      '.3443332.',
      '.3432332.',
      '.3422332.',
      '.3222322.',
      '..21121..',
      '...121...',
      '....1....',
    ],
    [
      '.........',
      '....333..',
      '...34432.',
      '..344322.',
      '..333321.',
      '.3432211.',
      '4332211..',
      '321111...',
      '.111.....',
      '.........',
    ],
    [
      '.....44..',
      '....3432.',
      '..4.3432.',
      '.3433321.',
      '34323321.',
      '332232112',
      '232221122',
      '.2221111.',
      '..11111..',
      '.........',
    ],
  ];
  final narrow = size.width < 600;
  final cell = narrow
      ? (size.width / 3 - 14).clamp(72.0, 105.0)
      : size.width < 900
          ? 89.0
          : 115.0;
  final y = narrow ? 58.0 : 14.0;
  final left =
      narrow ? (size.width - 3 * cell) * .5 : size.width - 67 - 3 * cell;
  final height = narrow ? 35.0 : 44.0;
  final rect = Rect.fromLTWH(left, y, cell * 3, height);
  final paint = Paint()..color = _glass;
  final panel = RRect.fromRectAndRadius(rect, const Radius.circular(8));
  c
    ..drawRRect(panel, paint)
    ..drawRRect(
      panel,
      paint
        ..color = _line
        ..style = PaintingStyle.stroke,
    );
  for (final (i, ore) in _ores.keys.indexed) {
    final base = _ores[ore]!;
    final x = left + i * cell;
    if (i > 0) c.drawLine(Offset(x, y + 8), Offset(x, y + height - 8), paint);
    final icon = narrow ? 1.9 : 2.35;
    final flash = (particles._flashes[ore] ?? 0).clamp(0.0, .55);
    _glow(
      c,
      Offset(x + cell * .23, rect.center.dy),
      19 + flash * 25,
      base.withValues(alpha: .17 + flash * .58),
    );
    c
      ..save()
      ..translate(x + cell * .23 - icon * 4.5, rect.center.dy - icon * 5);
    _pixelArt(
      c,
      gems[i],
      [
        _ink,
        Color.lerp(_ink, base, .45)!,
        Color.lerp(_ink, base, .75)!,
        base,
        Color.lerp(Colors.white, base, .2)!,
      ],
      icon,
    );
    c.restore();
    final lx = x + cell * .42;
    final amount = flight.cargo[ore]!;
    final counter = amount < 10000
        ? amount.toString().padLeft(3, '0')
        : '${(amount / 1000).toStringAsFixed(1)}k';
    _label(
      c,
      ore.name.toUpperCase(),
      lx,
      y + height * .29,
      narrow ? 7.5 : 9,
      base,
      track: cell > 100 ? 1 : .1,
    );
    _label(c, counter, lx, y + height * .68, narrow ? 13 : 16, _paper);
  }
}

void _radar(Canvas c, Size size, RingFlight flight) {
  final r = size.width < 760 ? 37.0 : 49.0;
  c
    ..save()
    ..translate(size.width - r - 21, size.height - r - 18);
  final paint = Paint()..color = _glass;
  c.drawCircle(Offset.zero, r, paint);
  paint
    ..style = PaintingStyle.stroke
    ..color = _line;
  c
    ..drawCircle(Offset.zero, r, paint)
    ..drawCircle(Offset.zero, r * .54, paint);
  for (var i = 0; i < 4; i++) {
    final axis = Offset.fromDirection(i * math.pi / 2);
    c
      ..drawLine(axis * 7, axis * (r - 2), paint..color = _line)
      ..drawLine(axis * (r - 4), axis * (r + 1), paint..color = _aqua);
  }
  paint.style = PaintingStyle.fill;
  for (final b in flight.rocks) {
    final delta = (b.position - flight.position) * (r / 765);
    if (delta.distance > r - 2) continue;
    c.drawRect(
      Rect.fromCenter(center: delta, width: 3, height: 3),
      paint
        ..color =
            b.radius < 30 ? const Color(0xff547894) : const Color(0xffaacbe3),
    );
  }
  c
    ..rotate(flight.heading)
    ..drawPath(
      Path()
        ..moveTo(7, 0)
        ..lineTo(-5, 4)
        ..lineTo(-3, 0)
        ..lineTo(-5, -4)
        ..close(),
      paint..color = _amber,
    )
    ..restore();
}

void _velocity(Canvas c, Size size, RingFlight flight) {
  final speed = flight.velocity.distance;
  final x = size.width < 600 ? 15.0 : 24.0;
  final y = size.height - 42;
  _label(
    c,
    speed.round().toString().padLeft(3, '0'),
    x,
    y - 6,
    22,
    _paper,
    track: 1,
  );
  _label(c, 'M/S', x + 48, y - 3, 11, _aqua);
  final paint = Paint()..isAntiAlias = false;
  for (var i = 0; i < 14; i++) {
    final dx = x + i * 7;
    paint.color = (i + 1) * 30 <= speed + 10
        ? (i > 10 ? _amber : _aqua)
        : const Color(0xff38516b);
    c.drawPath(
      Path()
        ..moveTo(dx, y + 15)
        ..relativeLineTo(2, -7)
        ..relativeLineTo(5, 0)
        ..relativeLineTo(-2, 7)
        ..close(),
      paint,
    );
  }
}

void _controls(Canvas c, Size size, RingFlight flight) {
  final compact = size.width < 760;
  final y = size.height - (size.width < 515 ? 94.0 : 37.0);
  final width = compact ? 294.0 : 377.0;
  final rect = Rect.fromCenter(
    center: Offset(size.width * .5, y),
    width: width,
    height: 38,
  );
  final paint = Paint()..color = _glass;
  c.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(8)), paint);
  for (var i = 0; i < 3; i++) {
    final x = rect.left +
        (i == 0
            ? 14
            : i == 1
                ? width * .31
                : width * .66);
    final pressed = i == 0
        ? flight.thrust
        : i == 1
            ? flight.firing
            : flight.brake;
    final accent = pressed ? _amber : _paper;
    if (i < 2) {
      c
        ..drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(x + 6, y), width: 13, height: 18),
            const Radius.circular(6),
          ),
          paint
            ..color = accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.4,
        )
        ..drawRect(
          Rect.fromLTWH(x + 1.3 + i * 5.5, y - 6.5, 4, 6.5),
          paint
            ..color = _amber
            ..style = PaintingStyle.fill,
        );
    } else {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y - 8, compact ? 39 : 46, 16),
          const Radius.circular(3),
        ),
        paint
          ..color = accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      _label(
        c,
        'SPACE',
        x + (compact ? 20 : 23),
        y,
        compact ? 9 : 10,
        accent,
        centered: true,
      );
    }
    _label(
      c,
      ['THRUST', 'LASER', 'BRAKE'][i],
      x +
          (i < 2
              ? 21
              : compact
                  ? 45
                  : 54),
      y,
      compact ? 10 : 12,
      accent,
      track: compact ? .45 : 1.2,
    );
  }
}

void _pads(Canvas c, Size size, RingFlight flight) {
  for (final (location, title, active) in [
    (_thrustPad(size), 'THRUST', flight.thrust),
    (_laserPad(size), 'LASER', flight.firing),
  ]) {
    final accent = title == 'LASER' ? _amber : _aqua;
    c
      ..drawCircle(location, 37, Paint()..color = active ? accent : _glass)
      ..drawCircle(
        location,
        37,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = accent
          ..strokeWidth = 2,
      );
    _label(
      c,
      title,
      location.dx,
      location.dy,
      11,
      active ? _ink : accent,
      centered: true,
    );
  }
  _label(
    c,
    'DRAG TO AIM',
    size.width / 2,
    size.height - 36,
    11,
    _paper,
    centered: true,
  );
}

void _hud(
  Canvas c,
  Size size,
  RingFlight flight,
  _Particles particles,
  bool touch,
  Offset? cursor,
) {
  final paint = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, Offset(0, size.height), const [
      Color(0xc8060b1b),
      Color(0x00060b1b),
      Color(0x00060b1b),
      Color(0xc8060b1b),
    ], const [
      0,
      .16,
      .82,
      1,
    ]);
  c.drawRect(Offset.zero & size, paint);
  _title(c, size);
  _cargo(c, size, flight, particles);
  if (touch) {
    _pads(c, size, flight);
  } else {
    _velocity(c, size, flight);
    _radar(c, size, flight);
    _controls(c, size, flight);
  }
  if (cursor == null) return;
  final reticle = Paint()..strokeWidth = 2;
  c
    ..save()
    ..translate(cursor.dx, cursor.dy);
  for (var i = 0; i < 4; i++) {
    for (final under in [true, false]) {
      c.drawLine(
        const Offset(6, 0),
        const Offset(14, 0),
        reticle
          ..strokeWidth = under ? 4 : 2
          ..color = under
              ? _ink
              : flight.firing
                  ? _amber
                  : _paper,
      );
    }
    c.rotate(math.pi / 2);
  }
  c
    ..drawCircle(Offset.zero, 2, reticle..color = _amber)
    ..restore();
}
