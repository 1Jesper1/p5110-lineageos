#!/bin/bash
# WSL: test boot images for the GT-P5113, P5100 (3G, modem off), P3110/P3113 and P3100 (3G, modem off), from the beta 2 kernel (kernel-6.12-beta2, made by k612-beta2-build.sh). Never flashes. docs/VARIANTS.md
# P5113, P5100 = the beta 2 zImage, only another device tree. 7 inch = the same kernel + the Melfas touch and SMB136 charger drivers + espresso7.dtb.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-beta2; K=$P/kernel-6.12-variants; O=$P/variants-out; F=/mnt/c/Users/USER/flash-stage
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-; T=arch/arm/boot/dts/ti/omap
[ -f $A/.p-smb347-supplies-gauge ] && [ -f $A/arch/arm/boot/zImage ] || { echo "no beta 2 kernel"; exit 1; }
[ -d $K ] || { cp -a $A $K.tmp; mv $K.tmp $K; }; mkdir -p $O; cd $K
[ -f .p-variants-01 ] || { sed -i 's/\r$//' $T/omap4-samsung-espresso7.dts; tr -d '\r' < $R/patches/kernel/variants-01.patch > $O/v.patch; patch -p1 --dry-run -s < $O/v.patch; patch -p1 -s < $O/v.patch; touch .p-variants-01; echo "patch applied"; }
[ -f .p-variants-02 ] || { tr -d '\r' < $R/patches/kernel/variants-02-3g-modem-off.patch > $O/v2.patch; patch -p1 --dry-run -s < $O/v2.patch; patch -p1 -s < $O/v2.patch; touch .p-variants-02; echo "patch 02 applied"; }
p=smb347-supplies-gauge; [ -f .p-$p ] || { tr -d '\r' < $R/patches/kernel/$p.patch > $O/$p.patch; patch -p1 --dry-run -s < $O/$p.patch; patch -p1 -s < $O/$p.patch; touch .p-$p; echo "applied $p"; }
export LOCALVERSION="$(sed 's/^[0-9.]*//' $A/include/config/kernel.release)"
scripts/config -e TOUCHSCREEN_MMS114 -e CHARGER_SMB136; make -s olddefconfig 2>/dev/null
echo "config changes:"; diff $A/.config .config || true
nice make -j8 zImage ti/omap/omap4-samsung-espresso10.dtb ti/omap/omap4-samsung-espresso10-p5113.dtb ti/omap/omap4-samsung-espresso7.dtb ti/omap/omap4-samsung-espresso10-p5100.dtb ti/omap/omap4-samsung-espresso7-p3100.dtb > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|Error|undefined" $O/build.log | head; exit 1; }
cmp drivers/power/supply/smb347-charger.c $A/drivers/power/supply/smb347-charger.c && echo "charger source same as beta 2" || { echo "CHARGER SOURCE DIFFERS"; exit 1; }
grep -E "Warning|warning:" $O/build.log | grep -E "espresso|mms114|smb136" | head || true
[ "$(cat include/config/kernel.release)" = "$(cat $A/include/config/kernel.release)" ] && echo "release same: $(cat include/config/kernel.release)" || { echo "RELEASE DIFFERS"; exit 1; }
cmp <(grep vmlinux Module.symvers | sort) <(grep vmlinux $A/Module.symvers | sort) && echo "symbol versions same: installed modules fit" || { echo "SYMBOL VERSIONS DIFFER"; exit 1; }
d() { scripts/dtc/dtc -q -s -I dtb -O dts $1 | grep -v phandle; }
diff <(d $A/$T/omap4-samsung-espresso10.dtb) <(d $T/omap4-samsung-espresso10.dtb) > $O/dt10.diff && echo "P5110 device tree unchanged" || { echo "P5110 DEVICE TREE CHANGED"; head -20 $O/dt10.diff; exit 1; }
img() { [ "$1" = 10 ] && export ZIMAGE=$A/arch/arm/boot/zImage; DTB=$K/$T/omap4-samsung-espresso$2.dtb bash $R/scripts/mkboot-alpha.sh $K $3-t1 $O > $O/img-$3.log 2>&1 || { echo "$3 IMAGE FAILED"; tail -5 $O/img-$3.log; return 1; }; grep -E "magisk.img .*free|header" $O/img-$3.log; }
img 10 10-p5113 p5113 & a=$!; img 10 10-p5100 p5100 & b=$!; img 7 7 p3110 & c=$!; img 7 7-p3100 p3100 & e=$!; wait $a; wait $b; wait $c; wait $e
cp $O/boot-p{5113,5100,3110,3100}-t1-magisk.img $F/; sha256sum $F/boot-p*-t1-magisk.img | cut -c1-12,65-; echo "build end"
