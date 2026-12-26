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
bash "$ROOT/tool/bundle_python.sh" "$ROOT/dist/python-runtime"
python3 "$ROOT/tool/stage_runtime.py" "$APPDIR/usr/share/minitela"
test -x "$APPDIR/usr/share/minitela/python/bin/python3"
"$APPDIR/usr/share/minitela/python/bin/python3" -c 'from PIL import Image'
python3 - <<'PY'
import zipfile
from pathlib import Path
root = Path("dist/Minitela.AppDir/usr/share/minitela")
with zipfile.ZipFile(root / "ahmi/factory/file.zip") as archive:
    original = archive.read("1i1h1e37393671471.gif")
slot = (root / "assets/gifs/slot-1.gif").read_bytes()
if slot != original:
    raise SystemExit("Os GIFs empacotados não são os originais de fábrica.")
acf = root / "assets/acf/Texture.acf"
if not acf.is_file() or acf.stat().st_size < 100_000:
    raise SystemExit("O AppImage ficou sem o Texture.acf compilado.")
PY

# O plugin da bandeja liga em libayatana-appindicator3 ou libappindicator3.
# Sem essas bibliotecas o AppImage nem abre, mesmo sem usar a bandeja.
bundle_indicator_libs() {
  local plugin="$BUNDLE/lib/libtray_manager_plugin.so"
  local dest="$APPDIR/usr/bin/lib"
  local queue=()
  local seen=" "
  local lib base dep

  if [[ ! -f "$plugin" ]]; then
    return
  fi

  mkdir -p "$dest"
  queue+=("$plugin")
  while ((${#queue[@]})); do
    lib="${queue[0]}"
    queue=("${queue[@]:1}")
    while read -r dep; do
      [[ -f "$dep" ]] || continue
      base="$(basename "$dep")"
      case "$base" in
        libayatana-*|libappindicator*|libindicator*|libdbusmenu-*|libdbus-glib-*|libido-*)
          ;;
        *)
          continue
          ;;
      esac
      if [[ "$seen" == *" $base "* ]]; then
        continue
      fi
      seen+="$base "
      cp -L "$dep" "$dest/$base"
      queue+=("$dest/$base")
    done < <(ldd "$lib" | awk '/=> \// {print $3}')
  done
}
bundle_indicator_libs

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
