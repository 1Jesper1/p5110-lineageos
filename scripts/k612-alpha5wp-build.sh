#!/bin/bash
# WSL: alpha5wp = alpha5wj + pool of zeroed, written back pages for screen buffers (k612-heap-pool-patch.py, off unless system_heap.pool_mb is set). Never flashes.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-alpha5wj; K=$P/kernel-6.12-alpha5wp; O=$P/alpha5wp-out; F=/mnt/c/Users/USER/flash-stage; H=drivers/dma-buf/heaps/system_heap.c
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
[ -d $K ] || { cp -a $A $K.tmp; mv $K.tmp $K; }; mkdir -p $O; cd $K
python3 $R/scripts/k612-heap-pool-patch.py $A/$H $O/system_heap.c; cmp -s $O/system_heap.c $H || cp $O/system_heap.c $H
export LOCALVERSION="$(sed 's/^[0-9.]*//' $A/include/config/kernel.release)"
nice make -j8 W=1 ${H%.c}.o > $O/heap.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/heap.log | head; exit 1; }
grep -n "system_heap.c.*warning" $O/heap.log || echo "heap: no warnings"
nice make -j8 zImage ti/omap/omap4-samsung-espresso10.dtb > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/build.log | head; exit 1; }
[ "$(cat include/config/kernel.release)" = "$(cat $A/include/config/kernel.release)" ] && cmp .config $A/.config && echo "release and config same" || { echo "RELEASE OR CONFIG DIFFERS"; exit 1; }
cmp <(grep vmlinux Module.symvers | sort) <(grep vmlinux $A/Module.symvers | sort) && echo "symbol versions same: installed modules fit" || { echo "SYMBOL VERSIONS DIFFER"; exit 1; }
bash $R/scripts/mkboot-alpha.sh $K alpha5wp $O | grep -E "\.img|header|kernel" | cut -c1-150
cp $O/boot-alpha5wp*.img $F/; ls -l $F/boot-alpha5wp*.img | awk '{print $5,$9}'; sha256sum $F/boot-alpha5wp*.img | cut -c1-12,65-; echo "build end"
