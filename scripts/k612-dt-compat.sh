#!/bin/bash
# For each compatible string in the espresso10 DT (+includes) report whether ~/p5110/kernel-6.12 has a driver match (of_device_id) or a binding doc.
cd ~/p5110/kernel-6.12; D=arch/arm/boot/dts/ti/omap
cpp -nostdinc -I include -I arch/arm/boot/dts -I $D -undef -x assembler-with-cpp $D/omap4-samsung-espresso10.dts 2>/dev/null | grep -oE 'compatible *= *"[^;]+;' | grep -oE '"[^"]+"' | tr -d '"' | sort -u > /tmp/compat.txt
echo "total $(wc -l < /tmp/compat.txt)"
while read c; do
  d=$(grep -rlF "\"$c\"" drivers sound 2>/dev/null | head -1); b=$(grep -rlF "$c" Documentation/devicetree/bindings 2>/dev/null | head -1)
  if [ -n "$d" ]; then echo "ok      $c  $d"; elif [ -n "$b" ]; then echo "BINDONLY $c  $b"; else echo "MISSING $c"; fi
done < /tmp/compat.txt | sort | awk '{print}' > ~/p5110/k612-compat.txt
grep -c "^ok" ~/p5110/k612-compat.txt; grep -v "^ok" ~/p5110/k612-compat.txt
