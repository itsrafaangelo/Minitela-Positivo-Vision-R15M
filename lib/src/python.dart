import 'dart:io';

import 'format.dart';

Future<ProcessResult> runPython(
  List<String> arguments, {
  String? workingDirectory,
}) async {
  final commands = Platform.isWindows
      ? const ['python', 'py', 'python3']
      : const ['python3', 'python'];
  ProcessException? lastError;
  for (final command in commands) {
    try {
      return await Process.run(
        command,
        arguments,
        workingDirectory: workingDirectory,
      );
    } on ProcessException catch (error) {
      lastError = error;
    }
  }
  throw AppException(
    'Python não foi encontrado${lastError == null ? '' : ': ${lastError.message}'}.',
  );
}
