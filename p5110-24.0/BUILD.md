# Building

> These steps are reconstructed from our working tree. **A build from a fresh sync has never been tried.** Please report gaps.

## 1. Sync
Linux (we use Ubuntu 20.04 in WSL2) with 40 GB RAM + 32 GB swap and about 225 GB of disk.

    mkdir lineage24 && cd lineage24
    repo init -u https://github.com/LineageOS/android.git -b lineage-24.0 --git-lfs
    cp <this folder>/pinned.xml .repo/manifests/p5110-pinned.xml
    repo init -m p5110-pinned.xml
    mkdir -p .repo/local_manifests && cp <this folder>/local_manifest.xml .repo/local_manifests/p5110.xml
    repo sync -c

pinned.xml fixes every project at the revision we used. `patches/BASES.txt` has the base commit of each patched project.

## 2. Patches, apps and closed files
- `<this folder>/../apply-patches.sh <this folder> <path to lineage24>`
- Apps: `device/samsung/lt02wifi/apps/fetch.sh`
- Closed files: see `vendor/README.md`

## 3. Kernel and modules
`kernel/samsung/p5110` holds the full source. `tab2_defconfig` is the kernel of all models (since beta 3), `p5110_defconfig` the one all modules are built with; both have the same symbol versions. How to build the kernel, the graphics modules and the video module: `p5110/README.md` in that tree.
All modules must come from the same kernel build. They go in `modules-k3/` of the device tree (`pvrsrvkm.ko` and `dc_nohw.ko` too); built modules are not published.

## 4. System and installer
    source build/envsetup.sh && lunch lineage_espressowifi-cp2a-userdebug && m ramdisk systemimage

Installer zip for all models (beta 3): `scripts/k612-beta3-build.sh kernel`, then `boot`, makes the four boot images; `scripts/make-variants-all.sh <raw system.img>` makes the zip (`scripts/mkzip-variant.py`) and checks both. The F2FS layouts come from `scripts/f2fs-data-image.sh`.
