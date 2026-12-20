#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
DIST="$ROOT/dist"
APPDIR="$DIST/Minitela.AppDir"
ICON="$ROOT/packaging/linux/minitela.png"

if [[ ! -x "$BUNDLE/minitela" ]]; then
  echo "Compile o app Linux antes: flutter build linux --release" >&2
  exit 1
fi

rm -rf "$APPDIR"
mkdir -p "$APPDIR/usr/bin" "$APPDIR/usr/share/applications" "$APPDIR/usr/share/icons/hicolor/256x256/apps"
cp -a "$BUNDLE/." "$APPDIR/usr/bin/"
cp "$ROOT/packaging/linux/minitela.desktop" "$APPDIR/usr/share/applications/minitela.desktop"
cp "$ROOT/packaging/linux/minitela.desktop" "$APPDIR/minitela.desktop"
cp "$ICON" "$APPDIR/usr/share/icons/hicolor/256x256/apps/minitela.png"
cp "$ICON" "$APPDIR/minitela.png"
cp "$ROOT/.env.example" "$APPDIR/usr/bin/.env.example"

cat > "$APPDIR/AppRun" <<'EOF'
#!/usr/bin/env bash
HERE="$(dirname "$(readlink -f "$0")")"
export LD_LIBRARY_PATH="$HERE/usr/bin/lib:${LD_LIBRARY_PATH:-}"
cd "$HERE/usr/bin"
exec "$HERE/usr/bin/minitela" "$@"
EOF
chmod +x "$APPDIR/AppRun" "$APPDIR/usr/bin/minitela"

TOOL="$DIST/appimagetool"
if [[ ! -x "$TOOL" ]]; then
  curl -L --fail -o "$TOOL" \
    https://github.com/AppImage/appimagetool/releases/download/continuous/appimagetool-x86_64.AppImage
  chmod +x "$TOOL"
fi

mkdir -p "$DIST"
ARCH=x86_64 "$TOOL" "$APPDIR" "$DIST/Minitela-x86_64.AppImage"
echo "gerado $DIST/Minitela-x86_64.AppImage"
