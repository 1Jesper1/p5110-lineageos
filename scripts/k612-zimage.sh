#!/bin/bash
# Build zImage + all omap4 dtbs of ~/p5110/kernel-6.12 (omap2plus_defconfig). Log ~/p5110/k612-zimage.log
cd ~/p5110/kernel-6.12; export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
git -c user.name=p5110 -c user.email=p5110@localhost checkout -q -B p5110-6.12 2>/dev/null
git add -A arch/arm/boot/dts/ti/omap; git -c user.name=p5110 -c user.email=p5110@localhost commit -qm "Backport espresso10/7 DT + twl6032.dtsi from Letux tree" 2>/dev/null
make -j4 zImage > ~/p5110/k612-zimage.log 2>&1; echo "EXIT $?" >> ~/p5110/k612-zimage.log
