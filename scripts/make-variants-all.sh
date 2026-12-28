#!/bin/bash
# WSL: boot images, the ONE test zip for all six Tab 2 models, content checks and release folder. Never flashes or uploads.
# usage: make-variants-all.sh <raw system.img>
set -euo pipefail
R=/mnt/c/Users/USER/Documents/sgx540-open; O=~/p5110/variants-out; S=$1; H=$(sha256sum < $S | cut -c1-64); Z=$O/lineage-24.0-tab2-beta3.zip; echo "system $H"
I=~/p5110/beta3-out # boot images of k612-beta3-build.sh boot, not made again here: they must be the ones in flash-stage (tested)
for m in p5113 p5100 p3110 p3100; do cmp $I/boot-$m-b3-magisk.img /mnt/c/Users/USER/flash-stage/boot-$m-b3-magisk.img; done
rm -f $Z ${Z%.zip}-format-data.zip; nice python3 $R/scripts/mkzip-variant.py $I $S $Z
unzip -p $Z install.info > $O/info.txt; grep -q "^system_sha=$H" $O/info.txt
[ "$(for i in $(seq 0 $(($(grep ^pieces= $O/info.txt | cut -d= -f2)-1))); do unzip -p $Z system_$i.img; done | sha256sum | cut -c1-64)" = $H ] && echo "system in zip ok" & a=$!
unzip -tq $Z & b=$!; unzip -tq ${Z%.zip}-format-data.zip; wait $a; wait $b
# every boot image as it is in the zip: right model, right charger, touch and modem state in its device tree
D=~/p5110/kernel-6.12-variants/scripts/dtc/dtc; U=~/android/lineage24/system/tools/mkbootimg/unpack_bootimg.py
chk() { local k=$1 f=$2 model=$3 yes=$4 no=$5 w; w=$(mktemp -d); unzip -p $Z boot_$k.img > $w/b; cmp $w/b $I/boot-$f-b3-magisk.img
  python3 $U --boot_img $w/b --out $w/u > /dev/null; python3 - $w/u/kernel $w/dtb <<'P'
import sys; k=open(sys.argv[1],'rb').read(); i=k.rfind(b'\xd0\x0d\xfe\xed'); assert i>0 and i+int.from_bytes(k[i+4:i+8],'big')<=len(k); open(sys.argv[2],'wb').write(k[i:])
P
  $D -q -I dtb -O dts $w/dtb > $w/dts; grep -q "model = .*$model" $w/dts || { echo "$k: WRONG MODEL"; return 1; }
  for y in $yes; do grep -q "$y" $w/dts || { echo "$k: MISSING $y"; return 1; }; done; for n in $no; do ! grep -q "$n" $w/dts || { echo "$k: MUST NOT HAVE $n"; return 1; }; done
  echo "$k: $(grep -m1 -o 'model = .*' $w/dts) has: $yes; has not: $no"; rm -rf $w; }
chk 10w p5113 "(10 inch)" "summit,smb347 syna,rmi4 i2c-gpio5-bby" "smb136 mms136 CP_ON"; chk 10g p5100 P5100 "summit,smb347 syna,rmi4 CP_ON" "smb136 mms136"
chk 7w p3110 "7" "smb136 melfas,mms136 ltn070nl01" "summit,smb347 CP_ON"; chk 7g p3100 P3100 "smb136 melfas,mms136 ltn070nl01 CP_ON" "summit,smb347"
# the drivers themselves are in the kernels
for k in $O/../kernel-6.12-beta3:SMB136 $O/../kernel-6.12-beta3:SMB347; do grep -q "^CONFIG_CHARGER_${k#*:}=y" ${k%:*}/.config && echo "driver ${k#*:} built in: $(basename ${k%:*})" || { echo "DRIVER MISSING $k"; exit 1; }; done
bash $R/scripts/make-variants-release.sh; echo "ALL OK"
