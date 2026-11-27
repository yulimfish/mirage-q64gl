#!/bin/sh
set -eu

if [ "$#" -ne 1 ]; then
    printf 'usage: Scripts/bundle-qemu.sh <canonical Mirage.app path>\n' >&2
    exit 2
fi

ROOT="$(/usr/bin/python3 - "$0" <<'PY'
import pathlib, sys
print(pathlib.Path(sys.argv[1]).resolve(strict=True).parent.parent)
PY
)"
APP="$1"
case "$APP" in /*) ;; *) printf 'error: app bundle path must be absolute\n' >&2; exit 1 ;; esac
QEMU_EXPECTED="$ROOT/External/qemu-miwear/build/qemu-system-arm"
QEMU="${QEMU_BINARY:-}"
if [ -z "$QEMU" ] || [ "${MIRAGE_QEMU:-}" != "$QEMU_EXPECTED" ] || [ "$QEMU" != "$QEMU_EXPECTED" ]; then
    printf 'error: QEMU_BINARY and MIRAGE_QEMU must equal this checkout’s QEMU path\n' >&2
    exit 1
fi
if [ ! -f "$QEMU" ] || [ -L "$QEMU" ] || [ ! -x "$QEMU" ]; then
    printf 'error: pinned QEMU is not a regular executable\n' >&2
    exit 1
fi
QEMU_CANONICAL="$(/usr/bin/python3 - "$QEMU" <<'PY'
import pathlib, sys
print(pathlib.Path(sys.argv[1]).resolve(strict=True))
PY
)"
if [ "$QEMU_CANONICAL" != "$QEMU" ]; then
    printf 'error: QEMU_BINARY is not canonical\n' >&2
    exit 1
fi

OTOOL="${OTOOL_EXECUTABLE:-}"
INSTALL_NAME_TOOL="${INSTALL_NAME_TOOL_EXECUTABLE:-}"
CODESIGN="${CODESIGN_EXECUTABLE:-}"
CP="${CP_EXECUTABLE:-}"
CHMOD="${CHMOD_EXECUTABLE:-}"
BASENAME="${BASENAME_EXECUTABLE:-}"
MKDIR="${MKDIR_EXECUTABLE:-}"
AWK="${AWK_EXECUTABLE:-}"
for tool in "$OTOOL" "$INSTALL_NAME_TOOL" "$CODESIGN" "$CP" "$CHMOD" "$BASENAME" "$MKDIR" "$AWK"; do
    case "$tool" in /*) ;; *) printf 'error: bundle tool paths must be pinned absolute executables\n' >&2; exit 1 ;; esac
    [ -f "$tool" ] && [ -x "$tool" ] && [ ! -L "$tool" ] || {
        printf 'error: invalid pinned bundle tool: %s\n' "$tool" >&2
        exit 1
    }
    tool_real="$(/usr/bin/python3 - "$tool" <<'PY'
import pathlib, sys
print(pathlib.Path(sys.argv[1]).resolve(strict=True))
PY
)"
    [ "$tool_real" = "$tool" ] || { printf 'error: bundle tool is not canonical: %s\n' "$tool" >&2; exit 1; }
done

APP_CANONICAL="$(/usr/bin/python3 - "$APP" <<'PY'
import pathlib, sys
print(pathlib.Path(sys.argv[1]).resolve(strict=True))
PY
)"
[ "$APP_CANONICAL" = "$APP" ] && [ -d "$APP/Contents" ] && [ ! -L "$APP" ] && [ ! -L "$APP/Contents" ] || {
    printf 'error: app bundle is not a canonical built product\n' >&2
    exit 1
}
DERIVED_ROOT="${Q64GL_DERIVED_DATA_DIR:-}"
[ -n "$DERIVED_ROOT" ] || { printf 'error: isolated DerivedData path is required\n' >&2; exit 1; }
/usr/bin/python3 - "$APP" "$DERIVED_ROOT" <<'PY'
import os, pathlib, sys
app = pathlib.Path(sys.argv[1]).resolve(strict=True)
derived = pathlib.Path(sys.argv[2]).resolve(strict=True)
if os.path.commonpath((str(app), str(derived))) != str(derived):
    raise SystemExit('app bundle is outside the current DerivedData directory')
PY

CONTENTS="$APP/Contents"
HELPERS="$CONTENTS/Helpers"
DEST="$HELPERS/qemu"
RESOURCES="$CONTENTS/Resources"
RES="$RESOURCES/qemu"
if [ ! -d "$RESOURCES" ] || [ -L "$RESOURCES" ] || [ -e "$DEST" ] || [ -L "$DEST" ] || [ -e "$RES" ] || [ -L "$RES" ]; then
    printf 'error: refusing existing or unsafe QEMU bundle output path\n' >&2
    exit 1
fi
if [ -e "$HELPERS" ] || [ -L "$HELPERS" ]; then
    [ -d "$HELPERS" ] && [ ! -L "$HELPERS" ] || { printf 'error: unsafe Helpers path\n' >&2; exit 1; }
else
    "$MKDIR" "$HELPERS"
fi
"$MKDIR" "$DEST"
"$MKDIR" "$DEST/bin" "$DEST/lib"
"$MKDIR" "$RES"

"$CP" -p "$QEMU" "$DEST/bin/qemu-system-arm"
"$CHMOD" u+w "$DEST/bin/qemu-system-arm"

KEYMAPS="$ROOT/External/qemu-miwear/pc-bios/keymaps"
if [ -d "$KEYMAPS" ] && [ ! -L "$KEYMAPS" ]; then
    [ ! -e "$RES/keymaps" ] && [ ! -L "$RES/keymaps" ] || {
        printf 'error: refusing existing keymap output\n' >&2
        exit 1
    }
    "$CP" -R "$KEYMAPS" "$RES/keymaps"
fi

queue="$DEST/bin/qemu-system-arm"
processed=' '
while [ -n "$queue" ]; do
    binary=${queue%%
*}
    if [ "$binary" = "$queue" ]; then queue=''; else queue=${queue#*
}; fi
    case "$processed" in *" $binary "*) continue ;; esac
    processed="$processed$binary "
    dependency_listing="$("$OTOOL" -L "$binary")"
    dependencies="$(printf '%s\n' "$dependency_listing" | "$AWK" 'NR > 1 { print $1 }')"
    while IFS= read -r dependency; do
        [ -n "$dependency" ] || continue
        case "$dependency" in /usr/lib/*|/System/*|@*) continue ;; esac
        [ -f "$dependency" ] || {
            printf 'error: non-system dependency is missing or unsafe: %s\n' "$dependency" >&2
            exit 1
        }
        dependency_real="$(/usr/bin/python3 - "$dependency" <<'PY'
import pathlib, sys
print(pathlib.Path(sys.argv[1]).resolve(strict=True))
PY
)"
        [ -f "$dependency_real" ] || { printf 'error: dependency target is not a regular file: %s\n' "$dependency" >&2; exit 1; }
        name=$("$BASENAME" "$dependency")
        destination="$DEST/lib/$name"
        if [ -e "$destination" ] || [ -L "$destination" ]; then
            printf 'error: dependency output already exists; refusing overwrite: %s\n' "$destination" >&2
            exit 1
        fi
        "$CP" -p "$dependency_real" "$destination"
        "$CHMOD" u+w "$destination"
        "$INSTALL_NAME_TOOL" -id "@rpath/$name" "$destination"
        "$INSTALL_NAME_TOOL" -change "$dependency" "@rpath/$name" "$binary"
        if [ -n "$queue" ]; then
            queue="$queue
$destination"
        else
            queue="$destination"
        fi
    done <<EOF
$dependencies
EOF
done

load_commands="$("$OTOOL" -l "$DEST/bin/qemu-system-arm")"
case "$load_commands" in *"path @executable_path/../lib "*) ;; *)
    "$INSTALL_NAME_TOOL" -add_rpath '@executable_path/../lib' "$DEST/bin/qemu-system-arm"
    ;;
esac
for binary in "$DEST"/lib/*.dylib "$DEST/bin/qemu-system-arm"; do
    [ -f "$binary" ] || continue
    "$CODESIGN" --force --sign - "$binary"
done
"$DEST/bin/qemu-system-arm" --version >/dev/null
printf 'bundled %s into the fresh Mirage.app product\n' "$("$BASENAME" "$QEMU")"
