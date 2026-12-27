#!/bin/bash
# Runs INSIDE WSL. Rebuild zImage+dtb, build modules, copy Wi-Fi/BT modules (+deps) into the device tree. Log ~/p5110/k612-modules.log
S=$(dirname "$0"); LOG=~/p5110/k612-modules.log; ST=~/p5110/modstage
D=~/android/lineage24/device/samsung/espressowifi/modules
bash $S/k612-zimage2.sh; tail -n 1 ~/p5110/k612-zimage2.log | grep -q 'EXIT 0' || { echo "zImage failed"; exit 1; }
cd ~/p5110/kernel-6.12; export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
rm -rf $ST; { make -j4 modules && make modules_install INSTALL_MOD_PATH=$ST INSTALL_MOD_STRIP=1; } > $LOG 2>&1 || { echo "modules failed"; grep -m5 -E 'error:|Error' $LOG; exit 1; }
V=$(ls $ST/lib/modules); rm -rf $D; mkdir -p $D
echo '*.ko' > $D/.gitignore
python3 - $ST/lib/modules/$V $D <<'PY'
import sys,os,shutil
root,dst=sys.argv[1:3]; dep={}; by={}
for l in open(root+'/modules.dep'):
    k,v=l.split(':'); dep[k]=v.split(); by[os.path.basename(k)[:-3].replace('-','_')]=k
todo=[by[n] for n in ('brcmfmac','brcmfmac_wcc','hci_uart') if n in by]; seen=set()
while todo:
    m=todo.pop()
    if m not in seen: seen.add(m); todo+=dep[m]
for m in seen: shutil.copy(root+'/'+m,dst)
print('copied',sorted(os.path.basename(m) for m in seen))
PY
du -sh $D | cut -f1
