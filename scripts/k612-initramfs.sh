#!/bin/bash
# Build minimal armv7 initramfs for the 6.12 test boot. Runs INSIDE WSL (call via scripts/wsl.sh).
# Output: ~/p5110/boot612/initramfs.cpio.gz. No device access. Does not modify the kernel tree.
set -euo pipefail
OUT=~/p5110/boot612; BB=${BUSYBOX:-$HOME/mgk/busybox}   # Magisk's static ARM busybox (GPL)
KSRC=~/p5110/kernel-6.12
mkdir -p $OUT/dl $OUT/rootfs; cd $OUT
file -L "$BB" | grep -q 'ARM.*statically linked' || { echo "busybox $BB is not static ARM"; exit 1; }
[ -x gen_init_cpio ] || gcc -O1 -o gen_init_cpio $KSRC/usr/gen_init_cpio.c
cp "$BB" rootfs/busybox
cat > rootfs/init <<'INIT'
#!/busybox sh
/busybox mkdir -p /bin /proc /sys /dev /tmp
/busybox --install -s /bin 2>/dev/null
export PATH=/bin:/sbin:/usr/bin
mount -t proc proc /proc; mount -t sysfs sys /sys
mount -t devtmpfs dev /dev 2>/dev/null
mount -t configfs none /sys/kernel/config 2>/dev/null
mount -t debugfs none /sys/kernel/debug 2>/dev/null
mkdir -p /sys/fs/pstore; mount -t pstore pstore /sys/fs/pstore 2>/dev/null
exec >/dev/console 2>&1 </dev/console
B="P5110 6.12 test initramfs up: $(uname -r)"
echo "<6>$B" > /dev/kmsg; echo "$B" > /dev/tty0 2>/dev/null; echo "$B"
# USB ACM gadget
G=/sys/kernel/config/usb_gadget/g1
if [ -d /sys/kernel/config/usb_gadget ]; then
  mkdir -p $G && cd $G
  echo 0x1d6b > idVendor; echo 0x0104 > idProduct
  mkdir -p strings/0x409; echo p5110 > strings/0x409/product
  echo linux612 > strings/0x409/manufacturer; echo 0001 > strings/0x409/serialnumber
  mkdir -p configs/c.1 functions/acm.usb0
  ln -s functions/acm.usb0 configs/c.1/ 2>/dev/null
  U=$(ls /sys/class/udc 2>/dev/null | head -n1)
  if [ -n "$U" ]; then echo "$U" > UDC && echo "<6>gadget bound to $U" > /dev/kmsg
  else echo "<3>no UDC found" > /dev/kmsg; fi
  cd /
else echo "<3>no configfs usb_gadget" > /dev/kmsg; fi
# shell on ttyGS0 (respawn), never exits
( while :; do
    if [ -c /dev/ttyGS0 ]; then
      getty -n -l /bin/sh 115200 ttyGS0 2>/dev/null || sh </dev/ttyGS0 >/dev/ttyGS0 2>&1
    fi
    sleep 2
  done ) &
# console shell on tty0 if it can be opened
( sleep 1; setsid sh -c 'exec sh </dev/tty0 >/dev/tty0 2>&1' ) &
# heartbeat to kmsg (feeds pstore/ramoops console)
N=0
while :; do N=$((N+1)); echo "<6>p5110 heartbeat $N up=$(cut -d' ' -f1 /proc/uptime)" > /dev/kmsg; sleep 5; done
INIT
chmod 755 rootfs/init rootfs/busybox
cat > list.txt <<L
dir /dev 755 0 0
nod /dev/console 600 0 0 c 5 1
nod /dev/null 666 0 0 c 1 3
dir /proc 755 0 0
dir /sys 755 0 0
dir /tmp 1777 0 0
dir /bin 755 0 0
file /busybox $OUT/rootfs/busybox 755 0 0
file /init $OUT/rootfs/init 755 0 0
L
./gen_init_cpio list.txt | gzip -9n > initramfs.cpio.gz
S=$(stat -c %s initramfs.cpio.gz); echo "initramfs.cpio.gz $S bytes"
[ $S -lt 2097152 ] || { echo "TOO BIG"; exit 1; }
sha256sum initramfs.cpio.gz
