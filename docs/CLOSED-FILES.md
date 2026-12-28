# Closed (binary-only) files in the P5110 image (BETA1-TODO B9)

Checked 12-26 against `out-p5110/target/product/espressowifi` (dev out dir, not the final release build: re-check the zip). Not legal advice.

Origin "SlimROM" = stock SlimROM 7.1.2 `system.img` (docs/BLOBS-P5110.md), a community ROM carrying Samsung/vendor binaries, not a Samsung factory image. Copies live in `vendor/samsung/espressowifi/proprietary/` (made by `scripts/extract-blobs.sh`).

"Licence text": none was found for any closed file below in the device or vendor trees. So "redistribute" is "unknown" (no grant found), not "no".

## Closed files in the image

Paths are under `system/vendor/` unless noted.

| group | files | origin | licence text found | redistribute | user can extract instead |
|---|---|---|---|---|---|
| PowerVR GL (Imagination/TI) | `lib/egl/lib{EGL,GLESv1_CM,GLESv2}_POWERVR_SGX540_120.so` | SlimROM (md5 = vendor tree) | none | unknown | yes, from SlimROM 7.1.2 |
| PowerVR support libs | `lib/`: `libIMGegl{,_SGX540_120}.so`, `libglslcompiler.so`, `libpvr2d{,_SGX540_120}.so`, `libpvrANDROID_WSEGL{,_SGX540_120}.so`, `libsrv_init.so`, `libsrv_um.so`, `libusc.so` | SlimROM (md5 of the source copies = vendor tree) | none | unknown | yes (same); image uses some names with and without suffix |
| Patched stock gralloc | `lib/gralloc.sgxre.so` | stock gralloc, patched by `scripts/mk-gralloc-real.py` and `scripts/gralloc-fix2.sh` (beta 3: new memory is not zeroed twice) | none | unknown (modified closed binary) | yes: extract, then run the script. Exact input file not verified |
| PowerVR init | `bin/pvrsrvinit` | unknown; no md5 match in vendor tree. Built with Android clang 3.8. TI tree has source `hardware/ti/omap4/pvrsrvinit/pvrsrvinit.c` | no header licence line found | unknown | build from that source (not tried) |
| Wi-Fi firmware | `firmware/brcm/brcmfmac4330-sdio.bin` (= `bcmdhd_sta.bin`) | SlimROM (Broadcom) | none | unknown | yes. A linux-firmware replacement is untested; no 4330 file or licence seen in `external/linux-firmware` |
| Wi-Fi NVRAM | `firmware/brcm/brcmfmac4330-sdio.txt`, `...sdio.samsung,espresso10.txt` (= `nvram_net.txt`, 1 KB text) | SlimROM (Samsung/Broadcom) | none | unknown | yes |
| Bluetooth firmware | `firmware/brcm/BCM4330B1.hcd` (= `BCM4330.hcd`) | SlimROM (Broadcom) | none | unknown | yes |
| GPS | `bin/p5110-gpsd` (= `gpsd`), `lib/p5110gps/gps.omap4.so` | SlimROM (`gps-hal/gps-hal.mk`) | none | unknown | yes; without them there is no GPS |
| Video (IVA/Ducati) firmware | `firmware/ducati-m3.elf` | converted from SlimROM `ducati-m3.bin` (TI, RPRC format; docs/VIDEO-DECODE.md), larger video memory area (beta 2), rear camera longest frame time 1000 -> 666 (beta 3, `tools/ducati-omx/m3-rearfps.py`) | none | unknown (converted and modified copy) | yes, but needs the RPRC-to-ELF conversion on the user's side; without it no hardware video decode |

Camera and audio: no separate closed firmware or HAL file was seen in the image file list (HALs are built from source). Firmware or register tables inside kernel drivers were not audited. No Google apps or Google blobs were seen.

## Not closed, but binary and with obligations

| files | origin | licence | note |
|---|---|---|---|
| `lib/modules/sgx/{pvrsrvkm,dc_nohw}.ko` | built from TI DDK kernel source (`gralloc-sgx/pvr/`) | GPL/MIT per docs/RELEASE-CHECK.md (not re-checked) | publish the matching source |
| other `lib/modules/**.ko` | our kernel 6.12 tree | GPL-2.0 (`COPYING`, `LICENSES/`) | publish source |
| `firmware/regulatory.db{,.p7s}` | `external/wireless-regdb` | `LICENSE` file present there | redistributable |
| `lib/p5110gps/lib{ssl,crypto,stlport,...}.so`, `gps.p5110.so` | built from `gps-hal/` source (`Android.bp`) | ours/AOSP | not closed |
| `product/app/{FDroid,AuroraStore,NewPipe,VLC}` | upstream APKs (`lt02wifi/apps/fetch.sh`, f-droid.org and GitHub) | open source (GPL family, from general knowledge; texts not in the trees) | include licence texts and source links |
| `product/app/espresso_webview` | binary-patched WebView (`lt02wifi/webview/patch-webview-es2.py`) | Chromium licences (general knowledge) | publish patch script and notices |
| `product/media/bootanimation.zip` | tracked in device tree (`bootanimation/`) | none found | origin unknown: check or replace |

Magisk is listed in docs/RELEASE-CHECK.md and fetched by `fetch.sh`, but was not in this image's app list (GPL-3 if added).

## In vendor lists but not in this image

`smc_pa.ift`, `smc.ini` (TrustZone), Widevine libs, `bcmdhd_{apsta,p2p}.bin`, stock `gralloc.omap4430.so` under its own name. `vendor/samsung/espressowifi/espressowifi-vendor.mk` still has copy rules for them; the lineage build did not install them here (`device-common.mk:156`).

## Missing LICENSE files

- Main repo `sgx540-open`: no LICENSE/COPYING/NOTICE tracked.
- `device/samsung/espressowifi`, `device/samsung/espresso-common`: no top-level licence file (only `dock_keyboard/NOTICE`).
- `vendor/samsung/espressowifi`, `vendor/samsung/espresso-common`: none.
- Kernel (`~/p5110/kernel-6.12-alpha5w`): has `COPYING` and `LICENSES/`.

## Before publishing

- `data/p5110/modules/{pvrsrvkm,omaplfb}.ko` are tracked in this repo and its history.
- In the device tree `gralloc-sgx/pvr/`, `gralloc-sgx/gralloc.sgxre.so`, `ducati-video/fw/`, `modules/`, `modules-k3/` are gitignored: published sources alone will not build the image. A "no blobs" release needs an extract script covering every closed row above.
