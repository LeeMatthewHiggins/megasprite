/// Reserved effect identifiers for application metadata.
///
/// The built-in painters do not interpret these identifiers.
enum SpriteEffect {
  /// No effect.
  none(0),

  /// Reserved slot 1.
  effect1(1),

  /// Reserved slot 2.
  effect2(2),

  /// Reserved slot 3.
  effect3(3),

  /// Reserved slot 4.
  effect4(4),

  /// Reserved slot 5.
  effect5(5),

  /// Reserved slot 6.
  effect6(6),

  /// Reserved slot 7.
  effect7(7);

  const SpriteEffect(this.value);

  /// Numeric identifier in the range 0–7.
  final int value;
}
