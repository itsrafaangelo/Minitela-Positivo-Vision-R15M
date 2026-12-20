#!/usr/bin/env bash
# Rasteriza os SVGs, compila o ACF e inicia o watch do build_runner.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

python3 tool/prepare_app_assets.py
exec dart run build_runner watch -d
