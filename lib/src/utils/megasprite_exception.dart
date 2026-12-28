/// Base exception for failures while building or exchanging atlas data.
abstract class MegaSpriteException implements Exception {
  MegaSpriteException(this.message);

  /// Diagnostic detail without the exception type prefix.
  final String message;

  String get _typeName;

  @override
  String toString() => '$_typeName: $message';
}

/// An image could not be decoded, read or packed, or an identifier was reused.
class AtlasBuildException extends MegaSpriteException {
  AtlasBuildException(super.message);

  @override
  String get _typeName => 'AtlasBuildException';
}

/// A page could not be encoded as PNG or the ZIP could not be created.
class ZipAtlasExportException extends MegaSpriteException {
  ZipAtlasExportException(super.message);

  @override
  String get _typeName => 'ZipAtlasExportException';
}

/// An atlas archive or its referenced metadata or images could not be loaded.
class ZipAtlasException extends MegaSpriteException {
  ZipAtlasException(super.message);

  @override
  String get _typeName => 'ZipAtlasException';
}
