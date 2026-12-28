#!/bin/bash
# WSL: boot image with eMMC DDR52 = the installed one (boot-p5113-t1-magisk) with ONE device tree property more: mmc-ddr-1_8v on mmc@480b4000.
# Same zImage and ramdisk recipe as k612-variants-build.sh. Never flashes. Output flash-stage/boot-p5113-ddr52-magisk.img
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-beta2; K=$P/kernel-6.12-variants; V=$P/variants-out; O=$P/ddr52-out; F=/mnt/c/Users/USER/flash-stage
T=arch/arm/boot/dts/ti/omap; DTC=$K/scripts/dtc/dtc; export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-; mkdir -p $O
cp $K/$T/omap4-samsung-espresso10-p5113.dtb $O/base.dtb; $DTC -q -I dtb -O dts $O/base.dtb > $O/base.dts
python3 - $O/base.dts $O/new.dts <<'P'
import re,sys
s=open(sys.argv[1]).read(); m=[x for x in re.finditer(r'^(\t*)mmc@[0-9a-f]+ \{\n(?:(?!^\1\};).*\n)*',s,re.M) if 'ti,non-removable' in x.group(0) and 'bus-width = <0x08>' in x.group(0)]
assert len(m)==1,len(m); b=m[0]; print(b.group(0)[:600]); i=b.group(0).index('\t'*(len(b.group(1))+1)+'ti,non-removable;')+b.start()
open(sys.argv[2],'w').write(s[:i]+'\t'*(len(b.group(1))+1)+'mmc-ddr-1_8v;\n'+s[i:])
P
$DTC -q -I dts -O dtb $O/new.dts > $O/ddr52.dtb; diff $O/base.dts <($DTC -q -I dtb -O dts $O/ddr52.dtb) || true
# repack the installed image: its own zImage, ramdisk and header, only the appended device tree is new
M=~/android/lineage24/system/tools/mkbootimg; OLD=$V/boot-p5113-t1-magisk.img; NEW=$O/boot-p5113-ddr52-magisk.img
cmp $OLD $F/boot-p5113-t1-magisk.img; rm -rf $O/u-old $O/u-new; Z=$(stat -c %s $A/arch/arm/boot/zImage)
python3 $M/unpack_bootimg.py --boot_img $OLD --out $O/u-old --format=mkbootimg > $O/args
cmp <(cat $A/arch/arm/boot/zImage $O/base.dtb) $O/u-old/kernel && echo "installed kernel = beta 2 zImage + base device tree"
cat $A/arch/arm/boot/zImage $O/ddr52.dtb > $O/kernel-new; sed -i "s#$O/u-old/kernel#$O/kernel-new#" $O/args
eval "python3 $M/mkbootimg.py $(cat $O/args) -o $NEW"
python3 $M/unpack_bootimg.py --boot_img $NEW --out $O/u-new > $O/h-new; python3 $M/unpack_bootimg.py --boot_img $OLD --out $O/u-old > $O/h-old; diff $O/h-old $O/h-new || true
for f in $O/u-old/*; do cmp $f $O/u-new/$(basename $f) && echo "$(basename $f) same" || true; done
cmp -n $Z $O/u-old/kernel $O/u-new/kernel && echo "zImage part same"
[ $(stat -c %s $O/boot-p5113-ddr52-magisk.img) -le 8388608 ] && echo "size ok $(stat -c %s $O/boot-p5113-ddr52-magisk.img)"
cp $O/boot-p5113-ddr52-magisk.img $F/; sha256sum $F/boot-p5113-ddr52-magisk.img $F/boot-p5113-t1-magisk.img; echo "build end"
