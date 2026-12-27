#!/bin/bash
# WSL: combined kernel "alpha3" = copy of kernel-6.12-audio (sound, GPS uart, light sensor, k612-safety fixes)
# minus the untested reg_lcd power change, plus USB uevents and both TWL6032 32 kHz clocks kept on.
# No camera patches, no voltage changes. Safe to run again. Never flashes. See docs/KERNEL-ALPHA3.md.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-alpha3; K=$P/kernel-6.12-alpha3v
O=$P/alpha3v-out; STAGE=/mnt/c/Users/USER/flash-stage
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-

if [ ! -d $K ]; then
	pgrep -af "kernel-6.12-alpha3 " | grep -v "$$" | grep make && { echo "audio tree is being built"; exit 1; }
	need=$(du -sk $A | cut -f1); free=$(df -k --output=avail $P | tail -1)
	[ $free -gt $((need + 2000000)) ] || { echo "disk: need $need kB, free $free kB"; exit 1; }
	cp -a $A $K	# whole tree with .git and objects: same release string, incremental build
fi
mkdir -p $O; cd $K

python3 - <<'PY'
def edit(p, a, b, mark):
    s = open(p, encoding='utf-8', errors='surrogateescape', newline='').read()
    if mark in s: print('already done', p); return
    assert s.count(a) == 1, (p, s.count(a), a)
    open(p, 'w', encoding='utf-8', errors='surrogateescape', newline='').write(s.replace(a, b)); print('changed', p)
D = 'arch/arm/boot/dts/ti/omap/'
# undo the last step of k612-safety.py (panel power switching, never tested)
edit(D + 'omap4-samsung-espresso-common.dtsi', """		startup-delay-us = <20000>;
		off-on-delay-us = <300000>;
""", """		regulator-always-on;	/* keep the bootloader display powered without a panel driver */
""", 'regulator-always-on;	/* keep the bootloader display')
# Samsung keeps CLK32KG and CLK32KAUDIO always on (board-espresso-pmic.c); GPS has no clock of its own in DT
s = open('drivers/clk/clk-twl.c').read()
if 'CLK_IS_CRITICAL' not in s:
    a = '			.flags = CLK_IGNORE_UNUSED,\n'; assert s.count(a) == 2
    open('drivers/clk/clk-twl.c', 'w').write(s.replace(a, '			.flags = CLK_IGNORE_UNUSED | CLK_IS_CRITICAL,\n'))
    print('changed drivers/clk/clk-twl.c')
# Samsung muxset: GPS_CNTL (gpio 52) in safe mode with pull-down
a = 'OMAP4_IOPAD(0x18e, PIN_OUTPUT | MUX_MODE3)	/* kpd_row5.gpio_178: GPS reset */\n'
edit(D + 'omap4-samsung-espresso10.dts', a,
     a + '			OMAP4_IOPAD(0x078, PIN_INPUT_PULLDOWN | MUX_MODE7)	/* gpmc_ncs2.gpio_52: GPS_CNTL, safe mode */\n',
     'GPS_CNTL, safe mode')
PY
U=$R/patches/kernel/usb-android-uevent.patch
grep -q USB_CONFIGFS_UEVENT drivers/usb/gadget/Kconfig || tr -d '\r' < $U | git apply -
if [ ! -f .video-patched ]; then	# Ducati M3 video firmware support (docs/VIDEO-DECODE-IPC.md)
	for p in remoteproc-legacy-handshake omap-iommu-of-xlate rpmsg-legacy-header dmtimer-keep-counter; do tr -d '\r' < $R/kernel/p5110-$p.patch | git apply -; done
	python3 - arch/arm/boot/dts/ti/omap/omap4-samsung-espresso-common.dtsi $R/scripts/k612-video-build.sh <<'PY'
import sys
p, src = sys.argv[1:]; s = open(p).read(); v = open(src).read().replace('\r', '')
assert s.count('continuous_splash: framebuffer@bef00000') == 1 and '&ipu {' not in s
node = v.split("s = s[:a] + '''", 1)[1].split("'''", 1)[0]
tail = v.split("s += '''", 1)[1].split("'''", 1)[0]
a = s.index('continuous_splash: framebuffer@bef00000')
open(p, 'w').write(s[:a] + node + s[a:] + tail)
PY
	touch .video-patched
fi
scripts/config -e USB_CONFIGFS_UEVENT -m RPMSG_VIRTIO -m RPMSG_NS -e OMAP_REMOTEPROC_WATCHDOG
grep -q 'vmalloc=384m' .config || sed -i 's/^\(CONFIG_CMDLINE="[^"]*\)"/\1 vmalloc=384m"/' .config
make olddefconfig > $O/config.log 2>&1
grep -q '^CONFIG_USB_CONFIGFS_UEVENT=y' .config || { echo "uevent option lost"; exit 1; }
grep -q '^CONFIG_POWER_AVS_OMAP' .config && { echo "voltage feature on"; exit 1; }

nice make -j2 zImage ti/omap/omap4-samsung-espresso10.dtb modules > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/build.log | head; exit 1; }
echo "warnings: $(grep -c 'warning:' $O/build.log || true)"; grep 'warning:' $O/build.log | head -n 5 || true
rm -rf $O/modules; make INSTALL_MOD_PATH=$O/modules INSTALL_MOD_STRIP=1 modules_install > $O/modinst.log 2>&1

rel=$(cat include/config/kernel.release); ref=$(cat $P/kernel-6.12-alpha2/include/config/kernel.release)
echo "release $rel / alpha2 $ref"; [ "$rel" = "$ref" ] || { echo "RELEASE DIFFERS"; exit 1; }
# Against alpha2 the sound CRCs differ (sound is built in here) and so do 13 musb_* (struct musb_ep grew in
# k612-safety.py). What matters: nothing changed against the audio kernel, and the alpha2 modules still load.
cmp -s <(sort $A/vmlinux.symvers) <(sort vmlinux.symvers) && echo "vmlinux CRCs: same as audio" || echo "vmlinux CRCs changed against alpha3: $(diff <(sort $A/vmlinux.symvers) <(sort vmlinux.symvers) | grep -c "^>") (module check below decides)"
python3 - $P <<'PY'
import sys, glob, os, subprocess, collections
P = sys.argv[1] + '/'
sv = lambda f: {l.split()[1]: (l.split()[0], l.split()[2]) for l in open(f)}
new = sv('Module.symvers'); old = sv(P + 'kernel-6.12-alpha2/Module.symvers')
ch = [s for s in old if s in new and old[s][0] != new[s][0]]
print('CRCs changed vs alpha2:', len(ch), dict(collections.Counter(old[s][1].split('/')[0] for s in ch)))
bad = []; kos = glob.glob(P + 'alpha2-out/modules/*.ko'); assert kos
for k in kos:
    subprocess.run(['arm-linux-gnueabi-objcopy', '-O', 'binary', '--only-section=__versions', k, '/tmp/alpha3-versions'], check=True)
    v = open('/tmp/alpha3-versions', 'rb').read()
    for i in range(0, len(v), 64):
        s = v[i+4:i+64].split(b'\0')[0].decode()
        # exports of the out-of-tree pvrsrvkm module are not in Module.symvers, before or now
        if s not in old and s not in new: continue
        if s not in new or int(new[s][0], 16) != int.from_bytes(v[i:i+4], 'little'): bad.append((os.path.basename(k), s))
print(len(kos), 'alpha2 modules, mismatching imports:', bad[:8]); sys.exit(bool(bad))
PY

scripts/dtc/dtc -q -I dtb -O dts arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb > $O/dtb.dts
python3 - $O/dtb.dts <<'PY'
import sys, re
s = open(sys.argv[1]).read()
def node(n):
    m = re.search(r'\n(\t*)' + n + r' \{\n(.*?)\n\1\};', s, re.S); return m.group(2) if m else ''
lcd = [b for b in re.findall(r'regulator[-\w]*lcd[-\w@]* \{(.*?)\};', s, re.S)]
assert lcd and 'regulator-always-on' in lcd[0] and 'off-on-delay-us' not in s and 'startup-delay-us = <0x4e20>' not in lcd[0], lcd
g = node('pinmux-gps-pins'); assert re.search(r'0x38 0x10f\b', g), g
assert 'ramoops@9fc00000' in s
print('dtb: reg_lcd always-on, no panel delays; gps pad 0x38=0x10f; ramoops present')
PY

bash $R/scripts/mkboot-alpha.sh $K alpha3v $O | grep -E "\.img|header|kernel" | cut -c1-150
