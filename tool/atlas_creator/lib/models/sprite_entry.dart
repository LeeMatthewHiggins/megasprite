import 'dart:typed_data';

class SpriteEntry {
  SpriteEntry({required this.identifier, required this.bytes});

  final String identifier;
  final Uint8List bytes;
}
