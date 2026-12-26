import 'dart:io';

import 'package:flutter/services.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../protocol/registers.dart';

const trayIconAsset = 'assets/tray/minitela.png';
const _linuxTrayChannel = MethodChannel('minitela/tray');

/// Páginas que o menu da bandeja envia para a minitela.
const trayPages = <({int id, String label})>[
  (id: pageSystemDetail, label: 'Sistema'),
  (id: pageNotes, label: 'Notas'),
  (id: pageMonitor, label: 'Monitor'),
  (id: pageClimate, label: 'Clima'),
  (id: pageGif1, label: 'GIF 1'),
  (id: pageGif2, label: 'GIF 2'),
  (id: pageGif3, label: 'GIF 3'),
];

List<({String key, String label, bool separator})> trayMenuEntries() {
  return [
    (key: 'open', label: 'Abrir', separator: false),
    (key: '', label: '', separator: true),
    for (final page in trayPages)
      (key: 'page-${page.id}', label: page.label, separator: false),
    (key: '', label: '', separator: true),
    (key: 'quit', label: 'Fechar', separator: false),
  ];
}

Menu buildTrayMenu({
  required Future<void> Function() onOpen,
  required Future<void> Function(int page) onShowPage,
  required Future<void> Function() onQuit,
}) {
  return Menu(
    items: [
      for (final entry in trayMenuEntries())
        if (entry.separator)
          MenuItem.separator()
        else
          MenuItem(
            key: entry.key,
            label: entry.label,
            onClick: (_) {
              if (entry.key == 'open') {
                onOpen();
              } else if (entry.key == 'quit') {
                onQuit();
              } else if (entry.key.startsWith('page-')) {
                onShowPage(int.parse(entry.key.substring(5)));
              }
            },
          ),
    ],
  );
}

String linuxTrayIconPath() {
  final executableDir = File(Platform.resolvedExecutable).parent.path;
  return '$executableDir/data/flutter_assets/$trayIconAsset';
}

class MinitelaTray with TrayListener, WindowListener {
  MinitelaTray({
    required this.onShowPage,
  });

  final Future<void> Function(int page) onShowPage;
  bool _started = false;

  Future<void> start() async {
    if (_started || Platform.environment.containsKey('FLUTTER_TEST')) {
      return;
    }
    _started = true;
    windowManager.addListener(this);
    await windowManager.setPreventClose(true);
    if (Platform.isLinux) {
      _linuxTrayChannel.setMethodCallHandler(_onLinuxTrayCall);
      await _linuxTrayChannel.invokeMethod<void>('start', {
        'icon': linuxTrayIconPath(),
        'items': [
          for (final entry in trayMenuEntries())
            {
              'type': entry.separator ? 'separator' : 'normal',
              'key': entry.key,
              'label': entry.label,
            },
        ],
      });
      return;
    }
    trayManager.addListener(this);
    await trayManager.setIcon(trayIconAsset);
    await trayManager.setToolTip('Minitela');
    await trayManager.setContextMenu(
      buildTrayMenu(
        onOpen: showWindow,
        onShowPage: _showPageFromTray,
        onQuit: quit,
      ),
    );
  }

  Future<void> dispose() async {
    if (!_started) {
      return;
    }
    windowManager.removeListener(this);
    if (Platform.isLinux) {
      _linuxTrayChannel.setMethodCallHandler(null);
      await _linuxTrayChannel.invokeMethod<void>('destroy');
    } else {
      trayManager.removeListener(this);
      await trayManager.destroy();
    }
    _started = false;
  }

  Future<void> showWindow() async {
    await windowManager.show();
    await windowManager.focus();
  }

  Future<void> quit() async {
    await dispose();
    await windowManager.setPreventClose(false);
    await windowManager.destroy();
  }

  Future<void> _showPageFromTray(int page) async {
    await showWindow();
    await onShowPage(page);
  }

  Future<void> _onLinuxTrayCall(MethodCall call) async {
    if (call.method == 'onActivate') {
      await showWindow();
      return;
    }
    if (call.method != 'onMenuItem') {
      return;
    }
    final key = (call.arguments as Map?)?['key'] as String? ?? '';
    if (key == 'open') {
      await showWindow();
    } else if (key == 'quit') {
      await quit();
    } else if (key.startsWith('page-')) {
      await _showPageFromTray(int.parse(key.substring(5)));
    }
  }

  @override
  void onWindowClose() {
    windowManager.hide();
  }

  @override
  void onTrayIconMouseDown() {
    showWindow();
  }

  @override
  void onTrayIconRightMouseDown() {
    trayManager.popUpContextMenu();
  }
}
