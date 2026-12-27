#!/bin/bash
# WSL: alpha4c = alpha4 + f2fs-ignore-prjquota-without-feature.patch, ramdisk with the F2FS fstab. Only zImage changes. No device access.
set -e; K=~/p5110/kernel-6.12-alpha4; O=~/p5110/alpha4c-out; R=/mnt/c/Users/USER/Documents/sgx540-open; F=/mnt/c/Users/USER/flash-stage; mkdir -p $O; cd $K
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
rel=$(cat include/config/kernel.release); cp Module.symvers $O/symvers.before; grep -c "" .config > $O/cfg.before; sha256sum .config > $O/cfg.sha
P=$R/patches/kernel/f2fs-ignore-prjquota-without-feature.patch
grep -q "ignoring prjquota" fs/f2fs/super.c || patch -p1 --no-backup-if-mismatch < $P
nice make -j6 KBUILD_BUILD_VERSION=1 zImage ti/omap/omap4-samsung-espresso10.dtb > $O/build.log 2>&1 || { echo FAILED; grep -n "error" $O/build.log | head; exit 1; }
echo "warnings: $(grep -c 'warning:' $O/build.log)"; sha256sum -c $O/cfg.sha; [ "$rel" = "$(cat include/config/kernel.release)" ] && echo "release same: $rel"
awk '$3=="vmlinux"{print $1,$2}' $O/symvers.before | sort > $O/a; awk '{print $2,$1}' vmlinux.symvers 2>/dev/null | wc -l; awk '{print $1,$2}' vmlinux.symvers | sort > $O/b; cmp $O/a $O/b && echo "exported symbols and checksums identical (old modules fit)"
bash $R/scripts/mkboot-alpha.sh $K alpha4c $O | grep -E "\.img|header|kernel" | cut -c1-150; cp $O/boot-alpha4c*.img $F/; sha256sum $F/boot-alpha4c*.img | cut -c1-12,65-; stat -c '%s %n' $F/boot-alpha4c-magisk.img
