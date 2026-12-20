import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

/// Caminhos de CA que o Dart 3.4 e o Flutter 3.22 encontram no Linux.
const _knownBundles = [
  '/etc/pki/tls/certs/ca-bundle.crt',
  '/etc/ssl/certs/ca-certificates.crt',
  '/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem',
  '/etc/ssl/cert.pem',
];

/// No Fedora 45 o arquivo legado `/etc/pki/tls/certs/ca-bundle.crt` não existe
/// e `/etc/ssl/certs` não tem os atalhos hashed. Sem este ajuste o handshake
/// falha com `CERTIFICATE_VERIFY_FAILED`.
Dio createDio() {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 12),
      headers: const {'Accept': 'application/json'},
    ),
  );
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: createHttpClient,
  );
  return dio;
}

HttpClient createHttpClient() {
  final context = SecurityContext(withTrustedRoots: true);
  final bundle = _caBundle();
  if (bundle != null) {
    try {
      context.setTrustedCertificates(bundle.path);
    } on TlsException {
      // O contexto padrão segue valendo quando o arquivo já foi carregado.
    }
  }
  return HttpClient(context: context);
}

File? _caBundle() {
  for (final path in _knownBundles) {
    final file = File(path);
    if (file.existsSync()) {
      return file;
    }
  }
  return null;
}
