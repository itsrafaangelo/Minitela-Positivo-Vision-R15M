import 'dart:io';

import 'format.dart';

List<String> pythonCommands({String? projectRoot}) {
  final bundled = <String>[];
  if (projectRoot != null) {
    final unix = File('$projectRoot/python/bin/python3');
    final windows = File('$projectRoot/python/python.exe');
    if (unix.existsSync()) {
      bundled.add(unix.path);
    }
    if (windows.existsSync()) {
      bundled.add(windows.path);
    }
  }
  return [
    ...bundled,
    if (Platform.isWindows) ...const [
      'python',
      'py',
      'python3'
    ] else ...const [
      'python3',
      'python',
    ],
  ];
}

Future<ProcessResult> runPython(
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
}) async {
  final commands = pythonCommands(projectRoot: workingDirectory);
  ProcessException? lastError;
  for (final command in commands) {
    try {
      return await Process.run(
        command,
        arguments,
        workingDirectory: workingDirectory,
        environment: environment,
      );
    } on ProcessException catch (error) {
      lastError = error;
    }
  }
  throw AppException(
    'Python não foi encontrado${lastError == null ? '' : ': ${lastError.message}'}.',
  );
}
