#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
BUNDLE="$ROOT/build/linux/x64/release/bundle"
DIST="$ROOT/dist"
APPDIR="$DIST/Minitela.AppDir"
ICON="$ROOT/packaging/linux/minitela.png"
APPIMAGE="$DIST/Minitela-x86_64.AppImage"
UPDATE_INFO="gh-releases-zsync|itsrafaangelo|Minitela-Positivo-Vision-R15M|latest|Minitela-x86_64.AppImage.zsync"

if [[ ! -x "$BUNDLE/minitela" ]]; then
  echo "Compile o app Linux antes: flutter build linux --release" >&2
  exit 1
fi

if ! command -v zsyncmake >/dev/null; then
  echo "Instale o zsync para gravar as informações de atualização do AppImage." >&2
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
rm -f "$APPIMAGE" "$APPIMAGE.zsync" "$ROOT/Minitela-x86_64.AppImage.zsync"
ARCH=x86_64 "$TOOL" -u "$UPDATE_INFO" "$APPDIR" "$APPIMAGE"

# O zsyncmake grava o .zsync no diretório atual, com o nome do AppImage.
if [[ -f "$ROOT/Minitela-x86_64.AppImage.zsync" && ! -f "$APPIMAGE.zsync" ]]; then
  mv "$ROOT/Minitela-x86_64.AppImage.zsync" "$APPIMAGE.zsync"
fi
if [[ ! -f "$APPIMAGE.zsync" ]]; then
  zsyncmake -u "Minitela-x86_64.AppImage" -o "$APPIMAGE.zsync" "$APPIMAGE"
fi
if [[ ! -f "$APPIMAGE.zsync" ]]; then
  echo "Não foi possível gerar $APPIMAGE.zsync" >&2
  exit 1
fi

echo "gerado $APPIMAGE"
echo "atualização: $UPDATE_INFO"
