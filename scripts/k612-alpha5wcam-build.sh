#!/bin/bash
# WSL: boot-alpha5wcam*.img = alpha5w kernel + the camera device tree patches of alpha5vcam (0001 + 0003). Run after k612-alpha5w-build.sh. Never flashes.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; K=$P/kernel-6.12-alpha5w; O=$P/alpha5w-out; V=$P/alpha5vcam-out; F=/mnt/c/Users/USER/flash-stage
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-; cd $K
[ -f .cam-dt ] || { for n in 0001 0003; do tr -d '\r' < $(ls $R/patches/camera/$n-*.patch) | git apply --include='arch/arm/boot/dts/*' -; done; touch .cam-dt; }
make ti/omap/omap4-samsung-espresso10.dtb > $O/dtb.log 2>&1 || { tail -5 $O/dtb.log; exit 1; }
d() { $K/scripts/dtc/dtc -q -I dtb -O dts $1; }; echo "device tree against the installed one (only max-speed expected):"
diff <(d $V/new.dtb) <(d arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb) || true
bash $R/scripts/mkboot-alpha.sh $K alpha5wcam $O | grep -E "\.img|header|kernel" | cut -c1-150
cp $O/boot-alpha5wcam*.img $F/; sha256sum $F/boot-alpha5wcam*.img | cut -c1-12,65-; echo "cam build end"
