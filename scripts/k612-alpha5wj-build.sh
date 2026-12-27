#!/bin/bash
# WSL: alpha5wj = alpha5w incl. the camera device tree + headphone jack (jack-01) + display buffer cache (tiler-keep-01, off unless omapdrm.tiler_cache_mb is set). Never flashes.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-alpha5w; K=$P/kernel-6.12-alpha5wj; O=$P/alpha5wj-out; F=/mnt/c/Users/USER/flash-stage
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
[ -f $A/.cam-dt ] || { echo "alpha5w has no camera device tree"; exit 1; }
[ -d $K ] || { cp -a $A $K.tmp; mv $K.tmp $K; }; mkdir -p $O; cd $K
for p in jack-01-headphone-jack tiler-keep-01; do [ -f .p-$p ] || { tr -d '\r' < $R/patches/kernel/$p.patch > $O/$p.patch; patch -p1 --dry-run -s < $O/$p.patch; patch -p1 -s < $O/$p.patch; touch .p-$p; echo "applied $p"; }; done
# the installed modules check the release name: keep the one of alpha5w (its code was committed after its build)
[ -d .git ] && mv .git git.off
export LOCALVERSION="$(sed 's/^[0-9.]*//' $A/include/config/kernel.release)"
nice make -j8 zImage ti/omap/omap4-samsung-espresso10.dtb > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/build.log | head; exit 1; }
echo "warnings: $(grep -c 'warning:' $O/build.log || true)"
[ "$(cat include/config/kernel.release)" = "$(cat $A/include/config/kernel.release)" ] && cmp .config $A/.config && echo "release and config same" || { echo "RELEASE OR CONFIG DIFFERS"; exit 1; }
cmp <(grep vmlinux Module.symvers | sort) <(grep vmlinux $A/Module.symvers | sort) && echo "symbol versions same: installed modules fit" || { echo "SYMBOL VERSIONS DIFFER"; exit 1; }
d() { scripts/dtc/dtc -q -I dtb -O dts $1; }; D=arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb; echo "device tree changes:"; diff <(d $A/$D) <(d $D) | head -30 || true
bash $R/scripts/mkboot-alpha.sh $K alpha5wj $O | grep -E "\.img|header|kernel" | cut -c1-150
cp $O/boot-alpha5wj*.img $F/; sha256sum $F/boot-alpha5wj*.img | cut -c1-12,65-; echo "build end"
