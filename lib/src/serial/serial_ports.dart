import 'dart:io';

/// Porta serial encontrada no computador, com o nome USB quando existir.
class SerialPortInfo {
  const SerialPortInfo({
    required this.path,
    required this.nodeName,
    required this.label,
    this.vendor,
    this.model,
    this.serial,
    this.byId,
    this.nodePresent = true,
  });

  final String path;
  final String nodeName;
  final String label;
  final String? vendor;
  final String? model;
  final String? serial;
  final String? byId;
  final bool nodePresent;
}

List<SerialPortInfo> listLinuxSerialDevices({
  String sysClassTty = '/sys/class/tty',
  String devDir = '/dev',
  String byIdDir = '/dev/serial/by-id',
}) {
  final names = <String>{};
  names.addAll(_ttyNamesFromSysfs(sysClassTty));
  names.addAll(_ttyNamesFromDev(devDir, sysClassTty));
  names.addAll(_ttyNamesFromById(byIdDir));

  final devices = names.map((name) {
    return describeLinuxSerialPort(
      '$devDir/$name',
      sysClassTty: sysClassTty,
      devDir: devDir,
      byIdDir: byIdDir,
    );
  }).toList()
    ..sort((left, right) => left.nodeName.compareTo(right.nodeName));
  return devices;
}

List<String> listLinuxSerialPortPaths({
  String sysClassTty = '/sys/class/tty',
  String devDir = '/dev',
  String byIdDir = '/dev/serial/by-id',
}) {
  return [
    for (final device in listLinuxSerialDevices(
      sysClassTty: sysClassTty,
      devDir: devDir,
      byIdDir: byIdDir,
    ))
      device.path,
  ];
}

SerialPortInfo describeLinuxSerialPort(
  String path, {
  String sysClassTty = '/sys/class/tty',
  String devDir = '/dev',
  String byIdDir = '/dev/serial/by-id',
}) {
  final nodeName = _nodeName(path);
  final identity = readLinuxSerialIdentity(
    nodeName,
    sysClassTty: sysClassTty,
    byIdDir: byIdDir,
  );
  final nodePresent = linuxSerialNodePresent(path);
  return SerialPortInfo(
    path: path.startsWith(devDir) ? path : '$devDir/$nodeName',
    nodeName: nodeName,
    vendor: identity.vendor,
    model: identity.model,
    serial: identity.serial,
    byId: identity.byId,
    nodePresent: nodePresent,
    label: linuxSerialPortLabel(
      nodeName: nodeName,
      vendor: identity.vendor,
      model: identity.model,
      serial: identity.serial,
      nodePresent: nodePresent,
    ),
  );
}

String serialPortDisplayName(String path) {
  if (Platform.isWindows) {
    return path;
  }
  return describeLinuxSerialPort(path).label;
}

String linuxSerialPortLabel({
  required String nodeName,
  String? vendor,
  String? model,
  String? serial,
  bool nodePresent = true,
}) {
  final parts = <String>[];
  final usbName = [
    if (vendor != null && vendor.isNotEmpty) vendor,
    if (model != null && model.isNotEmpty && model != vendor) model,
  ].join(' ');
  if (usbName.isNotEmpty) {
    parts.add(usbName);
  }
  if (serial != null && serial.isNotEmpty) {
    parts.add(serial);
  }
  parts.add(nodeName);
  if (!nodePresent) {
    parts.add('sem nó em /dev');
  }
  return parts.join(' · ');
}

class LinuxSerialIdentity {
  const LinuxSerialIdentity({
    this.vendor,
    this.model,
    this.serial,
    this.byId,
  });

  final String? vendor;
  final String? model;
  final String? serial;
  final String? byId;
}

LinuxSerialIdentity readLinuxSerialIdentity(
  String nodeName, {
  String sysClassTty = '/sys/class/tty',
  String byIdDir = '/dev/serial/by-id',
}) {
  String? vendor;
  String? model;
  String? serial;

  var directory =
      Directory(_resolvedDevicePath('$sysClassTty/$nodeName/device'));
  for (var depth = 0; depth < 6; depth++) {
    vendor ??= _readTrim('${directory.path}/manufacturer');
    model ??= _readTrim('${directory.path}/product');
    serial ??= _readTrim('${directory.path}/serial');
    if (vendor != null && model != null && serial != null) {
      break;
    }
    final parent = directory.parent;
    if (parent.path == directory.path) {
      break;
    }
    directory = parent;
  }

  final byId = _byIdForNode(nodeName, byIdDir);
  if (byId != null && (vendor == null || model == null || serial == null)) {
    final parsed = parseUsbByIdName(_nodeName(byId));
    vendor ??= parsed.vendor;
    model ??= parsed.model;
    serial ??= parsed.serial;
  }

  return LinuxSerialIdentity(
    vendor: vendor,
    model: model,
    serial: serial,
    byId: byId,
  );
}

LinuxSerialIdentity parseUsbByIdName(String name) {
  var value = name;
  if (value.startsWith('usb-')) {
    value = value.substring(4);
  }
  final iface = RegExp(r'-if\d+$');
  value = value.replaceFirst(iface, '');
  final parts = value.split('_').where((part) => part.isNotEmpty).toList();
  if (parts.isEmpty) {
    return const LinuxSerialIdentity();
  }
  if (parts.length == 1) {
    return LinuxSerialIdentity(model: parts.first);
  }
  if (parts.length == 2) {
    return LinuxSerialIdentity(vendor: parts[0], model: parts[1]);
  }
  return LinuxSerialIdentity(
    vendor: parts.first,
    serial: parts.last,
    model: parts.sublist(1, parts.length - 1).join('_'),
  );
}

bool linuxSerialNodePresent(String path) {
  try {
    // No Dart, typeSync devolve notFound para dispositivo de caractere.
    return File(path).existsSync();
  } on FileSystemException {
    return false;
  }
}

/// Sobrescrito nos testes de widget, onde a porta falsa não existe em /dev.
bool Function(String path)? debugSerialPortReady;

bool serialPortReady(String path) {
  final override = debugSerialPortReady;
  if (override != null) {
    return override(path);
  }
  if (Platform.isWindows) {
    return true;
  }
  return linuxSerialNodePresent(path);
}

String resolveLinuxSerialOpenPath(
  String path, {
  String byIdDir = '/dev/serial/by-id',
}) {
  if (linuxSerialNodePresent(path)) {
    return path;
  }
  final nodeName = _nodeName(path);
  final byId = _byIdForNode(nodeName, byIdDir);
  if (byId != null && linuxSerialNodePresent(byId)) {
    return byId;
  }
  return path;
}

String missingLinuxSerialNodeMessage(String path) {
  final info = describeLinuxSerialPort(path);
  final usb = [
    if (info.vendor != null) info.vendor,
    if (info.model != null) info.model,
  ].join(' ');
  final who = usb.isEmpty ? info.nodeName : '$usb (${info.nodeName})';
  return '$who foi encontrado, mas ${info.path} não existe. '
      'Desconecte e reconecte o USB da minitela.';
}

Set<String> _ttyNamesFromSysfs(String sysClassTty) {
  final directory = Directory(sysClassTty);
  if (!directory.existsSync()) {
    return {};
  }
  final names = <String>{};
  for (final entity in directory.listSync()) {
    final name = _nodeName(entity.path);
    if (name.startsWith('ttyACM')) {
      names.add(name);
    }
  }
  return names;
}

Set<String> _ttyNamesFromDev(String devDir, String sysClassTty) {
  final directory = Directory(devDir);
  if (!directory.existsSync()) {
    return {};
  }
  final names = <String>{};
  for (final entity in directory.listSync()) {
    final name = _nodeName(entity.path);
    if (name.startsWith('ttyUSB')) {
      names.add(name);
      continue;
    }
    if (!name.startsWith('ttyACM')) {
      continue;
    }
    if (!Directory('$sysClassTty/$name').existsSync()) {
      continue;
    }
    names.add(name);
  }
  return names;
}

Set<String> _ttyNamesFromById(String byIdDir) {
  final directory = Directory(byIdDir);
  if (!directory.existsSync()) {
    return {};
  }
  final names = <String>{};
  for (final entity in directory.listSync()) {
    final target = _linkTargetName(entity);
    if (target == null) {
      continue;
    }
    if (target.startsWith('ttyACM') || target.startsWith('ttyUSB')) {
      names.add(target);
    }
  }
  return names;
}

String? _byIdForNode(String nodeName, String byIdDir) {
  final directory = Directory(byIdDir);
  if (!directory.existsSync()) {
    return null;
  }
  for (final entity in directory.listSync()) {
    if (_linkTargetName(entity) == nodeName) {
      return entity.path;
    }
  }
  return null;
}

String? _linkTargetName(FileSystemEntity entity) {
  try {
    if (entity is Link) {
      return _nodeName(entity.targetSync());
    }
    final target = Link(entity.path).targetSync();
    return _nodeName(target);
  } on FileSystemException {
    return null;
  }
}

String _resolvedDevicePath(String path) {
  try {
    final link = Link(path);
    if (link.existsSync()) {
      return link.resolveSymbolicLinksSync();
    }
  } on FileSystemException {
    // O caminho pode ser um diretório comum nos testes.
  }
  return path;
}

String? _readTrim(String path) {
  try {
    final file = File(path);
    if (!file.existsSync()) {
      return null;
    }
    final text = file.readAsStringSync().trim();
    return text.isEmpty ? null : text;
  } on FileSystemException {
    return null;
  }
}

String _nodeName(String path) {
  final normalized = path.replaceAll('\\', '/');
  final parts = normalized.split('/').where((part) => part.isNotEmpty);
  return parts.isEmpty ? path : parts.last;
}
