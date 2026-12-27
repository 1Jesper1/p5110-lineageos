#!/bin/bash
# Runs INSIDE WSL. Alpha kernel: copy of kernel-6.12-disp + cgroup CAP_SYS_NICE rule, debug options off, quiet console.
# Never touches the source tree, never flashes. Log ~/p5110/alpha-build.log, last line EXIT n.
# HZ, SCHEDSTATS, CGROUP_DEBUG stay as they are: changing them breaks the prebuilt modules (docs/ALPHA-PLAN.md).
SRC=~/p5110/kernel-6.12-disp; K=~/p5110/kernel-6.12-alpha; LOG=~/p5110/alpha-build.log
P=/mnt/c/Users/USER/Documents/sgx540-open/kernel
exec > $LOG 2>&1
trap 'echo "EXIT $?"' EXIT
set -e
if [ ! -d $K ]; then
	rm -rf $K.tmp; cp -a $SRC $K.tmp
	patch -d $K.tmp -p1 < $P/p5110-cgroup-v1-cap-sys-nice.patch
	cp $SRC/Module.symvers $K.tmp/Module.symvers.disp
	mv $K.tmp $K
fi
cd $K
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
scripts/config -d SLUB_DEBUG_ON -d DEBUG_LIST -d DEBUG_SG -d USB_GADGET_DEBUG \
	-e ZRAM_BACKEND_LZ4
# no serial console, only warnings on screen, reboot 10 s after a panic
CL=$(sed -n 's/^CONFIG_CMDLINE="\(.*\)"$/\1/p' .config)
CL=$(echo "$CL" | sed -e 's/console=ttyS2,115200 *//' -e 's/ignore_loglevel/loglevel=4/' -e 's/panic=0/panic=10/')
scripts/config --set-str CMDLINE "$CL"
make olddefconfig
diff $SRC/.config .config || true
nice -n 15 make -j3 zImage modules ti/omap/omap4-samsung-espresso10.dtb
cat include/config/kernel.release
ls -l arch/arm/boot/zImage arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb
