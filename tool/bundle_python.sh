#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="${1:-$ROOT/dist/python-runtime}"
CACHE="$ROOT/dist/python-cache"
RELEASE="20261215"
PYTHON_VERSION="3.13.18"
ARCHIVE="cpython-${PYTHON_VERSION}+${RELEASE}-x86_64-unknown-linux-gnu-install_only_stripped.tar.gz"
URL="https://github.com/astral-sh/python-build-standalone/releases/download/${RELEASE}/${ARCHIVE}"

mkdir -p "$CACHE"
if [[ ! -x "$DEST/bin/python3" ]]; then
  if [[ ! -f "$CACHE/$ARCHIVE" ]]; then
    curl -L --fail -o "$CACHE/$ARCHIVE" "$URL"
  fi
  rm -rf "$DEST"
  mkdir -p "$DEST"
  tar -xzf "$CACHE/$ARCHIVE" -C "$DEST" --strip-components=1
fi

"$DEST/bin/python3" -m pip install --disable-pip-version-check --no-cache-dir 'pillow>=10'
"$DEST/bin/python3" -c 'from PIL import Image; print("pillow", Image.__version__)'
echo "python em $DEST"
