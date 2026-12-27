#!/bin/bash
# WSL: boot-alpha5vcam-magisk.img = alpha5v image (same zImage, same ramdisk) with only the device tree changed: camera patches 0001 + 0003. Never flashes.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; K=$P/kernel-6.12-alpha5v; O=$P/alpha5vcam-out; F=/mnt/c/Users/USER/flash-stage; MK=$HOME/android/lineage24/system/tools/mkbootimg
D=arch/arm/boot/dts/ti/omap; rm -rf $O; mkdir -p $O/t; cd $K
mkdir -p $O/t/drivers/staging; cp -a --parents arch/arm/boot/dts include/dt-bindings include/uapi/linux/input-event-codes.h $O/t/; cp -a drivers/staging/media --parents $O/t/ 2>/dev/null || true
dtb() { (cd $O/t; cpp -nostdinc -I$D -Iarch/arm/boot/dts -Iinclude -undef -D__DTS__ -x assembler-with-cpp $D/omap4-samsung-espresso10.dts > $O/x.dts; $K/scripts/dtc/dtc -q -O dtb -b 0 -i$D -i$K/scripts/dtc/include-prefixes -o $1 $O/x.dts); }
dtb $O/old.dtb; cmp $O/old.dtb $K/$D/omap4-samsung-espresso10.dtb && echo "method check: unpatched dtb is identical"
cd $O/t; git init -q .; for n in 0001 0003; do tr -d '\r' < $(ls $R/patches/camera/$n-*.patch) > $O/$n.patch; git apply --include='arch/arm/boot/dts/*' $O/$n.patch; done
dtb $O/new.dtb; ls -l $O/*.dtb | awk '{print $5,$9}'
$K/scripts/dtc/dtc -q -I dtb -O dts $O/old.dtb > $O/a; $K/scripts/dtc/dtc -q -I dtb -O dts $O/new.dtb > $O/b; diff $O/a $O/b | grep -E "^[<>]" | grep -v "phandle" > $O/dt.diff || true
echo "removed or changed lines:"; grep -c "^<" $O/dt.diff || true; grep "^<" $O/dt.diff | head -5 || true; echo "nodes added:"; grep -E "^>.*\{" $O/dt.diff
B=$F/boot-alpha5v-magisk.img; [ "$(sha256sum < $B | cut -c1-12)" = 56fefe115722 ]
python3 $MK/unpack_bootimg.py --boot_img $B --out $O/u --format=mkbootimg > $O/args
cat $K/arch/arm/boot/zImage $O/old.dtb | cmp - $O/u/kernel && echo "kernel in the image = zImage + old dtb"
cat $K/arch/arm/boot/zImage $O/new.dtb > $O/u/kernel; eval python3 $MK/mkbootimg.py $(cat $O/args) -o $O/boot-alpha5vcam-magisk.img
python3 $MK/unpack_bootimg.py --boot_img $O/boot-alpha5vcam-magisk.img --out $O/v --format=mkbootimg | sed "s#$O/v#$O/u#g" | cmp - $O/args && cmp $O/u/ramdisk $O/v/ramdisk && echo "header and ramdisk same"
s=$(stat -c %s $O/boot-alpha5vcam-magisk.img); [ $s -le 8388608 ] && echo "size $s ok"; cp $O/boot-alpha5vcam-magisk.img $F/; sha256sum $F/boot-alpha5vcam-magisk.img | cut -c1-12
