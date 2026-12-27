#!/bin/bash
# WSL: alpha5v = alpha4c tree (sound, GPS, F2FS quota fix, lazy cache sync) + Ducati video support of alpha3v. No voltage changes. Never flashes.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-alpha4; K=$P/kernel-6.12-alpha5v; O=$P/alpha5v-out; F=/mnt/c/Users/USER/flash-stage
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
grep -q "ignoring prjquota" $A/fs/f2fs/super.c || { echo "alpha4 tree without the F2FS fix"; exit 1; }
[ -d $K ] || cp -a $A $K; mkdir -p $O; cd $K
if [ ! -f .video-patched ]; then
	for p in remoteproc-legacy-handshake omap-iommu-of-xlate rpmsg-legacy-header dmtimer-keep-counter; do tr -d '\r' < $R/kernel/p5110-$p.patch | git apply -; done
	python3 - arch/arm/boot/dts/ti/omap/omap4-samsung-espresso-common.dtsi $R/scripts/k612-video-build.sh <<'PY'
import sys
p, src = sys.argv[1:]; s = open(p).read(); v = open(src).read().replace('\r', '')
assert s.count('continuous_splash: framebuffer@bef00000') == 1 and '&ipu {' not in s
node = v.split("s = s[:a] + '''", 1)[1].split("'''", 1)[0]; tail = v.split("s += '''", 1)[1].split("'''", 1)[0]
a = s.index('continuous_splash: framebuffer@bef00000'); open(p, 'w').write(s[:a] + node + s[a:] + tail); print(node, tail)
PY
	touch .video-patched
fi
scripts/config -m RPMSG_VIRTIO -m RPMSG_NS -e OMAP_REMOTEPROC_WATCHDOG
grep -q 'vmalloc=384m' .config || sed -i 's/^\(CONFIG_CMDLINE="[^"]*\)"/\1 vmalloc=384m"/' .config
make olddefconfig > $O/config.log 2>&1; grep -q '^CONFIG_POWER_AVS_OMAP' .config && { echo "voltage feature on"; exit 1; }
diff $A/.config .config || true
nice make -j8 zImage ti/omap/omap4-samsung-espresso10.dtb modules > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/build.log | head; exit 1; }
echo "warnings: $(grep -c 'warning:' $O/build.log || true)"; rm -rf $O/modules; make INSTALL_MOD_PATH=$O/modules INSTALL_MOD_STRIP=1 modules_install > $O/modinst.log 2>&1
[ "$(cat include/config/kernel.release)" = "$(cat $A/include/config/kernel.release)" ] && echo "release same" || { echo "RELEASE DIFFERS"; exit 1; }
python3 - $A $K $HOME/android/lineage24/device/samsung/espressowifi/modules-k3 <<'PY'
import sys,glob,os,subprocess
A,K,D=sys.argv[1:]; sv=lambda f:{l.split()[1]:l.split()[0] for l in open(f)}
new=sv(K+'/Module.symvers'); old=sv(A+'/Module.symvers'); bad=[]; kos=glob.glob(D+'/**/*.ko',recursive=True); assert kos
for k in kos:
    subprocess.run(['arm-linux-gnueabi-objcopy','-O','binary','--only-section=__versions',k,'/tmp/a5-ver'],check=True); v=open('/tmp/a5-ver','rb').read()
    for i in range(0,len(v),64):
        s=v[i+4:i+64].split(b'\0')[0].decode()
        if s not in old and s not in new: continue
        if s not in new or int(new[s],16)!=int.from_bytes(v[i:i+4],'little'): bad.append((os.path.basename(k),s))
print(len(kos),'installed modules, mismatching imports:',bad[:8]); sys.exit(bool(bad))
PY
bash $R/scripts/mkboot-alpha.sh $K alpha5v $O | grep -E "\.img|header|kernel" | cut -c1-150; cp $O/boot-alpha5v*.img $F/; sha256sum $F/boot-alpha5v*.img | cut -c1-12,65-
