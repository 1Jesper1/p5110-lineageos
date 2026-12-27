#!/bin/bash
# A1/A2: 6.12 + backported espresso10 DT: omap2plus_defconfig, build dtb (+zImage if $1=zimage). Log ~/p5110/k612-build.log. Host arm-linux-gnueabi-gcc.
set -e
K=~/p5110/kernel-6.12; R=/mnt/c/Users/USER/Documents/sgx540-open/refs/openpvrsgx/arch/arm/boot/dts/ti/omap
D=$K/arch/arm/boot/dts/ti/omap
cd $K
for f in omap4-samsung-espresso-common.dtsi omap4-samsung-espresso10.dts omap4-samsung-espresso7.dts; do cp $R/$f $D/$f; done
grep -q espresso10 $D/Makefile || sed -i 's/^\tomap4-panda-es.dtb/\tomap4-panda-es.dtb \\\n\tomap4-samsung-espresso10.dtb \\\n\tomap4-samsung-espresso7.dtb/' $D/Makefile
grep -n espresso $D/Makefile || echo "WARN Makefile not patched"
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
make -s omap2plus_defconfig
make -j3 ti/omap/omap4-samsung-espresso10.dtb 2>&1 | tail -n 40
[ "$1" = zimage ] && make -j3 zImage 2>&1 | tail -n 5
echo DONE
