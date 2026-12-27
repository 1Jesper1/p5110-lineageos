#!/bin/bash
# Runs INSIDE WSL. zImage+dtbs+modules from the CURRENT .config (no defconfig regen), twl 32k commit left out (as in test8/9),
# then boot image (mkboot-initlog.sh) and Wi-Fi/BT modules into the device tree. Log ~/p5110/k612-bt-build.log
set -e
R=$(cd "$(dirname "$0")/.." && pwd); LOG=~/p5110/k612-bt-build.log
D=~/android/lineage24/device/samsung/espressowifi/modules; ST=~/p5110/modstage
cd ~/p5110/kernel-6.12; export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
cp -n .config ~/p5110/config-test9
F=$(git diff --name-only de1602f57 e20bd5c4d)
git diff --quiet HEAD -- $F || { echo "uncommitted changes in $F, abort"; exit 1; }
trap 'git checkout -q HEAD -- $F' EXIT
git checkout -q de1602f57 -- $F
# hang logs: add only the ramoops node back (the rest of e20bd5c4d stays out)
DTSI=$(echo "$F" | grep espresso-common.dtsi)
sed -i '/continuous_splash: framebuffer@bef00000 {/i\		ramoops@9fc00000 {\n\t\t\tcompatible = "ramoops";\n\t\t\treg = <0x9fc00000 0x100000>;\n\t\t\trecord-size = <0x20000>;\n\t\t\tconsole-size = <0x40000>;\n\t\t\tpmsg-size = <0x40000>;\n\t\t};\n' $DTSI
grep -q ramoops@9fc00000 $DTSI || { echo "ramoops node not added"; exit 1; }
scripts/config -d RT_GROUP_SCHED -e SOFTLOCKUP_DETECTOR -e BOOTPARAM_SOFTLOCKUP_PANIC -e DETECT_HUNG_TASK --set-val PANIC_TIMEOUT 10 -d SUSPEND; make olddefconfig > $LOG 2>&1
# only the Wi-Fi/BT modules the tablet uses (not every =m in the config); AOSP runs depmod itself
KO="net/wireless/cfg80211.ko drivers/net/wireless/broadcom/brcm80211/brcmutil/brcmutil.ko
 drivers/net/wireless/broadcom/brcm80211/brcmfmac/brcmfmac.ko drivers/net/wireless/broadcom/brcm80211/brcmfmac/wcc/brcmfmac-wcc.ko
 net/bluetooth/bluetooth.ko drivers/bluetooth/btbcm.ko drivers/bluetooth/hci_uart.ko crypto/ecc.ko crypto/ecdh_generic.ko"
{ make -j8 zImage dtbs && make -j8 $KO; } >> $LOG 2>&1 || { echo "build failed"; grep -m8 -E 'error|Error' $LOG; exit 1; }
grep -E "RT_GROUP_SCHED|CONFIG_SUSPEND[= ]|SOFTLOCKUP_DETECTOR" .config; diff ~/p5110/config-test9 .config | head -8
rm -f $D/*.ko
for m in $KO; do ${CROSS_COMPILE}strip --strip-debug -o $D/$(basename $m) $m; done
echo "copied $(ls $D/*.ko | wc -l) modules"
bash $R/scripts/mkboot-initlog.sh >> $LOG 2>&1
ls -l ~/p5110/boot612/boot612-log.img
