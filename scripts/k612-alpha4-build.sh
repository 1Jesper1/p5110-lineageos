#!/bin/bash
# WSL: kernel "alpha4" = alpha3 + lazy cache sync, WM1811 mic routes, brcmfmac waits for its vendor module.
# The tree ~/p5110/kernel-6.12-alpha4 already has the three patches (patches/kernel/). Never flashes. See docs/KERNEL-ALPHA3.md end.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-alpha3; K=$P/kernel-6.12-alpha4
O=$P/alpha4-out; STAGE=/mnt/c/Users/USER/flash-stage; export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
mkdir -p $O; cd $K
grep -q lazy_sync drivers/dma-buf/heaps/system_heap.c; grep -q '"Headset Mic", NULL, "MICBIAS2"' sound/soc/ti/omap-espresso-wm1811.c
grep -q 'goto registered' drivers/net/wireless/broadcom/brcm80211/brcmfmac/fwvid.c
cmp .config $A/.config; grep -q '^CONFIG_POWER_AVS_OMAP' .config && { echo "voltage feature on"; exit 1; }
nice make -j7 zImage ti/omap/omap4-samsung-espresso10.dtb modules < /dev/null > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/build.log | head; exit 1; }
echo "warnings: $(grep -c 'warning:' $O/build.log || true)"
rm -rf $O/modules; make INSTALL_MOD_PATH=$O/modules INSTALL_MOD_STRIP=1 modules_install > $O/modinst.log 2>&1
cmp include/config/kernel.release $A/include/config/kernel.release && echo "release same: $(cat include/config/kernel.release)"
cmp -s <(sort $A/vmlinux.symvers) <(sort vmlinux.symvers) && echo "kernel symbols same as alpha3: old modules still fit" || { echo "SYMBOLS DIFFER"; diff <(sort $A/vmlinux.symvers) <(sort vmlinux.symvers) | head -5; exit 1; }
cmp arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb $A/arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb && echo "dtb identical to alpha3 (no voltage or pin change)"
bash $R/scripts/mkboot-alpha.sh $K alpha4 $O | grep -E "\.img|header|kernel" | cut -c1-150
for f in boot-alpha4.img boot-alpha4-magisk.img; do [ -e $STAGE/$f ] && ! cmp -s $O/$f $STAGE/$f && { echo "exists and differs: $STAGE/$f"; continue; }; cp $O/$f $STAGE/$f; s=$(stat -c %s $STAGE/$f); echo "$f $s bytes (max 8388608) $(sha256sum < $STAGE/$f | cut -c1-12)"; [ $s -le 8388608 ]; done
find $O/modules -name "*.ko" | xargs -n1 basename | sort | tr '\n' ' '
