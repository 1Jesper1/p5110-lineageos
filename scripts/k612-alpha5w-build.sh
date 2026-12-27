#!/bin/bash
# WSL: alpha5w = alpha5v + Bluetooth UART at 3 Mbaud (DT max-speed) + dmtimer: never restore over a timer that kept its state (M3 tick). Never flashes.
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; A=$P/kernel-6.12-alpha5v; K=$P/kernel-6.12-alpha5w; O=$P/alpha5w-out; F=/mnt/c/Users/USER/flash-stage
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
[ -d $K ] || { cp -a $A $K.tmp; mv $K.tmp $K; }; mkdir -p $O; cd $K
python3 - <<'PY'
p='arch/arm/boot/dts/ti/omap/omap4-samsung-espresso-common.dtsi'; s=open(p).read()
if 'max-speed = <3000000>' not in s:
    a='\t\tcompatible = "brcm,bcm4330-bt";\n'; assert s.count(a)==1; open(p,'w').write(s.replace(a,a+'\t\tmax-speed = <3000000>;\n'))
p='drivers/clocksource/timer-ti-dm.c'; s=open(p).read()
if 'may own it' not in s:
    a='''		if (dmtimer_read(timer, OMAP_TIMER_LOAD_REG) == timer->context.tldr &&
		    dmtimer_read(timer, OMAP_TIMER_CTRL_REG) == timer->context.tclr)
			break;
'''
    b='''		if (dmtimer_read(timer, OMAP_TIMER_LOAD_REG) == timer->context.tldr &&
		    dmtimer_read(timer, OMAP_TIMER_CTRL_REG) == timer->context.tclr)
			break;
		/* Different but not at reset values: power was kept, a remote processor may own it. */
		if (dmtimer_read(timer, OMAP_TIMER_LOAD_REG) ||
		    dmtimer_read(timer, OMAP_TIMER_CTRL_REG))
			break;
'''
    assert s.count(a)==1; open(p,'w').write(s.replace(a,b))
PY
for f in arch/arm/boot/dts/ti/omap/omap4-samsung-espresso-common.dtsi drivers/clocksource/timer-ti-dm.c; do diff -u $A/$f $K/$f || true; done
nice make -j8 zImage ti/omap/omap4-samsung-espresso10.dtb > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|undefined" $O/build.log | head; exit 1; }
echo "warnings: $(grep -c 'warning:' $O/build.log || true)"
[ "$(cat include/config/kernel.release)" = "$(cat $A/include/config/kernel.release)" ] && cmp .config $A/.config && echo "release and config same"
cmp <(grep vmlinux Module.symvers | sort) <(grep vmlinux $A/Module.symvers | sort) && echo "symbol versions same: installed modules fit"
bash $R/scripts/mkboot-alpha.sh $K alpha5w $O | grep -E "\.img|header|kernel" | cut -c1-150
cp $O/boot-alpha5w*.img $F/; sha256sum $F/boot-alpha5w*.img | cut -c1-12,65-; echo "build end"
