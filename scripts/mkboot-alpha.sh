#!/bin/bash
# Runs INSIDE WSL. Two boot images from one kernel: <out>/boot-<tag>.img (plain) and <out>/boot-<tag>-magisk.img.
# Plain ramdisk, no initlog (initlog and Magisk both replace /init). Never flashes.
# usage: mkboot-alpha.sh <kernel tree> <tag> <out dir>
# Needs ~/mgk (made by the T210 project, only read here): x86_64 magiskboot + arm Magisk binaries + boot_patch.sh.
set -euo pipefail
K=$1; TAG=$2; OUT=$3; LIMIT=8388608
T=$HOME/android/lineage24; MK=$T/system/tools/mkbootimg
RD=$T/out-p5110/target/product/espressowifi/ramdisk.img
Z=${ZIMAGE:-$K/arch/arm/boot/zImage}; DTB=${DTB:-$K/arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb} # set both for other models: k612-variants-build.sh
for f in "$Z" "$DTB" "$RD" ~/mgk/magiskboot ~/mgk/boot_patch.sh; do [ -f "$f" ] || { echo "missing $f"; exit 1; }; done
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; mkdir -p "$OUT"
size() { local s; s=$(stat -c %s "$1"); echo "$(basename "$1") $s B, free $((LIMIT-s))"; [ "$s" -le $LIMIT ] || { echo "OVER PARTITION LIMIT"; exit 1; }; }

cat "$Z" "$DTB" > "$W/zImage-dtb"
P=$OUT/boot-$TAG.img; M=$OUT/boot-$TAG-magisk.img
python3 $MK/mkbootimg.py --kernel "$W/zImage-dtb" --ramdisk "$RD" --base 0x40000000 --kernel_offset 0x8000 \
	--ramdisk_offset 0x1000000 --second_offset 0xf00000 --tags_offset 0x100 --pagesize 2048 \
	--cmdline 'console=tty0 rdinit=/init' -o "$P"
size "$P"

mkdir "$W/mgk"; find ~/mgk -maxdepth 1 -type f ! -name '*.img' ! -name 'ramdisk.cpio*' ! -name kernel ! -name kernel_dtb ! -name m.apk -exec cp {} "$W/mgk/" \;
cp "$P" "$W/mgk/boot.img"
(cd "$W/mgk" && KEEPVERITY=true KEEPFORCEENCRYPT=true PREINITDEVICE=mmcblk0p7 bash boot_patch.sh boot.img > patch.log 2>&1) || true
[ -f "$W/mgk/new-boot.img" ] || { echo "magisk patch failed"; tail -n 15 "$W/mgk/patch.log"; exit 1; }
cp "$W/mgk/new-boot.img" "$M"; size "$M"

# checks: same load addresses and cmdline, kernel+dtb intact, Magisk really in the ramdisk
info() { python3 $MK/unpack_bootimg.py --boot_img "$1" --out "$2" --format=mkbootimg | sed "s#$2##g"; }
A=$(info "$P" "$W/a"); B=$(info "$M" "$W/b")
[ "$A" = "$B" ] && echo "header: same" || { echo "header DIFFERS"; echo "$A"; echo "$B"; exit 1; }
if cmp -s "$W/a/kernel" "$W/b/kernel"; then echo "kernel: identical"; else echo "kernel: CHANGED by magiskboot ($(stat -c %s "$W/a/kernel") -> $(stat -c %s "$W/b/kernel"))"; fi
mkdir "$W/m"; (cd "$W/m" && ~/mgk/magiskboot decompress "$W/b/ramdisk" rd.cpio >/dev/null 2>&1 || cp "$W/b/ramdisk" rd.cpio; cpio -t --quiet < rd.cpio | tr '\n' ' '); echo
sha256sum "$P" "$M"
