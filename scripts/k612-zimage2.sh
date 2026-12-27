#!/bin/bash
# Rebuild zImage + espresso10 dtb with the new defconfig. Log ~/p5110/k612-zimage2.log (last line EXIT n)
cd ~/p5110/kernel-6.12 || exit 1
pgrep -f "make.*kernel-6.12" >/dev/null && { echo "BUILD RUNNING, abort" > ~/p5110/k612-zimage2.log; exit 1; }
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
cp /mnt/c/Users/USER/Documents/sgx540-open/kernel/p5110_6.12_defconfig arch/arm/configs/p5110_defconfig
make p5110_defconfig > ~/p5110/k612-zimage2.log 2>&1
make -j4 zImage ti/omap/omap4-samsung-espresso10.dtb >> ~/p5110/k612-zimage2.log 2>&1; echo "EXIT $?" >> ~/p5110/k612-zimage2.log
