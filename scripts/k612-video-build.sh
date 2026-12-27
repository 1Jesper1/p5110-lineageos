#!/bin/bash
# Runs INSIDE WSL. Video decode kernel: copy of kernel-6.12-disp + handshake patch, IPU DT node, rpmsg.
# Never touches the source tree, never flashes. Log ~/p5110/video-build.log, last line EXIT n.
SRC=~/p5110/kernel-6.12-disp; K=~/p5110/kernel-6.12-video; LOG=~/p5110/video-build.log
P=/mnt/c/Users/USER/Documents/sgx540-open/kernel
exec > $LOG 2>&1
trap 'echo "EXIT $?"' EXIT
set -e
if [ ! -d $K ]; then
	cp -a $SRC $K
	cd $K
	patch -p1 < $P/p5110-remoteproc-legacy-handshake.patch
	patch -p1 < $P/p5110-omap-iommu-of-xlate.patch
	patch -p1 < $P/p5110-rpmsg-legacy-header.patch
	patch -p1 < $P/p5110-dmtimer-keep-counter.patch
	# debug prints (mailbox traffic) for this module only
	echo 'CFLAGS_omap_remoteproc.o += -DDEBUG' >> drivers/remoteproc/Makefile
	python3 - arch/arm/boot/dts/ti/omap/omap4-samsung-espresso-common.dtsi <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
a = s.index('continuous_splash: framebuffer@bef00000')
s = s[:a] + '''/* Ducati M3 firmware carveouts; base must match tools/rprc2elf.py --base */
		ipu_memory_region: ipu-memory@99000000 {
			compatible = "shared-dma-pool";
			reg = <0x99000000 0x5800000>;
			no-map;
		};

		''' + s[a:]
s += '''
&ipu {
	status = "okay";
	memory-region = <&ipu_memory_region>;
	firmware-name = "ducati-m3.elf";
	ti,timers = <&timer3>, <&timer4>;
	ti,watchdog-timers = <&timer9>, <&timer11>;
	ti,autosuspend-delay-ms = <(-1)>;
	ti,legacy-mbox-handshake;
};
'''
open(p, 'w').write(s)
PY
fi
cd $K
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
scripts/config -m RPMSG_VIRTIO -m RPMSG_NS -e OMAP_REMOTEPROC_WATCHDOG
# The 88 MB video pool is memremapped into vmalloc space at attach time; 256m (bootloader) is too small.
grep -q 'vmalloc=384m' .config || sed -i 's/^\(CONFIG_CMDLINE="[^"]*\)"/\1 vmalloc=384m"/' .config
make olddefconfig
grep -E 'CONFIG_(RPMSG_VIRTIO|RPMSG_NS|OMAP_REMOTEPROC|OMAP_REMOTEPROC_WATCHDOG|OMAP2PLUS_MBOX|DMA_DECLARE_COHERENT|OF_RESERVED_MEM)[= ]' .config
make -j6 zImage modules ti/omap/omap4-samsung-espresso10.dtb
cat include/config/kernel.release
ls -l arch/arm/boot/zImage arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb drivers/remoteproc/omap_remoteproc.ko
