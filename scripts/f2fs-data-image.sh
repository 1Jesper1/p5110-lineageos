#!/bin/bash
# WSL: make an EMPTY plain F2FS (features 0, no "-g android") for the P5110's /data (p10) as a small file: only the blocks mkfs writes.
# Second argument = partition size in bytes (default: the size on our tablet; other flash chips differ).
# out: $1/f2fs-data.bin.gz + f2fs-data.map (lines: start4k count4k) + sha256 of the .bin. No device access. Written by scripts/twrp-data-f2fs.sh.
set -e; O=$1; SZ=${2:-12943604736}; B=~/android/lineage24/out-p5110/host/linux-x86/bin; I=~/p5110/f2fs-data-$SZ.img
mkdir -p $O; rm -f $I; truncate -s $SZ $I; $B/make_f2fs -f $I | grep -iE "success|fail|error|feature" || true
$B/fsck.f2fs --dry-run $I > /tmp/fd-$SZ.log 2>&1 || { echo "fsck failed"; tail -5 /tmp/fd-$SZ.log; exit 1; }; grep -iE "superblock features|corrupted bugs" /tmp/fd-$SZ.log
python3 - $I $O <<'P'
import sys,os,hashlib,gzip
I,O=sys.argv[1:]; f=os.open(I,os.O_RDONLY); size=os.fstat(f).st_size; blk=4096; runs=[]; pos=0
# every range the tool WROTE, zeros included: the old file system may have data there, so written zeros count
while True:
    try: s=os.lseek(f,pos,os.SEEK_DATA)
    except OSError: break
    e=os.lseek(f,s,os.SEEK_HOLE); runs.append((s//blk,(e-s+blk-1)//blk)); pos=e
    if pos>=size: break
h=hashlib.sha256(); n=0
with gzip.open(O+'/f2fs-data.bin.gz','wb',6) as g, open(O+'/f2fs-data.map','w',newline='\n') as m:
    for s,c in runs:
        m.write('%d %d\n'%(s,c)); d=os.pread(f,c*blk,s*blk); 
        while len(d)<c*blk: d+=os.pread(f,c*blk-len(d),s*blk+len(d))
        g.write(d); h.update(d); n+=len(d)
open(O+'/f2fs-data.sha','w').write(h.hexdigest()+'\n'); print(len(runs),'ranges',n//1048576,'MB',h.hexdigest()[:12])
P
ls -la $O
