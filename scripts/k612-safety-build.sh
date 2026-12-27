#!/bin/bash
# WSL: add scripts/k612-safety.py + config to one tree and rebuild zImage/dtb + boot images. usage: k612-safety-build.sh <alpha|alpha2|audio> <image tag>
t=$1; n=$2; R=/mnt/c/Users/USER/Documents/sgx540-open; K=~/p5110/kernel-6.12-$t; O=~/p5110/$t-out/$n; mkdir -p $O; cd $K || exit 1
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
[ -f $O/symvers ] || cp Module.symvers $O/symvers; [ -f $O/config.old ] || cp .config $O/config.old
python3 $R/scripts/k612-safety.py $K || exit 1
grep -q 'omap_wdt.early_enable=1' .config || sed -i 's/^\(CONFIG_CMDLINE=".*\)"$/\1 omap_wdt.early_enable=1"/' .config
scripts/config -e OMAP_WATCHDOG -e HARDLOCKUP_DETECTOR -e BOOTPARAM_HARDLOCKUP_PANIC -d POWER_AVS_OMAP
make olddefconfig > /dev/null 2>&1
for o in OMAP_WATCHDOG=y HARDLOCKUP_DETECTOR=y BOOTPARAM_HARDLOCKUP_PANIC=y WATCHDOG_HANDLE_BOOT_ENABLED=y PSTORE_RAM=y PSTORE_CONSOLE=y; do grep -q "^CONFIG_$o" .config || { echo "$t option $o lost"; exit 1; }; done
grep -q '^CONFIG_POWER_AVS_OMAP' .config && { echo "$t voltage feature still on"; exit 1; }
nice make -j4 zImage ti/omap/omap4-samsung-espresso10.dtb > $O/build.log 2>&1 || { echo "$t FAILED"; grep -nE "error|undefined" $O/build.log | head; exit 1; }
grep -n "warning:" $O/build.log | grep -v Kconfig | head -n 3
j() { awk '{print $2,$1}' $1 | sort; }
echo "$t: $(join <(j $O/symvers) <(j Module.symvers) | awk '$2!=$3' | wc -l) changed symbols; removed: $(join -v1 <(j $O/symvers) <(j Module.symvers) | awk '{print $1}' | head -n 8 | tr '\n' ' ')"
diff $O/config.old .config | grep '^[<>]' | cut -c1-60 | grep -v CMDLINE
bash $R/scripts/mkboot-alpha.sh $K $n $O 2>&1 | grep -E "\.img|header|kernel" | cut -c1-150
