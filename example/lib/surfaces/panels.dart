part of 'kiosk.dart';

const _ink = Color(0xff1a1936);
const _cream = Color(0xfffff3d9);
const _mint = Color(0xff79ffe4);
const _teal = Color(0xff10a6a6);
const _lemon = Color(0xffffdb69);
const _coral = Color(0xffff595a);
const _berry = Color(0xffa1355b);

extension on Canvas {
  void box(
    double x,
    double y,
    double w,
    double h,
    Color fill, [
    double radius = 0,
  ]) {
    drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        Radius.circular(radius),
      ),
      Paint()..color = fill,
    );
  }
}

void _panel(Canvas c, SpriteFace face, Size size) {
  final width = size.width;
  final height = size.height;
  c.box(0, 0, width, height, _ink);
  if (face == SpriteFace.top) {
    _roof(c, width, height);
    return;
  }
  c
    ..box(1, 1, width - 2, height - 2, _coral)
    ..box(1, 3, width - 2, 2, _lemon)
    ..box(1, 7, width - 2, 62, _cream)
    ..box(1, 70, width - 2, 2, _berry)
    ..box(1, 83, width - 2, 2, _berry);
  for (var x = 5.0; x < width; x += 6) {
    c.box(x, 74, 1, 7, _berry);
  }
  switch (face) {
    case SpriteFace.front:
      _counter(c);
    case SpriteFace.back:
      _service(c);
    case SpriteFace.left || SpriteFace.right:
      _advert(c);
    case SpriteFace.top:
      break;
  }
}

void _counter(Canvas c) {
  c
    ..box(6, 10, 112, 56, _ink, 3)
    ..box(8, 12, 108, 52, _teal, 2);
  for (var i = 0; i < 3; i++) {
    final left = 12.0 + 34 * i;
    c
      ..box(left, 15, 32, 46, _ink, 1)
      ..box(left + 2, 17, 28, 42, const Color(0xff1f5669))
      ..box(left + 2, 36, 28, 2, _ink)
      ..box(left + 2, 38, 28, 1, _mint);
    for (var j = 0; j < 6; j++) {
      final x = left + 5 + j % 3 * 8;
      final y = 22.0 + j ~/ 3 * 21;
      final color = [_mint, _lemon, _coral][(j + i) % 3];
      c
        ..box(x + 1, y, 4, 6, color)
        ..box(x + 1, y, 4, 2, _cream)
        ..box(x, y + 4, 6, 10, color, 1)
        ..box(x, y + 7, 6, 4, _cream)
        ..box(x + 2, y + 8, 2, 2, _berry);
    }
  }
  c.box(4, 9, 116, 17, _ink, 2);
  for (var i = 0; i < 14; i++) {
    c.box(6.0 + i * 8, 11, 8, 13, i.isEven ? _coral : _cream, 2);
  }
  c
    ..box(3, 60, 118, 7, _ink, 2)
    ..box(4, 61, 116, 3, _lemon, 1)
    ..save()
    ..translate(62, 15);
  _logo(c);
  c.restore();
}

void _logo(Canvas c) {
  c
    ..box(-24, -10, 48, 20, _ink, 4)
    ..box(-23, -9, 46, 18, _lemon, 3)
    ..box(-22, -8, 44, 16, _berry, 3)
    ..skew(-.12, 0);
  for (final x in [-18.0, -7.0, 4.0]) {
    c
      ..box(x, -6, 3, 12, _cream)
      ..box(x, -6, 9, x == -7 ? 12 : 8, _cream, 1)
      ..box(x + 3, -3, 3, x == -7 ? 6 : 2, _berry);
  }
  c
    ..box(15, -6, 3, 8, _mint)
    ..box(15, 3, 3, 3, _mint);
}

void _citrus(Canvas c) {
  c
    ..drawCircle(Offset.zero, 16, Paint()..color = _ink)
    ..drawCircle(Offset.zero, 14.5, Paint()..color = _coral)
    ..drawCircle(Offset.zero, 12, Paint()..color = _cream);
  for (var i = 0; i < 8; i++) {
    c
      ..drawArc(
        const Rect.fromLTWH(-10.5, -10.5, 21, 21),
        .08,
        math.pi / 4 - .16,
        true,
        Paint()..color = i.isEven ? _lemon : _coral,
      )
      ..rotate(math.pi / 4);
  }
  c.drawCircle(Offset.zero, 2, Paint()..color = _cream);
}

void _advert(Canvas c) {
  c
    ..box(6, 11, 66, 54, _ink, 2)
    ..box(8, 13, 62, 50, _teal, 1)
    ..save()
    ..translate(39, 38);
  for (var i = -1; i <= 1; i++) {
    c.box(-31, -3.0 + 9 * i, 62, 6, _mint);
  }
  c.scale(1.37);
  _citrus(c);
  c.restore();
}

void _service(Canvas c) {
  c
    ..box(12, 11, 48, 76, _ink)
    ..box(14, 13, 44, 72, _teal)
    ..box(18, 18, 36, 25, _ink)
    ..box(20, 20, 32, 21, _mint)
    ..box(18, 51, 10, 3, _ink);
  for (var i = 0; i < 6; i++) {
    c.box(75, 38.0 + 4 * i, 36, 2, _ink, 1);
  }
}

void _roof(Canvas c, double width, double height) {
  c
    ..box(1, 1, width - 2, height - 2, _lemon)
    ..box(4, 4, width - 8, height - 8, _berry);
  for (var x = 6.0; x < width - 8; x += 7) {
    c.box(x, 6, 6, height - 12, _coral);
  }
  c
    ..box(76, 19, 34, 39, _ink, 2)
    ..box(78, 21, 30, 35, _teal, 2);
  for (var i = 0; i < 7; i++) {
    c
      ..box(81, 24.0 + 4 * i, 24, 2, _ink, 1)
      ..box(81, 26.0 + 4 * i, 24, .75, _mint);
  }
}
