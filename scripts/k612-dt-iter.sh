#!/bin/bash
# Fast DT loop: copy any missing #include (dtsi/dt-bindings headers) from refs/openpvrsgx into ~/p5110/kernel-6.12, rebuild only the espresso10 dtb. Prints new files + errors.
K=~/p5110/kernel-6.12; R=/mnt/c/Users/USER/Documents/sgx540-open/refs/openpvrsgx
cd $K; export ARCH=arm CROSS_COMPILE=arm-linux-gnueabi-
for i in 1 2 3 4 5 6 7 8; do
  out=$(make ti/omap/omap4-samsung-espresso10.dtb 2>&1)
  miss=$(echo "$out" | grep -oE "fatal error: [^:]+: No such file" | sed 's/fatal error: //; s/: No such file//' | head -1)
  if [ -n "$miss" ]; then
    src=$(cd $R && find arch include -name "$(basename $miss)" -path "*${miss}" 2>/dev/null | head -1)
    [ -z "$src" ] && src=$(cd $R && find arch include -name "$(basename $miss)" | head -1)
    [ -z "$src" ] && { echo "CANNOT FIND $miss"; break; }
    case $src in arch/arm/boot/dts/*) dst=$(dirname $src);; *) dst=$(dirname $src);; esac
    mkdir -p $dst; cp $R/$src $K/$src; echo "copied $src"; continue
  fi
  echo "$out" | grep -E "Error|error|Warning|warning|DTC|DTB" | head -25; break
done
ls -la arch/arm/boot/dts/ti/omap/omap4-samsung-espresso10.dtb 2>&1 | cut -c1-120
