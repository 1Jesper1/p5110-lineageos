# LineageOS 24 for the Galaxy Tab 2 10.1 Wi-Fi (GT-P5110)

Unofficial LineageOS 24.0 (Android 17) on a Linux 6.12 kernel, with the PowerVR SGX540 graphics chip and hardware video decoding. Test version: build and install at your own risk.

- Installing, and what works: [release/tab2-24.0-beta2](release/tab2-24.0-beta2) (older: [beta 1](release/p5110-24.0-beta1))
- The beta 2 zip also installs on the GT-P5113, P5100, P3110, P3113 and P3100, but **only as a test**: it has never run on a real one. See [INSTALL.md](release/tab2-24.0-beta2/INSTALL.md)
- Building: [p5110-24.0/BUILD.md](p5110-24.0/BUILD.md)

| Repository (branch `lineage-24.0-p5110`) | What |
|---|---|
| [linux](https://github.com/1Jesper1/linux) | Kernel: Linux 6.12.122, one commit per beta with our changes |
| [android_device_samsung_espressowifi](https://github.com/1Jesper1/android_device_samsung_espressowifi) | Device tree |
| [android_device_samsung_espresso-common](https://github.com/1Jesper1/android_device_samsung_espresso-common) | Shared device tree |

## In this repository
- `p5110-24.0/` everything for a build: manifest, exact LineageOS versions, patches, list of closed files
- `apply-patches.sh` applies the patches to a synced tree
- `scripts/` the kernel, F2FS and installer scripts (written for our PC: paths need changing)
- `tools/install-zip/` the TWRP installers (`update-binary-variants` = beta 2, `update-binary` = beta 1)
- `tools/smb136/` test of the 7-inch charger driver against a simulated chip
- `kernel/` the kernel configuration

The closed files of Samsung, Texas Instruments, Imagination Technologies and Broadcom are not included; [docs/CLOSED-FILES.md](docs/CLOSED-FILES.md) lists them. Kernel changes are GPL-2.0; other changes carry the licence of the project they change.
