import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:minitela/src/config/settings_store.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('minitela-settings-');
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  test('grava e lê a chave e a cidade no arquivo local', () async {
    final store = SettingsStore(file: File('${root.path}/settings.json'));
    await store.save(
      const AppSettings(
        apiKey: 'chave',
        city: 'Maricá',
        state: 'RJ',
        country: 'BR',
        apiPromptSeen: true,
        autostartPromptSeen: true,
      ),
    );

    final loaded = await store.load();
    expect(loaded.apiKey, 'chave');
    expect(loaded.city, 'Maricá');
    expect(loaded.state, 'RJ');
    expect(loaded.country, 'BR');
    expect(loaded.apiPromptSeen, isTrue);
    expect(loaded.autostartPromptSeen, isTrue);
    expect(loaded.hasApiKey, isTrue);
  });

  test('devolve valores vazios quando o arquivo ainda não existe', () async {
    final store = SettingsStore(file: File('${root.path}/missing.json'));
    final loaded = await store.load();
    expect(loaded.hasApiKey, isFalse);
    expect(loaded.city, isEmpty);
    expect(loaded.apiPromptSeen, isFalse);
    expect(loaded.autostartPromptSeen, isFalse);
  });

  test('escolhe o diretório de configuração do usuário', () {
    final file = defaultSettingsFile();
    expect(file.path, contains('minitela'));
    expect(file.path, endsWith('settings.json'));
  });
}
