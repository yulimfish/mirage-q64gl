# Q64GL development notes

This is an experimental emulator configuration for Xiaomi Watch Q64 firmware
4.200.084 (and legacy 4.200.026), not a description of physical hardware.
Firmware is not included; you must provide your own full OTA archive and comply
with its license.

## 4.200.084 QEMU changes (`q64gl-4.200.084-qemu.patch`)

Based on `AstralSightStudios/qemu-miwear` `dp-1700-exp` commit `492a2fb92b`:

- `hw/arm/best1700.c` & `hw/misc/best1700_bthrom.c`: Added `rom_rev = 2`
  detection (`target == 0x030031d4`) and `rom_entries_v2[]` (53 veneers +
  5 callbacks) for `4.200.084` `vela_sensor.bin`.
- `hw/arm/bes_board.c`: Configured `q64gl` with `dsi_panel_id = 0x100154`,
  `CW2215` gauge (I2C3 `0x64`), `SGM41551` charger (I2C3 `0x6B`), `battery`,
  `gpadc_mv`, `raydium_ts` (`irq_gpio = 75`, `part_no = 0x070E4100`), and
  `keys` (`home = 114`, `down = 164`).
- `hw/misc/bes_lcdc.c`: Skips unrendered all-zero `fb1` double-buffer flips
  when `gram` already holds a valid frame, composing at `frame_start` to
  eliminate display flicker.
- `hw/input/raydium_ts.c`: Added `fw_version` (`part-no`) property, MCU hold
  (`0x40000004` / `0x50000918` bit 13), PRAM CRC ready (`0x5000094C`), and
  bootloader state machine (`0x20000000`, `0x40000000`, `0x20000204..0x20000218`)
  reading `write_buf[6..9]`, allowing `[raydium]raydium init success` and
  live touch input.
- `hw/misc/bes_ispi.c`: Added `best1700` PMU GPADC conversion-ready (`0x50`)
  and room-temperature channel defaults (`0x56..0x5D`) to prevent `temp_rise`
  (`shell=117.2°C`) shutdown ~50s after boot.

## Build prerequisites

The tested host is Apple Silicon macOS with Xcode 27 and the macOS 27.0 SDK.
The Mirage app deployment target is macOS 26.0. Install Python 3, Ninja,
pkg-config, GLib and pixman separately; use a library installation prefix
without spaces so the QEMU bundler can read the library paths. Network access
is required for the Swift and QEMU dependencies. No Rust toolchain is needed.
This project has not been validated on other hosts.

Use Bash from a checkout on the volume where you want build outputs. The
following environment puts the dependency caches, temporary files, SwiftPM
configuration and Xcode package checkouts in that checkout. These variables
do not relocate already-installed system tools; install those prerequisites
to your chosen volume separately if necessary. Xcode still manages its own
system SDK metadata cache.

```bash
set -euo pipefail
cd "$(pwd -P)"
export XDG_CACHE_HOME="$PWD/.build-q64-cache"
export PIP_CACHE_DIR="$XDG_CACHE_HOME/pip"
export TMPDIR="$PWD/.build-q64-tmp"
export CLANG_MODULE_CACHE_PATH="$PWD/.build-q64-clang-cache"
mkdir -p "$XDG_CACHE_HOME" "$TMPDIR" "$CLANG_MODULE_CACHE_PATH"
```

## QEMU source

For **4.200.084**, apply `q64gl-4.200.084-qemu.patch` on top of
`AstralSightStudios/qemu-miwear` `dp-1700-exp` commit
`492a2fb92b`. (For legacy **4.200.026**, `q64gl-qemu-public-base.patch`
targets commit `ceac001066440c7ed1a4ff71b6e0923bc352cfbd`.) Building ARM
system emulation requires a C compiler, Python, Ninja, pkg-config, GLib and
pixman; QEMU's Meson setup also downloads its pinned subprojects when they are
absent. The upstream QEMU submodule includes generic PC BIOS/ROM test assets; it
does not include the Q64GL watch OTA. These upstream assets are not part of
the Mirage repository's own Git blobs.

```bash
git submodule update --init --depth 1
git -C External/qemu-miwear apply "$PWD/q64gl-4.200.084-qemu.patch"
mkdir External/qemu-miwear/build
(
  cd External/qemu-miwear/build
  ../configure --disable-containers --container-command=no \
    --target-list=arm-softmmu --without-default-features \
    --enable-fdt=internal --enable-vnc --enable-pixman \
    --disable-docs --disable-werror --enable-strip
  ninja qemu-system-arm
)
```

## Mirage application and CLI

The Xcode build uses a fresh output directory and expects its QEMU binary
under this checkout. Companion-core features are not included.

```bash
swift build --package-path Packages/MirageKit --scratch-path "$PWD/.build-q64-swift" \
  --cache-path "$XDG_CACHE_HOME/swift" --config-path "$PWD/.build-q64-config" \
  --security-path "$PWD/.build-q64-security" --product miragectl
export Q64GL_DERIVED_DATA_DIR="$PWD/.build-q64-app"
mkdir -p "$Q64GL_DERIVED_DATA_DIR/Build/Intermediates/Mirage.build/Debug/Mirage.build/DerivedSources"
export QEMU_BINARY="$PWD/External/qemu-miwear/build/qemu-system-arm"
export MIRAGE_QEMU="$QEMU_BINARY"
export OTOOL_EXECUTABLE=/usr/bin/otool INSTALL_NAME_TOOL_EXECUTABLE=/usr/bin/install_name_tool
export CODESIGN_EXECUTABLE=/usr/bin/codesign CP_EXECUTABLE=/bin/cp CHMOD_EXECUTABLE=/bin/chmod
export BASENAME_EXECUTABLE=/usr/bin/basename MKDIR_EXECUTABLE=/bin/mkdir AWK_EXECUTABLE=/usr/bin/awk
xcodebuild -project Mirage.xcodeproj -target Mirage -configuration Debug -sdk macosx \
  -clonedSourcePackagesDirPath "$PWD/.build-q64-spm" \
  SYMROOT="$Q64GL_DERIVED_DATA_DIR/Build/Products" \
  OBJROOT="$Q64GL_DERIVED_DATA_DIR/Build/Intermediates" \
  CODE_SIGNING_ALLOWED=NO COMPILER_INDEX_STORE_ENABLE=NO INDEX_ENABLE_DATA_STORE=NO \
  ONLY_ACTIVE_ARCH=YES ARCHS=arm64 build
codesign --force --deep --sign - "$Q64GL_DERIVED_DATA_DIR/Build/Products/Debug/Mirage.app"
```

## First-run observations

The full OTA filename must follow the importer format, for example
`miwear.watch.q64gl_v4.200.026_full_local.bin`; a generic filename can fail
product detection. The QEMU keymaps directory is needed for VNC. The Q64GL
sensor NOR uses an additional `/misc` image at `0x400000`; the existing
profile's factory image is initially written at `0xc0000`. These observations
were verified using a newly created isolated device, not a physical watch.

The following is for an empty runtime directory. Set `FIRMWARE` to
the absolute path of your own full 4.200.026 OTA archive before running it.
It refuses to reuse the runtime directory and leaves any partial result in
place on failure. The creation log contains generated device credentials;
keep the entire runtime directory private and never commit it.

```bash
set -euo pipefail
umask 077
: "${FIRMWARE:?Set FIRMWARE to your own OTA archive}"
FIRMWARE="$(/usr/bin/python3 -c 'import pathlib,sys; print(pathlib.Path(sys.argv[1]).resolve(strict=True))' "$FIRMWARE")"
RUNTIME="$PWD/q64gl-runtime"
mkdir "$RUNTIME"
mkdir -p "$RUNTIME/Library/Profiles" "$RUNTIME/qemu-build/pc-bios" "$RUNTIME/tmp"
cp q64gl-profile.json "$RUNTIME/Library/Profiles/q64gl-q63-test.json"
cp External/qemu-miwear/build/qemu-system-arm "$RUNTIME/qemu-build/qemu-system-arm"
cp -R External/qemu-miwear/pc-bios/keymaps "$RUNTIME/qemu-build/pc-bios/"
ln -s "$FIRMWARE" "$RUNTIME/miwear.watch.q64gl_v4.200.026_full_local.bin"
export MIRAGE_Q64GL_LOCAL_ROOT="$RUNTIME" MIRAGE_LIBRARY="$RUNTIME/Library"
export MIRAGE_QEMU="$RUNTIME/qemu-build/qemu-system-arm" TMPDIR="$RUNTIME/tmp"
CLI="$PWD/.build-q64-swift/debug/miragectl"
"$CLI" firmware import "$RUNTIME/miwear.watch.q64gl_v4.200.026_full_local.bin"
"$CLI" create 'Xiaomi Watch Q64' --firmware miwear.watch.q64gl_v4.200.026_full_local \
  --profile q64gl-q63-test --no-shell > "$RUNTIME/create.log"
/usr/bin/python3 - "$RUNTIME/Library/Devices" <<'PY'
from pathlib import Path
import os, sys
images = list(Path(sys.argv[1]).glob('*/sensor-nor.img'))
if len(images) != 1:
    raise SystemExit('Expected exactly one new sensor NOR image')
with images[0].open('r+b') as f:
    f.seek(0xc0000)
    data = f.read(0x40000)
    if len(data) != 0x40000 or b'littlefs' not in data[:32]:
        raise SystemExit('Invalid initial factory region')
    f.seek(0x400000)
    if f.read(0x40000) != b'\xff' * 0x40000:
        raise SystemExit('Target region is not blank')
    f.seek(0x400000)
    f.write(data)
    f.flush()
    os.fsync(f.fileno())
PY
shopt -s nullglob
devices=("$RUNTIME"/Library/Devices/*/device.json)
[[ ${#devices[@]} -eq 1 ]]
DEVICE="$(basename "$(dirname "${devices[0]}")")"
"$CLI" boot-q64gl-local "$DEVICE"
"$Q64GL_DERIVED_DATA_DIR/Build/Products/Debug/Mirage.app/Contents/MacOS/Mirage"
```

To stop the test device, quit the application and run `"$CLI" shutdown
"$DEVICE"` in the same shell. To restart it, run `"$CLI" boot-q64gl-local
"$DEVICE"` before launching the application. The application's normal Boot
action does not support Q64GL. The first boot may take several minutes.

Mirage uses single-threaded QEMU TCG for Q64GL to avoid a startup stall
observed with parallel guest execution. This is an emulator compatibility
workaround, not a fix for the underlying timing issue. If the display goes
dark after boot, press Crown or click the display to wake it.
