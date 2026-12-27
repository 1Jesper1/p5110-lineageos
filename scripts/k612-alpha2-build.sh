#!/bin/bash
# Runs INSIDE WSL. Alpha 2 kernel = kernel-6.12-alpha + options from docs/KERNEL-FEATURES.md, with matching modules and pvrsrvkm.
# Never touches the alpha/disp trees, the Android device tree or the tablet. Log ~/p5110/alpha2-build.log, last line EXIT n.
# Result: ~/p5110/alpha2-out/modules/*.ko. They load ONLY on this kernel (ARMv7 vermagic, other symbol CRCs).
SRC=~/p5110/kernel-6.12-alpha; K=~/p5110/kernel-6.12-alpha2; LOG=~/p5110/alpha2-build.log; OUT=~/p5110/alpha2-out
PR=~/p5110/k612-sgx/drivers/gpu/drm/pvrsgx; PS=$PR/1.14.3699939/eurasia_km; PK=~/p5110/pvr-alpha2/1.14.3699939/eurasia_km; J=6
exec > $LOG 2>&1
trap 'echo "EXIT $?"' EXIT
set -e
grep -q "bTimelineIdle = IMG_FALSE" $(find $PS -name "pvr_sync*.c") || { echo "pvr source lacks the fence fix"; exit 1; }
if [ ! -d $K ]; then
	rm -rf $K.tmp; cp -a $SRC $K.tmp
	cat >> $K.tmp/arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dts <<'D'

/* ambient light, only on the 10 inch (docs/SENSORS-PLAN.md) */
&i2c4 {
	light-sensor@23 {
		compatible = "rohm,bh1721";
		reg = <0x23>;
	};
};
D
	mv $K.tmp $K
fi
cd $K; export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
scripts/config -d ARCH_MULTI_V6 -d ARCH_OMAP2 -e JUMP_LABEL -e EROFS_FS_PCPU_KTHREAD -e EROFS_FS_PCPU_KTHREAD_HIPRI \
	-d HZ_100 -e HZ_250 -e EXFAT_FS -e HID_MULTITOUCH -e BH1750 -e OMAP_WATCHDOG
make olddefconfig; diff $SRC/.config .config || true
for o in EXFAT_FS JUMP_LABEL HZ_250 EROFS_FS_PCPU_KTHREAD BH1750 OMAP_WATCHDOG HID_MULTITOUCH; do grep -q "^CONFIG_$o=y" .config || { echo "option $o lost"; exit 1; }; done
nice -n 15 make -j$J zImage modules ti/omap/omap4-samsung-espresso10.dtb
rm -rf $OUT; mkdir -p $OUT/modules
make modules_install INSTALL_MOD_PATH=$OUT/stage INSTALL_MOD_STRIP=1 > $OUT/modinst.log
for m in brcmfmac brcmfmac-wcc brcmutil cfg80211 bluetooth btbcm hci_uart ecc ecdh_generic; do cp $(find $OUT/stage -name $m.ko) $OUT/modules/; done
rm -rf ~/p5110/pvr-alpha2; mkdir ~/p5110/pvr-alpha2; cp -a $PR/generic $PR/1.14.3699939 $PR/pvr-drv.[ch] ~/p5110/pvr-alpha2/
find ~/p5110/pvr-alpha2 \( -name "*.o" -o -name "*.ko" -o -name "*.cmd" -o -name "*.mod" -o -name "*.mod.c" -o -name "modules.order" -o -name "Module.symvers" \) -delete
# the module needs its own CONFIG_SGX* values; only for this step, the kernel config is put back after it (as in k612-sgx-mod.sh)
cp .config $OUT/config; cp Module.symvers $OUT/Module.symvers
grep -E "^CONFIG_(SGX|PVRSGX|OMAP_SGX)" ~/p5110/config-test11-sgx | tee /dev/stderr >> .config
make olddefconfig modules_prepare
grep -q "^CONFIG_SGX_OMAP=m" .config || { echo "SGX options lost"; exit 1; }
nice -n 15 make -j$J M=$PK SOC=omap4 SGX=sgx540 SGX_REV=120 AM_VERSION=4 TARGET_TYPE=m SOC_VENDOR=ti SOC_FAMILY=omap SGX_FLAG=SGX540 modules
cp $OUT/config .config; make olddefconfig modules_prepare; cmp .config $OUT/config; cmp Module.symvers $OUT/Module.symvers
cp $(find $PK -name "pvrsrvkm*.ko" | head -1) $OUT/modules/pvrsrvkm.ko; cp $(find $PK -name dc_nohw.ko) $OUT/modules/
ls -l arch/arm/boot/zImage arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb $OUT/modules
for m in $OUT/modules/*.ko; do echo "$(basename $m) $(modinfo -F vermagic $m)"; done
