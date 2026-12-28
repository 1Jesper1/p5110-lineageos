#!/bin/bash
# WSL: beta 3 kernel for all Tab 2 models = the combined-zip kernel (kernel-6.12-variants) + eMMC DDR52 + one shared boot logo (tools/bootlogo). One zImage for all models. Own tree and output, beta 2 stays as it was. Never flashes.
# usage: k612-beta3-build.sh kernel | boot    kernel = copy the tree once, patch, build, check. boot = 4 boot images (after the system build: takes the ramdisk from out-p5110)
# Way back without DDR52: the beta 2 images flash-stage/boot-<model>-t1-magisk.img
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; P=$HOME/p5110; B=$P/kernel-6.12-beta2; A=$P/kernel-6.12-variants; K=$P/kernel-6.12-beta3; O=$P/beta3-out; F=/mnt/c/Users/USER/flash-stage; T=arch/arm/boot/dts/ti/omap
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-; DT="espresso10 espresso10-p5113 espresso10-p5100 espresso7 espresso7-p3100"
# logo only: console text black on black and no cursor. The messages are still made, so ramoops keeps them after a crash (a lower loglevel would lose them)
LOGO="fbcon=logo-pos:center,logo-count:1 vt.color=0 vt.global_cursor_default=0"
PATCHES="emmc-ddr52 mic-p3110 backlight-after-picture" # further beta 3 kernel patches: add the name (patches/kernel/NAME.patch), and adjust the checks below on purpose
mkdir -p $O
if [ "${1:-}" = kernel ]; then
  [ -f $A/.p-variants-02 ] && [ -f $A/arch/arm/boot/zImage ] || { echo "no combined-zip kernel, run k612-variants-build.sh"; exit 1; }
  [ -d $K ] || { rm -rf $K.tmp; cp -a --reflink=auto $A $K.tmp; mv $K.tmp $K; echo "tree copied"; }; cd $K
  for p in $PATCHES; do [ -f .p-$p ] || { tr -d '\r' < $R/patches/kernel/$p.patch > $O/$p.patch; patch -p1 --dry-run -s < $O/$p.patch; patch -p1 -s < $O/$p.patch; touch .p-$p; echo "applied $p"; }; done
  # boot logo: own picture instead of the penguin, once, centred (fbcon options of 6.12, no code change)
  tr -d '\r' < $R/tools/bootlogo/logo_linux_clut224.ppm > $O/logo.ppm; cmp -s $O/logo.ppm drivers/video/logo/logo_linux_clut224.ppm || { cp $O/logo.ppm drivers/video/logo/logo_linux_clut224.ppm; echo "logo changed"; }
  grep -q "=\"$LOGO console" .config || { grep '^CONFIG_CMDLINE=' $A/.config > $O/cmdline; sed -i -e "/^CONFIG_CMDLINE=/{r $O/cmdline" -e 'd}' .config; }
  grep -q "$LOGO" .config || sed -i "s/^CONFIG_CMDLINE=\"/&$LOGO /" .config
  # fbcon leaves the logo out when the message level is <= this limit, and ours is 4 (seen 12-28: no logo on the P5110)
  sed -i 's/^CONFIG_CONSOLE_LOGLEVEL_QUIET=4$/CONFIG_CONSOLE_LOGLEVEL_QUIET=3/' .config
  # no messages on the screen: even black on black they paint over the logo (seen 12-28). ttynull = /dev/console still works, ramoops still gets every message
  sed -i -e '/^CONFIG_CMDLINE=/s/ console=tty0 / console=ttynull /' -e 's/^# CONFIG_NULL_TTY is not set$/CONFIG_NULL_TTY=y/' .config
  export LOCALVERSION="$(sed 's/^[0-9.]*//' $B/include/config/kernel.release)" # the installed modules check the release name
  nice make -j${J:-4} zImage $(for d in $DT; do echo ti/omap/omap4-samsung-$d.dtb; done) > $O/build.log 2>&1 || { echo FAILED; grep -nE "error|Error|undefined" $O/build.log | head; exit 1; }
  echo "compiled: $(grep -cE '^ +CC ' $O/build.log || true) C files, $(grep -cE '^ +DTC ' $O/build.log || true) device trees"
  cmp include/config/kernel.release $B/include/config/kernel.release && [ "$(diff $A/.config <(sed "s/^\(CONFIG_CMDLINE=\"\)$LOGO /\1/; s/^CONFIG_CONSOLE_LOGLEVEL_QUIET=3$/CONFIG_CONSOLE_LOGLEVEL_QUIET=4/; /^CONFIG_CMDLINE=/s/console=ttynull /console=tty0 /; s/^CONFIG_NULL_TTY=y$/# CONFIG_NULL_TTY is not set/" .config))" = "" ] && grep -q "$LOGO" .config && grep -q '^CONFIG_CONSOLE_LOGLEVEL_QUIET=3$' .config && grep -q '^CONFIG_NULL_TTY=y$' .config && grep -q '^CONFIG_CMDLINE=.* console=ttynull ' .config && echo "release same, config same except the logo options" || { echo "RELEASE OR CONFIG DIFFERS"; exit 1; }
  cmp <(grep vmlinux Module.symvers | sort) <(grep vmlinux $B/Module.symvers | sort) && echo "symbol versions same: installed modules fit" || { echo "SYMBOL VERSIONS DIFFER"; exit 1; }
  # only the DDR line may differ, once, inside the eMMC node, on every model
  for d in $DT; do scripts/dtc/dtc -q -I dtb -O dts $A/$T/omap4-samsung-$d.dtb > $O/$d.old; scripts/dtc/dtc -q -I dtb -O dts $T/omap4-samsung-$d.dtb > $O/$d.new
    # allowed on every model: DDR52, the two backlight waits; the P3110 also gets its second microphone (P3100: only the unused pin group). Phandle numbers shift, so they are left out
    f() { sed -E 's/<0x[0-9a-f]+( 0x[0-9a-f]+)*>/<N>/; /phandle/d' $1 | tr -d '\t'; }; w="mmc-ddr-1_8v; post-pwm-on-delay-ms pwm-off-delay-ms"; case $d in espresso7*) w="$w sub-mic-bias-gpios sub_mic_pins pinmux-sub-mic-pins pinctrl-single,pins pinctrl-0 }; sound";; esac
    x=$(diff <(f $O/$d.old) <(f $O/$d.new) | grep '^[<>]' | grep -vF "$(echo $w | tr ' ' '\n')" | grep -vE '^[<>] *$' || true); n=$(grep -c 'sub-mic-bias-gpios = ' $O/$d.new || true)
    [ -z "$x" ] && grep -B3 -A3 'mmc-ddr-1_8v' $O/$d.new | grep -q 'ti,non-removable' && [ $(grep -c 'post-pwm-on-delay-ms = <0x64>' $O/$d.new) = 1 ] && [ $n = $([ $d = espresso7 ] && echo 1 || echo 0) ] && echo "$d: only DDR52, backlight waits, second mic $n" || { echo "$d: UNEXPECTED DEVICE TREE CHANGE"; echo "$x" | head; exit 1; }; done
  touch $O/kernel-ok; echo "kernel end"
elif [ "${1:-}" = boot ]; then
  [ -f $O/kernel-ok ] && [ $O/kernel-ok -nt $K/$T/omap4-samsung-espresso10-p5113.dtb ] || { echo "run kernel first"; exit 1; }
  # all models: the same zImage (with Melfas touch and SMB136 built in; without their device tree nodes they do nothing)
  img() { ZIMAGE=$K/arch/arm/boot/zImage DTB=$K/$T/omap4-samsung-espresso$2.dtb bash <(tr -d '\r' < $R/scripts/mkboot-alpha.sh) $K $3-b3 $O > $O/img-$3.log 2>&1 && grep -q '^header: same' $O/img-$3.log && grep -a -q 'mmc-ddr-1_8v' $O/boot-$3-b3-magisk.img \
    && echo "$3: $(grep -E 'magisk.img .*free' $O/img-$3.log)" || { echo "$3 IMAGE FAILED"; tail -5 $O/img-$3.log; return 1; }; }
  j=; img 10 10-p5113 p5113 & j="$j $!"; img 10 10-p5100 p5100 & j="$j $!"; img 7 7 p3110 & j="$j $!"; img 7 7-p3100 p3100 & j="$j $!"; for x in $j; do wait $x; done
  cp $O/boot-p{5113,5100,3110,3100}-b3-magisk.img $F/; sha256sum $F/boot-p*-b3-magisk.img | cut -c1-12,65-; echo "build end"
else sed -n 2,4p "$0"; exit 1; fi
