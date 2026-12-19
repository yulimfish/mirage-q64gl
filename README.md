# Mirage Q64GL

Experimental Xiaomi Watch Q64 (Q64GL) support for [Mirage](https://github.com/AstralSightStudios/Mirage) and [qemu-miwear](https://github.com/AstralSightStudios/qemu-miwear).

**Modification notice (2026-12-20):** This distribution modifies AstralSight Studios' Mirage for Q64GL support and provides separate patches for qemu-miwear (`q64gl-4.200.084-qemu.patch` on `dp-1700-exp` `492a2fb92b` for Q64GL 4.200.084, and `q64gl-qemu-public-base.patch` on `ceac0010` for 4.200.026). The Mirage and qemu-miwear changes retain their respective upstream licenses and copyright notices.

**No watch firmware or device images are included.** Bring your own full Q64GL 4.200.084 (or 4.200.026) OTA package and use it only in accordance with its license. See [Q64GL.md](Q64GL.md) for build and first-run instructions.

This is an experimental emulator, not a hardware specification. On 4.200.084, BTH sensor-hub ROM v2, Raydium touch (`irq_gpio = 75`, bootloader state machine), flicker-free LCDC composition, CW2215 fuel gauge, SGM41551 charger, and PMU GPADC room-temperature defaults are implemented. The side button (`down`, GPIO 164) is mapped in `bes_board.c` but its `bes_ispi` `pwr_key` IRQ is not yet wired. The companion core is not included, so Bluetooth pairing, watchface management and app installation are unavailable. Start Q64GL with the documented CLI command before opening the application; the application's normal Boot action is not supported for Q64GL. The documented build targets Apple Silicon macOS; other platforms have not been tested for Q64GL. This Q64GL-focused distribution excludes upstream device-derived binding templates and rejects NAND device provisioning; other Mirage device profiles are not supported here.

Mirage is distributed under the GNU Affero General Public License v3; see [LICENSE](LICENSE). QEMU and other dependencies retain their own licenses and copyright notices. This project is not affiliated with Xiaomi.

No prebuilt application is provided; the upstream CI workflow is disabled because it does not apply the Q64GL QEMU patch.
