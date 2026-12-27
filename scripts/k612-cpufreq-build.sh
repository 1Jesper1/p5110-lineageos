#!/bin/bash
# Runs INSIDE WSL. Builds boot-test20 + CPUFREQ_DT (default governor performance). NEVER flashes.
# Keeps test20's ramdisk, dtb and cmdline. Temporarily reverts the twl 32k commit (test11 recipe) and the
# test21/22 charge-timer block (not in test20); .config and sources are restored on exit.
# Log ~/p5110/k612-cpufreq-build.log, last line EXIT n. Output flash-stage/los24-boot-test27-cpufreq.img
K=~/p5110/kernel-6.12; LOG=~/p5110/k612-cpufreq-build.log; W=~/p5110/cpufreq-build
STAGE=/mnt/c/Users/USER/flash-stage; MK=~/android/lineage24/system/tools/mkbootimg
OUT=$STAGE/los24-boot-test27-cpufreq.img
cd $K || exit 1
pgrep -x make >/dev/null && { echo "another make is running"; exit 1; }
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
T="drivers/clk/clk-twl.c drivers/mfd/twl-core.c"; C=drivers/power/supply/smb347-charger.c
git diff --quiet HEAD -- $T || { echo "uncommitted changes in $T"; exit 1; }
rm -rf $W; mkdir -p $W/bt20; cp -p .config $W/config.orig; cp -p $C $W/smb347.orig
trap 'git checkout -q HEAD -- $T; cp -p $W/smb347.orig $C; cp -p $W/config.orig .config' EXIT
git checkout -q de1602f57 -- $T
python3 - $C <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
a=s.index('\t/* auto recharge and APSD off'); b=s.index('\tret = smb347_start_stop_charging(smb);', a)
assert b-a < 500
open(p,'w').write(s[:a]+s[b:])
PY
[ $? = 0 ] || { echo "charger revert failed"; exit 1; }
scripts/config -e CPUFREQ_DT -e CPUFREQ_DT_PLATDEV -d CPU_FREQ_DEFAULT_GOV_ONDEMAND -e CPU_FREQ_DEFAULT_GOV_PERFORMANCE
{ make olddefconfig && make -j6 zImage; } > $LOG 2>&1 || { echo "EXIT build-failed" >> $LOG; tail -n 15 $LOG; exit 1; }
diff <(grep ^CONFIG $W/config.orig | sort) <(grep ^CONFIG .config | sort)
python3 $MK/unpack_bootimg.py --boot_img $STAGE/los24-boot-test20-nocache.img --out $W/bt20 >/dev/null
python3 - $W/bt20/kernel arch/arm/boot/zImage $W/zImage-dtb <<'PY'
import sys,struct
old,new,out=sys.argv[1:]
o=open(old,'rb').read(); end=struct.unpack('<I',o[0x2c:0x30])[0]
dtb=o[end:]; assert dtb[:4]==b'\xd0\x0d\xfe\xed', 'no dtb after old zImage'
open(out,'wb').write(open(new,'rb').read()+dtb)
PY
[ $? = 0 ] || { echo "EXIT dtb-failed" >> $LOG; exit 1; }
python3 $MK/mkbootimg.py --kernel $W/zImage-dtb --ramdisk $W/bt20/ramdisk \
  --base 0x40000000 --kernel_offset 0x8000 --ramdisk_offset 0x1000000 --second_offset 0xf00000 --tags_offset 0x100 \
  --pagesize 2048 --cmdline "console=tty0 console=ttyS2,115200 earlycon ignore_loglevel panic=10 rdinit=/init" -o $W/new.img
S=$(stat -c %s $W/new.img); [ $S -le 8388608 ] || { echo "OVER PARTITION LIMIT ($S)"; exit 1; }
cp $W/new.img $OUT; echo "size $S"; sha256sum $OUT; echo "EXIT 0" >> $LOG
