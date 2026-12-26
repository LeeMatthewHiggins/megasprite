/// Base exception for failures while building or exchanging atlas data.
abstract class MegaSpriteException implements Exception {
  /// Records a readable description of the failed operation.
  MegaSpriteException(this.message);

  /// Diagnostic detail without the exception type prefix.
  final String message;

  String get _typeName;

  @override
  String toString() => '$_typeName: $message';
}

/// An image could not be decoded, read or packed, or an identifier was reused.
class AtlasBuildException extends MegaSpriteException {
  /// Describes the input or operation that prevented the build.
  AtlasBuildException(super.message);

  @override
  String get _typeName => 'AtlasBuildException';
}

/// A page could not be encoded as PNG or the ZIP could not be created.
class ZipAtlasExportException extends MegaSpriteException {
  /// Describes the failed encoding operation.
  ZipAtlasExportException(super.message);

  @override
  String get _typeName => 'ZipAtlasExportException';
}

/// An atlas archive or its referenced metadata or images could not be loaded.
class ZipAtlasException extends MegaSpriteException {
  /// Describes the invalid archive, descriptor, frame or page.
  ZipAtlasException(super.message);

  @override
  String get _typeName => 'ZipAtlasException';
}
