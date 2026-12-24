#!/usr/bin/env bash
# O Dart 3.4.3 neste Fedora não usa a CA do sistema e o pub get cai no bug
# de advisories. Este script aponta o Dart para o bundle de certificados.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

CERTS="/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem"
if [[ -f "$CERTS" ]]; then
  exec dart --root-certs-file="$CERTS" pub get "$@"
fi
exec dart pub get "$@"
