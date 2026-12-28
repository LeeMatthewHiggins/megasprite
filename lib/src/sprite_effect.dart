/// Reserved effect identifiers for application metadata.
///
/// The built-in painters do not interpret these identifiers.
enum SpriteEffect {
  none(0),

  effect1(1),

  effect2(2),

  effect3(3),

  effect4(4),

  effect5(5),

  effect6(6),

  effect7(7);

  const SpriteEffect(this.value);

  /// Numeric identifier in the range 0–7.
  final int value;
}
