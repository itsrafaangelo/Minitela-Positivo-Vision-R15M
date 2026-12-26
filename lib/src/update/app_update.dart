import 'dart:io';

import 'package:dio/dio.dart';

import '../config/app_version.dart';
import '../net/tls.dart';

class AppRelease {
  const AppRelease({
    required this.version,
    required this.tag,
    required this.pageUrl,
    this.appImageUrl,
    this.setupUrl,
  });

  final String version;
  final String tag;
  final String pageUrl;
  final String? appImageUrl;
  final String? setupUrl;

  String? assetUrl({required bool windows}) => windows ? setupUrl : appImageUrl;
}

/// Compara versões `maior.menor.correção`, ignorando o sufixo `+build`.
int compareAppVersions(String left, String right) {
  List<int> parts(String value) {
    final core = value.trim().replaceFirst(RegExp(r'^v'), '').split('+').first;
    return [
      for (final piece in core.split('.')) int.tryParse(piece) ?? 0,
    ];
  }

  final a = parts(left);
  final b = parts(right);
  final length = a.length > b.length ? a.length : b.length;
  for (var i = 0; i < length; i++) {
    final delta = (i < a.length ? a[i] : 0) - (i < b.length ? b[i] : 0);
    if (delta != 0) {
      return delta;
    }
  }
  return 0;
}

String normalizeReleaseVersion(String raw) {
  final trimmed = raw.trim().replaceFirst(RegExp(r'^v'), '');
  return trimmed.split('+').first;
}

AppRelease? parseGitHubRelease(Map<String, dynamic> json) {
  final tag = json['tag_name'];
  if (tag is! String || tag.trim().isEmpty) {
    return null;
  }
  final assets = json['assets'];
  String? appImage;
  String? setup;
  if (assets is List) {
    for (final asset in assets) {
      if (asset is! Map) {
        continue;
      }
      final name = '${asset['name'] ?? ''}';
      final url = asset['browser_download_url'];
      if (url is! String || url.isEmpty) {
        continue;
      }
      if (name.endsWith('.AppImage') && !name.endsWith('.zsync')) {
        appImage = url;
      } else if (name.toLowerCase().endsWith('.exe')) {
        setup = url;
      }
    }
  }
  final html = json['html_url'];
  return AppRelease(
    version: normalizeReleaseVersion(tag),
    tag: tag,
    pageUrl:
        html is String && html.isNotEmpty ? html : githubReleaseTagUrl(tag),
    appImageUrl: appImage,
    setupUrl: setup,
  );
}

class AppUpdateClient {
  AppUpdateClient({Dio? dio, this.installedVersion = appVersion})
      : _dio = dio ?? createDio();

  final Dio _dio;
  final String installedVersion;

  Future<AppRelease?> latest() async {
    final response = await _dio.get<Map<String, dynamic>>(
      'https://api.github.com/repos/$githubRepo/releases/latest',
    );
    final data = response.data;
    if (data == null) {
      return null;
    }
    return parseGitHubRelease(data);
  }

  Future<AppRelease?> availableUpdate() async {
    if (Platform.environment.containsKey('FLUTTER_TEST')) {
      return null;
    }
    try {
      final release = await latest();
      if (release == null) {
        return null;
      }
      if (compareAppVersions(release.version, installedVersion) > 0) {
        return release;
      }
    } catch (_) {}
    return null;
  }

  Future<File> download(AppRelease release) async {
    final url = release.assetUrl(windows: Platform.isWindows);
    if (url == null) {
      throw StateError(
          'A release ${release.tag} não tem o instalador desta plataforma.');
    }
    final name =
        Platform.isWindows ? 'Minitela-Setup.exe' : 'Minitela-x86_64.AppImage';
    final dir = await Directory.systemTemp.createTemp('minitela-update-');
    final file = File('${dir.path}/$name');
    await _dio.download(
      url,
      file.path,
      options: Options(
        headers: const {'Accept': 'application/octet-stream'},
        followRedirects: true,
      ),
    );
    if (!Platform.isWindows) {
      await Process.run('chmod', ['+x', file.path]);
    }
    return file;
  }

  Future<void> open(File file) async {
    if (Platform.isWindows) {
      await Process.start(file.path, const [], mode: ProcessStartMode.detached);
      return;
    }
    await Process.start(file.path, const [], mode: ProcessStartMode.detached);
  }
}
