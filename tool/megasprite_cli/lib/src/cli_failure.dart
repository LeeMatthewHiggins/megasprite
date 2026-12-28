import 'package:mason_logger/mason_logger.dart';

/// An expected command failure. The runner owns stdout and stderr formatting.
final class CliFailure implements Exception {
  const CliFailure(this.code, this.message);

  final ExitCode code;
  final String message;
}
