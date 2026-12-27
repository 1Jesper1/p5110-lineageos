#!/usr/bin/env bash
# Make the TWRP install zip (run in WSL): mkzip-alpha.sh <boot.img> <RAW system.img> <name> <out.zip>
# Self test with fake partitions, no tablet: mkzip-alpha.sh --selftest [boot.img system.img]
set -e; H=$(cd "$(dirname "$0")/.." && pwd); SP=1468006400; BP=8388608; DP=12943604736; FD=${F2FS_DIR:-/mnt/c/Users/$(ls /mnt/c/Users | grep -x -i "$USER")/flash-stage/f2fs-data}
mk() {
  python3 - "$H/tools/install-zip/update-binary" "$@" $SP $BP $DP "$FD" <<'P'
import sys, zipfile, hashlib, os, gzip
ub, boot, system, name, out, sp, bp, dp, fd = sys.argv[1:]
def sha(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(1 << 20), b''): h.update(b)
    return h.hexdigest()
assert open(boot, 'rb').read(8) == b'ANDROID!', 'not a boot image'
assert open(system, 'rb').read(4) != b'\x3a\xff\x26\xed', 'system image is sparse: run simg2img first'
fb = gzip.open(fd+'/f2fs-data.bin.gz').read(); fm = open(fd+'/f2fs-data.map').read().replace('\r', ''); fs = open(fd+'/f2fs-data.sha').read().strip()
assert hashlib.sha256(fb).hexdigest() == fs and fm.split()[0] == '0', 'data layout damaged'
assert sum(int(l.split()[1]) for l in fm.splitlines())*4096 == len(fb) and max(sum(map(int, l.split())) for l in fm.splitlines())*4096 < 1 << 32
bs, ss = os.path.getsize(boot), os.path.getsize(system)
assert bs <= int(bp) and ss <= int(sp), 'image larger than its partition'
info = f'name={name}\nboot_size={bs}\nboot_sha={sha(boot)}\nboot_part={bp}\nsystem_size={ss}\nsystem_sha={sha(system)}\nsystem_part={sp}\ndata_part={dp}\ndata_sha={fs}\ndata_id={hashlib.sha256(fb[1024:1148]).hexdigest()}\n'
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED, compresslevel=6, allowZip64=False) as z:
    z.writestr('META-INF/com/google/android/update-binary', open(ub, 'rb').read().replace(b'\r\n', b'\n'))
    z.writestr('META-INF/com/google/android/updater-script', '# see update-binary\n')
    z.writestr('install.info', info); z.writestr('f2fs.map', fm); z.writestr('f2fs.bin', fb); z.write(boot, 'boot.img'); z.write(system, 'system.img')
    img = bytearray(); o = 0   # the same layout as one image, for Heimdall (--DATAFS data.img)
    for l in fm.splitlines():
        a, n = (int(x)*4096 for x in l.split()); img.extend(bytes(max(0, a+n-len(img)))); img[a:a+n] = fb[o:o+n]; o += n
    z.writestr('data.img', bytes(img))
with zipfile.ZipFile(out[:-4]+'-format-data.zip', 'w', zipfile.ZIP_DEFLATED) as z:
    z.writestr('META-INF/com/google/android/update-binary', open(ub, 'rb').read().replace(b'\r\n', b'\n')); z.writestr('META-INF/com/google/android/updater-script', '# see update-binary\n')
    z.writestr('install.info', info.replace('name='+name, 'name=Format /data for '+name)+'only=data\n'); z.writestr('f2fs.map', fm); z.writestr('f2fs.bin', fb)
print(out, os.path.getsize(out))
P
}
if [ "$1" != --selftest ]; then [ $# = 4 ] || { sed -n 2,3p "$0"; exit 1; }; mk "$@"; exit; fi
[ -z "$3" ] || set -- "$1" "$(realpath "$2")" "$(realpath "$3")"
T=$(mktemp -d ~/zipselftest.XXXX); trap 'rm -rf "$T"' EXIT; mkdir $T/by; cd $T; BB=$(command -v busybox || true); RUN=sh; [ -n "$BB" ] && RUN="$BB ash"; echo "shell: $RUN"
{ printf 'ANDROID!'; head -c 5000000 /dev/urandom; } > b; head -c 4194304 /dev/urandom > s; mk b s "test rom" ok.zip >/dev/null
python3 - <<'P'
import zipfile
a = zipfile.ZipFile('ok.zip'); b = zipfile.ZipFile('bad.zip', 'w')
for n in a.namelist():
    d = bytearray(a.read(n))
    if n == 'system.img': d[1000] ^= 1
    b.writestr(n, bytes(d))
b.close()
P
fresh() { rm -f by/*; truncate -s ${1:-$SP} by/FACTORYFS; truncate -s $BP by/KERNEL; truncate -s ${2:-$DP} by/DATAFS; printf 'old data' > dd0; dd if=dd0 of=by/DATAFS conv=notrunc 2>/dev/null; }
run() { # name want_exit cmdline zip
  echo "$3" > cl; : > log; unzip -p $4 META-INF/com/google/android/update-binary > ub
  set +e; P5110_TEST_WAIT=0 P5110_TEST_TMP=$T P5110_TEST_BY=$T/by P5110_TEST_CMDLINE=$T/cl $RUN ub 3 9 $T/$4 9>>log; r=$?; set -e
  w=$(head -c 5000008 by/KERNEL | cmp -s - b && echo written || echo untouched)
  [ $r = $2 ] && [ $w = $5 ] && echo "PASS $1 (exit $r, $w)" || { echo "FAIL $1 (exit $r, $w)"; cat log; BAD=1; }; }
fresh; run "10-inch, good zip" 0 "a=1 lcd_panel_id=1 androidboot.carrier=wifi-only b=2" ok.zip written
grep -q "Formatting /data" log && head -c 4 <(dd if=by/DATAFS bs=1024 skip=1 count=1 2>/dev/null) | od -An -tx1 | grep -q "10 20 f5 f2" && echo "PASS other /data is formatted" || { echo "FAIL format"; cat log; BAD=1; }
if command -v fsck.f2fs >/dev/null; then fsck.f2fs --dry-run by/DATAFS 2>&1 | tail -3; fi
printf MYFILE > mf; dd if=mf of=by/DATAFS bs=1048576 seek=3000 conv=notrunc 2>/dev/null; truncate -s 0 by/KERNEL; truncate -s $BP by/KERNEL
run "second install" 0 "lcd_panel_id=1 androidboot.carrier=wifi-only" ok.zip written
[ "$(dd if=by/DATAFS bs=1048576 skip=3000 count=1 2>/dev/null | head -c 6)" = MYFILE ] && grep -q "files are kept" log && ! grep -q "Formatting /data" log && echo "PASS second install keeps /data" || { echo "FAIL keep"; cat log; BAD=1; }
fresh; run "format zip" 0 "lcd_panel_id=1 androidboot.carrier=wifi-only" ok-format-data.zip untouched
unzip -p ok.zip data.img > di; cmp -n $(stat -c %s di) di by/DATAFS >/dev/null 2>&1 || { unzip -p ok.zip f2fs.map | while read a n; do cmp <(dd if=di bs=4096 skip=$a count=$n 2>/dev/null) <(dd if=by/DATAFS bs=4096 skip=$a count=$n 2>/dev/null) || echo DIFF; done | grep -q DIFF && { echo "FAIL data.img"; BAD=1; }; }; echo "data.img $(stat -c %s di) B compared"
run "format zip again: nothing to do" 0 "lcd_panel_id=1 androidboot.carrier=wifi-only" ok-format-data.zip untouched
fresh; run "3G model refused" 1 "lcd_panel_id=1 androidboot.carrier=XEF" ok.zip untouched
fresh $SP 27000000000; run "32 GB refused" 1 "lcd_panel_id=1 androidboot.carrier=wifi-only" ok.zip untouched
fresh; run "7-inch refused" 1 "lcd_panel_id=2" ok.zip untouched
fresh; run "panel 10 refused" 1 "lcd_panel_id=10" ok.zip untouched
fresh; run "no panel id refused" 1 "quiet" ok.zip untouched
fresh; run "damaged zip refused" 1 "lcd_panel_id=1 androidboot.carrier=wifi-only" bad.zip untouched
fresh 1000000; run "wrong partition refused" 1 "lcd_panel_id=1 androidboot.carrier=wifi-only" ok.zip untouched
if [ -n "$3" ]; then cp "$2" b; mk "$2" "$3" "full size" full.zip; fresh; SECONDS=0; echo "lcd_panel_id=1 androidboot.carrier=wifi-only" > cl; : > log
  P5110_TEST_WAIT=0 P5110_TEST_TMP=$T P5110_TEST_BY=$T/by P5110_TEST_CMDLINE=$T/cl $RUN ub 3 9 $T/full.zip 9>>log && echo "PASS full size in ${SECONDS}s"; n=$(stat -c %s "$3"); head -c $n by/FACTORYFS | cmp - "$3" && echo "system identical"; grep -v '^ui_print$' log; fi
[ -z "$BAD" ] && echo "SELFTEST OK"
