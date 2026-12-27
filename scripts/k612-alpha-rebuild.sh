#!/bin/bash
# WSL: rebuild zImage + dtb of both alpha trees after a built-in-only change (modules stay valid: checks Module.symvers), make boot images "b"
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-; R=/mnt/c/Users/USER/Documents/sgx540-open
for t in alpha alpha2; do
  K=~/p5110/kernel-6.12-$t; cd $K || exit 1; O=~/p5110/$t-out/b; mkdir -p $O; cp Module.symvers /tmp/symvers.$t
  nice make -j4 zImage ti/omap/omap4-samsung-espresso10.dtb > ~/p5110/$t-rebuild.log 2>&1 || { echo "$t FAILED"; grep -n "error" ~/p5110/$t-rebuild.log | head; exit 1; }
  grep -n "warning:.*" ~/p5110/$t-rebuild.log | head -3
  cp Module.symvers /tmp/symvers.$t.after; cmp /tmp/symvers.$t /tmp/symvers.$t.after && echo "$t: symbol list unchanged"
  n=$t; [ $t = alpha ] && n=alpha1; bash $R/scripts/mkboot-alpha.sh $K ${n}b $O 2>&1 | grep -E "\.img|header|kernel" | cut -c1-150
done
