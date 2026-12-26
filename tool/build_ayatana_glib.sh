#!/usr/bin/env bash
# Compila a libayatana-appindicator-glib 2.0.3 para o runner Linux.
# O Fedora 45 e o Ubuntu 22.04 do CI ainda não empacotam essa biblioteca.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VERSION="2.0.3"
PREFIX="$ROOT/build/ayatana-glib"
SRC_DIR="$ROOT/build/ayatana-glib-src/libayatana-appindicator-glib-$VERSION"
STAMP="$PREFIX/lib/libayatana-appindicator-glib.so.2"
ARCHIVE="$ROOT/build/ayatana-glib-src/libayatana-appindicator-glib-$VERSION.tar.gz"
URL="https://github.com/AyatanaIndicators/libayatana-appindicator-glib/archive/refs/tags/$VERSION.tar.gz"

if [[ -f "$STAMP" && -f "$PREFIX/include/libayatana-appindicator-glib/ayatana-appindicator.h" ]]; then
  exit 0
fi

need() {
  command -v "$1" >/dev/null || {
    echo "Falta $1 para compilar a libayatana-appindicator-glib." >&2
    exit 1
  }
}

need curl
need tar
need gcc
need pkg-config
need glib-mkenums
need glib-genmarshal
pkg-config --exists gio-2.0

mkdir -p "$ROOT/build/ayatana-glib-src" "$PREFIX/lib" "$PREFIX/include/libayatana-appindicator-glib"

if [[ ! -d "$SRC_DIR" ]]; then
  curl -L --fail -o "$ARCHIVE" "$URL"
  tar -xzf "$ARCHIVE" -C "$ROOT/build/ayatana-glib-src"
fi

# O GNOME lê o menu pelo caminho indicado em Menu. A 2.0.3 aponta para o
# objeto com org.gtk.Menus, que o AppIndicator do GNOME não desenha. O runner
# exporta com.canonical.dbusmenu em <caminho>/dbusmenu.
python3 - "$SRC_DIR/src/ayatana-appindicator.c" <<'PY'
from pathlib import Path
import sys
path = Path(sys.argv[1])
text = path.read_text()
old = '''        GVariant *pValue = g_variant_new ("o", pPrivate->sPath);

        return pValue;'''
new = '''        gchar *sMenuPath = g_strdup_printf ("%s/dbusmenu", pPrivate->sPath);
        GVariant *pValue = g_variant_new ("o", sMenuPath);
        g_free (sMenuPath);

        return pValue;'''
if old not in text:
    if "sMenuPath" not in text:
        raise SystemExit("Não achei a propriedade Menu para apontar ao dbusmenu.")
else:
    path.write_text(text.replace(old, new, 1))
PY

GEN="$ROOT/build/ayatana-glib-src/gen"
rm -rf "$GEN"
mkdir -p "$GEN"

glib-mkenums \
  --template "$SRC_DIR/src/ayatana-appindicator-enum-types.h.in" \
  "$SRC_DIR/src/ayatana-appindicator.h" \
  --output "$GEN/ayatana-appindicator-enum-types.h"
glib-mkenums \
  --template "$SRC_DIR/src/ayatana-appindicator-enum-types.c.in" \
  "$SRC_DIR/src/ayatana-appindicator.h" \
  --output "$GEN/ayatana-appindicator-enum-types.c"
glib-genmarshal \
  --prefix=_application_service_marshal \
  --header "$SRC_DIR/src/application-service-marshal.list" \
  --output "$GEN/application-service-marshal.h"
glib-genmarshal \
  --prefix=_application_service_marshal \
  --body "$SRC_DIR/src/application-service-marshal.list" \
  --include-header=application-service-marshal.h \
  --output "$GEN/application-service-marshal.c"

python3 - "$SRC_DIR/src" "$GEN" <<'PY'
from pathlib import Path
import sys
src = Path(sys.argv[1])
gen = Path(sys.argv[2])

def emit(xml_name: str, symbol: str) -> None:
    raw = (src / xml_name).read_text()
    escaped = raw.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n\"\n\"")
    (gen / f"{xml_name}.h").write_text(f"extern const char * {symbol};\n")
    (gen / f"{xml_name}.c").write_text(f'const char * {symbol} =\n"{escaped}";\n')

emit("notification-item.xml", "_notification_item")
emit("notification-watcher.xml", "_notification_watcher")
PY

CFLAGS="$(pkg-config --cflags gio-2.0 gobject-2.0)"
LIBS="$(pkg-config --libs gio-2.0 gobject-2.0)"

gcc -fPIC -shared -O2 -Wall \
  -DG_LOG_DOMAIN=\"libayatana-appindicator-glib\" \
  -I"$SRC_DIR/src" -I"$GEN" $CFLAGS \
  "$SRC_DIR/src/ayatana-appindicator.c" \
  "$GEN/ayatana-appindicator-enum-types.c" \
  "$GEN/application-service-marshal.c" \
  "$GEN/notification-item.xml.c" \
  "$GEN/notification-watcher.xml.c" \
  $LIBS \
  -Wl,-soname,libayatana-appindicator-glib.so.2 \
  -o "$PREFIX/lib/libayatana-appindicator-glib.so.2.0.3"

ln -sfn libayatana-appindicator-glib.so.2.0.3 "$PREFIX/lib/libayatana-appindicator-glib.so.2"
ln -sfn libayatana-appindicator-glib.so.2 "$PREFIX/lib/libayatana-appindicator-glib.so"
cp "$SRC_DIR/src/ayatana-appindicator.h" "$PREFIX/include/libayatana-appindicator-glib/"
cp "$GEN/ayatana-appindicator-enum-types.h" "$PREFIX/include/libayatana-appindicator-glib/"

echo "libayatana-appindicator-glib $VERSION em $PREFIX"
