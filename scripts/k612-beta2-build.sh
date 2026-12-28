#!/bin/bash
# WSL: beta 2 kernel = beta 1 kernel (alpha5wj) + smb347-supplies-gauge (Android sees "charging" instead of "unknown"). Never flashes.
# usage: k612-beta2-build.sh kernel | boot   (boot after the system build: it takes the ramdisk from out-p5110)
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-alpha5wj; K=$P/kernel-6.12-beta2; O=$P/beta2-out; F=/mnt/c/Users/USER/flash-stage; D=arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
if [ "${1:-}" = kernel ]; then
  [ -d $K ] || { rm -rf $K.tmp; cp -a $A $K.tmp; mv $K.tmp $K; }; mkdir -p $O; cd $K
  p=smb347-supplies-gauge; [ -f .p-$p ] || { tr -d '\r' < $R/patches/kernel/$p.patch > $O/$p.patch; patch -p1 --dry-run -s < $O/$p.patch; patch -p1 -s < $O/$p.patch; touch .p-$p; echo "applied $p"; }
  # the installed modules check the release name: keep the one of beta 1
  export LOCALVERSION="$(sed 's/^[0-9.]*//' $A/include/config/kernel.release)"
  nice make -j4 zImage ti/omap/omap4-samsung-espresso10.dtb > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/build.log | head; exit 1; }
  echo "warnings: $(grep -c 'warning:' $O/build.log || true); compiled: $(grep -cE '^ +CC ' $O/build.log)"
  [ "$(cat include/config/kernel.release)" = "$(cat $A/include/config/kernel.release)" ] && cmp .config $A/.config && echo "release and config same" || { echo "RELEASE OR CONFIG DIFFERS"; exit 1; }
  cmp <(grep vmlinux Module.symvers | sort) <(grep vmlinux $A/Module.symvers | sort) && echo "symbol versions same: installed modules fit" || { echo "SYMBOL VERSIONS DIFFER"; exit 1; }
  cmp $D $A/$D && echo "device tree same"; echo "changed sources:"; for f in $(find drivers/power sound/soc drivers/gpu/drm/omapdrm arch/arm/mach-omap2 -name '*.[chS]'); do cmp -s $f $A/$f || echo $f; done
  grep -c max170xx_battery <(strings drivers/power/supply/smb347-charger.o); echo "kernel end"
elif [ "${1:-}" = boot ]; then
  cd $K; bash <(tr -d '\r' < $R/scripts/mkboot-alpha.sh) $K beta2 $O | grep -E "\.img|header|kernel|OVER" | cut -c1-150
  cp $O/boot-beta2.img $O/boot-beta2-magisk.img $F/; sha256sum $F/boot-beta2*.img | cut -c1-12,65-; echo "build end"
else sed -n 2,3p "$0"; exit 1; fi
