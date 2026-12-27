import 'dart:math' as math;
import 'dart:typed_data';

const _shell = 0x01000000;
const _skin = 0x02000000;
const _tissue = 0x03000000;
const _bone = 0x04000000;
const _heart = 0x05000000;
const _lung = 0x06000000;
const _organ = 0x07000000;
const _detail = 0x08000000;

/// A stylized sea turtle in 40 horizontal slices, each 96 × 96 texels.
///
/// The fourth byte after RGB gives the material. 0 is air, 1 shell, 2 skin,
/// 3 soft tissue, 4 bone, 5 heart, 6 lungs, 7 other organs and 8 face detail.
/// The head points left, the shell grows in +Z and Y = 48 is the midline.
/// The organs are enlarged and colour coded for legible cutaways.
Uint8List turtleVoxels() {
  final voxels = Uint8List(96 * 96 * 40 * 4);
  for (var y = 4; y < 92; y++) {
    final side = (y + .5 - 48).abs();
    for (var x = 4; x < 92; x++) {
      final u = x + .5;
      final radius = math.sqrt(_sq((u - 55) / 28) + _sq(side / 23));
      final dome = math.sqrt(math.max(0, 1 - radius * radius));
      final top = 15 + 20 * dome;
      final plate = radius < 1 ? _scute(u, side, radius) : 0;
      for (var z = 0; z < 40; z++) {
        final v = z + .5;
        var p = _head(u, side, v);
        if (p == 0 && v >= 15 - 10 * dome && v <= top && radius < 1) {
          p = _body(u, side, v, top, dome, plate);
        }
        if (v < 22) {
          final limb = _limbs(u, side, v);
          // Connect the bones through the shell at each paddle root.
          if (p == 0 || (limb & 0xff000000) == _bone) p = limb;
        }
        if (p == 0) continue;
        final i = ((z * 96 + y) * 96 + x) * 4;
        voxels[i] = p >> 16;
        voxels[i + 1] = p >> 8;
        voxels[i + 2] = p;
        voxels[i + 3] = p >> 24;
      }
    }
  }
  return voxels;
}

double _sq(double d) => d * d;
double _ball(double x, double y, double z) => x * x + y * y + z * z;

// A ring of small marginal plates around two staggered rows of large scutes.
// Paint a dark seam, a sunlit bevel and an inset band on each one.
int _scute(double x, double y, double r) {
  final t = x - 55;
  if (r > .82) {
    final theta = math.atan2(y / 23, t / 28) * 14 / math.pi;
    final sector = theta.floor();
    final across = theta - sector;
    if (r > .994) return 0x76312a;
    if (r > .956) return 0xffd37a;
    if (r < .848 || across < .095) return 0x853127;
    if (r > .936 || across < .23) return 0xffb347;
    return sector.isEven ? 0xe46920 : 0xf6872a;
  }

  // Compare distances to the two nearest centres in this row and the next.
  final centre = (t / 11).round();
  final side = (t / 11).floor();
  final a = (t - 11 * centre).abs();
  final b = (t - 11 * (side + .5)).abs();
  final d0 = math.sqrt(_sq(a) + _sq(y * .87));
  final d1 = math.sqrt(_sq(b) + _sq((y - 12.7) * .87));
  final mid = d0 < d1;
  final seam = math.min((d0 - d1).abs() * .5, 5.5 - (mid ? a : b));
  if (seam < .55) return 0x7e2d22;
  if (seam < 1.28) return 0xffb74a;
  if (seam < 1.98) return 0xd55b1d;
  final key = mid ? centre : side;
  if (seam > 3.6 && key.isEven) return 0xffdc70;
  if (seam > 3 && key.isOdd) return 0xffab2b;
  return mid ? 0xff9423 : 0xf47720;
}

int _body(double x, double y, double z, double top, double dome, int plate) {
  // Scapula and hips extend from the spine into the paddle roots.
  if ((x - 36).abs() < 1.8 && y <= 12 && (z - 21.5 + y * .62).abs() < 1.9) {
    return _bone | 0xffefc4;
  }
  if ((x - 70).abs() < 1.8 && y <= 11 && (z - 24.5 + y * 1.1).abs() < 2.5) {
    return _bone | 0xffefc4;
  }
  if (x > 72 && x < 78 && y < 1.5 && (z - 22 + (x - 72) * 1.86).abs() < 2.3) {
    return _bone | 0xffefc4;
  }
  if (dome < .48 && z > 13.5) {
    return _shell | (z > 16.5 ? plate : (z > 14.5 ? 0x89382d : 0xffac38));
  }
  if (z >= top - 2.3) return _shell | plate;
  if (z >= top - 3.2) return _shell | 0x87332a;
  final floor = 15 - 10 * dome;
  if (z < floor + 2.3 || dome < .48) {
    final joint = ((x - 32) % 9) < 1 || y < .7 || (y - 11).abs() < .5;
    return _shell | (joint ? 0xce8838 : 0xffe5a2);
  }

  // A segmented backbone connects the skull to the pelvis. Ribs follow the
  // underside of the dome, curving slightly towards the tail.
  final vertebra = (x - 30) % 4;
  final spine = top - 5.4;
  if (y < (vertebra < 1 ? 1.25 : 2.5) && (z - spine).abs() < 1.85) {
    return _bone | (vertebra < 1 ? 0xe9bd79 : 0xfff9ce);
  }
  final rib = x - .013 * y * y;
  if (rib > 33 &&
      rib < 75 &&
      y < 18 &&
      (rib - 33) % 5.4 < 1.9 &&
      (z - spine + .019 * y * y).abs() < 1.35) {
    return _bone | 0xffecc2;
  }
  if (_ball((x - 70) / 4.8, y / 10, (z - 14) / 2.5) < 1 &&
      (y - 3).abs() > 1.3) {
    return _bone | 0xffedc6;
  }

  // Heart with paired lobes, broad at the front, tapering towards the tail.
  final heart = _ball((x - 43) / 5, (y - 1.5) / 3.5, (z - 14) / 4.7);
  if (heart < 1 && y < 5 - .32 * (x - 43)) {
    return _heart | (heart < .72 ? 0xff4463 : 0xe61f51);
  }
  final lung = _ball((x - 55) / 13.2, (y - 9) / 5.8, (z - 20) / 5.9);
  if (lung < 1) {
    final branch = (y - 9).abs();
    final vein = branch < .8 || (x - branch * 1.05) % 5 < 1.1;
    return _lung | (vein ? 0xffc2ac : 0xf28088);
  }
  if (_ball((x - 48) / 9, (y - 8) / 6.2, (z - 12) / 4.1) < 1) {
    return _organ | 0xbd5684;
  }
  if (_ball((x - 60) / 9, y / 12, (z - 12) / 4.4) < 1) {
    return _organ |
        ((x + 1.6 * math.sin(y * .7)) % 5 < 1.2 ? 0xa767bf : 0xe5aaff);
  }
  if (_ball((x - 69) / 5, (y - 6) / 3.4, (z - 18) / 3.8) < 1) {
    return _organ | 0x9c66e9;
  }
  return _tissue | (z > top - 5 ? 0x66385e : 0x934669);
}

int _head(double x, double y, double z) {
  if (x > 34 || y > 13 || z < 8 || z > 30) return 0;
  final head = _ball((x - 16.5) / 12.5, y / 11.5, (z - 18.5) / 10.5);
  final neck = _ball((x - 27) / 10, y / 7.2, (z - 16) / 6.6);
  if (x < 17 && y > 3) {
    // Angle both eyes outwards and slightly upwards. Colour the full depth
    // of each lens so its highlights survive a change of camera angle.
    final u = .78 * (x - 11) + .63 * (y - 8.3);
    final w = .63 * (x - 11) - .78 * (y - 8.3);
    final dz = z - 21.5 + w * .34;
    final lens = _sq(u / 4.3) + _sq(dz / 4.85);
    final eye = lens + _sq(w / 4.2);
    if (eye < 1.25) {
      if (lens > .87) return _skin | 0xb9ed7a;

      if ((u + .5).abs() < 1.05 && (dz - 1.5).abs() < 1.05) {
        return _detail | 0xfffef1;
      }
      if ((u - 1.85).abs() < .7 && (dz + 1.85).abs() < .8) {
        return _detail | 0x90fff7;
      }
      return _detail | (z < 20 && u.abs() < 2.85 ? 0x145064 : 0x0c2033);
    }
  }
  if (x >= 22 && y < 1.9 && (z - (18 + (x - 26) * .39)).abs() < 1.6) {
    return _bone | (x % 3 < 1 ? 0xd7bb89 : 0xffefc8);
  }
  if (head > 1 && neck > 1) return 0;

  if (head < .58 && head > .25) {
    final socket = _ball((x - 11) / 5.7, (y - 6) / 4.7, (z - 22) / 6);
    if (socket > 1 && ((z - 16).abs() > .5 || x > 19)) return _bone | 0xfff2ca;
  }
  if (head < .62 || neck < .46) return _tissue | 0x934669;

  if (x < 7 && (y - 2.5).abs() < 1 && (z - 20.5).abs() < 1) {
    return _detail | 0x133f42;
  }
  final smile = 15.1 + .047 * _sq(x - 7);
  if (x < 14 && (z - smile).abs() < .63) return _detail | 0x104349;
  if (z < (x < 14 ? smile : 15.5)) return _skin | 0xffe790;
  if (x > 27) return _skin | 0x269e76;

  if (_sq((x - 16) / 2.45) + _sq((z - 17.5) / 1.35) < 1 && y > 7) {
    return _detail | 0xff9660;
  }
  if (z > 24 &&
      (_sq(x - 17) + _sq(y - 4) < 6 ||
          _sq(x - 11) + _sq(y) < 3 ||
          _sq(x - 22) + _sq(y) < 5)) {
    return _skin | 0x9de970;
  }
  if (x > 16 &&
      y > 6 &&
      (_sq(x - 20) + _sq(z - 21) < 2.2 ||
          _sq(x - 23) + _sq(z - 18) < 1.7 ||
          _sq(x - 18) + _sq(z - 24) < 1.8)) {
    return _skin | 0xd7f577;
  }
  if (z > 24) return _skin | 0x59dc82;
  return _skin | (z < 18 ? 0x2aae74 : 0x36cb80);
}

int _limbs(double x, double y, double z) {
  if (y < 5 && x > 74) {
    final tail = _ball((x - 80) / 11.6, y / 4.1, (z - 11) / 3.7);
    if (tail <= 1) {
      if (x < 89 && y < 1 && (z - 11).abs() < 1) return _bone | 0xfff0c3;
      return _skin | 0x279967;
    }
  }
  if (y < 9) return 0;
  final front = x < 61;
  final t = (y - 10) / (front ? 33 : 21);
  if (t < 0 || t >= 1) return 0;
  final centre = front ? 36 - 5 * t + 17 * t * t : 70 + 15 * t;
  final across = x - centre;
  final q = _sq((t - .44) / .565) + _sq(across / (front ? 10 : 7));
  if (q > 1) return 0;
  final lift = front ? 15 - 12 * t * t : 13 - 8 * t;
  final half = (front ? 4.25 : 3.4) * math.sqrt(1 - q);
  if ((z - lift).abs() > half) return 0;

  // Paired forearm bones branch out into individual paddle digits.
  if (t < .86 && (z - lift).abs() < 1.15 && half > 2.2) {
    final axis = across.abs();
    final digit =
        ((front || t < .78) && (axis - 3.3).abs() < 1.08) || axis < 1.08;
    if ((t - .47).abs() < .045 && axis < 3.6) return _bone | 0xfff0c3;
    final bone =
        t < .22 ? axis < 1.9 : (t < .47 ? (axis - 1.7).abs() < 1.18 : digit);
    if (bone && q < .62) return _bone | 0xfff0c3;
  }
  if ((z - lift).abs() < half - 2.7 && q < .45) return _tissue | 0x934669;
  if (q > .86 || z < lift - 1.4) return _skin | 0xd1ea75;
  final row = (y / 5).floor();
  final u = (across + (row.isEven ? 0 : 2.5)) % 5 - 2.5;
  final v = y % 5 - 2.5;
  if (_sq(u) + _sq(v) < 3.8) {
    return _skin | (q < .57 ? 0x2bcb8a : 0x7ce878);
  }
  return _skin | 0x148469;
}
