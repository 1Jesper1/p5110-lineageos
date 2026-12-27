#!/bin/bash
# Runs INSIDE WSL. Builds a 6.12 boot image with CHARGER_SMB347 (+ charger DT from the working tree). NEVER flashes.
# Same recipe as test11: current .config, twl 32k commit (clk-twl.c, twl-core.c) temporarily reverted to de1602f57.
# Log ~/p5110/k612-charger-build.log, last line EXIT n. Output ~/p5110/boot612/boot612-charger.img
R=$(cd "$(dirname "$0")/.." && pwd); LOG=~/p5110/k612-charger-build.log
cd ~/p5110/kernel-6.12 || exit 1
pgrep -f "make.*kernel-6.12" >/dev/null && { echo "BUILD RUNNING" > $LOG; exit 1; }
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
T="drivers/clk/clk-twl.c drivers/mfd/twl-core.c"
git diff --quiet HEAD -- $T || { echo "uncommitted changes in $T" > $LOG; exit 1; }
cp -n .config ~/p5110/config-test11-pre-charger
trap 'git checkout -q HEAD -- $T' EXIT
git checkout -q de1602f57 -- $T
scripts/config -e CHARGER_SMB347 -e BATTERY_MAX17042 -e I2C_GPIO
{ make olddefconfig && make -j6 zImage dtbs; } > $LOG 2>&1 || { echo "EXIT build-failed" >> $LOG; exit 1; }
grep -E 'CONFIG_CHARGER_SMB347|RT_GROUP_SCHED|CONFIG_SUSPEND=' .config >> $LOG
IMG=~/p5110/boot612/boot612-charger.img bash $R/scripts/mkboot-android.sh >> $LOG 2>&1; echo "EXIT $?" >> $LOG
